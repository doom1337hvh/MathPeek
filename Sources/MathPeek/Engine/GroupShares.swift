import Foundation

/// Two groups with a share of each: "There are 24 adults and 36 children in a club. 3/4 of the adults and 1/3 of the children wear glasses." How many wear glasses, what share of them
/// all that is, and the chance that someone picked does. And a stratified sample from a table of how many there are in each group.
enum GroupShares {
    static func problem(_ input: String) -> Problem? {
        guard input.contains(where: \.isNumber), let question = PlainQuestion.read(input) else { return nil }
        var found = Words.has(#"\bstratified\b"#, input) ? sampled(question) : (Words.has(#"\d/\d|%|\bhalf\b|\bquarter"#, input) ? shares(question) : nil)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    private static func show(_ value: Rational) -> Expr { PlainAnswer.decimal(value) }

    // MARK: A share of each group

    private static func shares(_ question: PlainQuestion) -> Problem? {
        let share = #"(\d+/\d+|\d+(?:\.\d+)?%|(?:a )?half|(?:a )?quarter)"#
        // "Members of a club: 24 are adults and 36 are children" is "There are 24 adults and 36 children in a club".
        let text = Words.numbered(Words.grouped(question.text)).replacingOccurrences(of: #"^(?:the )?(?:members|people|students|workers|passengers) (?:of|in|at|on) (?:a|an|the) ([a-z]+): (\d+) are ([a-z]+) and (\d+) are ([a-z]+)\."#, with: "There are $2 $3 and $4 $5 in a $1.", options: [.regularExpression, .caseInsensitive]), sentences = DataLists.sentences(text)
        // "40% of the people in a club are women": the two groups as shares of everyone.
        if let ask = sentences.last, let found = percents(question, sentences, ask) { return found }
        guard let ask = sentences.last, (3...6).contains(sentences.count),
              let m = Words.groups(#"^(?:.*?\b(?:there are|has|have|with|contains|of a [a-z]+:|of the [a-z]+:|in a [a-z]+,?)) (\d+) ([a-z]+) and (\d+) ([a-z]+)(?: (?:in|at|on|work in|work at|go to) (?:a|an|the) [a-z]+(?: [a-z]+)?)?$|^(\d+) ([a-z]+) and (\d+) ([a-z]+) (?:are|were|go|went|belong|work|live) (?:to |in |at |on )*(?:a|an|the) [a-z]+(?: [a-z]+)?$"#, in: sentences[0]),
              let one = Int(m[1].isEmpty ? m[5] : m[1]), let two = Int(m[3].isEmpty ? m[7] : m[3]) else { return nil }
        let names = [Words.stem(m[2].isEmpty ? m[6] : m[2]), Words.stem(m[4].isEmpty ? m[8] : m[4])], sizes = [one, two]
        guard names[0] != names[1], one > 0, two > 0 else { return nil }
        var known: [Rational?] = [nil, nil], said = Set<String>(), written = ["", ""]
        func add(_ part: String, _ group: String) -> Bool {
            guard let at = names.firstIndex(of: Words.stem(group)), known[at] == nil else { return false }
            let lower = part.lowercased()
            known[at] = lower.contains("half") ? Rational.make(1, 2) : (lower.contains("quarter") ? Rational.make(1, 4) : (lower.hasSuffix("%") ? Words.value(String(lower.dropLast())).flatMap { $0 / Rational(100) } : Words.value(lower)))
            written[at] = part
            return known[at] != nil
        }
        // (The same thing has to be said of both groups.)
        func about(_ words: String) -> Bool { let stems = Set(Words.stems(words)); guard !stems.isEmpty, said.isEmpty || said == stems else { return false }; said = stems; return true }
        for sentence in sentences.dropFirst().dropLast() {
            if Words.has(#"^(?:one|an?|1) (?:of the )?(?:[a-z]+ )?[a-z]+ (?:is|are) (?:chosen|picked|selected) at random$"#, sentence) {
                guard !Words.has("\\b(?:\(names.joined(separator: "|")))", sentence) else { return nil }
                continue
            }
            if let g = Words.groups("^\(share) of the ([a-z]+),? and \(share) of the ([a-z]+) (.+)$", in: sentence) { guard add(g[1], g[2]), add(g[3], g[4]), about(g[5]) else { return nil }; continue }
            var rest = sentence
            while let g = Words.groups("^(?:and )?\(share) of the ([a-z]+) (.+?)(?:(?:,? and|,) (?=\(share) of the )|$)", in: rest) { guard add(g[1], g[2]), about(g[3]) else { return nil }; rest = String(rest.dropFirst(g[0].count)); if rest.isEmpty { break } }
            guard rest.isEmpty else { return nil }
        }
        guard let a = known[0], let b = known[1], a <= Rational(1), b <= Rational(1), !said.contains("not"), let first = a * Rational(one), let second = b * Rational(two), first.isInteger, second.isInteger, let sum = first + second else { return nil }
        // What's asked: about all of them, and the same thing.
        let who = #"(?:people|person|members?|students?|pupils?|workers?|employees?|passengers?|guests?|them|these|those|children|they|he or she)"#
        enum Want { case count, chance, share(String) }
        var want = Want.count, phrase = ""
        if let g = Words.groups("^(?:work out|find|calculate|what is|write down) the probability that (?:the |this |a |they )?(?:\(who) )?(?:chosen |picked )?(.+)$", in: ask) { want = .chance; phrase = g[1]; guard sentences.contains(where: { Words.has(#"\bat random\b"#, $0) }) else { return nil } }
        else if let g = Words.groups("^(?:what|(?:work out|find|calculate) (?:the|what)) (fraction|percentage|proportion) of (?:all )?(?:of )?(?:the )?\(who)(?: in (?:the|this) [a-z]+)? (.+)$", in: ask) { want = .share(g[1].lowercased()); phrase = g[2] }
        else if let g = Words.groups("^(?:(?:work out|find|calculate) )?how many (?:of the )?\(who)(?: in (?:the|this) [a-z]+)? (.+?)(?: altogether| in total)?$", in: ask) ?? Words.groups("^(?:work out|find|calculate) the (?:total )?number of \(who)(?: who| that)? (.+)$", in: ask) { phrase = g[1] } else { return nil }
        guard !names.contains(where: { name in Words.stems(ask).contains(name) && !["child"].contains(name) }) else { return nil }
        var stems = Set(Words.stems(phrase.replacingOccurrences(of: #"\b(?:does not|do not|doesn't|don't|is not|are not|isn't|aren't)\b"#, with: "not", options: [.regularExpression, .caseInsensitive])))
        let isNot = stems.remove("not") != nil
        guard stems == said else { return nil }
        let all = one + two, whole = Rational(all)
        guard let top = isNot ? whole - sum : sum else { return nil }
        var steps = [Step("Find how many in each group", "", [MathLine(.symbol("\(written[0]) of \(one)"), show(first)), MathLine(.symbol("\(written[1]) of \(two)"), show(second))])]
        if case .count = want {
            if isNot { return PlainAnswer.number(top, sum: .integer(all) - show(sum), steps + [Step("Take them from all \(all)", "\(PlainAnswer.written(sum)) altogether do.")], form: question.form, text: question.text) }
            return PlainAnswer.number(sum, sum: show(first) + show(second), steps + [Step("Add them", "")], form: question.form, text: question.text)
        }
        steps.append(Step("Add them", "", [MathLine(show(first) + show(second), show(sum))]))
        if isNot { steps.append(Step("Take them from all of them", "", [MathLine(.integer(all) - show(sum), show(top))])) }
        steps.append(Step("Put it over how many there are", "", [MathLine(.integer(one) + .integer(two), .integer(all))]))
        guard let value = top / whole else { return nil }
        var form = question.form
        if case .share(let kind) = want { if kind == "percentage" { form.asPercentage = true } else { form.asFraction = true } }
        return PlainAnswer.chance(value, sum: PlainAnswer.fraction(top.numerator, all), steps, form: form, text: question.text)
    }

    /// Two kinds of people that are everyone between them.
    private static let pairs = ["man": "woman", "woman": "man", "boy": "girl", "girl": "boy", "adult": "child", "child": "adult", "male": "female", "female": "male"].reduce(into: [String: String]()) { $0[Words.stem($1.key)] = Words.stem($1.value) }

    /// "40% of the people in a club are women. 25% of the women and 10% of the men play chess." The chance that somebody plays, or the percentage who do.
    private static func percents(_ question: PlainQuestion, _ sentences: [String], _ ask: String) -> Problem? {
        guard (3...6).contains(sentences.count), let m = Words.groups(#"^(?:in (?:a|an|the) [a-z]+(?: [a-z]+)?,? )?(\d+(?:\.\d+)?)% of (?:the |all (?:the )?)?([a-z]+)(?: (?:in|at|on|of|who work (?:in|at|for)) (?:a|an|the) [a-z]+(?: [a-z]+)?)? are ([a-z]+)(?:(?:,? and|\.|,) the (?:rest|others|other \d+%|remaining \d+%)(?: of (?:them|the [a-z]+))? are ([a-z]+))?$"#, in: sentences[0]), let p = Words.value(m[1]), p < Rational(100), p.numerator > 0, let q = Rational(100) - p else { return nil }
        let one = Words.stem(m[3])
        var two = m[4].isEmpty ? nil : Words.stem(m[4]), known: [Rational?] = [nil, nil], said = Set<String>(), written = ["", ""], names = [m[3], m[4]], isPicked = false
        for number in Words.every(#"(?:other|remaining) (\d+)%"#, in: sentences[0]) { guard Words.value(number[1]) == q else { return nil } }
        for sentence in sentences.dropFirst().dropLast() {
            if two == nil, known[0] == nil, let r = Words.groups(#"^the (?:rest|others)(?: of (?:them|the [a-z]+))? are ([a-z]+)$"#, in: sentence) { two = Words.stem(r[1]); continue }
            if Words.has(#"^(?:one|an?|1) (?:of the )?(?:[a-z]+ )?[a-z]+(?: (?:in|at|on|of|from) the [a-z]+)? (?:is|are) (?:chosen|picked|selected) at random$"#, sentence) { isPicked = true; continue }
            guard let other = two ?? pairs[one], other != one else { return nil }
            func add(_ part: String, _ group: String) -> Bool {
                guard let at = [one, other].firstIndex(of: Words.stem(group)), known[at] == nil, let value = Words.value(part), value <= Rational(100) else { return false }
                known[at] = value; written[at] = part; names[at] = group; return true
            }
            func about(_ words: String) -> Bool { let stems = Set(Words.stems(words)); guard !stems.isEmpty, !stems.contains("not"), said.isEmpty || said == stems else { return false }; said = stems; return true }
            if let g = Words.groups(#"^(\d+(?:\.\d+)?)% of the ([a-z]+),? and (\d+(?:\.\d+)?)% of the ([a-z]+) (.+)$"#, in: sentence) { guard add(g[1], g[2]), add(g[3], g[4]), about(g[5]) else { return nil }; continue }
            var rest = sentence
            while let g = Words.groups(#"^(?:and )?(\d+(?:\.\d+)?)% of the ([a-z]+) (.+?)(?:(?:,? and|,) (?=\d+(?:\.\d+)?% of the )|$)"#, in: rest) { guard add(g[1], g[2]), about(g[3]) else { return nil }; rest = String(rest.dropFirst(g[0].count)); if rest.isEmpty { break } }
            guard rest.isEmpty else { return nil }
        }
        guard let a = known[0], let b = known[1], let first = (p * a).flatMap({ $0 / Rational(100) }), let second = (q * b).flatMap({ $0 / Rational(100) }), let sum = first + second else { return nil }
        let who = #"(?:(?:the |this |a |an )?(?:people|person|members?|students?|pupils?|workers?|employees?|passengers?|guests?|adults?|staff|he|she|they))"#
        var isChance = false, phrase = ""
        if let g = Words.groups("^(?:work out|find|calculate|what is|write down) the probability that \(who)(?: chosen| picked)? (.+)$", in: ask), isPicked { isChance = true; phrase = g[1] }
        else if let g = Words.groups("^(?:what|(?:work out|find|calculate) (?:the|what)) percentage of (?:all )?(?:of )?\(who)(?: (?:in|at|on|of) (?:the|this) [a-z]+(?: [a-z]+)?)? (.+)$", in: ask) { phrase = g[1] } else { return nil }
        var stems = Set(Words.stems(phrase.replacingOccurrences(of: #"\b(?:does not|do not|doesn't|don't|is not|are not|isn't|aren't)\b"#, with: "not", options: [.regularExpression, .caseInsensitive])))
        let isNot = stems.remove("not") != nil
        guard stems == said, let top = isNot ? Rational(100) - sum : sum, let value = top / Rational(100) else { return nil }
        func part(_ n: Rational) -> String { PlainAnswer.written(n) + "%" }
        var steps = [Step("Find the share of everyone in each group", "\(part(p)) are \(names[0]), so \(part(q)) are \(names[1]).", [MathLine(.symbol("\(written[0])% of \(part(p))"), .symbol(part(first))), MathLine(.symbol("\(written[1])% of \(part(q))"), .symbol(part(second)))]),
                     Step("Add them", "", [MathLine(show(first) + show(second), show(sum))])]
        if isNot { steps.append(Step("Take it from 100", "The others are everyone else.", [MathLine(.integer(100) - show(sum), show(top))])) }
        if !isChance { return PlainAnswer.words(question.text, part(top), steps) }
        return PlainAnswer.chance(value, sum: PlainAnswer.over(show(top), .integer(100)), steps + [Step("Write it as a chance", "\(part(top)) of them all.")], form: question.form, inDecimals: true, text: question.text)
    }

    // MARK: A stratified sample from a table

    /// "Year 7 8 9 / Number of students 120 150 130", or a line for each: "Year 7: 120, Year 8: 150, Year 9: 130".
    private static func sampled(_ question: PlainQuestion) -> Problem? {
        var groups: [(name: String, n: Int)] = [], total: Int?, rest: [String] = []
        let lines = question.lines
        var at = 0
        while at < lines.count {
            let line = lines[at].replacingOccurrences(of: #"(?<=\d),(?=\d{3}\b)"#, with: "", options: .regularExpression)
            // Two rows.
            if groups.isEmpty, at + 1 < lines.count, let top = Words.groups(#"^(Year)(?: group)?((?: \d{1,2}){2,8})( Total)?$|^((?:[A-Z][A-Za-z]+ )?)((?:(?:Year \d+|[A-Z][a-z]+) ){1,7}(?:Year \d+|[A-Z][a-z]+))$"#, in: line, exact: true), let low = Words.groups(#"^(?:Number(?: of [a-z]+)?|Students|Frequency|People|Employees|Members)((?: \d+){2,9})$"#, in: lines[at + 1].replacingOccurrences(of: #"(?<=\d),(?=\d{3}\b)"#, with: "", options: .regularExpression), exact: true) {
                var names = top[1].isEmpty ? Words.every(#"Year \d+|[A-Z][a-z]+"#, in: top[5], exact: true).map { $0[0] } : top[2].split(separator: " ").map { "Year \($0)" }
                var sizes = low[1].split(separator: " ").compactMap { Int($0) }
                if !top[3].isEmpty { names.append("Total") }
                guard names.count == sizes.count else { return nil }
                if names.last == "Total" { total = sizes.removeLast(); names.removeLast() }
                groups = zip(names, sizes).map { ($0, $1) }; at += 2; continue
            }
            // A line for each.
            if let row = Words.groups(#"^(Year \d+|[A-Z][a-z]+(?: [a-z]+)?):? (\d+)$"#, in: line, exact: true), let n = Int(row[2]) {
                if row[1] == "Total" { guard total == nil else { return nil }; total = n } else { groups.append((row[1], n)) }
                at += 1; continue
            }
            let inline = Words.every(#"(?:^|, |; | and )(Year \d+|[A-Z][a-z]+): (\d+)(?=,|;|\.| and|$)"#, in: line, exact: true)
            if groups.isEmpty, inline.count >= 2 {
                groups = inline.compactMap { one in Int(one[2]).map { (one[1], $0) } }
                guard let last = inline.last, let end = line.range(of: last[0], options: .backwards) else { return nil }
                rest.append(String(line[end.upperBound...])); at += 1; continue
            }
            rest.append(line); at += 1
        }
        let all = groups.reduce(0) { $0 + $1.n }
        guard (2...9).contains(groups.count), groups.allSatisfy({ $0.n > 0 }), total == nil || total == all, Set(groups.map(\.name)).count == groups.count else { return nil }
        var ledger = Ledger(DataLists.sentences(Words.numbered(rest.joined(separator: " "))).joined(separator: ". "))
        guard let size = ledger.take(#"\bsample of (?:size )?(\d+)\b|\bsample (?:size )?(?:is|has) (\d+)\b"#), let sample = Int(size[1].isEmpty ? size[2] : size[1]), sample < all, let ask = Words.groups(#"(?:^|\. )((?:work out|find|calculate|how many|what)\b[^.]*)$"#, in: ledger.rest.trimmingCharacters(in: CharacterSet(charactersIn: " .?"))) else { return nil }
        let named = groups.filter { Words.has("\\b\($0.name)\\b", ask[1]) }
        guard let own = named.only, !Words.has(#"\bnot\b|\bmore\b|\bdifference\b|\bpercentage\b|\bprobability\b"#, ask[1]) else { return nil }
        // Every other number told is one of the table's, or how many there are.
        let left = ledger.rest.replacingOccurrences(of: own.name, with: " ")
        guard Words.every(#"\d+"#, in: left).allSatisfy({ Int($0[0]) == all || (own.name.contains($0[0]) && Words.has(#"\byear\b"#, left)) }), let value = Rational.make(own.n * sample, all) else { return nil }
        let steps = [Step("Find how many there are altogether", "", [MathLine(.add(groups.map { .integer($0.n) }), .integer(all))]), Step("Take the same share of the sample", "Each group is in the sample in the same proportion as in the whole.")]
        let sum = PlainAnswer.over(.integer(own.n), .integer(all)) * .integer(sample)
        if value.isInteger { return PlainAnswer.number(value, sum: sum, steps, form: question.form, text: question.text) }
        var form = question.form; if !form.isRounded { form.nearest = Rational(1); form.nearestName = "whole number" }
        guard let shown = form.rounded(value) else { return nil }
        return PlainAnswer.words(question.text, PlainAnswer.written(shown), steps + [Step("Work it out", "", [MathLine(sum, show(Rational.make(Int((value.double * 100).rounded()), 100)!), relation: "≈")]), Step("Round it", "It has to be a whole number.")])
    }
}
