import Foundation

/// A whole split into fractions and percentages of it: who walks to school and who comes by bus,
/// what's left after the rent, a tank that's 5/8 full, how many pieces a rope makes. Each part has
/// the words that name it, and so has the rest; what's asked for is matched to one of them.
enum ShareWords {
    typealias Unit = NumberWords.Unit

    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func every(_ pattern: String, in text: String) -> [[String]] { NumberQuestion.every(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static func said(_ value: Rational, _ unit: Unit = .none) -> String { NumberWords.said(value, unit) }
    private static let ask = PercentWords.ask

    static func problem(_ given: NumberQuestion) -> Problem? {
        guard has(#"\d/\d|%|\b(?:half|thirds?|quarters?|fifths?)\b|\d\.\d"#, given.text) else {
            // (Whole numbers, but still so many of a size taken away: "4 pieces each 80 cm long".)
            guard has(#"\b(?:pieces|lengths|strips|glasses|cups|slices|sections|bags)\b"#, given.text), has(#"\b(?:left|remain\w*)\b"#, given.text) else { return nil }
            var question = given
            question.takeAccuracy()
            return takenOff(question)
        }
        var question = given
        question.text = numbered(question.text)
        question.takeAccuracy()
        for kind in [ofNumber, full, pieces, takenOff, twoGroups, split] { if let problem = kind(question) { return problem } }
        return StageWords.problem(given)
    }

    /// "a quarter of the", "two thirds": as numbers.
    static func numbered(_ input: String) -> String {
        guard has(#"\b(?:half|thirds?|quarters?|fifths?)\b"#, input) else { return input }
        var text = input
        for (word, bottom) in [("half", 2), ("third", 3), ("quarter", 4), ("fifth", 5)] {
            text = text.replacingOccurrences(of: "\\b(?:a|one|1) \(word)(?= (?:of|are|is|were|was|on|full)\\b)", with: "1/\(bottom)", options: [.regularExpression, .caseInsensitive])
            if word == "half" { text = text.replacingOccurrences(of: "\\bhalf (?=(?:of|the|are|full|his|her|their)\\b)", with: "1/2 ", options: [.regularExpression, .caseInsensitive]) }
            for (count, top) in [("two", 2), ("three", 3), ("four", 4)] where top < bottom {
                text = text.replacingOccurrences(of: "\\b\(count)[ -]\(word)s\\b", with: "\(top)/\(bottom)", options: [.regularExpression, .caseInsensitive])
            }
        }
        return text
    }

    private static let share = #"(?:\d+/\d+|\d+(?:\.\d+)?%)"#

    // MARK: A part of a number

    /// "15% of x is 27. Work out x", "2/3 of a number is 24. Work out 5/6 of the number."
    private static func ofNumber(_ question: NumberQuestion) -> Problem? {
        let thing = #"(?:a number|an amount|the number|(?-i:[a-z])|a sum of money|a length)"#
        guard let found = groups(#"^(\#(share)) of (\#(thing)) (?:is|=|equals) (£?\d+(?:\.\d+)?)[.,]? (?:\#(ask)) (?:the )?(?:value of )?(?:(\#(share)) of )?(?:the )?(?:(?:original )?number|amount|it|this number|(?-i:[a-z])|sum(?: of money)?|length)[.?]?$"#, in: question.text),
              let first = NumberWords.size(found[1]), first.numerator > 0, let part = NumberWords.size(found[3]), let whole = part / first else { return nil }
        let unit: Unit = found[3].hasPrefix("£") ? .money : .none
        var steps = [Step("Divide to find the whole", first.numerator == 1 && found[1].contains("/") ? "It's \(first.denominator) times as much." : "Dividing by \(found[1]) goes back to all of it.", [line("\(found[3]) ÷ \(found[1].contains("%") ? NumberWords.written(first) : "(\(found[1]))")", said(whole, unit))])]
        var value = whole
        if !found[4].isEmpty {
            guard let second = NumberWords.size(found[4]), let wanted = whole * second else { return nil }
            value = wanted
            steps.append(Step("Find \(found[4]) of it", NumberWords.ofWay(found[4]), [line("\(found[4]) × \(said(whole, unit))", said(value, unit))]))
        }
        guard let answer = NumberWords.answer(.exact(value), unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told("the number", answer, steps)
    }

    // MARK: How full it is

    /// "A tank is 5/8 full. It contains 45 litres of water. How much does the tank hold when full?"
    private static func full(_ question: NumberQuestion) -> Problem? {
        guard has(#"\bfull\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        guard let found = rest.take(#"\b(\#(share)) full(?: of [a-z]+)?\b"#, leaving: "¶"), let portion = NumberWords.size(found[1]), portion.numerator > 0, portion.double < 1, let amount = rest.takeAmount(), !rest.has(#"[\d%]"#),
              case .measure = amount.unit else { return nil }
        guard let asked = rest.take(#"(?:\#(ask)|how much (?:more )?|how many (?:more )?)[^.?§]*[.?]?$"#)?[0] else { return nil }
        // Told what's in it, or what it holds.
        let isAll = rest.has(#"\b(?:holds?|capacity|can hold)\b[^.?§]*§(?! of [a-z]+ (?:in|at))|§[^.?]*\bwhen (?:it is |it's )?full\b"#), isIn = rest.has(#"\b(?:contains?|has|have|there (?:is|are)|is now|holds)\b[^.?§]*§"#) && !rest.has(#"\bwhen (?:it is |it's )?full\b|\bcapacity\b"#)
        let asksAll = has(#"\bcapacity\b|\bwhen (?:it is |it's |the [a-z ]+ is )?(?:completely )?full\b|\bhold\b"#, asked), asksMore = has(#"\b(?:more|needed to fill|to fill)\b"#, asked)
        guard rest.isSpent(allowing: "now|when"), isAll != isIn else { return nil }
        let unit = amount.unit
        var steps: [Step], value: Rational
        if isIn, !asksMore, asksAll {
            guard let whole = amount.value / portion else { return nil }
            value = whole
            steps = [Step("Divide to find the whole", portion.numerator == 1 ? "\(found[1]) of it is \(said(amount.value, unit)), so all of it is \(portion.denominator) times that." : "\(said(amount.value, unit)) is \(found[1]) of all it holds.", [line("\(said(amount.value, unit)) ÷ \(found[1])", said(whole, unit))])]
        } else if isAll || asksMore {
            guard let all = isAll ? amount.value : amount.value / portion, let there = all * portion, let more = all - there, asksMore || !asksAll else { return nil }
            value = asksMore ? more : there
            steps = isAll ? [Step("Find how much is in it", NumberWords.ofWay(found[1]), [line("\(found[1]) × \(said(all, unit))", said(there, unit))])] : [Step("Find how much it holds", "\(said(amount.value, unit)) is only \(found[1]) of it, so divide by that part.", [line("\(said(amount.value, unit)) ÷ \(found[1])", said(all, unit))])]
            if asksMore { steps.append(Step("Take it from the whole", "The rest is what's still needed to fill it.", [line("\(said(all, unit)) − \(said(there, unit))", said(more, unit))])) }
        } else { return nil }
        guard let answer = NumberWords.answer(.exact(value), unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told(asksMore ? "how much more it needs" : isIn ? "how much it holds" : "how much is in it", answer, steps)
    }

    // MARK: How many pieces

    /// "A rope is 6 3/4 m long. It is cut into pieces of length 3/8 m. How many pieces are there?", "How many 3/8 litre glasses can be filled from a 2 1/4 litre bottle?"
    private static func pieces(_ question: NumberQuestion) -> Problem? {
        guard has(#"\bhow many\b"#, question.text), has(#"\bcut|\bfill|\bpour|\bpieces?\b|\blengths\b|\bpacked\b|\bmade from\b|\bput into\b"#, question.text), !question.form.isRounded else { return nil }
        var rest = Telling(question.text)
        let text = question.text
        let amounts = rest.takeAmounts()
        guard amounts.count == 2, !rest.has(#"[\d%/]"#), case .measure = amounts[0].unit, case .measure = amounts[1].unit, let (a, b) = PercentWords.same(amounts[0], amounts[1]), a.numerator > 0, b.numerator > 0, a != b else { return nil }
        guard let asked = groups(#"\bhow many (?:full |complete |whole |such |of these )?(?:§ )?(?:pieces|lengths|glasses|cups|bottles|jugs|bags|bowls|mugs|boxes|portions|servings|jars|tins|strips|parts|cans|tubs|doses|of them)\b[^.?]*[.?]?$"#, in: rest.text)?[0], !has(#"\bleft\b|\bmore\b"#, asked) else { return nil }
        // The smaller one is a piece, and it has to be said of a piece: "each piece is 3/8 m", "a glass holds", "pieces of length".
        guard rest.isSpent(allowing: #"each|every|equal|same|given|from|how|many|one"#), !has(#"\b(?:waste|wasted|gap|left over|lost)\b"#, text) else { return nil }
        let (big, small, long, short) = a.double > b.double ? (a, b, amounts[0], amounts[1]) : (b, a, amounts[1], amounts[0])
        guard let count = big / small else { return nil }
        let whole = count.numerator / count.denominator
        guard whole >= 2 else { return nil }
        var steps: [Step] = []
        if long.unit != short.unit { steps.append(Step("Use the same unit", "", [line(long.said, said((big / (a.double > b.double ? unitSize(short) : unitSize(short)))!, short.unit))])) }
        steps.append(Step("Divide the whole by one piece", has("/", short.said) ? "Dividing by a fraction is multiplying by it turned upside down." : "", [line("\(long.said) ÷ \(short.said)", NumberWords.said(count))]))
        if !count.isInteger { steps.append(Step("Only whole ones count", "There isn't enough for another.", [])) }
        return NumberWords.told("how many", "\(whole)", steps)
    }
    /// "2/5 of the 45 cars are red. 1/3 of the red cars are new. How many new red cars are there?"
    private static func nested(_ parts: [Part], _ amount: Telling.Amount?, _ isAll: Bool, _ hasRest: Bool, _ asked: String, _ form: NumberQuestion.Form) -> Problem? {
        guard parts.count == 2, parts[1].isOfLast, !hasRest, let both = parts[0].share * parts[1].share else { return nil }
        let inner = parts[1].label.subtracting(parts[0].label), said = words(asked), isShare = has(#"\b(?:what|which|the) (?:fraction|percentage)\b"#, asked)
        // The ones in both: named by what the second part is.
        guard !inner.isEmpty, !inner.isDisjoint(with: said), !has(#"\bnot\b|n't\b|\b(?:more|less|fewer|than|left|other|rest|ratio|difference)\b"#, asked) else { return nil }
        var form = form, steps = [Step("Multiply the two parts", "It's \(parts[1].said) of \(parts[0].said).", [line("\(parts[0].said) × \(parts[1].said)", Format.number(.exact(both)))])]
        if isShare {
            guard amount == nil || isAll, !has(#"\bof the (?!\w+ (?:is|are)\b)"#, asked) || said.isDisjoint(with: parts[0].label) else { return nil }
            if has("percentage", asked) {
                guard let percent = both * Rational(100), let answer = NumberWords.answer(.exact(percent), .percent, form, steps: &steps) else { return nil }
                return NumberWords.told("that part", answer, steps)
            }
            form.isFraction = true
            guard let answer = NumberWords.answer(.exact(both), .none, form, steps: &steps) else { return nil }
            return NumberWords.told("that part", answer, steps)
        }
        guard let amount, isAll, let first = amount.value * parts[0].share, let value = first * parts[1].share else { return nil }
        steps = [Step("Find the first part", NumberWords.ofWay(parts[0].said), [line("\(parts[0].said) × \(self.said(amount.value, amount.unit))", self.said(first, amount.unit))]), Step("Find \(parts[1].said) of that", NumberWords.ofWay(parts[1].said), [line("\(parts[1].said) × \(self.said(first, amount.unit))", self.said(value, amount.unit))])]
        guard let answer = NumberWords.answer(.exact(value), amount.unit, form, steps: &steps) else { return nil }
        return NumberWords.told("that part", answer, steps)
    }

    private static func unitSize(_ amount: Telling.Amount) -> Rational {
        if case .measure(let name) = amount.unit, let unit = NumberQuestion.unit(name) { return unit.size }
        return Rational(1)
    }

    /// "A plank is 3 1/2 m long. Tom cuts off 1 3/4 m. How much of the plank is left?": amounts with fractions in them, taken away.
    private static func takenOff(_ question: NumberQuestion) -> Problem? {
        guard has(#"\b(?:left|remains?|remaining)\b"#, question.text), has(#"\b(?:cuts?|cut off|uses?|used|pours?|poured|eats?|ate|drinks?|drank|removes?|removed|gives?|gave|saws?|takes?|took|sells?|sold|fills?|filled)\b"#, question.text), !question.text.contains("%") else { return nil }
        var rest = Telling(question.text)
        guard let asked = rest.take(#"(?:how much|how long|what length|what weight|what|\#(ask)) [^.?§\d]*\b(?:left|remains?|remaining)\b[^.?\d]*[.?]?$"#)?[0], !has(#"\b(?:fraction|percentage)\b"#, asked) else { return nil }
        // "3 pieces each 45 cm long": all of them go.
        var many: [MathLine] = []
        while let found = rest.take(#"\b(\d+|two|three|four|five|six) (?:equal |identical )?(?:pieces|lengths|strips|glasses|cups|slices|sections|bags)(?:,? (?:each|that are|which are|of length|of))* (\d+(?:\.\d+)?|\d+/\d+|\d+ \d+/\d+) ?(\#(NumberQuestion.unitWord))\b(?: (?:long|each|in length))*"#, leaving: "‡") {
            guard let n = NumberQuestion.count(found[1]), n > 1, let one = NumberWords.size(found[2]), let all = one * Rational(n), NumberWords.stops(all) else { return nil }
            many.append(line("\(n) × \(said(one, .measure(found[3])))", said(all, .measure(found[3]))))
            rest.text = rest.text.replacingOccurrences(of: "‡", with: "\(NumberWords.written(all)) \(found[3])")
        }
        let amounts = rest.takeAmounts()
        guard (2...4).contains(amounts.count), !rest.has(#"[\d/]"#), let first = amounts.first, case .measure = first.unit, rest.isSpent(allowing: "then|takes?|took|and|gives?|gave|sold|sells?|also|one|another|a"), !rest.has(#"\b(?:each|every|half|pieces|times)\b"#) else { return nil }
        // The first is what there was: said to be how long or heavy it is.
        guard groups(#"^[^.§]*\b(?:is|was|has|had|contains?|holds?|of|weighs?|buys|bought)\b[^.§]*§"#, in: rest.text) != nil, !has(#"^[^.§]*\b(?:cuts?|uses?|used|pours?|eats?|drinks?)\b[^.§]*§"#, rest.text) else { return nil }
        var left = first.value, sizes: [Rational] = []
        for one in amounts.dropFirst() {
            guard let (a, b) = PercentWords.same(first, one), a.numerator > 0, let size = (b / a).flatMap({ $0 * first.value }), let after = left - size, after.numerator > 0 else { return nil }
            sizes.append(size); left = after
        }
        var steps = (many.isEmpty ? [] : [Step("Find how much that is altogether", "Multiply the amount for one by how many there are.", many)]) + [Step("Take off what's gone", amounts.contains { $0.unit != first.unit } ? "Use the same unit for them all first." : "Start with what there was, and take away each amount that went.", [line(([first.value] + sizes).map { said($0, first.unit) }.joined(separator: " − "), said(left, first.unit))])]
        // (Fractions in, fraction out.)
        var form = question.form
        if !form.isRounded, !form.isDecimal, amounts.contains(where: { $0.said.contains("/") }) { form.isMixed = true; form.isFraction = left.double < 1 }
        guard let answer = NumberWords.answer(.exact(left), first.unit, form, steps: &steps) else { return nil }
        return NumberWords.told("what's left", answer, steps)
    }

    /// "There are 24 boys and 16 girls in a club. 1/4 of the boys and 1/8 of the girls wear glasses. How many of the children wear glasses?": a different part of each of two groups.
    private static func twoGroups(_ question: NumberQuestion) -> Problem? {
        var rest = Telling(question.text)
        guard let found = rest.take(#"\b(?:there are |has |contains |of |with |are )?(\d+) ([a-z]+(?: (?!and\b)[a-z]+)?) and (\d+) ([a-z]+(?: (?!in\b|at\b|on\b|and\b|are\b|go\b|who\b|take\b)[a-z]+)?)(?=[ .,])"#), let a = Rational.parse(found[1]), let b = Rational.parse(found[3]) else { return nil }
        let names = [words(found[2]).subtracting(words(found[4])), words(found[4]).subtracting(words(found[2]))]
        guard !names[0].isEmpty, !names[1].isEmpty else { return nil }
        // Each one's part: "1/4 of the boys and 1/8 of the girls wear glasses", or a sentence for each saying the same.
        var shares: [(size: Rational, said: String)?] = [nil, nil], doing: [Set<String>] = []
        let each = #"(\#(share)) of the ([a-z]+(?: (?!and\b|are\b|is\b|have\b|has\b|wear|go|walk|play|like|can\b|study|were\b|was\b|had\b|own|pass|travel|come|do\b|cycle|take|eat|left\b|leave)[a-z]+)?)"#
        func add(_ written: String, _ name: String) -> Bool {
            let said = words(name), at = names.indices.filter { !names[$0].isDisjoint(with: said) }
            guard at.count == 1, shares[at[0]] == nil, let size = NumberWords.size(written), size.double <= 1 else { return false }
            shares[at[0]] = (size, written)
            return true
        }
        if let both = rest.take(#"\b\#(each) and \#(each) ([a-z][^.,\d]*)[.,]"#) {
            guard add(both[1], both[2]), add(both[3], both[4]) else { return nil }
            doing = [words(both[5])]
        } else {
            guard let one = rest.take(#"\b\#(each) ([a-z][^.,\d]*?)(?:[.,]| and (?=\d))"#), let two = rest.take(#"\b\#(each) (?:also )?([a-z][^.,\d]*)[.,]"#), add(one[1], one[2]), add(two[1], two[2]) else { return nil }
            doing = [words(one[3]), words(two[3])]
        }
        // (People who leave aren't there to be counted after.)
        guard let first = shares[0], let second = shares[1], Set(doing).count == 1, let what = doing.first, !what.isEmpty, what.isDisjoint(with: ["leave", "sell", "join", "sold"]), let x = first.size * a, let y = second.size * b, x.isInteger, y.isInteger, let sum = x + y, let all = a + b, let asked = NumberQuestion.sentences(rest.text).last else { return nil }
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ")
        guard !has(#"\d"#, asked), !rest.has(#"[\d%]|\bnot\b|n't\b"#), rest.isSpent() else { return nil }
        // It has to be the same thing that's asked about, of all of them together.
        let named = words(asked), isNot = has(#"\bnot\b|n't\b"#, asked)
        guard !what.isDisjoint(with: named), names.allSatisfy({ $0.isDisjoint(with: named) }), !has(#"\b(?:more|less|fewer|difference|ratio|each|of these|of those)\b"#, asked) else { return nil }
        guard let count = isNot ? all - sum : sum else { return nil }
        var steps = [Step("Work out how many of each", NumberWords.ofWay(first.said), [line("\(first.said) × \(said(a))", said(x)), line("\(second.said) × \(said(b))", said(y))]), Step("Add them", "Put the two groups together.", [line("\(said(x)) + \(said(y))", said(sum))])]
        if isNot { steps.append(Step("Take them from everybody", "Everyone who isn't in those groups is what's left.", [line("\(said(all)) − \(said(sum))", said(count))])) }
        if has(#"\b(?:what|which|the) (?:fraction|percentage)\b"#, asked) {
            guard let part = count / all, let hundred = part * Rational(100) else { return nil }
            var form = question.form
            let isPercent = has("percentage", asked)
            steps.append(Step(isPercent ? "Write it as a percentage of all of them" : "Write it as a fraction of all of them", "There are \(said(a)) + \(said(b)) = \(said(all)) altogether.", [line("\(said(count)) ÷ \(said(all))\(isPercent ? " × 100" : "")", isPercent ? NumberWords.longhand(.exact(hundred)) + "%" : Format.number(.exact(part)))])
                .hinted(nil, "Add the two groups to see how many there are altogether, and put that on the bottom." + (isPercent ? " Then multiply by 100." : "")))
            if !isPercent { form.isFraction = true }
            guard let answer = NumberWords.answer(.exact(isPercent ? hundred : part), isPercent ? .percent : .none, form, steps: &steps) else { return nil }
            return NumberWords.told("that part of all of them", answer, steps)
        }
        guard has(#"\bhow many\b|\bnumber of\b"#, asked), let answer = NumberWords.answer(.exact(count), .count(""), question.form, steps: &steps) else { return nil }
        return NumberWords.told("how many altogether", answer, steps)
    }

    // MARK: Parts of a whole

    private struct Part { var share: Rational, said: String, label: Set<String>, isOfRest: Bool, isOfLast = false }

    private static let opposites: [Set<String>] = [["boy", "girl"], ["men", "women"], ["man", "woman"], ["male", "female"], ["adult", "children"], ["adult", "child"], ["sold", "unsold"], ["passed", "failed"], ["pass", "fail"], ["full", "empty"], ["odd", "even"], ["right-handed", "left-handed"], ["teacher", "student"], ["cat", "dog"]]
    private static let generic: Set<String> = ["how", "what", "work", "out", "find", "calculate", "number", "fraction", "percentage", "altogether", "total", "left", "remain", "remaining", "other", "rest", "all", "is", "are", "come", "go", "be", "will", "would", "he", "she", "they", "not", "did", "money", "amount", "by", "with", "as", "from", "them", "these", "those", "who", "which", "didn", "don", "doesn", "t", "people", "or", "if", "when", "write", "down", "full"]

    private static func words(_ text: String) -> Set<String> { PercentWords.words(text).subtracting(generic) }

    /// "In a class of 32 students, 3/8 walk to school and 1/4 cycle. The rest come by bus. How many come by bus?", "Jo earns £2400 a month. She spends 30% on rent and 1/4 of the remainder on
    /// food. How much is left?", "65% of the members are women. There are 91 women. How many members are there?"
    private static func split(_ question: NumberQuestion) -> Problem? {
        guard question.form.isUnknown == false, let regex = Patterns.expression(pattern: #"(?<![\d./])\#(share)(?![\d/])"#) else { return nil }
        var text = question.text.replacingOccurrences(of: #"\b[Yy]ear (?:group )?\d{1,2}\b"#, with: "the year group", options: .regularExpression)
        text = text.replacingOccurrences(of: #",? ?\b(?:a|per|each|every) (?:month|week|year|day)\b"#, with: "", options: [.regularExpression, .caseInsensitive])
        // "2/3 of what is left": of the rest.
        text = text.replacingOccurrences(of: #"\bof what(?:'s| (?:is|was|(?:he|she|they) (?:has|had|have)))? (?:left|remaining)\b"#, with: "of the rest", options: [.regularExpression, .caseInsensitive])
        // "How much does he still have?" is how much is left.
        text = text.replacingOccurrences(of: #"\b(how (?:much|many)(?: [a-z]+)? (?:does|do) [A-Za-z ]+?) still have\?"#, with: "$1 have left?", options: [.regularExpression, .caseInsensitive])
        // "In a survey of 240 people 3/5 like tea": with its comma.
        text = text.replacingOccurrences(of: #"(?i)^((?:in|of|on|at) an? [a-z ]+ (?:of|with|has|containing) \d+ [a-z]+) (?=\#(share))"#, with: "$1, ", options: .regularExpression)
        // The amount first: "2/5 of the 60 cakes are iced" is 2/5 of all of them.
        var sentences = NumberQuestion.sentences(text)
        // "There are 12 more women than men": what the difference between two of them is.
        var gap: (size: Rational, more: Set<String>, less: Set<String>)?
        if let at = sentences.dropLast().firstIndex(where: { has(#"^there (?:are|were) \d+ (?:more|fewer) [^.]* than "#, $0) }), let found = groups(#"^there (?:are|were) (\d+) (more|fewer) ([a-z ]+?) than ([a-z ]+?)(?: (?:in|on|at) (?:the|a|this) [a-z ]+)?[.]?$"#, in: sentences[at]), let size = Rational.parse(found[1]) {
            let isMore = found[2].lowercased() == "more"
            gap = (size, words(isMore ? found[3] : found[4]), words(isMore ? found[4] : found[3]))
            sentences.remove(at: at)
        }
        // "A bag contains only red and blue counters. 5/9 are red.": what isn't the one is the other.
        var pair: [Set<String>] = []
        if let at = sentences.dropLast().firstIndex(where: { !has(#"[\d%]"#, $0) && has(#"\bonly\b"#, $0) }), let found = groups(#"^[^.]*?\b(?:contains?|has|have|holds?|are|sells?)\b(?: there)? only ([a-z]+)(?: [a-z]+)? and ([a-z]+)(?: [a-z]+)*?(?: in (?:it|a [a-z]+))?[.]$"#, in: sentences[at]), sentences.count >= 3 {
            pair = [words(found[1]), words(found[2])]
            guard pair.allSatisfy({ !$0.isEmpty }), pair[0].isDisjoint(with: pair[1]) else { return nil }
            sentences.remove(at: at)
        }
        guard sentences.count >= 2, let asked = sentences.popLast(), has(#"^(?:so,? |hence,? )?(?:\#(ask)|what fraction|what percentage|how much|how many)\b"#, asked), !has(#"\d"#, asked), !sentences.contains(where: { has(#"\#(ask)|\bshow\b|\?"#, $0) }) else { return nil }
        var parts: [Part] = [], restLabel: Set<String>?, amount: Telling.Amount?, amountWords: Set<String> = [], isAll = false, isNotTold = false, base: Set<String> = []
        for sentence in sentences {
            var telling = Telling(sentence)
            // Where one part ends and the next starts: the last comma or "and" between them.
            if let found = telling.take(#"(?<=\#("(?:\\d|%) of ")(?:the|these|his|her)?) ?\b(\d+)(?= [a-z]+ )"#, leaving: ""), let size = Rational.parse(found[1]) {
                guard amount == nil else { return nil }
                amount = Telling.Amount(value: size, unit: .count(""), said: found[1], noun: "")
                isAll = true
            }
            // (A number taken out leaves a wider gap behind it.)
            let body = telling.text.replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression), whole = NSRange(body.startIndex..., in: body)
            var starts = regex.matches(in: body, range: whole).map { $0.range.location }
            if let other = Patterns.expression(pattern: #"\b(?:the )?(?:rest|remainder|others|other (?!half)[a-z]+|remaining)\b"#, options: [.caseInsensitive]) {
                for match in other.matches(in: body, range: whole) {
                    // ("1/4 of the rest" is a part of its own.)
                    let before = (body as NSString).substring(to: match.range.location)
                    if !has(#"\#(share) of $"#, before) { starts.append(match.range.location) }
                }
            }
            starts.sort()
            var cuts = [0]
            for (one, next) in zip(starts, starts.dropFirst()) {
                let between = (body as NSString).substring(with: NSRange(location: one, length: next - one))
                guard let mark = Patterns.expression(pattern: #",? (?:and|but|while|whilst|then|and then) |[,;] "#), let last = mark.matches(in: between, range: NSRange(between.startIndex..., in: between)).last else { return nil }
                cuts.append(one + last.range.location + last.range.length)
            }
            cuts.append((body as NSString).length)
            for (index, (from, to)) in zip(cuts, cuts.dropFirst()).enumerated() {
                var clause = (body as NSString).substring(with: NSRange(location: from, length: to - from))
                // An amount before a comma is told of the whole: "In a class of 32 students, 3/8 walk".
                if index == 0, starts.first.map({ $0 > 0 }) ?? true, let head = groups(#"^([^,%/]*\d[^,%/]*),"#, in: clause)?[1] {
                    var told = Telling(head)
                    guard amount == nil, let found = told.takeAmount(), !told.has(#"\d"#), told.isSpent() else { return nil }
                    amount = found; amountWords = words(told.text); isAll = true; base.formUnion(amountWords)
                    clause = String(clause.dropFirst(head.count + 1))
                }
                // "Kay reads 30 pages of a book. This is 1/5 of the book": the amount just told is that part.
                if let told = amount, !isAll, parts.isEmpty, let found = groups(#"^(?:this|that|which) (?:is|was) (?:only )?(\#(share)) of (?:the |her |his |its |their |all )*([a-z]+(?: [a-z]+){0,3})?[.]?$"#, in: clause.trimmingCharacters(in: .whitespaces)), let size = NumberWords.size(found[1]), size.double < 1 {
                    base.formUnion(words(found[2]))
                    let label = amountWords.subtracting(words(told.noun)).subtracting(base)
                    guard !label.isEmpty else { return nil }
                    parts.append(Part(share: size, said: found[1], label: label, isOfRest: false))
                    amountWords = label
                    continue
                }
                if let found = groups(#"^(.*?)(\#(share))(.*)$"#, in: clause), let size = NumberWords.size(found[2]), size.numerator > 0 {
                    var after = found[3], isOfRest = false, isOfLast = false
                    if let base = groups(#"^ of (?:the |what (?:is|was) |his |her |its |their )?(?:rest|remainder|remaining|left)\b(?: (?:money|amount|students|pupils|people|cards|sweets|cake|[a-z]+s)\b)?"#, in: after) { isOfRest = true; after = String(after.dropFirst(base[0].count)) }
                    else if let whole = groups(#"^ of (?:(?:the|a|an|his|her|its|their|these|those|them|all|my|this|some|it) ?)*(?:(?!are\b|is\b|on\b|to\b|have\b|were\b|was\b|for\b|in\b)[a-z]+)?(?: (?:in|at|of|from) (?:the|a|an|his|her|this|[a-z]+'s) [a-z]+(?! (?:the|a)\b))?"#, in: after) {
                        // "1/3 of the red cars", "1/4 of these": part of the part before.
                        let of = words(whole[0])
                        if let last = parts.last, !of.subtracting(base).isDisjoint(with: last.label) || has(#"^ of (?:these|those|them)\b"#, whole[0]) { isOfLast = true } else if parts.contains(where: { !of.subtracting(base).isDisjoint(with: $0.label) }) { return nil } else { base.formUnion(of) }
                        after = String(after.dropFirst(whole[0].count))
                    }
                    var told = Telling(after)
                    // "2/5 are sheep, which is 48": an amount in the same breath is beyond this.
                    guard !told.has(#"[\d%]"#), told.isSpent(allowing: "only|given|sold|lost|spent|removed") else { return nil }
                    told.text = told.text.replacingOccurrences(of: #"^.*?\b(?:are|is|were|was|have|has|had) (?=[a-z])"#, with: "", options: [.regularExpression, .caseInsensitive])
                    var label = words(told.text)
                    if label.isEmpty { label = words(found[1]) }
                    guard !label.isEmpty, Telling(found[1]).isSpent(allowing: "then|also|gives?|spends?|spent"), !has(#"\d"#, found[1]), !has(#"\bnot\b|n't\b"#, found[1] + after) else { return nil }
                    parts.append(Part(share: size, said: found[2], label: label, isOfRest: isOfRest, isOfLast: isOfLast))
                } else if let found = groups(#"^(?:.*?\b)?(?:the )?(?:rest|remainder|others|other [a-z]+|remaining(?: [a-z]+)?)\b(?: of (?:the|his|her|their) [a-z]+)?(.*)$"#, in: clause), !starts.isEmpty {
                    var told = Telling(clause)
                    // "The other 12 are boys": how many the rest are.
                    if let size = told.takeAmount() { guard amount == nil else { return nil }; amount = size; amountWords = ["·rest"] }
                    guard restLabel == nil, !told.has(#"[\d%]"#), told.isSpent(allowing: "rest|remainder|others?|remaining|all") else { return nil }
                    restLabel = words(found[1].replacingOccurrences(of: #"^.*?\b(?:are|is|were|was|have|has|had) (?=[a-z])"#, with: "", options: .regularExpression))
                } else {
                    var told = Telling(clause)
                    guard amount == nil, let found = told.takeAmount(), !told.has(#"[\d%]"#) else { return nil }
                    // "240 people do not like tea": all but the ones who do.
                    if told.take(#"\b(?:(?:do|does|did|are|is|were|was) not|(?:do|does|did|are|is|were|was)n't)\b"#) != nil { isNotTold = true }
                    guard told.isSpent() else { return nil }
                    amount = found; amountWords = words(told.text)
                }
            }
        }
        guard !parts.isEmpty, parts.count <= 4 else { return nil }
        if !pair.isEmpty {
            guard parts.count == 1, restLabel == nil, let own = pair.firstIndex(where: { !$0.isDisjoint(with: parts[0].label) }), pair[1 - own].isDisjoint(with: parts[0].label) else { return nil }
            restLabel = pair[1 - own]
        }
        if parts.contains(where: \.isOfLast) { return nested(parts, amount, isAll, restLabel != nil, asked, question.form) }
        // Each part as a fraction of all of it.
        var used = Rational(0), sizes: [Rational] = []
        for (index, part) in parts.enumerated() {
            guard index > 0 || !part.isOfRest, let left = Rational(1) - used, let size = part.isOfRest ? part.share * left : part.share, let sum = used + size else { return nil }
            sizes.append(size); used = sum
        }
        guard used.double < 1, let others = Rational(1) - used else { return nil }

        // Which part is asked for.
        let shared = parts.count > 1 ? parts.dropFirst().reduce(parts[0].label) { $0.intersection($1.label) } : []
        let labels = parts.map { $0.label.subtracting(shared).subtracting(base) }
        /// How big the part is that some words name: one that's told, or all the others.
        func portion(_ named: Set<String>) -> Rational? {
            let hits = labels.indices.filter { !labels[$0].isDisjoint(with: named) }, isRest = restLabel.map { !$0.subtracting(base).isDisjoint(with: named) } ?? false
            if hits.count == 1, !isRest { return sizes[hits[0]] }
            if hits.isEmpty, isRest { return others }
            return hits.isEmpty && parts.count == 1 && opposites.contains(where: { pair in !pair.isDisjoint(with: labels[0]) && !pair.subtracting(labels[0]).isDisjoint(with: named) }) ? others : nil
        }
        func shown(_ size: Rational) -> String { parts.allSatisfy { $0.said.contains("%") } ? NumberWords.written((size * Rational(100)) ?? size) + "%" : Format.number(.exact(size)) }
        if let gap {
            guard amount == nil, let a = portion(gap.more), let b = portion(gap.less), let between = a - b, between.numerator > 0, let whole = gap.size / between, whole.isInteger else { return nil }
            var steps = b == others || a == others ? [Step("Find the other part", "All the parts together make the whole, so take away the one you know.", [line("\(parts.allSatisfy { $0.said.contains("%") } ? "100%" : "1") − \(shown(used))", shown(others))])] : []
            steps += [Step("Find the difference between the parts", "Take the smaller part from the bigger one.", [line("\(shown(a)) − \(shown(b))", shown(between))]), Step("Divide to find all of them", "\(said(gap.size)) is \(shown(between)) of the whole.", [line("\(said(gap.size)) ÷ \(shown(between).hasSuffix("%") ? NumberWords.written(between) : "(\(shown(between)))")", said(whole))]).hinted(nil, "\(said(gap.size)) is that much of the whole, so divide by it.")]
            var value = whole
            let named = words(asked).subtracting(base)
            guard !has(#"\b(?:more|fewer|less|than|not|fraction|percentage|each)\b"#, asked) else { return nil }
            if let size = portion(named) {
                guard let part = whole * size else { return nil }
                steps.append(Step("Find \(shown(size)) of that", NumberWords.ofWay(shown(size)), [line("\(shown(size)) × \(said(whole))", said(part))]))
                value = part
            } else { guard named.isDisjoint(with: labels.reduce(Set()) { $0.union($1) }), has(#"\bhow many [a-z]+ (?:are|were)\b|\b(?:altogether|in total|total)\b"#, asked) else { return nil } }
            guard value.isInteger, let answer = NumberWords.answer(.exact(value), .count(""), question.form, steps: &steps) else { return nil }
            return NumberWords.told("how many", answer, steps)
        }
        // "How many more girls than boys are there?"
        if let amount, isAll || amountWords.isDisjoint(with: labels.reduce(restLabel ?? []) { $0.union($1) }), !isNotTold, let found = groups(#"^how many (more|fewer) ([a-z ]+?) than ([a-z ]+?)(?: (?:are|were) (?:there|in|on|at)\b[^.?]*)?[.?]?$"#, in: asked) {
            guard let a = portion(words(found[2]).subtracting(base)), let b = portion(words(found[3]).subtracting(base)), let between = found[1].lowercased() == "more" ? a - b : b - a, between.numerator > 0, let one = a * amount.value, let two = b * amount.value, let value = found[1].lowercased() == "more" ? one - two : two - one, one.isInteger, two.isInteger else { return nil }
            let (big, small) = one.double > two.double ? (one, two) : (two, one)
            var steps = [Step("Work out how many of each", NumberWords.ofWay(shown(a)), [line("\(shown(a)) × \(said(amount.value))", said(one)), line(b == others ? "\(said(amount.value)) − \(said(one))" : "\(shown(b)) × \(said(amount.value))", said(two))]), Step("Find the difference", "Take the smaller number from the bigger one.", [line("\(said(big)) − \(said(small))", said(value))])]
            if parts.count > 1, b == others { steps[0].lines[1] = line("\(shown(b)) × \(said(amount.value))", said(two)) }
            guard let answer = NumberWords.answer(.exact(value), .count(""), question.form, steps: &steps) else { return nil }
            return NumberWords.told("how many more", answer, steps)
        }
        let isNot = has(#"\bnot\b|n't\b"#, asked), isLeft = has(#"\b(?:left|remain|remains|remaining)\b(?!-| hand)"#, asked)
        var askWords = words(asked).subtracting(shared).subtracting(base)
        guard !has(#"\b(?:more|less|fewer|difference|than|each|ratio|average|mean|half|twice|extra|another)\b"#, asked) else { return nil }
        let matched = labels.indices.filter { !labels[$0].isDisjoint(with: askWords) }, isRest = restLabel.map { !$0.subtracting(base).isDisjoint(with: askWords) } ?? false
        let wantsShare = has(#"\b(?:what|which|the) (?:fraction|percentage)\b"#, asked)
        var target: Rational?, name = ""
        // (What somebody has now may be more than what they were just given.)
        if !isLeft, has(#"\bnow\b"#, asked) { return nil }
        if isLeft {
            guard matched.isEmpty, !isNot, restLabel == nil || isRest || restLabel!.isEmpty else { return nil }
            (target, name) = (others, "what's left")
        } else if isRest {
            guard matched.isEmpty else { return nil }
            (target, name) = isNot ? (used, "the others") : (others, "the rest")
        } else if matched.count == 1 {
            let size = sizes[matched[0]]
            (target, name) = isNot ? (Rational(1) - size, "the others") : (size, "that part")
        } else if matched.count >= 2 {
            guard has(#"\b(?:or|and|both|either|together|altogether|total)\b"#, asked), !isNot else { return nil }
            (target, name) = (matched.reduce(Optional(Rational(0))) { sum, index in sum.flatMap { $0 + sizes[index] } }, "those parts")
        } else if parts.count == 1, opposites.contains(where: { pair in !pair.isDisjoint(with: labels[0]) && !pair.subtracting(labels[0]).isDisjoint(with: askWords) }) {
            guard !isNot else { return nil }
            (target, name) = (others, "the others")
            askWords = []
        } else if wantsShare, has(#"\b(?:altogether|in total|in all|total)\b"#, asked) {
            (target, name) = (used, "altogether")
        }
        var form = question.form, steps: [Step] = []
        /// The working for a part that isn't one of those told: the parts added, and taken from the whole.
        func shares() -> [Step] {
            var lines: [Step] = []
            if parts.contains(where: \.isOfRest) {
                for (index, part) in parts.enumerated() where part.isOfRest {
                    let before = sizes[..<index].reduce(Optional(Rational(0))) { sum, size in sum.flatMap { $0 + size } }, left = before.flatMap { Rational(1) - $0 }
                    if let left, let before {
                        lines.append(Step("See what's left first", "All of it is \(all). Take off what's gone already.", [line("\(all) − \(plain(before))", plain(left))]))
                        lines.append(Step("Find \(part.said) of what's left", "“Of” means multiply.", [line("\(part.said) × \(plain(left))", plain(sizes[index]))]))
                    }
                }
            }
            if parts.count > 1 { lines.append(Step("Add the parts you know", sizes.allSatisfy { plain($0).contains("/") } ? "Write them over the same bottom number first." : "", [line(sizes.map(plain).joined(separator: " + "), plain(used))])) }
            return lines
        }
        func plain(_ size: Rational) -> String { parts.allSatisfy { $0.said.contains("%") } ? NumberWords.written((size * Rational(100))!) + "%" : (NumberWords.said(size, .none).contains("/") || size.isInteger ? Format.number(.exact(size)) : Format.number(.exact(size))) }
        let all = parts.allSatisfy { $0.said.contains("%") } ? "100%" : "1"

        // (What fraction it is doesn't depend on how many there are, where that's of all of them.)
        guard let amount, !(wantsShare && isAll) else {
            guard wantsShare, let target else { return nil }
            steps = shares()
            if target == others { steps.append(Step("Take it from the whole", "All the parts together make \(all).", [line("\(all) − \(plain(used))", plain(target))])) }
            else if parts.count == 1 || matched.count == 1 { if isNot { steps.append(Step("Take it from the whole", "All the parts together make \(all).", [line("\(all) − \(plain(sizes[matched.first ?? 0]))", plain(target))])) } else { return nil } }
            if has("percentage", asked) {
                guard let percent = target * Rational(100), let answer = NumberWords.answer(.exact(percent), .percent, form, steps: &steps) else { return nil }
                return NumberWords.told(name, answer, steps)
            }
            form.isFraction = true
            guard let answer = NumberWords.answer(.exact(target), .none, form, steps: &steps) else { return nil }
            return NumberWords.told(name, answer, steps)
        }
        // Whether the amount is all of it, or one of the parts.
        var told = labels.indices.filter { !labels[$0].isDisjoint(with: amountWords) }
        let unit = amount.unit
        if isNotTold { guard !isAll, parts.count == 1, told == [0], restLabel == nil else { return nil }; told = []; amountWords = ["·rest"] }
        var total = amount.value
        let isRestTold = amountWords.contains("·rest") || (restLabel.map { !$0.subtracting(base).isDisjoint(with: amountWords) } ?? false), isOther = parts.count == 1 && opposites.contains { pair in !pair.isDisjoint(with: labels[0]) && !pair.subtracting(labels[0]).isDisjoint(with: amountWords) }
        if !isAll, told.count == 1 || isRestTold || isOther {
            guard !(told.count == 1 && (isRestTold || isOther)) else { return nil }
            let size = told.count == 1 ? sizes[told[0]] : others
            guard let whole = amount.value / size else { return nil }
            if told.isEmpty { steps = shares(); steps.append(Step("Find what part it is", "All the parts together make \(all), so take away what you know.", [line("\(all) − \(plain(used))", plain(others))])) }
            steps.append(Step("Divide to find all of it", "\(said(amount.value, unit)) is \(plain(size)) of the whole.", [line("\(said(amount.value, unit)) ÷ \(plain(size).hasSuffix("%") ? NumberWords.written(size) : "(\(plain(size)))")", said(whole, unit))])
                .hinted(nil, "\(said(amount.value, unit)) is that part of it. " + (plain(size).contains("%") ? "Divide by the percentage to find 1%, then multiply by 100." : "Divide by the top of the fraction to find one part, then multiply by the bottom.")))
            total = whole
            // Asked for the whole, or for another part of it.
            if target == nil {
                // (Nothing else named in the question: "how many members are there in the gym?")
                guard has(#"\b(?:altogether|in total|total|in all|were there|are there|are in|are on|start|original|wages|salary|have|earns?|begin|surveyed|asked|took part|voted)\b"#, asked) || askWords.isEmpty || !askWords.isDisjoint(with: base) else { return nil }
                guard let answer = NumberWords.answer(.exact(whole), unit, form, steps: &steps) else { return nil }
                return NumberWords.told("all of it", answer, steps)
            }
            guard matched != told || isNot else { return nil }
        } else if told.count > 1 { return nil }
        guard let target, let value = total * target else { return nil }
        if steps.isEmpty, target != others || parts.count == 1, matched.count == 1 || parts.count == 1 {
            let first = target == others && !(matched.count == 1 && !isNot)
            if first || isNot { steps.append(Step("Find what part that is", "All the parts together make \(all), so take away the one you know.", [line("\(all) − \(plain(parts.count == 1 ? sizes[0] : sizes[matched[0]]))", plain(target))])) }
            steps.append(Step("Find \(plain(target)) of \(said(total, unit))", NumberWords.ofWay(plain(target)), [line("\(plain(target)) × \(said(total, unit))", said(value, unit))]))
        } else if steps.isEmpty {
            // Each part worked out, then taken off.
            var left = total, lines: [MathLine] = [], each: [Step] = []
            for (index, part) in parts.enumerated() {
                guard let one = total * sizes[index], let from = part.isOfRest ? Optional(left) : Optional(total) else { return nil }
                lines.append(line("\(part.said) × \(said(from, unit))", said(one, unit)))
                let there = (left - one) ?? left, next = parts.dropFirst(index + 1).first
                each.append(Step(index == 0 || !part.isOfRest ? "Find \(part.said) of \(said(from, unit))" : "Now find \(part.said) of what's left", NumberWords.ofWay(part.said) + (next?.isOfRest == true ? " Take it off to see what's left." : ""),
                                 [lines[index]] + (next?.isOfRest == true ? [line("\(said(left, unit)) − \(said(one, unit))", said(there, unit))] : [])))
                left = there
            }
            // (A part of the rest needs the rest first, so one at a time.)
            if parts.contains(where: \.isOfRest) { steps += each } else { steps.append(Step("Work out each part", parts.allSatisfy { NumberWords.ofWay($0.said) == NumberWords.ofWay(parts[0].said) } ? NumberWords.ofWay(parts[0].said) : "“Of” means multiply.", lines)) }
            if target == others { steps.append(Step("Take them from \(said(total, unit))", "What's left is the whole less each of the parts.", [line("\(said(total, unit)) − " + sizes.compactMap { $0 * total }.map { said($0, unit) }.joined(separator: " − "), said(value, unit))])) }
            else { steps.append(Step("Take what's asked for", "Pick out the part the question wants.", [])) }
        } else { steps.append(Step("Find \(plain(target)) of it", NumberWords.ofWay(plain(target)), [line("\(plain(target)) × \(said(total, unit))", said(value, unit))])) }
        guard let answer = NumberWords.answer(.exact(value), unit, form, steps: &steps) else { return nil }
        return NumberWords.told(name, answer, steps)
    }
}
