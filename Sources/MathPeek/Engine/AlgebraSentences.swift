import Foundation

/// Takes the maths out of an algebra question's sentence, and leaves its words.
extension AlgebraWords.Question {
    init?(_ input: String) {
        guard let unnumbered = AlgebraReading.withoutNumber(input) else { return nil }
        var text = AlgebraReading.withoutLabel(unnumbered).replacingOccurrences(of: "\n", with: " ⏎ ")
        // ("Non-zero" is two words, and "x ≠ 0" says what x isn't.)
        text = text.replacingOccurrences(of: #"\b([A-Za-z]{3,})-([a-z]{4,})\b"#, with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: #"(?<![A-Za-z\d²³)])([a-z]) ?≠ ?(?=[−–-]?\d+(?:\.\d+)?(?:[\s.,;)]|$))"#, with: "$1 is not ", options: .regularExpression)
        for (from, to) in [("⩽", "≤"), ("⩾", "≥"), ("<=", "≤"), (">=", "≥"), ("–", "−"), ("—", "−"), ("-", "−"), ("\u{00A0}", " "), ("’", "'"), ("⋅", "·")] { text = text.replacingOccurrences(of: from, with: to) }
        rounding = nil
        guard Self.takeForms(&text, &self.rounding, &self.wantsExact, &self.wantsSimplest) else { return nil }
        words = ""
        maths = []
        guard let pieces = Self.pieces(text) else { return nil }
        var words: [String] = []
        for piece in pieces {
            switch piece {
            case .word(let word): words.append(word)
            case .maths(let run):
                guard let kind = Self.kind(run) else { return nil }
                words.append(String(kind))
                maths.append(run)
            }
        }
        guard !maths.isEmpty, maths.count <= 8, words.count <= 45 else { return nil }
        self.words = words.joined(separator: " ")
    }

    // MARK: How the answer is to be given

    private static let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "1": 1, "2": 2, "3": 3, "4": 4, "5": 5]

    private static func replace(_ pattern: String, in text: inout String, with new: String = " ") -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(match.range, in: text) else { return nil }
        let groups = (0..<match.numberOfRanges).map { index in Range(match.range(at: index), in: text).map { String(text[$0]) } ?? "" }
        text.replaceSubrange(range, with: new)
        return groups
    }

    /// Takes out the marks, the question's number and what's said about how to write the answer. False where it asks for a form that isn't known here.
    private static func takeForms(_ text: inout String, _ rounding: inout (count: Int, isFigures: Bool)?, _ wantsExact: inout Bool, _ wantsSimplest: inout Bool) -> Bool {
        while replace(#"[\[(] ?(?:total )?(?:for )?\d{1,2} ?marks?\.? ?[\])]| \(\d{1,2}\)(?= *(?:⏎|$))|\[\d{1,2}\](?= *(?:⏎|$))|\.{4,}|_{3,}"#, in: &text) != nil {}
        for _ in 0..<3 {
            guard replace(#"^[\s⏎]*(?:question \d{1,2}[.:)]?|q\d{1,2}[.:)]?|\d{1,2}[.)]|\(?[a-h]\)|\((?:i{1,3}|iv|v|vi)\)|\d{1,2}(?= +[a-z]{4,}\b))(?=\s)"#, in: &text) != nil else { break }
        }
        let give = "(?:[,.]? ?(?:and )?(?:give|giving|write|writing|leave|leaving|state|stating|express|expressing)(?: (?:your|the|each|both|all|any|these|exact|final))* (?:answers?|solutions?|roots?|values?(?: of [a-z](?: and [a-z])?)?)(?: (?:as (?:a )?decimals?|rounded))? ?)"
        let size = "(one|two|three|four|[1-5]) ?(decimal places?|d\\.? ?p\\b\\.?|significant figures?|s\\.? ?f\\b\\.?|sig\\.? ?figs?\\b\\.?)"
        if let found = replace("\(give)?(?:where (?:necessary|appropriate) )?[\\[(]?(?:correct |rounded |accurate )?(?:to )\(size)[\\])]?(?: (?:where|if) (?:necessary|appropriate|needed))?", in: &text) ?? replace("[\\[(](?:correct |rounded )?(?:to )?\(size)[\\])]", in: &text) {
            guard let count = counts[found[1].lowercased()] else { return false }
            rounding = (count, found[2].lowercased().hasPrefix("s"))
        }
        // "in the form a ± √b", "in surd form", "exact": how the roots are written anyway.
        if replace("\(give)(?:in|as) (?:an? )?(?:exact|simplified|simplest|fully simplified)?(?: ?exact)? ?(?:surds?|surd form|exact form|exact values?)(?: form)?(?: in (?:its|their) simplest form)?", in: &text) != nil
            || replace("\(give)in the form [a-z(]+ ?(?:±|\\+/−|\\+|−) ?[a-z]?√\\(?[a-z]\\)?(?: ?/ ?[a-z]|\\)/[a-z])?(?:,? where [a-z](?:, [a-z])*,? and [a-z] are (?:integers|whole numbers|rational numbers|constants))?", in: &text) != nil
            || replace(#",? ?(?:and )?(?:give|giving|find(?:ing)?) (?:the )?exact (?:answers?|solutions?|values?)"#, in: &text) != nil { wantsExact = true }
        if replace("(?:\(give)|,? ?(?:and )?(?:write|writing) (?:it|this) )?(?:in|as) (?:its |their |the )?(?:simplest|lowest|fully simplified|simplified)(?: possible)? (?:form|terms)|,? ?(?:and )?simplify your answer(?: fully| as (?:much|far) as possible)?|\\bas simply as possible|\\bas (?:far|much|fully) as possible", in: &text) != nil { wantsSimplest = true }
        // (Solutions that aren't whole numbers are given as fractions.)
        _ = replace("\(give)as (?:an? )?(?:integers?(?: or (?:a )?(?:simplified )?fractions?)?|(?:simplified |exact |improper )?fractions?)(?: in (?:its|their) (?:simplest|lowest) (?:form|terms))?", in: &text)
        while replace(#"[,.]? ?\(?\b(?:you must |make sure you |remember to )?(?:show|showing) (?:all |clear |clearly |your |full |each |every |algebraic |the |stages? |steps? |of )*(?:working|method|stage|step)s?(?: out)?(?: clearly)?(?: in your working)?\)?\.?|,? ?(?:using|by using) (?:an )?algebra(?:ic methods?)?\b|\buse (?:an )?algebra(?:ic methods?)? to\b|\balgebraically\b|,? ?without using a calculator|\bdo not use a calculator\b|\bcalculators? (?:is |are )?not allowed\b"#, in: &text) != nil {}
        while replace(#"\b(?:please|fully|completely|carefully|clearly|also|now|hence or otherwise|hence,? or otherwise,?)\b|[“”"]"#, in: &text) != nil {}
        return true
    }

    // MARK: Words and maths

    private enum Piece { case word(String), maths(String) }

    /// Words of two or three letters that aren't letters multiplied.
    private static let short: Set<String> = ["at", "by", "as", "an", "am", "is", "it", "in", "if", "of", "on", "or", "so", "to", "up", "us", "we", "be", "do", "go", "he", "me", "my", "no", "the", "and", "for", "are", "its", "out", "put", "use", "get", "all", "any", "can", "has", "let", "one", "two", "you", "how", "may", "not", "set", "sum", "ten", "six"]
    /// What can follow an "a" that is a letter and not the word.
    private static let afterLetter: Set<String> = ["and", "the", "when", "if", "given", "in", "such", "where", "for", "from", "to", "is", "so", "satisfying", "that", "which"]
    private static let operators = Set("=≡<>≤≥+−×÷·*/^")

    private static func pieces(_ text: String) -> [Piece]? {
        // Punctuation that ends a word or a sum stands on its own.
        var tokens: [String] = []
        for part in text.replacingOccurrences(of: #" {2,}"#, with: " ¦ ", options: .regularExpression).split(separator: " ") {
            var token = String(part), ending: [String] = []
            while let last = token.last, ".,;:?!".contains(last) { token.removeLast(); ending.insert(String(last), at: 0) }
            if token.count > 1, token.hasPrefix("("), !token.contains(")"), token.dropFirst().allSatisfy(\.isLetter), token.count > 4 { token.removeFirst() }
            if !token.isEmpty { tokens.append(token) }
            tokens += ending.isEmpty ? [] : [ending[0]]
        }
        let breaks: Set<String> = [".", ",", ";", ":", "?", "!", "⏎", "¦"]
        func isAlphabetic(_ token: String) -> Bool { token.allSatisfy { $0.isLetter && $0.isASCII } }
        func isOperator(_ index: Int) -> Bool { tokens.indices.contains(index) && tokens[index].count == 1 && operators.contains(tokens[index].first!) }
        func endsInOperator(_ index: Int) -> Bool { tokens.indices.contains(index) && operators.contains(tokens[index].last!) }
        var isMaths = [Bool](repeating: false, count: tokens.count)
        // ("Work out the value of xy": letters that are each in an equation, together.)
        let known = Set(tokens.indices.filter { isOperator($0) }.flatMap { [$0 - 1, $0 + 1] }.filter { tokens.indices.contains($0) && !breaks.contains(tokens[$0]) }.flatMap { tokens[$0].filter { $0.isLetter && $0.isLowercase } })
        for (index, token) in tokens.enumerated() where !breaks.contains(token) {
            if isAlphabetic(token) {
                if token.count == 1 {
                    // "a" is a word before another word, "a single fraction", unless that word goes with a letter, "make a the subject".
                    let next = tokens.indices.contains(index + 1) ? tokens[index + 1] : "."
                    if token == "a" { isMaths[index] = endsInOperator(index - 1) || operators.contains(next.first!) || breaks.contains(next) || afterLetter.contains(next.lowercased()) }
                    else { isMaths[index] = true }
                } else if token.count <= 4 {
                    // Letters multiplied, ab or IR, are next to a sign. A word that's next to one would be the end of its sentence.
                    let isNext = isOperator(index + 1) || endsInOperator(index - 1)
                    isMaths[index] = isNext && (!short.contains(token.lowercased()) || (endsInOperator(index - 1) && index > 0))
                    if isMaths[index], token.count == 4, !isOperator(index + 1), !endsInOperator(index - 1) { isMaths[index] = false }
                    if token.count == 2, index > 0, ["of", "out", "find", "calculate", "determine", "evaluate"].contains(tokens[index - 1].lowercased()), !short.contains(token.lowercased()), token.allSatisfy(known.contains) { isMaths[index] = true }
                }
            } else {
                let runs = token.split(whereSeparator: { !($0.isLetter && $0.isASCII) })
                isMaths[index] = runs.allSatisfy { $0.count <= 4 && !["st", "nd", "rd", "th"].contains($0.lowercased()) } && !token.contains("'")
                if !isMaths[index], token.contains(where: { operators.contains($0) || $0.isNumber }) { return nil }
            }
        }
        // An x standing between two terms, "3a x 4b", is a times sign.
        for index in tokens.indices where ["x", "X"].contains(tokens[index]) && index > 0 && index + 1 < tokens.count {
            let before = tokens[index - 1], after = tokens[index + 1]
            guard isMaths[index - 1], isMaths[index + 1], !endsInOperator(index - 1), before.count > 1 || before.first!.isNumber || before.first!.isLetter, !operators.contains(after.first!) || (after.count > 1 && after.first! == "−") else { continue }
            tokens[index] = "×"
        }
        var result: [Piece] = [], run: [[String]] = []
        func finish() -> Bool {
            let parts = run.map { $0.joined(separator: " ") }.filter { !$0.isEmpty }
            run = []
            guard !parts.isEmpty else { return true }
            // Two equations with only a wide space between them, or each on its own line.
            func isWhole(_ part: String) -> Bool { part.contains { "=<>≤≥".contains($0) } && !operators.contains(part.last!) && !"=<>≤≥×÷/".contains(part.first!) }
            if parts.count > 1, parts.allSatisfy(isWhole) { result += parts.map { .maths($0) }; return true }
            if parts.count > 1, parts.count == 2, parts[0].count == 1, isWhole(parts[1]) { result += parts.map { .maths($0) }; return true }
            // (Maths goes on over a line or a wide gap only at a sign: "3x(x − 5)" with an 11 under it isn't 11 times as much.)
            guard zip(parts, parts.dropFirst()).allSatisfy({ operators.contains($0.last!) || operators.contains($1.first!) }) else { return false }
            let whole = parts.joined(separator: " ")
            if let halves = halves(whole) { result += halves.map { .maths($0) }; return true }
            result.append(.maths(whole))
            return true
        }
        for (index, token) in tokens.enumerated() {
            if isMaths[index] {
                if run.isEmpty { run = [[]] }
                run[run.count - 1].append(token)
            } else if token == "¦" || token == "⏎" {
                if !run.isEmpty { run.append([]) }
            } else {
                guard finish() else { return nil }
                if !breaks.contains(token) {
                    let word = token.trimmingCharacters(in: CharacterSet(charactersIn: "()'")).lowercased()
                    guard word.allSatisfy({ $0.isLetter || $0 == "-" || $0 == "'" }) else { return nil }
                    if !word.isEmpty { result.append(.word(word)) }
                }
            }
        }
        guard finish() else { return nil }
        return result
    }

    /// "2x + 5y = 1 3x − 2y = 11": where one equation ends and the next begins, if there's just one place it could be.
    private static func halves(_ run: String) -> [String]? {
        guard run.filter({ $0 == "=" }).count == 2, !run.contains(where: { "<>≤≥".contains($0) }) else { return nil }
        let characters = Array(run)
        guard let first = characters.firstIndex(of: "="), let second = characters.lastIndex(of: "=") else { return nil }
        let places = (first + 1..<second).filter { index in
            guard characters[index] == " ", index > first + 1, index + 1 < second else { return false }
            let before = characters[..<index].last { $0 != " " }!, after = characters[index + 1]
            return (before.isLetter || before.isNumber || ")²³".contains(before)) && (after.isLetter || after.isNumber || after == "(" || (after == "−" && characters[index + 2] != " "))
        }
        guard places.count == 1 else { return nil }
        return [String(characters[..<places[0]]), String(characters[(places[0] + 1)...])]
    }

    /// What a piece of maths is, or nil if it isn't something this reads: a function, a power that's dropped onto the
    /// line, a bracket with something missing from it, 8(x).
    private static func kind(_ run: String) -> Character? {
        if run.count == 1, run.first!.isLetter, run.first!.isASCII { return "V" }
        if run.range(of: #"(?<![A-Za-z])[fgh]\((?:x|t|−?\d+)\)|sin|cos|tan|log|ln|d²?[a-zA-Z]? ?/ ?d[a-z]|[a-z)]\d|[A-Za-z]{4}|[^\sA-Za-z\dπ.,=≡<>≤≥+−×÷·*/^()√∛²³⁴⁵⁶⁷⁸⁹⁰¹⁻½⅓¼¾⅔\[\]]|\d,|,\D|[\dA-Za-z)]\([a-zA-Z\d]\)"#, options: .regularExpression) != nil { return nil }
        let equals = run.filter { "=≡".contains($0) }.count, others = run.filter { "<>≤≥".contains($0) }.count
        if equals == 1, others == 0 { return "E" }
        if equals == 0, (1...2).contains(others) { return "I" }
        guard equals + others == 0 else { return nil }
        return run.contains(where: \.isLetter) ? "X" : "N"
    }
}
