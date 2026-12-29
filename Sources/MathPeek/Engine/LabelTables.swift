import Foundation

/// A table with one amount for each day, month, person or place, "Day Mon Tue Wed / Cars 5 8 3": the amounts are the list, so their mean, median, range and total are asked of it,
/// which is the most or least, and how much more one is than another. (Not a frequency table, where the counts say how often each value comes up.)
enum LabelTables {
    private static let days = ["mon", "tue", "wed", "thu", "fri", "sat", "sun", "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    private static let heads: Set<String> = ["day", "month", "name", "person", "student", "player", "town", "city", "country", "week", "year", "shop", "team", "class", "place", "subject", "test", "match", "game", "round"]
    private static let units = #"(?: ?\((cm|mm|m|km|kg|g|°C|£|minutes|mins|hours|seconds|miles|litres|marks|points)\))?"#

    static func problem(_ input: String) -> Problem? {
        guard input.contains(where: \.isNewline), input.contains(where: \.isNumber), let question = PlainQuestion.read(input) else { return nil }
        var found = answer(question)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    private static func isLabel(_ words: [String], head: String) -> Bool {
        words.allSatisfy { word in days.contains { word.lowercased().hasPrefix($0) } } || (heads.contains(head.lowercased()) && words.allSatisfy { $0.range(of: #"^(?:[A-Z][A-Za-z'-]*|\d{1,4})$"#, options: .regularExpression) != nil })
    }

    private static func answer(_ question: PlainQuestion) -> Problem? {
        let lines = question.lines, number = #"[£$€]?-?\d+(?:\.\d+)?"#
        for at in lines.indices where at + 1 < lines.count {
            let top = lines[at].replacingOccurrences(of: ",", with: "").split(separator: " ").map(String.init)
            guard top.count >= 3, let m = Words.groups("^([A-Z][A-Za-z ]*?)\(units):? (\(number)(?: \(number))+)$", in: lines[at + 1]), !Words.has(#"^(?:frequency|cumulative|probability|relative)\b"#, m[1]) else { continue }
            let values = m[3].split(separator: " ").compactMap { Words.value(String($0)) }
            guard values.count == top.count - 1, values.count == m[3].split(separator: " ").count, isLabel(Array(top.dropFirst()), head: top[0]) else { continue }
            return answer(labels: Array(top.dropFirst()), head: top[0], counted: m[1], unit: m[2], values, Array(lines[..<at]) + Array(lines[(at + 2)...]), question)
        }
        return nil
    }

    private static func answer(labels: [String], head: String, counted: String, unit: String, _ values: [Rational], _ rest: [String], _ question: PlainQuestion) -> Problem? {
        let sentences = DataLists.sentences(Words.numbered(rest.joined(separator: " ")))
        guard Set(labels).count == labels.count, let ask = sentences.last, sentences.count <= 4, sentences.dropLast().allSatisfy({ sentence in
            !Words.has(DataLists.asking, sentence) && !Words.has(#"\badd|\bincreas|\bdecreas|\bdoubl|\bmissing\b|\bincorrect|\bwrong|\bshould\b|\bmore\b|\bless\b|\beach\b.*\d|\bnext\b"#, sentence) && Words.every(#"\d+"#, in: sentence).allSatisfy { Int($0[0]) == labels.count }
        }) else { return nil }
        func at(_ word: String) -> Int? { labels.indices.filter { labels[$0].caseInsensitiveCompare(word) == .orderedSame || (labels[$0].count >= 3 && word.count >= 3 && days.contains(String(word.lowercased().prefix(3))) && labels[$0].lowercased().prefix(3) == word.lowercased().prefix(3)) }.only }
        let named = Words.every(#"[A-Za-z0-9'-]+"#, in: ask).map { $0[0] }.filter { word in word.first!.isUppercase || word.first!.isNumber }.compactMap(at)
        let show = PlainAnswer.decimal, sign = unit == "£" ? "£" : nil, own = unit.isEmpty || unit == "£" || unit == "marks" || unit == "points" ? nil : unit
        // "On which day were the most cars sold?", "Who scored the lowest mark?"
        if let m = Words.groups(#"^(?:on |in )?(?:which|what|who)\b.*?\b(most|highest|greatest|largest|least|fewest|lowest|smallest|warmest|hottest|coldest|wettest|driest)\b"#, in: ask), named.isEmpty, !Words.has(#"\bdifference|\bmean\b|\bmedian\b|\bmode\b|\brange\b|\bincrease|\bthan\b|\bsecond\b"#, ask) {
            let isMost = ["most", "highest", "greatest", "largest", "warmest", "hottest", "wettest"].contains(m[1].lowercased())
            guard let end = isMost ? values.max(by: { $0 < $1 }) : values.min(by: { $0 < $1 }), let place = labels.indices.filter({ values[$0] == end }).only else { return nil }
            return PlainAnswer.words(question.text, labels[place], [Step(isMost ? "Find the largest number" : "Find the smallest number", "It's \(PlainAnswer.written(end)), under \(labels[place]).")])
        }
        // "How many more cars were sold on Friday than on Tuesday?"
        if let m = Words.groups(#"^(?:work out |find )?how (?:many|much) (?:more|fewer|less|higher|warmer|colder)\b(.*)\bthan\b(.*)$"#, in: ask), named.count == 2, let first = Words.every(#"[A-Za-z0-9'-]+"#, in: m[1]).compactMap({ at($0[0]) }).only, let second = Words.every(#"[A-Za-z0-9'-]+"#, in: m[2]).compactMap({ at($0[0]) }).only, first != second {
            let isMore = Words.has(#"\bhow (?:many|much) (?:more|higher|warmer)\b"#, ask), (a, b) = isMore ? (values[first], values[second]) : (values[second], values[first])
            guard let gap = a - b, gap.numerator > 0 else { return nil }
            return PlainAnswer.number(gap, sum: show(a) - show(b), [Step("Take one from the other", "\(labels[first]) is \(PlainAnswer.written(values[first])) and \(labels[second]) is \(PlainAnswer.written(values[second])).")], form: question.form, money: sign, unit: own, text: question.text)
        }
        guard named.isEmpty else { return nil }
        let about = #"(?: (?!and\b|for the first|for the last)[A-Za-z°'-]+){0,9}"#
        if Words.has("^(?:work out|find|calculate|what is|write down) the total\\b(?! (?:for|on|of the first))\(about)$", ask) || Words.has("^how many\(about) (?:altogether|in total)(?: (?:in|over|during) (?:the|these) \\d* ?[a-z]+)?$", ask) {
            guard let total = values.reduce(Rational(0) as Rational?, { sum, one in sum.flatMap { $0 + one } }) else { return nil }
            return PlainAnswer.number(total, sum: .add(values.map(show)), [Step("Add up the row", "")], form: question.form, money: sign, unit: own, text: question.text)
        }
        guard let m = Words.groups("^(?:work out|find|calculate|what is|write down) the (?:(mean|median|range)\\b(?: (?:of|for) the)?|average\\b)\(about)(?: (?:per|each|a|every|for these|for the|of these) (?:\\d+ )?[a-z]+)?$", in: ask), !m[1].isEmpty, !Words.has(#"\bangle|\bpie\b|\brow\b|\bexcept|\bwithout|\bweekdays?\b|\bweekend"#, ask) else { return nil }
        // From here it's a list of numbers like any other.
        let list = values.map { PlainAnswer.written($0).replacingOccurrences(of: "−", with: "-") }.joined(separator: ", ")
        guard var found = DataLists.problem("Here is a list of numbers. \(list). Work out the \(m[1].lowercased()).") else { return nil }
        if question.form.isRounded, case .evaluate = found.kind { guard m[1].lowercased() == "mean", let total = values.reduce(Rational(0) as Rational?, { sum, one in sum.flatMap { $0 + one } }), let mean = total / Rational(values.count) else { return nil }
            return PlainAnswer.number(mean, sum: PlainAnswer.over(.add(values.map(show)), .integer(values.count)), [Step("Add them up and divide by how many there are", "")], form: question.form, money: sign, unit: own, text: question.text)
        }
        if let sign { found.unit = .money(sign) } else if let own { found.unit = .measure(own) }
        return found
    }
}
