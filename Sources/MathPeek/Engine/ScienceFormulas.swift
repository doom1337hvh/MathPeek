import Foundation

/// A formula with its values, and the letter to find: "V = IR. Find R when V = 12 and I = 1.5",
/// "E = mcΔT, m = 2 kg, c = 4200 J/kg °C, ΔT = 30 °C. Work out E." Every piece of the question has to be the
/// formula, one of its values or the letter wanted: with anything else in it, it isn't answered here.
enum ScienceFormulas {
    /// A letter as formulas have them, with what's written small below it: V, V₁, Eₖ, ΔT, Mr, KE.
    private static let name = #"(?:[ΔδΣ]?[A-Za-zθλρωμΩφε](?:[₀-₉₋ₐₑₕₖₗₘₙₒₚₛₜₓᵢᵣ]|_\{?[A-Za-z0-9]\}?){0,2}|KE|GPE|EPE|PE|SHC|Mr|Ar|Ek|Ep|Ee|Et|Ns|Np|Vs|Vp|Is|Ip|R[Tt]|[VRITp][12])"#

    static func problem(_ input: String) -> Problem? {
        guard input.contains("="), input.count <= 400 else { return nil }
        if input.range(of: #"(?i)\bsubject\b|\brearrange\b"#, options: .regularExpression) != nil, let turned = rearranged(input) { return turned }
        let pieces = pieces(input)
        guard (2...8).contains(pieces.count) else { return nil }
        var formula: (left: String, right: String)?, values: [(name: String, amount: Double, measure: Measure?, text: String)] = [], asked: String?
        for piece in pieces {
            if let value = value(piece) { values.append(value) }
            else if let wanted = wanted(piece) { guard asked == nil || asked == wanted else { return nil }; asked = wanted }
            else if formula == nil, let sides = sides(piece) { formula = sides }
            else { return nil }
        }
        guard let formula, !values.isEmpty, Set(values.map(\.name)).count == values.count else { return nil }
        // The letters: those with values, the one wanted and the formula's own subject. Everything else in it is one letter each.
        var names = Set(values.map(\.name))
        if let asked { names.insert(asked) }
        if isName(formula.left) { names.insert(formula.left) }
        guard let equation = equation(formula.left, formula.right, names) else { return nil }
        let letters = equation.left.symbols.union(equation.right.symbols)
        let unknown = letters.subtracting(values.map(\.name))
        guard unknown.count == 1, let x = unknown.first, asked == nil || asked == x, values.allSatisfy({ letters.contains($0.name) }) else { return nil }
        // "E = mgh when m = 2, g = 9.8 and h = 5" is E. Otherwise, with no letter asked for, the question goes on somewhere this can't see.
        guard asked != nil || (values.count >= 2 && letters.isDisjoint(with: ["x", "y", "z"]) && equation.left == .symbol(x) && values.allSatisfy { $0.measure == nil } && input.range(of: #"^[^.,;\n]*=[^.,;\n]*[^ ] (?:when|where|if|given) "#, options: .regularExpression) != nil) else { return nil }
        return worked(equation, x, values, input)
    }

    /// 1/f = 1/30 + 1/20: the fractions are added, and then both sides turned upside down.
    static func turnedOver(_ x: String, _ left: Expr, _ right: Expr, _ value: Double) -> [Step]? {
        let under = Expr.power(.symbol(x), .minusOne), isLeft = Simplify.run(left) == under
        guard isLeft || Simplify.run(right) == under, case .add = isLeft ? right : left, let sum = Simplify.run(isLeft ? right : left).number?.rational, !sum.isInteger else { return nil }
        return [Step("Add the fractions", "Use a common denominator.", [MathLine(under, .number(.exact(sum)))]),
                Step("Turn both sides upside down", "You have 1/\(x), and you want \(x).", [MathLine(.symbol(x), Science.plain(value))])]
    }

    // MARK: Turning a formula round

    /// "Make λ the subject of v = fλ", "Rearrange Eₖ = ½mv² to make m the subject": where a letter is Greek, or has something small beside it.
    /// (Those in plain letters are the algebra questions' own.)
    private static func rearranged(_ input: String) -> Problem? {
        let text = input.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"[\[(] ?\d{1,2} ?marks? ?[\])]|\(\d\) ?$|^\s*(?:\d{1,2} ?[.)]|\(?[a-h]\)) "#, with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        let lead = #"(?i:(?:rearrange|change|use|given)?(?: the)?(?: equation| formula)?:? ?)"#
        var found: (formula: String, name: String)?
        for (pattern, formula, letter) in [("^(?i:make) \(name) (?i:the subject)(?i: of)?(?i: the (?:equation|formula):?)?[:.]? (.+)$", 2, 1), ("^\(lead)(.+?=.+?),?\\.? (?i:to |so )?(?i:make|find|give|calculate|that) (\(name))(?i: (?:is )?the subject(?: of the (?:formula|equation))?)?$", 1, 2), ("^\(lead)(.+?=.+?) (?i:for) (\(name))$", 1, 2)] {
            guard let regex = Patterns.expression(pattern: pattern.replacingOccurrences(of: "(?i:make) \(name)", with: "(?i:make) (\(name))")), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let first = Range(match.range(at: formula), in: text), let second = Range(match.range(at: letter), in: text) else { continue }
            found = (String(text[first]), String(text[second])); break
        }
        guard let found, !found.formula.contains(where: { ".,?;:".contains($0) }), let sides = sides(found.formula) else { return nil }
        guard (found.formula + found.name).range(of: #"[Δθλρωμ₀-₉ₐ-ₜₖₚₛ_]|\b(?:KE|GPE|EPE|Mr)\b"#, options: .regularExpression) != nil else { return nil }
        var names: Set<String> = [found.name]
        if isName(sides.0) { names.insert(sides.0) }
        if found.formula.contains("Mr") { names.insert("Mr") }
        guard let equation = equation(sides.0, sides.1, names), equation.left.symbols.union(equation.right.symbols).contains(found.name), equation.left != .symbol(found.name) else { return nil }
        let problem = Problem(kind: .solve([equation], unknowns: [found.name]), text: "", usesDecimals: false)
        // One answer, or the two signs of a square: the size is the positive one.
        guard let solution = Engine.solve(problem, angles: .degrees), solution.answers.count == 1 else { return nil }
        return problem
    }

    // MARK: Taking the question apart

    private static func pieces(_ input: String) -> [String] {
        var text = input
        for (from, to) in [("−", "-"), ("–", "-"), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("∆", "Δ"), ("º", "°"), ("µ", "μ"), ("∙", "·")] { text = text.replacingOccurrences(of: from, with: to) }
        let gone = [#"[\[(] ?\d{1,2} ?marks? ?[\])]"#, #"\(\d\)(?=\s*(?:\n|$))"#, #"^\s*(?:\d{1,2} ?[.)]|\(?[a-h]\)|\((?:i|ii|iii|iv|v)\))\s"#, #"[A-Za-z]+ ?= ?(?:_{2,}|\.{4,}|…{2,})[^\n]*"#, #"_{2,}|\.{4,}|…{2,}"#]
        for pattern in gone { text = text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression) }
        // How it's to be rounded or written, and the unit wanted, are read from the whole question.
        for pattern in [#"(?:,? ?\(?(?:give|write|giving|express) (?:your |the )?(?:final )?answer)?,? ?\(?(?:correct )?to (?:\d|one|two|three|four) ?(?:significant figures?|s\.? ?f\.?|decimal places?|d\.? ?p\.?)\)?"#, #",? ?(?:(?:give|write|giving|express) (?:your |the )?(?:final )?answer )?in standard form"#,
                        #",? ?(?:give|write|giving|express) (?:your |the )?(?:final )?answer in (?=\S+ ?(?:$|[.\n]))[^\s,]*[^\s,.]"#, "(?<=\\s\(name)) in (?=\\S+ ?(?:$|[.\n]))[^\\s,]*[^\\s,.]"] {
            text = text.replacingOccurrences(of: pattern, with: "", options: pattern.contains(name) ? .regularExpression : [.regularExpression, .caseInsensitive])
        }
        // "The equation v = fλ links wave speed, frequency and wavelength": what the letters are is known.
        text = text.replacingOccurrences(of: #"(?<=\S) (?:links|relates|connects|gives|is used to (?:find|calculate|work out))\b[^.=\d]*(?=\.|\n)"#, with: "", options: .regularExpression)
        // (15 600 is one number.)
        text = text.replacingOccurrences(of: #"(?<=\d) (?=\d{3}(?![\d.]))"#, with: "", options: .regularExpression)
        // What joins the pieces, and the words that only lead up to them.
        text = text.replacingOccurrences(of: #"(?i)\b(?:use|using) (?:the |this )?(?:equation|formula|relationship)?:?\s*(?=\S)|\b(?:the|this) (?:equation|formula)(?: is)?:?(?=\s)|\b(?:given|so) that\b|\byou are given\b"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?i)[;\n]|[,.](?=\s|$)|\?|\s(?:where|when|if|with|and|given|for which|to(?= (?:find|calculate|work out)))\s|:(?=\s)"#, with: "\n", options: .regularExpression)
        return text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .,;:")) }.filter { !$0.isEmpty }
    }

    private static func isName(_ text: String) -> Bool { text.range(of: "^\(name)$", options: .regularExpression) != nil }

    /// "V = 12 V", "u = 0", "λ = 5 × 10⁻⁷ m".
    private static func value(_ piece: String) -> (name: String, amount: Double, measure: Measure?, text: String)? {
        let sides = piece.components(separatedBy: "=").map { $0.trimmingCharacters(in: .whitespaces) }
        guard sides.count == 2, isName(sides[0]) else { return nil }
        if let found = Quantities.amount(sides[1]) { return sides[1].contains("%") ? nil : (sides[0], found.value, found.measure, found.text) }
        return nil
    }

    /// "Find V", "Calculate the value of V", "V = ?", "What is V".
    private static func wanted(_ piece: String) -> String? {
        if piece.range(of: "^\(name) ?=$", options: .regularExpression) != nil { return piece.replacingOccurrences(of: "=", with: "").trimmingCharacters(in: .whitespaces) }
        guard let lead = piece.range(of: #"(?i)^(?:then )?(?:find|calculate|work out|determine|evaluate|what is|what's|solve for|give)(?: the)?(?: value)?(?: of)? "#, options: .regularExpression) else { return nil }
        let rest = piece[lead.upperBound...].trimmingCharacters(in: .whitespaces)
        return isName(rest) ? rest : nil
    }

    private static func sides(_ piece: String) -> (String, String)? {
        let sides = piece.components(separatedBy: "=").map { $0.trimmingCharacters(in: .whitespaces) }
        guard sides.count == 2, !sides[0].isEmpty, !sides[1].isEmpty,
              piece.range(of: #"^[A-Za-zθλρωμΩφεΔδΣ0-9₀-₉₋ₐₑₕₖₗₘₙₒₚₛₜₓᵢᵣ_{}½¼√²³^·×÷*/+\-() .=]+$"#, options: .regularExpression) != nil else { return nil }
        return (sides[0], sides[1])
    }

    /// The formula with its letters kept whole: Eₖ = ½mv² is Eₖ = ½ × m × v².
    private static func equation(_ left: String, _ right: String, _ names: Set<String>) -> Equation? {
        let known = names.sorted { $0.count > $1.count }
        var letters: [String: String] = [:]
        // (Letters the engine reads as nothing but letters.)
        var spare = Array("abcdghjkmnpqrstuvwyz").map(String.init)
        func read(_ side: String) -> Expr? {
            let text = Array(side)
            var output = "", index = 0, isAfterLetter = false
            while index < text.count {
                let rest = String(text[index...])
                var found = known.first { rest.hasPrefix($0) }
                if found == nil, text[index].isLetter, text[index] != "x" || !rest.hasPrefix("x ") {
                    // A letter by itself, with what's small beside it.
                    guard let range = rest.range(of: #"^[ΔδΣ]?[A-Za-zθλρωμΩφε](?:[₀-₉₋ₐₑₕₖₗₘₙₒₚₛₜₓᵢᵣ]|_\{?[A-Za-z0-9]\}?)*"#, options: .regularExpression) else { return nil }
                    found = String(rest[range])
                }
                if let found {
                    if letters[found] == nil { guard !spare.isEmpty else { return nil }; letters[found] = spare.removeFirst() }
                    output += (isAfterLetter ? "*" : "") + letters[found]!
                    index += found.count
                    isAfterLetter = true
                    continue
                }
                let character = text[index]
                if character == "x" { output += "*"; isAfterLetter = false; index += 1; continue }
                if character != " " {
                    // (Digits next to digits are one number.)
                    let isDigit = character.isNumber && !"²³".contains(character), isInNumber = output.last.map { $0.isNumber || $0 == "." || $0 == "^" } ?? false
                    if isAfterLetter, (isDigit && !isInNumber) || character == "(" || character == "√" || "½¼".contains(character) { output += "*" }
                    isAfterLetter = ")²³½¼".contains(character) || isDigit
                }
                output.append(character)
                index += 1
            }
            guard var expr = Parser.expression(Parser.normalize(output)) else { return nil }
            for (name, letter) in letters { expr = expr.substituting(letter, with: .symbol("\u{1}" + name)) }
            for name in letters.keys { expr = expr.substituting("\u{1}" + name, with: .symbol(name)) }
            return expr
        }
        guard let a = read(left), let b = read(right) else { return nil }
        // Something with e or π in it stays as it was written.
        guard Set(letters.keys).isSubset(of: a.symbols.union(b.symbols)) else { return nil }
        return Equation(left: a, right: b)
    }

    // MARK: Working it out

    private static func worked(_ equation: Equation, _ x: String, _ values: [(name: String, amount: Double, measure: Measure?, text: String)], _ input: String) -> Problem? {
        // The values in units that go together: kilograms, metres and seconds, unless distances and times are already in one size of each.
        let measures = values.compactMap(\.measure)
        var amounts: [String: Double] = [:], changes: [String] = [], sizes: [String: [String: Int]] = [:]
        let symbols = Set(measures.flatMap { $0.parts.map(\.symbol) })
        let families = Dictionary(grouping: symbols) { Measure($0).base }
        for value in values { if let measure = value.measure { sizes[value.name] = measure.base } }
        // What the answer's measured in, if every value has a unit (a nought needs none).
        let isMeasured = !measures.isEmpty && values.allSatisfy { $0.measure != nil || $0.amount == 0 }
        let base = isMeasured ? dimension(of: x, in: equation, sizes) : nil
        if isMeasured, base == nil { return nil }
        // (Joules, newtons and pascals are made of kilograms, metres and seconds, whatever the values came in.)
        let isEveryday = families.allSatisfy { $0.value.count == 1 } && families.keys.allSatisfy { base in ["m", "s", "kg", "mile"].contains { base == [$0: 1] } }
            && base.map { found in ["m", "s", "kg", "m/s", "kg/m³", "m²", "m³", "m/s²"].contains { Science.Question.measure($0)?.base == found } } ?? true
        for value in values {
            var amount = value.amount
            if let measure = value.measure, !isEveryday {
                // (A temperature change is the same in °C as in K.)
                amount = ScienceReading.tidy(value.amount * measure.size)
                if abs(measure.size - 1) > 1e-12, value.amount != 0 { changes.append("\(value.text) is \(Science.shown(amount)) \(standard(measure.base, x)?.name ?? "").") }
            }
            amounts[value.name] = amount
        }
        func filled(_ expr: Expr) -> Expr { values.reduce(expr) { $0.substituting($1.name, with: Science.plain(amounts[$1.name]!)) } }
        var unit: Measure?
        if let base {
            unit = isEveryday ? everyday(base, symbols) : standard(base, x)
            if unit == nil, !base.isEmpty { return nil }
        }
        let lead = Science.unitSteps(changes) + [Step("Put the numbers in", "Swap each letter for its value.", [MathLine(equation.left, equation.right)])]
        let form = Science.rounding(input.lowercased(), 1) != nil, wanted = Measure.asked(in: input)
        if let wanted, let unit, !wanted.isLike(unit) { return nil }
        if wanted != nil, unit == nil { return nil }
        let isSubject = equation.left == .symbol(x) && !equation.right.contains(x)
        var problem = isSubject ? Problem(kind: .evaluate(filled(equation.right)), text: "", usesDecimals: true)
            : Problem(kind: .solve([Equation(left: filled(equation.left), right: filled(equation.right))], unknowns: [x]), text: "", usesDecimals: true)
        problem.lead = lead
        guard var solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty else { return nil }
        var numbers = solution.answers.compactMap { $0.parts.last?.evaluate() }
        guard numbers.count == solution.answers.count else { return nil }
        // v² = 169: a speed, a current or an extension is the positive one.
        let isSquare = numbers.count == 2
        if isSquare {
            guard abs(numbers[0] + numbers[1]) < 1e-9 * max(1, abs(numbers[0])), isMeasured || isPhysics(equation, x) else { return nil }
            numbers = [abs(numbers[0])]
            solution.steps.append(Step("Take the positive root", "\(x) is a size here, so it's the positive one."))
        }
        guard numbers.count == 1, numbers[0].isFinite else { return nil }
        // (An answer with π or a root in it is left to be written as that, unless it's to be rounded.)
        let isPlain = solution.answers.first?.parts.last?.number != nil
        if isSquare || form || isPlain || (wanted != nil && wanted != unit) {
            var value = ScienceReading.tidy(numbers[0]), steps = turnedOver(x, filled(equation.left), filled(equation.right), numbers[0]).map { lead + $0 } ?? solution.steps
            if let wanted, let unit, wanted != unit { value = ScienceReading.tidy(value * unit.size / wanted.size); steps.append(Step("Give it in \(wanted.name)", "", [MathLine(.symbol(x), Science.plain(value), suffix: wanted.name)])) }
            let name = (wanted ?? unit)?.name
            var answer = Science.plain(value), approximation: String?
            if let rounded = Science.rounding(input.lowercased(), value) { steps.append(Step(input.lowercased().contains("standard form") ? "Write it in standard form" : "Round it", rounded.how)); answer = rounded.text.map { .symbol($0) } ?? Science.plain(rounded.value) }
            else if Science.isBetterInStandardForm(value, input) { answer = .symbol(Science.standard(Science.rounded(value, 4) == value ? value : Science.rounded(value, 3) ?? value)) }
            else { approximation = Science.shortened(value, name) }
            var told = Problem(kind: .worded(question: "\(x)", answers: [MathLine(.symbol(x), answer, suffix: name)]), text: "", usesDecimals: true)
            told.lead = steps
            told.approximation = approximation
            return told
        }
        problem.unit = unit.map { .measure($0.name) }
        return problem
    }

    /// Whether the letters are ones physics uses for sizes: not an x or a y of algebra, where both roots count.
    private static func isPhysics(_ equation: Equation, _ x: String) -> Bool {
        !["x", "y", "z", "n", "k", "p", "q", "w", "a", "b"].contains(x) && equation.left.symbols.union(equation.right.symbols).isDisjoint(with: ["x", "y", "z", "n", "b"])
    }

    // MARK: Units of the answer

    /// What the unknown must be measured in for both sides to be the same kind of thing, in kilograms, metres and seconds.
    private static func dimension(of x: String, in equation: Equation, _ sizes: [String: [String: Int]]) -> [String: Int]? {
        typealias Size = (known: [String: Double], power: Double)
        var found: [[String: Double]] = [], isBroken = false
        func plus(_ a: [String: Double], _ b: [String: Double], _ times: Double) -> [String: Double] {
            var result = a
            for (unit, power) in b { result[unit, default: 0] += power * times }
            return result.filter { abs($0.value) > 1e-9 }
        }
        func settle(_ a: Size, _ b: Size) {
            // known(a) × U^a = known(b) × U^b
            let left = a.power - b.power
            if abs(left) < 1e-9 { if plus(a.known, b.known, -1).isEmpty == false { isBroken = true }; return }
            found.append(plus(b.known, a.known, -1).mapValues { $0 / left })
        }
        func size(_ expr: Expr) -> Size? {
            switch expr {
            case .number, .constant: return ([:], 0)
            case .symbol(let name): return name == x ? ([:], 1) : (sizes[name] ?? [:]).isEmpty && sizes[name] == nil ? nil : (sizes[name]!.mapValues(Double.init), 0)
            case .multiply(let parts):
                var result: Size = ([:], 0)
                for part in parts { guard let next = size(part) else { return nil }; result = (plus(result.known, next.known, 1), result.power + next.power) }
                return result
            case .power(let base, let power):
                guard let times = power.evaluate(), let inside = size(base) else { return nil }
                return (inside.known.mapValues { $0 * times }, inside.power * times)
            case .add(let parts):
                // (A nought told without a unit fits any.)
                let each = parts.compactMap(size)
                guard let first = each.first else { return nil }
                for other in each.dropFirst() { settle(first, other) }
                return each.first { $0.power == 0 } ?? first
            case .function: return nil
            }
        }
        guard let left = size(equation.left), let right = size(equation.right) else { return nil }
        settle(left, right)
        guard !isBroken, let result = found.first, found.allSatisfy({ plus($0, result, -1).isEmpty }), result.values.allSatisfy({ abs($0 - $0.rounded()) < 1e-9 }) else { return nil }
        return result.mapValues { Int($0.rounded()) }
    }

    /// The unit an amount of that kind is usually given in, in the units that go together.
    private static func standard(_ base: [String: Int], _ x: String) -> Measure? {
        let names = ["m", "kg", "s", "m/s", "N", "J", "W", "Pa", "A", "V", "Ω", "C", "Hz", "kg/m³", "N/m", "J/kg °C", "J/kg", "kg m/s", "m²", "m³", "m/s²", "°C", "mol", "mol/m³", "T", "kg/mol", "m³/mol", "J/mol"]
        if base == Measure("J").base, x.hasPrefix("M") { return Science.Question.measure("N·m") }
        if base == ["m": 1, "s": -2], x == "g" { return Science.Question.measure("N/kg") }
        return names.lazy.compactMap { Science.Question.measure($0) }.first { $0.base == base }
    }

    /// The same, in the kilometres and hours the values came in.
    private static func everyday(_ base: [String: Int], _ symbols: Set<String>) -> Measure? {
        var parts: [Measure.Part] = []
        for (kind, power) in base.sorted(by: { $0.key < $1.key }) {
            guard let symbol = symbols.first(where: { Measure($0).base == [kind: 1] }) else {
                // Litres and millilitres are volumes by themselves.
                return nil
            }
            parts.append(.init(symbol: symbol, power: power))
        }
        return Measure(parts)
    }
}
