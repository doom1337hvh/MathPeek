import Foundation

/// A two-way table told in words: "There are 60 students. 28 are boys. 9 of the boys and 14 of the girls travel by bus. How many girls do not travel by bus?"
/// Each number is the size of some cells together, and what's asked is answered only where those settle it.
enum GroupWords {
    /// Words that split everyone in two, so that the ones who aren't one are the other.
    private static let pairs = [["boy", "girl"], ["man", "woman"], ["male", "femal"], ["adult", "child"]]

    static func answer(_ question: PlainQuestion) -> Problem? {
        let text = Words.numbered(Words.grouped(question.text))
        guard !Words.has(#"%|£|\bratio\b|\btwice\b|\btimes\b|\btable\b|\baverage\b|\bmean\b|\d\.\d|\d ?/|\bmore\b|\bfewer\b|\bless\b|\bper\b|\bcounters?\b|\bboth\b|\bneither\b|\bonly\b|\bat least\b|\bexpected\b|\bsample\b"#, text) else { return nil }
        let sentences = DataLists.sentences(text)
        guard let ask = sentences.last, (3...8).contains(sentences.count), sentences.dropLast().allSatisfy({ !Words.has(DataLists.asking, $0) }) else { return nil }
        // Everyone, first.
        var neutral = Set(["person", "people", "one", "them", "these", "rest", "other", "altogether", "total", "in", "number", "who", "do", "be", "chosen", "choose", "random"].map(Words.stem)), noun = ""
        guard let head = Words.groups(#"^(?:there (?:are|were) |in (?:a|the) [a-z]+ (?:of|there (?:are|were)) |a (?:group|class|party|club) (?:of|has) )?(\d+) ([a-z]+)\b(.*)$"#, in: sentences[0]), let whole = Int(head[1]), !head[3].contains(where: \.isNumber) else { return nil }
        noun = Words.stem(head[2]); neutral.insert(noun)
        if !head[3].contains(" each ") { neutral.formUnion(Words.stems(head[3])) }
        let all = sentences.joined(separator: " . "), said = Set(Words.stems(all))
        let used = pairs.filter { pair in !pair.contains(noun) && !said.isDisjoint(with: pair) }
        var rows: [String], columns: [Set<String>] = [], isGrown = false
        switch used.count {
        case 1: rows = used[0]
        case 2 where used[0] == pairs[0] && used[1] == pairs[3]:
            // The boys and girls are the children, and the adults are neither.
            rows = pairs[3]; columns = [["boy"], ["girl"], ["grown-up"]]; isGrown = true
        default: return nil
        }
        // "They each chose a zoo or a museum": the choices are the columns, one for everyone.
        var facts: [String] = []
        for sentence in sentences.dropFirst().dropLast() + (head[3].contains(" each ") ? [head[3]] : []) {
            if sentence.contains(where: \.isNumber) { facts.append(sentence); continue }
            if Words.has(#"^(?:one|an?) [^\d]*(?:is|are) (?:chosen|picked|selected) at random$"#, sentence) { continue }
            guard columns.isEmpty, Words.has(#"\beach\b|\bevery\b"#, sentence), let m = Words.groups(#"^(.*?)\b((?:(?:an? |the )?[a-z]+, )*(?:an? |the )?[a-z]+) or (?:an? |the )?([a-z]+)((?: [a-z]+)*)$"#, in: sentence) else { return nil }
            columns = (m[2].components(separatedBy: ", ") + [m[3]]).map { Set(Words.stems($0)) }
            neutral.formUnion(Words.stems(m[1] + " " + m[4]).filter { word in !columns.contains { $0.contains(word) } })
            guard (2...4).contains(columns.count), columns.allSatisfy({ $0.count == 1 }), Set(columns).count == columns.count, !columns.contains(where: { !$0.isDisjoint(with: neutral) }) else { return nil }
        }
        let isNamed = !columns.isEmpty
        if !isNamed { columns = [[], []] }

        /// The cells a phrase means. The first thing done that isn't a boy or a girl is what the columns are about: "travel by bus" and the rest who don't.
        func cells(_ given: String) -> Set<[Int]>? {
            let phrase = given.replacingOccurrences(of: #"\b(?:doesn't|don't|didn't|isn't|aren't|weren't|did not|does not|do not)\b"#, with: "not", options: [.regularExpression, .caseInsensitive])
            var words = Set(Words.stems(phrase))
            guard !words.contains("or"), !words.contains("but") else { return nil }
            let r = rows.indices.filter { words.contains(rows[$0]) }
            guard r.count <= 1 else { return nil }
            words.subtract(rows); let isNot = words.remove("not") != nil
            words.subtract(neutral)
            var c = Set(columns.indices)
            if isNamed {
                let named = columns.indices.filter { !columns[$0].isDisjoint(with: words) }
                guard named.count <= 1, named.reduce(words, { $0.subtracting(columns[$1]) }).isEmpty, !isNot || !named.isEmpty else { return nil }
                if let one = named.first { c = isNot ? c.subtracting([one]) : [one] }
            } else if !words.isEmpty {
                if columns[0].isEmpty { columns[0] = words }
                guard words == columns[0] else { return nil }
                c = isNot ? [1] : [0]
            } else if isNot { return nil }
            return Set((r.isEmpty ? Array(rows.indices) : r).flatMap { row in c.map { [row, $0] } })
        }
        var regions = VennRegions(sets: 3)
        func part(_ cells: Set<[Int]>) -> Set<Int> { Set(cells.map { $0[0] * 4 + $0[1] }) }
        for row in 0..<2 { for column in columns.count..<4 { regions.tell([row * 4 + column], is: Rational(0)) } }
        if isGrown { regions.tell([0, 1], is: Rational(0)); regions.tell([0], is: Rational(0)); regions.tell([6], is: Rational(0)) }
        let every = Set(rows.indices.flatMap { row in columns.indices.map { [row, $0] } })
        regions.tell(part(every), is: Rational(whole))
        var told = 0
        for fact in facts {
            var fact = fact.replacingOccurrences(of: #"^(?:of (?:these|them|the [a-z]+),? )"#, with: "", options: [.regularExpression, .caseInsensitive])
            // "9 of the boys and 14 of the girls travel by bus" says the same of both.
            if let m = Words.groups(#"^(\d+ (?:of the )?[a-z]+)(?:,| and) (\d+ (?:of the )?[a-z]+) ((?!and\b|are\b|were\b)[a-z].*)$"#, in: fact), !m[3].contains(where: \.isNumber) { fact = "\(m[1]) \(m[3])\u{1}\(m[2]) \(m[3])" }
            for clause in fact.replacingOccurrences(of: #",? and (?=\d)|, (?=\d)"#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}") {
                guard let m = Words.groups(#"^(\d+) (?:of (?:the |these |them )?)?((?:are |were |is )?[a-z].*)$"#, in: clause), let size = Int(m[1]), size <= whole, !m[2].contains(where: \.isNumber), let some = cells(m[2]), some != every else { return nil }
                regions.tell(part(some), is: Rational(size)); told += 1
            }
        }
        guard told >= 2, isNamed || !columns[0].isEmpty, regions.isPossible(whole: Rational(whole)) else { return nil }
        func size(_ cells: Set<[Int]>) -> Int? { regions.size(part(cells)).flatMap { $0.isInteger ? $0.numerator : nil } }
        // Each row of the table, as far as it can be filled in.
        let lines = rows.indices.compactMap { row -> MathLine? in
            let sizes = columns.indices.compactMap { size([[row, $0]]) }.filter { !isGrown || $0 > 0 }, total = size(Set(columns.indices.map { [row, $0] }))
            guard sizes.count == columns.count || isGrown, let total else { return nil }
            let name = ["boy": "boys", "girl": "girls", "man": "men", "woman": "women", "male": "males", "femal": "females", "adult": "adults", "child": "children"][rows[row]] ?? rows[row]
            return MathLine(.symbol(name), .symbol(sizes.count > 1 ? sizes.map(String.init).joined(separator: " + ") + " = \(total)" : "\(total)"))
        }
        let steps = [Step("Fill in a two-way table", "Everyone adds up to \(whole). Take what's known away from each total to find the rest.", lines)]
        return TwoWayTables.asked(ask, sentences.dropLast(), every: every, cells: cells, size: size, steps: steps, question)
    }
}
