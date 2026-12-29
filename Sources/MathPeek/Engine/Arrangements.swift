import Foundation

/// How many ways: things in a row, the letters of a word, a team or committee chosen, prizes given out in order.
/// A condition on it (together, not next to, at least one) is another question, and gets no answer.
enum Arrangements {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 320, input.range(of: #"\b(?:ways|arrangements?|arranged|committees?|teams?|selections?|orders|ⁿ?C)\b|[Cc]hoose|nCr|[nⁿ\d₀-₉⁰¹²³⁴-⁹] ?C ?[rᵣ\d₀-₉⁰¹²³⁴-⁹]|binomial coefficient"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        var text = PaperText(input, keepingUnits: true)
        guard !text.has(PaperText.argued), !text.has(#"\b(?:together|next to|adjacent|apart|separated|circle|circular|round|must|at least|at most|more|fewer|no two|not|never|always|begin\w*|start\w*|end|ends|ending|both|either|neither|except|repeat\w*|probability|chance|digits?|numbers? (?:can|greater|less)|even|odd|identical|same|alternat\w*|refuses?|particular|contain\w*|include\w*|if|codes?|passwords?|£)\b"#) else { return nil }
        for (word, value) in ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12] {
            text.rest = text.rest.replacingOccurrences(of: #"\b\#(word)\b"#, with: "\(value)", options: [.regularExpression, .caseInsensitive])
        }
        return letters(text, input) ?? prizes(text, input) ?? chosen(text, input) ?? row(text, input) ?? coefficient(input)
    }

    private static let n = #"(?<![\d.])(\d{1,2})(?![\d.]\d|\d)"#
    private static func whole(_ value: Double) -> Expr? { value < 9e15 ? .number(.exact(Rational(Int(value)))) : nil }
    private static func factorial(_ n: Int) -> Double { n < 2 ? 1 : (2...n).reduce(1.0) { $0 * Double($1) } }
    private static func told(_ value: Double, _ steps: [Step], _ input: String) -> Problem? { whole(value).map { Paper.told("number of ways", [MathLine($0)], steps, text: input) } }
    private static func line(_ sum: String, _ value: Double) -> MathLine { MathLine(.symbol(sum), .number(.real(value))) }

    /// The letters of a word, any that come twice counted once.
    private static func letters(_ text: PaperText, _ input: String) -> Problem? {
        var text = text
        guard let m = text.take(#"\b(?:the )?(?:different )?(?:arrangements|ways)?[^.?]*?\bletters (?:of|in) (?:the )?(?:word )?["']?(?-i:([A-Z]{2,14}))\b["']?"#), m[0].range(of: #"\b(?:arrange\w*|ways|orders?)\b"#, options: [.regularExpression, .caseInsensitive]) != nil || text.isLeft(#"\barrange\w*\b"#), !text.hasNumbersLeft, m[0].range(of: #"\d"#, options: .regularExpression) == nil else { return nil }
        let word = m[1], repeats = Dictionary(grouping: word, by: { $0 }).mapValues(\.count).filter { $0.value > 1 }.sorted { $0.key < $1.key }
        let total = factorial(word.count), value = repeats.reduce(total) { $0 / factorial($1.value) }
        if repeats.isEmpty { return told(value, [Step("Count the letters", "\(word) has \(word.count), all different. The first place can go to any of them, the next to any of the rest, and so on.", [line("\(word.count)!", value)])], input) }
        let list = repeats.map { "\($0.value) \($0.key)s" }.joined(separator: " and ")
        return told(value, [Step("Count the letters", "\(word) has \(word.count).", [line("\(word.count)!", total)]), Step("Divide for the ones that repeat", "There are \(list). Swapping those changes nothing.", [MathLine(.multiply([.symbol("\(word.count)!"), .power(repeats.count == 1 ? .symbol("\(repeats[0].value)!") : .multiply(repeats.map { .symbol("\($0.value)!") }), .minusOne)]), .number(.real(value)))])], input)
    }

    /// First, second and third to nine runners: the order counts.
    private static func prizes(_ text: PaperText, _ input: String) -> Problem? {
        var text = text
        guard text.isLeft(#"\bhow many\b|\bnumber of\b"#), let places = text.take(#"\b(?:a |the )?(?:first|1st|gold)(?:,| and)? ?(?:a |the )?(?:second|2nd|silver)(?:(?:,| and|, and) ?(?:a |the )?(?:third|3rd|bronze))?(?: (?:prizes?|places?|medals?|positions?))?\b"#) else { return nil }
        let r = places[0].range(of: #"third|3rd|bronze"#, options: [.regularExpression, .caseInsensitive]) != nil ? 3 : 2
        guard let m = text.take(#"\b\#(n) (?:runners|people|students|athletes|competitors|children|swimmers|players|contestants|entrants|horses|cars|teams|pupils|racers|cyclists|girls|boys)\b"#), let total = Int(m[1]), total >= r, !text.hasNumbersLeft else { return nil }
        let value = (0..<r).reduce(1.0) { $0 * Double(total - $1) }
        return told(value, [Step("The order matters", "Any of the \(total) can be first, any of the rest second" + (r == 3 ? ", and so on." : "."), [line((0..<r).map { "\(total - $0)" }.joined(separator: " × "), value)])], input)
    }

    /// A committee of 4 from 11; 3 boys and 2 girls from 7 boys and 5 girls.
    private static func chosen(_ text: PaperText, _ input: String) -> Problem? {
        var text = text
        guard text.isLeft(#"\bhow many\b|\bnumber of\b"#), text.isLeft(#"\b(?:chosen|choose|chooses|select\w*|selections?|picked|pick|formed|made)\b"#), !text.isLeft(#"\b(?:arrange\w*|order\w*|president|captain|chair\w*|secretary|treasurer|row|line|queue|shelf)\b"#) else { return nil }
        func C(_ n: Int, _ r: Int) -> String { Format.text(Chances.ways(n, r)) }
        if let m = text.take(#"\b\#(n) (\w+)(?:,)? and \#(n) (\w+)\b[^.?]*?\b(?:from|out of)(?: (?:a |the )?(?:group|class|club|squad)(?: of| containing| with)?)? ?\#(n) (\w+)(?:,)? and \#(n) (\w+)\b"#) {
            guard let a = Int(m[1]), let b = Int(m[3]), let p = Int(m[5]), let q = Int(m[7]) else { return nil }
            func alike(_ x: String, _ y: String) -> Bool { x.lowercased().prefix(3) == y.lowercased().prefix(3) }
            // (Said the other way round is still boys from boys.)
            let isSwapped = alike(m[2], m[8]) && alike(m[4], m[6])
            guard isSwapped || alike(m[2], m[6]) && alike(m[4], m[8]), !alike(m[2], m[4]) else { return nil }
            let (one, two) = isSwapped ? (q, p) : (p, q)
            text.drop(#"\b(?:a |the )?(?:team|committee|group) of \#(a + b)\b"#)
            guard a <= one, b <= two, !text.hasNumbersLeft else { return nil }
            let first = Chances.choose(one, a), second = Chances.choose(two, b)
            return told(first * second, [Step("Choose each kind by itself", "The order doesn't matter.", [line(C(one, a), first), line(C(two, b), second)]), Step("Multiply", "Every choice of one goes with every choice of the other.", [line("\(Int(first)) × \(Int(second))", first * second)])], input)
        }
        guard let m = text.take(#"\b(?:committee|team|group|sample|selection|set|hand|choose|chooses|select|selects|pick|picks|choosing|selecting|panel|jury|crew)s?(?: of)? ?\#(n)\b[^.?\d]*?\b(?:from|out of|of)\b[^.?\d]*?\#(n)\b"#) ?? text.take(#"\b\#(n) (?:\w+ ){1,3}(?:is |are |can |to |be )*(?:chosen|selected|picked)(?: at random)?\b[^.?\d]*?\b(?:from|out of)\b[^.?\d]*?\#(n)\b"#), let r = Int(m[1]), let total = Int(m[2]), r > 0, r <= total, !text.hasNumbersLeft else {
            // "There are 12 chocolates. How many ways are there to choose 3 of them?"
            guard let m = PaperText.piece(text.rest).taking(#"\b\#(n) (?:\w+ )?\w+\b[^\d]*?\b(?:choose|choosing|chooses|select|selects|selecting|pick|picks) \#(n)(?: of (?:them|these|the \w+)| \w+)?\b"#), let total = Int(m[1]), let r = Int(m[2]), r > 0, r <= total else { return nil }
            let value = Chances.choose(total, r)
            return told(value, [Step("The order doesn't matter", "So it's the number of ways to choose \(r) from \(total).", [line(C(total, r), value)])], input)
        }
        let value = Chances.choose(total, r)
        return told(value, [Step("The order doesn't matter", "So it's the number of ways to choose \(r) from \(total).", [line(C(total, r), value)])], input)
    }

    /// Seven different books on a shelf.
    private static func row(_ text: PaperText, _ input: String) -> Problem? {
        var text = text
        guard text.isLeft(#"\bhow many\b|\bnumber of\b"#), text.isLeft(#"\b(?:arrange\w*|line up|lined up|sit|stand|seated|queue|placed|ordered)\b"#), text.isLeft(#"\b(?:row|line|shelf|bench|queue|arrange\w*|ordered)\b"#), !text.isLeft(#"\bletters?\b|\b(?:chosen|choose|select\w*|taken|pick\w*)\b|\bfrom\b"#),
              let m = text.take(#"\b\#(n) (?:different |distinct |new )?(?:\w+ )?(?:books|people|children|students|friends|cars|pictures|paintings|flags|cards|photos|photographs|boys|girls|adults|plants|trophies|toys|objects|items|beads|ornaments|songs|chairs|dogs|bottles|runners|vases|mugs|cups|discs|counters|tiles|pupils|men|women|dvds|cds|posters|trees|blocks|balls|files|coins)\b"#), let total = Int(m[1]), (2...17).contains(total), !text.hasNumbersLeft, !text.isLeft(#"\band \w+ (?:books|girls|boys|men|women|cards)\b"#) else { return nil }
        return told(factorial(total), [Step("Fill one place at a time", "Any of the \(total) can go first, any of the \(total - 1) left next, and so on.", [line("\(total)!", factorial(total))])], input)
    }

    /// ⁿCᵣ where n = 6, r = 2; the binomial coefficient 20C2; ₇C₃ where the raised 7 was read low.
    private static func coefficient(_ input: String) -> Problem? {
        var digits = input
        for (index, pair) in zip("⁰¹²³⁴⁵⁶⁷⁸⁹", "₀₁₂₃₄₅₆₇₈₉").enumerated() { digits = digits.replacingOccurrences(of: String(pair.0), with: "\(index)").replacingOccurrences(of: String(pair.1), with: "\(index)") }
        digits = digits.replacingOccurrences(of: "ⁿ", with: "n").replacingOccurrences(of: "ᵣ", with: "r").trimmingCharacters(in: CharacterSet(charactersIn: " .?="))
        let ask = #"^(?:(?:find|work out|calculate|evaluate|what is)(?: the value of)? )?(?:the )?"#
        for pattern in [ask + #"(?:value of )?n ?C ?r,? (?:where|when|with|if|for) n ?= ?(\d{1,2})(?:,| and|, and) ?r ?= ?(\d{1,2})$"#, ask + #"binomial coefficient (\d{1,2}) ?C ?(\d{1,2})$"#, #"^(\d{1,2})C(\d{1,2})$"#] {
            guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: digits, range: NSRange(digits.startIndex..., in: digits)), let a = Range(match.range(at: 1), in: digits), let b = Range(match.range(at: 2), in: digits), let n = Int(digits[a]), let r = Int(digits[b]) else { continue }
            guard r <= n else { return nil }
            let value = Chances.choose(n, r)
            return whole(value).map { Paper.told(Format.text(Chances.ways(n, r)), [MathLine($0)], [Step("Use the formula", "n! ÷ (r! × (n − r)!), which is how many ways there are to choose \(r) from \(n).", [MathLine(Chances.ways(n, r), .multiply([.symbol("\(n)!"), .power(.multiply([.symbol("\(r)!"), .symbol("\(n - r)!")]), .minusOne)]), .number(.real(value)))])], text: input) }
        }
        return nil
    }
}

private extension PaperText {
    /// The groups of a pattern, where nothing but it has a number in it.
    func taking(_ pattern: String) -> [String]? {
        var left = self
        guard let found = left.take(pattern), !left.hasNumbersLeft else { return nil }
        return found
    }
}
