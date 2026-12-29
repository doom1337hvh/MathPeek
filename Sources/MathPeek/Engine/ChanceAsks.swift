import Foundation

/// What a question about chances asks for, taken apart from what it tells.
struct ChanceAsk {
    enum Kind { case probability, expected, moreThanExpected, expectedGap, count }
    var kind: Kind
    /// What has to happen, in the question's words.
    var event: String
    /// "Given that the first counter is red"
    var given: String?
    /// The sentences before it, and what the asking sentence itself tells first.
    var told: [String]

    private static let command = #"(?:work out|find|calculate|write down|what is|what's|what was|what will be|determine|state|give|write|estimate)"#

    /// "She does not win both games" can be meant two ways: not the two of them, or neither.
    static func isUnclear(_ text: String) -> Bool {
        DataLists.sentences(text).last.map { Words.has(#"\b(?:not|[a-z]+n't) (?!both\b|all\b|each\b|every\b|only\b|the same\b|given\b)(?:(?!\bgiven\b)[^.?,])*\b(?:both|all|every|each|twice)\b"#, $0) } ?? false
    }

    /// Nil unless exactly one thing is asked, in the last sentence.
    static func read(_ sentences: [String]) -> ChanceAsk? {
        guard let last = sentences.last else { return nil }
        var told = Array(sentences.dropLast())
        guard !told.contains(where: { Words.has(DataLists.asking, $0) || Words.has(#"\bprobability of\b.*\?"#, $0) }) else { return nil }
        var ask = last
        var given: String?
        // "Given that …, find …", and "… given that …" at the end.
        if let m = Words.groups(#"^given that (.+?), (.+)$"#, in: ask) ?? Words.groups(#"^given that (.+?),? (\#(command) .+)$"#, in: ask) { given = m[1]; ask = m[2] }
        else if let m = Words.groups(#"^(.+?),? given that (.+)$"#, in: ask) { given = m[2]; ask = m[1] }
        if let m = Words.groups(#"^(.+?),? (?:how many|\#(command) (?:the|an)) "#, in: ask), !Words.has(#"^(?:\#(command)|how many)\b"#, ask) {
            // "If two counters are taken at random, what is …"
            let lead = m[1].replacingOccurrences(of: #"^(?:if|when|and|so|hence|now|suppose) "#, with: "", options: [.regularExpression, .caseInsensitive])
            told.append(lead); ask = String(ask.dropFirst(m[1].count)).trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
        }
        // The chance of something.
        if let m = Words.groups(#"^\#(command) (?:(?:the|an estimate (?:for|of) the|his|her|their|exact|as a fraction,?|theoretical) )*(?:probability|chances?|likelihood) (?:(?:that|of) |(?=(?:it|he|she|they|both|the) ))(.+)$"#, in: ask) {
            return ChanceAsk(kind: .probability, event: m[1], given: given, told: told)
        }
        guard given == nil else { return nil }
        // "How many more times is this than you would expect?"
        if let m = Words.groups(#"^how many (more|fewer|less)( [a-z]+)? (?:is|was) (?:this|that|it) than (?:(?:you|he|she|they|we|[A-Z][a-z]+) (?:would|should|might) (?:have )?expect(?:ed)?|(?:the )?expected(?: number)?)$"#, in: ask), let before = told.last {
            // What was seen is in the sentence before: "It lands on 6 a total of 64 times."
            guard let seen = Words.groups(#"^(.+?) (?:a total of )?(\d+) times$"#, in: before) ?? Words.groups(#"^(.+?) (?:a total of )?(\d+) (heads|tails)$"#, in: before) else { return nil }
            return ChanceAsk(kind: .moreThanExpected, event: seen[1] + (seen.count > 3 ? " " + seen[3] : ""), given: "\(m[1].lowercased()) \(seen[2])", told: Array(told.dropLast()))
        }
        let person = #"(?:you|he|she|they|we|[A-Z][a-z]+)"#
        // "How many more heads than tails would you expect?"
        if let m = Words.groups(#"^how many more (?:times .*?)?([a-z0-9]+) than ([a-z0-9]+) (?:would|should|do|does|can) \#(person) expect(?: to (?:get|see))?$"#, in: ask) { return ChanceAsk(kind: .expectedGap, event: m[1], given: m[2], told: told) }
        if !Words.has(#"\bexpect|\bestimate\b|\btimes\b"#, ask) {
            if Words.has(#"^how many (?:(?:different|possible) )*outcomes (?:are|is) (?:there|possible)(?: altogether| in total)?$"#, ask) { return ChanceAsk(kind: .count, event: "outcomes", given: nil, told: told) }
            // "How many counters are not red?", "How many blue counters are in the bag?"
            if let m = Words.groups(#"^how many (?:of (?:the|these|them)(?: |$))?(?:(?!of\b)[a-z]+ )?(?:are|is) ((?:not )?(?!there\b|left\b|needed\b|missing\b|expected\b|in\b)[a-z]+)$"#, in: ask) ?? Words.groups(#"^how many (.+?) (?:are|is) (?:there )?(?:in the [a-z]+)?(?: altogether| in total)?$"#, in: ask)
                ?? Words.groups(#"^how many (.+?) are there(?: in the [a-z]+)?(?: altogether| in total)?$"#, in: ask) ?? Words.groups(#"^\#(command) the (?:total )?number of ((?!times\b|ways\b)[a-z ]+?)(?: (?:that are )?in the [a-z]+)?$"#, in: ask) {
                return ChanceAsk(kind: .count, event: m[1], given: nil, told: told)
            }
        }
        for pattern in [#"^how many times (?:would|should|do|does|can|might|could|will) \#(person)(?: \w+)? expect (?:him |her |them |it |the [a-z]+(?: [a-z]+)? |(?!not |no |both |exactly |either )[A-Z][a-z]+ )?(?:to )?(.+)$"#,
                        #"^how many times (?:is|are|should|would|will|can) (?:it |the [a-z]+ |[A-Z][a-z]+ |he |she )?(?:be )?expected (?:to )?(.+)$"#,
                        #"^\#(command) (?:an estimate (?:for|of) )?(?:the )?(?:expected )?number of times (?:that )?(.+)$"#,
                        #"^estimate how many times (.+)$"#,
                        #"^how many times (?:would|will|should) (.+?)(?: be expected)?$"#,
                        #"^how many (.+?) (?:would|should|do|does|can|might|could) \#(person) expect(?: (?:to (?:get|see|have|roll|throw|take|land on)|there to be|him to get|her to get))?$"#,
                        #"^how many (?:of (?:the|these|them|his|her) )?(?:[a-z]+ )?(?:would|should|do|does|can|might|could) \#(person) expect (not to .+|to .+)$"#,
                        #"^how many (?:of (?:the|these|them|his|her) )?(?:[a-z]+ )?(?:are|is|would be|will be|should be) expected ((?:not )?to .+)$"#,
                        #"^\#(command) (?:an estimate (?:for|of) )?(?:the )?(?:expected )?number of ((?!different|possible|ways)[a-z0-9]+)(?: (?:he|she|they|you|[A-Z][a-z]+) (?:would|should|will|can) (?:expect(?: to get)?|get))?$"#] {
            guard let m = Words.groups(pattern, in: ask) else { continue }
            guard pattern.contains("expect") && Words.has(#"\bexpect"#, ask) || Words.has(#"\bestimate\b"#, ask) else { return nil }
            return ChanceAsk(kind: .expected, event: m[1].replacingOccurrences(of: #"^(not )?to (?:be )?"#, with: "$1", options: .regularExpression).replacingOccurrences(of: #"^(?:it |the [a-z]+ )?(?:will|would|should) "#, with: "", options: [.regularExpression, .caseInsensitive]), given: nil, told: told)
        }
        return nil
    }
}

extension PlainAnswer {
    /// A chance: a fraction with its decimal beside it, unless the question works in decimals or says how it's to be written.
    static func chance(_ value: Rational, sum: Expr, _ lead: [Step], form: AnswerForm, inDecimals: Bool = false, text: String) -> Problem? {
        guard value.numerator >= 0, value <= Rational(1) else { return nil }
        if form.asPercentage || form.isRounded { return number(value, sum: sum, lead, form: form, text: text) }
        var problem = Problem(kind: .evaluate(sum), text: "", usesDecimals: form.asDecimal || (inDecimals && !form.asFraction))
        problem.lead = lead
        return problem
    }

    /// A fraction left as it was counted, 4/10 and not 2/5.
    static func fraction(_ top: Int, _ bottom: Int) -> Expr { .integer(top) / .integer(bottom) }
}
