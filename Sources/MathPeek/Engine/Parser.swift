import Foundation

struct Equation: Hashable, Sendable {
    var left: Expr
    var right: Expr
}

/// What to do with what was read.
enum ProblemKind: Sendable {
    /// Numbers only: work it out.
    case evaluate(Expr)
    case simplify(Expr)
    case expand(Expr)
    case factorise(Expr)
    /// Equations, and which letters to find (empty: work it out).
    case solve([Equation], unknowns: [String])
    case differentiate(Expr, variable: String, order: Int)
    case integrate(Expr, variable: String, from: Expr?, to: Expr?)
    /// A formula and values for its letters: 3x + 2 when x = 4.
    case substitute(Expr, values: [String: Expr])
    /// What's left over when a whole number is divided by another: 2^2026 + 3^2026 mod 13.
    case remainder(Expr, modulus: Int)
    /// The first terms of a sequence, to find its nth term.
    case sequence([Expr])
    /// A diagram read from a picture, and the angle or side of it to find.
    case diagram(Diagram, find: String)
    /// A question in words whose answer isn't one sum: a table of values, shares of a ratio.
    /// The working is in the problem's lead.
    case worded(question: String, answers: [MathLine])
}

struct Problem: Sendable {
    var kind: ProblemKind
    /// The problem as one line of text, which the learning view lets you edit.
    var text: String
    /// Whether the numbers were written as decimals, so the answer should be too.
    var usesDecimals: Bool
    /// Degrees or radians, if the problem says (° or π).
    var angles: AngleUnit?
    /// What a derivative is called where it isn't dy/dx: ds/dt, f′(x).
    var derivativeName: String?
    /// What goes beside an answer worked out from a question in words.
    var aside: Aside?
    /// The answer already written after =, as in "12 × 7.5 = 90", to check.
    var writtenAnswer: Expr?
    /// That answer as it's written, where it has more to it than its number: "36 W", "80%".
    var writtenText: String?
    /// Steps that come before the working: how a question in words became this maths.
    var lead: [Step] = []
    /// The answer is the number of a term in a sequence: a positive whole number.
    var wantsTermNumber = false
    /// "c² = 165.78 − 68.89 =" or "cos X = 4 ÷ 11 =": what's being worked out on the way to
    /// a letter, so the letter can be given too.
    var undo: Undo?
    /// What the answer is measured in, for a sum written with units or money.
    var unit: Quantities.Unit?
    /// The angles a trig equation is to be solved over, and how they're to be given.
    var trig: TrigAsk?
    /// For a question in words: the answer as a decimal, and something worth knowing about it.
    var approximation: String?
    var note: String?
    /// Its answers all go together (R and α), not one or the other.
    var isTogether = false
    /// Every number and word of the question is in it, so a piece of its maths worked out by itself isn't another answer.
    var isWholeQuestion = false
}

/// A square, a cube, or a sin, cos or tan of a letter, worked out as a number on the way to the letter.
struct Undo: Sendable {
    var name: String
    var power = 1
    var function: String?
}

/// Reads a problem written as text: "12 × (3 + 4.5)", "h/6 + 2h/9", "solve x² − 5x + 6 = 0",
/// "d/dx x² sin x", "∫ 2x dx from 0 to 3", "3x + 2 when x = 4". Nil if it isn't maths.
enum Parser {
    private static let parsed = Memo<Problem?>()

    static func problem(_ input: String) -> Problem? {
        parsed.value(for: (MathSettings.eIsLetter ? "e " : "") + input) {
            MathSettings.$eIsLetter.withValue(MathSettings.eIsLetter || AlgebraReading.isEALetter(in: input)) { parse(input) }
                .flatMap { isOfUnknownFunction($0, input) ? nil : $0 }.map(inRadians)
        }
    }

    /// x = cos x has an x that's a number as well as an angle, which only makes sense in radians.
    private static func inRadians(_ problem: Problem) -> Problem {
        guard problem.angles == nil, case .solve(let equations, _) = problem.kind else { return problem }
        var angles: Set<String> = [], numbers: Set<String> = []
        func visit(_ e: Expr) {
            switch e {
            case .symbol(let name): numbers.insert(name)
            case .add(let parts), .multiply(let parts): parts.forEach(visit)
            case .power(let base, let exponent): visit(base); visit(exponent)
            case .function(let function, let inside): if function.takesAngle { angles.formUnion(inside.symbols) } else { visit(inside) }
            default: break
            }
        }
        for equation in equations { visit(equation.left); visit(equation.right) }
        guard !angles.isDisjoint(with: numbers) else { return problem }
        var changed = problem
        changed.angles = .radians
        return changed
    }

    /// "3f(x) − 12f⁻¹(x)": f of x, not f times x, and there's no saying what it comes to without
    /// knowing f.
    private static func isOfUnknownFunction(_ problem: Problem, _ input: String) -> Bool {
        switch problem.kind {
        case .evaluate, .simplify:
            // ("f(x) = 2^x. Find f(−3)" says what it is.)
            let named = Set(input.indices.filter { "fgh".contains(input[$0]) && input[input.index(after: $0)...].first == "(" }.map { input[$0] })
            if !named.isEmpty, named.allSatisfy({ input.range(of: "(?<![A-Za-z])\($0)\\([a-z]\\) ?=[^=]+[.,;⏎\n]", options: .regularExpression) != nil }) { return false }
            return input.range(of: #"(?<![A-Za-z])[fgh](?:(?:\^\(?[-−]1\)?|⁻¹) ?\([a-z0-9]+\)|\(x\))|(?<![A-Za-z])[fg]\(\d+\)"#, options: .regularExpression) != nil
        case .solve:
            return input.range(of: #"(?<![A-Za-z])[fgh](?:\^\(?[-−]1\)?|⁻¹) ?\("#, options: .regularExpression) != nil
        default:
            return false
        }
    }

    /// "√(6)1/4", √6¼ with the end of its bar missed: a number and its fraction with nothing
    /// between them are one number, all of it under the root.
    private static func rooted(_ input: String) -> String {
        guard input.contains("√") else { return input }
        return input.replacingOccurrences(of: #"√ ?(?:\((\d+)\)|(\d+)) ?(?:(?<=\)) ?(\d)/(\d)(?![\d.])|([½¼¾⅓⅔]))"#, with: "√($1$2 $3/$4$5)", options: .regularExpression)
            .replacingOccurrences(of: #" /([½¼¾⅓⅔])\)"#, with: "$1)", options: .regularExpression)
    }

    private static func parse(_ input: String) -> Problem? {
        // (A question on differentiation that couldn't be made out isn't a sum with a d in it.)
        if Differentiation.refuses(input) { return nil }
        // ("2 . 5%", a point set wide in type where every character is as wide as the next; "15% of£48")
        let input = rooted(input).replacingOccurrences(of: #",? and (?:round|give) your answer to (?=the nearest)"#, with: ". Round your answer to ", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=\d) \. (?=\d)"#, with: ".", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=[\d%⅓⅔½¼¾ ])of(?=[£$€\d])"#, with: "of ", options: .regularExpression)
        var text = normalize(input)
        guard !text.isEmpty else { return nil }
        let display = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let usesDecimals = text.range(of: #"\d\.\d"#, options: .regularExpression) != nil
        // (π in a trig function is an angle in radians. In "π × 5²" it's only a number.)
        let angles: AngleUnit? = text.contains("°") ? .degrees
            : (text.range(of: #"(?:sin|cos|tan|sec|cot|csc)\w*(?:\^\S+)?\s*\(?[^()=]*(?:π|pi)|d[a-z]?\s*/\s*d[a-z]|∫"#, options: .regularExpression) != nil
               || (text.range(of: #"sin|cos|tan"#, options: .regularExpression) != nil && text.range(of: #"π|pi"#, options: .regularExpression) != nil) ? .radians : nil)
        func make(_ kind: ProblemKind) -> Problem {
            Problem(kind: kind, text: display, usesDecimals: usesDecimals, angles: angles)
        }

        // Trig equations with their range, exact values, radians.
        switch WordedTrig.read(input) {
        case .answer(let problem): return problem
        case .refused: return nil
        case nil: break
        }
        // A-level algebra in words: "Find the remainder when …", "Express … in partial fractions".
        if let pure = Pure.problem(input) { return pure }

        // Statistics and mechanics.
        switch ALevel.read(input) {
        case .answer(let problem): return problem
        case .refused: return nil
        case nil: break
        }

        // Questions in words about sequences: "The nth term is an² + bn. The 2nd term is 2 …"
        if let sequence = WordProblems.problem(input) { return sequence }
        // Integrals have a reader of their own, limits and all. One it can't read isn't read any other way.
        if case .nothing? = CalculusQuestions.read(input) { return nil }
        if input.contains("∫") { return IntegralReading.problem(input) }

        // "100% − 35%", "8 + □ = 15", "24 × 5 = 12 × 10 ="
        if let line = SumLines.problem(display) { return line }
        // "P(red) = 3/10", "Mean = 36 ÷ 5", "£1.80 ÷ 250 ml"
        if let line = NamedLines.problem(display) { return line }

        // "£3.50 × 4", "26 cm + 9 cm": worked out in numbers, and the answer given its unit.
        // ("Calculate" and "Evaluate" come with their sum, and aren't one of its amounts.)
        switch Quantities.line(display.replacingOccurrences(of: #"^(?:calculate|evaluate|compute|work out|find)(?: the value of)?\s*:?\s+(?=[-−(£$€√\d])"#, with: "", options: [.regularExpression, .caseInsensitive])) {
        case .sum(let sum)?:
            guard let expr = expression(sum.text), expr.symbols.isEmpty else { return nil }
            var problem = make(.evaluate(expr))
            problem.unit = sum.unit
            problem.usesDecimals = true
            if let written = sum.written {
                problem.writtenAnswer = .number(.real(written.value))
                problem.writtenText = written.text
            }
            return problem
        // (The letters of "V = 12 V" are a name and a unit, not unknowns.)
        case .told?: return nil
        case nil: break
        }

        // Letters of other alphabets (ą, ł, ś, ț) are what text recognition writes where it can't
        // make out a character, usually at the edge of a picture: the maths isn't all there.
        if text.contains(where: { $0.isLetter && !$0.isASCII && lookalikes[$0] == nil && !$0.unicodeScalars.allSatisfy({ (0x370...0x3FF).contains($0.value) }) }) {
            return nil
        }

        // x² : (3x + 5) = 1 : 2: two ratios that are equal, so multiply across.
        if text.contains(":"), let regex = Patterns.expression(pattern: #"^(?:solve |given that |given )?([^:=]+):([^:=]+)=([^:=]+):([^:=?]+?)[.? ]*$"#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) {
            let sides = (1...4).compactMap { Range(match.range(at: $0), in: text).flatMap { expression(String(text[$0])) } }
            // (With one unknown: "a : b = 4 : 3" says how two amounts compare, and isn't an equation to solve.)
            if sides.count == 4, sides.reduce(Set<String>(), { $0.union($1.symbols) }).count == 1 {
                let left = Expr.multiply([sides[0], sides[3]]), right = Expr.multiply([sides[1], sides[2]])
                var problem = make(.solve([Equation(left: left, right: right)], unknowns: []))
                problem.lead = [Step("Multiply across", "Two ratios that are equal: a : b = c : d means a × d = b × c.", [MathLine(left, right)])]
                return problem
            }
        }

        // "2^10 mod 7", "the remainder when 2^10 is divided by 7"
        if let parts = remainderParts(text), let dividend = expression(parts.dividend),
           let modulus = Int(parts.modulus), modulus >= 2 {
            return make(.remainder(dividend, modulus: modulus))
        }

        // A full stop or question mark at the end isn't maths.
        while let last = text.last, "?. ".contains(last) { text.removeLast() }
        // "2 sin x = −1 for 0° ≤ x ≤ 360°": the range a trig equation is to be solved over,
        // where it's the one the answers are given in anyway. (Any other range is left, and
        // the equation with it: its answers would be other ones.)
        if text.range(of: #"\b(?:sin|cos|tan)\b"#, options: .regularExpression) != nil,
           let range = text.range(of: #"\s*,?\s*(?:for|where|in the range|given that)?\s*0 ?°?\s*(?:≤|<|⩽|<=)\s*[a-zθ] ?°?\s*(?:≤|<|⩽|<=)\s*360 ?°?$"#, options: [.regularExpression, .caseInsensitive]) {
            text.removeSubrange(range)
        }

        // Words that lead up to the problem ("What is", "Find the"), then the instruction, if
        // there is one, then words that go with it ("fully", "and simplify").
        func take(_ words: [String]) -> String? {
            let lower = text.lowercased()
            for word in words where lower == word || lower.hasPrefix(word + " ") || lower.hasPrefix(word + ":") {
                text = String(text.dropFirst(word.count)).trimmingCharacters(in: CharacterSet(charactersIn: " :"))
                return word
            }
            return nil
        }
        let leadIns = ["rationalise the denominator and simplify", "rationalize the denominator and simplify", "rationalise the denominator of", "rationalize the denominator of",
                       "rationalise the denominator", "rationalize the denominator", "rationalise", "rationalize",
                       "find the value of", "what is the value of", "work out the value of", "calculate the value of",
                       "what is", "what's", "find", "calculate", "work out", "evaluate", "compute", "determine",
                       "write down", "please", "the value of", "the", "hence"]
        while take(leadIns) != nil {}
        var command = take(["solve", "simplify", "expand and simplify", "expand", "factorise", "factorize", "factor",
                            "differentiate", "derivative of", "integrate", "integral of"]) ?? ""
        if command == "expand and simplify" { command = "expand" }
        if !command.isEmpty {
            while take(["fully", "completely", "the following", "the expression", "the simultaneous equations",
                        "simultaneous equations", "simultaneously", "the pair of equations", "the equations", "the equation",
                        "equations", "the brackets", "and simplify", "the", "each of", "these"]) != nil {}
        }
        var unknowns: [String] = []
        // "Solve for x: 5x − 2 = 13"
        if command == "solve", let range = text.range(of: #"^for\s+[a-zA-Zα-ω]\s*[:,]\s*"#, options: .regularExpression) {
            unknowns = [String(text[range].dropFirst(3).first { $0.isLetter }!)]
            text = String(text[range.upperBound...])
        }

        // "f(x) = 3x + 2. Find f(4)", "Given that f(x) = x² − 3, find x when f(x) = 6"
        if let regex = Patterns.expression(pattern: #"^(?:given\s+(?:that\s+)?)?([a-zA-Z])\s*\(\s*([a-zA-Z])\s*\)\s*=\s*(.+?)[.;,]\s+(.+)$"#, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let nameRange = Range(match.range(at: 1), in: text), let variableRange = Range(match.range(at: 2), in: text),
           let bodyRange = Range(match.range(at: 3), in: text), let restRange = Range(match.range(at: 4), in: text),
           let body = expression(String(text[bodyRange])) {
            let name = NSRegularExpression.escapedPattern(for: String(text[nameRange])), variable = String(text[variableRange])
            let rest = String(text[restRange]).replacingOccurrences(
                of: #"^(?i)(find|work out|calculate|evaluate|what is|write down|solve|hence)\s+(the value of\s+)?(\#(variable)\s+(when|if|given that)\s+)?"#,
                with: "", options: .regularExpression)
            let call = "^" + name + #"\s*\((.+)\)"#
            if rest.range(of: call + "$", options: .regularExpression) != nil,
               let open = rest.firstIndex(of: "("), let value = expression(String(rest[rest.index(after: open)...].dropLast())) {
                return make(.substitute(body, values: [variable: value]))
            }
            if let equals = rest.range(of: call + #"\s*=\s*"#, options: .regularExpression),
               let value = expression(String(rest[equals.upperBound...])) {
                return make(.solve([Equation(left: body, right: value)], unknowns: [variable]))
            }
        }

        // "… when x = 4, y = 2"
        if let range = text.range(of: #"\s+(when|if|where|for)\s+[a-zA-Zα-ω]\s*=.*$"#, options: .regularExpression) {
            let assignments = text[range].replacingOccurrences(of: #"^\s+(when|if|where|for)\s+"#, with: "", options: .regularExpression)
            text = String(text[..<range.lowerBound])
            var values: [String: Expr] = [:]
            for assignment in assignments.split(whereSeparator: { $0 == "," || $0 == ";" }) {
                let sides = assignment.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                guard sides.count == 2, sides[0].count == 1, let value = expression(sides[1]) else { return nil }
                values[sides[0]] = value
            }
            // "y when x = 10" has no x to put 10 into: it's the end of a longer question.
            // (Nor is dy/dx when x = 2 a sum in d, x and y; and with a letter left over there's no number to give.)
            guard let formula = expression(text), !values.isEmpty, !formula.symbols.isEmpty, formula.symbols.isSubset(of: values.keys),
                  text.range(of: #"(?<![A-Za-z])d\s?[A-Za-zθ]?\s*/\s*d\s?[A-Za-zθ]"#, options: .regularExpression) == nil else { return nil }
            return make(.substitute(formula, values: values))
        }

        // "solve … for x"
        if let range = text.range(of: #"\s+for\s+[a-zA-Zα-ω](\s*(,|and)\s*[a-zA-Zα-ω])*$"#, options: .regularExpression) {
            let list = text[range].replacingOccurrences(of: #"^\s+for\s+"#, with: "", options: .regularExpression)
            unknowns = list.replacingOccurrences(of: "and", with: ",").split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count == 1 }
            text = String(text[..<range.lowerBound])
        }
        // "… with respect to x"
        var respectTo: String?
        if let range = text.range(of: #"\s*(with respect to|wrt|w\.r\.t\.)\s*[a-zA-Z]$"#, options: .regularExpression) {
            respectTo = text[range].last.map(String.init)
            text = String(text[..<range.lowerBound])
        }

        // Integrals: "∫ … dx", "∫ … dx from a to b", "integrate …"
        if text.hasPrefix("∫") || command == "integrate" || command == "integral of" {
            var body = text.hasPrefix("∫") ? String(text.dropFirst()) : text
            var from: Expr?, to: Expr?
            if let range = body.range(of: #"\s+(from|between)\s+.+\s+(to|and)\s+.+$"#, options: .regularExpression) {
                let limits = body[range].replacingOccurrences(of: #"^\s+(from|between)\s+"#, with: "", options: .regularExpression)
                let parts = limits.components(separatedBy: CharacterSet.whitespaces).joined(separator: " ")
                    .components(separatedBy: #" to "#)
                let pair = parts.count == 2 ? parts : limits.components(separatedBy: " and ")
                guard pair.count == 2, let a = expression(pair[0]), let b = expression(pair[1]) else { return nil }
                (from, to) = (a, b)
                body = String(body[..<range.lowerBound])
            } else if let range = body.range(of: #"^_\(?([^\^\s)]+)\)?\^\(?([^\s)]+)\)?"#, options: .regularExpression) {
                // ∫_0^3
                let limits = body[range].dropFirst()
                let parts = limits.split(separator: "^", maxSplits: 1).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "()")) }
                guard parts.count == 2, let a = expression(parts[0]), let b = expression(parts[1]) else { return nil }
                (from, to) = (a, b)
                body = String(body[range.upperBound...])
            }
            var variable = respectTo
            if let range = body.range(of: #"\s*d\s*([a-zA-Zθ])\s*$"#, options: .regularExpression) {
                variable = String(body[range].last!)
                body = String(body[..<range.lowerBound])
            }
            guard let integrand = expression(body) else { return nil }
            let chosen = variable ?? mainVariable(integrand.symbols) ?? "x"
            return make(.integrate(integrand, variable: chosen, from: from, to: to))
        }

        // Derivatives: "d/dx …", "d²y/dx²", "differentiate …"
        var order = 1
        var derivativeOf: String?
        if let range = text.range(of: #"^d(\^?\(?2\)?|²)?\s*[a-zA-Z]?\s*/\s*d\s*([a-zA-Z])(\^?\(?2\)?|²)?"#, options: .regularExpression) {
            let head = String(text[range])
            if head.contains("2") || head.contains("²") { order = 2 }
            derivativeOf = head.filter(\.isLetter).last.map(String.init)
            text = String(text[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        }
        if derivativeOf != nil || command == "differentiate" || command == "derivative of" {
            // "y = x² + 1, dy/dx" style is handled by statements below; here the expression follows.
            if let expr = expression(text) {
                let variable = derivativeOf ?? respectTo ?? mainVariable(expr.symbols) ?? "x"
                return make(.differentiate(expr, variable: variable, order: order))
            }
        }

        // Statements: equations or expressions, one per line or separated by ; or a comma.
        let statements = text.split(whereSeparator: { $0 == ";" || $0 == "\n" })
            .flatMap { piece -> [Substring] in
                // Several equations on a line, with commas or "and" between them.
                guard piece.filter({ $0 == "=" }).count > 1 else { return [piece] }
                return piece.replacingOccurrences(of: #"\s+and\s+"#, with: ",", options: .regularExpression)
                    .split(separator: ",").map { Substring($0) }
            }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !statements.isEmpty else { return nil }

        // "y = x³ + 2x" followed by "dy/dx", or "f(x) = …" followed by "f'(x)".
        if statements.count == 2, let definition = definition(statements[0]),
           statements[1].range(of: #"^(d\s*[a-zA-Z]\s*/\s*d\s*[a-zA-Z]|[a-zA-Z]'(\([a-zA-Z]\))?)$"#, options: .regularExpression) != nil {
            return make(.differentiate(definition.body, variable: definition.variable ?? mainVariable(definition.body.symbols) ?? "x", order: 1))
        }

        // A quantity with its numbers put in, as science and worksheets set it out: "Ep = 15 × 9.8
        // × 1.2 =", "Speed = 120 ÷ 2.5", "W = 40 × 2.5 = ?". The name on the left is one thing,
        // not letters multiplied (Ep isn't E × p), and what's asked is the value of the right.
        if statements.count == 1, command.isEmpty, let named = namedQuantity(statements[0]) {
            var problem = make(.evaluate(named.value))
            problem.writtenAnswer = named.written
            problem.writtenText = percentWritten(display)
            problem.undo = named.undo
            return problem
        }

        var equations: [Equation] = []
        var lone: Expr?
        for statement in statements {
            if let definition = definition(statement), statements.count == 1, definition.variable != nil {
                return make(.simplify(definition.body))
            }
            let sides = statement.split(separator: "=", omittingEmptySubsequences: false).map(String.init)
            if sides.count == 1 {
                guard let expr = expression(sides[0]), statements.count == 1 else { return nil }
                lone = expr
            } else {
                // "12 × 3 =" or "x + 1 = ?" asks for the left side.
                let right = sides.dropFirst().joined(separator: "=").trimmingCharacters(in: .whitespaces)
                if right.isEmpty || right == "?" {
                    guard let expr = expression(sides[0]) else { return nil }
                    lone = expr
                    continue
                }
                guard sides.count == 2, let left = expression(sides[0]), let rightExpr = expression(right) else { return nil }
                // Numbers on both sides: the right is an answer to check, not an equation to solve.
                if statements.count == 1, left.symbols.isEmpty, rightExpr.symbols.isEmpty {
                    var problem = make(.evaluate(left))
                    problem.writtenAnswer = rightExpr
                    problem.writtenText = percentWritten(display)
                    return problem
                }
                equations.append(Equation(left: left, right: rightExpr))
            }
        }
        if let lone {
            switch command {
            case "expand": return make(.expand(lone))
            case "factorise", "factorize", "factor": return make(.factorise(lone))
            case "solve" where lone.symbols.isEmpty: return nil
            case "solve": return make(.solve([Equation(left: lone, right: .zero)], unknowns: unknowns))
            default: return make(lone.symbols.isEmpty ? .evaluate(lone) : .simplify(lone))
            }
        }
        guard !equations.isEmpty else { return nil }
        // "y = 2x + 3" just defines y: tidy up its right-hand side.
        if equations.count == 1, command.isEmpty, unknowns.isEmpty, case .symbol(let name) = equations[0].left,
           !equations[0].right.contains(name), equations[0].right.symbols.count >= 1 {
            return make(.simplify(equations[0].right))
        }
        return make(.solve(equations, unknowns: unknowns))
    }

    /// "80%" from "56/70 × 100 = 80%", where the answer that's written is a percentage.
    private static func percentWritten(_ line: String) -> String? {
        guard let last = line.split(separator: "=").last?.trimmingCharacters(in: CharacterSet(charactersIn: " .")), last.hasSuffix("%") else { return nil }
        return last
    }

    /// A question about a remainder, however it's worded: what's divided, what by, and where
    /// in the text the question is.
    static func remainderParts(_ text: String) -> (dividend: String, modulus: String, range: Range<String.Index>)? {
        let patterns = [
            #"remainder\s+(?:on|after|from|when)\s+dividing\s+(.+?)\s+by\s+(\d+)"#,
            #"remainder\s+(?:when|if|of)?\s*(.+?),?\s+(?:is\s+|are\s+|was\s+)?divided\s+by\s+(\d+)"#,
            #"(?:when|if)\s+(.+?)\s+is\s+divided\s+by\s+(\d+)[^.;]*?remainder"#,
            #"(?:^|(?<=[\s¦:]))([^¦a-zA-Z]*[\d)][^¦]*?)\s*\(?\s*\bmod(?:ulo)?\s+(\d+)\s*\)?"#,
        ]
        for pattern in patterns {
            guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let whole = Range(match.range, in: text), let dividend = Range(match.range(at: 1), in: text),
                  let modulus = Range(match.range(at: 2), in: text) else { continue }
            let trimmed = text[dividend].trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",:")))
            guard !trimmed.isEmpty else { continue }
            return (trimmed, String(text[modulus]), whole)
        }
        return nil
    }

    /// "Ep = 15 × 9.8 × 1.2 =": a name, then a sum in numbers with something to work out, then
    /// an = with nothing (or a ?, or the answer already written) after it. A name of two
    /// letters or more needs no = at the end: "Speed = 120 ÷ 2.5". A single letter does, since
    /// "v = 3 + 2 × 4" is already read as an equation with the same answer.
    /// Left open with an =, the name may be a square or a cube, or a sin, cos or tan of a letter:
    /// "c² = 165.78 − 68.89 =" is c² worked out on the way to c (Pythagoras), "cos X = 4 ÷ 11 ="
    /// is cos X on the way to the angle X. `undo` says what takes it back to the letter.
    static func namedQuantity(_ statement: String) -> (value: Expr, written: Expr?, undo: Undo?)? {
        let sides = statement.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard sides.count == 2 || sides.count == 3 else { return nil }
        var name = sides[0]
        var undo: Undo?
        // |a| = √(7² + 24²) is the size of a vector being worked out, not a modulus to take off. (|x| is one.)
        if sides.count == 2, name.range(of: #"^\|\s*(?:[a-wA-Z]|[A-Z]{2})\s*\|$"#, options: .regularExpression) != nil, let value = expression(sides[1]), value.symbols.isEmpty,
           hasWorkToDo(value) { return (value, nil, nil) }
        if sides.count == 3, sides[2].isEmpty {
            if let tail = name.range(of: #"\s*(?:\^\s*\(?\s*[23]\s*\)?|[²³])$"#, options: .regularExpression) {
                let power = name[tail].contains(where: { $0 == "3" || $0 == "³" }) ? 3 : 2
                name = String(name[..<tail.lowerBound])
                undo = Undo(name: name, power: power)
            } else if let match = name.range(of: #"^(?i:sin|cos|tan)(?:\s+|\s*\(\s*)[A-Za-zθα-ω]\s*\)?$|^(?:[Ss]in|[Cc]os|[Tt]an)[xyzθα-ωA-Z]$"#, options: .regularExpression), match == name.startIndex..<name.endIndex {
                let function = String(name.prefix(3)).lowercased()
                name = String(name.dropFirst(3).filter { $0.isLetter })
                undo = Undo(name: name, function: function)
            }
        }
        guard name.range(of: #"^[A-Za-zΑ-Ωα-ω][A-Za-zΑ-Ωα-ω]{0,11}(?:[0-9₀-₉]|_[a-z0-9])?$"#, options: .regularExpression) != nil,
              !mathsNames.contains(name.lowercased()) else { return nil }
        // (sin x, run together, is something to solve for, and not what a quantity is called. "Cost" is.)
        guard undo != nil || name.range(of: #"^(?:[Ss]in|[Cc]os|[Tt]an|[Ss]ec|[Cc]osec|[Cc]ot|[Ll]n|[Ll]og)h?[xyzθα-ωA-Z]$"#, options: .regularExpression) == nil else { return nil }
        let isOpen = sides.count == 3 && (sides[2].isEmpty || sides[2] == "?")
        guard name.count >= 2 || isOpen else { return nil }
        guard !sides[1].isEmpty, let value = expression(sides[1]), value.symbols.isEmpty, hasWorkToDo(value) else { return nil }
        // Something worked out with a sign, not a number written as a fraction: "Volume of a
        // cone = 1/3 πr²h" read as far as the 1/3 isn't a sum. (Left open with an =, a
        // division is one: "P = 240 / 12 =".)
        // (By here ÷ has become /: a whole number over a whole number is the fraction kind.)
        guard sides[1].contains(where: { "+-−×÷*/^²³√".contains($0) }) || isOpen,
              isOpen || sides[1].range(of: #"^\s*\d+\s*/\s*\d+\s*$"#, options: .regularExpression) == nil else { return nil }
        if sides.count == 3, !isOpen {
            guard let written = expression(sides[2]), written.symbols.isEmpty else { return nil }
            return (value, written, nil)
        }
        return (value, nil, undo)
    }

    /// Names that are maths in themselves, never the name of a quantity.
    private static let mathsNames: Set<String> = ["sin", "cos", "tan", "ln", "log", "exp", "sqrt", "pi", "abs", "mod", "dx", "dy"]

    /// Whether an expression has something to work out: not a number on its own.
    private static func hasWorkToDo(_ expr: Expr) -> Bool {
        if case .number = expr { return false }
        // −3 comes out as −1 × 3.
        if case .multiply(let factors) = expr, factors.allSatisfy({ if case .number = $0 { true } else { false } }), factors.contains(.minusOne), factors.count == 2 { return false }
        return true
    }

    /// "f(x) = x² + 1" or "y = …": the body, and the letter it's in.
    private static func definition(_ statement: String) -> (body: Expr, variable: String?)? {
        if let match = statement.range(of: #"^[a-zA-Z]\s*\(\s*[a-zA-Z]\s*\)\s*="#, options: .regularExpression) {
            let head = statement[match]
            let variable = head.filter(\.isLetter).dropFirst().first.map(String.init)
            guard let body = expression(String(statement[match.upperBound...])) else { return nil }
            return (body, variable)
        }
        if let match = statement.range(of: #"^[a-zA-Z]\s*="#, options: .regularExpression) {
            guard let body = expression(String(statement[match.upperBound...])) else { return nil }
            return (body, nil)
        }
        return nil
    }

    /// The letter to work in: x if it's there, then t, θ, and so on.
    static func mainVariable(_ symbols: Set<String>) -> String? {
        for preferred in ["x", "t", "θ", "y", "z", "n", "u", "v"] where symbols.contains(preferred) { return preferred }
        return symbols.sorted().first
    }

    // MARK: Expressions

    /// Parses one expression, or nil.
    static func expression(_ text: String) -> Expr? {
        guard let tokens = Tokenizer.tokens(normalize(text)), !tokens.isEmpty else { return nil }
        var parser = ExpressionParser(tokens: tokens)
        guard let expr = try? parser.parseAll() else { return nil }
        return expr
    }

    /// Cyrillic letters that text recognition sometimes reads instead of Latin ones: х for x.
    static let lookalikes: [Character: Character] = [
        "х": "x", "у": "y", "а": "a", "е": "e", "о": "o", "с": "c", "р": "p", "к": "k", "м": "m", "т": "t",
        "н": "h", "в": "b", "і": "i", "ј": "j", "Х": "X", "У": "Y", "А": "A", "В": "B", "Е": "E", "С": "C",
        "З": "3", "з": "3", "п": "π", "П": "π", "І": "I", "Ι": "I", "О": "O", "Т": "T", "Р": "P", "Н": "H", "К": "K", "М": "M",
        "ѕ": "s", "ԁ": "d", "ı": "i",
    ]

    /// Raised and lowered characters, and what each is at full size: 2ˣ, x⁻³, log₂, logₐ.
    static let superscripts: [Character: String] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9",
                                                    "⁺": "+", "⁻": "-", "⁽": "(", "⁾": ")", "ᐟ": "/", "ⁿ": "n", "ˣ": "x", "ʸ": "y", "ᶻ": "z", "ᵃ": "a", "ᵇ": "b",
                                                    "ᵏ": "k", "ᵐ": "m", "ᵖ": "p", "ʳ": "r", "ᵗ": "t"]
    static let subscripts: [Character: String] = ["₀": "0", "₁": "1", "₂": "2", "₃": "3", "₄": "4", "₅": "5", "₆": "6", "₇": "7", "₈": "8", "₉": "9",
                                                  "₊": "+", "₋": "-", "ₐ": "a", "ₓ": "x", "ₙ": "n", "ₖ": "k", "ₘ": "m", "ₚ": "p", "ₛ": "s", "ᵣ": "r", "ₜ": "t", "ᵢ": "i"]

    /// The fractions that are one character.
    static let vulgar: [Character: String] = ["½": "1/2", "⅓": "1/3", "⅔": "2/3", "¼": "1/4", "¾": "3/4", "⅕": "1/5", "⅖": "2/5", "⅗": "3/5", "⅘": "4/5", "⅙": "1/6", "⅚": "5/6",
                                              "⅐": "1/7", "⅛": "1/8", "⅜": "3/8", "⅝": "5/8", "⅞": "7/8", "⅑": "1/9", "⅒": "1/10"]

    /// Raised digits with a minus sign in front, as powers on the line: 10⁻³ is 10^(-3).
    static func raisedNegatives(_ input: String) -> String {
        guard input.contains("⁻"), let regex = Patterns.expression(pattern: #"⁻([⁰¹²³⁴⁵⁶⁷⁸⁹]+)(?![⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁽ᐟ\p{Lm}])"#) else { return input }
        let digits: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9"]
        var text = input
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let whole = Range(match.range, in: text), let power = Range(match.range(at: 1), in: text) else { continue }
            let written = String(text[power].map { digits[$0] ?? $0 })
            // (f⁻¹ and sin⁻¹ are looked for as ^-1.)
            text.replaceSubrange(whole, with: written.count == 1 ? "^-\(written)" : "^(-\(written))")
        }
        return text
    }

    /// Writes the many ways maths is typed or read in one way.
    static func normalize(_ input: String) -> String {
        var text = raisedNegatives(SumText.plain(input))
        // (The 5 of "Q5" in front of "15% of 60": a question's number, not something to multiply by.)
        text = text.replacingOccurrences(of: #"^\s*\d{1,2}\s+(?=\d+(?:\.\d+)?\s*%)"#, with: "", options: .regularExpression)
        // A whole number and then a fraction that's more than one, "4 5/2", isn't a mixed number: it's a power or a sign that wasn't read.
        if text.contains("/"), let regex = Patterns.expression(pattern: #"(?<![\d/.^,])\d+ +(\d+) ?/ ?(\d+)(?![\d.])"#) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let top = Range(match.range(at: 1), in: text), let bottom = Range(match.range(at: 2), in: text), let a = Int(text[top]), let b = Int(text[bottom]), a >= b, b < 100 else { continue }
                text.insert(contentsOf: SumText.unclear, at: top.lowerBound)
            }
        }
        // "16 000 000 ÷ 4 000", "5 000/250": numbers in groups of three on either side of a division.
        if text.contains("÷") || text.contains("/") { text = SumText.groupedInDivision(text) }
        // "3/4 ÷ 2/5" is one fraction divided by another, not 3 ÷ 4 ÷ 2 ÷ 5: beside a
        // division sign, a number over a number is kept together.
        if text.contains("÷") {
            // (A mixed number first: 2 1/3 ÷ 1 1/4 is two and a third divided by one and a quarter,
            // not 2 times a third.)
            text = text.replacingOccurrences(of: #"(?<![\d/.^])(\d+)\s+(\d+)\s*/\s*(\d+)(?![\d.])"#, with: "($1+$2/$3)", options: .regularExpression)
            text = text.replacingOccurrences(of: #"(?<![\d.)/^])(\d+)\s?/\s?(\d+)(?![\d.(/^]|\s?[a-zA-Z(])"#, with: "($1/$2)", options: .regularExpression)
            // 4√6 ÷ 2√2 is 4√6 over 2√2, and 6x ÷ 2x is 6x over 2x: a number written against
            // a root or a letter is one thing to divide by.
            text = text.replacingOccurrences(of: #"÷\s*(\d+(?:\.\d+)?\s?√\s?(?:\d+(?:\.\d+)?|\([^()]*\))|\d+(?:\.\d+)?(?!sin|cos|tan|log|ln|pi)(?:[a-zA-Z](?:\^\d+|[²³])?){1,3})(?![\w(^√²³])"#,
                                                with: "÷($1)", options: .regularExpression)
        }
        // 10⁻¹⁹, 10⁻³: a raised minus with its digits is one power. (⁻¹ and ⁻² by themselves are written below, as
        // sin⁻¹ and x⁻² are looked for that way.)
        if text.contains("⁻"), let regex = Patterns.expression(pattern: "⁻([⁰¹²³⁴⁵⁶⁷⁸⁹ˣⁿ]+)") {
            let digits: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "ⁿ": "n", "ˣ": "x"]
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let raised = Range(match.range(at: 1), in: text), !["¹", "²"].contains(String(text[raised])) else { continue }
                text.replaceSubrange(whole, with: "^(-" + String(text[raised].compactMap { digits[$0] }) + ")")
            }
        }
        text = AlgebraReading.withFractionsKeptWhole(text)
        let replacements: [(String, String)] = [
            ("×", "*"), ("✕", "*"), ("✖", "*"), ("∗", "*"), ("⋅", "*"), ("·", "*"),
            ("÷", "/"), ("∕", "/"), ("⁄", "/"),
            ("−", "-"), ("–", "-"), ("—", "-"), ("‒", "-"), ("﹣", "-"), ("－", "-"), ("＋", "+"),
            ("[", "("), ("]", ")"), ("{", "("), ("}", ")"),
            ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("\t", " "),
            ("**", "^"),
            ("≠", "!="), ("′", "'"), ("ʹ", "'"), ("’", "'"),
        ]
        for (from, to) in replacements { text = text.replacingOccurrences(of: from, with: to) }
        // (x⁻¹ and x⁻², where the power stops there: x⁻¹² is read with the other raised digits.)
        text = text.replacingOccurrences(of: #"⁻([¹²])(?![⁰¹²³⁴⁵⁶⁷⁸⁹ⁿ⁺⁻⁽ᐟ\p{Lm}])"#, with: "^-$1", options: .regularExpression)
            .replacingOccurrences(of: "^-¹", with: "^-1").replacingOccurrences(of: "^-²", with: "^-2")
        // (A Cyrillic п is π, unless the sum is about n: "(6п)/(n² + 5)" has an n misread.)
        if text.range(of: #"(?<![a-zA-Z])n(?![a-zA-Z])"#, options: .regularExpression) != nil {
            text = text.replacingOccurrences(of: "п", with: "n")
        }
        text = String(text.map { lookalikes[$0] ?? $0 })
        // A recurring decimal, as the reader writes one: rec(0.1,5) is 0.1555…, the exact
        // fraction it stands for.
        if text.contains("rec("), let regex = Patterns.expression(pattern: #"rec\((\d*)\.(\d*),(\d+)\)"#) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let before = Range(match.range(at: 1), in: text), let fixed = Range(match.range(at: 2), in: text),
                      let recurring = Range(match.range(at: 3), in: text), text[fixed].count + text[recurring].count <= 15,
                      let units = Int(text[before].isEmpty ? "0" : String(text[before])), let still = Int(text[fixed].isEmpty ? "0" : String(text[fixed])),
                      let turning = Int(text[recurring]) else { continue }
                let shift = Int(pow(10, Double(text[fixed].count))), nines = Int(pow(10, Double(text[recurring].count))) - 1
                text.replaceSubrange(whole, with: "(\((units * shift + still) * nines + turning)/\(shift * nines))")
            }
        }
        // 80 000 000 is eighty million: a big number is written in groups of three with gaps
        // between (and reading closes some of the gaps: "80 000000"). Only in a sum, where
        // a row of separate numbers wouldn't be.
        if text.range(of: #"[+*/=^%√]|\d ?- ?\d|\bof\b"#, options: .regularExpression) != nil {
            for _ in 0..<6 {
                let joined = text.replacingOccurrences(of: #"(?<![\d.,/^_])(\d{1,3}(?:\d{3})*) ((?:\d{3})+)(?![\d/]|\.\d*\.|\.(?!\d))"#, with: "$1$2", options: .regularExpression)
                if joined == text { break }
                text = joined
            }
        }
        // Words that stand for maths: 15% of 80, the square root of 81, 5 squared.
        let phrases: [(String, String)] = [
            // (Not "the square root of 16 + 9": whether the 9 is under the root too can't be told.)
            (#"(?i)\b(the\s+)?square\s+root\s+of\s+(?!\#(SumWords.sumAfterRoot))"#, "√"), (#"(?i)\b(the\s+)?cube\s+root\s+of\s+(?!\#(SumWords.sumAfterRoot))"#, "∛"),
            (#"(?i)\s+squared\b"#, "^2"), (#"(?i)\s+cubed\b"#, "^3"),
            // "249 minus 48", "35 multiplied by 12"
            (#"(?i)(?<=[\d)%])\s+(?:times|multiplied\s+by)\s+(?=[-\d(√£])"#, " * "), (#"(?i)(?<=[\d)%])\s+divided\s+by\s+(?=[-\d(√])"#, " / "),
            (#"(?i)(?<=[\d)%])\s+(?:plus|add)\s+(?=[-\d(√])"#, " + "), (#"(?i)(?<=[\d)%])\s+(?:minus|take\s+away|subtract)\s+(?=[\d(√])"#, " - "),
            // ½% of 400, 2 1/2% of 600: the fraction is the percentage.
            (#"(?i)(?<![\d./^)])(\d+)\s+(\d+)\s*/\s*(\d+)\s*%\s+of\s+(\d+(?:\.\d+)?)(?![\d.]|\s*[\^²³])"#, "(($1+$2/$3)% * $4)"),
            (#"(?i)(?<![\d./^)])(\d+)\s*/\s*(\d+)\s*%\s+of\s+(\d+(?:\.\d+)?)(?![\d.]|\s*[\^²³])"#, "(($1/$2)% * $3)"),
            // 25% of 280 is one amount, whatever it's then divided into or multiplied by.
            (#"(?i)(?<![\d./])(\d+(?:\.\d+)?)\s*%\s+of\s+(\d+(?:\.\d+)?)(?![\d.]|\s*[\^²³])"#, "($1% * $2)"),
            (#"(?i)(?<=[\d%)])\s+of\s+(?=[\d(√])"#, " * "),
            // Increase 60 by 20% is 60 + 20%.
            (#"(?i)\bincrease\s+(\d+(?:\.\d+)?)\s+by\s+(\d+(?:\.\d+)?\s*%)"#, "$1 + $2"),
            (#"(?i)\b(?:decrease|reduce)\s+(\d+(?:\.\d+)?)\s+by\s+(\d+(?:\.\d+)?\s*%)"#, "$1 - $2"),
            // Mixed numbers: 2 1/2 is 2 + 1/2.
            (#"(?<![\d/.^])(\d+)\s+(\d+)\s*/\s*(\d+)(?![\d.])"#, "($1+$2/$3)"),
        ]
        for (pattern, replacement) in phrases {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        var result = ""
        var inSuperscript = false, inSubscript = false
        for character in text {
            if let digit = superscripts[character] {
                if !inSuperscript { result += "^(" }
                result += digit
                inSuperscript = true
                continue
            }
            if inSuperscript { result += ")"; inSuperscript = false }
            if let digit = subscripts[character] {
                if !inSubscript { result += "_" }
                result += digit
                inSubscript = true
                continue
            }
            // (log₂8 is the log of 8, not a log with 28 for its base.)
            if inSubscript, character.isNumber { result += " " }
            inSubscript = false
            result.append(character)
        }
        if inSuperscript { result += ")" }
        result = dividedByStandardForm(result)
        // Thousands separators: 1,234,567
        result = result.replacingOccurrences(of: #"(?<=\d),(?=\d{3}(?!\d))"#, with: "", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension Parser {
    /// "3.01 × 10²³ ÷ 6.02 × 10²³": a number in standard form is one number, and it's all of it that's divided by.
    /// Told apart from a sum like "6 ÷ 2 × 10³" by the powers of ten on both sides, or by a power nobody would
    /// multiply by at the end of a sum ("1500 ÷ 3 × 10⁸", "0.5 ÷ 1.6 × 10⁻¹⁹"). "4000 ÷ 5 × 10⁻³" is worked left to right.
    fileprivate static func dividedByStandardForm(_ text: String) -> String {
        guard text.contains("10^"), text.contains("/"),
              let regex = Patterns.expression(pattern: #"/ ?(\d+(?:\.\d+)?) ?[*x] ?10\^(\(? ?(-?) ?(\d+) ?\)?)"#) else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let whole = Range(match.range, in: result), let front = Range(match.range(at: 1), in: result), let power = Range(match.range(at: 2), in: result),
                  let digits = Range(match.range(at: 4), in: result), let size = Double(result[front]), let places = Int(result[digits]) else { continue }
            let written = String(result[power])
            guard written.contains("(") == written.contains(")") else { continue }
            // What's divided: back to the start, or to the sign or bracket it follows.
            let before = result[..<whole.lowerBound]
            let start = before.lastIndex(where: { "+=".contains($0) }).map { before.index(after: $0) } ?? before.startIndex
            let isBothSides = before[start...].range(of: #"[*x] ?10\^"#, options: .regularExpression) != nil
            guard isBothSides || (size >= 1 && size < 10 && places >= 5) else { continue }
            result.replaceSubrange(whole, with: "/(\(result[front])*10^\(written))")
        }
        return result
    }
}

// MARK: - Tokens

enum Token: Equatable {
    case number(Rational?, Double, String)
    case symbol(String)
    case constant(MathConstant)
    case function(MathFunction)
    case root(Int)
    case sqrtWord
    case expWord
    case op(Character)
}

enum Tokenizer {
    static let functionNames: [(String, MathFunction?)] = [
        ("arcsin", .asin), ("arccos", .acos), ("arctan", .atan), ("asin", .asin), ("acos", .acos), ("atan", .atan),
        ("sinh", .sinh), ("cosh", .cosh), ("tanh", .tanh), ("cosec", .csc),
        ("sin", .sin), ("cos", .cos), ("tan", .tan), ("sec", .sec), ("csc", .csc), ("cot", .cot),
        ("ln", .ln), ("log", .log), ("abs", .abs), ("sqrt", nil), ("exp", nil), ("pi", nil),
    ]

    private static let instructions: Set<String> = ["expand", "solve", "simplify", "factorise", "factorize", "calculate", "evaluate", "work", "find", "write", "give", "show",
                                                    "answer", "mark", "marks", "question", "total", "estimate", "round", "hence", "circle", "prove"]

    /// The lowered letters that tell one amount from another: Vₚ, Vₛ. (Not n: uₙ is any term of a sequence.)
    private static let loweredNames: [Character: Character] = ["p": "ₚ", "s": "ₛ", "k": "ₖ", "m": "ₘ", "a": "ₐ", "x": "ₓ"]

    /// Whether the last of these is the number under a log.
    private static func isLogBase(_ tokens: [Token]) -> Bool {
        tokens.count >= 3 && tokens[tokens.count - 2] == .op("_") && tokens[tokens.count - 3] == .function(.log)
    }

    static func tokens(_ text: String) -> [Token]? {
        var tokens: [Token] = []
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == " " { index += 1; continue }
            if character.isASCII && character.isNumber || (character == "." && index + 1 < characters.count && characters[index + 1].isNumber) {
                // Two numbers side by side, "5 15%", aren't multiplied: one of them isn't part of
                // the sum (a question's number), or something between them was lost.
                // (The base of a log isn't one of them: log₂ 8.)
                // (The −1 of sin⁻¹ 0.5 is part of the function's name.)
                // (Nor are the 2 and the 60 of sin^2 60: the 2 is the power of the sine, and the 60 what it's of.)
                if case .number = tokens.last, !isLogBase(tokens), !(characters[index - 1] == " " && isPowerOfFunction(tokens)) {
                    let before = tokens.dropLast()
                    // (Nor is the 2 of sin² 3x a number beside the 3: it's the sine that's squared.)
                    var isSquaredFunction = false
                    if before.last == .op("^"), case .function? = before.dropLast().last { isSquaredFunction = true }
                    if !isSquaredFunction { guard case .number(_, 1, "1")? = tokens.last, before.last == .op("-"),
                          let name = before.dropLast().last(where: { $0 != .op("^") }), case .function(let function) = name, function.inverse != nil,
                          before.count >= 2, before.dropLast().last == name || before.dropLast(2).last == name else { return nil } }
                }
                var digits = ""
                while index < characters.count, characters[index].isASCII && characters[index].isNumber || characters[index] == "." {
                    digits.append(characters[index])
                    index += 1
                }
                guard digits.filter({ $0 == "." }).count <= 1, let value = Double(digits.hasPrefix(".") ? "0" + digits : digits)
                else { return nil }
                // Decimals stay decimals (4.5, not 9/2); whole numbers are exact.
                tokens.append(.number(digits.contains(".") ? nil : Rational.parse(digits), value, digits))
                continue
            }
            if character == "π" {
                tokens.append(.constant(.pi))
                index += 1
                continue
            }
            if character.isLetter {
                var word = ""
                while index < characters.count, characters[index].isLetter, characters[index] != "π" {
                    word.append(characters[index])
                    index += 1
                }
                // (An instruction in among the maths, "a Expand 3": not eˣ and some letters.)
                guard !instructions.contains(word.lowercased()), let split = splitWord(word) else { return nil }
                // Vₚ: a letter lowered after another is part of its name.
                if split.count == 1, case .symbol(let letter) = split[0], index + 1 < characters.count, characters[index] == "_", let low = loweredNames[characters[index + 1]],
                   index + 2 == characters.count || !(characters[index + 2].isLetter || characters[index + 2].isNumber || characters[index + 2] == "_") {
                    tokens.append(.symbol(letter + String(low)))
                    index += 2
                    continue
                }
                tokens += split
                // log2(8), log3 x: a number hard up against "log", with what it's the log of after a gap or in a bracket, is
                // the base with its size lost. (log2x might be either, so it's neither.)
                if split.last == .function(.log), index < characters.count, characters[index].isNumber {
                    var end = index
                    while end < characters.count, characters[end].isNumber { end += 1 }
                    if end < characters.count, characters[end].isLetter { return nil }
                    var next = end
                    while next < characters.count, characters[next] == " " { next += 1 }
                    if end < characters.count, characters[end] == "(" || (next > end && next < characters.count && (characters[next].isNumber || characters[next].isLetter || "(√|".contains(characters[next]))) {
                        tokens.append(.op("_"))
                    }
                }
                continue
            }
            switch character {
            case "π": tokens.append(.constant(.pi))
            case "√": tokens.append(.root(2))
            case "∛": tokens.append(.root(3))
            case "∜": tokens.append(.root(4))
            case _ where SumText.root(character) != nil: tokens.append(.root(SumText.root(character)!))
            case "+", "-", "*", "/", "^", "(", ")", "%", "!", "°", "|", "'", "_", ",":
                tokens.append(.op(character))
            default:
                return nil
            }
            index += 1
        }
        return tokens
    }

    /// Whether what's been read ends in a function and its power, "sin^2".
    private static func isPowerOfFunction(_ tokens: [Token]) -> Bool {
        guard tokens.count >= 3, tokens[tokens.count - 2] == .op("^"), case .function = tokens[tokens.count - 3] else { return false }
        return true
    }

    /// "sinx" is sin x, "xy" is x × y, "2pi" is 2π.
    /// Short words that are words, never letters multiplied together. ("at", "an" and "by"
    /// aren't here: v = u + at, an² + bn and ax + by are maths.)
    private static let plainWords: Set<String> = ["of", "or", "on", "the", "and", "for", "are", "was", "not", "but", "all", "can", "has", "had",
                                                  "its", "out", "how", "why", "who", "use", "per", "you", "your", "from", "with"]

    private static func splitWord(_ word: String) -> [Token]? {
        guard !plainWords.contains(word.lowercased()) else { return nil }
        var tokens: [Token] = []
        var rest = Substring(word)
        var letters = 0
        while !rest.isEmpty {
            if let (name, function) = functionNames.first(where: { rest.lowercased().hasPrefix($0.0) }) {
                switch name {
                case "pi": tokens.append(.constant(.pi))
                case "sqrt": tokens.append(.sqrtWord)
                case "exp": tokens.append(.expWord)
                default: tokens.append(.function(function!))
                }
                rest = rest.dropFirst(name.count)
                continue
            }
            let letter = String(rest.first!)
            tokens.append(letter == "e" && !MathSettings.eIsLetter ? .constant(.e) : .symbol(letter))
            rest = rest.dropFirst()
            // xyz is x × y × z, but a longer run of letters is a word, not maths.
            letters += 1
            if letters > 3 { return nil }
        }
        return tokens
    }
}

// MARK: - Expression grammar

/// Loosest first:
///
///     sum     = term (("+" | "-") term)*
///     term    = signed (("*" | "/" | nothing) signed)*
///     signed  = ("-" | "+") signed | power
///     power   = postfix ("^" signed)?
///     postfix = primary ("%" | "!" | "°")*
///     primary = number | letter | constant | "(" sum ")" | "|" sum "|"
///             | function ["^" n] argument | "√" postfix | "sqrt" | "exp"
struct ExpressionParser {
    struct SyntaxError: Error {}

    private let tokens: [Token]
    private var position = 0
    /// Whether what's being read is inside a |modulus|, where the next bar closes it.
    private var isInBars = false

    init(tokens: [Token]) {
        self.tokens = tokens
    }

    /// A value, and if it's a bare percentage, the percentage: so 50 + 10% can mean 10% of 50.
    private struct Value {
        var expr: Expr
        var percent: Expr?
    }

    mutating func parseAll() throws -> Expr {
        let value = try sum()
        guard position == tokens.count else { throw SyntaxError() }
        return value.expr
    }

    private var current: Token? { position < tokens.count ? tokens[position] : nil }

    private mutating func take(_ symbol: Character) -> Bool {
        guard current == .op(symbol) else { return false }
        position += 1
        return true
    }

    private mutating func sum() throws -> Value {
        var left = try term()
        while true {
            let isPlus: Bool
            if take("+") { isPlus = true } else if take("-") { isPlus = false } else { return left }
            let right = try term()
            // Calculator percentages: 50 + 10% adds 10% of 50.
            // (Added to another percentage, 20% + 30%, it's a percentage of the same thing.)
            if let percent = left.percent, let other = right.percent {
                left = Value(expr: isPlus ? left.expr + right.expr : left.expr - right.expr, percent: isPlus ? percent + other : percent - other)
                continue
            }
            // (Added to a fraction, or to a part of 1, 1/4 + 20%, it's one more way of writing a number.)
            let amount = right.percent.map { Expr.multiply(left.expr.isPartOfOne ? [$0, .power(.integer(100), .minusOne)] : [$0, .power(.integer(100), .minusOne), left.expr]) } ?? right.expr
            left = Value(expr: isPlus ? left.expr + amount : left.expr - amount)
        }
    }

    private mutating func term() throws -> Value {
        var left = try signed()
        while true {
            if take("*") || startsImplicitFactor() {
                let right = try signed()
                left = Value(expr: left.expr * right.expr)
            } else if take("/") {
                let right = try signed()
                left = Value(expr: left.expr / right.expr)
            } else {
                return left
            }
        }
    }

    /// 2x, 3(x + 1), (x + 1)(x − 1), x sin x, 2√3, 2π
    private func startsImplicitFactor() -> Bool {
        guard position > 0, let next = current else { return false }
        let previous = tokens[position - 1]
        switch next {
        case .symbol, .constant, .function, .root, .sqrtWord, .expWord, .op("("):
            return true
        case .number:
            // (3! × 5! is written 3!5!.)
            return previous == .op(")") || previous == .op("!")
        case .op("|"):
            // 2|x − 1|
            return !isInBars
        default:
            return false
        }
    }

    private mutating func signed() throws -> Value {
        if take("-") {
            let value = try signed()
            return Value(expr: -value.expr, percent: value.percent.map { -$0 })
        }
        if take("+") { return try signed() }
        return try power()
    }

    private mutating func power() throws -> Value {
        let base = try postfix()
        guard take("^") else { return base }
        let exponent = try signed()
        return Value(expr: base.expr.raised(exponent.expr))
    }

    private mutating func postfix() throws -> Value {
        var value = try primary()
        while true {
            if take("%") {
                value = Value(expr: value.expr / .integer(100), percent: value.percent == nil ? value.expr : nil)
            } else if take("!") {
                guard let n = Simplify.run(value.expr).number?.integer, n >= 0, n <= 170 else { throw SyntaxError() }
                value = Value(expr: .number(factorial(n)))
            } else if take("°") {
                continue
            } else {
                return value
            }
        }
    }

    private func factorial(_ n: Int) -> Number {
        var result = Number.one
        for k in stride(from: 2, through: max(n, 1), by: 1) { result = result * .integer(k) }
        return result
    }

    private mutating func primary() throws -> Value {
        guard let token = current else { throw SyntaxError() }
        position += 1
        switch token {
        case .number(let rational, let value, _):
            return Value(expr: .number(rational.map(Number.exact) ?? .real(value)))
        case .symbol(let name):
            return Value(expr: .symbol(name))
        case .constant(let constant):
            return Value(expr: .constant(constant))
        case .op("("):
            let wasInBars = isInBars
            isInBars = false
            defer { isInBars = wasInBars }
            let value = try sum()
            // A missing closing bracket at the very end is added, as calculators do.
            guard take(")") || current == nil else { throw SyntaxError() }
            return Value(expr: value.expr)
        case .op("|"):
            let wasInBars = isInBars
            isInBars = true
            defer { isInBars = wasInBars }
            let value = try sum()
            guard take("|") else { throw SyntaxError() }
            return Value(expr: .function(.abs, value.expr))
        case .root(let n):
            if take("-") {
                let value = try postfix()
                return Value(expr: (-value.expr).raised(.fraction(1, n)))
            }
            let value = try postfix()
            return Value(expr: value.expr.raised(.fraction(1, n)))
        case .sqrtWord:
            return Value(expr: try argument().raised(.half))
        case .expWord:
            return Value(expr: Expr.constant(.e).raised(try argument()))
        case .function(let function):
            // sin²x, sin^2 x
            var exponent: Expr?
            // sin⁻¹(0.5): the angle whose sine it is, not one over the sine.
            let start = position
            if take("^") {
                let bracketed = take("(")
                if take("-"), case .number(_, 1, _)? = current, let inverse = function.inverse {
                    position += 1
                    if !bracketed || take(")") { return Value(expr: .function(inverse, try argument())) }
                }
                position = start
            }
            // "cos-1(0.6)": its raised −1 come down on to the line.
            if let inverse = function.inverse, current == .op("-"), position + 2 < tokens.count, case .number(_, 1, "1") = tokens[position + 1] {
                switch tokens[position + 2] {
                case .op("("), .number:
                    position += 2
                    return Value(expr: .function(inverse, try argument()))
                default: break
                }
            }
            if take("^") {
                let bracketed = take("(")
                guard case .number(let rational, let value, _)? = current else { throw SyntaxError() }
                position += 1
                if bracketed { guard take(")") else { throw SyntaxError() } }
                exponent = .number(rational.map(Number.exact) ?? .real(value))
            }
            // log₂ 8
            var base: Expr?
            if function == .log, take("_") {
                switch current {
                case .number(let rational, let value, _)?: base = .number(rational.map(Number.exact) ?? .real(value))
                case .symbol(let name)?: base = .symbol(name)
                case .constant(.e)?: base = .constant(.e)
                default: throw SyntaxError()
                }
                position += 1
            }
            let x = try argument()
            var result: Expr = .function(function, x)
            if let base { result = .function(.ln, x) / .function(.ln, base) }
            if let exponent { result = result.raised(exponent) }
            return Value(expr: result)
        default:
            throw SyntaxError()
        }
    }

    /// What a function applies to: (…) or, without brackets, the next factors up to another
    /// function or an operator: sin 2x is sin(2x), but sin x cos x is sin(x) × cos(x).
    private mutating func argument() throws -> Expr {
        if current == .op("(") {
            position += 1
            let wasInBars = isInBars
            isInBars = false
            defer { isInBars = wasInBars }
            let value = try sum()
            guard take(")") || current == nil else { throw SyntaxError() }
            // sin(x)² means (sin x)², handled by the caller's power.
            return value.expr
        }
        // sin −30°
        let isNegative = take("-")
        var factors = isNegative ? [.minusOne, try power().expr] : [try power().expr]
        while let next = current {
            if case .symbol = next {} else if case .constant = next {} else if case .number = next {} else { break }
            // (With its degree sign the angle is all there: 15 cos 60° t is t lots of 15 cos 60°.)
            if tokens[position - 1] == .op("°") { break }
            // (sin x e^x is the sine of x times e^x. Nothing's the sine of a power of e unless a bracket says so.)
            if next == .constant(.e), position + 1 < tokens.count, tokens[position + 1] == .op("^") { break }
            factors.append(try power().expr)
        }
        // sin 5π/6 is the sine of all of it: an angle in radians is a fraction of π. (sin x/2 may be either.)
        if current == .op("/"), factors.contains(.pi), position + 1 < tokens.count {
            let start = position
            position += 1
            let bracketed = take("(")
            if case .number(let rational, let value, _)? = current {
                position += 1
                if !bracketed || take(")") {
                    factors.append(.power(.number(rational.map(Number.exact) ?? .real(value)), .minusOne))
                } else { position = start }
            } else { position = start }
        }
        return factors.count == 1 ? factors[0] : .multiply(factors)
    }
}
