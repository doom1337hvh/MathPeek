import Foundation

/// Probabilities from the binomial and normal distributions, asked for in their own notation: X ~ B(10, 0.3), find P(X = 4);
/// X ~ N(50, 16), find a where P(X < a) = 0.8. Whole question or nothing: every number and every P(…) has to have been used.
enum Chances {
    static func problem(_ input: String) -> Problem? {
        // ("P(X = 3) =" asks for it.)
        guard let question = StatsText(input.replacingOccurrences(of: #"(\bP ?\([^()]+\)) ?= ?\??\s*$"#, with: "$1", options: .regularExpression)) else { return nil }
        if question.has(PaperText.argued) { return nil }
        if let plain = values(question, input) ?? HypothesisTests.problem(question, input) ?? notation(question, input) ?? ChanceStories.problem(question, input) ?? ChanceTables.problem(question, input) { return plain }
        if let counted = Counted.problem(question, input) ?? TwoStages.problem(question, input) ?? Mirrored.problem(question, input) ?? ChanceWording.problem(question, input) { return counted }
        return FurtherChances.problem(question, input) ?? ListSpread.problem(question, input)
    }

    /// One plain chance: what the longer questions are made of.
    static func plain(_ input: String) -> Problem? {
        guard let question = StatsText(input), !question.has(PaperText.argued) else { return nil }
        return notation(question, input) ?? ChanceStories.problem(question, input)
    }

    /// One of these questions, whoever answers it: the plain rules mustn't take P(X = 3) for P times something.
    static func isItsKind(_ input: String) -> Bool {
        guard let question = StatsText(input) else { return false }
        return question.has(#"~ ?(?:B|N|Bin|Po|Geo|U) ?\(|Φ|\bnormally distributed\b|\b(?:binomial|normal|poisson) distribution\b"#)
    }

    // MARK: Numbers

    /// The chance of a standard normal value being less than this.
    static func below(_ z: Double) -> Double { 0.5 * erfc(-z / 2.0.squareRoot()) }

    /// The z with this much below it.
    static func z(for area: Double) -> Double? {
        guard area > 0, area < 1 else { return nil }
        // Halving a range that's sure to hold it, down to the last figure.
        var low = -12.0, high = 12.0
        for _ in 0..<200 {
            let middle = (low + high) / 2
            if below(middle) < area { low = middle } else { high = middle }
        }
        let found = (low + high) / 2
        return abs(found) < 1e-12 ? 0 : found
    }

    static func choose(_ n: Int, _ r: Int) -> Double {
        guard r >= 0, r <= n else { return 0 }
        return (0..<min(r, n - r)).reduce(1.0) { ($0 * Double(n - $1) / Double($1 + 1)).rounded() }
    }

    static func binomial(_ n: Int, _ p: Double, _ r: Int) -> Double {
        guard r >= 0, r <= n else { return 0 }
        if n <= 50 { return choose(n, r) * pow(p, Double(r)) * pow(1 - p, Double(n - r)) }
        let ways = lgamma(Double(n) + 1) - lgamma(Double(r) + 1) - lgamma(Double(n - r) + 1)
        return p <= 0 ? (r == 0 ? 1 : 0) : (p >= 1 ? (r == n ? 1 : 0) : exp(ways + Double(r) * log(p) + Double(n - r) * log(1 - p)))
    }

    static func binomial(_ n: Int, _ p: Double, from low: Int, to high: Int) -> Double {
        low > high ? 0 : (max(0, low)...min(n, max(high, 0))).reduce(0) { $0 + ($1 >= low && $1 <= high ? binomial(n, p, $1) : 0) }
    }

    /// The exact chance, where it's a fraction short enough to be wanted: 25/216.
    static func exact(_ n: Int, _ p: Expr, from low: Int, to high: Int) -> Expr? {
        guard let p = p.number?.rational, n <= 12, low <= high, let q = Rational(1) - p else { return nil }
        func power(_ base: Rational, _ times: Int) -> Rational? { (0..<times).reduce(Rational(1) as Rational?) { have, _ in have.flatMap { $0 * base } } }
        var total = Rational(0)
        for r in max(0, low)...min(n, max(high, 0)) where r >= low {
            guard let yes = power(p, r), let no = power(q, n - r), let part = yes * no, let part = part * Rational(Int(choose(n, r))), let sum = total + part else { return nil }
            total = sum
        }
        return total.denominator <= 100_000 ? .number(.exact(total)) : nil
    }

    /// ¹⁰C₄, as it's printed.
    static func ways(_ n: Int, _ r: Int) -> Expr {
        let up: [Character: Character] = ["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹"]
        let down: [Character: Character] = ["0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉"]
        return .symbol(String(String(n).map { up[$0] ?? $0 }) + "C" + String(String(r).map { down[$0] ?? $0 }))
    }

    /// A probability or z-value for a line of working, to four places.
    static func rough(_ value: Double) -> Expr { .number(.real((value * 10_000).rounded() / 10_000)) }
    static func line(_ name: String, _ value: Double) -> MathLine {
        let short = (value * 10_000).rounded() / 10_000
        return MathLine(.symbol(name), .number(.real(short)), relation: abs(short - value) < 1e-9 ? "=" : "≈")
    }

    static func answer(_ question: String, _ value: Double, exact: Expr? = nil, unit: String? = nil, note: String? = nil, _ steps: [Step], text: String) -> Problem? {
        guard value.isFinite else { return nil }
        if let exact, let fraction = exact.number?.rational, !PaperText.stops(fraction) || fraction.denominator <= 10_000 {
            return Paper.told(question, exact, unit: unit, decimals: false, note: note, steps, text: text)
        }
        return Paper.told(question, .number(.real(value)), unit: unit, decimals: true, note: note, steps, text: text)
    }

    // MARK: Φ worked out in a sum

    /// "1 − Φ(1.2)", "Φ⁻¹(0.9)", "2Φ(1) − 1": each Φ is a number from the tables, and the rest is a sum.
    private static func values(_ question: StatsText, _ input: String) -> Problem? {
        var text = question.text
        guard text.contains("Φ"), text.count <= 80 else { return nil }
        text = text.replacingOccurrences(of: #"^(?:find|work out|calculate|evaluate|use tables to find|write down)(?: the value of)? "#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"[ .=?]+$"#, with: "", options: .regularExpression)
        guard text.range(of: #"[A-Za-z]{2}|[=<>~]"#, options: .regularExpression) == nil || text.range(of: #"^Φ ?\([^()]*\) ?= ?0?\.\d+$"#, options: .regularExpression) != nil else { return nil }
        // "Φ(1.2) = 0.8849" says its own value.
        if text.contains("=") { return nil }
        var lines: [MathLine] = [], isInverse = false
        for _ in 0..<4 {
            guard let start = text.range(of: #"Φ(?:\^-1)? ?\("#, options: .regularExpression) else { break }
            var depth = 1, end = start.upperBound
            while end < text.endIndex {
                if text[end] == "(" { depth += 1 } else if text[end] == ")" { depth -= 1 }
                if depth == 0 { break }
                end = text.index(after: end)
            }
            guard depth == 0, let inside = Parser.expression(String(text[start.upperBound..<end])), inside.symbols.isEmpty, let size = inside.evaluate() else { return nil }
            let inverse = text[start].contains("-1")
            isInverse = isInverse || inverse
            guard let value = inverse ? z(for: size) : below(size) else { return nil }
            let shown = Engine.presentNumber(Paper.worked(inside), decimals: true).0
            lines.append(line((inverse ? "Φ⁻¹(" : "Φ(") + Format.text(shown) + ")", value))
            // (Twice Φ(1) is written with nothing between them.)
            let before = text[..<start.lowerBound].last { $0 != " " }
            text.replaceSubrange(start.lowerBound...end, with: (before.map { $0.isNumber || $0 == ")" } == true ? " × " : "") + "(" + String(format: "%.12f", value) + ")")
        }
        guard !lines.isEmpty, !text.contains("Φ"), let sum = Parser.expression(text), sum.symbols.isEmpty, let value = sum.evaluate(), value.isFinite else { return nil }
        var steps = [Step(isInverse ? "Look up the z-value" : "Look up each Φ", isInverse ? "Φ⁻¹(p) is the z with an area of p to its left under the standard normal curve." : "Φ(z) is the area to the left of z under the standard normal curve: P(Z < z).", lines)]
        if text.contains(where: { "+-×*/".contains($0) }) { steps.append(Step("Work out the sum", "Put those values in place of each Φ.", [MathLine(.number(.real(value)))])) }
        return answer(question.text.trimmingCharacters(in: CharacterSet(charactersIn: " .=?")).replacingOccurrences(of: "^-1", with: "⁻¹").replacingOccurrences(of: "-", with: "−"), value, steps, text: input)
    }

    // MARK: Events

    /// What's inside P(…): a value, or a range with either end open. An end is a number or a letter to find.
    struct Event: Equatable {
        enum End: Equatable { case number(Expr), letter(String), minusLetter(String) }
        var low: End?, high: End?, includesLow = false, includesHigh = false, isPoint = false
        var name: String
        var isOfMean = false

        var letters: [String] { [low, high].compactMap { if case .letter(let l)? = $0 { l } else if case .minusLetter(let l)? = $0 { l } else { nil } } }
        var isPlain: Bool { letters.isEmpty }

        /// "X < 55", "24 < X ≤ 37", "X = 4".
        init?(_ written: String, of letter: String) {
            let end = #"(-? ?(?:\d+(?:\.\d+)?(?:/\d+)?|[a-zμ]))"#
            let text = written.trimmingCharacters(in: .whitespaces)
            func groups(_ pattern: String) -> [String]? {
                guard let regex = Patterns.expression(pattern: "^" + pattern + "$"), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
                return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
            }
            func value(_ written: String) -> End? {
                let plain = written.replacingOccurrences(of: " ", with: "")
                if let last = plain.last, last.isLetter { return plain.hasPrefix("-") ? .minusLetter(String(last)) : .letter(String(last)) }
                return PaperText.value(plain).map(End.number)
            }
            name = text.replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "bar", with: "\u{0304}").replacingOccurrences(of: #" ?([<>=≤≥]) ?"#, with: " $1 ", options: .regularExpression)
            // (A fraction in the name would be drawn as one.)
            name = name.replacingOccurrences(of: "/", with: "∕")
            isOfMean = text.contains(letter + "bar")
            let v = letter + "(?:bar)?"
            if let m = groups(v + " ?([<>=≤≥]) ?" + end) {
                guard let e = value(m[2]) else { return nil }
                switch m[1] {
                case "=": low = e; high = e; includesLow = true; includesHigh = true; isPoint = true
                case "<", "≤": high = e; includesHigh = m[1] == "≤"
                default: low = e; includesLow = m[1] == "≥"
                }
            } else if let m = groups(end + " ?([<≤]) ?" + v + " ?([<≤]) ?" + end) {
                guard let a = value(m[1]), let b = value(m[4]) else { return nil }
                low = a; high = b; includesLow = m[2] == "≤"; includesHigh = m[3] == "≤"
            } else if let m = groups(end + " ?([<>≤≥]) ?" + v) {
                guard let e = value(m[1]) else { return nil }
                if m[2] == "<" || m[2] == "≤" { low = e; includesLow = m[2] == "≤" } else { high = e; includesHigh = m[2] == "≥" }
            } else { return nil }
        }

        /// The whole numbers in it, out of 0 to n. Nil where an end isn't a whole number: a misread one.
        func whole(_ n: Int) -> (low: Int, high: Int)? {
            func number(_ end: End) -> Int? { if case .number(let value) = end { value.number?.integer } else { nil } }
            var a = 0, b = n
            if let low { guard let value = number(low) else { return nil }; a = includesLow ? value : value + 1 }
            if let high { guard let value = number(high) else { return nil }; b = includesHigh ? value : value - 1 }
            return (max(a, 0), min(b, n))
        }
    }

    // MARK: The question in notation

    private static func notation(_ question: StatsText, _ input: String) -> Problem? {
        var text = question
        guard let said = Distribution(&text) else { return nil }
        if case .binomial(nil, let p?) = said.kind, let found = fewestTries(p, said.letter, text, input) { return found }
        // Every P(…), with its value where it's given one.
        var given: [(Event, Expr)] = [], asked: [Event] = []
        while let m = text.takeCased(#"\bP ?\(([^()]+)\)(?: ?= ?(\d+(?:\.\d+)?(?:/\d+)?)(?!\d|\.\d|/| ?[-+×*]))?"#) {
            guard let event = Event(m[1], of: said.letter) else { return nil }
            if let value = PaperText.value(m[2]) { given.append((event, value)) } else { asked.append(event) }
        }
        guard asked.count <= 1, given.count <= 2 else { return nil }
        // How the answer is to be given isn't part of what's asked.
        text.dropForms()
        var sample: Int?
        if let m = text.takeCased(#"\b(?:a |the )?(?:random )?(?:sample|samples) of (?:size )?(\d+)(?: observations?| values?| (?:is|are) taken(?: from \w+)?)*|\b(?:mean of )(\d+) (?:random |independent )*observations\b|\b(\d+) (?:random |independent )*observations\b"#) {
            sample = Int(m[1...].first { !$0.isEmpty } ?? "")
            guard let sample, sample > 1 else { return nil }
        }
        switch said.kind {
        case .binomial(let n, let p): return sample == nil ? binomial(n, p, said, given, asked, &text, input) : nil
        case .normal(let mean, let sd, let variance): return normal(mean, sd, variance, said, given, asked, sample, &text, input)
        }
    }

    /// X ~ B(n, p) or X ~ N(μ, σ²), with a letter where a number isn't known.
    private struct Distribution {
        enum Kind { case binomial(Expr?, Expr?), normal(mean: Expr?, sd: Expr?, variance: Expr?) }
        var letter: String, kind: Kind

        init?(_ text: inout StatsText) {
            let N = #"(-?\d+(?:\.\d+)?(?:/\d+)?)"#
            // Two distributions in one question (an approximation, two groups) is another kind.
            guard text.count(#"~ ?(?:B|N|Bin) ?\("#) <= 1 else { return nil }
            if let m = text.takeCased(#"\b([A-Z]) ?~ ?(?:B|Bin) ?\( ?(\d+|n) ?, ?(\d+(?:\.\d+)?(?:/\d+)?|p) ?\)"#)
                ?? text.takeCased(#"\b([A-Z]) (?:has|follows|is distributed as|has the distribution|follows the distribution|has a|can be modelled by|is modelled by)(?: the| a| an)?(?: binomial)?(?: distribution)? ?(?:B|Bin) ?\( ?(\d+|n) ?, ?(\d+(?:\.\d+)?(?:/\d+)?|p) ?\)"#)
                ?? text.takeCased(#"\b([A-Z]) (?:has|follows|is)(?: the| a)? binomial(?:ly)? (?:distribution|distributed) with(?: parameters)? n ?= ?(\d+)(?: and|,) ?p ?= ?(\d+(?:\.\d+)?(?:/\d+)?)"#) {
                letter = m[1]
                let p = PaperText.value(m[3])
                if let p { guard (0...1).contains(Paper.size(p)) else { return nil } }
                if let n = Int(m[2]) { guard (1...5000).contains(n) else { return nil } }
                kind = .binomial(PaperText.value(m[2]), p)
                return
            }
            if let m = text.takeCased(#"\b([A-Z]) ?~ ?N ?\( ?(-?\d+(?:\.\d+)?(?:/\d+)?|μ|m) ?, ?(\d+(?:\.\d+)?(?:/\d+)?|σ)( ?\^ ?2)? ?\)"#)
                ?? text.takeCased(#"\b([A-Z]) (?:has|follows|is distributed as|has the distribution|follows the distribution|can be modelled by|is modelled by)(?: the| a)?(?: normal)?(?: distribution)? ?N ?\( ?(-?\d+(?:\.\d+)?(?:/\d+)?|μ|m) ?, ?(\d+(?:\.\d+)?(?:/\d+)?|σ)( ?\^ ?2)? ?\)"#) {
                letter = m[1]
                let second = PaperText.value(m[3])
                if let second { guard Paper.size(second) > 0 else { return nil } } else { guard !m[4].isEmpty else { return nil } }
                let sd = second.map { m[4].isEmpty ? Paper.worked($0.squareRoot()) : $0 }, variance = second.map { m[4].isEmpty ? $0 : Paper.worked($0 * $0) }
                kind = .normal(mean: PaperText.value(m[2]), sd: sd, variance: variance)
                return
            }
            // "X is normally distributed with mean 75 and standard deviation 8."
            let unit = #" ?(?:cm|mm|km|kg|mg|ml|hours?|minutes?|seconds?|years?|days?|marks?|grams?|metres?|g|m|s|l)\b"#
            if let m = text.takeCased(#"(?:\b[Tt]he [^.;¦\d=<>~]{3,80}?,? )?\b([A-Z])(?:"# + unit + #")?,? (?:is|has|follows)(?: the| a)? (?:normally distributed|normal distribution),? with(?: an?| the)?(?: unknown)? mean(?: of| μ ?=|,? ?μ ?=)? ?(-?\d+(?:\.\d+)?|μ)(?:"# + unit + #")?(?: and| ,|,)?(?: with)?(?: an?)?(?: unknown)? (standard deviation|variance)(?: of| σ(?: ?\^ ?2)? ?=| =)? ?(\d+(?:\.\d+)?|σ(?: ?\^ ?2)?)(?!\d|\.\d|/)(?:"# + unit + #"(?: ?\^ ?2)?)?"#) {
                let mean = PaperText.value(m[2]), second = PaperText.value(m[4])
                if let second { guard Paper.size(second) > 0 else { return nil } } else { guard (m[3] == "variance") == m[4].contains("2") else { return nil } }
                letter = m[1]
                kind = m[3] == "variance" ? .normal(mean: mean, sd: second.map { Paper.worked($0.squareRoot()) }, variance: second) : .normal(mean: mean, sd: second, variance: second.map { Paper.worked($0 * $0) })
                return
            }
            // "Y has a normal distribution with mean 50. Given that P(Y < 45) = 0.15, find the standard deviation": the other one's what it's for.
            if let m = text.takeCased(#"(?:\b[Tt]he [^.;¦\d=<>~]{3,80}?,? )?\b([A-Z])(?:"# + unit + #")?,? (?:is|has|follows)(?: the| a)? (?:normally distributed|normal distribution),? with(?: an?| the)? (mean|standard deviation|variance)(?: of| [μσ](?: ?\^ ?2)? ?=| =)? ?(-?\d+(?:\.\d+)?)(?!\d|\.\d|/)(?:"# + unit + #"(?: ?\^ ?2)?)?(?= ?[.,;¦])"#), let value = PaperText.value(m[3]), m[2] == "mean" || Paper.size(value) > 0 {
                letter = m[1]
                switch m[2] {
                case "mean": kind = .normal(mean: value, sd: nil, variance: nil)
                case "variance": kind = .normal(mean: nil, sd: Paper.worked(value.squareRoot()), variance: value)
                default: kind = .normal(mean: nil, sd: value, variance: Paper.worked(value * value))
                }
                return
            }
            // "Z is the standard normal variable"; and on its own, P(Z < −1.2).
            if text.takeCased(#"\b(?:where |and |the )?(?:random variable )?Z (?:is|has|follows)(?: the| a)? standard(?:ised)? normal(?: distribution| variable| random variable)?"#) != nil || (text.has(#"\bP ?\( ?(?:-? ?\w+(?:\.\d+)? ?[<≤] ?)?Z ?[<>≤≥]"#) && !text.has("~")) {
                letter = "Z"
                kind = .normal(mean: .zero, sd: .one, variance: .one)
                return
            }
            _ = N
            return nil
        }
    }

    // MARK: Binomial

    /// "X ~ B(n, 0.2). Find the smallest n for which P(X ≥ 1) > 0.95": all of them failing has to be unlikely enough.
    private static func fewestTries(_ p: Expr, _ X: String, _ story: StatsText, _ input: String) -> Problem? {
        var text = story
        guard let m = text.takeCased(#"\bP ?\( ?\#(X) ?(≥ ?1|> ?0|= ?0|< ?1) ?\) ?([<>≤≥]) ?(0?\.\d+|\d+/\d+)(?![\d/])"#), let limit = PaperText.value(m[3].hasPrefix(".") ? "0" + m[3] : m[3]), Paper.size(p) > 0, Paper.size(p) < 1,
              text.take(#"\b(?:find |work out |calculate |determine |what is |state )?(?:the )?(?:smallest|least|minimum|lowest)(?: possible)?(?: (?:integer|whole number))?(?: value)?(?: of)? (?-i:n)\b"#) != nil else { return nil }
        text.drop(#"\bsatisf(?:ies|ying)\b"#)
        guard text.isPlainStory else { return nil }
        let isSome = m[1].contains("≥") || m[1].contains(">"), isStrict = m[2] == "<" || m[2] == ">"
        // P(X ≥ 1) > 0.95 is P(X = 0) < 0.05.
        guard (m[2] == ">" || m[2] == "≥") == isSome else { return nil }
        let q = Paper.worked(.one - p), target = isSome ? Paper.worked(.one - limit) : limit, c = Paper.size(q), t = Paper.size(target)
        guard t > 0, t < 1 else { return nil }
        let edge = log(t) / log(c)
        var n = max(1, Int(edge.rounded(.down)) - 1)
        while isStrict ? pow(c, Double(n)) >= t - 1e-13 : pow(c, Double(n)) > t + 1e-13 { n += 1 }
        let sign = isStrict ? "<" : "≤", more = isStrict ? ">" : "≥", power = Expr.power(Paper.shown(q), .symbol("n"))
        return Paper.told("n", [MathLine(.symbol("n"), .integer(n))], [
            Step("Write it with P(\(X) = 0)", isSome ? "At least one is everything but none, so none has to have a chance under \(Paper.text(target))." : "None at all: every one of the n fails.", [MathLine(.symbol("P(\(X) = 0)"), power), MathLine(power, Paper.shown(target), relation: sign)]),
            Step("Take logs of both sides", "log \(Paper.text(q)) is negative, so dividing by it turns the sign round.", [MathLine(parts: [.symbol("n"), .multiply([.function(.log, Paper.shown(target)), .power(.function(.log, Paper.shown(q)), .minusOne)])], relation: more), MathLine(parts: [.symbol("n"), rough(edge)], relation: more)]),
            Step("Take the next whole number", "n counts tries, so it has to be whole.", [MathLine(.symbol("n"), .integer(n))])], text: input)
    }

    private static func binomial(_ size: Expr?, _ p: Expr?, _ said: Distribution, _ given: [(Event, Expr)], _ asked: [Event], _ text: inout StatsText, _ input: String) -> Problem? {
        let X = said.letter
        // E(X) = 14, Var(X) = 4.2, given or asked for.
        var facts: [String: Expr] = [:]
        for (name, pattern) in [("mean", #"(?:E ?\( ?\#(X) ?\)|\b(?:the )?mean(?: of \#(X))?|\b(?:the )?expected value(?: of \#(X))?|μ)"#), ("variance", #"(?:Var ?\( ?\#(X) ?\)|\b(?:the )?variance(?: of \#(X))?|σ\^2)"#), ("deviation", #"(?:\b(?:the )?standard deviation(?: of \#(X))?|σ(?!\^))"#)] {
            if let m = text.takeCased(pattern + #" ?(?:=|is|of) ?(\d+(?:\.\d+)?(?:/\d+)?)"#) { facts[name] = PaperText.value(m[1]) }
        }
        text.drop(#"\b(?:the )?(?:discrete )?(?:random )?variable \#(X)?\b|\b(?:a |the )?binomial distribution\b"#)
        guard var ask = text.ask() else { return asked.count == 1 && text.isPlainStory ? binomial(size, p, asked[0], X, input) : nil }
        guard text.isPlainStory else { return nil }
        // P(X = 4)
        if let event = asked.first {
            guard given.isEmpty, facts.isEmpty, ask.isEmptyStory else { return nil }
            return binomial(size, p, event, X, input)
        }
        // "the probability that X is exactly 6"
        if ask.takeCased(#"\b(?:the )?probability (?:that )?"#) != nil {
            guard given.isEmpty, facts.isEmpty, let count = Count(&ask.rest, subject: #"\b\#(X)(?: is| takes(?: the value)?| equals| has(?: the| a) value)?"#), ask.isEmptyStory else { return nil }
            guard let n = size?.number?.integer, let range = count.range(n) else { return nil }
            return binomial(size, p, low: range.low, high: range.high, name: "P(\(count.name(X)))", X, input)
        }
        if given.count == 1, facts.isEmpty, p == nil, let n = size?.number?.integer, let range = given[0].0.whole(n), ask.takeCased(#"\b(?:the )?(?:values? of )?p\b"#) != nil, ask.isEmptyStory {
            // None, or all of them, is one power: (1 − p)ⁿ or pⁿ.
            let v = Paper.size(given[0].1), isNone = range == (0, 0) || range == (1, n), isWhole = range == (0, 0) || range == (n, n)
            guard n > 1, isWhole || range == (1, n) || range == (0, n - 1), v > 0, v < 1 else { return nil }
            let left = isWhole ? given[0].1 : Paper.worked(.one - given[0].1), root = pow(Paper.size(left), 1 / Double(n)), found = isNone ? 1 - root : root
            // (The chance was rounded, so only three places of this can be right.)
            let short = Expr.number(.real((found * 1000).rounded() / 1000)), base: Expr = isNone ? .add([.one, .multiply([.minusOne, .symbol("p")])]) : .symbol("p")
            var steps = isWhole ? [] : [Step("Take it from 1", "The probabilities add up to 1, so that leaves the chance of \(isNone ? "none" : "all of them").", [MathLine(.symbol(isNone ? "P(\(X) = 0)" : "P(\(X) = \(n))"), .add([.one, .multiply([.minusOne, Paper.shown(given[0].1)])]), Paper.shown(left))])]
            steps.append(Step("Write it as a power", isNone ? "None at all means that every one of the \(n) fails, and each fails with chance 1 − p." : "All of them means that every one of the \(n) works, each with chance p.", [MathLine(.power(base, .integer(n)), Paper.shown(left))]))
            steps.append(Step("Take the \(n)th root", isNone ? "That leaves 1 − p, so take it from 1." : "That undoes the power.", [MathLine(base, rough(root), relation: "≈")] + (isNone ? [MathLine(.symbol("p"), short, relation: "≈")] : [])))
            return Paper.told("p", [MathLine(parts: [.symbol("p"), short], relation: "≈")], steps, text: input)
        }
        guard given.isEmpty else { return nil }
        // Which of its amounts.
        var wanted: [String] = []
        for (name, pattern) in [("mean", #"E ?\( ?\#(X) ?\)|\b(?:the )?(?:mean|expected value|expectation)(?: of \#(X))?|μ"#), ("variance", #"Var ?\( ?\#(X) ?\)|\b(?:the )?variance(?: of \#(X))?|σ\^2"#), ("deviation", #"\b(?:the )?standard deviation(?: of \#(X))?|\bs\.?d\.?(?: of \#(X))?|σ(?!\^)"#),
                                ("n", #"\b(?:the )?(?:values? of )?n\b"#), ("p", #"\b(?:the )?(?:values? of )?p\b"#)] where ask.takeCased(pattern) != nil { wanted.append(name) }
        guard !wanted.isEmpty, ask.isEmptyStory else { return nil }
        func show(_ e: Expr) -> Expr { Paper.shown(e) }
        // n and p known: np, np(1 − p).
        if let n = size, let p, facts.isEmpty, !wanted.contains("n"), !wanted.contains("p") {
            let q = Paper.worked(.one - p), mean = Paper.worked(n * p), variance = Paper.worked(n * p * q), sd = Paper.worked(variance.squareRoot())
            var steps: [Step] = [], answers: [MathLine] = []
            if wanted.contains("mean") {
                steps.append(Step("Use mean = np", "Multiply how many tries there are by the chance each time.", [MathLine(.symbol("E(\(X))"), .multiply([show(n), show(p)]), show(mean))]))
                answers.append(MathLine(.symbol("E(\(X))"), show(mean)))
            }
            if wanted.contains("variance") || wanted.contains("deviation") {
                steps.append(Step("Use variance = np(1 − p)", "1 − p is the chance of it not happening.", [MathLine(.symbol("Var(\(X))"), .multiply([show(n), show(p), show(q)]), show(variance))]))
                if wanted.contains("variance") { answers.append(MathLine(.symbol("Var(\(X))"), show(variance))) }
            }
            let root = Paper.answer(sd, decimals: true)
            if wanted.contains("deviation") {
                steps.append(Step("Take the square root", "The standard deviation is the square root of the variance.", [MathLine(.symbol("σ"), .power(show(variance), .half), root.value)]))
                answers.append(MathLine(.symbol("σ"), root.value))
            }
            if answers.count == 1 { answers[0].parts.removeFirst() }
            return Paper.told(wanted.map { $0 == "deviation" ? "standard deviation" : $0 }.joined(separator: " and "), answers, steps, text: input)
        }
        // One of them, or both, from the mean and the variance.
        let mean = facts["mean"], variance = facts["variance"] ?? facts["deviation"].map { Paper.worked($0 * $0) }
        var steps: [Step] = [], n = size, chance = p
        if n == nil, chance == nil, let mean, let variance {
            let q = Paper.worked(variance / mean), found = Paper.worked(.one - q), size = Paper.worked(mean / found)
            steps = [Step("Write the mean and variance in n and p", "The mean is np, and the variance is np(1 − p).", [MathLine(.symbol("np"), show(mean)), MathLine(.symbol("np(1 − p)"), show(variance))]),
                     Step("Divide the second by the first", "np cancels, which leaves 1 − p. Take that from 1 to get p.", [MathLine(.symbol("1 − p"), .multiply([show(variance), .power(show(mean), .minusOne)]), show(q)), MathLine(.symbol("p"), show(found))]),
                     Step("Put p back in", "np is the mean, so divide the mean by p.", [MathLine(.symbol("n"), .multiply([show(mean), .power(show(found), .minusOne)]), show(size))])]
            n = size; chance = found
        } else if n == nil, let p, let mean, variance == nil {
            n = Paper.worked(mean / p)
            steps = [Step("Use mean = np", "Put in the two you know, then divide to get n.", [MathLine(.multiply([show(p), .symbol("n")]), show(mean)), MathLine(.symbol("n"), show(n!))])]
        } else if n == nil, let p, let variance, mean == nil {
            n = Paper.worked(variance / (p * (.one - p)))
            steps = [Step("Use variance = np(1 − p)", "Put in the ones you know, then divide to get n.", [MathLine(.multiply([show(p), show(Paper.worked(.one - p)), .symbol("n")]), show(variance)), MathLine(.symbol("n"), show(n!))])]
        } else if chance == nil, let n, let mean, variance == nil {
            chance = Paper.worked(mean / n)
            steps = [Step("Use mean = np", "Put in the two you know, then divide to get p.", [MathLine(.multiply([show(n), .symbol("p")]), show(mean)), MathLine(.symbol("p"), show(chance!))])]
        } else { return nil }
        guard let n, let chance, let count = n.number?.integer, count > 0, (0...1).contains(Paper.size(chance)) else { return nil }
        let answers = wanted.compactMap { name -> MathLine? in name == "n" ? MathLine(.symbol("n"), show(n)) : (name == "p" ? MathLine(.symbol("p"), show(chance)) : nil) }
        guard answers.count == wanted.count else { return nil }
        return Paper.told(wanted.joined(separator: " and "), answers, steps, text: input)
    }

    private static func binomial(_ n: Expr?, _ p: Expr?, _ event: Event, _ X: String, _ input: String) -> Problem? {
        guard !event.isOfMean, let size = n?.number?.integer, let range = event.whole(size) else { return nil }
        return binomial(n, p, low: range.low, high: range.high, name: "P(\(event.name))", X, input)
    }

    /// The chance of from `low` to `high` successes in n tries, with its working.
    static func binomial(_ n: Expr?, _ p: Expr?, low: Int, high: Int, name: String, _ X: String, lead: [Step] = [], byHand: [Step]? = nil, asPercentage: Bool = false, _ input: String) -> Problem? {
        guard let n = n?.number?.integer, let p, low <= high, high >= 0, low <= n else { return nil }
        let size = Paper.size(p), q = Paper.worked(.one - p), decimals = input.range(of: #"\d\.\d|%"#, options: .regularExpression) != nil
        let value = binomial(n, size, from: low, to: high), exactly = decimals ? nil : exact(n, p, from: low, to: high)
        func one(_ r: Int) -> MathLine {
            var parts: [Expr] = []
            if r > 0, r < n { parts.append(ways(n, r)) }
            if r > 0 { parts.append(r == 1 ? Paper.shown(p) : .power(Paper.shown(p), .integer(r))) }
            if r < n { parts.append(n - r == 1 ? Paper.shown(q) : .power(Paper.shown(q), .integer(n - r))) }
            let chance = binomial(n, size, r)
            return MathLine(parts: [.symbol("P(\(X) = \(r))"), parts.count == 1 ? parts[0] : .multiply(parts), exactly != nil ? exact(n, p, from: r, to: r) ?? rough(chance) : rough(chance)],
                            relation: exactly != nil || abs((chance * 10_000).rounded() / 10_000 - chance) < 1e-9 ? "=" : "≈")
        }
        let formula = "P(\(X) = r) = ⁿCᵣ pʳ(1 − p)ⁿ⁻ʳ, with n = \(n) and p = \(Paper.text(p))."
        var steps = lead
        /// P(X ≤ r) in one line.
        func upTo(_ r: Int) -> MathLine { line(r == 0 ? "P(\(X) = 0)" : "P(\(X) ≤ \(r))", binomial(n, size, from: 0, to: r)) }
        if let byHand {
            steps = byHand
        } else if low == high {
            steps.append(Step("Use the binomial formula", formula, [one(low)]))
        } else if low == 0, high == n {
            steps.append(Step("That's every value it can take", "", [MathLine(.symbol(name), .one)]))
        } else if high - low <= 2, !(low <= 3 && high == n && n - low > low) || n - low <= 2 {
            steps.append(Step("Use the binomial formula for each value", formula, (low...high).map(one)))
            steps.append(Step("Add them", "They can't happen together, so add their chances.", [exactly.map { MathLine(.symbol(name), $0) } ?? line(name, value)]))
        } else if high == n {
            steps.append(Step("Write it as 1 minus the rest", "Which values of \(X) does it leave out? All the probabilities add up to 1.", [MathLine(.symbol(name), .symbol(low == 1 ? "1 − P(\(X) = 0)" : "1 − P(\(X) ≤ \(low - 1))"))]))
            steps.append(low <= 3 ? Step("Use the binomial formula", formula, (0..<low).map(one) + (low > 1 ? [upTo(low - 1)] : [])) : Step("Find P(\(X) ≤ \(low - 1))", "From the binomial tables, or a calculator's cumulative binomial with n = \(n) and p = \(Paper.text(p)).", [upTo(low - 1)]))
            steps.append(Step("Take it from 1", "What's left is the chance you want.", [exactly.map { MathLine(.symbol(name), $0) } ?? line(name, value)]))
        } else if low == 0 {
            steps.append(Step("Add up P(\(X) = 0) to P(\(X) = \(high))", "The binomial tables, or a calculator's cumulative binomial with n = \(n) and p = \(Paper.text(p)), give this in one go.", [line(name, value)]))
        } else {
            steps.append(Step("Take one cumulative probability from another", "Everything up to \(high), less everything up to \(low - 1).", [MathLine(.symbol(name), .symbol("P(\(X) ≤ \(high)) − P(\(X) ≤ \(low - 1))"))]).hinted(nil, "Everything up to the top value, less everything below the bottom one. Watch which values count."))
            steps.append(Step("Find them both", "From the binomial tables, or a calculator's cumulative binomial with n = \(n) and p = \(Paper.text(p)).", [upTo(high), upTo(low - 1)]))
            steps.append(Step("Take one from the other", "That leaves only the values you want.", [line(name, value)]))
        }
        if asPercentage { return answer(name, value * 100, unit: "%", steps, text: input) }
        return answer(name, value, exact: exactly, steps, text: input)
    }

    // MARK: Normal

    /// How the working for a normal probability goes: each end as a z-value, then the areas.
    static func area(_ event: Event, mean: Expr, sd: Expr, sdText: Expr? = nil, _ X: String) -> (value: Double, steps: [Step])? {
        func number(_ end: Event.End?) -> Expr?? { switch end { case nil: .some(nil); case .number(let value)?: .some(value); default: nil } }
        guard let low = number(event.low), let high = number(event.high) else { return nil }
        if event.isPoint { return (0, [Step("One exact value has no area", "A continuous variable takes any single value with probability 0.", [MathLine(.symbol("P(\(event.name))"), .zero)]).hinted("Think of the area under the curve", "Probability is area under the curve. How wide is the strip at exactly one value?")]) }
        let m = Paper.size(mean), s = Paper.size(sd)
        guard s > 0 else { return nil }
        func z(_ x: Expr) -> Double { (Paper.size(x) - m) / s }
        let isStandard = m == 0 && s == 1
        func lines(_ x: Expr) -> MathLine {
            let value = z(x), short = (value * 10_000).rounded() / 10_000
            return MathLine(parts: [.symbol("z"), .multiply([.add([Paper.shown(x), .multiply([.minusOne, Paper.shown(mean)])]), .power(sdText ?? Paper.shown(sd), .minusOne)]), .number(.real(short))], relation: abs(short - value) < 1e-9 ? "=" : "≈")
        }
        func text(_ z: Double) -> String { Format.text(rough(z)) }
        var steps: [Step] = []
        if !isStandard { steps.append(Step(low != nil && high != nil ? "Change both ends to z-values" : "Change it to a z-value", "z = (x − μ) ÷ σ.", [low, high].compactMap { $0 }.map(lines))) }
        let name = "P(\(event.name))"
        switch (low, high) {
        case (nil, let high?):
            let value = below(z(high))
            steps.append(Step("Find the area to the left", "From the normal tables or a calculator.", [line(isStandard ? name : "P(Z < \(text(z(high))))", value)]))
            return (value, steps)
        case (let low?, nil):
            let value = below(-z(low))
            steps.append(Step("Find the area to the right", "It's 1 less the area to the left.", [line("P(Z < \(text(z(low))))", 1 - value), line(name, value)]))
            return (value, steps)
        case (let low?, let high?):
            guard z(low) < z(high) else { return nil }
            let value = z(low) > 0 ? below(-z(low)) - below(-z(high)) : below(z(high)) - below(z(low))
            steps.append(Step("Take one area from the other", "The area to the left of the top end, less the area to the left of the bottom end.", [line("P(Z < \(text(z(high))))", below(z(high))), line("P(Z < \(text(z(low))))", below(z(low))), line(name, value)]))
            return (value, steps)
        default: return nil
        }
    }

    private static func normal(_ mean: Expr?, _ sd: Expr?, _ variance: Expr?, _ said: Distribution, _ given: [(Event, Expr)], _ asked: [Event], _ sample: Int?, _ text: inout StatsText, _ input: String) -> Problem? {
        let X = said.letter, isOfMean = (given.map(\.0) + asked).contains(where: \.isOfMean) || text.has(#"\bXbar\b|\bsample mean\b|\bmean of (?:the|a) sample\b"#)
        // A sample with nothing said of its mean, or its mean with no size given: something's missing.
        guard (sample != nil) == isOfMean else { return nil }
        text.drop(#"\b(?:the )?(?:continuous )?(?:random )?variable \#(X)?\b|\bXbar (?:is|denotes|represents) the (?:sample mean|mean of the sample)\b|\bsuch that\b|\bgiven that\b|\bfor which\b|\bwhen\b"#)
        // The spread of the mean of a sample.
        var sd = sd, sdText: Expr?, lead: [Step] = []
        if let sample, let one = sd {
            let spread = Paper.worked(one / Expr.integer(sample).squareRoot())
            sdText = .multiply([Paper.shown(one), .power(.integer(sample).squareRoot(), .minusOne)])
            lead = [Step("Find the sample mean's standard deviation", "It's σ ÷ √n for a sample of n.", [MathLine(sdText!, Engine.presentNumber(spread, decimals: true).0, relation: spread.number == nil ? "≈" : "=")])]
            sd = spread
            sdText = nil
        }
        guard var ask = text.ask() else {
            guard let event = asked.first, given.isEmpty, text.isPlainStory, let mean, let sd, let found = area(event, mean: mean, sd: sd, sdText: sdText, X) else { return nil }
            return answer("P(\(event.name))", found.value, lead + found.steps, text: input)
        }
        // What's still in the story may only be plain words.
        guard text.isPlainStory else { return nil }
        if let event = asked.first, event.isPlain {
            guard given.isEmpty, ask.isEmptyStory, let mean, let sd, let found = area(event, mean: mean, sd: sd, sdText: sdText, X) else { return nil }
            return answer("P(\(event.name))", found.value, lead + found.steps, text: input)
        }
        guard asked.isEmpty else { return nil }
        // Its own amounts, read off.
        if given.isEmpty {
            guard let mean, let sd, let variance else { return nil }
            if sample == nil, let m = ask.take(#"\b(?:the )?(?:(inter-?quartile range|IQR)|(lower|upper) quartile)(?: (?:of|for) (?-i:\#(X)))?\b"#) {
                guard ask.isEmptyStory, let z = z(for: 0.75) else { return nil }
                let s = Paper.size(sd), low = Paper.size(mean) - z * s, high = Paper.size(mean) + z * s, isLower = m[2].lowercased() == "lower"
                let steps = [Step("Find the z-value of a quartile", "Three quarters of the values are below the upper one, and the lower one is as far the other side.", [line("z", z)]), Step("Change \(m[1].isEmpty ? "it" : "them") back", "x = μ + zσ.", (m[1].isEmpty ? [(isLower ? "Q₁" : "Q₃", isLower ? low : high)] : [("Q₁", low), ("Q₃", high)]).map { line($0.0, $0.1) })]
                if m[1].isEmpty { return answer("\(m[2].lowercased()) quartile", isLower ? low : high, steps, text: input) }
                return answer("interquartile range", high - low, steps + [Step("Take one from the other", "The interquartile range is the upper quartile less the lower one.", [line("IQR", high - low)])], text: input)
            }
            if ask.takeCased(#"\b(?:the )?standard deviation(?: of (?:\#(X)bar|\#(X)|the (?:sample )?mean|the mean of the sample))?|σ(?!\^)"#) != nil {
                guard ask.isEmptyStory else { return nil }
                return Paper.told("standard deviation", sd, unit: nil, decimals: true, lead.isEmpty ? [Step("The second number is the variance", "The standard deviation is its square root.", [MathLine(.symbol("σ"), .power(Paper.shown(variance), .half), Engine.presentNumber(sd, decimals: true).0)]).hinted("Take the square root of the variance", "In N(μ, σ²) the second number is the variance, σ².")] : lead, text: input)
            }
            if ask.takeCased(#"\b(?:the )?variance(?: of (?:\#(X)bar|\#(X)|the sample mean))?|σ\^2"#) != nil {
                guard ask.isEmptyStory else { return nil }
                let value = Paper.worked(sd * sd)
                return Paper.told("variance", value, unit: nil, decimals: true, lead + [lead.isEmpty ? Step("The second number is the variance", "", [MathLine(.symbol("σ²"), Paper.shown(value))]).hinted("Think what N(μ, σ²) means", "Which of its two numbers is σ²?") : Step("Square it", "The variance is the standard deviation squared.", [MathLine(.symbol("σ²"), Paper.shown(value))])], text: input)
            }
            if ask.takeCased(#"\b(?:the )?mean(?: of \#(X))?|μ|E ?\( ?\#(X) ?\)"#) != nil {
                guard ask.isEmptyStory else { return nil }
                return Paper.told("mean", mean, unit: nil, decimals: true, [Step("The first number is the mean", "", [MathLine(.symbol("μ"), Paper.shown(mean))]).hinted("Think what N(μ, σ²) means", "Which of its two numbers is μ?")], text: input)
            }
            return nil
        }
        // A letter to find.
        var wanted: [String] = []
        while wanted.count < 3, let m = ask.takeCased(#"(?:\b(?:the )?(?:possible )?values? of )?(?<![A-Za-z])(μ|σ(?:\^2)?|[a-z])(?![A-Za-z(])"#) { wanted.append(m[1]) }
        if wanted.isEmpty {
            if ask.takeCased(#"\b(?:the )?mean\b"#) != nil { wanted.append("μ") }
            if ask.takeCased(#"\b(?:the )?standard deviation\b"#) != nil { wanted.append("σ") }
            if ask.takeCased(#"\b(?:the )?variance\b"#) != nil { wanted.append("σ^2") }
        }
        guard !wanted.isEmpty, ask.isEmptyStory else { return nil }
        /// The area to the left of the unknown end, and the working for it.
        func left(_ event: Event, _ chance: Expr) -> (area: Double, end: Event.End, steps: [Step])? {
            let p = Paper.size(chance)
            guard p > 0, p < 1, !event.isPoint else { return nil }
            func sure(_ end: Event.End?) -> Double? {
                guard case .number(let value)? = end, let mean, let sd else { return nil }
                return below((Paper.size(value) - Paper.size(mean)) / Paper.size(sd))
            }
            switch (event.low, event.high) {
            case (nil, let high?): return (p, high, [])
            case (let low?, nil): return (1 - p, low, [Step("Use the area to the left", "This is the area to the right, so take it from 1.", [line("P(\(X) < \(name(low)))", 1 - p)])])
            case (let low?, let high?):
                // −a to a, the same both sides.
                if case .minusLetter(let a) = low, case .letter(let b) = high, a == b, mean == .zero { return ((1 + p) / 2, high, [Step("Use the area to the left", "The \(Paper.text(Paper.worked(.one - chance))) outside is shared equally between the two ends.", [line("P(\(X) < \(b))", (1 + p) / 2)])]) }
                if let below = sure(low), below + p < 1 { return (below + p, high, [Step("Use the area to the left", "Add what's below the bottom end.", [line("P(\(X) < \(name(low)))", below), line("P(\(X) < \(name(high)))", below + p)])]) }
                if let below = sure(high), below - p > 0 { return (below - p, low, [Step("Use the area to the left", "Take it from what's below the top end.", [line("P(\(X) < \(name(high)))", below), line("P(\(X) < \(name(low)))", below - p)])]) }
                return nil
            default: return nil
            }
        }
        func name(_ end: Event.End) -> String { switch end { case .number(let value): Paper.text(value); case .letter(let letter): letter; case .minusLetter(let letter): "−" + letter } }
        guard let first = left(given[0].0, given[0].1), let z1 = z(for: first.area) else { return nil }
        let look = Step("Find its z-value", "The z with that much to its left: \(Format.text(rough(first.area))).", [line("z", z1)])
        // The end of the range.
        if given.count == 1, wanted.count == 1, let mean, let sd, case .letter(let letter) = first.end, letter == wanted[0] {
            let value = Paper.size(mean) + z1 * Paper.size(sd)
            var steps = lead + first.steps + [look]
            if mean != .zero || sd != .one { steps.append(Step("Change it back", "x = μ + zσ.", [MathLine(parts: [.symbol(letter), .add([Paper.shown(mean), .multiply([rough(z1), Paper.shown(sd)])]), .number(.real(value))], relation: "≈")])) }
            return answer(letter, value, steps, text: input)
        }
        guard case .number(let x1) = first.end, sample == nil else { return nil }
        if given.count == 1, wanted.count == 1 {
            if mean == nil, let sd, wanted[0] == "μ" || wanted[0] == "m" {
                let value = Paper.size(x1) - z1 * Paper.size(sd)
                return answer("μ", value, first.steps + [look, Step("Use z = (x − μ) ÷ σ", "Put in what you know, then solve it for μ.", [MathLine(.multiply([.add([Paper.shown(x1), .multiply([.minusOne, .symbol("μ")])]), .power(Paper.shown(sd), .minusOne)]), rough(z1)), line("μ", value)])], text: input)
            }
            if sd == nil, let mean, wanted[0].hasPrefix("σ") {
                let value = (Paper.size(x1) - Paper.size(mean)) / z1
                guard value > 0, value.isFinite else { return nil }
                var steps = first.steps + [look, Step("Use z = (x − μ) ÷ σ", "Put in what you know, then solve it for σ.", [MathLine(.multiply([.add([Paper.shown(x1), .multiply([.minusOne, Paper.shown(mean)])]), .power(.symbol("σ"), .minusOne)]), rough(z1)), line("σ", value)])]
                if wanted[0] == "σ^2" { steps.append(Step("Square it", "The variance is the standard deviation squared.", [line("σ²", value * value)])) }
                return answer(wanted[0] == "σ^2" ? "σ²" : "σ", wanted[0] == "σ^2" ? value * value : value, steps, text: input)
            }
            return nil
        }
        // Two probabilities: both μ and σ.
        guard given.count == 2, mean == nil, sd == nil, Set(wanted).isSubset(of: ["μ", "σ", "σ^2"]), let second = left(given[1].0, given[1].1), let z2 = z(for: second.area), case .number(let x2) = second.end, abs(z1 - z2) > 1e-9 else { return nil }
        return both(x1, z1, x2, z2, first.steps + second.steps, wanted: wanted, input)
    }

    /// μ and σ from two values and their z-values.
    static func both(_ x1: Expr, _ z1: Double, _ x2: Expr, _ z2: Double, _ lead: [Step], wanted: [String], unit: String? = nil, _ input: String) -> Problem? {
        let sd = (Paper.size(x1) - Paper.size(x2)) / (z1 - z2), mean = Paper.size(x1) - z1 * sd
        guard sd > 0, sd.isFinite else { return nil }
        func equation(_ x: Expr, _ z: Double) -> MathLine { MathLine(.add([.symbol("μ"), .multiply([rough(z), .symbol("σ")])]), Paper.shown(x)) }
        let steps = lead + [Step("Find the two z-values", "The z with each area to its left.", [line("z₁", z1), line("z₂", z2)]),
                            Step("Write an equation for each", "x = μ + zσ.", [equation(x1, z1), equation(x2, z2)]),
                            Step("Take one from the other", "μ goes, which leaves σ. Then put σ back in for μ.", [line("σ", sd), line("μ", mean)])]
        let answers = wanted.map { name -> MathLine in
            let value = name == "μ" ? mean : (name == "σ" ? sd : sd * sd)
            return MathLine(parts: [.symbol(name == "σ^2" ? "σ²" : name), Engine.presentNumber(.number(.real(value)), decimals: true).0], relation: "=", suffix: name == "σ^2" ? nil : unit)
        }
        return Paper.told("μ and σ", answers, steps, text: input)
    }
}

/// "exactly 3", "at least 5", "no more than 2", "between 4 and 7 inclusive": which numbers of successes.
struct Count {
    var low: Int?, high: Int?

    init(low: Int?, high: Int?) { self.low = low; self.high = high }

    /// Reads it out of the words, with the variable's own name before it where there is one.
    init?(_ rest: inout String, subject: String? = nil) {
        var text = PaperText.piece(rest)
        let lead = subject.map { "(?:" + $0 + ") ?" } ?? ""
        let n = #"(?<![\d.])(\d+)(?!\d|\.\d| ?%|/\d)"#
        if let m = text.take(lead + #"\bbetween \#(n) and \#(n),? ?\(?(inclusive)\)?"#) { low = Int(m[1]); high = Int(m[2]) }
        else if text.isLeft(#"\bbetween \d"#) { return nil }
        else if let m = text.take(lead + #"\b(?:at least|no fewer than|not fewer than|no less than|not less than|a minimum of|greater than or equal to)\b ?\#(n)"#) { low = Int(m[1]) }
        else if let m = text.take(lead + #"\b(?:at most|no more than|not more than|up to|a maximum of|less than or equal to|not greater than)\b ?\#(n)"#) { high = Int(m[1]) }
        else if let m = text.take(lead + #"\b(?:more than|greater than|over|exceeds)\b ?\#(n)"#) { low = Int(m[1]).map { $0 + 1 } }
        else if let m = text.take(lead + #"\b(?:fewer than|less than|under|below)\b ?\#(n)"#) { high = Int(m[1]).map { $0 - 1 } }
        // (Before the plain number: "in a sample of 12 students, exactly 1".)
        else if let m = text.take(lead + #"\b(?:exactly|precisely|equal to|only|just) \#(n)"#) { low = Int(m[1]); high = low }
        else if let m = text.take(lead + #"\#(n) or (?:more|above|greater)\b"#) { low = Int(m[1]) }
        else if let m = text.take(lead + #"\#(n) or (?:fewer|less|below)\b"#) { high = Int(m[1]) }
        else if let m = text.take(lead + #"(?:\b(?:exactly|precisely|equal to|only|just) )?\#(n)"#) { low = Int(m[1]); high = low }
        else { return nil }
        guard low != nil || high != nil else { return nil }
        rest = text.rest
    }

    func range(_ n: Int) -> (low: Int, high: Int)? {
        let a = low ?? 0, b = high ?? n
        guard a <= n, b <= n, a <= b, b >= 0 else { return nil }
        return (a, b)
    }

    func name(_ X: String) -> String {
        switch (low, high) {
        case (let a?, let b?): a == b ? "\(X) = \(a)" : "\(a) ≤ \(X) ≤ \(b)"
        case (let a?, nil): "\(X) ≥ \(a)"
        default: "\(X) ≤ \(high ?? 0)"
        }
    }
}

/// A statistics question made plain: PaperText, with the letters and signs of the subject written one way.
struct StatsText {
    var paper: PaperText
    var text: String { paper.text }
    var rest: String { get { paper.rest } set { paper.rest = newValue } }

    init?(_ input: String) {
        // ("A fair coin is thrown six times" has no digit in it.)
        guard input.contains(where: { $0.isNumber || $0 == "Φ" || $0 == "P" }) || input.contains("coin") || input.contains(" di") else { return nil }
        paper = PaperText(input, keepingUnits: true)
        var t = paper.text
        for (from, to) in [("X\u{0304}", "Xbar"), ("x\u{0304}", "xbar"), ("y\u{0304}", "ybar"), ("Y\u{0304}", "Ybar"), ("\u{00B5}", "μ"), ("∑", "Σ"), ("′", "'"), ("∣", "|"), ("⋂", "∩"), ("⋃", "∪"), ("Pr(", "P("), ("₀", "0"), ("₁", "1"), ("ϕ", "Φ"), ("φ", "Φ")] {
            t = t.replacingOccurrences(of: from, with: to)
        }
        // ("Records show that 15%…" is told, not something to show.)
        t = t.replacingOccurrences(of: #"\b(?:(?:past |previous |company |historical |medical )?(?:records?|data|figures|studies|research|surveys?|experience|statistics|results)|a (?:study|survey)) (?:shows?|showed|has shown|have shown) that (?=[^.;]*\d)"#, with: "", options: [.regularExpression, .caseInsensitive])
        // "X has the distribution N(20, 9)" is X ~ N(20, 9).
        t = t.replacingOccurrences(of: #"\b([A-Z]) (?:has|follows|has a|follows a|is distributed as|is distributed|can be modelled by|is modelled by|can be modelled as|is modelled as)(?: the| a)?(?: normal| binomial)?(?: distribution| model)?,? ?(?=(?:N|B|Bin) ?\( ?-?[\dμn])"#, with: "$1 ~ ", options: .regularExpression)
        paper = PaperText.piece(t)
    }

    private init(_ paper: PaperText) { self.paper = paper }

    static func piece(_ text: String) -> StatsText { StatsText(PaperText.piece(text)) }

    func has(_ pattern: String) -> Bool { paper.has(pattern) }
    func isLeft(_ pattern: String) -> Bool { paper.isLeft(pattern) }
    /// (Letters mean different things small and capital here: P isn't p.)
    mutating func takeCased(_ pattern: String) -> [String]? { paper.take(pattern, cased: true) }
    mutating func take(_ pattern: String) -> [String]? { paper.take(pattern) }
    mutating func drop(_ pattern: String) { paper.drop(pattern) }
    func count(_ pattern: String) -> Int { Patterns.expression(pattern: pattern)?.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) ?? 0 }

    /// How the answer's to be given, which something else sees to.
    mutating func dropForms() { drop(PaperText.forms) }

    /// The question's own sentence, cut from the end: everything after the instruction. What's left here is the story.
    mutating func ask() -> StatsText? {
        dropForms()
        guard let start = paper.rest.range(of: #"(?:^ ?|(?<=[.?!¦,;:\n)] )|(?<=\band )|(?<=\bhence ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let asked = String(paper.rest[start.upperBound...])
        paper.rest = String(paper.rest[..<start.lowerBound])
        // One instruction.
        guard asked.range(of: #"[.?!,;] (?:and |hence )?"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        return StatsText(PaperText.piece(asked))
    }

    /// Whether what's left only tells what it's about: "The length of a bolt, L mm". No number, no sign, and no word that would change the sum.
    var isPlainStory: Bool {
        if isEmptyStory { return true }
        return !isLeft(#"[\d%=<>≤≥~Φσ|]|\b(?:P|E|Var) ?\(|\b(?:samples?|independent\w*|approximat\w*|tests?|tested|hypothes\w*|significance|evidence|truncated|rounded|given|condition\w*|both|two|three|four|five|six|ten|total|sum|combined|twice|half|double|triple|each|every|another|other|not|without|until|unless|except|if|when|instead|changes?|changed|increas\w*|decreas\w*|reduc\w*|new|now|binomial|poisson|uniform\w*|continuity|correction|mean|variance|standard deviation|quartiles?|median)\b"#)
    }

    /// Whether what's left is only words that carry nothing, and marks.
    var isEmptyStory: Bool {
        var left = paper
        left.drop(#"\b(?:the|an?|is|are|it|its|that|given|where|let|of|for|and|with|has|have|be|by|in|to|if|so|hence|random|variable|variables|continuous|discrete|value|values|such|distribution|distributed|normal|binomial|from|taken|sample|was|were|this|which|when|suppose|assume|denotes?|represents?|population|mean of the sample|sample mean|follows?|modelled|find|does|will|do|you|your|answers?|probability|number|then|also|both|respectively|(?-i:[XYZWTRS](?:bar)?))\b"#)
        return !left.isLeft(#"[a-z0-9%=<>≤≥~Φμσ]"#)
    }
}
