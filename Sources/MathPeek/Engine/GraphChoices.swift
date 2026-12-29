import Foundation

/// "Circle the equation of the line that is parallel to y = 2x + 3", "Which of these lines passes through (0, 3)?": one of several lines
/// is picked. Each is tried, and there's an answer only where exactly one fits.
enum GraphChoices {
    static func problem(_ text: String) -> Problem? {
        if let two = pair(text) { return two }
        guard GraphWords.has(#"\b(?:circle|which|tick|choose|select)\b"#, text) else { return nil }
        return lines(text) ?? places(text) ?? picked(text)
    }

    // MARK: One of several points

    /// "Which of these points is on the line y = 2x + 3? (1, 5), (2, 8), (3, 10)".
    private static func places(_ text: String) -> Problem? {
        let ask = #"^(?:circle|which|tick|choose|select)\b(?: one)?(?: of)?(?: the| these)?(?: following)?(?: coordinates of (?:the|a))? points?(?: that| which)? (?:lies?|is|are) on (?:the |a )?(?:straight )?(line|curve|graph|circle)(?: with)?(?: the)?(?: equation)?(?: of)? ([^?.:;]+?)[?.:;]?\s+(?=\(|[A-E][:.)]? ?\()"#
        guard let found = GraphWords.groups(ask, in: text), let equation = GraphReader.equation(found[2]), equation.left.symbols.union(equation.right.symbols).isSubset(of: ["x", "y"]) else { return nil }
        let rest = text.replacingOccurrences(of: found[0], with: "")
        let options = GraphWords.every(#"\( ?-?[\d./]+ ?, ?-?[\d./]+ ?\)"#, in: rest).map { $0[0] }
        guard options.count >= 2, options.count <= 6, !rest.replacingOccurrences(of: #"\( ?-?[\d./]+ ?, ?-?[\d./]+ ?\)"#, with: " ", options: .regularExpression).contains(where: { $0.isNumber || "=+".contains($0) || $0.isLetter && !"ABCDEFor".contains($0) }) else { return nil }
        var right: [(String, Step)] = []
        for option in options {
            guard let place = GraphReader.point(option) else { return nil }
            let sides = [equation.left, equation.right].map { GraphReader.tidy($0.substituting("x", with: place.x).substituting("y", with: place.y)) }
            if GraphReader.tidy(sides[0] - sides[1]).isZero {
                right.append((GraphReader.written(GraphReader.Point(x: place.x, y: place.y)),
                              Step("Put each point into the equation", "x = \(GraphReader.coordinate(place.x)) and y = \(GraphReader.coordinate(place.y)) is the only pair that makes both sides the same.", [MathLine(sides[0], sides[1])])))
            }
        }
        guard right.count == 1 else { return nil }
        return GraphReader(notes: GraphWords.Notes(), functions: []).told("Which point?", [MathLine(.symbol(right[0].0))], [right[0].1])
    }

    // MARK: An answer to pick out

    /// "Circle the midpoint of (2, 3) and (8, 7). (5, 5) (6, 4) (10, 10)": worked out without looking at the choices, then found among them.
    /// The choices are never read as part of the question, and an answer that isn't one of them is no answer.
    private static func picked(_ text: String) -> Problem? {
        let value = #"(?:\( ?-?[\d./]+ ?, ?-?[\d./]+ ?\)|-?(?:\d+(?:\.\d+)?|\(\d+/\d+\)|\d+/\d+)(?:/\d+)?)"#
        guard let found = GraphWords.groups(#"^(?:circle|tick|choose|select) (?=the )(.{8,160}?[^.\s][.?:]?)\s+((?:"# + value + #"[\s,;|]*(?:or )?){3,5})$"#, in: text), !GraphWords.has(#"\b(?:not|these|following|all|two)\b"#, found[1]) else { return nil }
        let options = GraphWords.every(value, in: found[2]).map { $0[0] }
        guard Set(options).count == options.count, let problem = GraphQuestions.read("Find " + found[1]), case .worded(_, let answers) = problem.kind, answers.count == 1 else { return nil }
        let said = answers[0].parts.last.map { Format.text($0) } ?? "", place = GraphReader.point(said.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "∕", with: "/"))
        let fits = options.filter { option in
            if let one = GraphReader.point(option) { return place.map { GraphReader.tidy($0.x - one.x).isZero && GraphReader.tidy($0.y - one.y).isZero } ?? false }
            guard place == nil, let one = GraphReader.expression(option)?.evaluate(), let other = answers[0].parts.last?.evaluate() else { return false }
            return abs(one - other) < 1e-9
        }
        return fits.count == 1 ? problem : nil
    }

    // MARK: Two of several lines

    /// An equation of a line, on its own among words, commas and spaces.
    private static let equation = #"(?<![\w(+*/^.-])(?:-? ?[\d./]*[xy](?:/\d+)?(?: ?[+-] ?[\d./]*[xy]?(?:/\d+)?)*) ?= ?-? ?(?:\([\d/ -]+\)|[\d./]+)?[xy]?(?:/\d+)?(?: ?[+-] ?(?:\([\d/ -]+\)|[\d./]+)?[xy]?(?:/\d+)?)*(?![\w^²³(])"#

    /// "Line A: y = 2x + 4, line B: 2y = x + 4, line C: 2x − y = 4. Two of the lines are parallel. Write down the two parallel lines."
    private static func pair(_ text: String) -> Problem? {
        guard text.filter({ $0 == "=" }).count >= 3, let kind = GraphWords.groups(#"\btwo (?:of (?:these|the) )?(?:straight )?(?:lines )?(?:that |which )?(?:are |is )?(?:straight )?(parallel|perpendicular)\b"#, in: text)?[1].lowercased() else { return nil }
        let label = #"(?:\bline )?(?<![A-Za-z])((?-i:[A-H])|(?-i:[Ll])_?[1-6])(?: ?[:.)-]| is| has(?: the)? equation)? ?"#
        let named = GraphWords.every(label + "(" + equation + ")", in: text), bare = GraphWords.every(equation, in: text)
        guard bare.count >= 3, bare.count <= 8, named.isEmpty || named.count == bare.count, Set(named.map { $0[1] }).count == named.count else { return nil }
        var rest = text
        for found in named.isEmpty ? bare : named { if let range = rest.range(of: found[0]) { rest.replaceSubrange(range, with: " ") } }
        guard !rest.contains(where: { $0.isNumber || "=+*/^²³<>≤≥()".contains($0) }), !GraphWords.has(#"\b(?:not|neither|explain|why|reasons?|show|prove|curves?|except|length|point|distance|steep\w*|third|other)\b"#, rest) else { return nil }
        let reader = GraphReader(notes: GraphWords.Notes(), functions: [])
        var slopes: [(name: String, line: Equation, gradient: Expr)] = []
        for (index, found) in bare.enumerated() {
            guard let line = GraphReader.equation(found[0].trimmingCharacters(in: .whitespaces)), GraphReader.isLine(line),
                  case .level(let m)? = try? reader.direction(.facts(GraphReader.LineFacts(equation: line))).0 else { return nil }
            slopes.append((named.isEmpty ? "" : named[index][1], line, m))
        }
        var pairs: [(Int, Int)] = []
        for a in slopes.indices { for b in slopes.indices where b > a {
            let m = slopes[a].gradient, n = slopes[b].gradient
            if reader.put(kind == "parallel" ? m - n : m * n + .one).isZero { pairs.append((a, b)) }
        } }
        guard pairs.count == 1, let (a, b) = pairs.first else { return nil }
        func name(_ index: Int) -> String { named.isEmpty ? Format.text(slopes[index].line.left) + " = " + Format.text(slopes[index].line.right) : slopes[index].name }
        return reader.told("Which two lines?", [MathLine(.symbol("\(name(a)) and \(name(b))".replacingOccurrences(of: "/", with: "∕")))], [
            Step("Find each gradient", "Get y on its own. The gradient is the number in front of x.", slopes.indices.map { MathLine(.symbol(named.isEmpty ? name($0).replacingOccurrences(of: "/", with: "∕") : "gradient of \(name($0))"), slopes[$0].gradient, relation: named.isEmpty ? ":" : "=") }),
            Step(kind == "parallel" ? "Look for two the same" : "Look for two that multiply to −1", kind == "parallel" ? "Parallel lines have the same gradient." : "Perpendicular gradients multiply to −1.", [])])
    }

    // MARK: One of several lines

    private static func lines(_ text: String) -> Problem? {
        guard text.filter({ $0 == "=" }).count >= 3 else { return nil }
        let relation = #"\b(not )?(parallel|perpendicular)(?: to)? (?:the )?(?:straight )?(?:line |graph )?(?:with (?:the )?)?(?:equation )?(?:of )?("# + equation + ")"
        let point = #"\b(?:pass(?:es)?|goes|go) through (?:the point )?(?:the )?(origin|\(-?[\d./]+ ?, ?-?[\d./]+\))"#
        let slope = #"\bgradient (?:of |is |= ?)?(-?\d+(?:\.\d+)?(?:/\d+)?)(?![\d./]*[a-z])"#
        let cut = #"\by-?[ -]?intercept (?:of |is |at |= ?)?(?:\(0, ?)?(-?\d+(?:\.\d+)?(?:/\d+)?)\)?"#
        var fits: [(GraphReader.LineWords, GraphReader) throws -> (Bool, [Step])] = [], rest = text, what: [String] = []
        if let found = GraphWords.groups(relation, in: rest), let other = GraphReader.equation(found[3]), GraphReader.isLine(other) {
            let isParallel = found[2].lowercased() == "parallel", wants = found[1].isEmpty
            fits.append { line, reader in
                let (one, first) = try reader.direction(.facts(GraphReader.LineFacts(equation: other))), (two, second) = try reader.direction(line)
                guard case .level(let m) = one, case .level(let n) = two else { return (false, []) }
                let holds = isParallel ? reader.put(m - n).isZero : reader.put(m * n + .one).isZero
                return (holds == wants, first + [Step(isParallel ? "Parallel lines have the same gradient" : "Perpendicular gradients multiply to −1", "So look for a gradient of \(GraphReader.wordy(isParallel ? m : reader.put(-(.one / m)))).", [])] + second)
            }
            what.append(found[2].lowercased())
            rest = rest.replacingOccurrences(of: found[0], with: " ")
        }
        if let found = GraphWords.groups(point, in: rest) {
            let place = found[1].lowercased() == "origin" ? (name: nil, x: Expr.zero, y: Expr.zero) : GraphReader.point(found[1])
            guard let place else { return nil }
            fits.append { line, reader in
                guard case .facts(let facts) = line, let equation = facts.equation else { return (false, []) }
                let left = reader.put(equation.left.substituting("x", with: place.x).substituting("y", with: place.y)), right = reader.put(equation.right.substituting("x", with: place.x).substituting("y", with: place.y))
                return (reader.put(left - right).isZero, [Step("Put x = \(GraphReader.coordinate(place.x)) and y = \(GraphReader.coordinate(place.y)) into each", "This is the one where the two sides come out the same.", [MathLine(left, right)])])
            }
            what.append("point")
            rest = rest.replacingOccurrences(of: found[0], with: " ")
        }
        if let found = GraphWords.groups(slope, in: rest), let wanted = GraphReader.expression(found[1]) {
            fits.append { line, reader in
                let (one, steps) = try reader.direction(line)
                guard case .level(let m) = one else { return (false, []) }
                return (reader.put(m - wanted).isZero, steps)
            }
            what.append("gradient")
            rest = rest.replacingOccurrences(of: found[0], with: " ")
        }
        if let found = GraphWords.groups(cut, in: rest), let wanted = GraphReader.expression(found[1]) {
            fits.append { line, reader in
                let (value, steps) = try reader.amount(.yCut(line))
                return (reader.put(value - wanted).isZero, steps)
            }
            what.append("y-intercept")
            rest = rest.replacingOccurrences(of: found[0], with: " ")
        }
        guard !fits.isEmpty else { return nil }
        let options = GraphWords.every(equation, in: rest).map { $0[0].trimmingCharacters(in: .whitespaces) }
        for option in options { if let range = rest.range(of: option) { rest.replaceSubrange(range, with: " ") } }
        // Nothing but words left, and none that ask for something else.
        guard options.count >= 2, options.count <= 6, Set(options).count == options.count, !rest.contains(where: { $0.isNumber || "=+*/^²³<>≤≥()".contains($0) }),
              !GraphWords.has(#"\b(?:not|neither|both|all|two|pair|explain|why|curves?|except|length|point|distance|steep\w*)\b"#, rest) else { return nil }
        var right: [(MathLine, [Step])] = []
        for option in options {
            guard let line = GraphReader.equation(option), GraphReader.isLine(line) else { return nil }
            let reader = GraphReader(notes: GraphWords.Notes(), functions: [])
            var steps: [Step] = [], isRight = true
            for fit in fits {
                guard let (holds, working) = try? fit(.facts(GraphReader.LineFacts(equation: line)), reader) else { return nil }
                isRight = isRight && holds
                steps += working
            }
            if isRight {
                // (A fraction as the choice has it: y = −½x + 4.)
                let written = [("(1/2)", "½"), ("(1/3)", "⅓"), ("(2/3)", "⅔"), ("(1/4)", "¼"), ("(3/4)", "¾"), ("(1/5)", "⅕")].reduce(option.replacingOccurrences(of: #"(?<![\d(])([123]/[2345]) ?(?=x)"#, with: "($1)", options: .regularExpression)) { $0.replacingOccurrences(of: $1.0, with: $1.1) }.replacingOccurrences(of: "-", with: "−")
                right.append((option.contains("/") && !written.contains(where: { "(/".contains($0) }) ? MathLine(.symbol(written)) : MathLine(reader.put(line.left), reader.put(line.right)), steps))
            }
        }
        guard right.count == 1 else { return nil }
        return GraphReader(notes: GraphWords.Notes(), functions: []).told("Which line?", [right[0].0], right[0].1)
    }
}
