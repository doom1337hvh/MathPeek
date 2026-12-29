import Foundation

/// What a number question really asks: whether a yearly change is worked forwards or back, a change between two dated amounts, the HCF and the LCM both or put
/// together, a part of a number compared with something, a sum to be written another way. Each reads the whole question, or gives nothing.
enum NumberAsks {
    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func every(_ pattern: String, in text: String) -> [[String]] { NumberQuestion.every(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }

    static func problem(_ given: NumberQuestion) -> Problem? { byYear(given) ?? both(given) ?? partOfNumber(given) ?? sumAs(given) }

    // MARK: Which way a change is worked

    /// The question with its times (‡), percentages (¶) and amounts (§) marked: what's told, and the sentence that asks.
    private static func marked(_ text: String) -> (told: String, asked: String) {
        let time = #"\b(?:\d+|a|an|one|two|three|four|five|six|seven|eight|nine|ten|twelve|twenty) (?:full |complete |whole )?(?:years?|months?|weeks?|days?|hours?|minutes?)\b(?:'s?)?(?: time)?"#
        var text = text
        for (pattern, mark) in [(#"\d+(?:\.\d+)? ?%"#, "¶"), (time, "‡"), (#"\b(?:19|20)\d\d\b(?![,.]\d)"#, "‡"), (#"[£€$]? ?\d[\d,]*(?:\.\d+)?"#, "§")] {
            text = text.replacingOccurrences(of: pattern, with: mark, options: [.regularExpression, .caseInsensitive])
        }
        var told: [String] = [], asked = ""
        for sentence in NumberQuestion.sentences(text) {
            if has(#"\b(?:how (?:much|many|tall|high|long|heavy|old|big)|what|work out|find|calculate|estimate|write down|by how much)\b"#, sentence) { asked = sentence } else { told.append(sentence) }
        }
        return (told.joined(separator: " "), asked)
    }

    /// Whether the amount told is the one at the end, or the one asked for is the one at the start: working the change forwards from it would be wrong.
    static func isBackwards(_ text: String) -> Bool {
        let (told, asked) = marked(text)
        // "After 2 years there was £2704", "The final value is £2121.80", "There was £6615 in the account after 2 years".
        if has(#"\b(?:after|at the end of|by the end of) (?:the |these |those )?(?:‡|(?:the |this |that )?(?:time|period))[^.?§]*§|§[^.?§]{0,50}\b(?:after|at the end of) (?:the |these |those )?‡|‡ later[^.?§]*§|\b(?:final|finishing|closing|end) (?:value|amount|balance|total|price)\b[^.?§]*§"#, told),
           !has(#"\b(?:invest(?:s|ed)?|puts?|deposit(?:s|ed)?|borrow(?:s|ed)?) [^.?§]{0,15}§"#, told) { return true }
        // "How much did it cost new?", "How much was paid for the car?", "its value when it was bought", with nothing in it about the end.
        return has(#"\bdid\b[^.?]*\b(?:cost|pay|put|invest|deposit|borrow|start|begin|save)\b|\b(?:begin|start) with\b|\bat (?:the (?:start|beginning|outset)|first)\b|\boriginal(?:ly)?\b|\binitial(?:ly)?\b|\b(?:when|was|cost|bought) (?:it was |they were )?(?:brand )?new\b|\bbought\b|\bpurchased\b|\bpaid (?:for|to buy)\b|\b(?:was|were) (?:invested|put|deposited|borrowed)\b|\b(?:sum|amount)(?: of money)? (?:that was )?(?:invested|put in|deposited|borrowed)\b(?! (?:is|will|grows))"#, asked)
            && !has(#"\b(?:after|in|by|at the end of) (?:the |these |those )?‡|\bat the end\b|\bwill\b|\bnow\b|\btoday\b|\blater\b"#, asked)
    }

    /// Whether what's asked for is how much it changes by, not what it comes to: "How much taller will it be?", "How much has it grown?".
    static func asksChange(_ text: String) -> Bool {
        has(#"\bhow (?:much|many) (?:[a-z]+ ){0,2}?(?:more|fewer|less|taller|shorter|heavier|lighter|longer|higher|lower|bigger|larger|smaller|wider|thicker|deeper|cheaper|older)\b|\bhow (?:much|many) [^.?]*\b(?:grown?|grow|grew|increased?|decreased?|risen?|rise|rose|fallen|fall|fell|drop(?:ped)?|gain(?:ed)?|lose|lost|gone (?:up|down)|go (?:up|down)|changed?)\b(?! to\b)|\b(?:work out|find|calculate|what is|what was) (?:the |its )?(?:total |overall )?(?:increase|decrease|loss|gain|change|rise|fall|drop|growth|reduction|difference)\b"#, marked(text).asked)
    }

    // MARK: Two dated amounts

    /// "A club had 640 members in 2018 and 800 members in 2022. Calculate the percentage increase from 2018 to 2022": each amount goes with its year.
    private static func byYear(_ given: NumberQuestion) -> Problem? {
        guard given.text.contains("ercentage"), has(#"\b(?:19|20)\d\d\b"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        var rest = Telling(question.text)
        let year = #"((?:19|20)\d\d)"#
        guard let asked = rest.take(#"\#(PercentWords.ask) (?:the |its )?(?:overall |total )?percentage (increase|decrease|change|reduction|rise|fall|drop|growth|loss|profit)(?: (?:in|of) [^.?\d]*?)?(?: (?:from|between) \#(year) (?:to|and) \#(year))?(?: in [^.?\d]*?)?[.?]?$"#) else { return nil }
        var pairs: [(year: Int, amount: Telling.Amount)] = []
        // (The years come out first, each with a mark, so that what's left are the amounts, in the order they were told.)
        var years: [Int] = []
        while let found = rest.take(#"\b(?:in|by|at the (?:start|end|beginning) of|on (?:\d+ )?[a-z]+) \#(year)\b"#, leaving: "‡") { guard let one = Int(found[1]) else { return nil }; years.append(one) }
        let amounts = rest.takeAmounts(), order = rest.text.filter { $0 == "‡" || $0 == "§" }
        guard years.count == 2, amounts.count == 2, years[0] != years[1], ["‡§‡§", "§‡§‡"].contains(order), amounts[0].unit == amounts[1].unit, !rest.has(#"[\d%]"#), rest.isSpent(allowing: "each|only|total|now|increas\\w*|decreas\\w*"),
              asked[2].isEmpty || Int(asked[2]) == years.min() && Int(asked[3]) == years.max() else { return nil }
        for (one, amount) in zip(years, amounts) { pairs.append((one, amount)) }
        pairs.sort { $0.year < $1.year }
        let before = pairs[0].amount.value, after = pairs[1].amount.value, unit = amounts[0].unit
        guard before.numerator > 0, let change = after - before, !change.isZero else { return nil }
        let isUp = change.numerator > 0, word = asked[1].lowercased()
        guard word == "change" || (["increase", "rise", "growth", "profit"].contains(word) == isUp), let gap = isUp ? change : before - after, let share = gap / before, let percent = share * Rational(100) else { return nil }
        var steps = [Step("Find the change", "From \(NumberWords.said(before, unit)) in \(pairs[0].year) to \(NumberWords.said(after, unit)) in \(pairs[1].year).", [line(isUp ? "\(NumberWords.said(after, unit)) − \(NumberWords.said(before, unit))" : "\(NumberWords.said(before, unit)) − \(NumberWords.said(after, unit))", NumberWords.said(gap, unit))]),
                     Step("Write it as a percentage of the first amount", "Divide by what it was before, then multiply by 100.", [line("\(NumberWords.said(gap)) ÷ \(NumberWords.said(before)) × 100", "\(NumberWords.longhand(.exact(percent)))%")])]
        guard let answer = NumberWords.answer(.exact(percent), .percent, question.form, steps: &steps) else { return nil }
        return NumberWords.told("the percentage \(word)", answer, steps)
    }

    // MARK: The HCF and the LCM together

    /// "Find the HCF and LCM of 24 and 36", "Find the difference between the HCF and the LCM of 12 and 20", "The HCF of 30 and 45 is a. The LCM of 30 and 45 is b. Work out b ÷ a".
    private static func both(_ given: NumberQuestion) -> Problem? {
        let factor = #"(?:highest common factor(?: \(?HCF\)?)?|greatest common divisor|HCF)"#, multiple = #"(?:(?:lowest|least) common multiple(?: \(?LCM\)?)?|LCM)"#
        guard !given.form.isRounded, given.form.unit == nil, has("\\b\(factor)", given.text), has("\\b\(multiple)", given.text) else { return nil }
        var rest = Telling(given.text)
        let list = #"(\d+(?:, \d+)*,? and \d+)"#
        func numbers(_ said: String) -> [Int] { every(#"\d+"#, in: said).compactMap { Int($0[0]) } }
        func worked(_ numbers: [Int]) -> (hcf: Int, lcm: Int, steps: [Step])? {
            guard (2...4).contains(numbers.count), numbers.allSatisfy({ $0 > 1 && $0 <= 100_000 }), let one = NumberWords.common(numbers, wantsFactor: true, given: nil, form: NumberQuestion.Form()), let other = NumberWords.common(numbers, wantsFactor: false, given: nil, form: NumberQuestion.Form()),
                  let lcm = numbers.dropFirst().reduce(Optional(numbers[0]), { a, b in a.flatMap { Rational.lcm($0, b) } }) else { return nil }
            // (The numbers are broken into primes once.)
            return (numbers.dropFirst().reduce(numbers[0]) { Rational.gcd($0, $1) }, lcm, one.lead + other.lead.filter { step in !one.lead.contains { $0.title == step.title } })
        }
        let pair = #"(?:the )?(?:\#(factor),? and (?:the |their )?\#(multiple)|\#(multiple),? and (?:the |their )?\#(factor))"#
        if let found = rest.take(#"^\#(PercentWords.ask) (?:both )?(?:(the (?:positive )?difference between|the sum of|the product of) )?\#(pair) (?:of|for) \#(list)[.?]?$"#), rest.text.trimmingCharacters(in: .whitespaces) == "¤" {
            guard let (hcf, lcm, lead) = worked(numbers(found[2])) else { return nil }
            let name = found[1].lowercased()
            if name.isEmpty {
                let isFirst = has("\(multiple)[^.]*\(factor)", found[0])
                var problem = Problem(kind: .worded(question: "the HCF and the LCM", answers: isFirst ? [line("LCM", "\(lcm)"), line("HCF", "\(hcf)")] : [line("HCF", "\(hcf)"), line("LCM", "\(lcm)")]), text: "", usesDecimals: false)
                problem.lead = lead
                return problem
            }
            let (sum, value) = name.contains("difference") ? ("\(lcm) − \(hcf)", lcm - hcf) : name.contains("sum") ? ("\(hcf) + \(lcm)", hcf + lcm) : ("\(hcf) × \(lcm)", hcf * lcm)
            return NumberWords.told(name, "\(value)", lead + [Step(name.contains("difference") ? "Take one from the other" : name.contains("sum") ? "Add them" : "Multiply them", "The HCF is \(hcf) and the LCM is \(lcm).", [line(sum, "\(value)")])
                .hinted(name.contains("difference") ? "Take the HCF from the LCM" : name.contains("sum") ? "Add the HCF and the LCM" : "Multiply the HCF by the LCM", "First multiply out the primes for each of them.")])
        }
        // Each of them called by a letter, and a sum with the letters.
        guard let one = rest.take(#"\b(?:the )?\#(factor) of \#(list) is (?-i:([a-zA-Z]))\b[.,]?(?: and)?"#), let two = rest.take(#"\b(?:the )?\#(multiple) of (?:\#(list)|(these(?: two| three)? numbers|them|the same (?:two |three )?numbers)) is (?-i:([a-zA-Z]))\b[.,]?"#), one[2] != two[3],
              two[1].isEmpty || Set(numbers(two[1])) == Set(numbers(one[1])), let (hcf, lcm, lead) = worked(numbers(one[1])),
              let asked = rest.take(#"\#(PercentWords.ask)(?: the value of)? ([a-zA-Z0-9 ×÷+*/()-]+?)[.?]?$"#), !rest.has(#"[a-z\d]{2}"#), let sum = Parser.expression(asked[1]), Set(sum.symbols) == [one[2], two[3]] else { return nil }
        let put = sum.substituting(one[2], with: .integer(hcf)).substituting(two[3], with: .integer(lcm))
        guard let value = put.evaluate(), let exact = RoundedNumber.exact(value) else { return nil }
        return NumberWords.told(asked[1], NumberWords.written(exact), lead + [Step("Put them in", "\(one[2]) = \(hcf) and \(two[3]) = \(lcm).", [line(asked[1].replacingOccurrences(of: one[2], with: "\(hcf)").replacingOccurrences(of: two[3], with: "\(lcm)"), NumberWords.written(exact))])
            .hinted("Now work out \(asked[1])", "\(one[2]) is the HCF and \(two[3]) is the LCM. Multiply out the primes for each of them first.")])
    }

    // MARK: A part of a number, compared

    /// "40% of a number is 12 more than 25% of the number", "3/4 of a number is 5 less than 20".
    private static func partOfNumber(_ given: NumberQuestion) -> Problem? {
        guard !given.form.isRounded, given.text.contains("umber"), let found = groups(#"^(?:given that )?(\d+/\d+|\d+(?:\.\d+)?%) of (?:a|the|my|her|his|some) (?:certain )?number is (\d+(?:\.\d+)?) (more|greater|bigger|larger|less|fewer|smaller) than (?:(\d+/\d+|\d+(?:\.\d+)?%) of (?:the|this|that|it|my|her|his)(?: same)?(?: number)?|(\d+(?:\.\d+)?))[.,;]? \#(PercentWords.ask) (?:the |my |her |his |this )?(?:original )?number[.?]?$"#, in: given.text),
              let part = NumberWords.size(found[1]), let gap = Rational.parse(found[2]), part.numerator > 0, gap.numerator > 0 else { return nil }
        let isMore = has("^(?:more|greater|bigger|larger)$", found[3])
        if found[4].isEmpty {
            guard let other = Rational.parse(found[5]), let there = isMore ? other + gap : other - gap, there.numerator > 0, let number = there / part else { return nil }
            return NumberWords.told("the number", NumberWords.written(number), [Step("Find what \(found[1]) of it is", "\(found[2]) \(found[3]) than \(found[5]).", [line("\(found[5]) \(isMore ? "+" : "−") \(found[2])", NumberWords.written(there))]).hinted(nil, isMore ? "“\(found[3]) than” means add it on." : "“\(found[3]) than” means take it away."), Step("Undo the \(found[1].contains("%") ? "percentage" : "fraction")", "Divide by \(found[1]).", [line("\(NumberWords.written(there)) ÷ \(NumberWords.written(part))", NumberWords.written(number))])])
        }
        guard let other = NumberWords.size(found[4]), let left = isMore ? part - other : other - part, left.numerator > 0, let number = gap / left else { return nil }
        let isPercent = found[1].contains("%") && found[4].contains("%"), share = isPercent ? "\(NumberWords.written((left * Rational(100))!))%" : NumberWords.written(left)
        return NumberWords.told("the number", NumberWords.written(number), [Step("Take one part from the other", "They're parts of the same number, and the difference between them is \(found[2]).", [line(isMore ? "\(found[1]) − \(found[4])" : "\(found[4]) − \(found[1])", share)]), Step("Undo it", "\(share) of the number is \(found[2]), so divide.", [line("\(found[2]) ÷ \(NumberWords.written(left))", NumberWords.written(number))]).hinted("Divide to get back to the number", "That part of the number is \(found[2]), so divide \(found[2]) by the part.")])
    }

    // MARK: A sum written another way

    /// "Write 1/2 + 1/5 as a percentage", "Work out 3/8 + 0.25. Give your answer as a percentage" with one number for each piece.
    private static func sumAs(_ given: NumberQuestion) -> Problem? {
        guard given.text.contains("ercentage"), let found = groups(#"^(?:write|express|give|work out|calculate|find|what is) (\(?\d[\d/. +×÷*()−-]*\d\)?) as a percentage(?: of (\d+(?:\.\d+)?))?[.?]?$"#, in: given.text), has(#"\d ?[+×÷*−-] ?[\d(]"#, found[1]), !has(#"\d \d"#, found[1]) || has(#"\d \d+/\d"#, found[1]),
              let sum = Parser.expression(found[1]), sum.symbols.isEmpty, let value = sum.evaluate().flatMap({ RoundedNumber.exact($0) }), value.numerator > 0 else { return nil }
        var steps = [Step("Work out the sum", "Brackets first, then × and ÷, then + and −.", [line(NumberWords.neat(found[1]), Format.number(.exact(value)))])], share = value
        if !found[2].isEmpty {
            guard let whole = Rational.parse(found[2]), whole.numerator > 0, let part = value / whole else { return nil }
            steps.append(Step("Write it out of \(found[2])", "Put it over \(found[2]), which means divide by \(found[2]).", [line("\(Format.number(.exact(value))) ÷ \(found[2])", Format.number(.exact(part)))]))
            share = part
        }
        guard let percent = share * Rational(100) else { return nil }
        steps.append(Step("Multiply by 100", "A percentage is how many hundredths there are.", [line("\(Format.number(.exact(share))) × 100", "\(NumberWords.longhand(.exact(percent)))%")]))
        guard let answer = NumberWords.answer(.exact(percent), .percent, given.form, steps: &steps) else { return nil }
        return NumberWords.told("the sum as a percentage", answer, steps)
    }
}

extension Expr {
    /// A fraction of whole numbers, or anything between 0 and 1: where a percentage is added to it, both are numbers written their own way ("1/4 + 20%"), not an amount going up.
    var isPartOfOne: Bool {
        guard symbols.isEmpty, let size = evaluate(), size > 0 else { return false }
        if size < 1 { return true }
        guard size != size.rounded(), case .multiply(let factors) = self, factors.count == 2, factors[0].number?.integer != nil, case .power(let bottom, .minusOne) = factors[1] else { return false }
        return bottom.number?.integer != nil
    }
}
