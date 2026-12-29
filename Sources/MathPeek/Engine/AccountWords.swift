import Foundation

/// Two banks or accounts set side by side: each one's interest is worked out over the same time on the
/// same amount, then the better is named, or how much better it is.
enum AccountWords {
    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }

    private struct Account { var name: String, isSimple: Bool, rates: [Rational], end: Rational, start: Rational }

    static func problem(_ given: NumberQuestion) -> Problem? {
        guard given.text.contains("%"), has(#"\binterest\b"#, given.text), has(#"\b(?:which|how much more|difference|better)\b"#, given.text), has(#"\b(?:banks?|accounts?|societ|schemes?|plans?|investments?|savers?)\b"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        let text = question.text
        // Each one's name, where what it pays is told.
        let name = #"((?-i:(?:the )?(?:[A-Z][a-z]+ )+(?:Bank|Account|Savings?|Saver|Society|Investments?|Trust)|(?:[Tt]he )?(?:Bank|Account|Plan|Scheme|Investment|Option|bank|account) [A-Z1-3]|(?:[A-Z][a-z]+)))(?: (?:pays|offers|gives|has|earns)|:)"#
        guard let regex = Patterns.expression(pattern: "\\b" + name) else { return nil }
        let whole = NSRange(text.startIndex..., in: text), matches = regex.matches(in: text, range: whole)
        guard matches.count == 2, let first = Range(matches[0].range, in: text), let second = Range(matches[1].range, in: text), let a = Range(matches[0].range(at: 1), in: text), let b = Range(matches[1].range(at: 1), in: text) else { return nil }
        let names = [String(text[a]), String(text[b])]
        guard names[0].lowercased() != names[1].lowercased(), !["He", "She", "It", "They", "This"].contains(where: names.contains) else { return nil }
        // What the second pays goes on to the end of its sentence (or while there are percentages).
        let tail = String(text[second.upperBound...])
        guard let last = tail.lastIndex(of: "%") else { return nil }
        let stop = tail[last...].range(of: #"\.(?= |$)|$"#, options: .regularExpression)?.lowerBound ?? tail.endIndex
        let clauses = [String(text[first.upperBound..<second.lowerBound]), String(tail[..<stop])]
        var rest = Telling(String(text[..<first.lowerBound]) + " " + String(tail[stop...]))
        // How long, and how much.
        guard let span = rest.take(#"\b(?:for|over|after|at the end of) (?:a period of |the |these )?(\d+|two|three|four|five|six|ten) years\b|\b(\d+|two|three|four|five|six|ten) years\b"#), let n = NumberQuestion.count(span[1] + span[2]), (2...30).contains(n) else { return nil }
        while let again = rest.take(#"\b(?:for|over|after|at the end of) (?:the |these |this )?(\d+|two|three|four|five|six|ten) years\b"#) { guard NumberQuestion.count(again[1]) == n else { return nil } }
        guard let asked = NumberQuestion.sentences(rest.text).last, !has(#"\d"#, asked) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ")
        guard let amount = rest.takeAmount(), amount.unit.isMoney, !rest.has(#"[\d%]"#), !rest.has(#"\b(?:tax|withdraws?|fee|each year|per month|adds)\b"#), rest.isSpent(allowing: "interest|compound|simple|both|same|each|two|one|either|which") else { return nil }
        let general = rest.text, isAllSimple = has(#"\bsimple\b"#, general), isAllCompound = has(#"\bcompound\b"#, general)
        var accounts: [Account] = []
        for (name, clause) in zip(names, clauses) {
            guard let rates = rates(clause, n) else { return nil }
            let isSimple = has(#"\bsimple\b"#, clause), isCompound = has(#"\bcompound\b"#, clause)
            // (A rate that changes after the first year is only ever compound, where the other one is.)
            let isBySteps = Set(rates).count > 1 && has(#"\bcompound\b"#, text) && !has(#"\bsimple\b"#, text)
            guard isSimple != isCompound || isBySteps || !isSimple && isAllSimple != isAllCompound else { return nil }
            let simple = isSimple || !isCompound && isAllSimple
            guard !simple || Set(rates).count == 1 else { return nil }
            var end = amount.value
            for rate in rates { guard let gain = (simple ? amount.value : end) * rate, let next = (gain / Rational(100)).flatMap({ end + $0 }) else { return nil }; end = next }
            accounts.append(Account(name: name.replacingOccurrences(of: "^the ", with: "", options: .regularExpression), isSimple: simple, rates: rates, end: end, start: amount.value))
        }
        guard accounts.count == 2, accounts[0].end != accounts[1].end else { return nil }
        func pounds(_ value: Rational) -> String { NumberWords.said((value.double * 100).rounded() / 100 == value.double ? .exact(value) : .real((value.double * 100).rounded() / 100), .money) }
        var steps = accounts.map { account -> Step in
            if account.isSimple, let one = (account.start * account.rates[0]).flatMap({ $0 / Rational(100) }), let all = one * Rational(n) {
                return Step("Work out \(account.name)", "Simple interest is the same every year, so find it for one year and multiply by the number of years.", [line("\(NumberWords.written(account.rates[0]))% of \(NumberWords.said(account.start, .money)) × \(n)", NumberWords.said(all, .money)), line("\(NumberWords.said(account.start, .money)) + \(NumberWords.said(all, .money))", pounds(account.end))])
            }
            var runs: [(Rational, Int)] = []
            for rate in account.rates { let m = (rate / Rational(100)).flatMap { Rational(1) + $0 } ?? rate; if let last = runs.last, last.0 == m { runs[runs.count - 1].1 += 1 } else { runs.append((m, 1)) } }
            let product = runs.map { NumberWords.written($0.0) + ($0.1 > 1 ? NumberWords.raised($0.1) : "") }.joined(separator: " × ")
            return Step("Work out \(account.name)", "Multiply by the multiplier for each year.", [line("\(NumberWords.said(account.start, .money)) × \(product)", pounds(account.end))])
        }
        let best = accounts[0].end.double > accounts[1].end.double ? 0 : 1
        guard !has(#"\b(?:least|less|worst|lowest|smallest|not|percentage|fraction)\b"#, asked) else { return nil }
        if has(#"\b(?:how much (?:more|extra|better)|difference)\b"#, asked) {
            // "How much more does account B pay?": the one that does pay more.
            let told = names.indices.filter { has("\\b" + NSRegularExpression.escapedPattern(for: names[$0].replacingOccurrences(of: "^[Tt]he ", with: "", options: .regularExpression)) + "\\b", asked) }
            guard let gap = accounts[best].end - accounts[1 - best].end, told.count != 1 || told[0] == best || has(#"\bdifference\b"#, asked) else { return nil }
            if told.count == 2, !has(#"\bdifference\b"#, asked) { let at = told.map { (asked as NSString).range(of: names[$0].replacingOccurrences(of: "^[Tt]he ", with: "", options: .regularExpression), options: .caseInsensitive).location }; guard at[best] < at[1 - best] else { return nil } }
            steps.append(Step("Find the difference", "Take the smaller amount at the end from the larger one.", [line("\(pounds(accounts[best].end)) − \(pounds(accounts[1 - best].end))", pounds(gap))]))
            guard let answer = NumberWords.answer(.exact(gap), .money, question.form, steps: &steps) else { return nil }
            return NumberWords.told("how much more", answer, steps)
        }
        guard has(#"\b(?:which|better|best)\b"#, asked), !has(#"\bhow much\b"#, asked) else { return nil }
        // (To the penny they may come to the same.)
        guard pounds(accounts[0].end) != pounds(accounts[1].end) else { return nil }
        steps.append(Step("Compare them", "\(accounts[best].name) has more at the end.", [MathLine(.symbol(pounds(accounts[best].end)), .symbol(pounds(accounts[1 - best].end)), relation: ">")]))
        return NumberWords.told("the one that pays more", accounts[best].name, steps)
    }

    /// The rate for each of the years: "3% per annum", "4% for the first year and 2% for each extra year".
    private static func rates(_ clause: String, _ n: Int) -> [Rational]? {
        var rest = Telling(clause)
        let r = #"(\d+(?:\.\d+)?)%(?: (?:per annum|per year|a year|each year|p\.?a\.?))?(?: (?:simple |compound )?interest)?(?: (?:per annum|per year|a year|each year|p\.?a\.?))?"#
        let count = clause.filter { $0 == "%" }.count
        if count == 1 {
            guard let found = rest.take(r), let rate = Rational.parse(found[1]), !rest.has(#"\d"#), rest.isSpent(allowing: "interest|simple|compound|each|every|per"), !rest.has(#"\b(?:first|month|monthly|week|day|bonus|then|after)\b"#) else { return nil }
            return Array(repeating: rate, count: n)
        }
        guard count == 2 else { return nil }
        let extra = #"(?:(?:each|every|all|the|any|of) )*(?:extra|other|further|following|subsequent|remaining|additional|next|more|later) years?(?: after that)?|(?:each|every) year after (?:that|this|the first(?: year)?)|(?:each|every) year (?:afterwards|thereafter|after)"#
        guard let start = rest.take(#"\b\#(r) (?:for|in|during) the first (?:(two|three|2|3) years|year)"#) ?? rest.take(#"\b(?:for|in|during) the first (?:(two|three|2|3) years|year),? (?:it (?:pays|is) )?\#(r)"#) else { return nil }
        let isRateFirst = Rational.parse(start[1]) != nil && start[1].count > 0 && has(#"^\d+(?:\.\d+)?%"#, start[0]), one = Rational.parse(isRateFirst ? start[1] : start[2]), many = isRateFirst ? start[2] : start[1]
        guard let one, let years = many.isEmpty ? 1 : NumberQuestion.count(many), years < n else { return nil }
        guard let then = rest.take(#"\b\#(r) (?:for|in|during) (?:\#(extra))"#) ?? rest.take(#"\b\#(r) (?:after that|afterwards|thereafter|\#(extra))"#), let other = Rational.parse(then[1]), !rest.has(#"[\d%]"#), rest.isSpent(allowing: "then|interest|compound|simple|after|per|each") else { return nil }
        return Array(repeating: one, count: years) + Array(repeating: other, count: n - years)
    }
}
