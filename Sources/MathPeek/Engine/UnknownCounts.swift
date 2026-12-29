import Foundation

/// "There are n sweets in a bag. 6 of them are orange. Hannah takes 2 at random without replacement. The probability that both are orange is 1/3. Work out n":
/// the chances multiplied out give n(n − 1), and n is the whole number that fits.
enum UnknownCounts {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\bprobability\b"#, input), Words.has(#"\b(?:there are|contains|has)\b"#, input), let question = PlainQuestion.read(input) else { return nil }
        var found = worked(question) ?? shared(question) ?? added(question) ?? joined(question)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    private static let holder = #"(?:bag|box|jar|tin|drawer|tub|packet|case|pencil case)"#
    private static let chance = #"(\d+ ?/ ?\d+|0?\.\d+|\d+%)"#
    private static func value(_ text: String) -> Rational? { Words.value(text.replacingOccurrences(of: " ", with: "")) }
    private static func isTaking(_ sentence: String) -> Bool { Words.has("^(?:[A-Z][a-z]+|he|she|one|an?) (?:(?:takes|picks|chooses|removes) (?:at random )?(?:an?|one) )?(?:of the )?[a-z]+(?: is (?:taken|chosen|picked|selected|removed))?(?: at random)?(?: from the \(holder))?(?: at random)?$", sentence) && Words.has(#"\brandom\b"#, sentence) }
    /// "The probability of choosing a black pen is 0.3", "The probability that it is red is 1/3"
    private static func told(_ sentence: String) -> (colour: String, isNot: Bool, chance: Rational)? {
        guard let m = Words.groups("^the probability (?:of (?:choosing|picking|taking|getting|selecting|drawing)|that (?:it|the [a-z]+|[a-z]+) (?:is|will be|takes|picks|chooses|gets)) (?:an? |the )?(not )?(?:an? )?([a-z]+)(?: [a-z]+)?(?: at random)? is \(chance)$", in: sentence), let p = value(m[3]), p.numerator > 0, p < Rational(1) else { return nil }
        return (Words.stem(m[2]), !m[1].isEmpty, p)
    }

    /// "There are 3 red pens, 4 blue pens and some black pens in a box. The probability of choosing a black pen is 0.3. How many black pens are there?"
    private static func shared(_ question: PlainQuestion) -> Problem? {
        let sentences = DataLists.sentences(Words.numbered(question.text))
        guard let ask = sentences.last, (3...5).contains(sentences.count), let first = Words.groups("^(?:there are|(?:a|the) \(holder) (?:contains|has)) (?:only )?(.+?)(?: in (?:a|the) \(holder))?$", in: sentences[0]) else { return nil }
        var known: [(Int, String)] = [], letter: String?, colour = "", noun = ""
        for item in first[1].replacingOccurrences(of: #",? and |, "#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}") {
            guard let m = Words.groups(#"^(?:(\d+)|(some)|([a-z])) ([a-z]+)(?: ([a-z]+))?$"#, in: item, exact: true) else { return nil }
            if !m[5].isEmpty { guard noun.isEmpty || noun == Words.stem(m[5]) else { return nil }; noun = Words.stem(m[5]) }
            if let n = Int(m[1]) { guard n > 0 else { return nil }; known.append((n, Words.stem(m[4]))) } else { guard colour.isEmpty else { return nil }; colour = Words.stem(m[4]); letter = m[3].isEmpty ? nil : m[3] }
        }
        guard !colour.isEmpty, !known.isEmpty, !noun.isEmpty, Set(known.map(\.1) + [colour]).count == known.count + 1 else { return nil }
        var fact: (colour: String, isNot: Bool, chance: Rational)?
        for sentence in sentences.dropFirst().dropLast() { if isTaking(sentence) { continue }; guard fact == nil, let one = told(sentence) else { return nil }; fact = one }
        let count = known.reduce(0) { $0 + $1.0 }
        guard let fact, let rest = Rational(1) - fact.chance else { return nil }
        let own = fact.isNot ? rest : fact.chance, isUnknown = fact.colour == colour
        // The ones that are known are the rest of the chance, or one kind of them is all of it.
        guard isUnknown || known.contains(where: { $0.1 == fact.colour }), let share = isUnknown ? Rational(1) - own : own else { return nil }
        let part = isUnknown ? count : known.first { $0.1 == fact.colour }!.0
        guard let total = Rational(part) / share, total.isInteger, total.numerator > count else { return nil }
        let left = total.numerator - count, isWhole: Bool
        if let letter, Words.has("^(?:work out|find|calculate|what is) (?:the value of )?\(letter)$", ask) { isWhole = false }
        else if let m = Words.groups("^(?:how many|(?:work out|find|calculate) the (?:total )?number of) ([a-z]+)(?: ([a-z]+))?(?: (?:are|that are|is))?(?: there)?(?: in the \(holder))?(?: altogether| in total)?$", in: ask) {
            if m[2].isEmpty || m[2] == "are" { guard Words.stem(m[1]) == noun else { return nil }; isWhole = true } else { guard Words.stem(m[1]) == colour, Words.stem(m[2]) == noun else { return nil }; isWhole = false }
        } else { return nil }
        let show = PlainAnswer.decimal
        var steps: [Step] = []
        if isUnknown { steps.append(Step("Find the chance of the others", "The others are everything else, \(count) in all.", [MathLine(.integer(1) - show(own), show(share))])) }
        steps.append(Step("Find how many there are in all", "\(part) of them is a share of \(PlainAnswer.shown(share)), so divide by it.", [MathLine(PlainAnswer.over(.integer(part), show(share)), .integer(total.numerator))]))
        if isWhole { return PlainAnswer.number(total, sum: PlainAnswer.over(.integer(part), PlainAnswer.expr(share)), isUnknown ? Array(steps.prefix(1)) : [], form: question.form, text: question.text) }
        return PlainAnswer.number(Rational(left), sum: .integer(total.numerator) - .integer(count), steps + [Step("Take away the ones you know", "What's left is the ones it asks about.")], form: question.form, text: question.text)
    }

    /// "There are 20 counters in a bag. 8 are red. More red counters are added so that the probability of picking red is 0.5. How many red counters are added?"
    private static func added(_ question: PlainQuestion) -> Problem? {
        let sentences = DataLists.sentences(Words.numbered(question.text))
        guard let ask = sentences.last, (3...6).contains(sentences.count), let first = Words.groups("^(?:there are|(?:a|the) \(holder) (?:contains|has)) (\\d+) ([a-z]+)(?: in (?:a|the) \(holder))?$", in: sentences[0]), let total = Int(first[1]) else { return nil }
        let noun = Words.stem(first[2])
        var some: (Int, String)?, chance: Rational?
        for sentence in sentences.dropFirst().dropLast() {
            if some == nil, let m = Words.groups("^(\\d+) of (?:the |these |them)?([a-z]*) ?are ([a-z]+)$|^(\\d+) are ([a-z]+)$", in: sentence), let n = Int(m[1].isEmpty ? m[4] : m[1]), m[2].isEmpty || Words.stem(m[2]) == noun { some = (n, Words.stem(m[3].isEmpty ? m[5] : m[3])); continue }
            if Words.has(#"^(?:the rest|the others) are [a-z]+$"#, sentence) || isTaking(sentence) { continue }
            if chance == nil, let some, let m = Words.groups("^(?:some )?(?:more|extra) ([a-z]+) [a-z]+ are (?:added|put in)(?: to the \(holder)| in the \(holder))? so that (the probability .+)$", in: sentence), Words.stem(m[1]) == some.1, let fact = told(m[2]) ?? Words.groups("^the probability of (?:picking|choosing|taking|getting) ([a-z]+) is (?:now )?\(Self.chance)$", in: m[2]).flatMap({ g in value(g[2]).map { (Words.stem(g[1]), false, $0) } }), fact.colour == some.1, !fact.isNot { chance = fact.chance; continue }
            return nil
        }
        guard let some, let p = chance, some.0 < total, p < Rational(1), let m = Words.groups("^(?:how many|(?:work out|find) the number of) (?:more |extra )?([a-z]+) [a-z]+ (?:are|were|that are) (?:added|put in(?:to)?)(?: (?:to )?the \(holder))?$", in: ask), Words.stem(m[1]) == some.1 else { return nil }
        // The others stay as they are, and they're the rest of the chance.
        let others = total - some.0
        guard let rest = Rational(1) - p, let now = Rational(others) / rest, now.isInteger, now.numerator > total else { return nil }
        let show = PlainAnswer.decimal
        return PlainAnswer.number(Rational(now.numerator - total), sum: .integer(now.numerator) - .integer(total), [Step("Find how many aren't \(m[1].lowercased())", "This number doesn't change.", [MathLine(.integer(total) - .integer(some.0), .integer(others))]),
            Step("Find how many there are now", "They're \(PlainAnswer.shown(rest)) of the new total.", [MathLine(PlainAnswer.over(.integer(others), show(rest)), .integer(now.numerator))]), Step("Take away how many there were", "The difference is how many were put in.")], form: question.form, text: question.text)
    }

    /// "A bag contains 5 red and 3 blue counters. Some green counters are added. The probability of taking a red counter is now 1/3. How many green counters were added?"
    private static func joined(_ question: PlainQuestion) -> Problem? {
        let sentences = DataLists.sentences(Words.numbered(question.text))
        guard let ask = sentences.last, (4...6).contains(sentences.count), let first = Words.groups("^(?:there are|(?:a|the) \(holder) (?:contains|has)) (?:only )?(\\d+ .+?)(?: in (?:a|the) \(holder))?$", in: sentences[0]) else { return nil }
        var known: [(n: Int, colour: String)] = [], noun = ""
        for item in first[1].replacingOccurrences(of: #",? and |, "#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}") {
            guard let m = Words.groups(#"^(\d+) ([a-z]+)(?: ([a-z]+))?$"#, in: item), let n = Int(m[1]), n > 0 else { return nil }
            if !m[3].isEmpty { guard noun.isEmpty || noun == Words.stem(m[3]) else { return nil }; noun = Words.stem(m[3]) }
            known.append((n, Words.stem(m[2])))
        }
        guard known.count >= 2, !noun.isEmpty, Set(known.map(\.colour)).count == known.count else { return nil }
        var extra: String?, fact: (colour: String, isNot: Bool, chance: Rational)?
        for sentence in sentences.dropFirst().dropLast() {
            if extra != nil, fact == nil, isTaking(sentence) { continue }
            if extra == nil, let m = Words.groups("^(?:some|x|n) (?:more |extra )?([a-z]+) ([a-z]+) (?:are|were) (?:then |now )?(?:added|put in(?:to)?)(?: (?:to )?the \(holder))?$|^[A-Z][a-z]+ (?:then )?(?:adds|puts) some (?:more |extra )?([a-z]+) ([a-z]+)(?: (?:to|in|into) the \(holder))?$", in: sentence), Words.stem(m[2] + m[4]) == noun { extra = Words.stem(m[1] + m[3]); continue }
            if extra != nil, fact == nil, Words.has(#"\bnow\b"#, sentence), let one = Self.told(sentence.replacingOccurrences(of: #"\bis now\b"#, with: "is", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #"\bnow\b ?"#, with: "", options: [.regularExpression, .caseInsensitive])) { fact = one; continue }
            return nil
        }
        guard let extra, let fact, let m = Words.groups("^(?:how many|(?:work out|find|calculate) (?:how many|the number of)) (?:more |extra )?([a-z]+) ([a-z]+) (?:are|were|that are|that were|did [A-Z][a-z]+) (?:add|added|put in(?:to)?)(?: (?:to )?the \(holder))?$", in: ask), Words.stem(m[1]) == extra, Words.stem(m[2]) == noun else { return nil }
        let total = known.reduce(0) { $0 + $1.n }
        // What isn't added to stays the same number, and is a share of the new total that's known.
        guard extra == fact.colour || known.contains(where: { $0.colour == fact.colour }), let rest = Rational(1) - fact.chance else { return nil }
        let colour = fact.colour, own = known.first { $0.colour == colour }?.n ?? 0, isAdded = colour == extra
        let kept = isAdded ? total - own : own, share = isAdded ? (fact.isNot ? fact.chance : rest) : (fact.isNot ? rest : fact.chance)
        guard kept > 0, let now = Rational(kept) / share, now.isInteger, now.numerator > total else { return nil }
        let show = PlainAnswer.decimal
        return PlainAnswer.number(Rational(now.numerator - total), sum: .integer(now.numerator) - .integer(total), [Step("Find how many there are now", isAdded ? "The \(kept) others stay the same, and they're \(PlainAnswer.shown(share)) of the new total." : "There are still \(kept) of them, and they're \(PlainAnswer.shown(share)) of the new total.", [MathLine(PlainAnswer.over(.integer(kept), show(share)), .integer(now.numerator))]),
            Step("Take away how many there were", "There were \(total) to start with.")], form: question.form, text: question.text)
    }

    private static func worked(_ question: PlainQuestion) -> Problem? {
        let sentences = DataLists.sentences(Words.numbered(question.text))
        guard let ask = sentences.last, (4...10).contains(sentences.count), let first = Words.groups(#"^(?:there are|(?:a|the) (?:bag|box|jar|tin) (?:contains|has)) (?:only )?([a-z]) ([a-z]+)(?: in (?:a|the) (?:bag|box|jar|tin))?$"#, in: sentences[0], exact: false) else { return nil }
        let letter = first[1], things = Words.stem(first[2])
        guard Words.has("^(?:work out|find|calculate) (?:the (?:value of|number of \(first[2]) (?:that are )?in the (?:bag|box|jar|tin))?) ?(?:\(letter))?$", ask) || Words.has("^how many \(first[2]) are (?:there )?in the (?:bag|box|jar|tin)$", ask) else { return nil }
        var some: (count: Int, colour: String)?, isTaken = false, isKept = false, isBack = false, chance: Rational?
        for sentence in sentences.dropFirst().dropLast() {
            if some == nil, let m = Words.groups(#"^(\d+) of (?:these |the |them)?([a-z]*) ?are ([a-z]+)$"#, in: sentence), let count = Int(m[1]), m[2].isEmpty || Words.stem(m[2]) == things { some = (count, m[3].lowercased()); continue }
            if Words.has(#"^(?:the rest|the others?|the other [a-z]+|the rest of the [a-z]+|the remaining [a-z]+) are (?:all )?[a-z]+$"#, sentence) { continue }
            if let m = Words.groups(#"^[a-z]+ (?:takes?|picks?|chooses?|removes?)(?: out)?(?: at random)? 2 ([a-z]+)(?: at random)?(?: from the [a-z]+)?(,? without replacement|,? with replacement)?(?: at random)?$"#, in: sentence), !isTaken, Words.stem(m[1]) == things { isTaken = true; isKept = m[2].contains("without"); isBack = !m[2].isEmpty && !isKept; continue }
            if let m = Words.groups(#"^[a-z]+ (?:takes?|picks?|chooses?|removes?)(?: at random)? an? ([a-z]+)(?: at random)?(?: from the [a-z]+)?(?: at random)?(?:(?: and|,) (?:eats? (?:it|the [a-z]+)|does not (?:replace it|put it back)|keeps it))?$"#, in: sentence), !isTaken, Words.stem(m[1]) == things { isTaken = true; isKept = Words.has(#"\beats?\b|\bnot\b|\bkeeps\b"#, sentence); continue }
            if let m = Words.groups(#"^2 (?:of the )?([a-z]+) are (?:taken|picked|chosen|removed|selected)(?: out)?(?: at random)?(?: from the [a-z]+)?(?: at random)?(,? without replacement|,? with replacement)?(?: at random)?$"#, in: sentence), !isTaken, Words.stem(m[1]) == things { isTaken = true; isBack = Words.has(#"\bwith replacement"#, m[2]); isKept = !isBack; continue }
            if Words.has(#"^(?:she|he|they|[A-Z][a-z]+) (?:eats|keeps) (?:it|the [a-z]+)$|^(?:the [a-z]+|it) is not (?:replaced|put back)$|^(?:she|he|they) does not (?:replace it|put it back)$"#, sentence), isTaken { isKept = true; continue }
            if Words.has(#"^(?:she|he|they|[A-Z][a-z]+)(?: then)? (?:takes?|picks?|chooses?|removes?)(?: at random)? (?:another|a second) [a-z]+(?: at random)?(?: from the [a-z]+)?(?: at random)?(?: and eats (?:it|the [a-z]+))?$"#, sentence), isTaken { continue }
            if chance == nil, let some, let m = Words.groups(#"^the probability that (?:both(?: of the)?(?: [a-z]+)? are \#(some.colour)|(?:[a-z]+) (?:eats|takes|picks|chooses) 2 \#(some.colour) [a-z]+|(?:the )?2 [a-z]+ are both \#(some.colour)) is (\d+ ?/ ?\d+|0?\.\d+)$"#, in: sentence), let value = Words.value(m[1].replacingOccurrences(of: " ", with: "")) { chance = value; continue }
            return nil
        }
        guard let some, isTaken, isKept != isBack, let chance, chance.numerator > 0, chance < Rational(1), let product = Rational(some.count * (isKept ? some.count - 1 : some.count)) / chance, product.isInteger else { return nil }
        let want = product.numerator, root = Int(Double(want).squareRoot().rounded(.up))
        guard let n = ((max(some.count, root - 1))...(root + 1)).first(where: { isKept ? $0 * ($0 - 1) == want : $0 * $0 == want }), n > some.count else { return nil }
        let name = letter.lowercased(), second = isKept ? "\(some.count - 1)∕(\(name) − 1)" : "\(some.count)∕\(name)", part = PlainAnswer.shown(chance).contains(".") ? PlainAnswer.shown(chance) : "\(chance.numerator)∕\(chance.denominator)"
        let steps = [Step("Multiply the two chances", isKept ? "The first one isn't put back, so the second time there's one fewer of each." : "Both have to happen, so one chance times the other.", [MathLine(.symbol("\(some.count)∕\(name) × \(second)"), .symbol(part))]),
                     Step("Get rid of the fractions", "Multiply across, then divide until only the letters are on one side.", [MathLine(.symbol(isKept ? "\(name)(\(name) − 1)" : "\(name)²"), .integer(want))]),
                     Step("Find \(name)", isKept ? "\(n) × \(n - 1) = \(want). (The other answer is less than 0, so it can't be a number of \(first[2]).)" : "").hinted(nil, isKept ? "Which two whole numbers next to each other multiply to make \(want)? Or make it a quadratic and factorise." : "Take the square root. It counts things, so it can't be less than 0.")]
        return PlainAnswer.words(question.text, "\(name) = \(n)", steps)
    }
}
