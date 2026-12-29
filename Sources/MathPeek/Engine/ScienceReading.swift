import Foundation

/// A science question read for what it tells and what it asks: every amount with its unit and the words round it,
/// and the one quantity that's wanted. The solvers in `Science` and `Chemistry` answer only when every amount told
/// has a part in the working, so what couldn't be read or used is never passed over.
struct ScienceReading {
    struct Amount {
        /// Its size in its own unit.
        var value: Double
        /// As it's written, without the unit: "3 × 10⁸".
        var written: String
        /// Nil for a bare number.
        var measure: Measure?
        /// What it's an amount of, from its unit: "mass", "speed", "percent", "number".
        var kind: String
        /// The words before it and after it, as far as the next amount or the end of the sentence.
        var before: String
        var after: String
        /// Where it stands in the text.
        var place: Range<Int>
        /// A time told in two parts, as it was told: "2 h 30 min".
        var joined: String?

        /// Its size in another unit of the same kind.
        func size(in unit: Measure) -> Double {
            guard let measure, measure != unit else { return value }
            // (A mile isn't a number of metres here until the question says so: an amount that can't be changed is no amount at all.)
            guard measure.isLike(unit) else { return .nan }
            return ScienceReading.tidy(value * measure.size / unit.size)
        }

        /// "15 m/s", "0.5 kWh".
        var shown: String { written + (measure.map { ScienceReading.spaced($0.name) } ?? (kind == "percent" ? "%" : "")) }
    }

    /// The whole question, on one line, with labels and marks gone.
    var text: String
    var small: String
    var amounts: [Amount]
    /// What's asked for: the words after "Calculate", "What is", "How far".
    var ask: String
    /// The unit the answer is wanted in, where the question says.
    var wanted: Measure?
    /// How the answer is to be written: "to 2 significant figures", "in standard form".
    var form: String

    static func spaced(_ unit: String) -> String { unit == "p" ? unit : " " + unit }

    /// A number with the noise of working in twos taken off.
    static func tidy(_ value: Double) -> Double { Double(String(format: "%.12g", value)) ?? value }

    // MARK: Reading

    private static let known = Memo<ScienceReading?>()

    static func read(_ input: String) -> ScienceReading? { known.value(for: input) { make(input) } }

    private static func replaced(_ text: String, _ pattern: String, _ with: String) -> String {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: with)
    }

    static func matches(_ pattern: String, _ text: String) -> [[String]] {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    static func has(_ pattern: String, _ text: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }

    private static func make(_ input: String) -> ScienceReading? {
        guard input.count <= 900, input.contains(where: \.isNumber) else { return nil }
        var text = input
        for (from, to) in [("−", "-"), ("–", "-"), ("—", "-"), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("\t", " "), ("’", "'"), ("‘", "'"), ("º", "°"), ("µ", "μ"), ("⋅", "·")] { text = text.replacingOccurrences(of: from, with: to) }
        // The marks, and the question's own number and letter.
        text = replaced(text, #"[\[(] ?\d{1,2} ?marks? ?[\])]|\(\d\)(?=\s*(?:\n|$))"#, " ")
        text = replaced(text, #"(?m)^\s*(?:Q(?:uestion)? ?\d{1,2}(?: ?[:.)])?(?=\s)|\d{1,2} ?[.)](?=\s)|0 ?\d(?: ?\. ?\d)?(?=\s+[A-Z])|\(?[a-h]\)(?=\s)|\((?:i|ii|iii|iv|v|vi)\)(?=\s))"#, " ")
        text = replaced(text, #"^\s*(?:\(?[a-h]\)|\((?:i|ii|iii|iv|v)\))\s"#, " ")
        // (The full stop in "p.d. of 12 V" doesn't end its sentence.)
        if let regex = Patterns.expression(pattern: #"\b([Pp]\.?d)\.(?=\s+[a-z\d(])"#) { text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1") }
        // "14 A plane flies …": a number that nothing's counted by, before a sentence's first word. ("12 A current flows" has its amps.)
        if let regex = Patterns.expression(pattern: #"^\s*\d{1,2}(?=\s+(?:The|An|In|This|Calculate|Work out|Find|A\s+(?!current|fuse|flows?|passes|is|and|for|when|through|supply|from|to|in|at)[a-z]+)\s)"#) { text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ") }
        // The line left for the answer has the unit it's wanted in: "Density = ............ g/cm³".
        var line: Measure?
        if let regex = Patterns.expression(pattern: #"(?:[A-Za-z][A-Za-z ]{0,30}[=:]?\s*)?(?:_{2,}|\.{4,}|…{2,}|(?:\. ){4,})\s*([^\s.,;)][^\n]{0,16})?"#),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let whole = Range(match.range, in: text) {
            if let end = Range(match.range(at: 1), in: text) {
                let rest = Array(text[end])
                guard let (measure, last) = Measure.read(rest, at: 0), rest[last...].allSatisfy({ " .\n".contains($0) }) else { return nil }
                line = measure
            }
            text.replaceSubrange(whole, with: " ")
        }
        // Formulas quoted to be used: they tell nothing about this question. ("Use kinetic energy = 0.5 × mass × speed²".)
        text = replaced(text, #"(?:\(\s*)?(?:(?:you may |you should )?use (?:the |this )?(?:equation|formula)?:?\s*)?(?<![A-Za-z])[A-Za-zΔρλ][A-Za-zΔρλ ]{0,40}\s?=\s?(?:(?:½|0\.5|1/2)\s?[×x*]?\s?)?\(?(?:[A-Za-z]{3,}|[A-Za-zΔρλθ]{1,3}(?=\s?[×÷*/²]))[^.?\n=\d]*(?:\s?[×x]\s?100\s?%?)?(?:\)(?=\s|$|\.))?"#, " ")
        // "(final velocity)² − (initial velocity)² = 2 × acceleration × distance", "v² − u² = 2as".
        text = replaced(text, #"(?:\b(?:you may |you should )?use (?:the |this )?(?:equation|formula)?:?\s*)?(?:\([a-z ]{3,30}\)²?|(?<![a-z])[a-z]²) ?[-+×] ?(?:\([a-z ]{3,30}\)²?|[a-z]²) ?= ?(?:2|½|0\.5)? ?×? ?[a-z][a-z ×]{1,60}(?=\s*(?:\n|[.)]|$))"#, " ")
        text = replaced(text, #"\s+"#, " ").trimmingCharacters(in: .whitespaces)
        // Sizes of units it reminds of: "(1 kWh = 3.6 MJ)", "1 litre = 1000 cm³".
        for found in matches(#"\(?\s?(?<![\d.])(1 ?[^\d=()]{1,18}) ?= ?(\d[\d ,.]*(?: ?[×x] ?10(?:\^\d|[⁰¹²³⁴⁵⁶⁷⁸⁹])+)? ?[^\d=()., ][^\d=(),. ]{0,10})\s?\)?"#, text) {
            guard let a = Quantities.amount(found[1]), let b = Quantities.amount(found[2]), let x = a.measure, let y = b.measure, x.isLike(y), abs(a.value * x.size / (b.value * y.size) - 1) < 1e-6 else { continue }
            text = text.replacingOccurrences(of: found[0], with: " ")
        }
        // How the answer's to be written has numbers of its own.
        var form = ""
        for pattern in [#",? ?\(?\b(?:(?:give|write|express|round|state|leave) (?:your |the )?(?:final )?(?:answer )?)?(?:correct )?to (?:an? )?(?:\d|one|two|three|four|five) ?(?:significant figures?|s\.? ?f\.?(?![a-z])|sig\.? ?figs?\.?|decimal places?|d\.? ?p\.?(?![a-z]))\)?"#,
                        #",? ?\(?\b(?:(?:give|write|express|round|state) (?:your |the )?(?:answer )?)?(?:correct )?to the nearest (?:[a-z]+|10+)\b(?: number)?\)?"#, #"\b(?:give|write|express) your answer in standard form\b|,? ?\bin standard form\b"#] {
            for found in matches(pattern, text) { form += " " + found[0].lowercased(); text = text.replacingOccurrences(of: found[0], with: " ") }
        }
        text = replaced(text, #"\s+"#, " ").trimmingCharacters(in: .whitespaces)
        guard let amounts = amounts(in: text), !amounts.isEmpty else { return nil }
        // A year isn't a fixed number of seconds: how far light goes in one needs the days in it told.
        func has(_ part: String, _ amount: Amount) -> Bool { amount.measure?.base[part] != nil }
        guard !amounts.contains(where: { has("year", $0) || has("month", $0) }) || !amounts.contains(where: { has("s", $0) }) else { return nil }
        guard let ask = ask(in: text) else { return nil }
        var wanted = Measure.asked(in: text)
        if let line, let wanted, line != wanted { return nil }
        // "How many minutes does it take", "to the nearest minute": the unit's in the question itself.
        for found in matches(#"^how many (.+)$"#, ask) + (wanted == nil && line == nil ? matches(#"\bto the nearest (.+)$"#, form) : []) {
            if let (unit, _) = Measure.read(Array(found[1].replacingOccurrences(of: "kwh", with: "kWh")), at: 0), unit != Measure("mol") { wanted = unit }
        }
        return ScienceReading(text: text, small: text.lowercased(), amounts: amounts, ask: ask, wanted: wanted ?? line, form: form)
    }

    // MARK: Amounts

    private static let numberWords: [String: Double] = ["two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "hundred": 100]

    /// Every number in the text with its unit. Nil when one can't be made out, since the question can't be answered without it.
    private static func amounts(in text: String) -> [Amount]? {
        let characters = Array(text)
        var found: [Amount] = []
        var index = 0
        func isDigit(_ at: Int) -> Bool { at >= 0 && at < characters.count && characters[at].isASCII && characters[at].isNumber }
        func isLetter(_ at: Int) -> Bool { at >= 0 && at < characters.count && characters[at].isLetter }
        func string(_ from: Int, _ to: Int) -> String { String(characters[from..<min(to, characters.count)]) }
        while index < characters.count {
            let character = characters[index]
            // Numbers and half hours in words: "two", "half an hour", "an hour".
            if character.isLetter, !isLetter(index - 1) {
                var end = index
                while end < characters.count, characters[end].isLetter { end += 1 }
                let word = string(index, end).lowercased(), rest = string(end, end + 20).lowercased()
                if let (size, length) = Self.partOfHour(word, rest) {
                    found.append(Amount(value: size, written: Quantities.plain(size), measure: Measure("h"), kind: "time", before: "", after: "", place: index..<(end + length)))
                    index = end + length
                    continue
                }
                if let value = numberWords[word] ?? (word == "one" ? 1 : nil) {
                    let start = end < characters.count && characters[end] == " " ? end + 1 : end
                    let unit = start < characters.count ? Measure.read(characters, at: start) : nil
                    // ("One end", "one of" count nothing.)
                    if word != "one" || (unit != nil && unit!.end - start > 1) {
                        found.append(Amount(value: value, written: Quantities.plain(value), measure: unit?.measure, kind: unit.map { Self.kind(of: $0.measure) } ?? "number", before: "", after: "", place: index..<(unit?.end ?? end)))
                        index = unit?.end ?? end
                        continue
                    }
                }
                index = end
                continue
            }
            // The numbers of names and formulas: "carbon-14", "CO₂", "V1", and the raised ones of ³⁵Cl.
            if character.isNumber, !"½¼¾".contains(character), isLetter(index - 1) || (index > 1 && characters[index - 1] == "-" && isLetter(index - 2)) || !character.isASCII {
                while index < characters.count, characters[index].isNumber { index += 1 }
                continue
            }
            guard character.isNumber else { index += 1; continue }
            let start = index > 0 && characters[index - 1] == "-" && !isDigit(index - 2) && !(index > 1 && characters[index - 2] == " " && isDigit(index - 3)) ? index - 1 : index
            // Money before its number.
            let hasPound = start > 0 && characters[start - 1] == "£"
            while index < characters.count {
                if isDigit(index) || "½¼¾".contains(characters[index]) { index += 1 }
                else if ".,".contains(characters[index]), isDigit(index + 1), characters[index] == "." || (isDigit(index + 2) && isDigit(index + 3)) { index += 1 }
                else if characters[index] == " ", index - start <= 3 || string(start, index).contains(" "), !string(start, index).contains("."), isDigit(index + 1), isDigit(index + 2), isDigit(index + 3), !isDigit(index + 4) { index += 1 }
                else { break }
            }
            // A clock time, a ratio, a date: read by other solvers.
            if index < characters.count, characters[index] == ":", isDigit(index + 1) { return nil }
            var written = string(start, index)
            guard var value = number(written) else { return nil }
            if index < characters.count, characters[index] == "/", isDigit(index + 1), !written.contains(".") {
                var end = index + 1
                while isDigit(end) { end += 1 }
                guard let bottom = Double(string(index + 1, end)), bottom > 0 else { return nil }
                value /= bottom
                index = end
                written = string(start, index)
            }
            // × 10⁸
            if let (power, end) = powerOfTen(characters, index) {
                value = Self.tidy(Double("\(value)e\(power)") ?? value * pow(10, Double(power)))
                index = end
                written = string(start, index)
            } else if index < characters.count, "^⁰¹²³⁴⁵⁶⁷⁸⁹⁻".contains(characters[index]) {
                // 10⁵ by itself.
                guard written == "10" else { return nil }
                var end = index
                while end < characters.count, isDigit(end) || "^-()⁰¹²³⁴⁵⁶⁷⁸⁹⁻".contains(characters[end]) { end += 1 }
                guard let size = Parser.expression(string(start, end))?.evaluate() else { return nil }
                value = size
                index = end
                written = string(start, index)
            }
            var measure: Measure?
            var kind = "number"
            let next = index < characters.count && characters[index] == " " ? index + 1 : index
            if hasPound { measure = Measure("£"); kind = "money"
                // "£0.28 per kWh"
                let ahead = string(index, index + 5).lowercased()
                let skip = ahead.hasPrefix(" per ") ? 5 : ahead.hasPrefix("/") ? 1 : 0
                if skip > 0 {
                    guard let (per, end) = Measure.read(characters, at: index + skip) else { return nil }
                    measure = Measure([.init(symbol: "£", power: 1)] + per.parts.map { .init(symbol: $0.symbol, power: -$0.power) })
                    kind = Self.kind(of: measure!)
                    index = end
                }
            } else if index < characters.count, characters[index] == "%" { kind = "percent"; index += 1 }
            else if next < characters.count, characters[next] == "p" || string(next, next + 5) == "pence", !isLetter(next + (characters[next] == "p" && string(next, next + 5) != "pence" ? 1 : 5)) {
                // "28p", "28p per kWh", "28 pence per kilowatt-hour"
                index = next + (string(next, next + 5) == "pence" ? 5 : 1)
                measure = Measure("p"); kind = "money"
                let ahead = string(index, index + 6).lowercased()
                let skip = ahead.hasPrefix(" per ") ? 5 : ahead.hasPrefix("/") ? 1 : 0
                if skip > 0 {
                    guard let (per, end) = Measure.read(characters, at: index + skip) else { return nil }
                    measure = Measure([.init(symbol: "p", power: 1)] + per.parts.map { .init(symbol: $0.symbol, power: -$0.power) })
                    kind = Self.kind(of: measure!)
                    index = end
                }
            }
            else if next < characters.count, characters[next] == "-", isLetter(next + 1), let (read, end) = Measure.read(characters, at: next + 1), end - next > 2 { measure = read; kind = Self.kind(of: read); index = end }
            else if next < characters.count, let (read, end) = Measure.read(characters, at: next) {
                // (Not the article or the pronoun, "5 A student", nor a letter of a formula, "2 N₂".)
                let after = end < characters.count ? characters[end] : " "
                guard !("₀₁₂₃₄₅₆₇₈₉".contains(after)) else { return nil }
                measure = read; kind = Self.kind(of: read); index = end
            }
            // "2 hours 30 minutes", "1 min 20 s", "2 hours and 30 minutes" are one time.
            if kind == "time", let last = found.last, last.kind == "time", let whole = last.measure, let part = measure, part.size < whole.size,
               has(#"^,? ?(?:and )?$"#, string(last.place.upperBound, start)), value * part.size < whole.size {
                found[found.count - 1].joined = last.joined == nil ? "\(last.shown) \(Quantities.plain(value)) \(part.name)" : nil
                found[found.count - 1].value = Self.tidy(last.value + value * part.size / whole.size)
                found[found.count - 1].written = Quantities.plain(found[found.count - 1].value)
                found[found.count - 1].place = last.place.lowerBound..<index
                continue
            }
            found.append(Amount(value: value, written: Self.neat(written), measure: measure, kind: kind, before: "", after: "", place: start..<index))
        }
        // The words round each: back to the amount before or the start of its sentence, and on to the next one or the sentence's end.
        for (place, amount) in found.enumerated() {
            let from = place > 0 ? found[place - 1].place.upperBound : 0, to = place + 1 < found.count ? found[place + 1].place.lowerBound : characters.count
            var before = string(from, amount.place.lowerBound), after = string(amount.place.upperBound, to)
            for stop in [". ", "? ", "; "] {
                if let last = before.range(of: stop, options: .backwards) { before = String(before[last.upperBound...]) }
                if let first = after.range(of: stop) { after = String(after[..<first.lowerBound]) }
            }
            found[place].before = before.lowercased()
            found[place].after = after.lowercased()
        }
        return found
    }

    private static func partOfHour(_ word: String, _ rest: String) -> (Double, Int)? {
        if word == "half", rest.hasPrefix(" an hour") { return (0.5, 8) }
        if word == "quarter", rest.hasPrefix(" of an hour") { return (0.25, 11) }
        if word == "an", rest.hasPrefix(" hour"), !rest.hasPrefix(" hour and a") { return (1, 5) }
        return nil
    }

    /// 1,200 and 334 000 and 2½ as numbers.
    private static func number(_ written: String) -> Double? {
        var plain = written.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        var extra = 0.0
        for (sign, size) in [("½", 0.5), ("¼", 0.25), ("¾", 0.75)] where plain.hasSuffix(sign) { extra = size; plain.removeLast() }
        guard !plain.isEmpty else { return extra > 0 ? extra : nil }
        return Double(plain).map { $0 + extra }
    }

    private static func powerOfTen(_ text: [Character], _ start: Int) -> (Int, Int)? {
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-"]
        let rest = String(text[start..<min(start + 14, text.count)])
        guard let range = rest.range(of: #"^ ?[×x*] ?10(?:\^ ?[({]? ?-? ?\d{1,2} ?[)}]?|[⁰¹²³⁴⁵⁶⁷⁸⁹⁻]+)"#, options: .regularExpression) else { return nil }
        let written = rest[range]
        guard let ten = written.range(of: "10") else { return nil }
        let digits = String(written[ten.upperBound...].compactMap { raised[$0] ?? ("-0123456789".contains($0) ? $0 : nil) })
        return Int(digits).map { ($0, start + rest.distance(from: rest.startIndex, to: range.upperBound)) }
    }

    /// 3 x 10^8 with a times sign and a raised 8.
    private static func neat(_ written: String) -> String {
        guard written.contains("10"), written.contains("x") || written.contains("^") || written.contains("*") else { return written.replacingOccurrences(of: ",", with: "") }
        let raised: [Character: Character] = ["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "-": "⁻"]
        var text = written.replacingOccurrences(of: #" ?[x*] ?10"#, with: " × 10", options: .regularExpression)
        if let hat = text.firstIndex(of: "^") { text = text[..<hat] + String(text[hat...].compactMap { raised[$0] }) }
        return text
    }

    /// What kind of thing a unit measures.
    static func kind(of measure: Measure) -> String {
        if measure.parts.contains(where: { $0.symbol == "N" || $0.symbol == "kN" }), measure.base == Measure("J").base { return "moment" }
        if measure.parts.contains(where: { $0.symbol == "p" || $0.symbol == "£" }) { return measure.parts.count == 1 ? "money" : "price" }
        let kinds: [(String, [String: Int])] = [
            ("mass", ["kg": 1]), ("length", ["m": 1]), ("time", ["s": 1]), ("area", ["m": 2]), ("volume", ["m": 3]), ("speed", ["m": 1, "s": -1]), ("acceleration", ["m": 1, "s": -2]),
            ("force", ["kg": 1, "m": 1, "s": -2]), ("energy", ["kg": 1, "m": 2, "s": -2]), ("power", ["kg": 1, "m": 2, "s": -3]), ("pressure", ["kg": 1, "m": -1, "s": -2]),
            ("current", ["A": 1]), ("voltage", ["kg": 1, "m": 2, "s": -3, "A": -1]), ("resistance", ["kg": 1, "m": 2, "s": -3, "A": -2]), ("charge", ["A": 1, "s": 1]),
            ("frequency", ["s": -1]), ("density", ["kg": 1, "m": -3]), ("momentum", ["kg": 1, "m": 1, "s": -1]), ("stiffness", ["kg": 1, "s": -2]),
            ("heat capacity", ["m": 2, "s": -2, "K": -1]), ("latent heat", ["m": 2, "s": -2]), ("temperature", ["K": 1]), ("moles", ["mol": 1]), ("molarity", ["mol": 1, "m": -3]),
            ("molar mass", ["kg": 1, "mol": -1]), ("molar volume", ["m": 3, "mol": -1]), ("per mole", ["mol": -1]), ("field", ["kg": 1, "s": -2, "A": -1]),
            ("energy per mole", ["kg": 1, "m": 2, "s": -2, "mol": -1]),
        ]
        let base = measure.base
        if base == ["mile": 1] { return "length" }
        if base == ["mile": 1, "s": -1] { return "speed" }
        if base == ["year": 1] || base == ["month": 1] { return "time" }
        return kinds.first { $0.1 == base }?.0 ?? "other"
    }

    // MARK: What's asked

    /// The words that say what's wanted. Nil if nothing is, or more than one thing is.
    private static func ask(in text: String) -> String? {
        let small = text.lowercased()
        // Questions that want something other than an amount.
        guard !has(#"\bshow that\b|\bprove\b|\bexplain\b|\bdescribe\b|\bsuggest\b|\bdraw\b|\bsketch\b|\bplot\b|\bcompare\b|\bwhich (?:of|one|graph|car|material|object)\b|\bestimate the number\b|\bcomplete the\b|\btick\b|\bgraph\b|\b(?:and|hence|then) (?:identify|name|suggest|deduce|comment|decide)\b(?! (?:the |its |their )?units?\b)"#, small) else { return nil }
        guard let regex = Patterns.expression(pattern: #"\b(?:calculate|work out|find|determine|compute|what is|what's|what was|what will be|what would be|what are|what (?=mass|volume|force|current|distance|speed|energy|power|charge|resistance|percentage|fraction|temperature|voltage|potential|height|time|weight|pressure|amount|number)|how (?=long|far|fast|high|deep|heavy|big|much|many|quickly))\s*"#) else { return nil }
        var asks: [String] = []
        let found = regex.matches(in: small, range: NSRange(small.startIndex..., in: small))
        for (place, match) in found.enumerated() {
            // ("Work out how long", "Calculate what mass": one ask, in two words.)
            if place + 1 < found.count, found[place + 1].range.location == match.range.location + match.range.length { continue }
            guard let range = Range(match.range, in: small) else { continue }
            var rest = String(small[range.upperBound...])
            // ("Use this to find …" and "to work out" are the same ask said twice.)
            let end = rest.range(of: #"[.?!](?=\s|$)"#, options: .regularExpression)?.lowerBound ?? rest.endIndex
            rest = String(rest[..<end]).trimmingCharacters(in: .whitespaces)
            if small[range].hasPrefix("how") || small[range].hasPrefix("what") && !small[range].contains("is") && !small[range].contains("'s") && !small[range].contains("was") && !small[range].contains("be") && !small[range].contains("are") { rest = (small[range].hasPrefix("how") ? "how " : "") + rest }
            // ("How long, in minutes, does it take": the unit's read apart.)
            asks.append(rest.replacingOccurrences(of: #",? \(?in [a-z/°²³]+\)?,"#, with: "", options: .regularExpression))
        }
        guard asks.count == 1 else { return nil }
        return asks[0]
    }

    /// The kind of thing asked for, and the words in front of it that say which.
    var target: (name: String, which: String)? {
        var words = ask
        // "What time does it arrive?" wants a time of day.
        if Self.has(#"^(?:the )?time (?:of (?:day|arrival)|(?:does|did|will|would|should|must|do|is|was|can) (?!it take|be taken|taken|needed|required|it (?:will|would|did) take))"#, words), !Self.has(#"\btakes?\b|\btaken\b"#, words) { return nil }
        let hows: [(String, String)] = [
            (#"^how long (?:does|did|will|would|is|was|do|for|until|must|should|can)\b.*|^how long (?:it|the|he|she|they|this)\b.*\b(?:takes?|took|taken|travels?|lasts?|spends?|needs?)\b.*"#, "time"), (#"^how much time\b.*"#, "time"), (#"^how far\b.*"#, "distance"), (#"^how fast\b.*"#, "speed"), (#"^how high\b.*"#, "height"), (#"^how deep\b.*"#, "depth"),
            (#"^how much (?:kinetic energy)\b.*"#, "kinetic energy"), (#"^how much (?:gravitational )?potential energy\b.*"#, "gravitational potential energy"), (#"^how much (?:\w+ ){0,2}energy\b.*"#, "energy"), (#"^how much work\b.*"#, "work done"),
            (#"^how much (?:electric(?:al)? )?charge\b.*"#, "charge"), (#"^how much (?:does|did|will|would) (?:it|this|that) cost\b.*"#, "cost"), (#"^how much (?:mass|does \w+ weigh)\b.*"#, "mass"), (#"^how many moles\b.*"#, "moles"),
            (#"^how much (?:of \w+ |\w+ |of the \w+ )?(?:is|will be|would be|remains|was) (?:left|remaining|still)\b.*|^how much (?:\w+ )?(?:remains|will remain)\b.*|^how many (?:\w+ ){0,3}(?:(?:are|will be|would be) (?:left|still|remaining)|remain|will remain)\b.*"#, "amount left"),
            (#"^how many (?:seconds|minutes|hours|days|weeks|years)\b.*"#, "time"),
            (#"^how many (?:kilo|centi|milli)?met(?:re|er)s\b.*|^how many (?:km|miles|cm|m)\b.*"#, "distance"), (#"^how many (?:kilo|milli)?grams\b.*|^how many (?:kg|g|tonnes)\b.*"#, "mass"), (#"^how many (?:(?:milli|centi)?lit(?:re|er)s|ml|cm³|m³|cubic (?:centi)?met(?:re|er)s)\b.*"#, "volume"), (#"^how many (?:kilo|mega)?joules\b.*|^how many (?:kwh|kilowatt[- ]?hours)\b.*"#, "energy"),
            (#"^how much \w+ (?:is|would|will)\b.*"#, "amount"),
            (#"^how many half[- ]?li(?:ves|fes)\b.*|^(?:the )?number of half[- ]?lives\b.*"#, "half-lives"),
            (#"^(?:the )?(?:fraction|proportion|percentage)\b.*\b(?<!un)decayed\b.*"#, "fraction decayed"),
            (#"^(?:how much|the mass|mass|the amount|amount|the number|number|how many)\b.*\b(?:(?<!un)decayed\b(?! nuclei)|has formed|is formed|have formed|has been (?:made|formed|produced)).*"#, "amount decayed"),
            (#"^how many (?:atoms|molecules|particles|ions|electrons|formula units)\b.*"#, "particles"),
        ]
        for (pattern, name) in hows where Self.has(pattern, words) { return (name, Self.has(#"\b(?:average|total|final|useful|wasted)\b"#, words) ? "total" : "") }
        words = words.replacingOccurrences(of: #"^(?:the|its|his|her|their|a|an|this) "#, with: "", options: .regularExpression)
        // "Asha's average speed", "the dog's kinetic energy": whose it is.
        words = words.replacingOccurrences(of: #"^(?:[a-z-]+ ){0,2}[a-z-]+(?:'s|s') (?:own )?"#, with: "", options: .regularExpression)
        // "The increase in its kinetic energy", "the size of the car's momentum".
        words = words.replacingOccurrences(of: #"^((?:[a-z]+ )?(?:gain|increase|change|loss|decrease|size|magnitude|value|amount) (?:in|of)) (?:the |its |his |her |their )?(?:[a-z-]+(?:'s|s') )?"#, with: "$1 ", options: .regularExpression)
        // Longest names first, as "kinetic energy" is not just an energy.
        let names: [(String, String)] = [
            ("kinetic energy(?: store)?", "kinetic energy"), ("ke", "kinetic energy"), ("gravitational potential energy(?: store)?|gpe|potential energy|gravitational energy", "gravitational potential energy"),
            ("elastic potential energy|elastic energy|energy stored (?:in|by) the spring", "elastic potential energy"), ("work done|work", "work done"),
            ("(?:thermal|heat|electrical|useful|chemical|light|internal|total)? ?energy(?: transferred| transfer| supplied| needed| required| used| stored| released| output| input)?|heat(?: energy)? (?:needed|required|supplied|transferred)", "energy"),
            ("power(?: output| input| rating| dissipated| developed| used| transferred)?", "power"), ("(?:resultant |driving |braking |average |unbalanced |net |upward )?force", "force"), ("weight", "weight"), ("mass", "mass"),
            ("acceleration (?:due to gravity|of free fall)|gravitational field strength", "field strength"), ("acceleration", "acceleration"), ("deceleration", "deceleration"),
            ("(?:wave ?)?speed|(?:wave )?velocity", "speed"), ("wavelength", "wavelength"), ("(?:total )?(?:stopping|braking|thinking) distance", "stopping distance"), ("distance(?: travelled| moved| covered| fallen)?|displacement", "distance"), ("height", "height"), ("depth", "depth"), ("extension|compression", "extension"),
            ("half[- ]?life", "half-life"), ("time period|period(?: of (?:the )?(?:wave|oscillation|pendulum))?", "period"), ("time(?: taken| needed)?", "time"),
            ("current", "current"), ("potential difference|p\\.?d\\.?|voltage", "voltage"), ("resistance", "resistance"), ("charge(?: flow| that flows| transferred)?", "charge"),
            ("density", "density"), ("volume", "volume"), ("(?:contact |surface |cross-sectional )?area", "area"), ("pressure", "pressure"), ("moment|turning effect|torque", "moment"), ("frequency", "frequency"), ("momentum", "momentum"),
            ("spring constant", "spring constant"), ("specific heat capacity", "specific heat capacity"), ("specific latent heat(?: of (?:fusion|vaporisation))?", "specific latent heat"),
            ("temperature (?:change|rise|increase|drop|decrease|difference)|(?:change|rise|increase|drop|decrease|difference) in temperature", "temperature change"), ("temperature", "temperature"), ("efficiency", "efficiency"), ("magnification", "magnification"), ("cost", "cost"),
            ("(?:activity|count[- ]rate)", "activity"), ("(?:fraction|proportion|percentage)(?= of the (?:sample|isotope|original|source|nuclei|atoms|radioactive|substance|initial|activity|mass)\\b| (?:remains|will remain|is left|will be left|would remain|is still)\\b)", "fraction left"),
            ("(?:real |actual |true |image )?(?:size|length|width|diameter)", "size"), ("(?:amount|number) of moles|moles|amount,? in moles", "moles"), ("concentration", "concentration"), ("(?:mean |average |initial )?rate(?: of (?:the )?reaction)?", "rate"),
            ("number of (?:atoms|molecules|particles|ions|electrons|formula units)", "particles"),
        ]
        let which = #"((?:(?:average|mean|constant|uniform|steady|electrical|magnitude of the|size of the|value of the|amount of|gain in|gain of|increase in|change in|loss of|loss in|decrease in|total|final|initial|new|minimum|maximum|useful|wasted|resultant|actual|input|output|primary|secondary|overall|combined|approximate|car's|mean|estimated|recoil) )*)"#
        for (pattern, name) in names {
            guard let found = Self.matches("^\(which)(?:\(pattern))(?![a-z])(.*)$", words).first else { continue }
            // Two things asked for at once.
            if Self.has(#"^ (?:and|or) (?:the |its )?(?:[a-z]+ ){0,2}(?:energy|power|force|weight|mass|acceleration|speed|velocity|distance|time|current|resistance|charge|density|volume|area|pressure|frequency|momentum|wavelength)\b"#, found[found.count - 1]) { return nil }
            return (name, found[1].trimmingCharacters(in: .whitespaces))
        }
        return nil
    }
}
