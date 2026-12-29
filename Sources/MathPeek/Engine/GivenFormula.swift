import Foundation

/// A formula, the values of its letters, and one letter to find: "v² = u² + 2as. Find s when v = 15, u = 5 and a = 2."
/// Letters may be Greek or have a subscript (T₂, μ), the one wanted may be anywhere in the formula, and there may be
/// two equations. Everything written has to be an equation, a value or what's asked; a letter left without a value means no answer.
enum GivenFormula {
    enum Result { case answer(Problem), cannot }

    static func problem(_ input: String) -> Problem? { if case .answer(let problem)? = read(input) { problem } else { nil } }

    /// "8 cm × 5 cm = 40 cm²": every number has a unit after it and nothing else has a letter. Those letters aren't unknowns.
    private static func isOfMeasurements(_ input: String) -> Bool {
        let unit = #"(?:mm|cm|km|mg|kg|ml|cl|ms|kN|kJ|kW|MJ|min|hours?|m|g|s|h|l|t|N|J|W|V|A)(?:[²³]|\^[23])?(?:/(?:s|h|m|kg|cm|m)(?:[²³]|\^[23])?)?"#
        guard input.range(of: #"\d "# + unit + #"(?![A-Za-z\d])"#, options: .regularExpression) != nil else { return false }
        let left = input.replacingOccurrences(of: #"\d+(?:\.\d+)? ?"# + unit + #"(?![A-Za-z\d])"#, with: "", options: .regularExpression)
        return left.range(of: #"[A-Za-z\d]"#, options: .regularExpression) == nil
    }

    /// `cannot`: it's a question of this kind, all of it was read, and there isn't enough in it to answer.
    static func read(_ input: String) -> Result? {
        guard input.contains("="), input.count <= 260, !isOfMeasurements(input) else { return nil }
        var text = PaperText(input).text
        // Sigma sums, probabilities, vectors, inequalities, derivatives and functions are other kinds.
        guard text.range(of: #"[Σ∫∑<>≤≥~|∩∪→⇒]|\bP ?\(|\bd[a-z]? ?/ ?d[a-z]|[a-z]\(x\)|\b(?:f|g|h) ?\(|(?<![A-Za-z])[2-9]?[ij]\b(?= ?[-+=]|$)|\blog|\bln\b|\be\^|\bnth\b|\bterm\b"#, options: .regularExpression) == nil else { return nil }
        text = text.replacingOccurrences(of: PaperText.forms, with: " ", options: [.regularExpression, .caseInsensitive])

        // Names of more than one character, each given a letter of its own to be read as.
        var names: [Character: String] = [:]
        let used = Set(text.filter(\.isLetter))
        var spare = "bcfhjkpqwyzBCDGHJKLMNOPQSUVWXYZnorl".filter { !used.contains($0) }.map { $0 }
        func rename(_ pattern: String) -> Bool {
            guard let regex = Patterns.expression(pattern: pattern) else { return false }
            while let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(match.range, in: text) {
                let written = String(text[range])
                guard !spare.isEmpty else { return false }
                let letter = names.first { $0.value == written }?.key ?? spare.removeFirst()
                names[letter] = written
                text.replaceSubrange(range, with: String(letter))
            }
            return true
        }
        // T₂, T_2, xₙ; and KE, IQR where they stand alone at the start of an equation.
        text = text.replacingOccurrences(of: #"([A-Za-zμσ])_\{?(\d)\}?"#, with: "$1₍$2", options: .regularExpression)
        for (digit, low) in zip("0123456789", "₀₁₂₃₄₅₆₇₈₉") { text = text.replacingOccurrences(of: "₍\(digit)", with: String(low)) }
        guard rename(#"[A-Za-zμσ][₀-₉]"#) else { return nil }
        if let regex = Patterns.expression(pattern: #"(?<![A-Za-z])(?:KE|PE|GPE|EPE|IQR|KEn|SA|TSA|BMI)(?![A-Za-z])"#), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(match.range, in: text) {
            guard rename("(?<![A-Za-z])" + String(text[range]) + "(?![A-Za-z])") else { return nil }
        }

        // (2s at the front of an equation is two lots of s, not two seconds.)
        text = text.replacingOccurrences(of: #"(^|[.,;:] |\bformula )(\d+) ([a-zA-Z] ?=)"#, with: "$1$2$3", options: .regularExpression)
        text = text.replacingOccurrences(of: #" to (?=(?:find|work out|calculate|determine|estimate|evaluate)\b)"#, with: " ¦ ", options: [.regularExpression, .caseInsensitive])
        // Cut it into statements.
        text = text.replacingOccurrences(of: #"(?<![A-Za-z])(?:when|where|if|given that|given|and that|with|and|for which|such that|so that|let|using|use|by using|taking|take|hence)(?![A-Za-z])"#, with: " ¦ ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"[;,](?!\d)|[;,] |\.(?=\s|$)|\?"#, with: " ¦ ", options: .regularExpression)
            // "u = 5 v = 17 t = 4": where one value ends and the next letter has its own =. (Not in the middle of a sum: "10 m - 4 m = 6 m".)
            .replacingOccurrences(of: #"(= ?-?\d+(?:\.\d+)?(?:/\d+)?°?|= ?[^=¦]*[\d)]) (?=[A-Za-zμσθ] ?= ?)"#, with: "$1 ¦ ", options: .regularExpression)
            .replacingOccurrences(of: #"= *(?:¦|$)"#, with: "= ? ¦", options: .regularExpression)
        var equations: [(left: Expr, right: Expr, text: String)] = [], values: [String: Expr] = [:], wanted: [String] = [], sum: (Expr, String)?
        let asking = "^(?:hence )?(?:" + PaperText.asking + #")(?: out)?"#
        for piece in text.components(separatedBy: "¦") {
            var part = piece.trimmingCharacters(in: CharacterSet(charactersIn: " .:"))
            if part.isEmpty { continue }
            part = part.replacingOccurrences(of: #"^to (?=\w)"#, with: "", options: [.regularExpression, .caseInsensitive])
            if let verb = part.range(of: asking, options: [.regularExpression, .caseInsensitive]) {
                part = String(part[verb.upperBound...]).trimmingCharacters(in: .whitespaces)
                part = part.replacingOccurrences(of: #"^(?:out )?(?:the )?(?:(?:positive |possible |exact )?values? of )?(?:the )?(?:[a-z]{3,} (?:[a-z]{3,} )?)?(?=\S{1,2}$|\S+ ?[-+])"#, with: "", options: [.regularExpression, .caseInsensitive])
                if let quantity = Self.quantities.first(where: { part.range(of: "^(?:the )?(?:" + $0.said + ")$", options: [.regularExpression, .caseInsensitive]) != nil }) {
                    // "Find the kinetic energy": by name, so its letter has to be one that's there.
                    guard let letter = quantity.letters.first(where: { letter in letter.count == 1 ? text.range(of: "(?<![A-Za-z]{2})" + letter, options: .regularExpression) != nil : names.values.contains(letter) }) else { return nil }
                    wanted.append(names.first { $0.value == letter }.map { String($0.key) } ?? letter)
                    continue
                }
                guard ask(part) else { return nil }
                continue
            }
            // "a = ?", and "Find a and T" cut at its "and".
            if let letter = part.range(of: #"^\S ?= ?\?$"#, options: .regularExpression) { wanted.append(String(part[letter].first!)); continue }
            if part.count == 1, !wanted.isEmpty, part.first!.isLetter { wanted.append(part); continue }
            guard part.contains("=") else {
                // "σ/√n where σ = 6 and n = 16": what's to be worked out comes first.
                if equations.isEmpty, values.isEmpty, sum == nil, wanted.isEmpty, ask(part) { continue }
                // Words round a formula: "the formula", "Here is a formula".
                if part.range(of: #"^(?:(?:the|this|a|an|is|are|here|formula|formulae|equation|equations|following|you|it|suvat|giving|connecting) ?)+$"#, options: [.regularExpression, .caseInsensitive]) != nil { continue }
                return nil
            }
            part = part.replacingOccurrences(of: #"^(?:(?:the|a|this|here is|formula|equation|is|suvat|as) )+(?=[A-Za-z]{2}|\S ?=)"#, with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #" (?:is (?:a|the) formula)$"#, with: "", options: .regularExpression)
            // "The area of a trapezium is A = ½(a + b)h", "The regression line is y = 3.2 + 1.5x".
            part = part.replacingOccurrences(of: #"^[A-Za-z ,'-]{0,80}\b(?:is|by|equation|formula|line):? (?=\S ?=)|^[A-Za-z][A-Za-z ,'-]{2,60}: ?(?=\S)"#, with: "", options: .regularExpression)
            let sides = part.components(separatedBy: "=").map { $0.trimmingCharacters(in: .whitespaces) }
            guard sides.count == 2, !sides[0].isEmpty, !sides[1].isEmpty else { return nil }
            // A value, with its unit.
            if sides[0].count == 1, let letter = sides[0].first, letter.isLetter {
                let bare = sides[1].replacingOccurrences(of: #"(?<=\d) ?(?:mpss|mps|m/s\^2|m/s|(?:N|J|W)/(?:kg|m\^2|m)|J/kg ?°C|kg/m\^3|g/cm\^3|kg|Nm|N|cm|mm|m|s|J|W|Pa|V|A|Ω|C|K|Hz|°C)(?:\^[23])?$"#, with: "", options: .regularExpression)
                // (A unit that isn't one of those could be letters of a sum, and the other way about.)
                if bare.range(of: #"^-?[\d.]+ (?!sin|cos|tan)[A-Za-zΩ°]"#, options: .regularExpression) != nil { return nil }
                if let value = expression(bare), value.symbols.isEmpty {
                    guard values[String(letter)] == nil else { return nil }
                    values[String(letter)] = value
                    continue
                }
            }
            // (Words in it: that isn't an equation.)
            guard sides.allSatisfy({ $0.range(of: #"[A-Za-z]{4}"#, options: .regularExpression) == nil || $0.contains("sin") || $0.contains("cos") || $0.contains("tan") }), let left = expression(sides[0]), let right = expression(sides[1]) else { return nil }
            equations.append((left, right, part))
        }
        /// What's asked for: a letter, or a sum of letters.
        func ask(_ part: String) -> Bool {
            if part.count == 1, part.first!.isLetter { wanted.append(part); return true }
            // An amount with its unit, "1000 kg/m³", isn't a sum with a g in it.
            if let measure = Quantities.amount(part)?.measure, measure.name.count > 1 { return false }
            guard wanted.isEmpty, sum == nil, part.range(of: #"[A-Za-z]{3}|="#, options: .regularExpression) == nil, let asked = expression(part), !asked.symbols.isEmpty, part.contains(where: { "+-×*/".contains($0) }) else { return false }
            sum = (asked, part)
            return true
        }
        func expression(_ written: String) -> Expr? {
            guard !written.isEmpty, written.range(of: #"[A-Za-z]{5}"#, options: .regularExpression) == nil else { return nil }
            return MathSettings.$angles.withValue(.degrees) { Parser.expression(written) }
        }
        guard values.count <= 6, equations.count <= 3 else { return nil }
        if equations.count == 2, values.isEmpty, sum == nil, let found = sizeAndAngle(equations.map(\.text), wanted, input) { return .answer(found) }
        /// The names back in for the letters that stood for them.
        func named(_ expr: Expr) -> Expr { names.reduce(expr) { $0.substituting(String($1.key), with: .symbol($1.value)) } }
        func name(_ letter: String) -> String { letter.first.flatMap { names[$0] } ?? letter }
        func filled(_ expr: Expr) -> Expr { values.reduce(expr) { $0.substituting($1.key, with: $1.value) } }
        let decimals = input.range(of: #"\d\.\d"#, options: .regularExpression) != nil

        if let sum {
            // Values, then a sum in them.
            guard equations.isEmpty, wanted.isEmpty, !values.isEmpty, Set(values.keys).isSubset(of: sum.0.symbols) else { return nil }
            let value = Paper.worked(filled(sum.0))
            if !value.symbols.isEmpty {
                // "3a + 2b when a = 4": some of it stays letters.
                return .answer(Paper.told(Format.text(named(sum.0)), [MathLine(named(value))], [Step("Put the numbers in", "Put each number in place of its letter.", [MathLine(named(sum.0), named(shown(filled(sum.0)))), MathLine(named(value))])], text: input))
            }
            return Paper.told(Format.text(named(sum.0)), value, unit: nil, decimals: decimals, [Step("Put the numbers in", "Put each number in place of its letter.", [MathLine(named(sum.0), shown(filled(sum.0)), Engine.presentNumber(value, decimals: decimals).0)])], text: input).map(Result.answer)
        }
        // T₂ = 45 + 3
        if equations.isEmpty, wanted.isEmpty, values.count == 1, names.count == 1, let (letter, value) = values.first, letter.first.map({ names[$0] != nil }) == true, value.number == nil {
            let total = Paper.worked(value)
            return Paper.told(name(letter), total, unit: nil, decimals: decimals, name: name(letter), [Step("Work it out", "", [MathLine(.symbol(name(letter)), shown(value), Engine.presentNumber(total, decimals: decimals).0)])], text: input).map(Result.answer)
        }
        // Nothing asked: one letter without a value is what's wanted. (Two equations, or an equation and values.)
        let letters = equations.reduce(into: Set<String>()) { $0.formUnion($1.left.symbols.union($1.right.symbols)) }
        if wanted.isEmpty {
            let missing = letters.subtracting(values.keys)
            // "y = 3x² + 1 when x = 2" with nothing asked is a piece of a longer question: its rate of change, or its tangent there, as likely as y.
            if equations.count == 1, letters.count == 2, names.isEmpty, !letters.isDisjoint(with: ["x", "t", "n", "θ"]) || letters.contains("y") { return nil }
            if equations.count == 1, letters.subtracting(values.keys).count == 1, letters.isSuperset(of: ["x", "y"]) { return nil }
            guard !equations.isEmpty, !values.isEmpty || equations.count >= 2 || !names.isEmpty, missing.count == 1 || (equations.count == missing.count && (!names.isEmpty || text.range(of: #"\b(?:sin|cos|tan)\b"#, options: .regularExpression) != nil)), letters.count > 1 || !names.isEmpty else { return nil }
            wanted = missing.sorted { name($0) < name($1) }
        }
        guard Set(wanted).count == wanted.count, wanted.count <= 3, wanted.allSatisfy({ values[$0] == nil }) else { return nil }
        // Only values: the five of motion, and the equation that joins them.
        if equations.isEmpty {
            guard names.isEmpty, wanted.count == 1, values.count >= 3, Set(values.keys).union(wanted).isSubset(of: ["u", "v", "a", "s", "t"]) else { return nil }
            var stage = StraightLine.Stage()
            for (letter, value) in values { stage[letter] = value }
            guard stage.known == 3, let found = stage.finding(wanted[0]), Paper.size(found.value).isFinite, wanted[0] != "t" || Paper.size(found.value) > 0 else { return nil }
            let isEither = ["u", "v"].contains(wanted[0]) && found.steps.first?.title.contains("v²") == true
            return Paper.told(wanted[0], found.value, unit: nil, decimals: decimals, name: wanted[0], note: isEither ? "It could be moving the other way: v² is the same for −\(wanted[0])." : nil, [stage.written(wanted[0])] + found.steps, text: input).map(Result.answer)
        }
        // A value for a letter that's in none of the equations: something's been missed.
        guard values.keys.allSatisfy({ letters.contains($0) || $0 == "g" }), wanted.allSatisfy(letters.contains) else { return nil }

        // Put the values in, then find a letter at a time.
        var steps: [Step] = [], left = equations.map { (l: filled($0.left), r: filled($0.right)) }, found: [String: Expr] = [:]
        if !values.isEmpty {
            steps.append(Step(equations.count == 1 ? "Put the numbers into the formula" : "Put the numbers in", "", equations.flatMap { pair -> [MathLine] in
                let line = MathLine(named(shown(filled(pair.left))), named(shown(filled(pair.right))))
                return equations.count == 1 ? [MathLine(named(pair.left), named(pair.right)), line] : [line]
            }))
        }
        var several: [Expr]?
        for _ in 0..<3 where !Set(wanted).isSubset(of: Set(found.keys)) {
            guard let index = left.firstIndex(where: { $0.l.symbols.union($0.r.symbols).count == 1 }), let letter = left[index].l.symbols.union(left[index].r.symbols).first else { break }
            let pair = left.remove(at: index)
            guard let result = solve(pair.l, pair.r, letter, isWanted: wanted == [letter] && left.isEmpty, called: name(letter)) else { return nil }
            steps += result.steps.map { one in
                var step = one
                step.lines = one.lines.map { MathLine(parts: $0.parts.map(named), relation: $0.relation, suffix: $0.suffix) }
                return step
            }
            if result.values.count > 1 { several = result.values }
            guard let first = result.values.first else { return nil }
            found[letter] = first
            let held = left.map { $0.l.symbols.union($0.r.symbols).contains(letter) }
            left = left.map { ($0.l.substituting(letter, with: first), $0.r.substituting(letter, with: first)) }
            // (What's found from one equation goes into the other.)
            if result.values.count == 1, !Set(wanted).isSubset(of: Set(found.keys)), let next = left.firstIndex(where: { $0.l.symbols.union($0.r.symbols).count == 1 }), held[next] {
                steps.append(Step("Put \(name(letter)) into the \(equations.count == 2 ? "other" : "next") equation", "Then there's only one letter left to find.", [MathLine(named(shown(left[next].l)), named(shown(left[next].r)))]))
            }
        }
        if !Set(wanted).isSubset(of: Set(found.keys)) {
            // Two equations in two letters.
            let unknown = left.reduce(into: Set<String>()) { $0.formUnion($1.l.symbols.union($1.r.symbols)) }
            left = left.map { cleared($0.l, $0.r) }
            guard unknown.count == left.count, left.count == 2 else { return equations.count >= 2 && names.isEmpty ? .cannot : nil }
            let problem = Problem(kind: .solve(left.map { Equation(left: $0.l, right: $0.r) }, unknowns: unknown.sorted()), text: "", usesDecimals: decimals)
            guard let solution = MathSettings.$angles.withValue(.degrees, operation: { Engine.solve(problem, angles: .degrees) }), solution.answers.count == 2 else { return nil }
            for line in solution.answers { guard line.parts.count >= 2, case .symbol(let letter) = line.parts[0], let value = line.parts.last, value.symbols.isEmpty else { return nil }; found[letter] = Paper.worked(value) }
            steps += solution.steps.map { Step($0.title, $0.explanation, $0.lines.map { MathLine(parts: $0.parts.map(named), relation: $0.relation, suffix: $0.suffix) }) }
        }
        guard Set(wanted).isSubset(of: Set(found.keys)) else { return nil }
        // The working's words call T₁ by its own name too.
        for (short, long) in names where short.isLetter && !"aAI".contains(short) {
            func said(_ text: String) -> String { text.contains("b²") ? text : text.replacingOccurrences(of: "(?<![A-Za-z])\(short)(?![A-Za-z])", with: long, options: .regularExpression) }
            steps = steps.map { step in
                var new = Step(said(step.title), said(step.explanation), step.lines.map { MathLine(parts: $0.parts.map(named), relation: $0.relation, suffix: $0.suffix) })
                new.hint = step.hint.map { ($0.title.map(said), $0.how.map(said)) }
                return new
            }
        }
        if wanted.count == 1 {
            if let several {
                let lines = several.map { MathLine(.symbol(name(wanted[0])), Paper.answer($0, decimals: decimals).value) }
                var problem = Paper.told(name(wanted[0]), lines, steps, text: input)
                problem.isTogether = false
                return .answer(problem)
            }
            return Paper.told(name(wanted[0]), found[wanted[0]]!, unit: nil, decimals: decimals, name: name(wanted[0]), steps, text: input).map(Result.answer)
        }
        let lines = wanted.map { MathLine(.symbol(name($0)), Paper.answer(found[$0]!, decimals: decimals).value) }
        return .answer(Paper.told(wanted.map(name).joined(separator: " and "), lines, steps, text: input))
    }

    /// (30 − μ)/σ = 1.2 multiplied out to 30 − μ = 1.2σ, where a letter is only on the bottom.
    private static func cleared(_ l: Expr, _ r: Expr) -> (l: Expr, r: Expr) {
        guard case .multiply(let factors) = Simplify.run(l), let under = factors.firstIndex(where: { if case .power(.symbol, .number(let n)) = $0 { n.integer == -1 } else { false } }), case .power(let letter, _) = factors[under], r.symbols.isEmpty else { return (l, r) }
        var top = factors
        top.remove(at: under)
        return (Simplify.run(Simplify.expand(.multiply(top))), .multiply([r, letter]))
    }

    /// T cos θ = 12 and T sin θ = 5: the two parts of something, and so its size and direction.
    private static func sizeAndAngle(_ equations: [String], _ wanted: [String], _ input: String) -> Problem? {
        var parts: [String: (Expr, String, String)] = [:]
        for equation in equations {
            guard let regex = Patterns.expression(pattern: #"^([A-Za-z]) ?(sin|cos) ?([θαβ]) ?= ?(\d+(?:\.\d+)?)$"#), let m = regex.firstMatch(in: equation, range: NSRange(equation.startIndex..., in: equation)) else { return nil }
            let groups = (1...4).compactMap { Range(m.range(at: $0), in: equation).map { String(equation[$0]) } }
            guard groups.count == 4, let value = PaperText.value(groups[3]), Paper.size(value) > 0 else { return nil }
            parts[groups[1]] = (value, groups[0], groups[2])
        }
        guard let c = parts["cos"], let s = parts["sin"], c.1 == s.1, c.2 == s.2, Set(wanted).isSubset(of: [c.1, c.2]) else { return nil }
        let size = Paper.worked((c.0 * c.0 + s.0 * s.0).squareRoot()), angle = atan2(Paper.size(s.0), Paper.size(c.0)) * 180 / .pi
        let first = Step("Square them and add", "sin²\(c.2) + cos²\(c.2) = 1, so \(c.2) goes.", [MathLine(.power(.symbol(c.1), .two), .add([.power(Paper.shown(c.0), .two), .power(Paper.shown(s.0), .two)])), MathLine(.symbol(c.1), Engine.presentNumber(size, decimals: false).0)])
        let second = Step("Divide the sine one by the cosine one", "\(c.1) goes, and sin ÷ cos is tan.", [MathLine(.symbol("tan \(c.2)"), .multiply([Paper.shown(s.0), .power(Paper.shown(c.0), .minusOne)])), MathLine(parts: [.symbol(c.2), .number(.real((angle * 100).rounded() / 100))], relation: "≈", suffix: "°")])
        let sizeLine = MathLine(.symbol(c.1), Paper.answer(size, decimals: false).value), angleLine = MathLine(parts: [.symbol(c.2), .number(.real((angle * 100).rounded() / 100))], relation: "≈", suffix: "°")
        if wanted == [c.1] { return Paper.told(c.1, [sizeLine], [first], text: input) }
        if wanted == [c.2] { return Paper.told(c.2, [angleLine], [second], text: input) }
        return Paper.told("\(c.1) and \(c.2)", [sizeLine, angleLine], [first, second], text: input)
    }

    /// What a letter is called when it's asked for in words.
    private static let quantities: [(said: String, letters: [String])] = [
        ("kinetic energy", ["KE", "E", "K"]), ("(?:gravitational )?potential energy", ["PE", "GPE", "E"]), ("interquartile range", ["IQR"]), ("mass", ["m"]), ("weight", ["W"]),
        ("(?:final )?(?:velocity|speed)", ["v"]), ("initial (?:velocity|speed)", ["u"]), ("acceleration", ["a"]), ("displacement|distance", ["s", "d"]), ("time(?: taken)?", ["t"]), ("(?:resultant )?force", ["F"]),
        ("momentum", ["p"]), ("tension", ["T"]), ("pressure", ["P", "p"]), ("density", ["ρ", "D", "d"]), ("(?:coefficient of friction)", ["μ"]), ("(?:normal )?reaction", ["R", "N"]),
    ]

    /// Numbers in an expression as decimals where they stop.
    static func shown(_ expr: Expr) -> Expr {
        switch expr {
        case .number: Paper.shown(expr)
        case .add(let terms): .add(terms.map(shown))
        case .multiply(let factors): .multiply(factors.map(shown))
        case .power(let base, let exponent): .power(shown(base), exponent)
        case .function(let name, let inside): .function(name, shown(inside))
        default: expr
        }
    }

    /// One equation in one letter: its value, or both where a square root or a quadratic gives two that make sense.
    /// (`called`: what the letter is in the question, where another one stands for it here.)
    static func solve(_ l: Expr, _ r: Expr, _ letter: String, isWanted: Bool, called: String? = nil) -> (values: [Expr], steps: [Step])? {
        let X = Expr.symbol(letter), n = called ?? letter
        // On its own already.
        for (one, other) in [(l, r), (r, l)] where one == X && other.symbols.isEmpty {
            let value = Paper.worked(other)
            guard Paper.size(value).isFinite else { return nil }
            return ([value], [Step("Work it out", "", [MathLine(X, Engine.presentNumber(value, decimals: true).0, relation: value.number == nil ? "≈" : "=")])])
        }
        // (An angle inside a sine is another kind of question.)
        guard !hasLetterInFunction(l, letter), !hasLetterInFunction(r, letter) else { return nil }
        // (Roots from sines and cosines are collected, so that they don't pile up.)
        func neat(_ e: Expr) -> Expr { let value = Paper.worked(e); return value.number == nil ? TrigValues.tidy(Simplify.run(Simplify.expand(value))) : value }
        func at(_ x: Expr) -> Expr { neat(l.substituting(letter, with: x) - r.substituting(letter, with: x)) }
        let f0 = at(.zero), f1 = at(.one), f2 = at(.two), f3 = at(.integer(3))
        let sizes = [f0, f1, f2, f3].map(Paper.size)
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-9 * max(1, abs(a), abs(b)) }
        func line(_ value: Expr) -> MathLine { MathLine(X, Engine.presentNumber(value, decimals: true).0, relation: value.number == nil ? "≈" : "=") }
        if sizes.allSatisfy(\.isFinite) {
            let second = sizes[2] - 2 * sizes[1] + sizes[0], next = sizes[3] - 2 * sizes[2] + sizes[1]
            if near(second, 0), near(next, 0) {
                // ax + b = 0.
                let a = neat(f1 - f0)
                guard !near(Paper.size(a), 0) else { return nil }
                let value = neat(-f0 / a)
                let move = MathLine(.multiply([shown(tidy(a)), X]), shown(tidy(Paper.worked(-f0))))
                return ([value], undoing(l, r, letter, n, a, Paper.size(a) < 0 ? MathLine(.multiply([shown(tidy(Paper.worked(-a))), X]), shown(tidy(f0))) : move, line(value)))
            }
            if near(second, next) {
                // ax² + bx + c = 0.
                let a = neat((f2 - .two * f1 + f0) * .half), b = neat(f1 - f0 - a), c = f0
                let D = neat(b * b - .integer(4) * a * c)
                guard Paper.size(D) >= -1e-12 else { return nil }
                let root = D.squareRoot(), values = [Paper.worked((root - b) / (.two * a)), Paper.worked((-root - b) / (.two * a))]
                let sorted = values.sorted { Paper.size($0) < Paper.size($1) }
                if near(Paper.size(b), 0) {
                    let square = neat(-c / a)
                    let positive = Paper.worked(square.squareRoot()), isOpen = ["x", "y", "z"].contains(letter)
                    let isAlone = [l, r].contains(.power(X, .two)), steps = [Step(isAlone ? "Work out the other side" : "Get \(n)² on its own", isAlone ? order : isProduct(l, r, letter) ? "Work out what multiplies \(n)², then divide both sides by it." : "Undo any adding or subtracting first, then divide by the number in front of \(n)².", [MathLine(.power(X, .two), shown(tidy(square)))]), Step("Take the square root", isOpen ? "It can be positive or negative." : "The positive one is what's wanted for a size.", isOpen ? [positive, Paper.worked(-positive)].map(line) : [line(positive)])]
                    return (isOpen ? [positive, Paper.worked(-positive)] : [positive], steps)
                }
                // A time can't be negative.
                let kept = letter == "t" ? sorted.filter { Paper.size($0) >= -1e-12 } : sorted
                guard !kept.isEmpty else { return nil }
                let isDouble = near(Paper.size(sorted[0]), Paper.size(sorted[1]))
                let equation = MathLine(.add([.multiply([shown(tidy(a)), .power(X, .two)]), .multiply([shown(tidy(b)), X]), shown(tidy(c))]), .zero)
                let steps = [Step("Make it a quadratic equal to 0", "Move everything to one side, doing the same to both.", [equation]), Step("Solve the quadratic", "Factorise it, or use the quadratic formula." + (kept.count < 2 && !isDouble ? " A time can't be negative, so only one of its answers fits." : ""), (isDouble ? [sorted[0]] : kept).map(line))]
                return (isDouble ? [sorted[0]] : kept, steps)
            }
        }
        // c + d/x = 0.
        let g1 = Paper.size(at(.one)), g2 = Paper.size(at(.half)), g3 = Paper.size(at(.fraction(1, 3)))
        if [g1, g2, g3].allSatisfy(\.isFinite), near(g3 - g2, g2 - g1), !near(g2, g1) {
            let d = Paper.worked(at(.half) - at(.one)), c = Paper.worked(at(.one) - d)
            guard Paper.size(c) != 0 else { return nil }
            let value = Paper.worked(-d / c)
            let size = Paper.worked(Paper.size(c) < 0 ? -c : c), top = Paper.worked(Paper.size(c) < 0 ? d : -d)
            guard size != .one else { return ([value], [Step("Multiply both sides by \(n)", "This brings \(n) up from the bottom.", [line(value)])]) }
            return ([value], [Step("Multiply both sides by \(n)", "This brings \(n) up from the bottom.", [MathLine(.multiply([shown(tidy(size)), X]), shown(tidy(top)))]), dividing(size, n, line(value))])
        }
        return nil
    }

    /// The moves that leave a letter on its own, where it isn't squared or on the bottom: `move` is ax = b, and `end` what x is.
    private static func undoing(_ l: Expr, _ r: Expr, _ letter: String, _ n: String, _ a: Expr, _ move: MathLine, _ end: MathLine) -> [Step] {
        let size = Paper.worked(Paper.size(a) < 0 ? -a : a), isOne = abs(Paper.size(size) - 1) < 1e-9
        guard isProduct(l, r, letter) else {
            // 11 = 2y + 3: the 3 goes first, then the 2.
            let side = l.contains(letter) ? l : r, isOneSided = l.contains(letter) != r.contains(letter), isPositive = Paper.size(side == l ? a : -a) > 0
            if isOneSided, isPositive, case .add(let parts) = side, let term = parts.first(where: { $0.contains(letter) }), isProduct(term, .zero, letter), parts.filter({ $0.contains(letter) }).count == 1 {
                let added = Paper.worked(Simplify.add(parts.filter { !$0.contains(letter) })), by = Format.text(shown(tidy(Paper.size(added) < 0 ? Paper.worked(-added) : added)))
                if Paper.size(added) != 0, by.count <= 7 {
                    let title = Paper.size(added) > 0 ? "Subtract \(by) from both sides" : "Add \(by) to both sides"
                    // (The 3 of 3a is there to be read. The 8 of ½ × a × 4² isn't yet.)
                    let isSeen = factors(term).filter { !$0.contains(letter) }.allSatisfy { $0.number?.integer != nil } && factors(term).count == 2
                    return isOne ? [Step(title, "That leaves \(n) on its own.", [end])] : [Step(title, "That leaves \(isSeen ? Format.text(.multiply([shown(tidy(size)), .symbol(n)])) : "the \(n) term") on its own.", [move]), dividing(size, n, end)]
                }
            }
            // Something else is added to it, or it's in a bracket or on both sides.
            if isOne { return [Step("Get \(n) on its own", "Undo what's been done to \(n), one thing at a time, doing the same to both sides.", [end])] }
            return [Step("Get the \(n) term on its own", "Undo the adding and subtracting, doing the same to both sides. Multiply out any brackets first.", [move]), dividing(size, n, end)]
        }
        let isLeft = l.contains(letter), other = isLeft ? r : l, front = Paper.worked(isLeft ? a : -a)
        let numbers = factors(isLeft ? l : r).filter { !$0.contains(letter) }, isPlain = other.number != nil
        // x/4 = 9, tan 38° = h/25
        if numbers.count == 1, case .power(let under, .number(let power)) = numbers[0], power.integer == -1, under.number != nil || under.containsTrig, Format.text(shown(under)).count <= 9 { return [Step("Multiply both sides by \(Format.text(shown(under)))", "This undoes the ÷ \(Format.text(shown(under))).", [end])] }
        // P cos 30° = 20
        if numbers.count == 1, isPlain, case .function = numbers[0] { return [Step("Divide both sides by \(Format.text(shown(numbers[0])))", "\(n) is multiplied by \(Format.text(shown(numbers[0]))), so dividing undoes it.", [end])] }
        if abs(Paper.size(front) - 1) < 1e-9 { return [Step("Work out the numbers", order, [end])] }
        // 230 = I × 46
        if numbers.count == 1, isPlain { return [dividing(front, n, end)] }
        let how = [isPlain ? nil : "Work out the side without \(n).", numbers.count > 1 ? "Multiply together the numbers that go with \(n)." : nil].compactMap { $0 }.joined(separator: " ")
        return [Step("Work out the numbers first", how, [MathLine(.multiply([shown(tidy(front)), .symbol(letter)]), shown(tidy(Paper.worked(other))))]), dividing(front, n, end)]
    }

    private static let order = "Do the powers first, then multiply and divide, then add and subtract."

    private static func factors(_ e: Expr) -> [Expr] { if case .multiply(let parts) = e { parts.flatMap(factors) } else { [e] } }

    private static func dividing(_ size: Expr, _ n: String, _ end: MathLine) -> Step {
        let by = Format.text(shown(tidy(size)))
        // (0.8660254038 is the number in front, and nobody would say it.)
        guard by.count <= 7 else { return Step("Divide by the number in front of \(n)", "\(n) is multiplied by it, so dividing both sides undoes it.", [end]) }
        return Step("Divide both sides by \(by)", "\(n) is multiplied by \(by), so dividing undoes it.", [end])
    }

    /// Whether the letter's side is only it and numbers multiplied together, with a number on the other: 6000 = 150V.
    private static func isProduct(_ l: Expr, _ r: Expr, _ letter: String) -> Bool {
        guard l.contains(letter) != r.contains(letter) else { return false }
        return factors(l.contains(letter) ? l : r).allSatisfy { factor in
            if !factor.contains(letter) { return true }
            if case .power(.symbol, let power) = factor { return power.number != nil }
            return factor == .symbol(letter)
        }
    }

    private static func tidy(_ value: Expr) -> Expr { value.number == nil ? Engine.presentNumber(value, decimals: true).0 : value }

    private static func hasLetterInFunction(_ expr: Expr, _ letter: String) -> Bool {
        switch expr {
        case .function(_, let inside): inside.contains(letter)
        case .add(let parts), .multiply(let parts): parts.contains { hasLetterInFunction($0, letter) }
        case .power(let base, let exponent): hasLetterInFunction(base, letter) || exponent.contains(letter)
        default: false
        }
    }
}
