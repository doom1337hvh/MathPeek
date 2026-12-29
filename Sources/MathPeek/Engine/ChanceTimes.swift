import Foundation

/// How many times to expect something in so many days, people or tries: "The probability that Kim is late is 0.1. There are 190 school days in a year. Work out an estimate for
/// the number of days Kim is late."
enum ChanceTimes {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\bprobability\b"#, input), Words.has(#"\bestimate\b|\bexpect"#, input), let question = PlainQuestion.read(input) else { return nil }
        let sentences = DataLists.sentences(Words.numbered(Words.grouped(question.text)))
        guard let ask = sentences.last, (2...4).contains(sentences.count), !sentences.dropLast().contains(where: { Words.has(DataLists.asking, $0) }) else { return nil }
        var fact: (phrase: String, chance: Rational)?, all: Int?, unit = ""
        for sentence in sentences.dropLast() {
            if let m = Words.groups("^the probability (?:that|of) (.+?) is \(ChanceRules.value)$", in: sentence), !Words.has(#"\bif\b|\bgiven\b|\bboth\b|\bprobability\b"#, m[1]) {
                guard fact == nil, let p = Words.value(m[2].replacingOccurrences(of: " ", with: "")), p.numerator >= 0, p <= Rational(1) else { return nil }
                fact = (m[1], p); continue
            }
            // "There are 190 school days in a year", "She plays 40 games", "The shop sells 500 phones"
            guard all == nil, let m = Words.groups(#"^(?:there are|there were|[a-z]+(?: [a-z]+){0,3}) (\d+) (?:[a-z]+ )?([a-z]+)(?: (?:in|on|at|this|next|each|every|a|per|from) (?:(?:a|the|one|each|his|her|next) )?[a-z]+)?$"#, in: sentence), let n = Int(m[1]), !Words.has(#"\bmore\b|\bfewer\b|\bof the\b|\bfirst\b|\bbut\b|\bexcept"#, sentence) else { return nil }
            all = n; unit = Words.stem(m[2])
        }
        guard let fact else { return nil }
        var phrase = ""
        let count = #"^(?:(?:work out|find|calculate|write down|give)(?: an estimate (?:for|of))?|estimate) (?:the )?(?:expected |total )?number of ([a-z]+)(?: (?:that|when|on which|who|which))? (.+)$"#
        if let m = Words.groups(count, in: ask) ?? Words.groups(#"^(?:on )?how many (?:of the )?([a-z]+) (?:would|do|should|can|will) (?:you|he|she|they|we|[A-Z][a-z]+) expect (.+)$"#, in: ask) {
            phrase = m[2]
            // "… is late in 190 days"
            if all == nil, let tail = Words.groups(#"^(.+?) (?:in|out of|over|during) (?:the next |a total of )?(\d+) ([a-z]+)$"#, in: phrase) { all = Int(tail[2]); unit = Words.stem(tail[3]); phrase = tail[1] }
            // "How many days in June would you expect it to rain?"
            guard Words.stem(m[1]) == unit || (m[1].lowercased() == "times" && !unit.isEmpty) else { return nil }
        } else if all == nil, let m = Words.groups(#"^(?:on )?how many days in (January|March|April|May|June|July|August|September|October|November|December) (?:would|do|should|can|will) (?:you|he|she|they|we|[A-Z][a-z]+) expect (.+)$"#, in: ask) {
            all = ["april", "june", "september", "november"].contains(m[1].lowercased()) ? 30 : 31; unit = "day"; phrase = m[2]
        } else { return nil }
        guard let all, all > 0, !phrase.contains(where: \.isNumber), !Words.has(#"\bboth\b|\bin a row\b|\btwice\b|\bmore\b"#, phrase) else { return nil }
        // The same thing has to be asked about as was told.
        func about(_ words: String) -> (Set<String>, Bool) {
            var stems = Set(Words.stems(words.replacingOccurrences(of: #"\b(?:isn't|doesn't|won't|does not|will not|do not)\b"#, with: "not", options: [.regularExpression, .caseInsensitive]), dropping: ["to", "be", "being", "will", "chosen", "random", "that"]))
            let isNot = stems.remove("not") != nil
            return (stems.subtracting([unit, "random", "chosen", "choose"]), isNot)
        }
        let (told, isTold) = about(fact.phrase), (asked, isAsked) = about(phrase)
        guard !asked.isEmpty, asked.isSubset(of: told), told.subtracting(asked).count <= 3, asked.contains(where: { word in !Words.has("\\b\(word)[a-z]*'?s?\\b", ask) || true }) else { return nil }
        // (What's left out can only be who it's about or where: "for school".)
        let verbs = Words.every(#"\b(?:is|are|be|will|being) (?:not )?([a-z]+)"#, in: fact.phrase).map { Words.stem($0[1]) }
        guard verbs.isEmpty || verbs.contains(where: asked.contains) else { return nil }
        guard let rest = Rational(1) - fact.chance, let value = (isTold == isAsked ? fact.chance : rest) * Rational(all) else { return nil }
        let show = PlainAnswer.decimal, isFraction = question.text.contains("/")
        let chance = isTold == isAsked ? fact.chance : rest, shown = isFraction ? PlainAnswer.expr(chance) : show(chance)
        var steps = isTold == isAsked ? [] : [Step("Find the chance that it doesn't happen", "The two chances add up to 1.", [MathLine(.integer(1) - (isFraction ? PlainAnswer.expr(fact.chance) : show(fact.chance)), shown)])]
        steps.append(Step("Multiply the chance by how many there are", ""))
        var found = PlainAnswer.number(value, sum: shown * .integer(all), steps, form: question.form, text: question.text)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }
}
