import Foundation

/// What a few things cost, from what one or some of them cost: "6 pens cost £2.10. Pencils cost 20p each. Work out the cost of 10 pens and 3 pencils", the change from a note,
/// the price of one from a pack, with money off or a price that's gone up. Every price and every number said has to be used.
enum Shopping {
    private static let money = #"(?:£ ?\d+(?:\.\d\d)?(?![\d.]\d)|\d+ ?p(?:ence)?\b)"#
    private static let phrase = #"((?!(?:and|or|of|the|a|an)\b)[a-z][a-z'-]*(?: (?!(?:and|or|cost|costs|at|for|with|from|is|are)\b)[a-z][a-z'-]*){0,3})"#
    private static let packs = "pack|box|bag|packet|multipack|tub|set|crate|case|carton|tray|bunch|bundle|sack"
    private static let who = #"(?:[A-Z][a-z]+|[Hh]e|[Ss]he|[Tt]hey|I|[Yy]ou)"#

    static func problem(_ input: String) -> Problem? {
        guard input.contains(where: \.isNumber), Words.has(#"\b(?:cost|costs|price|change|charges?|pay|pays|paid|spend|spends|spent|buy|buys|left)\b"#, input), Words.has(money, input), let question = PlainQuestion.read(input) else { return nil }
        var found = worked(question)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    private struct Price { var stems: Set<String>; var pack: String?; var each: Rational; var some: (count: Int, total: Rational)?; var isUsed = false; var isWhole = true }

    private static func amount(_ text: String) -> Rational? {
        guard text.contains("£") else { return Words.value(text.replacingOccurrences(of: #" ?p(?:ence)?$"#, with: "", options: .regularExpression)).flatMap { $0 / Rational(100) } }
        return Words.value(text)
    }

    /// "A plumber charges £30 plus £25 per hour. How much does he charge for 4 hours?", and the hours from what was charged.
    private static func charges(_ question: PlainQuestion, _ text: String) -> Problem? {
        let sentences = DataLists.sentences(text), each = "(hour|day|mile|km|kilometre|minute|week|month|night|person|guest|item|text|unit)"
        guard (2...3).contains(sentences.count), Words.every(#"(?<![\w.])£?\d+(?:\.\d+)?(?: ?p\b)?"#, in: text).count == 3,
              let m = Words.groups(#"^(?:.*?\b(?:charges?|costs?|is|of|pays?)) (?:a |an )?(?:(?:fixed|call-out|callout|standing|booking|delivery|basic|initial|set|hire) )*(?:(?:charge|fee|cost) of )?(\#(money))(?: to [a-z ]+?| (?:fixed )?(?:charge|fee))?(?: plus|,? and(?: then)?|,? then)(?: an (?:extra|additional))? (\#(money)) (?:per|for (?:each|every)|an?|each|every) (?:extra )?\#(each)(?: (?:of work|worked|travelled|of hire))?$"#, in: sentences[0]),
              let fixed = amount(m[1]), let rate = amount(m[2]), rate.numerator > 0, !Words.has(#"\bfirst\b|\bafter\b|\bup to\b|\bless\b|\bdiscount\b|%"#, text) else { return nil }
        let unit = Words.stem(m[3]), rest = sentences.dropFirst().joined(separator: ". ")
        if sentences.count == 2, let n = Words.groups(#"^how much (?:does|do|did|will|would) (?:an?|the) ()(\d+(?:\.\d+)?)[- ]([a-z]+)(?: (?:job|journey|trip|hire|taxi ride|ride|visit))? cost$"#, in: rest).map({ [$0[0], $0[2], $0[3]] }) ?? Words.groups(#"^(?:how much|(?:work out|find|calculate|what is) (?:how much|the (?:total )?(?:cost|charge|price)))\b[^\d]*?\b(?:for|of) (?:[^\d]*? (?:for|of) )?(?:an? )?(\d+(?:\.\d+)?)[- ]([a-z]+)(?: (?:job|journey|trip|hire|of work|taxi ride|ride))?$"#, in: rest), Words.stem(n[2]) == unit, let count = Words.value(n[1]), let run = rate * count, let total = fixed + run {
            return PlainAnswer.number(total, sum: PlainAnswer.decimal(fixed) + PlainAnswer.decimal(run), [Step("Find what the \(n[1]) \(n[2]) cost", "Multiply the price of one by how many there are.", [MathLine(PlainAnswer.decimal(count) * PlainAnswer.decimal(rate), PlainAnswer.decimal(run))]), Step("Add the fixed charge", "It's paid once, however many there are.")], form: question.form, money: "£", text: question.text)
        }
        if let n = Words.groups(#"(\#(money))"#, in: rest), let total = amount(n[1]), Words.has(#"\bhow many \#(each)s\b|\bnumber of \#(each)s\b"#, sentences.last!), Words.has("\\b\(m[3])", sentences.last!), Words.has(#"\b(?:charges?|charged|pays?|paid|costs?|bill|total)\b"#, rest),
           let run = total - fixed, run.numerator > 0, let count = run / rate {
            return PlainAnswer.number(count, sum: PlainAnswer.over(PlainAnswer.decimal(run), PlainAnswer.decimal(rate)), [Step("Take off the fixed charge", "What's left is what was paid for each \(m[3]).", [MathLine(PlainAnswer.decimal(total) - PlainAnswer.decimal(fixed), PlainAnswer.decimal(run))]), Step("Divide by the price of each \(m[3])", "See how many of them that money covers.")], form: question.form, text: question.text)
        }
        return nil
    }

    private static func worked(_ question: PlainQuestion) -> Problem? {
        let text = Words.numbered(Words.grouped(question.text))
        if let found = charges(question, text) { return found }
        guard !Words.has(#"\bfree\b|\bhalf price\b|\bVAT\b|\bprofit|\bloss\b|(?<!shop |stall |store |market |cafe |café |bakery )\bsells?\b|\bsold for\b|\bdeposit|\binterest\b|\b(?:first|next|every) \d|\bminimum\b|\bat least\b|\bplus\b|\bdelivery\b|\bshare|\bsplit|\bper (?:hour|day|week|month|year|km|mile|kg|litre|metre|minute)\b|\b(?:best|better|cheaper|cheapest)\b|\$|€|:"#, text) else { return nil }
        var prices: [Price] = [], basket: [(count: Int, said: String)] = [], paid: Rational?, off: Rational?, rises: [(Rational, Set<String>?)] = []

        /// "10 pens, a ruler and 3 pencils"
        func list(_ phrase: String) -> [(Int, String)]? {
            var items: [(Int, String)] = []
            for part in phrase.replacingOccurrences(of: #",? and |, "#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}") {
                guard let m = Words.groups(#"^(?:(\d+)|an?|one|each|the|per) (?:of these |of the |single )?([a-z][a-z' -]*?)(?: of (\d+) ([a-z][a-z' -]*))?$"#, in: part.trimmingCharacters(in: .whitespaces)) else { return nil }
                guard m[3].isEmpty || prices.contains(where: { $0.pack == Words.stem(m[2]) && $0.some?.count == Int(m[3]) }) else { return nil }
                guard let count = m[1].isEmpty ? 1 : Int(m[1]), count > 0 else { return nil }
                items.append((count, m[3].isEmpty ? m[2] : m[2] + " " + m[4]))
            }
            return items
        }
        func price(_ clause: String) -> Bool {
            if let m = Words.groups(#"^(?:an?|one|each|1) (\#(packs)) of (\d+) \#(phrase) (?:costs?|is) (\#(money))$"#, in: clause), let count = Int(m[2]), count > 1, let total = amount(m[4]), let each = total / Rational(count) {
                let things = Set(Words.stems(m[3])); guard !things.isEmpty else { return false }
                prices.append(Price(stems: things.union([Words.stem(m[1])]), pack: Words.stem(m[1]), each: total, some: (count, total)))
                prices.append(Price(stems: things, each: each, some: (count, total), isWhole: false)); return true
            }
            if let m = Words.groups(#"^(?:the )?(?:(?:total )?(?:cost|price) of )?(\d+) \#(phrase) (?:costs?|is|are|for) (?:a total of )?(\#(money))$"#, in: clause), let count = Int(m[1]), count > 0, let total = amount(m[3]), let each = total / Rational(count) {
                prices.append(Price(stems: Set(Words.stems(m[2])), each: each, some: (count, total), isWhole: false)); return true
            }
            if let m = Words.groups(#"^(?:the )?(?:(?:cost|price) of )?(?:an?|one|each) \#(phrase) (?:costs?|is) (\#(money))(?: each)?$"#, in: clause), let each = amount(m[2]) { prices.append(Price(stems: Set(Words.stems(m[1])), each: each)); return true }
            if let m = Words.groups(#"^\#(phrase) (?:costs?|are|are sold (?:at|for)) (\#(money))(?: each| per [a-z]+| an? [a-z]+| for each [a-z]+)$"#, in: clause), let each = amount(m[2]) { prices.append(Price(stems: Set(Words.stems(m[1])), each: each)); return true }
            // "Tickets cost £12 for adults and £7 for children"
            if let m = Words.groups(#"^(?:the )?(?:tickets?|entry|entrance|admission)(?: (?:to|for|at) (?:the|a) [a-z]+(?: [a-z]+)?)? (?:costs?|is|are) (\#(money)) (?:for|per) (?:an? |each )?([a-z]+) and (\#(money)) (?:for|per) (?:an? |each )?([a-z]+)$"#, in: clause), let one = amount(m[1]), let two = amount(m[3]), Words.stem(m[2]) != Words.stem(m[4]) {
                prices.append(Price(stems: [Words.stem(m[2])], each: one)); prices.append(Price(stems: [Words.stem(m[4])], each: two)); return true
            }
            // "Adult tickets cost £8", where nothing says how many: the price of one.
            if let m = Words.groups(#"^((?:adult|child|children'?s?|student|senior|family)s?(?:'s)? tickets?) (?:costs?|are) (\#(money))$"#, in: clause), let each = amount(m[2]) { prices.append(Price(stems: Set(Words.stems(m[1])), each: each)); return true }
            // "A stall sells apples at 35p each and bananas at 25p each"
            if let m = Words.groups(#"^(?:a|an|the|[A-Z][a-z]+'s) [a-z]+(?: [a-z]+)? sells ((?:[a-z][a-z' -]*? (?:at|for) \#(money) each(?:,? and |, )?)+)$"#, in: clause) {
                let each = Words.every(#"(?:^|, and | and |, )([a-z][a-z' -]*?) (?:at|for) (\#(money)) each"#, in: m[1])
                guard !each.isEmpty, each.count == Words.every(money, in: clause).count else { return false }
                for one in each { guard let cost = amount(one[2]), !Words.stems(one[1]).isEmpty else { return false }; prices.append(Price(stems: Set(Words.stems(one[1])), each: cost)) }
                return true
            }
            return false
        }
        func told(_ clause: String) -> Bool {
            if price(clause) { return true }
            // "Dan buys 3 pens at £1.20 each and 2 pads at £2.50 each"
            if basket.isEmpty, let m = Words.groups(#"^\#(who) (?:buys?|bought|orders?|ordered) ((?:(?:\d+|an?) [a-z][a-z' -]*? (?:at|for|costing) \#(money)(?: each)?(?:,? and |, )?){2,})$"#, in: clause) {
                let lots = Words.every(#"(?:^|, and | and |, )(\d+|an?) ([a-z][a-z' -]*?) (?:at|for|costing) (\#(money))( each)?(?=,| and |$)"#, in: m[1])
                guard lots.count == Words.every(money, in: clause).count else { return false }
                for lot in lots {
                    // (3 pens for £2.40, with no "each", may be the price of them all.)
                    guard let cost = amount(lot[3]), !Words.stems(lot[2]).isEmpty, Int(lot[1]) == nil || !lot[4].isEmpty else { return false }
                    prices.append(Price(stems: Set(Words.stems(lot[2])), each: cost)); basket.append((Int(lot[1]) ?? 1, lot[2]))
                }
                return true
            }
            if let m = Words.groups(#"^(?:there is|there's|\#(who) (?:gets|has|is given)|the shop (?:gives|takes)|the shop is giving)(?: \#(who))? (?:a |an )?(\d+)% (?:discount|off)(?: (?:on|off))?(?: (?:the|his|her|their) (?:total(?: cost| price)?|bill)| everything)?$"#, in: clause), off == nil, let percent = Words.value(m[1]), percent < Rational(100) { off = percent; return true }
            if let m = Words.groups(#"^the (?:price|cost)(?: of (?:an?|each|one) \#(phrase))? (goes up|increases|rises|is increased|went up|goes down|decreases|falls|drops|is reduced|is decreased) by (\#(money))( per [a-z ]+| each| an? [a-z ]+| for each [a-z ]+)?$"#, in: clause), let by = amount(m[3]) {
                guard !m[1].isEmpty || !m[4].isEmpty else { return false }
                rises.append((Words.has("up|increase|rise", m[2]) ? by : by.negated, m[1].isEmpty ? nil : Set(Words.stems(m[1])))); return true
            }
            // "Tom buys 3 rulers at 45p each"
            if let m = Words.groups(#"^\#(who) (?:buys?|bought|orders?|ordered) (\d+) \#(phrase) (?:at|for|costing) (\#(money)) each$"#, in: clause), basket.isEmpty, let count = Int(m[1]), let each = amount(m[3]) {
                prices.append(Price(stems: Set(Words.stems(m[2])), each: each)); basket.append((count, m[2])); return true
            }
            if let m = Words.groups(#"^\#(who) (?:pays?|paid) (?:for (?:them|it|these|this|everything) )?(?:with|using) (?:(\d+)|an?|one) £ ?(\d+)(?: notes?)?$"#, in: clause), paid == nil, let note = Words.value(m[2]) { paid = note * Rational(Int(m[1]) ?? 1); return paid != nil }
            if let m = Words.groups(#"^\#(who) (?:has|had) (£ ?\d+(?:\.\d\d)?)(?: to spend)?$"#, in: clause), paid == nil, let note = amount(m[1]) { paid = note; return true }
            if let m = Words.groups(#"^\#(who) (?:buys?|bought|wants to buy|wants|orders?|ordered|needs) (.+)$"#, in: clause), basket.isEmpty, !Words.has(money, m[1]), let items = list(m[1]) { basket = items.map { ($0.0, $0.1) }; return true }
            return false
        }

        let sentences = DataLists.sentences(text)
        guard var ask = sentences.last, sentences.count >= 2 || Words.has(#"^how much change"#, ask), sentences.count <= 8 else { return nil }
        for sentence in sentences.dropLast() {
            guard !Words.has(DataLists.asking, sentence) else { return nil }
            // "Pens cost 30p each and pencils cost 20p each" is two facts. (Not "3 pens and 2 rulers cost £2".)
            var clauses = [sentence]
            if !told(sentence) {
                clauses = sentence.replacingOccurrences(of: #"(?<=each|\dp|£\d|\d\d)(?:,? and |, )(?=(?:\#(who) |an? |one |the |[a-z]+ (?:[a-z]+ )?costs? |\d+ [a-z ]+ costs? ))"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive]).components(separatedBy: "\u{1}")
                guard clauses.count >= 2, clauses.allSatisfy(told) else { return nil }
            }
        }
        // The question.
        if let m = Words.groups(#",? (?:with|after|including) (?:an? )?(\d+)% (?:discount|off)$"#, in: ask), off == nil, let percent = Words.value(m[1]), percent < Rational(100) { off = percent; ask = ask.replacingOccurrences(of: m[0], with: "") }
        let command = #"(?:work out|find|calculate|what is|what's|write down|what was)"#
        enum Want { case cost, change, number(String, Rational) }
        var want = Want.cost
        if let m = Words.groups(#"^(?:\#(command) )?how many \#(phrase) (?:can|could) \#(who) buy (?:with|for) (£ ?\d+(?:\.\d\d)?)$"#, in: ask) ?? Words.groups(#"^\#(command) the (?:greatest|largest|maximum) number of \#(phrase) (?:that )?\#(who) can buy (?:with|for) (£ ?\d+(?:\.\d\d)?)$"#, in: ask), let most = amount(m[2]), basket.isEmpty, paid == nil { want = .number(m[1], most) }
        else if let m = Words.groups(#"^(?:\#(command) )?(?:how much change|(?:the|his|her|their|my|your) change|what change|the amount of change)(?: (?:does|did|should|will|do) \#(who) (?:get|receive|have)| \#(who) (?:gets|should get|receives|will get))?(?: back)?(?: from (?:an? )?(£ ?\d+)(?: note)?)?$"#, in: ask) {
            want = .change
            if !m[1].isEmpty { guard paid == nil, let note = amount(m[1]) else { return nil }; paid = note }
        } else if Words.has(#"^(?:\#(command) )?how much (?:money )?(?:does|did|will) \#(who) have left(?: over)?$|^(?:\#(command) )?how much (?:money )?\#(who) has left(?: over)?$"#, ask) { want = .change }
        else if let m = Words.groups(#"^\#(command) the (?:total |new |full )?(?:cost|price) (?:(?:of|for) (?:buying )?(?:tickets for )?)?((?:\d+|an?|one|each|the|per) .+)$"#, in: ask) ?? Words.groups(#"^how much (?:do|does|did|will|would) ((?:\d+|an?|one|each) .+?) cost(?: altogether| in total)?$"#, in: ask) ?? Words.groups(#"^how much (?:is|are) ((?:\d+|an?|one|each) .+)$"#, in: ask) {
            guard basket.isEmpty, let items = list(m[1].replacingOccurrences(of: #"(?: altogether| in total| now)$"#, with: "", options: .regularExpression)) else { return nil }
            basket = items.map { ($0.0, $0.1) }
        } else if Words.has(#"^(?:\#(command) )?(?:the total cost|the total(?: amount)?(?: (?:he|she|they) (?:pays?|spends?))?|the amount (?:he|she|they) (?:pays?|spends?)|how much (?:(?:does|did|do|will|must) )?\#(who) (?:pays?|spends?|have to pay|has to pay|needs? to pay)(?: altogether| in total| for (?:them|these|this))?)$"#, ask) {} else { return nil }

        // Each thing bought at its price.
        func matching(_ said: String) -> Int? {
            let wanted = Set(Words.stems(said)); guard !wanted.isEmpty else { return nil }
            if let same = prices.indices.filter({ prices[$0].stems == wanted }).only { return same }
            let isPack = Words.has("\\b(?:\(packs))(?:e?s)?\\b", said)
            return prices.indices.filter { (prices[$0].pack != nil) == isPack && wanted.isSubset(of: prices[$0].stems) }.only
        }
        for (by, whose) in rises {
            let fits = prices.indices.filter { whose == nil ? prices[$0].pack == nil : whose == prices[$0].stems }
            guard let at = fits.only, let new = prices[at].each + by, new.numerator > 0 else { return nil }
            prices[at].each = new
        }
        func pounds(_ value: Rational) -> String { PlainAnswer.money(value) }
        var steps: [Step] = []
        func priced(_ at: Int, _ said: String) {
            guard let some = prices[at].some, prices[at].pack == nil, !prices[at].isUsed else { return }
            steps.append(Step("Find the price of one", "Divide the price of \(some.count) by \(some.count).", [MathLine(PlainAnswer.over(PlainAnswer.decimal(some.total), .integer(some.count)), some.total / Rational(some.count) != nil ? PlainAnswer.decimal((some.total / Rational(some.count))!) : .integer(0))]))
        }
        if case .number(let said, let most) = want {
            guard let at = matching(said), prices.count == 1, prices[at].some == nil, off == nil, let share = most / prices[at].each, share.double < 100_000 else { return nil }
            let count = Int(share.double + 1e-9)
            guard count > 0, let spent = prices[at].each * Rational(count) else { return nil }
            return PlainAnswer.number(Rational(count), sum: .integer(count), [Step("Divide the money by the price of one", share.isInteger ? "" : "Only whole ones can be bought, so round down.", [MathLine(PlainAnswer.over(PlainAnswer.decimal(most), PlainAnswer.decimal(prices[at].each)), PlainAnswer.decimal(share))]),
                                                                   Step("Check it", "\(count) cost \(pounds(spent)).")], form: question.form, text: question.text)
        }
        guard !basket.isEmpty, basket.count <= 6 else { return nil }
        var total = Rational(0), terms: [Expr] = [], lines: [MathLine] = [], costs: [Expr] = []
        for item in basket {
            guard let at = matching(item.said) else { return nil }
            // (6 of a pack of 4 can't be bought. The price of one of them can be asked for, though.)
            if let some = prices[at].some, prices[at].pack == nil, prices.contains(where: { $0.pack != nil && $0.some?.count == some.count }) {
                guard item.count == 1 || item.count % some.count == 0 else { return nil }
            }
            priced(at, item.said); prices[at].isUsed = true
            if let pack = prices.indices.first(where: { prices[$0].pack != nil && prices[$0].some?.count == prices[at].some?.count && prices[$0].stems.isSuperset(of: prices[at].stems) }) { prices[pack].isUsed = true }
            if prices[at].pack != nil, let single = prices.indices.first(where: { prices[$0].pack == nil && prices[$0].stems.isSubset(of: prices[at].stems) }) { prices[single].isUsed = true }
            guard let cost = prices[at].each * Rational(item.count), let sum = total + cost else { return nil }
            total = sum
            costs.append(PlainAnswer.decimal(cost))
            let each = PlainAnswer.decimal(prices[at].each)
            terms.append(item.count == 1 ? each : .multiply([.integer(item.count), each]))
            if item.count > 1 { lines.append(MathLine(.multiply([.integer(item.count), each]), PlainAnswer.decimal(cost))) }
        }
        guard prices.allSatisfy(\.isUsed) else { return nil }
        for (by, _) in rises { steps.append(Step("Change the price of one", by.numerator > 0 ? "Each one costs \(pounds(by)) more." : "Each one costs \(pounds(by.negated)) less.").hinted(nil, by.numerator > 0 ? "Add the extra to the price of one." : "Take the drop off the price of one.")) }
        var sum = terms.count == 1 ? terms[0] : Expr.add(terms)
        if basket.count > 1 || off != nil || paid != nil, !lines.isEmpty { steps.append(Step("Find what \(basket.count > 1 ? "each lot costs" : "they cost")", "Multiply how many there are by the price of one.", lines)) }
        if costs.count > 1 { steps.append(Step("Add them up", "That's the cost of all of it.", off != nil || paid != nil ? [MathLine(.add(costs), PlainAnswer.decimal(total))] : [])) }
        if basket.count == 1, basket[0].count == 1, off == nil, paid == nil, let at = matching(basket[0].said), let some = prices[at].some, prices[at].pack == nil, rises.isEmpty {
            steps = [Step("Divide the price by how many there are", "They all cost the same.")]
            sum = PlainAnswer.over(PlainAnswer.decimal(some.total), .integer(some.count))
        } else if basket.count == 1, basket[0].count > 1, off == nil, paid == nil, !steps.isEmpty {
            steps.append(Step("Multiply by how many are wanted", "They all cost the same."))
        }
        if let off {
            guard let left = (Rational(100) - off).flatMap({ $0 / Rational(100) }), let less = total * left else { return nil }
            steps.append(Step("Take off the discount", "\(PlainAnswer.written(off))% off leaves \(PlainAnswer.written((Rational(100) - off)!))%.", [MathLine(.multiply([PlainAnswer.decimal(total), PlainAnswer.decimal(left)]), PlainAnswer.decimal(less))]).hinted(nil, "Take the \(PlainAnswer.written(off))% from 100%, and find that much of the total."))
            sum = .multiply([basket.count == 1 && basket[0].count == 1 ? sum : PlainAnswer.decimal(total), PlainAnswer.decimal(left)]); total = less
        }
        if case .change = want {
            guard let given = paid, let left = given - total, left.numerator >= 0 else { return nil }
            steps.append(Step("Take it from what was paid", "What's left is the change.")); sum = .add([PlainAnswer.decimal(given), .multiply([.minusOne, PlainAnswer.decimal(total)])]); total = left; paid = nil
        }
        guard paid == nil, total.numerator >= 0 else { return nil }
        return PlainAnswer.number(total, sum: sum, steps, form: question.form, money: "£", text: question.text)
    }
}

extension Collection {
    /// The one thing in it, where there's just one.
    var only: Element? { count == 1 ? first : nil }
}
