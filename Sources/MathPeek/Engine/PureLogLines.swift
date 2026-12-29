import Foundation

/// Straight lines drawn with logs: "log₁₀ y = 0.3x + 1.2. Express y in the form abˣ", or the line given by two points on it.
extension PureLogs {
    static func fromLine(_ q: PureQuestion) -> Problem? {
        let all = q.sentences.joined(separator: " , ")
        guard q.sentences.count <= 4, all.contains("log") || all.contains("ln") else { return nil }
        typealias Q = PureQuestion
        let log = #"(log_?\(?10\)?|log|ln)"#, number = #"(-?\d+(?:\.\d+)?(?:/\d+)?)"#
        var rest = all
        func take(_ pattern: String) -> [String]? {
            guard let m = Q.groups(pattern, in: rest), let range = rest.range(of: m[0]) else { return nil }
            rest.replaceSubrange(range, with: " ")
            return m
        }
        // The line: how steep it is, where it starts, and whether it's drawn against x or log x.
        var y = "", x = "", isNatural = false, isAgainstLog = false, slope = Rational(0), start = Rational(0), lead: [Step] = []
        if let m = take(log + #" ?\(?([a-zA-Z])\)? ?= ?([-+×.\d/() ]*(?:(?:log_?\(?10\)?|log|ln) ?\(?)?[a-zA-Z]\)?[-+.\d/() ]*|[-.\d/() ]+[-+] ?[.\d/()]* ?(?:(?:log_?\(?10\)?|log|ln) ?\(?)?[a-zA-Z]\)?)(?= ?(?:,|$|where|and))"#) {
            y = m[2]
            isNatural = m[1] == "ln"
            var body = m[3]
            if let inner = Q.groups(log + #" ?\(?([a-zA-Z])\)?"#, in: body) {
                guard (inner[1] == "ln") == isNatural, let range = body.range(of: inner[0]) else { return nil }
                isAgainstLog = true
                x = inner[2]
                body.replaceSubrange(range, with: "Φ")
            }
            guard let line = q.exactMaths(body), line.symbols.count == 1, let letter = line.symbols.first, let form = Polynomial(Simplify.expand(line), in: letter), form.degree == 1 else { return nil }
            if !isAgainstLog { x = letter }
            (slope, start) = (form.leading, form.coefficient(0))
        } else if let m = take(log + #" ?\(?([a-zA-Z])\)? (?:is )?(?:plotted )?against "# + "(?:" + log + #" ?)?\(?([a-zA-Z])\)?"#) {
            (y, x) = (m[2], m[4])
            isNatural = m[1] == "ln"
            isAgainstLog = !m[3].isEmpty
            guard m[3].isEmpty || (m[3] == "ln") == isNatural else { return nil }
            if let p = take(#"\("# + number + ", ?" + number + #"\),? and (?:the point )?\("# + number + ", ?" + number + #"\)"#) {
                guard let a = q.rational(p[1]), let b = q.rational(p[2]), let c = q.rational(p[3]), let d = q.rational(p[4]), let rise = d - b, let run = c - a, let m = rise / run, let back = (m * a).flatMap({ b - $0 }) else { return nil }
                (slope, start) = (m, back)
                lead = [Step("Find the line", "The gradient is the change up over the change across.", [MathLine(.symbol("gradient"), .number(.exact(m))), MathLine(.symbol("intercept"), .number(.exact(back)))])]
            } else if let p = take("gradient (?:of |is |= ?)?" + number + #",? and (?:(?:an? |the )?(?:vertical |[a-z]-)?intercept (?:of |is |= ?)?|(?:passes|passing) through \(0, ?)"# + number + #"\)?"#) {
                guard let a = q.rational(p[1]), let b = q.rational(p[2]) else { return nil }
                (slope, start) = (a, b)
            } else { return nil }
        } else { return nil }
        guard !y.isEmpty, !x.isEmpty, y != x, !slope.isZero else { return nil }
        // What it's to be written as: abˣ against x, axⁿ against log x.
        let shape = isAgainstLog ? #"([a-zA-Z]) ?×? ?"# + x + #" ?\^ ?\(?([a-zA-Z])\)?"# : #"([a-zA-Z]) ?×? ?\(?([a-zA-Z])\)? ?\^ ?\(?"# + x + #"\)?"#
        var names: (String, String)?, wantsLetters = false
        if let m = take(#"(?:express|write|give|find|show that) "# + y + #",? (?:in terms of [a-z],? )?(?:can be (?:written|expressed) )?(?:in the form|as) (?:"# + y + " ?= ?)?" + shape) { names = (m[1], m[2]) }
        else if let m = take("(?<![A-Za-z])" + y + " ?= ?" + shape + "(?![A-Za-z])"), let wanted = q.names(in: q.ask), Set(wanted) == [m[1], m[2]] {
            names = (m[1], m[2])
            wantsLetters = true
            guard let range = rest.range(of: q.ask) else { return nil }
            rest.removeSubrange(range)
        }
        guard let names, names.0 != names.1 else { return nil }
        guard rest.range(of: #"^(?:[ ,.]|\b(?:the|a|an|graph|line|straight|of|is|with|that|which|and|passes|passing|through|points?|has|shows?|relationship|between|relation|can|be|modelled|by|equation|model|formula|variables?|two|satisfy|where|are|constants?|to|found|"# + [x, y, names.0, names.1].joined(separator: "|") + #")\b)*$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        // y is the base to the power of all of it.
        let base = isNatural ? "e" : "10", size = isNatural ? M_E : 10
        func text(_ value: Double) -> String { q.rounded(value) ?? (abs(value - value.rounded()) < 1e-12 ? "\(Int(value.rounded()))" : RoundedNumber.text(value, figures: 3)) }
        /// x up in a power, as it's written.
        let raised = ["x": "ˣ", "t": "ᵗ", "n": "ⁿ"][x] ?? "^" + x
        func power(_ value: Rational) -> String { "\(base)^\(value.isInteger && value.numerator >= 0 ? Format.number(.exact(value)) : "(" + Format.text(Pure.number(value, decimals: true)) + ")")" }
        let front = pow(size, start.double), second = isAgainstLog ? slope.double : pow(size, slope.double)
        guard front.isFinite, front > 1e-9, second.isFinite, front < 1e12, second < 1e9 else { return nil }
        let isWhole = [front, isAgainstLog ? 1 : second].allSatisfy { abs($0 - $0.rounded()) < 1e-12 }
        let a = isWhole ? "\(Int(front.rounded()))" : text(front), b = isAgainstLog ? Format.text(Pure.number(slope, decimals: q.usesDecimals)) : (isWhole ? "\(Int(second.rounded()))" : text(second))
        let steps = lead + [
            Step("Undo the log", "\(y) is \(base) to the power of everything on the other side.", [MathLine(.symbol(y), .symbol("\(base)^(\(isAgainstLog ? "\(Format.text(Pure.number(slope, decimals: true))) \(isNatural ? "ln" : "log") \(x)" : Format.text(.multiply([Pure.number(slope, decimals: true), .symbol(x)]))) \(start.numerator < 0 ? "−" : "+") \(Format.text(Pure.number(start.numerator < 0 ? start.negated : start, decimals: true))))"))]),
            Step("Split the power up", isAgainstLog ? "\(isNatural ? "e^(ln \(x))" : "10^(log \(x))") is \(x)." : "Adding powers is multiplying.", [MathLine(.symbol(names.0), .symbol(power(start)), .symbol(a), relation: isWhole ? "=" : "≈"), isAgainstLog ? MathLine(.symbol(names.1), .symbol(b)) : MathLine(.symbol(names.1), .symbol(power(slope)), .symbol(b), relation: isWhole ? "=" : "≈")]),
        ]
        let note = isWhole || q.rounding != nil ? nil : "Rounded to 3 significant figures."
        if wantsLetters { return Pure.told("\(names.0) and \(names.1)", Pure.together([MathLine(.symbol(names.0), .symbol(a)), MathLine(.symbol(names.1), .symbol(b))]), steps, note: note) }
        let whole: Expr = isAgainstLog ? .multiply([.symbol(a), .power(.symbol(x), Pure.number(slope, decimals: q.usesDecimals))]) : .symbol("\(a) × \(b)\(raised)")
        return Pure.told(y, [MathLine(.symbol(y), whole)], steps, note: note)
    }
}
