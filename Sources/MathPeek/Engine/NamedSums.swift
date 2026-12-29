import Foundation

/// A line of working from a statistics answer: the thing it's for on the left, and a sum with only numbers in it on the right.
/// "P(X = 2) = ⁸C₂ × 0.25² × 0.75⁶", "Var(X) = 5.4 − 2.1²", "x̄ = 240/10", "IQR = Q₃ − Q₁ = 30 − 18". The answer keeps its name.
enum NamedSums {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 140, !input.contains("\n"), input.contains(where: \.isNumber) else { return nil }
        return named(input) ?? resolved(input) ?? power(input) ?? limits(input) ?? binomialFrom(input)
    }

    /// What such a line can be for. (Not x or y: those have their own rules.)
    private static let names = #"^(?:(?:1 ?[-−] ?)?P ?\([^()]*(?:\([^()]*\))?[^()]*\)|(?:E|Var|SD|Cov) ?\([^()]+\)|[xyXY]\u0304|σ ?²?|s ?²|σ ?\^ ?2|s ?\^ ?2|μ|S_?(?:xx|yy|xy)|S[ₓ]{2}|[A-Za-zμσ]_?[₀-₉]|IQR|(?:mean|variance|standard deviation))$"#

    private static func named(_ input: String) -> Problem? {
        let line = input.trimmingCharacters(in: CharacterSet(charactersIn: " .?"))
        // Cut at each "=" that isn't inside a bracket.
        var sides: [String] = [""], depth = 0
        for character in line {
            if character == "(" { depth += 1 } else if character == ")" { depth -= 1 }
            if character == "=", depth == 0 { sides.append("") } else { sides[sides.count - 1].append(character) }
        }
        sides = sides.map { $0.trimmingCharacters(in: .whitespaces) }
        guard (2...4).contains(sides.count), depth == 0, let last = sides.last, !last.isEmpty, sides[0].range(of: names, options: .regularExpression) != nil else { return nil }
        // What's between has only letters in it, or says the same.
        guard let sum = expression(last), sum.symbols.isEmpty, last.range(of: #"\d.*[-+−×*/÷^²³⁴⁵⁶⁷⁸⁹√(C].*\d|√"#, options: .regularExpression) != nil || last.range(of: #"[²³⁴⁵⁶⁷⁸⁹]"#, options: .regularExpression) != nil else { return nil }
        let value = Paper.worked(sum), size = Paper.size(value)
        guard size.isFinite else { return nil }
        for middle in sides.dropFirst().dropLast() {
            guard let other = expression(middle) else { if middle.range(of: names, options: .regularExpression) != nil || middle.range(of: #"[0-9]"#, options: .regularExpression) == nil { continue }; return nil }
            if other.symbols.isEmpty { guard abs(Paper.size(other) - size) <= 1e-6 * max(1, abs(size)) else { return nil } }
        }
        let name = sides[0].replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "^2", with: "²").replacingOccurrences(of: " ²", with: "²")
        let isChance = name.contains("P("), isSpread = name.contains("Var") || name.hasSuffix("²")
        // A chance over 1 or a variance under 0 was misread.
        guard !isChance || (0...1).contains(size), !isSpread || size >= 0 else { return nil }
        let shown = name.replacingOccurrences(of: "/", with: "∕")
        let decimals = input.range(of: #"\d\.\d"#, options: .regularExpression) != nil
        let found = Paper.answer(value, decimals: decimals || isChance && value.number?.rational == nil)
        var note: String?
        if name == "σ²" || name == "s²", size > 0 {
            let root = Paper.worked(value.squareRoot()), about = root.number?.rational == nil
            note = "So \(name.first!) \(about ? "≈" : "=") \(Format.text(about ? Chances.rough(Paper.size(root)) : Paper.shown(root)))."
        }
        return Paper.told(shown, [MathLine(.symbol(shown), found.value)], approximation: found.approximation, note: note, [Step("Work it out", "", [MathLine(.symbol(shown), sum), MathLine(.symbol(shown), found.value)])], text: input)
    }

    /// "X = 20 cos 30° + 15 cos 60°": a letter for a sum of parts of forces. What's wanted is its size, not the letter solved for.
    private static func resolved(_ input: String) -> Problem? {
        let line = input.trimmingCharacters(in: CharacterSet(charactersIn: " .?"))
        guard let regex = Patterns.expression(pattern: #"^([A-Za-z])_?[₀-₉]? ?= ?([^=]*\b(?:sin|cos|tan)\b[^=]*)$"#), let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)), let left = Range(match.range(at: 1), in: line), let right = Range(match.range(at: 2), in: line),
              // Every angle has its degree sign: without one it's a curve, or radians.
              line[right].range(of: #"\b(?:sin|cos|tan)(?! ?\(?\d+(?:\.\d+)? ?°)"#, options: .regularExpression) == nil,
              let sum = Parser.expression(line[right].replacingOccurrences(of: "−", with: "-")), sum.symbols.isEmpty else { return nil }
        let name = String(line[left]), value = TrigValues.tidy(Paper.worked(sum)), size = Paper.size(sum)
        guard size.isFinite, let real = MathSettings.$angles.withValue(.degrees, operation: { value.evaluate() }), abs(real - size) < 1e-6 * max(1, abs(size)) else { return nil }
        let isExact = !value.containsTrig && !line.contains(".")
        let found = isExact ? Paper.answer(value, decimals: false) : Paper.answer(.number(.real(size)), decimals: true)
        return Paper.told(name, [MathLine(.symbol(name), found.value)], approximation: found.approximation, [Step("Work it out", "The angles are in degrees.", [MathLine(.symbol(name), sum), MathLine(.symbol(name), Chances.rough(size), relation: "≈")])], text: input)
    }

    /// (With ⁸C₂ worked out on the way.)
    private static func expression(_ written: String) -> Expr? {
        let up = "⁰¹²³⁴⁵⁶⁷⁸⁹".map { $0 }, down = "₀₁₂₃₄₅₆₇₈₉".map { $0 }
        var text = written.replacingOccurrences(of: "−", with: "-")
        while let range = text.range(of: #"(?:[⁰¹²³⁴-⁹]+|(?<![\d.])\d+) ?C ?(?:[₀-₉]+|\d+(?![\d.]))"#, options: .regularExpression) {
            let digits = text[range].split(separator: "C").map { part in Int(String(part.compactMap { c in c.isNumber ? (up.firstIndex(of: c) ?? down.firstIndex(of: c)).map { Character("\($0)") } ?? c : nil })) }
            guard digits.count == 2, let n = digits[0], let r = digits[1], n <= 60, r <= n else { return nil }
            text.replaceSubrange(range, with: "(" + String(format: "%.0f", Chances.choose(n, r)) + ")")
        }
        guard text.range(of: #"[A-Za-z]{3}"#, options: .regularExpression) == nil || text.contains("sqrt") else { return nil }
        return Parser.expression(text)
    }

    /// "0.7ⁿ < 0.05. Find the smallest value of n", "1 − 0.8ⁿ > 0.99": the first whole number of goes that does it.
    private static func power(_ input: String) -> Problem? {
        var text = PaperText(input, keepingUnits: true)
        guard text.has(#"\^ ?\(?n\b"#), let m = text.take(#"(?:(1) ?- ?)?\(?(0?\.\d+|\d+/\d+)\)? ?\^ ?\(?n\)? ?([<>≤≥]) ?(0?\.\d+|\d+/\d+)(?![\d/])"#), let base = PaperText.value(m[2]), let limit = PaperText.value(m[4]) else { return nil }
        guard text.take(#"\b(?:find|work out|calculate|determine|what is|state)? ?(?:the )?(?:smallest|least|minimum|lowest)(?: possible)?(?: (?:integer|whole number))?(?: value)?(?: of)? (?-i:n)\b"#) != nil || text.take(#"\b(?:find|work out|calculate|determine|what is|state)? ?(?:the )?(?:smallest|least|minimum) (?:integer|whole number|value) (?-i:n)\b"#) != nil else { return nil }
        text.drop(#"\b(?:for which|such that|given that|that|satisfies|satisfying|integer|value|hence|if|so)\b"#)
        guard !text.isLeft(#"[A-Za-z0-9]"#) else { return nil }
        // 1 − cⁿ > L is cⁿ < 1 − L.
        let isTurned = !m[1].isEmpty, target = isTurned ? Paper.worked(.one - limit) : limit, c = Paper.size(base), t = Paper.size(target)
        let isUnder = (m[3] == "<" || m[3] == "≤") != isTurned, isStrict = m[3] == "<" || m[3] == ">"
        guard isUnder, c > 0, c < 1, t > 0, t < 1 else { return nil }
        let edge = log(t) / log(c)
        var n = Int(edge.rounded(.up))
        func works(_ n: Int) -> Bool { let v = pow(c, Double(n)); return isStrict ? v < t - 1e-13 : v <= t + 1e-13 }
        while !works(n) { n += 1 }
        while n > 1, works(n - 1) { n -= 1 }
        let sign = isStrict ? "<" : "≤", more = isStrict ? ">" : "≥"
        let shownPower = Expr.power(Paper.shown(base), .symbol("n"))
        return Paper.told("n", [MathLine(.symbol("n"), .integer(n))], (isTurned ? [Step("Get the power on its own", "Do the same to both sides until only the power is left on one of them.", [MathLine(shownPower, Paper.shown(target), relation: sign)])] : []) + [
            Step("Take logs of both sides", "log \(Paper.text(base)) is negative, so dividing by it turns the sign round.", [MathLine(parts: [.symbol("n"), .multiply([.function(.log, Paper.shown(target)), .power(.function(.log, Paper.shown(base)), .minusOne)])], relation: more), MathLine(parts: [.symbol("n"), Chances.rough(edge)], relation: more)]),
            Step("Take the next whole number", "n has to be whole, and it still has to fit.", [MathLine(.symbol("n"), .integer(n))])], text: input)
    }

    /// The limits past which a value is an outlier, from the quartiles.
    private static func limits(_ input: String) -> Problem? {
        guard input.range(of: "outlier", options: .caseInsensitive) != nil else { return nil }
        var text = PaperText(input, keepingUnits: true)
        for (low, digit) in zip("₁₂₃", "123") { text.rest = text.rest.replacingOccurrences(of: String(low), with: String(digit)) }
        let N = PaperText.number
        guard let a = text.take(#"\b(?:Q_?1|LQ|(?:the )?lower quartile)(?: is| =|=)? ?\#(N)(?!\d|\.\d)"#).flatMap({ PaperText.value($0[1]) }), let b = text.take(#"\b(?:Q_?3|UQ|(?:the )?upper quartile)(?: is| =|=)? ?\#(N)(?!\d|\.\d)"#).flatMap({ PaperText.value($0[1]) }), Paper.size(b) > Paper.size(a) else { return nil }
        // The rule, where it's said, has to be the usual one or another number of ranges.
        var times = Expr.fraction(3, 2)
        if let m = text.take(#"\b(?:more than |greater than |above |over )?(\d+(?:\.\d+)?) ?(?:×|x|\*|times)? ?(?:the )?(?:IQR|interquartile range|\(Q_?3 ?- ?Q_?1\))"#), let said = PaperText.value(m[1]) { times = said }
        while text.take(#"\b(?:\d+(?:\.\d+)?) ?(?:×|x|\*|times)? ?(?:the )?(?:IQR|interquartile range|\(Q_?3 ?- ?Q_?1\))"#) != nil {}
        guard let start = text.rest.range(of: PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let ask = String(text.rest[start.upperBound...]), story = String(text.rest[..<start.lowerBound])
        guard story.range(of: #"\d(?<!Q[13])"#, options: .regularExpression) == nil, ask.range(of: #"\d|\b(?:whether|if|any|how many)\b"#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        let isUpper = ask.range(of: #"\b(?:upper|largest|greatest|highest|above)\b"#, options: [.regularExpression, .caseInsensitive]) != nil, isLower = ask.range(of: #"\b(?:lower|smallest|least|lowest|below)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        guard ask.range(of: #"\b(?:limits?|bound(?:ary|aries|s)?|fences?|cut-?offs?)\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        let range = Paper.worked(b - a), step = Paper.worked(times * range), low = Paper.worked(a - step), high = Paper.worked(b + step)
        let wantsUpper = isUpper || !isLower, wantsLower = isLower || !isUpper
        var lines: [MathLine] = [], names: [MathLine] = []
        if wantsLower { lines.append(MathLine(.add([Paper.shown(a), .multiply([.minusOne, .multiply([Paper.shown(times), Paper.shown(range)])])]), Paper.shown(low))); names.append(MathLine(.symbol("lower limit"), Paper.shown(low))) }
        if wantsUpper { lines.append(MathLine(.add([Paper.shown(b), .multiply([Paper.shown(times), Paper.shown(range)])]), Paper.shown(high))); names.append(MathLine(.symbol("upper limit"), Paper.shown(high))) }
        return Paper.told("limits for outliers", names, [Step("Find the interquartile range", "Upper quartile less lower quartile.", [MathLine(.add([Paper.shown(b), .multiply([.minusOne, Paper.shown(a)])]), Paper.shown(range))]), Step("Go \(Paper.text(times)) of them past the quartile", "Multiply the interquartile range by \(Paper.text(times)). Add that to the upper quartile, or take it from the lower one.", lines)], text: input)
    }

    /// np = 6 and np(1 − p) = 4.2: divide one by the other for 1 − p.
    private static func binomialFrom(_ input: String) -> Problem? {
        var text = PaperText(input, keepingUnits: true)
        guard text.has(#"\bnp\b"#), let v = text.take(#"\bnp ?(?:\( ?1 ?- ?p ?\)|q) ?= ?\#(PaperText.number)(?!\d|\.\d)"#).flatMap({ PaperText.value($0[1]) }), let m = text.take(#"\bnp ?= ?\#(PaperText.number)(?!\d|\.\d)"#).flatMap({ PaperText.value($0[1]) }) else { return nil }
        text.drop(#"\b(?:find|solve|work out|calculate|hence|the|values?|of|(?-i:n)|(?-i:p)|and|to|for)\b"#)
        guard !text.isLeft(#"[A-Za-z0-9]"#), Paper.size(m) > 0 else { return nil }
        let q = Paper.worked(v / m), p = Paper.worked(.one - q), n = Paper.worked(m / p)
        guard Paper.size(p) > 0, Paper.size(p) < 1, let whole = n.number?.integer else { return nil }
        return Paper.told("n and p", [MathLine(.symbol("n"), .integer(whole)), MathLine(.symbol("p"), Paper.shown(p))], [
            Step("Divide the second by the first", "np cancels, which leaves 1 − p. Take that from 1 to get p.", [MathLine(.symbol("1 − p"), .multiply([Paper.shown(v), .power(Paper.shown(m), .minusOne)]), Paper.shown(q)), MathLine(.symbol("p"), Paper.shown(p))]),
            Step("Put p back in", "np = \(Paper.text(m)), so divide by p.", [MathLine(.symbol("n"), .multiply([Paper.shown(m), .power(Paper.shown(p), .minusOne)]), .integer(whole))])], text: input)
    }
}
