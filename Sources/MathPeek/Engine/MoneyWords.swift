import Foundation

/// Money in everyday stories: a deposit and equal payments, a shopping list with its change, a fixed charge
/// and so much an hour, and as many as can be bought. Each price has to be used, and each number, or nothing is said.
enum MoneyWords {
    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static func said(_ value: Rational, _ unit: NumberWords.Unit = .money) -> String { NumberWords.said(value, unit) }
    private static let ask = PercentWords.ask

    private static let price = #"(£\d+(?:\.\d+)?|\d+(?:\.\d+)?p\b)"#
    private static func pounds(_ text: String) -> Rational? { text.hasSuffix("p") ? Rational.parse(String(text.dropLast())).flatMap { $0 / Rational(100) } : NumberWords.size(text) }

    static func problem(_ given: NumberQuestion) -> Problem? {
        guard has(#"£\d|\dp\b"#, given.text), !has(#"\b(?:interest|profit|loss|ratio|exchange|estimate|offers?|free|half[- ]price|better|cheaper|cheapest|best)\b"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        for kind in [payments, charge, most, shopping, missingPrice, hourly, overtime] { if let problem = kind(question) { return problem } }
        return nil
    }

    // MARK: A deposit, then equal payments

    /// "A computer costs £480 plus 20% VAT. Sam pays a deposit of £96 and the rest in 12 equal monthly payments. How much is each payment?"
    private static func payments(_ question: NumberQuestion) -> Problem? {
        guard has(#"\b(?:payments?|instal?lments?)\b"#, question.text) else { return nil }
        // "over 3 years in equal monthly payments": 36 of them.
        var text = question.text
        if let found = groups(#"\b(?:over|for) (\d+|one|two|three|four|five) years?,? (?:in|by|with) (?:equal )?monthly (?:equal )?(payments|instal?lments)\b"#, in: text), let years = NumberQuestion.count(found[1]) { text = text.replacingOccurrences(of: found[0], with: "in \(12 * years) equal monthly \(found[2])") }
        if let found = groups(#"\bin (?:equal )?monthly (?:equal )?(payments|instal?lments),? over (\d+|one|two|three|four|five) years?\b"#, in: text), let years = NumberQuestion.count(found[2]) { text = text.replacingOccurrences(of: found[0], with: "in \(12 * years) equal monthly \(found[1])") }
        var rest = Telling(text), steps: [Step] = []
        let part = #"(£\d+(?:\.\d+)?|\d+(?:\.\d+)?%|\d+/\d+)"#
        // The payments first: how many, and how much each where that's told.
        var each: Rational?, count: Rational?
        if let found = rest.take(#"\b(?:the )?(?:rest|remainder|balance|remaining (?:amount|money|cost)|then|and|plus|followed by|makes?|in|by|with|of|over)? ?(?:(?:the )?(?:rest|remainder|balance)? ?(?:is paid|pays?|paid)? ?(?:in|by|with|over) )?(\d+) (?:more )?(?:equal )?(?:(?:monthly|weekly|yearly|annual) )?(?:equal )?(?:payments|instal?lments)(?: of \#(price)(?: each)?)?"#) {
            count = Rational.parse(found[1])
            if !found[2].isEmpty { each = pounds(found[2]) }
            // (Said to be the rest, or nothing says what the payments are for.)
            if each == nil, !has(#"\b(?:rest|remainder|balance|remaining)\b"#, text), !has(#"\bthen (?:makes? |pays? )?\d+ equal\b|\band (?:then )?\d+ equal\b"#, text) { return nil }
        }
        guard let count, count.numerator > 0 else { return nil }
        _ = rest.take(#"\b(?:(?:he|she|they|[A-Z][a-z]+) )?(?:pays?|paid|is paid) (?:off )?(?:the )?(?:rest|remainder|balance|remaining (?:amount|money|cost))(?: of the (?:cost|price|money))?\b"#)
        _ = rest.take(#"\bthe (?:rest|remainder|balance)\b"#)
        guard let down = rest.take(#"\b(?:a |an )?(?:initial )?deposit (?:of|is) \#(part)(?: of (?:the|this|its) (?:(?:cash|total|full) )?(?:price|cost|amount))?|\b\#(part) (?:of (?:the|this|its) (?:(?:cash|total|full) )?(?:price|cost|amount) )?(?:as a |as an initial )?deposit\b"#) else { return nil }
        guard let found = rest.take(#"\b(?:costs?|(?:cash |full |total )?(?:price|cost)(?: of (?:the|a|an) [a-z ]+?)? (?:is|of|was)|buys? [^.£]*? for|for|priced at|worth) \#(price)(?: (?:plus|\+) (?:vat (?:at|of) )?(\d+(?:\.\d+)?)%(?: vat)?)?"#), var cost = pounds(found[1]) else { return nil }
        if !found[2].isEmpty {
            guard has(#"\bvat\b"#, found[0]), let rate = Rational.parse(found[2]), let tax = (cost * rate).flatMap({ $0 / Rational(100) }), let all = cost + tax else { return nil }
            steps.append(Step("Add on the VAT", "", [line("\(NumberWords.written(rate))% of \(said(cost))", said(tax)), line("\(said(cost)) + \(said(tax))", said(all))]))
            cost = all
        }
        // "How much more than £600 does she pay?": the price again.
        if each != nil, let than = rest.take(#"\bthan \#(price)(?= )"#, leaving: "than that") { guard pounds(than[1]) == cost else { return nil } }
        guard !rest.has(#"[\d%£]"#), let asked = NumberQuestion.sentences(rest.text).last else { return nil }
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ")
        guard rest.isSpent(allowing: "then|monthly|weekly|each|every|equal|total|also|makes|first") else { return nil }
        let written = down[1] + down[2]
        let deposit: Rational
        if written.hasPrefix("£") { guard let size = pounds(written) else { return nil }; deposit = size } else {
            guard let share = NumberWords.size(written), let size = share * cost else { return nil }
            deposit = size
            steps.append(Step("Find the deposit", "", [line("\(written) of \(said(cost))", said(size))]))
        }
        if let each {
            // All of it, or how much more than paying at once.
            guard let paid = each * count, let total = deposit + paid else { return nil }
            steps.append(Step("Find what all the payments come to", "", [line("\(NumberWords.written(count)) × \(said(each))", said(paid))]))
            steps.append(Step("Add the deposit", "", [line("\(said(deposit)) + \(said(paid))", said(total))]))
            let isMore = has(#"\b(?:how much (?:more|extra)|more expensive|difference|extra|save)\b"#, asked)
            guard isMore || has(#"\b(?:total|altogether|in all)\b"#, asked) else { return nil }
            var value = total
            if isMore { guard let gap = total - cost, gap.numerator > 0 else { return nil }; steps.append(Step("Take away the price", "", [line("\(said(total)) − \(said(cost))", said(gap))])); value = gap }
            guard !has(#"\b(?:percentage|fraction|each|per)\b"#, asked), let answer = NumberWords.answer(.exact(value), .money, question.form, steps: &steps) else { return nil }
            return NumberWords.told(isMore ? "how much more" : "the total", answer, steps)
        }
        guard let left = cost - deposit, left.numerator > 0, let one = left / count, has(#"\b(?:each|every|one|monthly|weekly|per) (?:monthly |weekly |equal )*(?:payment|instal?lment|month|week)\b|\bmonthly (?:payment|instal?lment)\b"#, asked), !has(#"\b(?:total|percentage|fraction|more|less)\b"#, asked) else { return nil }
        steps.append(Step("Take off the deposit", "", [line("\(said(cost)) − \(said(deposit))", said(left))]))
        steps.append(Step("Share it between the payments", "", [line("\(said(left)) ÷ \(NumberWords.written(count))", said(one))]))
        guard let answer = NumberWords.answer(.exact(one), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told("each payment", answer, steps)
    }

    // MARK: A fixed charge and so much for each

    /// "A plumber charges £35 plus £28 per hour. He works for 3 hours. How much does he charge?", "His bill is £147. How many hours did he work?"
    private static func charge(_ question: NumberQuestion) -> Problem? {
        var rest = Telling(question.text)
        let fee = #"(?:fixed|call[- ]?out|standard|booking|basic|initial|joining|hire|delivery|standing)"#
        guard let found = rest.take(#"\b(?:charges?|costs?|(?:is|has)) (?:a |an )?(?:\#(fee) (?:charge|fee|cost) of )?\#(price)(?: (?:\#(fee) )?(?:charge|fee)| to start| per (?:month|day))? ?(?:,? ?plus|,? and|\+|,? then) (?:a further |another |then |an extra )?\#(price) (?:per|an?|for (?:each|every)|each|every) ([a-z]+)(?: (?:worked|of hire|travelled|used|sent|driven|he works|she works|it is hired))?"#),
              let start = pounds(found[1]), let each = pounds(found[2]) else { return nil }
        // (So much a month and so much a text is one month's bill.)
        let unit = found[3].lowercased(), units = unit.hasSuffix("s") ? unit : unit + "s"
        guard unit.count >= 2, let last = NumberQuestion.sentences(rest.text).last else { return nil }
        let isMonth = has(#" per (?:month|day)\b"#, found[0].replacingOccurrences(of: #"(?:per|an?|each|every) [a-z]+(?: [a-z ]+)?$"#, with: "", options: .regularExpression))
        if isMonth { guard !has(#"\b(?:months|days|year)\b"#, rest.text) else { return nil } }
        func finish(_ value: Rational, _ steps: [Step], _ unit: NumberWords.Unit, _ name: String) -> Problem? {
            var steps = steps
            guard let answer = NumberWords.answer(.exact(value), unit, question.form, steps: &steps) else { return nil }
            return NumberWords.told(name, answer, steps)
        }
        let same = "\(NSRegularExpression.escapedPattern(for: unit))s?"
        if let many = rest.take("(?<![£\\d.])(\\d+(?:\\.\\d+)?|\\d+ \\d/\\d) \(same)\\b"), let n = NumberWords.size(many[1]) {
            guard !rest.has(#"[\d%£]"#), has(#"^(?:\#(ask)|how much)\b"#, last), !has(#"\b(?:change|more|less|left|each|per|percentage|difference|average)\b"#, last), let more = n * each, let all = start + more else { return nil }
            rest.text = rest.text.replacingOccurrences(of: #"[^.?]*[.?]?$"#, with: " ", options: .regularExpression).replacingOccurrences(of: NumberQuestion.sentences(rest.text).last ?? "", with: " ")
            guard rest.isSpent(allowing: "total") else { return nil }
            return finish(all, [Step("Find the cost of the \(units)", "", [line("\(NumberWords.said(n)) × \(said(each))", said(more))]), Step("Add the fixed charge", "", [line("\(said(start)) + \(said(more))", said(all))])], .money, "the total charge")
        }
        guard has("\\bhow (?:many \(same)|long|far)\\b", last), rest.take(#"\bhow (?:many|long|far) [^.?\d£]*[.?]?$"#) != nil, let total = rest.takeAmount(), let all = total.inPounds, !rest.has(#"[\d%£]"#), rest.isSpent(allowing: "total"), let left = all - start, let n = left / each, n.numerator > 0, n.isInteger || NumberWords.stops(n) else { return nil }
        // (How long, where it's by the hour; how far, where it's by the mile.)
        let isTime = ["hour", "day", "minute", "week"].contains(unit), isLength = ["mile", "km", "kilometre"].contains(unit)
        guard has(#"\bhow many\b"#, last) || has(#"\bhow long\b"#, last) && isTime || has(#"\bhow far\b"#, last) && isLength else { return nil }
        return finish(n, [Step("Take off the fixed charge", "", [line("\(said(all)) − \(said(start))", said(left))]), Step("Divide by the cost of one \(unit)", "", [line("\(said(left)) ÷ \(said(each))", NumberWords.said(n))])], isTime || isLength ? .measure(unit == "km" ? "km" : units) : .none, "how many")
    }

    // MARK: As many as can be bought

    /// "Stamps cost 65p each. How many stamps can Al buy with £10?", "He buys as many as he can. How much change does he get?"
    private static func most(_ question: NumberQuestion) -> Problem? {
        var rest = Telling(question.text)
        guard has(#"\bhow many\b|\bgreatest number\b|\bmaximum number\b|\blargest number\b|\bas many\b"#, rest.text),
              let one = rest.take(#"\b(?:an? |each |one |the )?([a-z]+(?: [a-z]+){0,2}?) (?:costs?|are|is|is sold for|are sold for|sell for|sells for) \#(price)(?: (?:each|for one|per [a-z]+|every one))?(?=[.,]| and\b)"#), let each = pounds(one[2]), each.numerator > 0 else { return nil }
        let thing = PercentWords.words(one[1])
        guard let last = NumberQuestion.sentences(rest.text).last else { return nil }
        let asksChange = has(#"\bhow much (?:change|money)\b|\bwhat change\b|\#(ask) (?:the |his |her )?change\b"#, last), asksMany = !asksChange && has(#"\bhow many\b|\b(?:greatest|maximum|largest) number\b"#, last)
        guard asksMany || asksChange && has(#"\bas many\b[^.]*\bcan\b|\bas many\b[^.]*\bpossible\b|\b(?:greatest|maximum|largest) (?:possible )?number\b"#, rest.text) else { return nil }
        guard let money = rest.takeAmount(), let all = money.inPounds, !rest.has(#"[\d%£]"#), let count = all / each else { return nil }
        // What's counted is what's priced.
        if asksMany { guard has(#"\b(?:buy|bought|afford|get|purchase)\b"#, last), let counted = groups(#"\b(?:how many|number of) (?:of (?:these|the) )?(?:whole |full |complete )?([a-z]+(?: [a-z]+)?)"#, in: last)?[1], !PercentWords.words(counted).isDisjoint(with: thing) || has(#"^(?:can|of them|could)\b"#, counted), !has(#"\b(?:more|left|each|change)\b"#, last) else { return nil } }
        else { guard !has(#"\b(?:more|need|each)\b"#, last) else { return nil } }
        rest.text = rest.text.replacingOccurrences(of: #"\bas many (?:[a-z ]+? )?as (?:he|she|they|possible|[A-Z][a-z]+)(?: (?:can|could|possibly can))?"#, with: " ", options: [.regularExpression, .caseInsensitive])
        rest.text = rest.text.replacingOccurrences(of: NumberQuestion.sentences(rest.text).last ?? "", with: " ")
        guard rest.isSpent(allowing: "only") else { return nil }
        let whole = count.numerator / count.denominator
        guard whole >= 1 else { return nil }
        var steps = [Step("Divide the money by the price of one", "", [line(each.double < 1 ? "\(NumberWords.written((all * Rational(100))!))p ÷ \(NumberWords.written((each * Rational(100))!))p" : "\(said(all)) ÷ \(said(each))", NumberWords.longhand(.exact(count)))])]
        if !count.isInteger { steps.append(Step("Round down", "There isn't enough for another whole one.", [])) }
        if asksMany { return NumberWords.told("how many", "\(whole)", steps) }
        guard let spent = each * Rational(whole), let left = all - spent else { return nil }
        steps.append(Step("Find what they cost", "Multiply how many there are by the price of one.", [line("\(whole) × \(said(each))", said(spent))]))
        steps.append(Step("Take it from the money", "", [line("\(said(all)) − \(said(spent))", said(left))]))
        guard left.numerator > 0, let answer = NumberWords.answer(.exact(left), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told("the change", answer, steps)
    }

    // MARK: A shopping list

    /// "Tim buys 3 pens at 35p each and 2 books at £4.50 each. He pays with a £20 note. How much change should he get?",
    /// "Tickets cost £7.50 for adults and £4 for children. Work out the total cost for 2 adults and 3 children."
    private static func shopping(_ question: NumberQuestion) -> Problem? {
        guard !question.text.contains("%"), let last = NumberQuestion.sentences(question.text).last, has(#"\b(?:change|total|altogether|how much)\b"#, last), !has(#"\b(?:more|less|difference|each|per|left|average|percentage|fraction|save)\b"#, last) else { return nil }
        var rest = Telling(question.text)
        // What he pays with, for the change.
        let asksChange = has(#"\bchange\b"#, last)
        var paid: Rational?
        if asksChange {
            guard let found = rest.take(#"\b(?:(?:he|she|they|[A-Z][a-z]+) )?(?:pays?|paid|gives?|hands?)(?: (?:the [a-z]+|for (?:them|it|these|everything|the [a-z]+)))?(?: over)?(?: with| using)? (?:an? )?\#(price)(?: note| coin)?\b"#) ?? rest.take(#"\bchange (?:(?:does|will|should|did|do) (?:he|she|they|[A-Z][a-z]+) (?:get|receive|have) )?(?:from|out of) (?:an? )?\#(price)(?: note)?"#, leaving: "change"), let size = pounds(found[1]) else { return nil }
            paid = size
        }
        var prices: [(thing: Set<String>, name: String, each: Rational)] = [], bought: [(count: Rational, at: Int)] = []
        let name = #"([a-z]+(?: of (?!the\b|them\b|these\b)[a-z]+| (?!at\b|for\b|cost|and\b|each\b|with\b|that\b|which\b|of\b)[a-z]+)?)"#
        func add(_ name: String, _ each: Rational) -> Int? {
            let words = PercentWords.words(name)
            guard !words.isEmpty, !prices.contains(where: { $0.thing == words }) else { return nil }
            prices.append((words, name, each))
            return prices.count - 1
        }
        // "3 kg of apples at £1.20 per kg": the price has to be for the unit it's bought in.
        while let found = rest.take(#"(?<![\d.£])\b(\d+(?:\.\d+)?|\d+ \d/\d|\d/\d) ?(kg|g|litres?|metres?|m|km|l) of ([a-z]+(?: (?!at\b|for\b|cost|and\b)[a-z]+)?) (?:at|costing|for|which costs?|that costs?) \#(price) (?:per|a|an|each|for each|for one) (kg|g|litres?|metres?|kilogram|kilo|m|km|l)\b"#) {
            func plain(_ unit: String) -> String { ["kilogram": "kg", "kilo": "kg", "litres": "l", "litre": "l", "metres": "m", "metre": "m"][unit.lowercased()] ?? unit.lowercased() }
            guard plain(found[2]) == plain(found[5]), let size = NumberWords.size(found[1]), size.numerator > 0, let each = pounds(found[4]), let at = add(found[3], each) else { return nil }
            bought.append((size, at))
        }
        // "3 pens at 35p each": how many and how much, together.
        while let found = rest.take(#"(?<![\d.£])\b(\d+|an?|one) \#(name) (?:at|costing|for|priced at|which costs?|that costs?) \#(price)( each| per [a-z]+| for each one)?"#) {
            let isOne = Rational.parse(found[1]) == nil || found[1] == "1"
            guard !found[4].isEmpty || isOne || has(#" at "#, found[0]) && false, let each = pounds(found[3]), let at = add(found[2], each) else { return nil }
            bought.append((isOne ? Rational(1) : Rational.parse(found[1])!, at))
        }
        // "Tickets cost £7.50 for adults and £4 for children."
        if let found = rest.take(#"\b(?:tickets?|entry|admission|entrance)(?: (?:prices?|to [a-z ]+?|for [a-z ]+?))? (?:costs?|is|are) \#(price) (?:for |per )(?:an |a |each )?([a-z]+)(?:,| and|, and) \#(price) (?:for |per )(?:an |a |each )?([a-z]+)"#) {
            guard let a = pounds(found[1]), let b = pounds(found[3]), add(found[2], a) != nil, add(found[4], b) != nil else { return nil }
        }
        // "Pens cost 35p each", "a ruler costs 60p", "An adult ticket costs £8".
        while let found = rest.take(#"\b(?:an? |one |each |the (?:cost|price) of an? )?(?<!\d )\#(name) (?:costs?|is|are) \#(price)(?: each)?(?=[.,;]| and\b)"#) { guard let each = pounds(found[2]), add(found[1], each) != nil else { return nil } }
        guard !prices.isEmpty, !rest.has(#"£|\dp\b"#) else { return nil }
        // How many of each, where that comes by itself.
        while let found = rest.take(#"(?<![\d.£])\b(\d+) ([a-z]+(?: [a-z]+)?)"#) {
            let words = PercentWords.words(found[2]), hits = prices.indices.filter { !prices[$0].thing.isDisjoint(with: words) || (words.contains("children") && prices[$0].thing.contains("child")) || (words.contains("child") && prices[$0].thing.contains("children")) }
            // ("2 adult tickets": both words of one, one word of the other.)
            let best = hits.count > 1 ? hits.filter { prices[$0].thing.intersection(words).count == hits.map { prices[$0].thing.intersection(words).count }.max() } : hits
            guard best.count == 1, let n = Rational.parse(found[1]), n.numerator > 0, !bought.contains(where: { $0.at == best[0] }) else { return nil }
            bought.append((n, best[0]))
        }
        while let found = rest.take(#"\band (?:one|an?) ([a-z]+(?: [a-z]+)?)|\b(?:buys?|bought|for|of) (?:one|an?) ([a-z]+(?: [a-z]+)?)"#) {
            let words = PercentWords.words(found[1] + " " + found[2]), hits = prices.indices.filter { !prices[$0].thing.isDisjoint(with: words) }
            guard hits.count == 1, !bought.contains(where: { $0.at == hits[0] }) else { return nil }
            bought.append((Rational(1), hits[0]))
        }
        // Every price is of something bought, and more than one sum is needed.
        guard Set(bought.map(\.at)).count == prices.count, bought.count >= 2 || asksChange || bought[0].count != Rational(1), !rest.has(#"[\d£%]"#) else { return nil }
        guard let asked = NumberQuestion.sentences(rest.text).last, has(#"^(?:\#(ask)|how much|what)\b"#, asked) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ")
        guard rest.isSpent(allowing: "also|total|both|all"), prices.count > 1 || asksChange else { return nil }
        var total = Rational(0), lines: [MathLine] = []
        for (count, at) in bought {
            guard let cost = count * prices[at].each, let sum = total + cost else { return nil }
            if count != Rational(1) { lines.append(line("\(NumberWords.written(count)) × \(said(prices[at].each))", said(cost))) }
            total = sum
        }
        var steps = lines.isEmpty ? [] : [Step("Find what each lot costs", "Multiply how many there are by the price of one.", lines)]
        if bought.count > 1 { steps.append(Step("Add them up", "", [line(bought.compactMap { ($0.count * prices[$0.at].each).map { said($0) } }.joined(separator: " + "), said(total))])) }
        var value = total
        if let paid {
            guard let left = paid - total, left.numerator > 0 else { return nil }
            steps.append(Step("Take it from the money paid", "", [line("\(said(paid)) − \(said(total))", said(left))]))
            value = left
        }
        guard let answer = NumberWords.answer(.exact(value), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told(paid == nil ? "the total cost" : "the change", answer, steps)
    }

    /// "3 coffees and 2 teas cost £10.80. A coffee costs £2.40. How much does a tea cost?"
    private static func missingPrice(_ question: NumberQuestion) -> Problem? {
        let thing = #"([a-z]+(?: (?!and\b|cost|for\b|is\b)[a-z]+)?)"#
        guard let found = groups(#"^(?:the (?:total )?cost of )?(\d+) \#(thing) and (\d+|an?|one) \#(thing) (?:costs?|is|cost a total of|costs a total of) \#(price)(?: (?:in total|altogether))?[.,] (?:the cost of )?(?:an? |one |each |1 )?\#(thing) (?:costs?|is) \#(price)(?: each)?[.,] (?:how much (?:does|is) (?:the cost of )?|(?:\#(ask)) (?:the )?(?:cost|price) of )(?:an? |one |each |1 )\#(thing)(?: costs?)?[.?]?$"#, in: question.text),
              let n = Rational.parse(found[1]), let total = pounds(found[5]), let known = pounds(found[7]) else { return nil }
        let m = Rational.parse(found[3]) ?? Rational(1), names = [PercentWords.words(found[2]), PercentWords.words(found[4])], told = PercentWords.words(found[6]), asked = PercentWords.words(found[8])
        let own = [names[0].subtracting(names[1]), names[1].subtracting(names[0])]
        guard let at = own.firstIndex(where: { !$0.isDisjoint(with: told) }), own[1 - at].isDisjoint(with: told), !own[1 - at].isDisjoint(with: asked), own[at].isDisjoint(with: asked) else { return nil }
        let counts = [n, m]
        guard counts[1 - at].numerator > 0, let spent = counts[at] * known, let left = total - spent, left.numerator > 0, let one = left / counts[1 - at] else { return nil }
        var steps = [Step("Find the cost of the ones you know", "", [line("\(NumberWords.written(counts[at])) × \(said(known))", said(spent))]), Step("Take it from the total", "", [line("\(said(total)) − \(said(spent))", said(left))])]
        if counts[1 - at] != Rational(1) { steps.append(Step("Share what's left", "", [line("\(said(left)) ÷ \(NumberWords.written(counts[1 - at]))", said(one))])) }
        guard let answer = NumberWords.answer(.exact(one), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told("the cost of one", answer, steps)
    }

    /// "Ben earns £380 for 40 hours' work. How much does he earn per hour?"
    private static func hourly(_ question: NumberQuestion) -> Problem? {
        guard let found = groups(#"^(?:[A-Z][a-z]+|he|she|an? [a-z]+) (?:earns|is paid|gets|was paid|earned|got) £(\d+(?:\.\d+)?) (?:for|when (?:he|she) works|for working) (\d+(?:\.\d+)?) hours(?:'? work)?[.,] (?:how much (?:does|is|did|was) (?:he|she|[A-Z][a-z]+) (?:earn|paid|get|get paid) (?:per|an|each|for (?:each|one)) hour|(?:\#(ask)) (?:his|her|the|[A-Z][a-z]+'s) (?:hourly (?:rate(?: of pay)?|pay|wage)|(?:rate of )?pay (?:per|for (?:one|each)) hour))[.?]?$"#, in: question.text), let all = Rational.parse(found[1]), let hours = Rational.parse(found[2]), hours.numerator > 0, let one = all / hours else { return nil }
        var steps = [Step("Divide the pay by the hours", "", [line("\(said(all)) ÷ \(NumberWords.said(hours))", said(one))])]
        guard let answer = NumberWords.answer(.exact(one), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told("the pay for an hour", answer, steps)
    }

    // MARK: Time and a half

    /// "Jan is paid £12 an hour. At weekends she is paid time and a half. She works 30 hours in the week and 6 hours at the weekend. Work out her total pay."
    private static func overtime(_ question: NumberQuestion) -> Problem? {
        guard has(#"\btime and a (?:half|quarter|third)\b|\bdouble (?:time|pay)\b|\b1½ times\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        guard let rate = rest.take(#"\b(?:is |are |was |gets? |earns? )?(?:paid |earns? )?(?:a (?:normal|basic|standard) (?:rate|pay)(?: of pay)? (?:of|is) )?\#(price) (?:per|an|for each|each|for every|every) hour\b(?: (?:for|on) (?:normal|weekday|week) (?:hours|days|work))?"#), let each = pounds(rate[1]),
              let extra = rest.take(#"\b(?:(?:he|she|they|[A-Z][a-z]+) )?(?:is |are |gets? |earns? )?(?:paid )?(time and a (?:half|quarter|third)|double (?:time|pay))\b(?: (?:for|on|at|when|if)(?: (?:working|(?:he|she) works))?(?: on| at| any| the| all)* ((?:over ?time|weekends?|sundays?|saturdays?|bank holidays?)(?: hours)?))?"#) else { return nil }
        // When that is: "at weekends", "on Sundays", "for overtime".
        let day = #"(over ?time|weekends?|sundays?|saturdays?|bank holidays?)"#
        guard let when = extra[2].isEmpty ? rest.take(#"\b(?:for|on|at)? ?(?:the )?\#(day)\b,?"#)?[1] : groups(day, in: extra[2])?[1] else { return nil }
        let stem = String(when.lowercased().replacingOccurrences(of: " ", with: "").prefix(6))
        let hours = NumberQuestion.every(#"\b(\d+(?:\.\d+)?) (?:normal |extra |of )?(?:hours?)?( ?(?:of )?(?:(?:at|on|during|in|for)(?: the| a| normal)? )?(?:over ?time|weekends?|week|weekdays?|sundays?|saturdays?|mondays?|bank holidays?|normal (?:time|rate|pay))\b| to fridays?)?"#, in: rest.text)
        guard hours.count == 2 else { return nil }
        for one in hours { _ = rest.take(NSRegularExpression.escapedPattern(for: one[0])) }
        let isExtra = hours.map { $0[2].lowercased().replacingOccurrences(of: " ", with: "").contains(stem) }
        guard isExtra.filter({ $0 }).count == 1, let at = isExtra.firstIndex(of: true), let normal = Rational.parse(hours[1 - at][1]), let over = Rational.parse(hours[at][1]) else { return nil }
        let times = has("double", extra[1]) ? Rational(2) : has("half", extra[1]) ? Rational.make(3, 2)! : has("quarter", extra[1]) ? Rational.make(5, 4)! : Rational.make(4, 3)!
        guard !rest.has(#"[\d%£]"#), let last = NumberQuestion.sentences(rest.text).last, has(#"^(?:\#(ask)|how much)\b"#, last), has(#"\b(?:pay|paid|earns?|earned|wages?|total)\b"#, last), !has(#"\b(?:more|less|difference|average|each|per|for the (?:over|week))\b"#, last) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: last, with: " ")
        guard rest.isSpent(allowing: "normal|total|extra"), let first = normal * each, let more = each * times, let second = over * more, let total = first + second else { return nil }
        var steps = [Step("Find the pay for the normal hours", "", [line("\(NumberWords.said(normal)) × \(said(each))", said(first))]),
                     Step("Find the higher rate, then that pay", "\(extra[1].prefix(1).uppercased() + extra[1].dropFirst().lowercased()) is \(NumberWords.said(times)) times the normal rate.", [line("\(NumberWords.said(times)) × \(said(each))", said(more)), line("\(NumberWords.said(over)) × \(said(more))", said(second))]),
                     Step("Add them", "", [line("\(said(first)) + \(said(second))", said(total))])]
        guard let answer = NumberWords.answer(.exact(total), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told("the total pay", answer, steps)
    }
}
