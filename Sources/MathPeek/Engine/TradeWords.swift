import Foundation

/// Buying and selling: so many bought for so much, some sold at one price and the rest at another. The profit, and what
/// percentage of the cost that is. Every one that's bought has to be accounted for.
enum TradeWords {
    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static func said(_ value: Rational, _ unit: NumberWords.Unit = .money) -> String { NumberWords.said(value, unit) }

    /// "Jo buys 20 mugs for £45. She sells 12 of them for £4 each and the rest for £2.50 each. Work out her percentage profit."
    static func problem(_ given: NumberQuestion) -> Problem? {
        guard has(#"\b(?:buys|bought|pays|paid)\b"#, given.text), has(#"\b(?:sells|sold|sell)\b"#, given.text), has(#"\bprofit\b|\bloss\b|\bhow much money\b"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        var rest = Telling(question.text)
        let price = #"(£\d+(?:\.\d+)?|\d+(?:\.\d+)?p)"#
        func pounds(_ text: String) -> Rational? { text.hasSuffix("p") ? Rational.parse(String(text.dropLast())).flatMap { $0 / Rational(100) } : NumberWords.size(text) }
        guard let bought = rest.take(#"\b(?:buys|bought|pays \#(price) for|paid \#(price) for) (?:a (?:box|pack|bag|crate|tray|case|set|batch) of )?(\d+) ([a-z][a-z-]*(?: (?!for\b|at\b|costing\b)[a-z]+)?)(?:(?: for| at| costing) (?:a total (?:cost |price )?of |a cost of )?\#(price)( each| per [a-z]+)?)?(?: (?:in total|altogether))?"#, leaving: "¤"), let count = Rational.parse(bought[3]), count.numerator > 0,
              let paid = pounds(bought[1] + bought[2] + bought[5]), bought[5].isEmpty != (bought[1] + bought[2]).isEmpty, let cost = bought[6].isEmpty ? paid : paid * count else { return nil }
        var left = count, income = Rational(0), sales: [MathLine] = []
        // "5 of the apples are bad": those can't be sold.
        if let bad = rest.take(#"\b(\d+) (?:of (?:them|the [a-z]+)|[a-z]+) (?:are|were|is|was|get|got) (?:broken|damaged|bad|rotten|stolen|lost|cracked)\b"#), let n = Rational.parse(bad[1]) { guard let good = count - n, good.numerator > 0 else { return nil }; left = good }
        // Each lot that's sold, with its price for one.
        let all = #"(?:all (?:of )?(?:the |them|these)?(?: ?[a-z]+)?|the [a-z]+|them(?: all)?|each (?:one|of them|[a-z]+)|every [a-z]+)"#
        while let found = rest.take(#"(?:\b(?:he|she|they|[A-Z][a-z]+) )?(?:then )?\b(?:sells|sold|and|,)? ?(?:(?:(\d+/\d+|\d+(?:\.\d+)?%|half|\d+)(?: of (?:the |them|these|his |her )?(?:[a-z]+(?= (?:for|at)))?| [a-z]+)?)|(the (?:rest|remaining|others?)(?: \d+)?(?: of (?:the [a-z]+|them))?(?: [a-z]+)?)|(\#(all)))(?: are sold| were sold)?(?: for| at)(?: a price of)? \#(price)( each| per [a-z]+)?(?=[.,]| and|$)"#) {
            guard let each = pounds(found[4]) else { return nil }
            let number: Rational
            if !found[1].isEmpty {
                if let whole = Int(found[1]) { number = Rational(whole) } else { guard let part = found[1].lowercased() == "half" ? Rational.make(1, 2) : NumberWords.size(found[1]), let size = part * count, size.isInteger else { return nil }; number = size }
            } else { number = left; if !found[2].isEmpty, let n = groups(#"(\d+)"#, in: found[2])?[1] { guard Rational.parse(n) == left else { return nil } } }
            // (A price for all of them together, only where it's plain that it is.)
            let isEach = !found[5].isEmpty || has(#"^each|^every"#, found[3])
            guard number.numerator > 0, let after = left - number, after.numerator >= 0, isEach || !found[3].isEmpty && !has("^each|^every", found[3]), let money = isEach ? number * each : each, let sum = income + money else { return nil }
            sales.append(line(isEach ? "\(NumberWords.written(number)) × \(said(each))" : "all \(NumberWords.written(number))", said(money)))
            left = after; income = sum
        }
        // The rest that can't be sold.
        if left.numerator > 0, rest.take(#"\b(?:and )?(?:(?:he|she|they) )?(?:gives|gave|throws|threw) (?:away )?(?:the rest|the others?|the remaining [a-z]+)(?: away)?\b"#) != nil { left = Rational(0) }
        if left.numerator > 0, rest.take(#"\b(?:the rest|the others?|the remaining [a-z]+|\d+ of them|\d+ [a-z]+) (?:are|were|is|was|get|got) (?:broken|thrown away|given away|not sold|unsold|damaged|bad|lost|rotten|eaten)"#) != nil { left = Rational(0) }
        guard !sales.isEmpty, left.isZero, let last = NumberQuestion.sentences(rest.text).last, let asked = groups(#"(?:\#(PercentWords.ask)|how much) [^.?]*[.?]?$"#, in: last)?[0], !has(#"\d"#, asked) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ")
        guard !rest.has(#"[\d%£]"#), rest.isSpent(allowing: "then|sells|sold|all|each"), let gain = income - cost, !gain.isZero else { return nil }
        let isUp = gain.numerator > 0, size = isUp ? gain : gain.negated
        var steps = [Step("Find what they're sold for", "", sales + (sales.count > 1 ? [line("Altogether", said(income))] : []))]
        if !bought[6].isEmpty { steps.insert(Step("Find what they cost", "", [line("\(NumberWords.written(count)) × \(said(paid))", said(cost))]), at: 0) }
        steps.append(Step(isUp ? "Take off what they cost" : "Compare it with what they cost", "", [line(isUp ? "\(said(income)) − \(said(cost))" : "\(said(cost)) − \(said(income))", said(size))]))
        // (Asked for a profit where there's a loss, or the other way: something was misread.)
        guard has(#"\bprofit\b"#, asked) && isUp || has(#"\bloss\b"#, asked) && !isUp, !(has(#"\bper cent|\bpercentage\b|%"#, asked) && has(#"\beach\b"#, asked)), !has(#"\beach\b|\bper\b"#, asked) else { return nil }
        if has(#"\bpercentage\b"#, asked) {
            guard let percent = (size / cost).flatMap({ $0 * Rational(100) }) else { return nil }
            steps.append(Step("Write it out of the cost", "A percentage profit is always out of what was paid.", [line("\(NumberWords.said(size)) ÷ \(NumberWords.said(cost)) × 100", NumberWords.longhand(.exact(percent)) + "%")]))
            guard let answer = NumberWords.answer(.exact(percent), .percent, question.form, steps: &steps) else { return nil }
            return NumberWords.told("the percentage \(isUp ? "profit" : "loss")", answer, steps)
        }
        guard let answer = NumberWords.answer(.exact(size), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told("the \(isUp ? "profit" : "loss")", answer, steps)
    }
}
