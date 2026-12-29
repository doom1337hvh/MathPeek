import Foundation

/// The ways a bare sum is typed on a calculator or set on a page, put into the one way the parser reads: 2,400 and 2½,
/// 3.2e5, ³√27, 7!/(3!4!), ⁸C₃, log₂8. Each is looked for by a character it can't do without, so a line with none of
/// them goes straight through, and putting a line through twice changes nothing more.
enum SumText {
    /// Put where a sum could be read two ways that come to different numbers. The parser can't read it, so nothing is shown.
    static let unclear = "\u{E000}"

    static func plain(_ input: String) -> String {
        var text = input
        if text.contains(",") { text = withoutCommas(text) }
        if text.contains(where: { vulgar[$0] != nil }) { text = withFractions(text) }
        if text.contains(where: { "eE".contains($0) }) { text = withPowersOfTen(text) }
        if text.contains("√") || text.contains("cbrt") { text = withRoots(text) }
        if text.contains("!") { text = withFactorials(text) }
        if text.contains(where: { "CP".contains($0) }) || text.contains("choose") { text = withChoices(text) }
        if text.contains("log") { text = withLogs(text) }
        if text.contains("illion") || text.contains("housand") { text = withBigWords(text) }
        // tan⁻¹ 3/4 is the angle whose tan is three quarters: a fraction written close up is one number.
        if text.contains("/"), text.contains(where: { "scta".contains($0) }) {
            text = text.replacingOccurrences(of: #"((?:sin|cos|tan)(?:⁻¹|\^-1|\^\([-−]1\))|arc(?:sin|cos|tan)) ?(\d+/\d+)(?![\d.(/^]|√|π)"#, with: "$1($2)", options: .regularExpression)
        }
        if text.contains("·") {
            let characters = Array(text)
            text = String(withDots(characters))
            if closeDots(characters) == .unclear { text += unclear }
        }
        // "100% − 20% of 50" may be 80% of 50, or 20% of 50 taken from something.
        if text.contains("%"), text.range(of: #"\d\s?%\s*[+\-−–]\s*\d+(?:\.\d+)?\s?%\s*of\b"#, options: .regularExpression) != nil { text += unclear }
        return text
    }

    // MARK: Thousands

    /// 2,400 is one number. "(10,100)" by itself is a point, so its comma stays.
    static func withoutCommas(_ text: String) -> String {
        guard let regex = Patterns.expression(pattern: #"(?<![\d.,])[1-9]\d{0,2}(?:,\d{3})+(?![\d,])"#) else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            let before = result[..<range.lowerBound].last(where: { $0 != " " }), after = result[range.upperBound...].first(where: { $0 != " " })
            if before == "(", after == ")" { continue }
            result.replaceSubrange(range, with: result[range].replacingOccurrences(of: ",", with: ""))
        }
        return result
    }

    /// The same for a question in words. In a question about a list, 120,150 may be two of its numbers.
    static func withoutCommasInWords(_ text: String) -> String {
        guard text.contains(",") else { return text }
        let isAboutAList = text.range(of: #"\b(?:mean|median|modes?|modal|range|average|numbers|data|list|HCF|LCM|highest common|lowest common|order|smallest|largest|sequence|terms?|points?|coordinates?|vectors?)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        return isAboutAList ? text : withoutCommas(text)
    }

    /// 1.5 million is 1500000.
    static func withBigWords(_ text: String) -> String {
        guard let regex = Patterns.expression(pattern: #"(?<![\d.,/])(\d{1,4})(?:\.(\d{1,3}))? ?(thousand|million|billion|trillion)\b"#, options: .caseInsensitive) else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let whole = Range(match.range, in: text), let front = Range(match.range(at: 1), in: text), let word = Range(match.range(at: 3), in: text),
                  let places = ["thousand": 3, "million": 6, "billion": 9, "trillion": 12][text[word].lowercased()] else { continue }
            let after = Range(match.range(at: 2), in: text).map { String(text[$0]) } ?? ""
            result.replaceSubrange(whole, with: text[front] + after + String(repeating: "0", count: places - after.count))
        }
        return result
    }

    // MARK: Fractions that are one character

    static var vulgar: [Character: String] { Parser.vulgar }

    /// 2½ is two and a half, (2+1/2), where 2(1/2) would be twice a half. ½ by itself is (1/2).
    static func withFractions(_ input: String) -> String {
        var result: [Character] = []
        for character in input {
            guard let fraction = vulgar[character] else { result.append(character); continue }
            // The whole number in front, with a space or without.
            var end = result.count
            if end > 0, result[end - 1] == " ", end > 1, isDigit(result[end - 2]) { end -= 1 }
            var start = end
            while start > 0, isDigit(result[start - 1]) { start -= 1 }
            if start < end, start == 0 || result[start - 1] != "." {
                let whole = String(result[start..<end])
                result.removeSubrange(start...)
                result += Array("(" + whole + "+" + fraction + ")")
            } else {
                result += Array("(" + fraction + ")")
            }
        }
        return String(result)
    }

    private static func isDigit(_ character: Character) -> Bool { character.isASCII && character.isNumber }

    // MARK: Powers of ten

    /// Where a line has numbers in a calculator's standard form, 3.2e5 and 1.6E-19. None where e has other work to do on
    /// the line: 2e³ + 5 is about the number e if there's an ln, a letter to work with or another power of e.
    static func powersOfTen(in text: String) -> [(whole: Range<String.Index>, front: Range<String.Index>, power: Range<String.Index>)] {
        guard text.contains(where: { "eE".contains($0) }), text.contains(where: isDigit),
              let regex = Patterns.expression(pattern: #"(?<![A-Za-z\d.,π)])(\d+(?:\.\d+)?)[eE]([+\-−–]?\d{1,3})(?![\d.A-Za-zπ(^²³])"#) else { return [] }
        let all = NSRange(text.startIndex..., in: text), matches = regex.matches(in: text, range: all)
        guard !matches.isEmpty else { return [] }
        let rest = regex.stringByReplacingMatches(in: text, range: all, withTemplate: "0")
        // (Letters by themselves are unknowns; an x with room round it is a times sign.)
        if rest.replacingOccurrences(of: #"(?<=[\d) ])[xX](?=[ \d(])"#, with: " ", options: .regularExpression)
            .range(of: #"(?<![A-Za-z])[A-Za-z](?![A-Za-z])|\b(?:ln|solve|simplify|expand|factorise|differentiate|integrate|gradient)\b|\d[a-z](?![a-z])|[∫∑]"#, options: [.regularExpression, .caseInsensitive]) != nil { return [] }
        let found: [(whole: Range<String.Index>, front: Range<String.Index>, power: Range<String.Index>)] = matches.compactMap { match in
            guard let whole = Range(match.range, in: text), let front = Range(match.range(at: 1), in: text), let power = Range(match.range(at: 2), in: text) else { return nil }
            return (whole, front, power)
        }
        // "4e+3=15" set with no spaces is 4 lots of e and 3: with a sign after the e and something on both sides of an =, they
        // are powers of ten only if that makes the two sides equal.
        if text.contains("="), found.contains(where: { text[$0.whole].contains("e") && text[$0.power].first?.isNumber == false && !text[$0.front].contains(".") }) {
            var written = text
            for one in found.reversed() {
                let power = text[one.power].replacingOccurrences(of: "+", with: "").replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")
                written.replaceSubrange(one.whole, with: "(\(text[one.front])*10^(\(power)))")
            }
            let sides = written.split(separator: "=", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "?" }
            if sides.count == 2, let left = Parser.expression(sides[0])?.evaluate(), let right = Parser.expression(sides[1])?.evaluate(), abs(left - right) > 0.01 * max(abs(left), abs(right)) { return [] }
        }
        return found
    }

    private static func withPowersOfTen(_ text: String) -> String {
        // (One side of "5(2e−1) = 3(e+3)": the whole line has said e is a letter.)
        guard !MathSettings.eIsLetter else { return text }
        var result = text
        for found in powersOfTen(in: text).reversed() {
            let power = text[found.power].replacingOccurrences(of: "+", with: "").replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")
            result.replaceSubrange(found.whole, with: "(\(text[found.front])*10^(\(power)))")
        }
        return result
    }

    // MARK: Roots

    /// ³√27 is a cube root: the raised 3 belongs to the root sign when nothing in front of it could be to that power.
    /// 2³√27 may be 2³ × √27 or 2 × ∛27.
    private static func withRoots(_ input: String) -> String {
        var text = input.replacingOccurrences(of: #"\bcbrt\s*(?=\()"#, with: "∛", options: .regularExpression)
        guard text.contains(where: { "³⁴⁵⁶⁷⁸⁹".contains($0) }) else { return text }
        text = text.replacingOccurrences(of: #"\d[³⁴⁵⁶⁷⁸⁹]√"#, with: unclear, options: .regularExpression)
        for (raised, root) in [("³", "∛"), ("⁴", "∜"), ("⁵", "\u{E005}"), ("⁶", "\u{E006}"), ("⁷", "\u{E007}"), ("⁸", "\u{E008}"), ("⁹", "\u{E009}")] where text.contains(raised) {
            text = text.replacingOccurrences(of: #"(?<![\w)²³⁴⁵⁶⁷⁸⁹⁰¹⁻π∫₀₁₂₃₄₅₆₇₈₉])"# + raised + #" ?√"#, with: root, options: .regularExpression)
        }
        return text
    }

    /// The root a character stands for where it has no sign of its own.
    static func root(_ character: Character) -> Int? {
        guard let value = character.unicodeScalars.first?.value, (0xE005...0xE009).contains(value) else { return nil }
        return Int(value - 0xE000)
    }

    // MARK: Groups of three

    /// Numbers with a gap between every three digits, beside a ÷ or a slash, put together: "80 000 000/20 000", "5 000 ÷ 250". The gaps
    /// are told from a mixed number's by a second group or a group that starts with a nought. "1 250/500" could be either, and is left unread.
    static func groupedInDivision(_ input: String) -> String {
        guard input.range(of: #"\d \d{3}(?!\d)"#, options: .regularExpression) != nil else { return input }
        var text = input
        func join(_ pattern: String) {
            guard let regex = Patterns.expression(pattern: pattern) else { return }
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let number = Range(match.range(at: 1), in: text) else { continue }
                text.replaceSubrange(number, with: text[number].filter { $0 != " " })
            }
        }
        join(#"(?<![\d.,/^])(?<![\d.] )(\d{1,3}(?: \d{3}){2,}|\d{1,3} 0\d{2})(?= ?[/÷])"#)
        join(#"(?:÷ ?|\d{4} ?/ ?)(\d{1,3}(?: \d{3})+)(?![\d/]|\.\d*\.)"#)
        return text.replacingOccurrences(of: #"(?<![\d.,/^])(?<![\d.] )(\d{1,3}) ([1-9]\d{2}) ?/(?= ?\d{3})"#, with: "$1" + unclear + " $2/", options: .regularExpression)
    }

    // MARK: Factorials and choosing

    /// 3!4! is 3! × 4!, and under a division it's all of it that's divided by: 7!/3!4! is 7!/(3! × 4!).
    private static func withFactorials(_ input: String) -> String {
        var text = input.replacingOccurrences(of: #"([/÷])\s*(\d{1,3}!(?:\s?\d{1,3}!)+)"#, with: "$1($2)", options: .regularExpression)
            .replacingOccurrences(of: #"(\d!)\s?(?=\d{1,3}!)"#, with: "$1*", options: .regularExpression)
        // 200!/198! is 200 × 199: neither is a number that can be written down.
        if let regex = Patterns.expression(pattern: #"(?<![\d.])(\d{3})!\s?[/÷]\s?(\d{3})!"#) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let a = Range(match.range(at: 1), in: text).flatMap({ Int(text[$0]) }), let b = Range(match.range(at: 2), in: text).flatMap({ Int(text[$0]) }),
                      a > b, a - b <= 6 else { continue }
                text.replaceSubrange(whole, with: "(" + stride(from: a, to: b, by: -1).map(String.init).joined(separator: "*") + ")")
            }
        }
        return text
    }

    /// ⁸C₃, 8C3, C(8,3), nCr(8,3), (8 choose 3), ⁸P₃: how many ways there are to choose or arrange, as what it's worked out from.
    private static let choices = #"(?<![A-Za-z\d.])(?:([⁰¹²³⁴⁵⁶⁷⁸⁹]{1,3}|\d{1,3}) ?(?:([CP])|n([CP])r) ?([₀₁₂₃₄₅₆₇₈₉]{1,3}|\d{1,3})|(?:([CP])|n([CP])r) ?\( ?(\d{1,3}) ?, ?(\d{1,3}) ?\)|\( ?(\d{1,3}) choose (\d{1,3}) ?\)|(\d{1,3}) choose (\d{1,3}))(?![A-Za-z\d.])"#

    struct Choice {
        var range: Range<String.Index>
        var n: Int, r: Int
        var isOrdered: Bool
    }

    static func choices(in text: String) -> [Choice] {
        guard text.contains(where: { "CP".contains($0) }) || text.contains("choose"), let regex = Patterns.expression(pattern: choices) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            func piece(_ places: Int...) -> String? { places.lazy.compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }.first }
            guard let whole = Range(match.range, in: text), let n = piece(1, 7, 9, 11).flatMap(whole(_:)), let r = piece(4, 8, 10, 12).flatMap(whole(_:)), r <= n, n <= 170 else { return nil }
            return Choice(range: whole, n: n, r: r, isOrdered: piece(2, 3, 5, 6) == "P")
        }
    }

    /// A line that's a sum with one of those in it, or with "million", and nothing else.
    static func sumWithWords(_ line: String) -> (text: String, range: Range<Int>)? {
        let hasBigWord = line.contains("illion") || line.contains("housand")
        guard hasBigWord || !choices(in: line).isEmpty else { return nil }
        let text = line.replacingOccurrences(of: #"^\s*(?:Q?\d{1,2}[.)]|\(?[a-h]\)|\((?:i{1,3}|iv|v)\))\s+|\s*[\[(]\d{1,2}(?: marks?)?[\])]\s*$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        var rest = hasBigWord ? withBigWords(text).replacingOccurrences(of: "£", with: "") : text
        for choice in choices(in: rest).reversed() { rest.replaceSubrange(choice.range, with: "1") }
        guard rest.range(of: #"^[\d\s.+\-−–×÷*/^()=?²³⁴⁵⁶⁷⁸⁹⁰¹%]+$"#, options: .regularExpression) != nil else { return nil }
        return (text, 0..<line.count)
    }

    /// 10, ¹⁰ and ₁₀.
    private static func whole(_ digits: String) -> Int? {
        Int(String(digits.map { digit in
            "⁰¹²³⁴⁵⁶⁷⁸⁹".firstIndex(of: digit).map { Character(String("⁰¹²³⁴⁵⁶⁷⁸⁹".distance(from: "⁰¹²³⁴⁵⁶⁷⁸⁹".startIndex, to: $0))) }
                ?? "₀₁₂₃₄₅₆₇₈₉".firstIndex(of: digit).map { Character(String("₀₁₂₃₄₅₆₇₈₉".distance(from: "₀₁₂₃₄₅₆₇₈₉".startIndex, to: $0))) } ?? digit
        }))
    }

    private static func withChoices(_ text: String) -> String {
        var result = text
        for choice in choices(in: text).reversed() {
            // (Choosing 8 from 10 is leaving 2, with shorter products.)
            let count = choice.isOrdered ? choice.r : min(choice.r, choice.n - choice.r)
            func product(_ from: Int, _ count: Int) -> String { count == 0 ? "1" : (0..<count).map { String(from - $0) }.joined(separator: "*") }
            let top = product(choice.n, count), bottom = product(count, count)
            result.replaceSubrange(choice.range, with: choice.isOrdered || count < 2 ? "(\(top))" : "((\(top))/(\(bottom)))")
        }
        return result
    }

    // MARK: Logs

    /// log₂8, log₂ 8, log_2 8, log2(8) and log10 1000: the base, then what the log is of in brackets.
    private static func withLogs(_ input: String) -> String {
        guard input.range(of: #"log[ _]?[₀-₉\d]"#, options: .regularExpression) != nil else { return input }
        var text = input
        let of = #"(\d+(?:\.\d+)?(?:[a-z](?:\^\d|[²³])?){0,3}(?:\^\(?-?\d+\)?|[²³⁴⁵⁶⁷⁸⁹⁻]+)?)(?![\w.√π(/^]|\s?/\s?\d)"#
        // A small base of its own.
        if text.contains(where: { "₀₁₂₃₄₅₆₇₈₉".contains($0) }), let regex = Patterns.expression(pattern: #"log ?([₀₁₂₃₄₅₆₇₈₉]+) ?(?:"# + of + ")?") {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let base = Range(match.range(at: 1), in: text).flatMap({ SumText.whole(String(text[$0])) }), base > 1 else { continue }
                let inside = Range(match.range(at: 2), in: text).map { "(\(text[$0]))" }
                text.replaceSubrange(whole, with: "log_\(base)" + (inside ?? " "))
            }
        }
        // log_2 8, and log2 8 and log10(100) as they're typed.
        text = text.replacingOccurrences(of: #"log_(\d{1,2}) "# + of, with: "log_$1($2)", options: .regularExpression)
        text = text.replacingOccurrences(of: #"log(2|10) "# + of, with: "log_$1($2)", options: .regularExpression)
        text = text.replacingOccurrences(of: #"log(\d{1,2})(?=\()"#, with: "log_$1", options: .regularExpression)
        // log28 is log₂ 8 with its base read full size, or log 28: only one that works out by itself is the first, so neither is shown.
        if let regex = Patterns.expression(pattern: #"log([2-9])(\d{1,4})(?![\d.(])"#) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let base = Range(match.range(at: 1), in: text).flatMap({ Int(text[$0]) }), let of = Range(match.range(at: 2), in: text).flatMap({ Int(text[$0]) }), of > 1 else { continue }
                var left = of
                while left % base == 0 { left /= base }
                if left == 1 { text.replaceSubrange(whole, with: unclear) }
            }
        }
        return text
    }

    // MARK: Dots

    /// A dot with room round it is a times sign, "2.5 · 4". One hard up between digits is a point where the line shows it
    /// must be ("3·6 × 0·4", "5·04"), and a times sign where it can't be ("2·3·4").
    static func withDots(_ characters: [Character]) -> [Character] {
        guard characters.contains(where: { "·•∙⋅".contains($0) }) else { return characters }
        var result = characters
        let count = characters.count
        func isDot(_ index: Int) -> Bool { "·•∙⋅".contains(characters[index]) }
        func near(_ index: Int, _ step: Int) -> Character? {
            var i = index + step
            while i >= 0, i < count, characters[i] == " " { i += step }
            return i >= 0 && i < count ? characters[i] : nil
        }
        for index in 0..<count where isDot(index) {
            guard index > 0, index + 1 < count, characters[index - 1] == " ", characters[index + 1] == " " else { continue }
            guard let left = near(index, -1), let right = near(index, 1) else { continue }
            if left.isNumber || left.isLetter || ")]%°!".contains(left), right.isNumber || right.isLetter || "([√∛π-−".contains(right) { result[index] = "×" }
        }
        if closeDots(characters) == .points { for index in 0..<count where isCloseDot(characters, index) { result[index] = "." } }
        return result
    }

    enum CloseDots { case points, times, unclear }

    private static func isCloseDot(_ characters: [Character], _ index: Int) -> Bool {
        "·•∙⋅".contains(characters[index]) && index > 0 && index + 1 < characters.count && isDigit(characters[index - 1]) && isDigit(characters[index + 1])
    }

    /// What the dots hard up between digits are, or nil where there are none.
    private static func closeDots(_ characters: [Character]) -> CloseDots? {
        let count = characters.count
        let hardUp = (0..<count).filter { isCloseDot(characters, $0) }
        guard !hardUp.isEmpty else { return nil }
        /// The digits either side of a dot, and what's just past them.
        func number(_ index: Int) -> (front: String, back: String, isJoined: Bool, isBracketed: Bool) {
            var start = index, end = index + 1
            while start > 0, isDigit(characters[start - 1]) { start -= 1 }
            while end < count, isDigit(characters[end]) { end += 1 }
            let joins = { (i: Int) in i >= 0 && i < count && (".·•∙⋅^²³⁴⁵⁶⁷⁸⁹".contains(characters[i])) }
            return (String(characters[start..<index]), String(characters[(index + 1)..<end]), joins(start - 1) || (end < count && ".·•∙⋅".contains(characters[end])),
                    start > 0 && end < count && characters[start - 1] == "(" && characters[end] == ")")
        }
        let numbers = hardUp.map(number)
        guard !numbers.contains(where: \.isJoined) else { return .times }
        // ("7 ÷ 5.65 + 11·6": its points are written as full stops, so the raised dot is times.)
        guard String(characters).range(of: #"\d\.\d"#, options: .regularExpression) == nil else { return .times }
        let isMoney = characters.contains(where: { "£$€".contains($0) })
        let isPointed = numbers.contains { $0.front == "0" || ($0.back.hasPrefix("0") && $0.back != "0") } || isMoney || characters.contains("×")
            || String(characters).range(of: #"\d x \d"#, options: .regularExpression) != nil
        if isPointed { return .points }
        // Beside ÷ either is written: "8·4 ÷ 2" is a point, set closer than the signs are. "(16·20)" is a product, since nobody brackets
        // a number by itself. "13·18−5÷13" could be both.
        guard characters.contains("÷") else { return .times }
        if numbers.allSatisfy(\.isBracketed) { return .times }
        let isRoomy = (0..<count).allSatisfy { !"÷+-−–(".contains(characters[$0]) || (characters[$0] != "(" && $0 > 0 && characters[$0 - 1] == " ") }
        return isRoomy ? .points : .unclear
    }
}
