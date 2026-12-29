import Foundation

/// A question in words made plain, for the readers of averages and chances (DataLists, MeanGroups, FrequencyTables,
/// SampleSpaces, ChanceRules, VennSets, BestBuys). They share one rule: every number, and every word that could change
/// the answer, has to be taken by something that knows what it's for. What's left over at the end may only be
/// words that say nothing ("a", "is", "at", a person's name); anything else means nil.
struct PlainQuestion: Sendable {
    /// The question's lines with the signs made plain, without labels, marks and margin notes.
    var lines: [String]
    /// All of it on one line, without the sentences that say how to write the answer.
    var text: String
    /// How the answer is to be written.
    var form: AnswerForm

    private static let known = Memo<PlainQuestion?>()

    /// Nil where the question wants a drawing or a reason, or says how to write its answer in a way that isn't known.
    static func read(_ input: String) -> PlainQuestion? { known.value(for: input) { make(input) } }

    /// Words that mean a number worked out isn't what's wanted.
    private static let refusal = #"\bdraw\b|\bshow that\b|\bprove\b|\bexplain\b|\bwhy\b|\btick\b|\breasons?\b|(?<!box )\bplot\b|\bsketch\b|\bshade\b|\bdescribe\b|\bcomplete the\b|\bcriticis|\bcomment on\b|\bis (?:he|she|it|this|that|[A-Z][a-z]+) (?:right|correct|wrong)\b|\bmistake|\bassumption"#

    private static func make(_ input: String) -> PlainQuestion? {
        guard input.count <= 1200, input.contains(where: \.isLetter) else { return nil }
        var raw = input
        for (from, to) in [("–", "-"), ("−", "-"), ("—", "-"), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("\t", " "), ("⩽", "≤"), ("<=", "≤"), ("⩾", "≥"), (">=", "≥"),
                           ("’", "'"), ("‘", "'"), ("′", "'"), ("“", "\""), ("”", "\""), ("º", "°"), ("½", " 1/2"), ("¼", " 1/4"), ("¾", " 3/4"), ("²", "^2"), ("³", "^3"), ("∶", ":")] {
            raw = raw.replacingOccurrences(of: from, with: to)
        }
        var lines = raw.components(separatedBy: .newlines).map { line in
            line.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: #" ?[\[(](?:total )?(?:for question \d+ is )?\d{1,2} marks?[\])]"#, with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"(?<=[.?]) ?[\[(]\d{1,2}[\])]$"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"^[•▪●*] ?"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }.filter { line in
            !line.isEmpty && line.range(of: #"^(?:do not(?: write)?|outside(?: the)?|box|turn over.*|answer\b.{0,12}|[\[(]\d{1,2}[\])]|[_. ]+)$"#, options: [.regularExpression, .caseInsensitive]) == nil
        }
        // The question's number alone on its line, above the question.
        if lines.count > 1, lines[0].range(of: #"^\d{1,2}[.)]?$"#, options: .regularExpression) != nil, lines[1].range(of: #"^[A-Z][a-z]*\b"#, options: .regularExpression) != nil { lines.removeFirst() }
        guard !lines.isEmpty else { return nil }
        // The question's own number and its part's letter: "8 The table…", "Q3.", "(b) Work out…".
        lines[0] = lines[0].replacingOccurrences(of: #"^(?:Q(?:uestion)? ?\d{1,2}\b[.:)]? ?|\d{1,2}[.)] (?=[A-Z])|\d{1,2} (?=[A-Z][a-z]+ [a-z]))"#, with: "", options: .regularExpression)
        lines = lines.map { $0.replacingOccurrences(of: #"^(?:\d{1,2} ?(?=\([a-h]\)))?\(?(?:[a-h]|i{1,3}|iv|v)\) ?(?:\((?:i{1,3}|iv|v)\) ?)?(?=\S)"#, with: "", options: .regularExpression) }.filter { !$0.isEmpty }
        var text = lines.joined(separator: " ")
        guard !refuses(text) else { return nil }
        var form = AnswerForm()
        guard let left = form.taken(from: text) else { return nil }
        text = left.replacingOccurrences(of: #"\byou must show (?:all )?your working\.?|\bshow (?:all )?your working\.?|\byou may use a calculator\.?"#, with: " ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return PlainQuestion(lines: lines, text: text, form: form)
    }

    private static func refuses(_ text: String) -> Bool { text.range(of: refusal, options: [.regularExpression, .caseInsensitive]) != nil }
}

/// How a question wants its answer written: "Give your answer to 2 decimal places", "as a percentage", "in its simplest form".
struct AnswerForm: Sendable {
    var places: Int?
    var figures: Int?
    /// To the nearest whole number (1), ten, penny (0.01 of a pound).
    var nearest: Rational?
    var nearestName = ""
    var asDecimal = false, asPercentage = false, asFraction = false

    var isRounded: Bool { places != nil || figures != nil || nearest != nil }

    private static let counts = ["one": 1, "two": 2, "three": 3, "four": 4]

    /// The text without what it says about the answer's form, or nil where it says something that isn't known.
    mutating func taken(from text: String) -> String? {
        var rest = text
        let lead = #"(?:,? ?\(?(?:(?:give|write|leave|round|state|express) (?:your |the |each |all )?(?:final )?(?:answers?|it) (?:correct |rounded )?|correct |rounded |accurate ))"#
        /// Takes one way of saying it out of the text, with the words it hangs on, and gives what was caught.
        func take(_ pattern: String, bare: Bool = false) -> [String]? {
            let whole = "\(lead)\(bare ? "?" : "")\(pattern)\\)?(?=[.,;]|\\s|$)\\.?"
            guard let regex = Patterns.expression(pattern: whole, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)), let range = Range(match.range, in: rest) else { return nil }
            let caught = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: rest).map { String(rest[$0]) } ?? "" }
            rest.replaceSubrange(range, with: rest[range].hasSuffix(".") ? ". " : " ")
            return caught
        }
        if let found = take(#",? ?(?:as a (decimal|percentage|fraction) )?(?:correct )?to (\d|one|two|three|four) ?(decimal places?|d\.? ?p\.?|significant figures?|s\.? ?f\.?)"#, bare: true) {
            guard let n = Int(found[2]) ?? Self.counts[found[2].lowercased()] else { return nil }
            if found[3].lowercased().hasPrefix("d") { places = n } else { figures = n }
            note(found[1])
        } else if let found = take(#",? ?(?:correct )?to the nearest (whole number|integer|penny|pence|p|pound|£|cent|euro|dollar|ten|hundred|thousand|minute|second|kg|gram|g|cm|mm|m|metre|degree|percent|mark|year|tenth|hundredth|£?\d+p?)"#, bare: true) {
            let name = found[1].lowercased()
            nearestName = name
            switch name {
            case "penny", "pence", "p", "cent", "hundredth": nearest = Rational.make(1, 100)
            case "tenth": nearest = Rational.make(1, 10)
            case "ten": nearest = Rational(10)
            case "hundred": nearest = Rational(100)
            case "thousand": nearest = Rational(1000)
            default:
                if let n = Int(name.filter(\.isNumber)) { nearest = name.hasSuffix("p") ? Rational.make(n, 100) : Rational(n) } else { nearest = Rational(1) }
            }
        }
        if let found = take(#"(?:as|in) an? (?:exact |single )?(decimal|percentage|fraction)(?: in (?:its|their) (?:simplest|lowest) (?:form|terms))?"#) { note(found[1]) }
        if take(#"(?:as a fraction )?in (?:its|their) (?:simplest|lowest) (?:form|terms)"#, bare: true) != nil { asFraction = true }
        // Any other word about the answer's form isn't known.
        guard rest.range(of: #"\b(?:give|write|leave|round|express|state) (?:your|the|each) answers?\b|\bstandard form\b|\bdecimal places?\b|\bsignificant figures?\b|\bnearest\b"#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        return rest
    }

    private mutating func note(_ kind: String) {
        switch kind.lowercased() {
        case "decimal": asDecimal = true
        case "percentage": asPercentage = true
        case "fraction": asFraction = true
        default: break
        }
    }

    /// A value rounded as asked.
    func rounded(_ value: Rational) -> Rational? {
        func round(_ v: Rational, to step: Rational) -> Rational? {
            guard let steps = v / step, let doubled = steps * Rational(2) else { return nil }
            // Half goes away from nought.
            let sign = doubled.numerator < 0 ? -1 : 1
            let size = Rational.make(abs(doubled.numerator), doubled.denominator)!
            guard let top = Rational.add(size.numerator, size.denominator) else { return nil }
            let whole = top / (2 * size.denominator)
            return Rational(sign * whole) * step
        }
        if let nearest { return round(value, to: nearest) }
        if let places, places <= 9 { return round(value, to: Rational.make(1, Int(pow(10, Double(places))))!) }
        if let figures, figures >= 1, !value.isZero {
            let power = figures - 1 - Int(floor(log10(abs(value.double)) + 1e-12))
            guard abs(power) <= 12, let step = power >= 0 ? Rational.make(1, Int(pow(10, Double(power)))) : Rational(Int(pow(10, Double(-power)))) else { return nil }
            return round(value, to: step)
        }
        return value
    }

    /// How it's rounded, in words: "to 2 decimal places".
    var roundingWords: String {
        if let places { return "to \(places) decimal place\(places == 1 ? "" : "s")" }
        if let figures { return "to \(figures) significant figure\(figures == 1 ? "" : "s")" }
        return "to the nearest \(nearestName)"
    }
}

/// What's left to be understood of a question's words, as one thing after another is read out of it.
struct Ledger {
    private(set) var rest: String

    init(_ text: String) { rest = text }

    /// Where something was read out: a full stop's worth of gap, so what stood either side isn't read together.
    static let gap = " ¤ "

    func has(_ pattern: String) -> Bool { rest.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }

    func groups(_ pattern: String, exact: Bool = false) -> [String]? { Words.groups(pattern, in: rest, exact: exact) }

    /// Reads the first match out, and gives what its groups caught.
    mutating func take(_ pattern: String, exact: Bool = false) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: exact ? [] : [.caseInsensitive]),
              let match = regex.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)), match.range.length > 0, let range = Range(match.range, in: rest) else { return nil }
        let caught = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: rest).map { String(rest[$0]) } ?? "" }
        rest.replaceSubrange(range, with: Self.gap)
        return caught
    }

    /// Reads out every match.
    mutating func takeAll(_ pattern: String, exact: Bool = false) -> [[String]] {
        var all: [[String]] = []
        while all.count < 40, let one = take(pattern, exact: exact) { all.append(one) }
        return all
    }

    /// Whether what's left says nothing: only small words, names of people, and the words allowed here.
    func isSpent(_ allowed: Set<String> = []) -> Bool { leftover(allowed) == nil }

    /// The first word left that means something.
    func leftover(_ allowed: Set<String> = []) -> String? {
        for piece in rest.split(whereSeparator: { " ¤.,;:?!()\"".contains($0) }) {
            var word = String(piece)
            if word.hasSuffix("'s") { word = String(word.dropLast(2)) }
            let lower = word.lowercased()
            if Words.filler.contains(lower) || allowed.contains(lower) || allowed.contains(Words.stem(lower)) { continue }
            // A name: a capital and small letters, and not a word that means something here.
            if word.range(of: #"^[A-Z][a-z]+$"#, options: .regularExpression) != nil, !Words.telling.contains(lower) { continue }
            return word
        }
        return nil
    }
}

/// Small helpers for reading words.
enum Words {
    /// Words that say nothing by themselves.
    static let filler: Set<String> = ["a", "an", "the", "is", "are", "was", "were", "be", "been", "being", "at", "of", "in", "on", "for", "from", "to", "and", "with", "into", "out", "by", "as", "it", "its",
                                      "he", "she", "they", "we", "you", "his", "her", "hers", "their", "our", "your", "them", "him", "this", "that", "these", "those", "there", "here", "has", "have", "had",
                                      "will", "would", "can", "could", "may", "then", "so", "also", "do", "does", "did", "i", "ii", "-", "·", "•", "'"]
    /// Words that change an answer: with a capital too, these are never a person's name.
    static let telling: Set<String> = ["not", "no", "each", "every", "all", "both", "neither", "either", "none", "only", "exactly", "another", "other", "others", "more", "less", "fewer", "most", "least", "new", "now",
                                       "extra", "remaining", "rest", "except", "without", "if", "given", "when", "after", "before", "until", "unless", "or", "but", "half", "twice", "double", "two", "three", "four", "five",
                                       "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "twenty", "thirty", "forty", "fifty", "hundred", "one", "once", "again", "first", "second", "third", "last", "next",
                                       "replaced", "biased", "unfair", "loaded", "total", "sum", "difference", "product", "mean", "median", "mode", "range", "probability", "expected", "estimate", "which", "who", "what",
                                       "how", "find", "work", "calculate", "write", "increase", "decrease", "added", "removed", "today", "years", "percentage", "fraction", "ratio", "assume", "suppose", "however", "instead",
                                       "same", "different", "equal", "equally", "at", "between", "above", "below", "over", "under", "than", "times", "per", "chance", "table", "graph", "chart", "diagram"]

    static func groups(_ pattern: String, in text: String, exact: Bool = false) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: exact ? [] : [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    static func every(_ pattern: String, in text: String, exact: Bool = false) -> [[String]] {
        guard let regex = Patterns.expression(pattern: pattern, options: exact ? [] : [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    static func has(_ pattern: String, _ text: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }

    private static let units = ["two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15,
                                "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "hundred": 100]
    private static let places = ["second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10, "eleventh": 11, "twelfth": 12]

    /// "Four of the six cards" with its number words as numbers: "4 of the 6 cards". ("One" is left, since it's as often "one of them" as 1.
    /// "twenty-five" and "a hundred" are left as they are too, so they're never half read.)
    static func numbered(_ text: String) -> String {
        guard let regex = Patterns.expression(pattern: #"(?<![\w-])(?:two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty)(?![\w-])"#, options: [.caseInsensitive]) else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: result), let value = units[result[range].lowercased()] else { continue }
            result.replaceSubrange(range, with: String(value))
        }
        return result
    }

    /// 5 from "5", "five" or "fifth".
    static func count(_ word: String) -> Int? {
        let lower = word.lowercased()
        return Int(word) ?? units[lower] ?? places[lower] ?? (lower == "one" || lower == "first" ? 1 : nil) ?? groups(#"^(\d+)(?:st|nd|rd|th)$"#, in: lower).flatMap { Int($0[1]) }
    }

    /// "28 500" and "1,200" as one number each. (Not in a list: "98 104 110" stays three.)
    static func grouped(_ text: String) -> String {
        text.replacingOccurrences(of: #"(?<![\d.,])(\d{1,3}),(\d{3})(?:,(\d{3}))?(?![\d,]|\.\d{4})"#, with: "$1$2$3", options: .regularExpression)
            .replacingOccurrences(of: #"(?<![\d.,]|\d )([1-9]\d{0,2}) (\d{3})(?: (\d{3}))?(?!\d|,\d| \d|\.\d{3})"#, with: "$1$2$3", options: .regularExpression)
    }

    private static let odd = ["children": "child", "scarves": "scarf", "loaves": "loaf", "knives": "knife", "shelves": "shelf", "ties": "tie", "pies": "pie", "people": "person", "men": "man", "women": "woman", "mice": "mouse", "feet": "foot", "dice": "die", "lost": "lose", "won": "win", "ate": "eat", "eaten": "eat", "took": "take",
                              "taken": "take", "chose": "choose", "chosen": "choose", "drew": "draw", "drawn": "draw", "drove": "drive", "wore": "wear", "worn": "wear", "had": "have", "has": "have", "went": "go", "goes": "go", "does": "do",
                              "colours": "colour", "color": "colour", "colors": "colour", "lies": "lie", "grew": "grow", "grown": "grow", "broken": "break", "broke": "break", "spun": "spin", "threw": "throw", "thrown": "throw", "played": "play"]

    /// A word cut down so that its forms come out the same: "studies" and "study", "wins" and "winning", "boxes" and "box".
    static func stem(_ given: String) -> String {
        var word = given.lowercased()
        if word.hasSuffix("'s") { word = String(word.dropLast(2)) }
        if word.hasSuffix("'") { word = String(word.dropLast()) }
        if let known = odd[word] { word = known }
        guard word.count > 3 else { return word.count == 3 && word.hasSuffix("e") ? String(word.dropLast()) : word }
        func undoubled(_ w: String) -> String {
            let letters = Array(w)
            guard letters.count >= 3, letters[letters.count - 1] == letters[letters.count - 2], !"lsz".contains(letters[letters.count - 1]) || letters.count <= 4 else { return w }
            return String(letters.dropLast())
        }
        if word.hasSuffix("ies") { word = String(word.dropLast(3)) + "y" }
        else if word.hasSuffix("ied") { word = String(word.dropLast(3)) + "y" }
        else if word.hasSuffix("ing"), word.count > 5 { word = undoubled(String(word.dropLast(3))) }
        else if word.hasSuffix("ed"), word.count > 4 { word = undoubled(String(word.dropLast(2))) }
        else if word.hasSuffix("es"), !word.hasSuffix("ees") { word = String(word.dropLast(2)) }
        else if word.hasSuffix("s"), !word.hasSuffix("ss"), !word.hasSuffix("us"), !word.hasSuffix("is") { word = String(word.dropLast()) }
        if word.hasSuffix("ie") { word = String(word.dropLast(2)) + "y" }
        else if word.hasSuffix("e"), word.count > 3 { word = String(word.dropLast()) }
        return word
    }

    /// The words of a phrase that say what it's about, cut down.
    static func stems(_ phrase: String, dropping: Set<String> = []) -> [String] {
        phrase.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init)
            .filter { !filler.contains($0.lowercased()) && !dropping.contains($0.lowercased()) }.map { stem($0) }.filter { !$0.isEmpty }
    }

    /// A number as it's written, in Exact arithmetic: "0.35", "3/8", "35%", "-4", "£3.50".
    static func value(_ text: String) -> Rational? {
        var word = text.replacingOccurrences(of: "[£$€ ,]", with: "", options: .regularExpression)
        var scale = Rational(1), sign = 1
        if word.hasSuffix("%") { word.removeLast(); scale = Rational.make(1, 100)! }
        if word.hasPrefix("-") { word.removeFirst(); sign = -1 }
        let parts = word.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard let top = Rational.parse(parts[0]), !parts[0].isEmpty else { return nil }
        var result = top
        if parts.count == 2 { guard let bottom = Rational.parse(parts[1]), let over = top / bottom else { return nil }; result = over }
        guard parts.count <= 2, let scaled = result * scale else { return nil }
        return sign < 0 ? scaled.negated : scaled
    }
}

/// Building an answer from an exact value: the sum as the working starts, rounded or dressed as asked.
enum PlainAnswer {
    static func expr(_ value: Rational) -> Expr { .number(.exact(value)) }

    /// A value written out: whole or as a decimal, or a fraction where a decimal would go on for ever.
    static func written(_ value: Rational) -> String {
        if value.isInteger { return Format.text(.integer(value.numerator)) }
        return Format.text(decimal(value))
    }

    /// The value as a decimal, for showing in lines of working.
    static func decimal(_ value: Rational) -> Expr { value.isInteger ? .integer(value.numerator) : .number(.real(Double(String(format: "%.12g", value.double)) ?? value.double)) }

    /// The value as it's said in a sentence: 3/8 or 0.35.
    static func shown(_ value: Rational) -> String { written(value).count <= 6 ? written(value) : "\(value.numerator)∕\(value.denominator)" }

    static func over(_ top: Expr, _ bottom: Expr) -> Expr { .multiply([top, .power(bottom, .minusOne)]) }

    /// A number worked out from `sum`, with the steps that led to the sum in front. `money` is the sign it's in; `unit` what it's measured in.
    static func number(_ value: Rational, sum: Expr, _ lead: [Step], form: AnswerForm, money: String? = nil, unit: String? = nil, text: String) -> Problem? {
        var problem: Problem
        if form.asPercentage {
            guard let percent = value * Rational(100), let shown = form.rounded(percent) else { return nil }
            return words(text, written(shown) + "%", lead + [Step("Write it as a percentage", "Multiply by 100.", [MathLine(sum * .integer(100), decimal(percent))])])
        }
        if form.isRounded {
            guard let shown = form.rounded(value) else { return nil }
            let steps = lead + [Step("Work it out", "", [MathLine(sum, decimal(value))]), Step("Round it", "The answer is asked for \(form.roundingWords).")]
            if let places = form.places, money == nil, !shown.isInteger || places > 0 {
                // 5.0 to one decimal place keeps its nought.
                var answer = String(format: "%.\(places)f", shown.double).replacingOccurrences(of: "-", with: "−")
                if let unit { answer += (unit.hasPrefix("°") || unit == "%" ? "" : " ") + unit }
                return words(text, answer, steps)
            }
            problem = Problem(kind: .evaluate(decimal(shown)), text: "", usesDecimals: true)
            problem.lead = steps
        } else {
            problem = Problem(kind: .evaluate(sum), text: "", usesDecimals: !form.asFraction)
            problem.lead = lead
        }
        if let money { problem.unit = .money(money) } else if let unit { problem.unit = .measure(unit) }
        return problem
    }

    /// An answer that isn't one number, or not one the engine writes: "median 7, range 9", "The 750 g box".
    static func words(_ question: String, _ answer: String, _ lead: [Step]) -> Problem {
        var problem = Problem(kind: .worded(question: question.replacingOccurrences(of: "/", with: "∕"), answers: [MathLine(.symbol(answer))]), text: "", usesDecimals: false)
        problem.lead = lead
        return problem
    }
}
