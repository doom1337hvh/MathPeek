import Foundation

/// "The numbers 4, 6, x, 11, 15 are in order. The median is equal to the mean. Work out x.": the letter found from the two averages being the same.
enum OrderedLists {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\bmedian\b"#, input), Words.has(#"\bmean\b"#, input), Words.has(#"\b(?:equal|same|equals)\b"#, input), let question = PlainQuestion.read(input) else { return nil }
        let sentences = DataLists.sentences(Words.numbered(question.text)), item = #"(?:-?\d+(?:\.\d+)?|[a-z])"#
        guard (2...4).contains(sentences.count), let ask = sentences.last,
              let m = Words.groups("^(?:the (?:\\d+ )?(?:numbers|values) |here are (?:\\d+|some) (?:numbers|values)(?: (?:written )?in (?:ascending |increasing )?order(?: of size)?)?[:.]? ?)(\(item)(?:(?:,| and|, and) \(item)){2,8})( are (?:written |listed |given )?in (?:ascending |increasing )?order(?: of size)?)?$", in: sentences[0] + (Words.has("^here are [^:]*$", sentences[0]) && !Words.has("[0-9a-z], ", sentences[0]) && sentences.count > 3 ? " " + sentences[1] : "")) else { return nil }
        let from = sentences.firstIndex { Words.has("[0-9a-z],", $0) } ?? 0, middle = sentences[(from + 1)...].dropLast()
        let parts = Words.every(item, in: m[1].replacingOccurrences(of: " and ", with: " ")).map { $0[0] }, letters = parts.indices.filter { Words.value(parts[$0]) == nil }
        guard let at = letters.only, Words.has(#"\bin (?:ascending |increasing )?order\b"#, sentences.dropLast().joined(separator: ". ")) else { return nil }
        let letter = parts[at], isSame = #"^the (?:median(?: of the (?:numbers|list))? (?:is|equals|and)(?: equal to| the same as)? ?the mean|mean(?: of the (?:numbers|list))? (?:is|equals|and)(?: equal to| the same as)? ?the median)(?: of the (?:numbers|list))?(?: (?:are|is) (?:equal|the same))?$"#
        guard middle.count == 1, let fact = middle.first, Words.has(isSame, fact), Words.has("^(?:work out|find|calculate|what is) (?:the value of )?\(letter)$", ask) else { return nil }
        let known = parts.compactMap { Words.value($0) }, n = parts.count
        guard known.count == n - 1, let sum = known.reduce(Rational(0) as Rational?, { total, one in total.flatMap { $0 + one } }) else { return nil }
        // The middle is a × the letter + b, and that times n is the total.
        func term(_ i: Int) -> (Rational, Rational) { i == at ? (Rational(1), Rational(0)) : (Rational(0), Words.value(parts[i]) ?? Rational(0)) }
        let one = term((n - 1) / 2), two = term(n / 2), half = Rational.make(1, 2)!
        guard let a = (one.0 + two.0).flatMap({ $0 * half }), let b = (one.1 + two.1).flatMap({ $0 * half }), let times = (a * Rational(n)).flatMap({ $0 - Rational(1) }), times != Rational(0), let rest = (b * Rational(n)).flatMap({ sum - $0 }), let value = rest / times else { return nil }
        // It has to fit where it's written.
        guard at == 0 || (Words.value(parts[at - 1]).map { $0 <= value } ?? false), at == n - 1 || (Words.value(parts[at + 1]).map { value <= $0 } ?? false), zip(known, known.dropFirst()).allSatisfy({ $0.0 <= $0.1 }) else { return nil }
        let show = PlainAnswer.written, isOdd = n % 2 == 1
        let median = isOdd ? parts[n / 2] : "(\(parts[(n - 1) / 2]) + \(parts[n / 2]))∕2", total = "\(show(sum)) + \(letter)"
        let steps = [Step("Find the median", isOdd ? "They're in order, so it's the middle one: \(median)." : "They're in order, so it's halfway between the middle two.", isOdd ? [] : [MathLine(.symbol(median))]),
                     Step("Write the mean", "Add them all and divide by how many there are.", [MathLine(.symbol("(\(total))∕\(n)"))]),
                     Step("Make them the same", "", [MathLine(.symbol("(\(total))∕\(n)"), .symbol(median))]),
                     Step("Solve it", "Multiply both sides by \(n), then get \(letter) on its own.")]
        var found = PlainAnswer.words(question.text, "\(letter) = \(show(value))", steps)
        found.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }
}
