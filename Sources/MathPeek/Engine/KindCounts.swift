import Foundation

/// How many there are of each kind, "There are 9 red counters and 6 blue counters in a bag", "In a class of 30 students, 12 are boys": what fraction or percentage of them one kind
/// is, and the ratio of one kind to another. Every sentence has to be one of these, so nothing that's been added, taken or broken is passed over.
enum KindCounts {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\b(?:what|find|work out|calculate|write(?: down)?|express|give)\b.*\b(?:fraction|percentage|proportion|ratio)\b"#, input), input.contains(where: \.isNumber), !Words.has(#"\bprobability\b|\brandom\b|\btable\b|£|%"#, input), let question = PlainQuestion.read(input) else { return nil }
        var found = answer(question)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    private static let place = #"(?: (?:in|on|at) (?:a|an|the|his|her|my|each|one) [a-z]+(?: [a-z]+)?)?"#
    /// Names for all of them together, whatever they are.
    private static let whole = Set(["class", "group", "team", "total", "them", "these", "fruit", "animal", "pet", "people", "person", "student", "pupil", "child", "club", "vehicle", "coin", "choir", "staff", "crowd", "audience"].map(Words.stem))
    /// Two kinds that are all there is, where it's said who they're out of.
    private static let halves: [(String, String, Set<String>)] = [("boy", "girl", ["student", "pupil", "child"]), ("man", "woman", ["adult", "worker", "employee"]), ("adult", "child", ["person", "people", "passenger", "visitor"]), ("mal", "femal", ["student", "pupil", "person", "people", "worker", "employee"]), ("male", "female", ["student", "pupil", "person", "people", "worker", "employee"])]

    private static func answer(_ question: PlainQuestion) -> Problem? {
        let text = Words.numbered(Words.grouped(question.text)).replacingOccurrences(of: #",? (?:in|to) (?:its|the|their) (?:simplest|lowest) (?:form|terms)|,? giving your answer in its simplest form"#, with: "", options: [.regularExpression, .caseInsensitive])
        let sentences = DataLists.sentences(text)
        guard let ask = sentences.last, (1...5).contains(sentences.count) else { return nil }
        var kinds: [(name: String, n: Int)] = [], nouns = Set<String>(), total: Int?, rest: String?
        func add(_ name: String, _ n: Int) -> Bool { let stem = Words.stem(name); guard !kinds.contains(where: { $0.name == stem }), n > 0 else { return false }; kinds.append((stem, n)); return true }

        /// "9 red counters and 6 blue counters", "9 red and 6 blue counters", "12 boys and 18 girls"
        func list(_ words: String) -> Bool {
            let items = words.replacingOccurrences(of: #",? and |, "#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}").map { Words.groups(#"^(\d+) (?!(?:more|fewer|times|other|extra|of)\b)([a-z]+)(?: ([a-z]+))?$"#, in: $0) }
            guard items.count >= 2, items.allSatisfy({ $0 != nil }) else { return false }
            let named = Set(items.compactMap { $0![3].isEmpty ? nil : Words.stem($0![3]) })
            guard named.count <= 1 else { return false }
            nouns.formUnion(named)
            return items.allSatisfy { add($0![2], Int($0![1]) ?? 0) }
        }
        /// "12 are boys", "7 of the pens are blue and the rest are black"
        func some(_ clause: String) -> Bool {
            if let m = Words.groups(#"^(?:and )?(\d+)(?: of (?:them|these|the ([a-z]+)))? are ([a-z]+)(?: ([a-z]+))?$"#, in: clause) {
                for one in [m[2], m[4]] where !one.isEmpty { guard nouns.contains(Words.stem(one)) else { return false } }
                return m[3] != "not" && add(m[3], Int(m[1]) ?? 0)
            }
            if let m = Words.groups(#"^(?:and )?(?:all )?(?:the )?(?:rest|others|other [a-z]+|remaining [a-z]+)(?: of (?:them|the [a-z]+))? are ([a-z]+)$"#, in: clause), rest == nil { rest = Words.stem(m[1]); return true }
            return false
        }
        func told(_ sentence: String) -> Bool {
            if let m = Words.groups("^(?:there are|(?:a|an|the|[A-Z][a-z]+'s) [a-z]+(?: [a-z]+)? (?:contains|has|holds)|in (?:a|an|the) [a-z]+(?: [a-z]+)?,? there are|(?:[A-Z][a-z]+|he|she) has) (?:only )?(.+?)\(place)$", in: sentence), kinds.isEmpty {
                if list(m[1]) { return true }
                if kinds.isEmpty, total == nil, let one = Words.groups(#"^(\d+) ([a-z]+)$"#, in: m[1]) { total = Int(one[1]); nouns.insert(Words.stem(one[2])); return true }
                return false
            }
            // "In a class of 30 students, 12 are boys"
            if let m = Words.groups(#"^(?:in|out of) (?:a|the) [a-z]+ of (\d+) ([a-z]+),? (.+)$|^(?:out )?of (\d+) ([a-z]+),? (.+)$"#, in: sentence), total == nil, kinds.isEmpty {
                total = Int(m[1] + m[4]); nouns.insert(Words.stem(m[2] + m[5])); return clauses(m[3] + m[6])
            }
            if let m = Words.groups(#"^(\d+) (?:out )?of the (\d+) ([a-z]+)(?: in (?:a|the) [a-z]+)? are ([a-z]+)$"#, in: sentence), total == nil, kinds.isEmpty { total = Int(m[2]); nouns.insert(Words.stem(m[3])); return add(m[4], Int(m[1]) ?? 0) }
            return clauses(sentence)
        }
        func clauses(_ sentence: String) -> Bool {
            guard total != nil else { return false }
            return sentence.replacingOccurrences(of: #",? and (?=\d|the )|, (?=\d|the )"#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}").allSatisfy(some)
        }
        for sentence in sentences.dropLast() { guard !Words.has(DataLists.asking, sentence), told(sentence) else { return nil } }
        guard !kinds.isEmpty else { return nil }
        let sum = kinds.reduce(0) { $0 + $1.n }, all = total ?? sum
        guard sum <= all, total != nil || kinds.count >= 2 else { return nil }
        var steps: [Step] = []
        if total == nil { steps.append(Step("Find how many there are altogether", "", [MathLine(.add(kinds.map { .integer($0.n) }), .integer(all))])) }
        /// How many of a kind there are: told, or what's left.
        func count(_ name: String) -> (Int, [Step])? {
            if let known = kinds.first(where: { $0.name == name }) { return (known.n, []) }
            let isOther = name == rest || (rest == nil && kinds.count == 1 && total != nil && Self.halves.contains { ($0.0 == name && $0.1 == kinds[0].name || $0.1 == name && $0.0 == kinds[0].name) && !$0.2.isDisjoint(with: nouns) })
            guard isOther, all > sum else { return nil }
            return (all - sum, [Step("Find how many are left", "", [MathLine(.add([.integer(all)] + kinds.map { .multiply([.minusOne, .integer($0.n)]) }), .integer(all - sum))])])
        }

        // The ratio of one to another.
        if let m = Words.groups(#"^(?:write(?: down)?|find|work out|give|calculate|express|what is) (?:the|as a) ratio(?: of)? (?:the )?(?:number of )?([a-z]+)(?: ([a-z]+))?(?: to | ?: ?)(?:the )?(?:number of )?([a-z]+)(?: ([a-z]+))?(?: in (?:the|this) [a-z]+)?$"#, in: ask) {
            for noun in [m[2], m[4]] where !noun.isEmpty { guard nouns.contains(Words.stem(noun)) || Words.stem(noun) == Words.stem(m[1]) else { return nil } }
            let names = [Words.stem(m[1]), Words.stem(m[3])]
            guard names[0] != names[1] else { return nil }
            // (To the total too: "the ratio of boys to students".)
            func size(_ name: String) -> (Int, [Step])? { count(name) ?? (nouns.contains(name) && m[2].isEmpty && m[4].isEmpty ? (all, steps) : nil) }
            guard let a = size(names[0]), let b = size(names[1]) else { return nil }
            var x = a.0, y = b.0
            while y != 0 { (x, y) = (y, x % y) }
            let lead = a.1 + b.1
            return PlainAnswer.words(question.text, "\(a.0 / x) : \(b.0 / x)", lead + [Step("Write them in that order", "\(a.0) : \(b.0)."), Step(x == 1 ? "See if it can be simpler" : "Divide both sides by \(x)", x == 1 ? "Nothing divides into both, so it's already as simple as it can be." : "")].prefix(x == 1 ? 1 : 2))
        }
        // The share that's one kind.
        guard let m = Words.groups(#"^(?:what|(?:work out|find|calculate|write down|give) (?:the|what)) (fraction|percentage|proportion)(?: of (?:all )?(?:the |these |his |her )?([a-z]+)(?: in (?:the|this) [a-z]+)?)? (?:that )?(?:are|is) (not )?([a-z]+)(?: ([a-z]+))?$"#, in: ask), m[2].isEmpty || nouns.contains(Words.stem(m[2])) || whole.contains(Words.stem(m[2])), m[5].isEmpty || nouns.contains(Words.stem(m[5])),
              let own = count(Words.stem(m[4])) else { return nil }
        let top = m[3].isEmpty ? own.0 : all - own.0
        steps = own.1 + steps
        if !m[3].isEmpty { steps.append(Step("Take away the ones that are", "", [MathLine(.integer(all) - .integer(own.0), .integer(top))])) }
        var form = question.form
        if m[1].lowercased() == "percentage" { form.asPercentage = true } else if !form.asPercentage && !form.asDecimal { form.asFraction = true }
        guard let value = Rational.make(top, all) else { return nil }
        return PlainAnswer.chance(value, sum: PlainAnswer.fraction(top, all), steps + [Step("Put them over how many there are", "\(top) out of \(all).")], form: form, text: question.text)
    }
}
