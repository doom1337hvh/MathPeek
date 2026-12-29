import Foundation

/// How algebra is written on a line, where it says more than its signs do: "3a/4 ÷ 9a/8" is one fraction
/// divided by another, "12x²/4x" is a fraction with 4x under it, and the e of "Solve 5e = 20" is a letter.
enum AlgebraReading {
    /// A question's one part label, "(b)" or "(a) (ii)", taken out from between its first lines and what's asked. With two parts in view there are
    /// two questions, and the labels stay to show it.
    static func withoutLabel(_ text: String) -> String {
        let label = #"(?<=^|\s)\(?(?:[a-h]|i{1,3}|iv|v|vi)\)(?:\s*\((?:i{1,3}|iv|v|vi)\))?(?=\s+[A-Z])"#
        guard text.contains(")"), let regex = Patterns.expression(pattern: label), regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) == 1, let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(match.range, in: text) else { return text }
        return text.replacingCharacters(in: range, with: " ")
    }

    /// The question's number before maths that starts its sentence, "12 a = 3 × 10⁴ and b = …" or "5 2x + 3 = 11. Find …", taken off: a number that
    /// multiplies a letter is printed against it. Nil where it could be either: an equation on a line of its own, or numbers spaced from their letters
    /// further on.
    static func withoutNumber(_ text: String) -> String? {
        guard let first = text.range(of: #"^\s*\d{1,2} +(?=\(?\d*[a-z](?![a-z]))"#, options: .regularExpression) else { return text }
        let rest = String(text[first.upperBound...])
        if rest.first?.isNumber == true { return rest }
        let line = rest.prefix { $0 != "\n" }
        guard line.range(of: #"[a-zA-Z]{2,}"#, options: .regularExpression) != nil, rest.range(of: #"\d [a-z](?![a-z])"#, options: .regularExpression) == nil else { return nil }
        return rest
    }

    // MARK: What's divided by what

    /// The text with brackets put round what each ÷ divides by, and round the bottom of a fraction written on
    /// the line, where the letters show how far it goes.
    static func withFractionsKeptWhole(_ text: String) -> String {
        var text = withStrayNumbersMarked(text)
        if text.contains("÷") { text = withDivisorsWhole(text) }
        if text.contains("/") || text.contains("∕") { text = withBottomsWhole(text) }
        return text
    }

    /// "3x(x − 5) 11": nobody writes a number to multiply by after the bracket. It's the next question's number, or a power that was read as a digit,
    /// so what's meant isn't known. (After log₍₂₎ or the ends of an integral it's what the sign works on.)
    private static func withStrayNumbersMarked(_ text: String) -> String {
        guard text.contains(") "), let regex = Patterns.expression(pattern: #"\) +(?=\d)"#) else { return text }
        let characters = Array(text.utf16), open = UInt16(40), close = UInt16(41)
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            var depth = 0, index = match.range.location
            while index >= 0 {
                if characters[index] == close { depth += 1 } else if characters[index] == open { depth -= 1 }
                if depth == 0 { break }
                index -= 1
            }
            guard index >= 0, index == 0 || !["_", "^"].contains(String(utf16CodeUnits: [characters[index - 1]], count: 1)) else { continue }
            let inside = String(utf16CodeUnits: Array(characters[(index + 1)..<match.range.location]), count: match.range.location - index - 1)
            if inside.range(of: #"^[^,()]*[a-z][²³]? ?[+\-−–] ?\d|^[^,()]*\d ?[+\-−–] ?\d*[a-z]"#, options: .regularExpression) != nil { return text + SumText.unclear }
        }
        return text
    }

    /// Beside a ÷ a slash is a fraction's bar, and holds tighter: a/b ÷ c/d is (a/b) ÷ (c/d), and
    /// 6(x + 1) ÷ 2(x + 1) divides by the whole of 2(x + 1).
    private static func withDivisorsWhole(_ text: String) -> String {
        var characters = Array(text)
        var index = characters.count - 1
        // (From the end, so that a bracket put in moves nothing still to be looked at.)
        while index >= 0 {
            defer { index -= 1 }
            guard characters[index] == "÷", let end = endOfFactor(characters, from: index + 1) else { continue }
            var start = index + 1
            while start < characters.count, characters[start] == " " { start += 1 }
            guard start < end else { continue }
            let divisor = Array(characters[start..<end])
            // (A sum of numbers is read the way it always was: only a fraction, or something with a letter in it.)
            guard divisor.contains("/") || divisor.contains("∕") || divisor.contains(where: { $0.isLetter }), !isOneBracket(divisor), divisor.count > 1 else { continue }
            characters.replaceSubrange(start..<end, with: ["("] + divisor + [")"])
        }
        return String(characters)
    }

    /// Where the thing multiplied or divided by that starts at `from` ends: 2x, 9a/8, (x − 4)/(2x + 6), 3(x + 1)². Nil if a word or an
    /// open bracket is in the way.
    private static func endOfFactor(_ characters: [Character], from: Int) -> Int? {
        var index = from
        while index < characters.count, characters[index] == " " { index += 1 }
        if index < characters.count, "-−–".contains(characters[index]) { index += 1 }
        var end = index
        var isAfterSlash = false
        while index < characters.count {
            let character = characters[index]
            if character == " " {
                var next = index
                while next < characters.count, characters[next] == " " { next += 1 }
                guard next < characters.count else { break }
                // (Room round a slash, or before a bracket that's multiplied.)
                if isAfterSlash || characters[next] == "/" || characters[next] == "∕" || (characters[next] == "(" && end == index) { index = next; continue }
                break
            }
            if character.isLetter, character != "π" {
                var last = index
                while last < characters.count, characters[last].isLetter { last += 1 }
                // (What a sin or a log is of runs on after a space: left as it's always been read.)
                let word = String(characters[index..<last]).lowercased()
                if last - index > 3 || ["sin", "cos", "tan", "sec", "cot", "csc", "log", "ln"].contains(where: { word.hasPrefix($0) }) { return nil }
                index = last
            } else if character == "(" {
                var depth = 0, close = index
                while close < characters.count {
                    if characters[close] == "(" { depth += 1 }
                    if characters[close] == ")" { depth -= 1; if depth == 0 { break } }
                    close += 1
                }
                guard close < characters.count else { return nil }
                index = close + 1
            } else if character == "^" {
                index += 1
                if index < characters.count, "-−–".contains(characters[index]) { index += 1 }
            } else if character.isNumber || character == "." && index + 1 < characters.count && characters[index + 1].isNumber || "π√∛⁻/∕°".contains(character) {
                index += 1
            } else {
                break
            }
            isAfterSlash = "/∕".contains(character)
            end = index
        }
        return end
    }

    private static func isOneBracket(_ text: [Character]) -> Bool {
        guard text.first == "(", text.last == ")" else { return false }
        var depth = 0
        for (index, character) in text.enumerated() {
            if character == "(" { depth += 1 }
            if character == ")" { depth -= 1; if depth == 0 { return index == text.count - 1 } }
        }
        return false
    }

    private static let power = #"(?:\^\d+|\^\(\d+\)|[²³⁴⁵⁶⁷⁸⁹])?"#

    /// "20y⁶/4y²", with a letter on the top and nothing between: 4y² is the bottom. (1/2x and 4/3πr³ are a
    /// number's fraction times a letter, and stay as they are.)
    private static func withBottomsWhole(_ text: String) -> String {
        guard text.range(of: #"[a-zA-Z)²³⁴⁵⁶⁷⁸⁹\d][/∕](?:\d+(?:\.\d+)?)?[a-zA-Z]"#, options: .regularExpression) != nil else { return text }
        let top = #"((?<![A-Za-z\d.)^/∕])(?:\d+(?:\.\d+)?)?(?:[a-zA-Z]"# + power + #"){1,4}|\((?=[^()]*[a-zA-Z])[^()]*\)"# + power + ")"
        // (Not a unit, g/cm³, nor dy/dx.)
        let bottom = #"(\d+(?:\.\d+)?(?!sin|cos|tan|log|ln|pi)(?:[a-zA-Z]"# + power + #"){1,3}|(?!d[a-z]|cm|mm|km|kg|mg|ml|ms|hr|sin|cos|tan|log|ln|pi)(?:[a-z]"# + power + #"){2,3})(?![\w(^√²³⁴⁵⁶⁷⁸⁹/∕])"#
        return text.replacingOccurrences(of: top + "[/∕]" + bottom, with: "$1/($2)", options: .regularExpression)
    }

    // MARK: The letter e

    /// Whether an e in a question is one of its letters. Euler's number comes as e to a power with a letter in it, or with logs and
    /// calculus; "Solve 5e = 20", "Factorise e² − 9" and "Make e the subject" have e for an unknown.
    static func isEALetter(in input: String) -> Bool {
        guard input.contains("e"), input.range(of: #"(?<![A-Za-z])(?:[a-df-zA-Z]{0,2}e[a-zA-Z]{0,2})(?![A-Za-z])"#, options: .regularExpression) != nil else { return false }
        // (e^x, e^(2x + 1), e^-t, eˣ.)
        if input.range(of: #"e ?\^ ?(?:\([^()=]*[a-zA-Z]|[-−]?[\d.]*[a-zA-Z])|e[ˣⁿ⁻]|\b(?:ln|log|exp|dx|dy)\b|ln ?\(|∫|(?i:differentiat|derivative|integrat|exponential|natural)"#, options: .regularExpression) != nil { return false }
        let words = input.lowercased()
        let sides = input.split(separator: "=", omittingEmptySubsequences: false)
        let letters = Set(input.replacingOccurrences(of: #"[A-Za-z]{4,}|(?i)\b(?:the|for|and|of|if|is|by|to|as|in|sin|cos|tan)\b"#, with: " ", options: .regularExpression).filter { $0.isLetter && $0 != "π" })
        if words.range(of: #"\b(?:simplify|expand|factori[sz]e|multiply out|collect|subject|rearrange|in terms of)\b|\bvalues? of (?:[a-z] and )?e\b|\bfind (?:[a-z] and )?e\b|\bsimultaneous"#, options: .regularExpression) != nil { return true }
        // "Solve 5e + 2 > 17". (With an x in it too, "Solve 3x + e = 5", the e is the number.)
        if words.contains("solve") { return letters == ["e"] || sides.count > 2 }
        // An equation with nothing but e in it, unless it only says what e comes to: "e² = 7.389".
        guard sides.count == 2, letters == ["e"], sides.allSatisfy({ $0.contains(where: { $0.isNumber || $0.isLetter }) }),
              let left = Parser.expression(String(sides[0])), let right = Parser.expression(String(sides[1])), let l = left.evaluate(), let r = right.evaluate() else { return false }
        return abs(l - r) > 0.06 * max(1, abs(r))
    }
}
