import Foundation

/// "X ~ N(30, σ²) and P(X > 36) = 0.0668. Find P(24 < X < 36)": 24 is as far below the mean as 36 is above it, so the curve's symmetry gives it without σ.
enum Mirrored {
    static func problem(_ question: StatsText, _ input: String) -> Problem? {
        if let found = lettered(question, input) { return found }
        // ("X is normally distributed with mean 20 (and standard deviation σ)" is X ~ N(20, σ²).)
        let question = StatsText.piece(question.text.replacingOccurrences(of: #"\b([A-Z]) (?:is|has|follows)(?: the| a)? (?:normally distributed|normal distribution),? with(?: a)? mean(?: of)? (-?\d+(?:\.\d+)?)(?: and(?: an?)?(?: unknown)? (?:standard deviation|variance)(?: σ(?: ?\^ ?2|²)?)?)?(?=[.,;¦]? )"#, with: "$1 ~ N($2, σ^2)", options: .regularExpression))
        guard question.has(#"~ ?N ?\("#), question.has("σ"), input.count <= 350, !question.has(#"\b(?:sample|binomial|approximat\w*|test|hypothes\w*|independent|standard deviation (?:is|of)|chosen|both|of (?:the|them))\b"#) else { return nil }
        var text = question
        text.dropForms()
        let N = #"(-?\d+(?:\.\d+)?)(?!\d|\.\d)"#
        guard let who = text.takeCased(#"\b([A-Z]) ?~ ?N ?\( ?"# + N + #" ?, ?σ ?(?:\^ ?2|²)? ?\)"#), let mean = PaperText.value(who[2]) else { return nil }
        let X = who[1]
        guard let given = text.takeCased(#"\bP ?\( ?\#(X) ?([<>≤≥]) ?"# + N + #" ?\) ?= ?(0?\.\d+)(?!\d)"#), let a = PaperText.value(given[2]), let said = PaperText.value(given[3].hasPrefix(".") ? "0" + given[3] : given[3]), Paper.size(a) != Paper.size(mean) else { return nil }
        // (Which side it's on has to fit with how likely it is.)
        let p = Paper.size(said), isAbove = given[1] == ">" || given[1] == "≥"
        guard p > 0, p < 1, (isAbove == (Paper.size(a) > Paper.size(mean))) == (p < 0.5), p != 0.5 else { return nil }
        let mirror = Paper.worked(.two * mean - a), below = isAbove ? Paper.worked(.one - said) : said
        /// The chance of being below a value, when it's one of the three that are known.
        func under(_ value: Expr) -> Expr? {
            let size = Paper.size(value)
            if abs(size - Paper.size(a)) < 1e-9 { return below }
            if abs(size - Paper.size(mirror)) < 1e-9 { return Paper.worked(.one - below) }
            return abs(size - Paper.size(mean)) < 1e-9 ? .half : nil
        }
        func n(_ e: Expr) -> Expr { Paper.shown(e) }
        var name = "", value: Expr?, last: MathLine?
        if let m = text.takeCased(#"\bP ?\( ?"# + N + #" ?[<≤] ?\#(X) ?[<≤] ?"# + N + #" ?\)"#), let low = PaperText.value(m[1]), let high = PaperText.value(m[2]), Paper.size(low) < Paper.size(high), let one = under(low), let two = under(high) {
            name = "P(\(Paper.text(low)) < \(X) < \(Paper.text(high)))"; value = Paper.worked(two - one)
            last = MathLine(parts: [.symbol(name), .add([n(two), .multiply([.minusOne, n(one)])]), n(value!)])
        } else if let m = text.takeCased(#"\bP ?\( ?\#(X) ?([<>≤≥]) ?"# + N + #" ?\)"#), let edge = PaperText.value(m[2]), let one = under(edge) {
            let isUp = m[1] == ">" || m[1] == "≥"
            name = "P(\(X) \(isUp ? ">" : "<") \(Paper.text(edge)))"; value = isUp ? Paper.worked(.one - one) : one
            last = MathLine(.symbol(name), n(value!))
        }
        text.drop(#"\b(?:the|random|variable|continuous|normal\w*|distribut\w*|is|has|such|that|given|and|find|calculate|work out|determine|what|value|of|hence|write down|state|where|a|(?-i:\#(X)))\b"#)
        guard let value, let last, !text.isLeft(#"[a-z0-9=<>≤≥|]"#) else { return nil }
        let usesMirror = name.contains(Paper.text(mirror))
        var steps: [Step] = []
        if usesMirror {
            steps.append(Step("The curve is the same on both sides of \(Paper.text(mean))", "\(Paper.text(a)) and \(Paper.text(mirror)) are equally far from the mean, so the two tails match.", [MathLine(.symbol("P(\(X) \(isAbove ? "<" : ">") \(Paper.text(mirror)))"), .symbol("P(\(X) \(isAbove ? ">" : "<") \(Paper.text(a)))"), n(said))]))
        }
        steps.append(Step(usesMirror && !name.contains(" < \(X) < ") ? "Read off the tail" : "Take the tails away", "All of it adds up to 1, and half is on each side of the mean.", [last]))
        return Paper.told(name, value, unit: nil, decimals: true, steps, text: input)
    }

    /// "X ~ N(50, 16) and P(X > a) = 0.2. Find P(50 < X < a)", "Find P(X > 100 − a)": the edge is only a letter, and it isn't needed.
    private static func lettered(_ given: StatsText, _ input: String) -> Problem? {
        guard given.has(#"~ ?N ?\("#), given.count(#"\bP ?\("#) == 2, input.count <= 300, !given.has(#"\||\b(?:sample|binomial|test|hypothes\w*|both|value of|values of)\b"#) else { return nil }
        var text = given
        text.dropForms()
        let N = #"(-?\d+(?:\.\d+)?)(?!\d|\.\d)"#
        guard let who = text.takeCased(#"\b([A-Z]) ?~ ?N ?\( ?"# + N + #" ?, ?(?:σ|\d+(?:\.\d+)?) ?(?:\^ ?2|²)? ?\)"#), let mean = PaperText.value(who[2]) else { return nil }
        let X = who[1]
        guard let known = text.takeCased(#"\bP ?\( ?\#(X) ?([<>≤≥]) ?([a-z]) ?\) ?= ?(0?\.\d+)(?!\d)"#), let p = PaperText.value(known[3].hasPrefix(".") ? "0" + known[3] : known[3]), Paper.size(p) > 0, Paper.size(p) < 1, Paper.size(p) != 0.5 else { return nil }
        let k = known[2], isUp = known[1] == ">" || known[1] == "≥", m = Paper.text(mean), twice = Paper.text(Paper.worked(.two * mean))
        let below = isUp ? Paper.worked(.one - p) : p
        func n(_ e: Expr) -> Expr { Paper.shown(e) }
        let other = #"\#(NSRegularExpression.escapedPattern(for: twice)) ?[-−–] ?\#(k)"#, middle = NSRegularExpression.escapedPattern(for: m)
        var name = "", value = Expr.zero, line: MathLine?, why = "", isMirror = false
        // (Between the mean and the edge only makes sense with the edge on that side.)
        let isRight = Paper.size(below) > 0.5
        if text.takeCased(#"\bP ?\( ?"# + (isRight ? middle + #" ?[<≤] ?\#(X) ?[<≤] ?\#(k)"# : #"\#(k) ?[<≤] ?\#(X) ?[<≤] ?"# + middle) + #" ?\)"#) != nil {
            name = isRight ? "P(\(m) < \(X) < \(k))" : "P(\(k) < \(X) < \(m))"
            let tail = isRight ? Paper.worked(.one - below) : below
            value = Paper.worked(.half - tail); why = "Half of it is on each side of the mean, \(m)."
            line = MathLine(parts: [.symbol(name), .add([n(.half), .multiply([.minusOne, n(tail)])]), n(value)])
        } else if text.takeCased(#"\bP ?\( ?"# + (isRight ? other + #" ?[<≤] ?\#(X) ?[<≤] ?\#(k)"# : #"\#(k) ?[<≤] ?\#(X) ?[<≤] ?"# + other) + #" ?\)"#) != nil {
            name = isRight ? "P(\(twice) − \(k) < \(X) < \(k))" : "P(\(k) < \(X) < \(twice) − \(k))"
            let tail = isRight ? Paper.worked(.one - below) : below
            value = Paper.worked(.one - .two * tail); why = "\(twice) − \(k) is as far from the mean as \(k) is, so the two tails match."
            line = MathLine(parts: [.symbol(name), .add([.one, .multiply([.minusOne, .two, n(tail)])]), n(value)])
        } else if let asked = text.takeCased(#"\bP ?\( ?\#(X) ?([<>≤≥]) ?(\#(other)|\#(k)) ?\)"#) {
            let isAbove = asked[1] == ">" || asked[1] == "≥"
            isMirror = asked[2] != k
            let under = isMirror ? Paper.worked(.one - below) : below
            value = isAbove ? Paper.worked(.one - under) : under
            name = "P(\(X) \(isAbove ? ">" : "<") \(isMirror ? "\(twice) − \(k)" : k))"
            why = isMirror ? "\(twice) − \(k) is as far from the mean as \(k) is, on the other side, so the two tails match." : "All of it adds up to 1."
            line = value == p ? MathLine(.symbol(name), n(value)) : MathLine(parts: [.symbol(name), .add([.one, .multiply([.minusOne, n(p)])]), n(value)])
        }
        text.drop(#"\b(?:the|random|variable|continuous|normal\w*|distribut\w*|is|has|such|that|given|and|find|calculate|work out|determine|what|hence|write down|state|where|a|constant|(?-i:\#(X)|\#(k)))\b"#)
        guard let line, Paper.size(value) > 0, !text.isLeft(#"[a-z0-9=<>≤≥|]"#) else { return nil }
        return Paper.told(name, value, unit: nil, decimals: true, [Step("Use the shape of the curve", why, [line])], text: input)
    }
}
