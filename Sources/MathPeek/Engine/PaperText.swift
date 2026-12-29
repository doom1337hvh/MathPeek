import Foundation

/// A question from a statistics or mechanics paper made plain (one way of writing every unit, sign and power, its
/// marks and labels taken off) and read a piece at a time: each number is taken out as what it's for
/// is found, so what nobody has accounted for is still there at the end, and nothing is answered while it is.
struct PaperText {
    /// The whole question, plain. m/s is written mps, m/s² mpss and km/h kmph, so that no unit has a figure or a sign in it.
    let text: String
    /// What hasn't been accounted for yet.
    var rest: String

    /// `keepingUnits` for statistics, where the answer goes in the unit the question has.
    init(_ input: String, keepingUnits: Bool = false) {
        text = (keepingUnits ? Self.asWritten : Self.known).value(for: input) { Self.plain(input, keepingUnits: keepingUnits) }
        rest = text
    }

    private init(plain: String) {
        text = plain
        rest = plain
    }

    /// Some of the text by itself, read the same way.
    static func piece(_ text: String) -> PaperText { PaperText(plain: text) }

    private static let known = Memo<String>(), asWritten = Memo<String>()

    // MARK: Looking and taking

    func has(_ pattern: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
    func isLeft(_ pattern: String) -> Bool { rest.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }

    /// The first place a pattern is found in what's left, taken out: the whole of it, then its groups.
    mutating func take(_ pattern: String, cased: Bool = false) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: cased ? [] : [.caseInsensitive]),
              let match = regex.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)), let whole = Range(match.range, in: rest) else { return nil }
        let found = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: rest).map { String(rest[$0]) } ?? "" }
        rest.replaceSubrange(whole, with: " ¦ ")
        return found
    }

    mutating func takeAll(_ pattern: String) -> [[String]] {
        var all: [[String]] = []
        while all.count < 40, let found = take(pattern) { all.append(found) }
        return all
    }

    /// Words that change nothing, taken out wherever they are.
    mutating func drop(_ pattern: String) { rest = rest.replacingOccurrences(of: pattern, with: " ¦ ", options: [.regularExpression, .caseInsensitive]) }

    /// Whether any number hasn't been used.
    var hasNumbersLeft: Bool { rest.contains(where: \.isNumber) }

    // MARK: Making it plain

    /// A number as these questions write one: 12, 9.8, −3, 3/4.
    static let number = #"((?<![\d.])-?\d+(?:\.\d+)?(?:/\d+)?)"#

    /// The exact value of a number as written.
    static func value(_ written: String) -> Expr? {
        let isNegative = written.hasPrefix("-"), digits = isNegative ? String(written.dropFirst()) : written
        let parts = digits.split(separator: "/").map(String.init)
        guard (1...2).contains(parts.count), let top = Rational.parse(parts[0]) else { return nil }
        var value = top
        if parts.count == 2 {
            guard let bottom = Rational.parse(parts[1]), let divided = top / bottom else { return nil }
            value = divided
        }
        return .number(.exact(isNegative ? value.negated : value))
    }

    private static let numberWords = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
                                      "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60]

    private static func plain(_ input: String, keepingUnits: Bool) -> String {
        var lines = input.split(whereSeparator: \.isNewline).map { line -> String in
            // The label a part starts with, and the marks it ends with.
            String(line).replacingOccurrences(of: #"^\s*(?:\d{1,2} ?)?\(([a-h]|i{1,3}|iv|v)\)\s*(?:\((?:i{1,3}|iv|v|vi)\)\s*)?(?=\S)"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"\s*[\[(]\s*(?:total[^\])]{0,40})?\d{1,2}\s*marks?\s*[\])]|\s*\[\d{1,2}\]|\s+\(\d{1,2}\)\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        }
        // (The marks are often on a line of their own, after the part they're for.)
        if lines.count > 1 { lines.removeAll { $0.range(of: #"^\s*\(\d{1,2}\)\s*$"#, options: .regularExpression) != nil } }
        // The question's own number. (Not "20 N": a force at the start of a line.)
        if let first = lines.first {
            lines[0] = first.replacingOccurrences(of: #"^\s*(?:Q(?:uestion)? ?\d{1,2}[.:)]?|\d{1,2}[.):]?)\s+(?=[A-Z][a-z]|[A-MO-Z] )"#, with: "", options: .regularExpression)
        }
        var t = lines.joined(separator: " \n ")
        // The label of a part that runs on from its story: "DB = 2 m. (a) Find the reaction at C."
        t = t.replacingOccurrences(of: #"(?<=[.?:] )\((?:[a-h]|i{1,3})\) (?=(?:Find|Work out|Calculate|Determine|What|How|State|Write down|Estimate|Evaluate|Hence)\b)"#, with: "", options: .regularExpression)
        // An instruction on a line of its own starts a sentence, whether or not the line above it was given its full stop.
        t = t.replacingOccurrences(of: #"([^.?!,;:\s]) ?\n (?=(?:Find|Work out|Calculate|Determine|What|How|State|Write down|Estimate|Evaluate|Hence|Carry out|Test)\b)"#, with: "$1. ", options: .regularExpression)
        for (from, to) in [("–", "-"), ("−", "-"), ("—", "-"), ("‒", "-"), ("﹣", "-"), ("⩽", "≤"), ("⩾", "≥"), ("<=", "≤"), (">=", "≥"), ("∼", "~"), ("˜", "~"), ("’", "'"), ("‘", "'"),
                           ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("\t", " "), ("½", "1/2 "), ("¼", "1/4 "), ("¾", "3/4 "), ("⋅", "·"), ("“", "\""), ("”", "\"")] {
            t = t.replacingOccurrences(of: from, with: to)
        }
        // Raised figures as powers on the line: s⁻¹ is s^-1.
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-", "ⁿ": "n"]
        var flat = "", isRaised = false
        for character in t {
            if let low = raised[character] {
                if !isRaised { flat += "^" }
                flat.append(low)
                isRaised = true
            } else {
                flat.append(character)
                isRaised = false
            }
        }
        t = flat
        func swap(_ pattern: String, _ with: String, _ cased: Bool = false) {
            t = t.replacingOccurrences(of: pattern, with: with, options: cased ? .regularExpression : [.regularExpression, .caseInsensitive])
        }
        swap(#"\^\(\s*(-?\w)\s*\)"#, "^$1")
        // Big numbers in groups of three: 1,200 and 11 380. (Not N(50,144).)
        swap(#"(?<![\d.(,]|, )(\d{1,3}),(\d{3})(?![\d,.]\d|\d|, \d)"#, "$1$2")
        swap(#"(?<![\d.,] ?)(?<![\d.])(\d{1,3}) (\d{3})(?![\d]| \d)"#, "$1$2")
        if keepingUnits {
            swap(#"[ \t]+"#, " ")
            swap(#" ?\n ?"#, " ")
            return t.trimmingCharacters(in: .whitespaces)
        }
        for (word, size) in numberWords where t.range(of: word, options: .caseInsensitive) != nil {
            swap(#"\b\#(word) (?=(?:seconds?|minutes?|met(?:re|er)s?|newtons?|kilograms?|degrees)\b)"#, "\(size) ")
        }
        swap(#"\bhalf a minute\b"#, "30 s")
        swap(#"\b(?:a|one) minute\b"#, "60 s")
        // Units, one way of writing each. (One may start the next line, away from its number.)
        swap(#"(?<=\d) ?\n (?=(?:m|kg|N|s|cm|mm|km|g|ms|mps|seconds?|met(?:re|er)s?|newtons?)(?![A-Za-z'])(?! ?=))"#, " ", true)
        swap(#"(?<![A-Za-z])(?:m ?/ ?s ?\^ ?\(?2\)?|m ?/ ?s2|m ?/ ?s ?/ ?s|m ?[.·]? ?s ?\^? ?- ?2|met(?:re|er)s? per second (?:per second|squared|per sec))(?![\w^])"#, "mpss")
        swap(#"(?<![A-Za-z])(?:m ?/ ?s(?:ec)?|m ?[.·]? ?s ?\^? ?- ?1|met(?:re|er)s? per second)(?![\w^/])"#, "mps")
        swap(#"(?<![A-Za-z])(?:km ?/ ?hr?|km ?[.·]? ?h ?\^ ?- ?1|kmh-1|kph|kilomet(?:re|er)s? per hour)(?![\w^/])"#, "kmph")
        swap(#"(?<=\d)(?=(?:mpss|mps|kmph)\b)"#, " ")
        swap(#"(?<=\d) ?(?:newton[- ]?met(?:re|er)s?)\b"#, " Nm")
        swap(#"(?<=\d) ?N ?m(?![\w^/])"#, " Nm", true)
        swap(#"(?<=\d) ?newtons?\b"#, " N")
        swap(#"(?<=\d) ?N(?![\w^/])"#, " N", true)
        swap(#"(?<=\d) ?(?:kg|kilogram(?:me)?s?)(?![\w^/])"#, " kg")
        swap(#"(?<=\d) ?(?:seconds?|secs?|s)(?![\w^/])"#, " s")
        swap(#"(?<=\d) ?(?:met(?:re|er)s?|m)(?![\w^/])"#, " m")
        swap(#"(?<=\d) ?(?:°|degrees?)(?![CF])"#, "°")
        for (unit, to, by) in [(#"(?:km|kilomet(?:re|er)s?)"#, "m", Rational(1000)), (#"(?:cm|centimet(?:re|er)s?)"#, "m", Rational.make(1, 100)!), (#"(?:minutes?|mins?)"#, "s", Rational(60)),
                               (#"kN"#, "N", Rational(1000)), (#"(?:tonnes?)"#, "kg", Rational(1000)), (#"(?:grams?|grammes?)"#, "kg", Rational.make(1, 1000)!)] {
            guard let regex = Patterns.expression(pattern: #"(?<![\w.])(\d+(?:\.\d+)?) ?"# + unit + #"(?![\w^/])"#, options: unit == "kN" ? [] : [.caseInsensitive]) else { continue }
            for match in regex.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
                guard let whole = Range(match.range, in: t), let amount = Range(match.range(at: 1), in: t), let size = Rational.parse(String(t[amount])), let made = size * by else { continue }
                t.replaceSubrange(whole, with: written(made) + " " + to)
            }
        }
        swap(#"(?<=\d) +(?=\n)"#, " ")
        swap(#"[ \t]+"#, " ")
        swap(#" ?\n ?"#, " ")
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// An exact number the way it goes back into the text: 0.4, or 125/9 where a decimal would go on.
    static func written(_ value: Rational) -> String {
        if value.isInteger { return "\(value.numerator)" }
        return stops(value) ? decimal(value) : "\(value.numerator)/\(value.denominator)"
    }

    /// Whether a fraction comes to a decimal that stops, short enough to write.
    static func stops(_ value: Rational) -> Bool {
        var bottom = value.denominator
        for prime in [2, 5] { while bottom % prime == 0 { bottom /= prime } }
        return bottom == 1 && value.denominator <= 1_000_000
    }

    private static func decimal(_ value: Rational) -> String {
        var text = String(format: "%.9f", value.double)
        while text.hasSuffix("0") { text.removeLast() }
        return text
    }

    // MARK: What's asked

    /// Words that ask for an argument, a picture or a comment, which no number answers.
    static let argued = #"\bshow (?:that|clearly that)\b|\bprove\b|\bexplain\b|\bverify\b|\bsketch\b|\bdraw\b|\bdescribe\b|\bcomment\b|\bcriticise\b|\bjustify\b|\bcompare\b|\bsuggest\b|\binterpret\b|\bgive (?:a|one|two|your) reasons?\b|\bstate (?:one|two|an?|any|the) (?:assumption|limitation|reason|condition|way|effect|modelling|advantage|disadvantage)|\bin terms of (?!t\b)[a-z]\b"#

    /// How the answer's to be written, which is seen to after it's worked out: "Give your answer to 3 significant figures".
    static let forms = #",? ?\(?\b(?:(?:giv(?:e|ing)|writ(?:e|ing)|leav(?:e|ing)|round(?:ing)?|correct|stat(?:e|ing))(?: (?:your|the|all|both|each))?(?: (?:final|exact))?(?: answers?| probability| values?)? ?(?:correct )?(?:to|as|in)\b[^.;]*?(?:\d+|one|two|three|four|five)? ?(?:significant figures?|sig\.? ?figs?|s\.? ?f\b\.?|decimal places?|d\.? ?p\b\.?|nearest [a-z ]+|(?:a |an exact )?(?:(?:simplified |exact |simplest )?surd(?: form| in its simplest form)?|(?:fraction|decimal|percentage)(?: in its (?:simplest|lowest) (?:form|terms))?))\)?|to (?:\d+|one|two|three|four|five) (?:significant figures?|decimal places?|s\.? ?f\b\.?|d\.? ?p\b\.?)|to the nearest (?:whole number|integer|hundredth|tenth|[a-z]+))"#

    /// The words an instruction to work something out starts with.
    static let asking = #"\b(?:find|work out|calculate|determine|what(?:'s| is| are| was| will be| were)?|how|hence find|write down|state|evaluate|estimate|obtain)\b"#
}

/// Amounts and answers as the statistics and mechanics kinds share them.
enum Paper {
    /// A number for a line of working: a decimal where it stops, a fraction where it doesn't.
    static func shown(_ value: Expr) -> Expr {
        guard let exact = value.number?.rational, !exact.isInteger else { return value }
        return PaperText.stops(exact) && exact.denominator <= 10_000 ? .number(.real(exact.double)) : value
    }

    static func text(_ value: Expr) -> String { Format.text(shown(value)).replacingOccurrences(of: "/", with: "∕") }

    static func size(_ value: Expr) -> Double { MathSettings.$angles.withValue(.degrees) { value.evaluate() } ?? .nan }

    /// Worked out: exact where it can be, with sin 30° and √16 as numbers. What has a sine left in it (sin 35°) becomes a decimal.
    static func worked(_ value: Expr) -> Expr {
        MathSettings.$angles.withValue(.degrees) {
            let simple = Simplify.run(value)
            return simple.containsTrig ? .number(.real(simple.evaluate() ?? .nan)) : simple
        }
    }

    /// An answer and, beside an exact fraction or root, about what it is. With decimals in the question (9.8 for g) it's a decimal.
    static func answer(_ value: Expr, decimals: Bool) -> (value: Expr, approximation: String?) {
        let value = worked(value)
        if decimals || value.number?.rational.map({ PaperText.stops($0) && $0.denominator <= 1000 }) == true { return (shown(Engine.presentNumber(value, decimals: true).0), nil) }
        return Engine.presentNumber(value, decimals: false)
    }

    /// A question whose answer was worked out in these steps.
    static func told(_ question: String, _ answers: [MathLine], approximation: String? = nil, note: String? = nil, _ steps: [Step], text: String) -> Problem {
        // (A slash in words would be drawn as a fraction.)
        var problem = Problem(kind: .worded(question: question.replacingOccurrences(of: "/", with: "∕"), answers: answers), text: text, usesDecimals: false)
        problem.lead = steps
        problem.isTogether = answers.count > 1
        problem.approximation = approximation
        problem.note = note
        return problem
    }

    /// One amount with its unit.
    static func told(_ question: String, _ value: Expr, unit: String?, decimals: Bool, name: String? = nil, note: String? = nil, _ steps: [Step], text: String) -> Problem? {
        let found = answer(value, decimals: decimals)
        guard let size = found.value.evaluate(), size.isFinite else { return nil }
        let line = name.map { MathLine(.symbol($0), found.value, suffix: unit) } ?? MathLine(found.value, suffix: unit)
        return told(question, [line], approximation: found.approximation.map { unit == nil || unit == "°" ? $0 + (unit ?? "") : $0 + " " + unit! }, note: note, steps, text: text)
    }
}
