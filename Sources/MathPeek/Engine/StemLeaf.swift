import Foundation

/// A stem and leaf diagram with its key, "1 | 2 5 8 / 2 | 0 3 3 7 / Key: 1 | 2 means 12 years": its numbers written out are a list like any other.
/// Without the key there's no saying whether 1 | 2 is 12 or 1.2.
enum StemLeaf {
    private static let bar = #" ?[|│∣┃] ?"#

    static func problem(_ input: String) -> Problem? {
        guard input.contains(where: { "|│∣┃".contains($0) }), input.contains(where: \.isNewline), let question = PlainQuestion.read(input) else { return nil }
        var values: [Int] = [], stems: [Int] = [], key: (Int, Rational)?, unit = "", rest: [String] = []
        for line in question.lines {
            if let m = Words.groups("^(?:Key:?,? ?)(\\d+)\(bar)(\\d) ?(?:=|:|means|represents|stands for|is)(?: an?)?(?: [a-z]+ of)? ?(\\d+(?:\\.\\d+)?) ?([a-z°C%£]*)$", in: line), key == nil, let stem = Int(m[1]), let leaf = Int(m[2]), let value = Words.value(m[3]) { key = (stem * 10 + leaf, value); unit = m[4]; continue }
            if let m = Words.groups("^(\\d{1,3})\(bar)((?:\\d ?)*)$", in: line), let stem = Int(m[1]) {
                let leaves = m[2].filter(\.isNumber).compactMap { Int(String($0)) }
                guard stems.last.map({ $0 + 1 == stem }) ?? true, leaves == leaves.sorted() else { return nil }
                stems.append(stem); values += leaves.map { stem * 10 + $0 }; continue
            }
            guard !line.contains(where: { "|│∣┃".contains($0) }) else { return nil }
            rest.append(line)
        }
        guard stems.count >= 2, values.count >= 3, let key, key.0 > 0, let scale = key.1 / Rational(key.0), [Rational(1), Rational(10), Rational.make(1, 10)!].contains(scale) else { return nil }
        let sentences = DataLists.sentences(Words.numbered(rest.joined(separator: " ")))
        guard let ask = sentences.last, sentences.dropLast().allSatisfy({ sentence in !Words.has(DataLists.asking, sentence) && Words.every(#"\d+"#, in: sentence).allSatisfy { Int($0[0]) == values.count } && !Words.has(#"\banother\b|\bmore\b|\badd|\bmissing\b|\bincorrect"#, sentence) }) else { return nil }
        let numbers = values.compactMap { Rational($0) * scale }.map { PlainAnswer.written($0) }.joined(separator: ", ")
        // "Work out the median age" is the median of the list.
        guard let m = Words.groups(#"^(?:work out|find|calculate|write down|what is) the (median|mode|modal|range|mean|interquartile range|lower quartile|upper quartile)\b((?: (?!of the (?:first|last|top|bottom)\b|for the (?:first|last)\b)[a-z]+){0,8})$"#, in: ask), !Words.has(#"\bthan\b|\bover\b|\bunder\b|\bif\b|\bwithout\b"#, m[2]),
              var found = DataLists.problem("Here is a list of numbers. \(numbers). Work out the \(m[1].lowercased() == "modal" ? "mode" : m[1].lowercased()).") else { return nil }
        found.lead.insert(Step("Write the numbers out", "The key says how to read them: \(key.0 / 10) | \(key.0 % 10) is \(PlainAnswer.written(key.1))\(unit.isEmpty ? "" : " " + unit)."), at: 0)
        found.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }
}
