import Foundation

/// A number question in words, made plain: one line of sentences, each number in one piece, and what's
/// said about how to write the answer taken out and kept apart.
struct NumberQuestion {
    /// How the answer is to be written.
    struct Form {
        /// Places after the point (fewer than none: the nearest 10, 100…), or significant figures.
        var places: Int?, figures: Int?
        /// "2 decimal places", "the nearest penny": for the step that rounds.
        var said = ""
        var isStandard = false, isMixed = false, isFraction = false, isDecimal = false, isPercentage = false, isIndex = false, isOrdinary = false
        /// The unit asked for: "Give your answer in kilometres".
        var unit: String?
        /// Something about the answer that isn't understood, so the question isn't either.
        var isUnknown = false
        var isRounded: Bool { places != nil || figures != nil }
    }

    var text: String
    var form = Form()
    /// Marks printed in words after it, "(Total for Question 5 is 3 marks)", which the ordinary reading of a sum doesn't know.
    var hasTotal = false

    init?(_ input: String) {
        guard input.count <= 900, input.contains(where: { $0.isNumber || Parser.vulgar[$0] != nil }) else { return nil }
        hasTotal = NumberQuestion.has(#"\bTotal for Question \d"#, input)
        text = NumberQuestion.plain(input)
        var kept: [String] = []
        for sentence in NumberQuestion.sentences(text) {
            if sentence.range(of: NumberQuestion.furniture, options: [.regularExpression, .caseInsensitive]) != nil { continue }
            if let said = NumberQuestion.answerForm(sentence) { read(said) } else { kept.append(sentence) }
        }
        text = kept.joined(separator: " ")
        guard !text.isEmpty else { return nil }
    }

    /// Sentences that ask nothing about the maths.
    private static let furniture = #"^(?:you must )?(?:show|write down) (?:all )?(?:of )?(?:your|each|every|the) (?:stages? (?:of|in) )?(?:your )?working[^.?]*[.?]?$|^you (?:must|should|may|can) (?:show|use|not use)[^.?]*[.?]?$|^(?:do not use|use|without using) (?:a|your) calculator[.?]?$|^circle your answer[.?]?$|^(?:non-?)?calculator(?: allowed| paper| question)?[.?]?$|^(?:diagram )?not (?:drawn )?(?:accurately drawn|to scale)[.?]?$"#

    /// What follows "Give your answer …", or nil for any other sentence.
    private static func answerForm(_ sentence: String) -> String? {
        guard let range = sentence.range(of: #"^(?:give|write|state|express|leave|round) (?:your|the|each|both) (?:final )?answers? ?"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(sentence[range.upperBound...])
    }

    /// Takes in how the answer is to be written, piece by piece; anything over is not understood.
    private mutating func read(_ said: String) {
        var rest = " " + said.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .?")) + " "
        func take(_ pattern: String) -> [String]? {
            guard let found = NumberQuestion.groups(pattern, in: rest) else { return nil }
            rest = rest.replacingOccurrences(of: found[0], with: " ")
            return found
        }
        if let found = take(NumberQuestion.accuracy), let read = NumberQuestion.accuracy(found) {
            (form.places, form.figures, form.said) = read
        }
        if take(#" (?:in|using) standard form\b"#) != nil { form.isStandard = true }
        if take(#" (?:as|in) (?:a |an )?(?:ordinary|normal) (?:number|form)\b"#) != nil { form.isOrdinary = true }
        if take(#" as (?:a )?mixed numbers?\b"#) != nil { form.isMixed = true }
        if take(#" as (?:a )?(?:single |simplified |proper |improper |exact )?fractions?\b"#) != nil { form.isFraction = true }
        if take(#" as (?:a |an )?(?:exact )?decimals?\b"#) != nil { form.isDecimal = true }
        if take(#" as (?:a )?percentages?\b"#) != nil { form.isPercentage = true }
        if take(#" (?:in|using) (?:index (?:form|notation)|powers|indices)\b"#) != nil { form.isIndex = true }
        _ = take(#" (?:in|to) (?:its |their |the )?(?:simplest|lowest|simplified) (?:form|terms)\b"#)
        _ = take(#" as simply as possible\b| simplified\b"#)
        // (Money always has its pounds and its pence.)
        _ = take(#" in pounds and pence\b"#)
        if let found = take(#" in (hours and minutes|minutes and seconds|days and hours)\b"#) { form.unit = found[1] }
        if let found = take(" in (\(NumberQuestion.unitWord)|pounds|pence|£|euros?|€|dollars)(?= )") { form.unit = found[1] }
        rest = rest.replacingOccurrences(of: #"\b(?:where (?:necessary|appropriate|needed)|and|correct|or|exactly|exact|form|if)\b|[,.() ]"#, with: "", options: .regularExpression)
        if !rest.isEmpty { form.isUnknown = true }
    }

    // MARK: Accuracy

    private static let counting = #"(?:\d+|one|two|three|four|five|six)"#
    private static let place = #"(?:whole (?:number|unit)|integer|unit|tenth|hundredth|thousandth|ten thousand|hundred thousand|ten|hundred|thousand|million|penny|pence|pound|euro|dollar|cent|degree)"#
    /// "correct to 2 decimal places", "to the nearest 10", "to 3 s.f.": a count and its kind, or a number or name with its unit.
    static let accuracy = #" ?(?:,? ?\b(?:correct|accurate|rounded|corrected) )?to (?:(?:the )?nearest (?:(£?\d+(?:\.\d+)?(?:/\d+)?) ?)?(\#(place)\b|\#(unitWord)\b)?|(\#(counting)) ?(decimal places?|d\.? ?p\.?|significant figures?|sig\.? ?figs?\.?|s\.? ?f\.?|digits?)(?![a-z]))"#
    /// How many of its brackets there are.
    static let accuracyGroups = 4

    static let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12]
    static func count(_ word: String) -> Int? { Int(word) ?? counts[word.lowercased()] }

    /// An accuracy as places after the point or significant figures. (The nearest 5, or a unit
    /// that isn't the number's own, is left to `step`.)
    static func accuracy(_ found: [String], from first: Int = 1) -> (places: Int?, figures: Int?, said: String)? {
        guard found.count >= first + 4 else { return nil }
        let size = found[first], name = found[first + 1].lowercased(), number = found[first + 2], kind = found[first + 3].lowercased()
        if !number.isEmpty {
            guard let count = count(number), count <= 10 else { return nil }
            if kind.hasPrefix("d"), !kind.hasPrefix("dig") { return (count, nil, "\(count) decimal place\(count == 1 ? "" : "s")") }
            guard count >= 1 else { return nil }
            return (nil, count, "\(count) significant figure\(count == 1 ? "" : "s")")
        }
        if size.isEmpty, let places = names[name] { return (places, nil, "the nearest \(name)") }
        if size.isEmpty, !name.isEmpty { return (0, nil, "the nearest \(name)") }
        if name.isEmpty || unit(name) != nil, let places = ["0.1": 1, "0.01": 2, "0.001": 3, "1": 0, "10": -1, "100": -2, "1000": -3, "10000": -4, "100000": -5, "1000000": -6][size.replacingOccurrences(of: "£", with: "")] {
            return (places, nil, "the nearest \(size)\(name.isEmpty ? "" : " " + name)")
        }
        return nil
    }

    static let names = ["whole number": 0, "whole unit": 0, "integer": 0, "unit": 0, "tenth": 1, "hundredth": 2, "thousandth": 3, "ten": -1, "hundred": -2, "thousand": -3, "ten thousand": -4,
                        "hundred thousand": -5, "million": -6, "penny": 2, "pence": 2, "pound": 0, "euro": 0, "dollar": 0, "cent": 2, "degree": 0]

    /// The accuracy in the sentence that asks ("Work out 17.3 ÷ 4.6 correct to 2 decimal places"),
    /// taken out of it. Nil, and nothing taken, where there's none or it's said twice.
    mutating func takeAccuracy() {
        guard !form.isRounded else { return }
        let found = NumberQuestion.every(NumberQuestion.accuracy, in: text)
        guard found.count == 1, let read = NumberQuestion.accuracy(found[0]) else { return }
        // (Beside what's asked, not beside something told: "5400 people, to the nearest hundred" was rounded already.)
        guard let sentence = NumberQuestion.sentences(text).first(where: { $0.contains(found[0][0].trimmingCharacters(in: .whitespaces)) }),
              NumberQuestion.has(#"\b(?:work out|find|calculate|what|how|write|express|convert|change|evaluate|estimate)\b"#, sentence) else { return }
        (form.places, form.figures, form.said) = read
        text = text.replacingOccurrences(of: found[0][0], with: "")
    }

    // MARK: Units

    static let unitWord = #"(?:mm|cm|km|mg|kg|ml|cl|millimetres?|centimetres?|kilometres?|metres?|miles?|milligrams?|kilograms?|grams?|tonnes?|millilitres?|centilitres?|litres?|seconds?|secs?|minutes?|mins?|hours?|hrs?|days?|weeks?|months?|years?|inches|inch|feet|foot|yards?|stone|pints?|gallons?|m|g|l|s)"#

    /// A unit's kind and how many of the smallest of its kind it is.
    static func unit(_ word: String) -> (kind: String, size: Rational)? {
        let table: [(String, String, Int)] = [
            (#"mm|millimetres?"#, "length", 1), (#"cm|centimetres?"#, "length", 10), (#"m|metres?"#, "length", 1000), (#"km|kilometres?"#, "length", 1_000_000),
            (#"mg|milligrams?"#, "mass", 1), (#"g|grams?"#, "mass", 1000), (#"kg|kilograms?"#, "mass", 1_000_000), (#"tonnes?"#, "mass", 1_000_000_000),
            (#"ml|millilitres?"#, "capacity", 1), (#"cl|centilitres?"#, "capacity", 10), (#"l|litres?"#, "capacity", 1000),
            (#"s|seconds?|secs?"#, "time", 1), (#"minutes?|mins?"#, "time", 60), (#"hours?|hrs?"#, "time", 3600), (#"days?"#, "time", 86400), (#"weeks?"#, "time", 604_800),
            (#"p|pence"#, "money", 1), (#"£|pounds?"#, "money", 100), (#"miles?"#, "mile", 1), (#"months?"#, "month", 1), (#"years?"#, "month", 12),
            (#"inch|inches"#, "imperial", 1), (#"foot|feet"#, "imperial", 12), (#"yards?"#, "imperial", 36), (#"pints?"#, "pint", 1), (#"gallons?"#, "pint", 8), (#"stone"#, "stone", 1),
        ]
        let name = word.lowercased()
        for (pattern, kind, size) in table where name.range(of: "^(?:\(pattern))$", options: .regularExpression) != nil { return (kind, Rational(size)) }
        return nil
    }

    // MARK: Making it plain

    /// Words a new sentence starts with, after a line or some maths with no full stop of its own.
    private static let starters = #"(?:Work out|Find|Calculate|What|How|Write|Give|Show|Which|Express|Estimate|Prove|You must|Round|Convert|Change|Put|List|Is|Hence|Given|State|Simplify)\b"#

    private static func plain(_ input: String) -> String {
        var text = Parser.raisedNegatives(input)
        for (from, to) in [("–", "-"), ("−", "-"), ("—", "-"), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("\t", " "), ("’", "'"), ("‘", "'"), ("“", "\""), ("”", "\""),
                           ("…", "..."), ("∕", "/"), ("⁄", "/"), ("⩽", "≤"), ("⩾", "≥"), ("*", "×"), ("∶", ":")] { text = text.replacingOccurrences(of: from, with: to) }
        text = raisedDigits(text)
        for (character, written) in Parser.vulgar where text.contains(character) {
            text = text.replacingOccurrences(of: "(\\d) ?\(character)", with: "$1 \(written)", options: .regularExpression).replacingOccurrences(of: String(character), with: written)
        }
        // A line ends a sentence where the next one starts like a sentence.
        text = text.replacingOccurrences(of: #"\s*\n\s*"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?<=[^.?!:;,\n])\n(?=\#(starters))"#, with: ". ", options: .regularExpression)
        // The marks, the question's number and the part's letter.
        func remove(_ pattern: String) { text = text.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive]) }
        remove(#"\(?\bTotal for Question \d{1,2}(?: is|:) \d{1,2} marks?\)?"#)
        remove(#"[\[(] ?\d{1,2} ?marks?[\])]"#)
        remove(#"(?<=[.?!] )[\[(]\d{1,2}[\])](?=\s|$)|(?<=\s)\[\d{1,2}\](?=\s|$)|(?<=[a-z.?!\d] )\(\d\)\s*$"#)
        text = text.replacingOccurrences(of: #"^\s*(?:Q(?:uestion)? ?\d{1,2} ?[:.)]? ?|\d{1,2}[.)] +|\d{1,2} +(?=(?:\([a-z]\) *)?[A-Z][a-z]))(?=\S)"#, with: "", options: [.regularExpression])
        text = text.replacingOccurrences(of: #"^\s*\([a-z]\) *(?:\([ivx]+\) *)?"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "\n", with: " ")
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        text = text.replacingOccurrences(of: #"(?<=[^.?!:;,]) (?=\#(starters))"#, with: ". ", options: .regularExpression)
        // 14 580 and 14,580 are one number, and so is 0.049 96.
        for _ in 0..<4 {
            let joined = text.replacingOccurrences(of: #"(?<![\d.,/])(\d{1,3}(?:\d{3})*)[ ,](\d{3})(?![\d]|/\d| ?×)"#, with: "$1$2", options: .regularExpression)
            if joined == text { break }
            text = joined
        }
        text = text.replacingOccurrences(of: #"(?<![\d.])(\d+\.\d{3}) (\d{1,3})(?![\d./])"#, with: "$1$2", options: .regularExpression)
        text = text.replacingOccurrences(of: #"([£€$]) (?=\d)"#, with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?<=\d) %|(?<=\d) ?per ?cent\b"#, with: "%", options: [.regularExpression, .caseInsensitive])
        // "Work out how much he pays" asks what "How much does he pay?" does.
        text = text.replacingOccurrences(of: #"\b(?:Work out|Find out|Find|Calculate|Determine|Write down) (?=(?:how|what|which)\b)"#, with: "", options: [.regularExpression, .caseInsensitive])
        // 0.7̇2̇ is written the way the reader writes it: rec(0.,72).
        return recurring(text)
    }

    private static func raisedDigits(_ input: String) -> String {
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9"]
        guard input.contains(where: { raised[$0] != nil }) else { return input.replacingOccurrences(of: #"\^\((-?\d+)\)"#, with: "^$1", options: .regularExpression) }
        var result = "", inPower = false
        for character in input {
            if let digit = raised[character] {
                if !inPower { result += "^"; inPower = true }
                result.append(digit)
            } else {
                inPower = false
                result.append(character)
            }
        }
        return result.replacingOccurrences(of: #"\^\((-?\d+)\)"#, with: "^$1", options: .regularExpression)
    }

    /// Dots over digits, or a decimal that trails off with its digits repeating ("0.3636..."), as rec(0.,36).
    private static func recurring(_ input: String) -> String {
        var text = input
        if text.unicodeScalars.contains("\u{0307}"), let regex = Patterns.expression(pattern: "(\\d+)\\.([\\d\u{0307}]+)") {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let front = Range(match.range(at: 1), in: text), let after = Range(match.range(at: 2), in: text) else { continue }
                var digits = "", dots: [Int] = []
                for scalar in text[after].unicodeScalars { if scalar == "\u{0307}" { dots.append(digits.count - 1) } else { digits.unicodeScalars.append(scalar) } }
                guard (1...2).contains(dots.count), dots[0] >= 0, dots.last == digits.count - 1 else { continue }
                text.replaceSubrange(whole, with: "rec(\(text[front]).\(digits.prefix(dots[0])),\(digits.dropFirst(dots[0])))")
            }
        }
        // "0.7 recurring": with one digit there's only one it can be.
        text = text.replacingOccurrences(of: #"(?<![\d.])(\d+)\.(\d),? recurring\b"#, with: "rec($1.,$2)", options: .regularExpression)
        if text.contains("..."), let regex = Patterns.expression(pattern: #"(?<![\d.])(\d+)\.(\d{3,})\.{3,}"#) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let front = Range(match.range(at: 1), in: text), let after = Range(match.range(at: 2), in: text) else { continue }
                let digits = String(text[after])
                // The shortest run of digits that comes round at least twice (three times for one digit by itself), to the end.
                search: for length in 1...max(1, digits.count / 2) {
                    let run = String(digits.suffix(length))
                    var count = 0, rest = digits[...]
                    while rest.hasSuffix(run) { rest = rest.dropLast(length); count += 1 }
                    guard count >= (length == 1 ? 3 : 2) else { continue }
                    // (Where it starts: 0.1666… repeats from the first 6, 0.2727… from the first 2.)
                    text.replaceSubrange(whole, with: "rec(\(text[front]).\(rest),\(run))")
                    break search
                }
            }
        }
        return text
    }

    /// The sentences, each with the mark that ends it. (A full stop with a digit after it is a decimal's point; "s.f." and "d.p." end nothing.)
    static func sentences(_ text: String) -> [String] {
        guard let regex = Patterns.expression(pattern: #"(?<!\d [sd])(?<!\d[sd])(?<! e\.g)[.?!](?=\s|$)"#) else { return [text] }
        var result: [String] = [], from = text.startIndex
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            let sentence = text[from..<range.upperBound].trimmingCharacters(in: .whitespaces)
            if !sentence.isEmpty { result.append(sentence) }
            from = range.upperBound
        }
        let rest = text[from...].trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { result.append(rest) }
        return result
    }

    static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    static func every(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    static func has(_ pattern: String, _ text: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
}

/// What a question says, as a solver works through it: each thing that's understood is taken
/// out, and an answer is only given when nothing that matters is left.
struct Telling {
    var text: String

    init(_ text: String) { self.text = text }

    /// The first place a pattern is found, taken out, with a mark left where it was.
    mutating func take(_ pattern: String, leaving mark: String = "¤") -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let whole = Range(match.range, in: text) else { return nil }
        let found = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        text.replaceSubrange(whole, with: " \(mark) ")
        text = text.replacingOccurrences(of: "  ", with: " ").replacingOccurrences(of: #" (?=[.,;:?])"#, with: "", options: .regularExpression)
        return found
    }

    func has(_ pattern: String) -> Bool { NumberQuestion.has(pattern, text) }

    /// An amount of something: £4.50, 35p, 2.4 kg, 36 students, 135.
    struct Amount {
        var value: Rational, unit: NumberWords.Unit, said: String, noun: String
        /// In a story with both pounds and pence, all in pounds.
        var inPounds: Rational? { unit == .measure("p") ? value / Rational(100) : (unit == .money ? value : nil) }
    }
    private static let quantity = #"(?<![\d.%/^:])([£€$])?((?:\d+ )?\d+/\d+(?= ?\#(NumberQuestion.unitWord)\b)|\d+ \d+/\d+(?= (?!of\b)[a-z]{3})|\d+(?:\.\d+)?)(?: (thousand|million|billion)\b)?(?:(p)\b| ?(\#(NumberQuestion.unitWord))\b)?(?![\d%/^:]|\.\d| ?:| [×÷]| \+ £?\d| \d+/)(?: ((?!and\b|or\b|in\b|at\b|to\b|for\b|after\b|by\b|of\b|from\b|on\b|is\b|was\b|when\b|each\b|per\b|a\b|plus\b|with\b|then\b|now\b|before\b|including\b|excluding\b|as\b|has\b|between\b|than\b|over\b|every\b|if\b)[a-z]+(?: [a-z]+)?))?"#

    /// The next amount, taken out with § left where it was. (What it's a number of stays, for the words that say which it is.)
    mutating func takeAmount() -> Amount? {
        guard let found = NumberQuestion.groups(Telling.quantity, in: text), var value = NumberWords.size(found[2]) else { return nil }
        if !found[3].isEmpty { guard let whole = NumberWords.size("1 " + found[3]).flatMap({ $0 * value }) else { return nil }; value = whole }
        let unit: NumberWords.Unit = !found[1].isEmpty ? .coins(found[1]) : !found[4].isEmpty ? .measure("p") : !found[5].isEmpty ? .measure(found[5]) : found[6].isEmpty ? .none : .count("")
        var said = found[0]
        if !found[6].isEmpty { said = String(said.dropLast(found[6].count + 1)) }
        guard take("(?<![\\d.%/^:])" + NSRegularExpression.escapedPattern(for: said), leaving: "§") != nil else { return nil }
        return Amount(value: value, unit: unit, said: said, noun: found[6])
    }
    /// Every amount there is.
    mutating func takeAmounts() -> [Amount] {
        var all: [Amount] = []
        while all.count < 8, let next = takeAmount() { all.append(next) }
        return all
    }

    /// Words that change what's asked or how it's worked out. One left over that no rule used
    /// means the question isn't understood.
    private static let matters = #"[\d%£€]|n't\b|\b(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|half|halves|halved|thirds?|quarters?|fifths?|dozen|doubles?|doubled|twice|trebled?|tripled?|each|every|per|remain\w*|rest|left|extra|more|less|fewer|others?|another|not|non|except|without|excluding|including|includes?|only|then|after\w*|before|again|also|difference|altogether|totals?|both|neither|most|least|if|until|unless|when|further|additional|combined|average|mean|ratio|percent\w*|fractions?|work out|find|calculate|estimate|how|what|which|who|explain|show|prove|why|give your|same|equal|increas\w*|decreas\w*|reduc\w*|gives?|gave|given|spends?|spent|lost|loses?|adds?|added|takes?|removed?|sold|sells?|instead|later|ago|now|next|first|second|third|last|previous|original\w*|profit|loss|discount|tax|vat|interest|free|half-price|deposit|change|weekly|monthly|daily|hourly|compound|simple|multiple|factor|prime|square|cube|cubed|squared|times)\b"#

    /// Whether nothing that matters is left, but for words this kind of question uses harmlessly.
    func isSpent(allowing harmless: String? = nil) -> Bool {
        var rest = text
        if let harmless { rest = rest.replacingOccurrences(of: "\\b(?:\(harmless))\\b", with: " ", options: [.regularExpression, .caseInsensitive]) }
        return !NumberQuestion.has(Telling.matters, rest)
    }
}
