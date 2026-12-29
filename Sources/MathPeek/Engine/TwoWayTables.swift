import Foundation

/// A two-way table, "Walk Bus Car Total / Boys 12 9 7 28 / Girls 10 14 8 32": how many are in a cell, a row or a column, and the chance of one of them.
enum TwoWayTables {
    static func problem(_ input: String) -> Problem? {
        guard input.contains(where: \.isNumber), let question = PlainQuestion.read(input) else { return nil }
        var found: Problem?
        if input.contains(where: \.isNewline), let table = Table(question.lines) {
            guard let rest = PlainQuestion.read(table.rest.joined(separator: "\n")) else { return nil }
            found = answer(table, rest)
        } else { found = GroupWords.answer(question) }
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    private struct Table {
        var columns: [String] = [], rows: [String] = [], cells: [[Int]] = [], rest: [String]
        var total: Int { cells.reduce(0) { $0 + $1.reduce(0, +) } }

        /// (A year group is one name: "Year 10".)
        static func joined(_ text: String) -> String { text.replacingOccurrences(of: #"\bYear (\d+)\b"#, with: "Year$1", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #"\b([Cc]lass|[Gg]roup|[Tt]eam|[Ss]chool|[Ss]et) ([A-Z]|\d)\b"#, with: "$1$2", options: .regularExpression) }

        init?(_ given: [String]) {
            let lines = given.map(Table.joined)
            var at = 0
            func row(_ line: String) -> (String, [Int])? {
                guard let m = Words.groups(#"^([A-Za-z][A-Za-z0-9'-]*(?: [A-Za-z][A-Za-z'-]*){0,2}) (\d+(?: \d+)+)$"#, in: line) else { return nil }
                return (m[1], m[2].split(separator: " ").compactMap { Int($0) })
            }
            while at + 2 < lines.count, !(lines[at].range(of: #"^[A-Za-z][A-Za-z0-9' -]*$"#, options: .regularExpression) != nil && row(lines[at]) == nil && row(lines[at + 1]) != nil && row(lines[at + 2]) != nil) { at += 1 }
            guard at + 2 < lines.count else { return nil }
            var found: [(String, [Int])] = [], next = at + 1
            while next < lines.count, let one = row(lines[next]) { found.append(one); next += 1 }
            var names = lines[at].split(separator: " ").map(String.init)
            let width = found[0].1.count
            if names.count == width + 1 { names.removeFirst() }
            guard width >= 2, names.count == width, found.allSatisfy({ $0.1.count == width }), Set(names).count == width else { return nil }
            // The totals have to agree, and then they've done their work.
            if names.last?.lowercased() == "total" {
                guard found.allSatisfy({ $0.1.dropLast().reduce(0, +) == $0.1.last! }) else { return nil }
                names.removeLast(); found = found.map { ($0.0, Array($0.1.dropLast())) }
            }
            if let last = found.last, last.0.lowercased() == "total" {
                guard names.indices.allSatisfy({ column in found.dropLast().reduce(0) { $0 + $1.1[column] } == last.1[column] }) else { return nil }
                found.removeLast()
            }
            guard names.count >= 2, found.count >= 2, Set(found.map(\.0)).count == found.count, !(names + found.map(\.0)).contains(where: { ["total", "frequency", "probability"].contains($0.lowercased()) }) else { return nil }
            columns = names; rows = found.map(\.0); cells = found.map(\.1)
            rest = Array(lines[..<at]) + Array(lines[next...])
        }
    }

    private static func answer(_ table: Table, _ question: PlainQuestion) -> Problem? {
        let sentences = DataLists.sentences(Words.numbered(Words.grouped(question.text)))
        guard let ask = sentences.last, sentences.count <= 5 else { return nil }
        let rows = table.rows.map { Set(Words.stems($0)) }, columns = table.columns.map { Set(Words.stems($0)) }
        guard Set((rows + columns).flatMap { $0 }).count == (rows + columns).reduce(0, { $0 + $1.count }) else { return nil }
        var vocabulary = Set(["student", "person", "people", "child", "travel", "school", "number", "who", "table", "chosen", "choose", "one", "total", "altogether", "go", "went", "get", "like", "prefer", "study", "play", "own", "random", "there", "that", "handed", "favourite"].map(Words.stem))
        for given in sentences.dropLast() {
            // ("in 2 classes" only counts the rows.)
            let sentence = Words.groups(#"\b(\d+) (?:classes|groups|year groups|years|schools|teams|sets)\b"#, in: given).flatMap { Int($0[1]) }.map { $0 == table.rows.count || $0 == table.columns.count } == true ? given.replacingOccurrences(of: #"\b\d+ (?=(?:classes|groups|year groups|years|schools|teams|sets)\b)"#, with: "", options: .regularExpression) : given
            guard !Words.has(DataLists.asking, sentence) else { return nil }
            let numbers = Words.every(#"(?<![\w.])\d+(?![\w.])"#, in: sentence).compactMap { Int($0[0]) }
            guard numbers.allSatisfy({ $0 == table.total }) else { return nil }
            if !Words.has(#"\bat random\b"#, sentence) { vocabulary.formUnion(Words.stems(sentence)) }
        }
        let every = Set(table.rows.indices.flatMap { row in table.columns.indices.map { [row, $0] } })

        /// The cells a phrase means: "a girl who walks", "travel by bus or car", "does not walk".
        func cells(_ phrase: String) -> Set<[Int]>? {
            let phrase = phrase.replacingOccurrences(of: #"\b(?:doesn't|don't|didn't|isn't)\b"#, with: "not", options: [.regularExpression, .caseInsensitive])
            let words = Set(Words.stems(phrase))
            let r = rows.indices.filter { rows[$0].isSubset(of: words) }, c = columns.indices.filter { columns[$0].isSubset(of: words) }
            let named = r.reduce(Set<String>()) { $0.union(rows[$1]) }.union(c.reduce(Set<String>()) { $0.union(columns[$1]) })
            guard words.subtracting(named).subtracting(vocabulary).subtracting(["not", "or"]).isEmpty else { return nil }
            guard r.count <= 1 || (c.isEmpty && Words.has(#"\bor\b"#, phrase)), c.count <= 1 || Words.has(#"\bor\b"#, phrase), !(Words.has(#"\bor\b"#, phrase) && r.count == 1 && c.count == 1) else { return nil }
            var inRows = Set(r.isEmpty ? Array(rows.indices) : r), inColumns = Set(c.isEmpty ? Array(columns.indices) : c)
            if words.contains("not") {
                // What comes after "not" is what's left out.
                guard let not = Words.groups(#"^(.*?)\bnot\b(.*)$"#, in: phrase) else { return nil }
                let after = Set(Words.stems(not[2]))
                let isColumn = c.contains { columns[$0].isSubset(of: after) }, isRow = r.contains { rows[$0].isSubset(of: after) }
                guard isColumn != isRow, !not[2].contains(" and ") else { return nil }
                if isColumn { inColumns = Set(columns.indices).subtracting(c) } else { inRows = Set(rows.indices).subtracting(r) }
            }
            return Set(inRows.flatMap { row in inColumns.map { [row, $0] } })
        }
        return asked(ask, sentences.dropLast(), every: every, cells: cells, size: { cells in cells.reduce(0) { $0 + table.cells[$1[0]][$1[1]] } }, steps: nil, question)
    }

    /// What's asked about the cells: how many are in some of them, or the chance or share of them out of all or out of one row or column.
    /// `steps` is how the table was filled in, where it wasn't given.
    static func asked(_ given: String, _ told: ArraySlice<String>, every: Set<[Int]>, cells: (String) -> Set<[Int]>?, size: (Set<[Int]>) -> Int?, steps filled: [Step]?, _ question: PlainQuestion) -> Problem? {
        var ask = given
        let sentences = told
        var given = every, isGiven = false
        func give(_ phrase: String) -> Bool { guard !isGiven, let some = cells(phrase) else { return false }; given = some; isGiven = true; return true }
        let picked = #"(?:one|an?) (?:of the )?(.+?)(?: (?:is|was) (?:chosen|picked|selected) at random)"#
        enum Want { case count, chance, share }
        var want = Want.count, phrase = ""
        if let m = Words.groups(#"^(?:(?:if |when )?\#(picked),? )?(?:work out|find|calculate|what is|write down) the probability (?:that|of) (.+)$"#, in: ask) {
            want = .chance; phrase = m[2]
            if !m[1].isEmpty { guard give(m[1]) else { return nil } }
            else if let said = sentences.last(where: { Words.has(#"\bat random\b"#, $0) }) { guard let one = Words.groups("^\(picked)$", in: said), give(one[1]) else { return nil } }
            else if let inside = Words.groups(#"^(?:an?|the) (.+?),? (?:chosen|picked|selected) at random,? (.+)$"#, in: phrase) { guard give(inside[1]) else { return nil }; phrase = inside[2] } else { return nil }
            if let g = Words.groups(#"^(.+?),? given that (.+)$"#, in: phrase) { guard given == every, let some = cells(g[2]) else { return nil }; given = some; phrase = g[1] }
        } else if let m = Words.groups(#"^(?:what|work out the|find the|calculate the) (percentage|fraction|proportion) of (?:all )?(?:the |these )?([a-z0-9]+) (.+)$"#, in: ask) {
            want = .share; phrase = m[3]; guard give(m[2]) else { return nil }
            ask = m[1].lowercased()
        } else if let m = Words.groups(#"^(?:(?:work out|find|calculate) )?how many (?:of the )?(.+)$"#, in: ask) ?? Words.groups(#"^(?:work out|find|calculate|write down) the (?:total )?number of (.+)$"#, in: ask) { phrase = m[1] } else { return nil }
        guard let wanted = cells(phrase) else { return nil }
        let form: AnswerForm = { var form = question.form; if want == .share { if ask == "percentage" { form.asPercentage = true } else { form.asFraction = true } }; return form }()
        // Named in the question, not everyone.
        guard wanted != every || want == .count else { return nil }
        let top = wanted.intersection(given)
        guard let above = size(top), let below = size(given), above >= 0, below >= above else { return nil }
        func how(_ cells: Set<[Int]>) -> Expr {
            let sizes = cells.sorted { $0.lexicographicallyPrecedes($1) }.compactMap { size([$0]) }
            return sizes.count == cells.count && sizes.count > 1 ? .add(sizes.map { .integer($0) }) : .integer(size(cells) ?? 0)
        }
        if want == .count, let filled { return PlainAnswer.number(Rational(above), sum: how(wanted), filled, form: form, text: question.text) }
        if want == .count { return PlainAnswer.number(Rational(above), sum: how(wanted), [Step(wanted.count == 1 ? "Read it from the table" : "Add the cells that fit", wanted.count == 1 ? "Go along the row and down the column to where they meet." : "Pick out every cell that fits what's asked.")], form: form, text: question.text) }
        guard below > 0, let chance = Rational.make(above, below) else { return nil }
        var steps = (filled ?? []) + [Step("Find how many fit", top.count == 1 ? "Go along the row and down the column to where they meet." : "Add up every cell that fits what's asked.", [MathLine(.symbol("fit"), .integer(above))])]
        steps.append(Step("Find how many it's chosen from", given == every ? "It could be any of them." : "Only the ones it's chosen from count.", given.count == 1 ? [] : [MathLine(how(given), .integer(below))]))
        steps.append(Step("Put one over the other", "How many fit goes on top, and how many it's chosen from on the bottom."))
        return PlainAnswer.chance(chance, sum: PlainAnswer.fraction(above, below), steps, form: form, text: question.text)
    }
}
