import Foundation

/// A number machine: "Input → × 3 → − 4 → Output". What comes out of it, what went in, or what it does to a letter.
enum GraphMachine {
    private enum Move { case times(Rational), over(Rational), plus(Rational), minus(Rational), squared }

    static func problem(_ text: String) -> Problem? {
        let lower = text.lowercased()
        guard lower.contains("input"), lower.contains("output") else { return nil }
        let part = #"(?:(?:multiply by|divide by|take away|add|subtract|times|minus|plus|[×x*÷/+-]) ?\(?-?\d+(?:\.\d+)?\)?|squared?(?: it)?|double(?: it)?|halve(?: it)?)"#
        let gap = #"\s*(?:→|=>|>|:|,|;|\|)?\s*"#
        guard let chain = GraphWords.groups(#"\binput\b"# + gap + "(" + part + "(?:" + gap + part + ")*)" + gap + #"\boutput\b"#, in: text) else { return nil }
        var moves: [Move] = []
        for found in GraphWords.every(part, in: chain[1]) {
            let word = found[0].lowercased()
            if word.hasPrefix("squ") { moves.append(.squared); continue }
            if word.hasPrefix("double") { moves.append(.times(Rational(2))); continue }
            if word.hasPrefix("halve") { moves.append(.over(Rational(2))); continue }
            guard let digits = GraphWords.groups(#"\(?(-?\d+(?:\.\d+)?)\)?$"#, in: word), let value = Rational.parse(digits[1].replacingOccurrences(of: "-", with: "")) else { return nil }
            // ("- 4" is take away 4; "× -4" is times −4.)
            let how = word.dropLast(digits[0].count).trimmingCharacters(in: .whitespaces)
            let sign = digits[1].hasPrefix("-") ? value.negated : value
            switch how {
            case "": moves.append(.minus(value))
            case "-", "subtract", "take away", "minus": guard !digits[1].hasPrefix("-") else { return nil }; moves.append(.minus(value))
            case "+", "add", "plus": moves.append(.plus(sign))
            case "×", "x", "*", "multiply by", "times": moves.append(.times(sign))
            case "÷", "/", "divide by": guard !sign.isZero else { return nil }; moves.append(.over(sign))
            default: return nil
            }
        }
        guard !moves.isEmpty, moves.count <= 5 else { return nil }
        // What's left says what goes in or comes out, and asks for the other. Nothing else can be said.
        var rest = text.replacingOccurrences(of: chain[0], with: " ")
        guard let notes = GraphWords.notes(&rest) else { return nil }
        let value = #"(-?\d+(?:\.\d+)?|[a-wyz]|x)"#
        let given = GraphWords.every(#"(?:(?:when|if|for|given that|and|with)\s+)?(?:the |an? )?(input|output)(?: number| value)? ?(?:is|of|was|=|equals)\s+"# + value + #"(?![\w.]*\w)"#, in: rest)
        guard given.count == 1 else { return nil }
        rest = rest.replacingOccurrences(of: given[0][0], with: " ")
        let asked = GraphWords.every(#"(?:find|work out|calculate|write down|write|give|state|what (?:is|was)) (?:the |an? )?(?:(?:simplified )?expression,? ?(?:,? ?in terms of [a-z],? )?for (?:the )?)?(?:value of the )?(input|output)(?: number| value)?(?:,? in terms of [a-z])?"#, in: rest)
        guard asked.count == 1, asked[0][1].lowercased() != given[0][1].lowercased() else { return nil }
        rest = rest.replacingOccurrences(of: asked[0][0], with: " ")
        rest = rest.replacingOccurrences(of: #"\b(?:here is|this is|the diagram shows|a|an|the|number|function|machine|for|is|shown|below)\b"#, with: " ", options: [.regularExpression, .caseInsensitive])
        guard !rest.contains(where: { $0.isLetter || $0.isNumber || "+-×÷*/=<>→".contains($0) }) else { return nil }
        let reader = GraphReader(notes: notes, functions: [])
        let forwards = asked[0][1].lowercased() == "output"
        guard let start = GraphReader.expression(given[0][2]) else { return nil }
        guard start.symbols.isEmpty else {
            guard forwards else { return nil }
            var now = start, lines: [MathLine] = []
            for move in moves { now = Simplify.run(applied(move, to: now)); lines.append(MathLine(now)) }
            return reader.told("Output", [MathLine(now)], [Step("Do each step to \(given[0][2])", "In the order the machine does them.", lines)])
        }
        var now = start, lines: [MathLine] = []
        for move in forwards ? moves : moves.reversed() {
            let next: Expr
            if forwards { next = applied(move, to: now) } else {
                switch move {
                case .times(let n): guard !n.isZero else { return nil }; next = applied(.over(n), to: now)
                case .over(let n): next = applied(.times(n), to: now)
                case .plus(let n): next = applied(.minus(n), to: now)
                case .minus(let n): next = applied(.plus(n), to: now)
                // (A square comes from two numbers.)
                case .squared: return nil
                }
            }
            let after = Simplify.run(next)
            lines.append(MathLine(next, after))
            now = after
        }
        let shown = reader.shown(now)
        var steps = [forwards ? Step("Do each step in order", "", lines) : Step("Work backwards", "Start from the output and undo each step, the last one first.", lines)]
        if let step = shown.step { steps.append(step) }
        return reader.told(forwards ? "Output" : "Input", [MathLine(shown.line)], steps)
    }

    private static func applied(_ move: Move, to expr: Expr) -> Expr {
        func number(_ value: Rational) -> Expr { .number(.exact(value)) }
        switch move {
        case .times(let n): return .multiply([number(n), expr])
        case .over(let n): return expr / number(n)
        case .plus(let n): return expr + number(n)
        case .minus(let n): return expr - number(n)
        case .squared: return .power(expr, .two)
        }
    }
}
