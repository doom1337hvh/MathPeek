import Foundation

/// Money by the hour, "Ana is paid £11.20 per hour. She works 35 hours", what's saved by buying a pack instead of singles, and prices in two currencies:
/// how much dearer one is, where it's cheaper, changing through a third currency, changing what's left back again. Every sentence has to be one of those told here.
enum PayAndPrices {
    static func problem(_ input: String) -> Problem? {
        guard input.contains(where: \.isNumber), Words.has(#"[£€$]|\d ?p\b"#, input), Words.has(#"\b(?:hour|day|sav(?:e|es|ed|ing)|rate|kg|kilograms?|kilos?|euros?|dollars?)\b|="#, input), let question = PlainQuestion.read(input) else { return nil }
        let sentences = DataLists.sentences(Words.numbered(Words.grouped(question.text)))
        guard (2...6).contains(sentences.count) else { return nil }
        var found = pay(question, sentences) ?? saving(question, sentences) ?? weighed(question, sentences) ?? currencies(question, sentences)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    private static let price = #"(?:£ ?\d+(?:\.\d+)?|\d+(?:\.\d+)? ?p(?:ence)?)"#
    private static func pounds(_ text: String) -> Rational? {
        text.contains("£") ? Words.value(text.replacingOccurrences(of: #"[£ ]"#, with: "", options: .regularExpression)) : Words.value(text.replacingOccurrences(of: #" ?p(?:ence)?$"#, with: "", options: .regularExpression)).flatMap { $0 / Rational(100) }
    }
    private static func show(_ value: Rational) -> Expr { PlainAnswer.decimal(value) }

    /// An amount of money, to the penny where it doesn't come out in whole pence.
    private static func amount(_ value: Rational, sum: Expr, _ steps: [Step], _ sign: String, _ question: PlainQuestion) -> Problem? {
        var form = question.form
        if !form.isRounded, let pence = value * Rational(100), !pence.isInteger { form.places = 2 }
        return PlainAnswer.number(value, sum: sum, steps, form: form, money: sign, text: question.text)
    }

    // MARK: Pay

    private static func pay(_ question: PlainQuestion, _ sentences: [String]) -> Problem? {
        let who = #"(?:[A-Z][a-z]+|he|she|they)"#, period = "(hour|day|week)"
        guard sentences.count <= 3, let m = Words.groups("^\(who) (?:is|are|gets|get)? ?(?:earns?|gets?|paid)(?: a rate of| at a rate of)? (\(price)) (?:per|an?|for each|for every|each|every) \(period)(?: (?:and|when|if) (?:he |she |they )?(works? .+))?$", in: sentences[0]), let rate = pounds(m[1]), rate.numerator > 0 else { return nil }
        let unit = m[2].lowercased()
        guard let ask = sentences.last else { return nil }
        var told = Array(sentences.dropFirst().dropLast())
        if !m[3].isEmpty { told.insert("he " + m[3], at: 0) }
        guard let fact = told.only else { return nil }
        // "He works 7 hours each day for 5 days", "She works 35 hours a week"
        if let w = Words.groups("^(?:(?:1|one|this|last|(?:1|one) particular) week,? )?\(who) (?:works?|worked)(?: for)? (\\d+(?:\\.\\d+)?) \(period)s?(?: (?:a|per|each|every|on each of|for each of) (?:(\\d+) )?(days?|weeks?))?(?:,? (?:for|on) (\\d+) (days|weeks)|,? (\\d+) (days) a week)?(?: (?:1|one|this|last|that) week)?$", in: fact), w[2].lowercased() == unit, let n = Words.value(w[1]) {
            var count = n, sum = show(n), per = w[4].isEmpty ? "" : Words.stem(w[4])
            let more = [w[3], w[5], w[7]].filter { !$0.isEmpty }
            guard more.count <= 1 else { return nil }
            if let more = more.first, let times = Int(more), times > 0 {
                let of = Words.stem(!w[3].isEmpty ? w[4] : w[5].isEmpty ? w[8] : w[6])
                guard per == of || (per == "day" && of == "day") || (!w[3].isEmpty), let all = count * Rational(times) else { return nil }
                count = all; sum = sum * .integer(times); per = of == "day" ? "" : "all"
            }
            guard unit != per else { return nil }
            guard let a = Words.groups("^(?:how much (?:is|does|did|will|was|do|are)|(?:work out|find|calculate) how much) (?:\(who))(?: is| are| was| will)? ?(?:be )?(?:paid|earns?|gets?|get paid|earned|gets paid)(.*)$", in: ask).map({ $0[1] }) ?? Words.groups("^(?:work out|find|calculate|what (?:is|are|was)) (?:[A-Z][a-z]+'s|his|her|their) (?:total )?(?:pay|wages?|earnings)(.*)$", in: ask).map({ $0[1] }) else { return nil }
            let tail = a.trimmingCharacters(in: .whitespaces).lowercased()
            var times = 1
            if per == "week" {
                if let k = Words.groups(#"^(?:in|for|over|after) (\d+) weeks$"#, in: tail).flatMap({ Int($0[1]) }) { times = k } else { guard Words.has(#"^(?:in|for|each|per|a|every|in an?|in each|in (?:1|one)|for (?:1|one)|for the|for a|in the)? ?(?:(?:1|one) )?week$"#, tail) else { return nil } }
            } else if per == "day" { guard Words.has(#"^(?:in|each|per|a|every|in an?|in 1) ?(?:1 )?day$"#, tail) else { return nil } }
            else { guard tail.isEmpty || Words.has(#"^(?:altogether|in total|in all|for this(?: work)?|for (?:these|the|this|that) (?:hours|days|weeks?|work|job)|in (?:the|that|this) (?:week|month)|(?:that|this|last|in 1|each|a|per) week)$"#, tail) else { return nil } }
            guard let hours = count * Rational(times), let total = hours * rate else { return nil }
            var steps: [Step] = []
            if hours != n { steps.append(Step("Find how many \(unit)s altogether", "", [MathLine(times > 1 ? sum * .integer(times) : sum, show(hours))])) }
            steps.append(Step("Multiply by the pay for each \(unit)", "It's \(PlainAnswer.money(rate)) for every \(unit)."))
            return amount(total, sum: show(hours) * show(rate), steps, "£", question)
        }
        // "One week he earns £420. How many hours did he work?"
        if let w = Words.groups("^(?:(?:1|one|last|this|in (?:1|one)|(?:1|one) particular) (?:week|day|month),? )?\(who) (?:earns?|earned|is paid|was paid|gets?|got) (\(price))(?: (?:1|one|last|this|in (?:1|one)|for (?:1|one)|in a) (?:week|day|month))?$", in: fact), let all = pounds(w[1]), all.numerator > 0,
           Words.has("^(?:work out |find |calculate )?(?:how many|the number of) \(unit)s (?:does |did |has )?\(who) (?:works?|worked)(?: (?:that|this|last|in that|in the) (?:week|day|month))?$", ask), let count = all / rate {
            return PlainAnswer.number(count, sum: PlainAnswer.over(show(all), show(rate)), [Step("Divide by the pay for each \(unit)", "It's \(PlainAnswer.money(rate)) for every \(unit).")], form: question.form, unit: unit + "s", text: question.text)
        }
        return nil
    }

    // MARK: A pack instead of singles

    private static func saving(_ question: PlainQuestion, _ given: [String]) -> Problem? {
        guard let ask = given.last, let a = Words.groups(#"^(?:work out |find |calculate )?how much (?:money |cheaper |less )?(?:do you|does [A-Za-z]+|did [A-Za-z]+|would you|would [A-Za-z]+|can you|will you|will [A-Za-z]+|could you|you|[A-Za-z]+|is|are|would be|will be)?(?: be)? ?(?:saves?|saved)( by .+| if .+)?$|^(?:work out|find|calculate) the (?:saving|amount saved|money saved)( by .+| if .+| when .+)?$"#, in: ask) else { return nil }
        let sentences = given.dropLast().flatMap { $0.replacingOccurrences(of: #",? (?:and|but|or) (?=(?:an?|1|single|individual) (?:single |individual )?[a-z]+ (?:costs?|are|is)\b)"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive]).components(separatedBy: "\u{1}") }
        guard (1...3).contains(sentences.count) else { return nil }
        var packs: [(count: Int, price: Rational)] = [], noun: String?
        func add(_ count: Int, _ thing: String, _ cost: String) -> Bool {
            let stem = Words.stem(thing.split(separator: " ").last.map(String.init) ?? thing)
            guard noun == nil || noun == stem, count > 0, let cost = pounds(cost), !packs.contains(where: { $0.count == count }) else { return false }
            noun = stem; packs.append((count, cost)); return true
        }
        for sentence in sentences {
            if let m = Words.groups("^(?:an?|1|the|each) (?:pack|box|bag|multipack|crate|tray|carton|case|tub|bunch|packet) of (\\d+) ([a-z ]+?) (?:costs?|is|sells for) (\(price))$|^(\\d+) ([a-z ]+?) costs? (\(price))$", in: sentence), let n = Int(m[1] + m[4]) { guard add(n, m[2] + m[5], m[3] + m[6]) else { return nil }; continue }
            if let m = Words.groups("^[a-z ]+? (?:costs?|is) (\(price)) for (\\d+) ([a-z]+),? (?:or|and) (\(price)) for (\\d+) ([a-z]+)$", in: sentence), let n = Int(m[2]), let k = Int(m[5]) { guard add(n, m[3], m[1]), add(k, m[6], m[4]) else { return nil }; continue }
            if let m = Words.groups("^(?:(?:an?|1|each) )?(single|individual)? ?([a-z]+) (?:costs?|are|is|sell for|sells for) (\(price))( each)?$", in: sentence), !m[1].isEmpty || !m[4].isEmpty || Words.has(#"^(?:an?|1|each) "#, sentence) { guard add(1, m[2], m[3]) else { return nil }; continue }
            return nil
        }
        guard packs.count == 2, let single = packs.first(where: { $0.count == 1 }), let pack = packs.first(where: { $0.count > 1 }), Words.every(#"\d+(?:\.\d+)?"#, in: a[1] + a[2]).allSatisfy({ $0[0] == String(pack.count) || $0[0] == "1" }), !Words.has(#"%|£|\bpercent|\beach\b|\b\d+ (?:packs|boxes|bags)\b"#, a[1] + a[2]),
              let apart = single.price * Rational(pack.count), let saved = apart - pack.price, saved.numerator > 0 else { return nil }
        return amount(saved, sum: show(apart) - show(pack.price), [Step("Find what \(pack.count) single ones cost", "Multiply the price of one by how many.", [MathLine(.integer(pack.count) * show(single.price), show(apart))]), Step("Take away the price of the \(pack.count) together", "The difference is what's saved.")], "£", question)
    }

    // MARK: Things sold by weight

    /// "Apples cost £1.80 per kg. Pears cost £2.40 per kg. Work out the cost of 3 kg of apples and 500 g of pears."
    private static func weighed(_ question: PlainQuestion, _ sentences: [String]) -> Problem? {
        let thing = "([a-z]+(?: [a-z]+)?)", kilo = "(?:kg|kilograms?|kilos?)", who = "(?:[A-Z][a-z]+|he|she|they)"
        var prices: [(thing: String, each: Rational)] = [], basket: [(kg: Rational, thing: String)] = [], paid: Rational?, steps: [Step] = []
        /// "3 kg of apples and 500 g of pears"
        func list(_ words: String) -> [(kg: Rational, thing: String)]? {
            var items: [(kg: Rational, thing: String)] = []
            for part in words.replacingOccurrences(of: #",? and |, "#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}") {
                guard let m = Words.groups("^(\\d+(?:\\.\\d+)?|half a|1/2 a|1) ?(kg|kilograms?|kilos?|g|grams?) of \(thing)$", in: part), let n = Words.has("half|/", m[1]) ? Rational.make(1, 2) : Words.value(m[1]), n.numerator > 0, let kg = m[2].lowercased().hasPrefix("g") ? n / Rational(1000) : n else { return nil }
                items.append((kg, Words.stem(m[3])))
            }
            return Set(items.map(\.thing)).count == items.count ? items : nil
        }
        for sentence in sentences.dropLast() {
            if basket.isEmpty, let m = Words.groups("^\(who) (?:buys?|bought|wants|needs) (.+)$", in: sentence), let items = list(m[1]) { basket = items; continue }
            if paid == nil, let m = Words.groups("^\(who) (?:pays?|paid) (?:for (?:them|it|these|this) )?with an? (£ ?\\d+)(?: note)?$", in: sentence) { paid = pounds(m[1]); continue }
            for clause in sentence.replacingOccurrences(of: ",? and (?=[a-z]+(?: [a-z]+)? (?:costs?|are|is) )", with: "\u{1}", options: [.regularExpression, .caseInsensitive]).components(separatedBy: "\u{1}") {
                if let m = Words.groups("^(?:the (?:cost|price) of )?\(thing) (?:costs?|is|are) (\(price)) (?:per|a|for 1|for each|for every|each|for a) ?\(kilo)$", in: clause), let each = pounds(m[2]) { prices.append((Words.stem(m[1]), each)); continue }
                if let m = Words.groups("^(\\d+(?:\\.\\d+)?) ?(kg|g) of \(thing) costs? (\(price))$", in: clause), let n = Words.value(m[1]), let all = pounds(m[4]), let kg = m[2] == "g" ? n / Rational(1000) : n, let each = all / kg, let pence = each * Rational(100), pence.isInteger {
                    prices.append((Words.stem(m[3]), each)); steps.append(Step("Find the price of 1 kg", "Divide the price by how many kilograms there are.", [MathLine(PlainAnswer.over(show(all), show(kg)), show(each))])); continue
                }
                return nil
            }
        }
        guard !prices.isEmpty, Set(prices.map(\.thing)).count == prices.count, let ask = sentences.last else { return nil }
        var wantsChange = false
        if Words.has("^(?:(?:work out|find|calculate) )?how much change (?:does|did|should|will) \(who) (?:get|receive)$|^(?:work out|find|calculate) (?:the|his|her|their|[A-Z][a-z]+'s) change$", ask) { wantsChange = true }
        else if basket.isEmpty, let m = Words.groups("^(?:work out|find|calculate|what is) the (?:total )?(?:cost|price) of (.+)$|^how much (?:do|does|will|would) (.+) cost(?: altogether| in total)?$", in: ask), let items = list(m[1] + m[2]) { basket = items }
        else if !Words.has("^(?:work out|find|calculate) the total (?:cost|amount \(who) pays?)$|^(?:(?:work out|find|calculate) )?how much (?:(?:does|did|will) )?\(who) (?:pays?|spends?)(?: altogether| in total)?$", ask) { return nil }
        guard !basket.isEmpty, wantsChange == (paid != nil), Set(basket.map(\.thing)) == Set(prices.map(\.thing)) else { return nil }
        var total = Rational(0), terms: [Expr] = [], lines: [MathLine] = []
        for item in basket {
            guard let each = prices.first(where: { $0.thing == item.thing })?.each, let cost = each * item.kg, let next = total + cost else { return nil }
            total = next; terms.append(show(item.kg) * show(each)); lines.append(MathLine(show(item.kg) * show(each), show(cost)))
        }
        let isSmall = basket.contains { $0.kg < Rational(1) }
        let each = Step("Multiply each weight by its price for 1 kg", isSmall ? "Use kilograms: 1000 g is 1 kg." : "", basket.count > 1 || wantsChange ? lines : [])
        let sum: Expr = terms.count == 1 ? terms[0] : .add(basket.compactMap { item in prices.first { $0.thing == item.thing }.flatMap { $0.each * item.kg }.map(show) })
        if wantsChange, let paid, let left = paid - total {
            guard left.numerator >= 0 else { return nil }
            return amount(left, sum: show(paid) - show(total), steps + [each] + (terms.count > 1 ? [Step("Add them", "", [MathLine(sum, show(total))])] : []) + [Step("Take it from what was paid", "What's left is the change.")], "£", question)
        }
        return amount(total, sum: sum, steps + [each] + (terms.count > 1 ? [Step("Add them", "")] : []), "£", question)
    }

    // MARK: Two currencies

    private static let cash = #"(?:[£€$] ?\d+(?:\.\d+)?|\d+(?:\.\d+)? (?:euros?|dollars?|pounds?)\b)"#
    private static func sign(_ word: String) -> String? {
        let lower = word.lowercased()
        return lower.contains("£") || lower.contains("pound") ? "£" : lower.contains("€") || lower.contains("euro") ? "€" : lower.contains("$") || lower.contains("dollar") ? "$" : nil
    }
    private static func coins(_ text: String) -> (sign: String, value: Rational)? {
        guard let sign = sign(text), let value = Words.groups(#"(\d+(?:\.\d+)?)"#, in: text).flatMap({ Words.value($0[1]) }), value.numerator > 0 else { return nil }
        return (sign, value)
    }
    private static func said(_ value: Rational, _ sign: String) -> String { sign + PlainAnswer.money(value).replacingOccurrences(of: "£", with: "") }

    private static func currencies(_ question: PlainQuestion, _ sentences: [String]) -> Problem? {
        guard Words.has("\(cash) ?(?:=|is worth|is equal to|equals|is) ?\(cash)", question.text), let ask = sentences.last else { return nil }
        // How much of the second there is for one of the first.
        var rates: [(from: String, to: String, top: Rational, bottom: Rational)] = [], told: [String] = []
        for sentence in sentences.dropLast() {
            if let m = Words.groups("^(?:(?:the )?(?:exchange )?rates? (?:is|are|was|of) )?(\(cash)) ?(?:=|is worth|is equal to|equals|is) ?(\(cash))(?:(?:,| and|, and) (\(cash)) ?(?:=|is worth|is equal to|equals|is) ?(\(cash)))?$", in: sentence) {
                for (a, b) in [(m[1], m[2]), (m[3], m[4])] where !a.isEmpty { guard let one = coins(a), let two = coins(b), one.sign != two.sign else { return nil }; rates.append((one.sign, two.sign, two.value, one.value)) }
            } else { told.append(sentence) }
        }
        /// An amount changed into another currency at a rate that's told, with its line of working.
        func change(_ value: Rational, _ from: String, _ to: String) -> (Rational, Expr)? {
            guard let rate = rates.filter({ ($0.from == from && $0.to == to) || ($0.from == to && $0.to == from) }).only else { return nil }
            let (top, bottom) = rate.from == from ? (rate.top, rate.bottom) : (rate.bottom, rate.top)
            guard let up = value * top, let result = up / bottom else { return nil }
            let sum = top == Rational(1) ? show(value) : show(value) * show(top)
            return (result, bottom == Rational(1) ? sum : PlainAnswer.over(sum, show(bottom)))
        }
        func name(_ sign: String) -> String { ["£": "pounds", "€": "euros", "$": "dollars"][sign] ?? sign }

        // "Convert $260 to euros", at a rate for more than 1 or by way of a third currency.
        if told.isEmpty, let m = Words.groups("^(?:convert|change|exchange) (\(cash)) (?:to|into) (pounds|euros|dollars)$", in: ask), let have = coins(m[1]), let want = sign(m[2]), have.sign != want {
            if rates.count == 1, let done = change(have.value, have.sign, want) { return amount(done.0, sum: done.1, [Step("Use the exchange rate", "\(said(rates[0].bottom, rates[0].from)) is \(said(rates[0].top, rates[0].to)).")], want, question) }
            guard rates.count == 2, let middle = ["£", "€", "$"].first(where: { $0 != have.sign && $0 != want }), let first = change(have.value, have.sign, middle), let second = change(first.0, middle, want) else { return nil }
            return amount(second.0, sum: second.1, [Step("Change to \(name(middle)) first", "That's what both rates are given in. Is it more of them or fewer? Multiply or divide by the rate.", [MathLine(first.1, show(first.0))]), Step("Change the \(name(middle)) to \(name(want))", "Now use the other rate.")], want, question)
        }
        guard rates.count == 1 else { return nil }
        // "Tom changes £500 to dollars. He spends $400 and changes the rest back to pounds. How many pounds does he get back?"
        if (1...3).contains(told.count), let m = Words.groups("^[A-Z][a-z]+ (?:changes|changed|exchanges|exchanged|converts) (\(cash)) (?:to|into|for) (pounds|euros|dollars)$", in: told[0]), let have = coins(m[1]), let abroad = sign(m[2]), abroad != have.sign,
           let n = Words.groups("^(?:he|she|[A-Z][a-z]+) (?:spends|spent) (\(cash))(?: (?:in|on) [a-z ]+?)?(?:,? and(?: then)?|\\. (?:he|she|[A-Z][a-z]+)(?: then)?) (?:changes|changed|exchanges|exchanged|converts) (?:the (?:rest|remaining (?:money|euros|dollars|pounds)|money (?:he|she) has left)|what (?:is left|he has left|she has left)) (?:back )?(?:to|into) (pounds|euros|dollars)(?: at the same (?:exchange )?rate)?$", in: told.dropFirst().joined(separator: ". ")), let spent = coins(n[1]), spent.sign == abroad, sign(n[2]) == have.sign,
           Words.has("^how (?:many \(name(have.sign))|much(?: money)?(?: in \(name(have.sign)))?) (?:does|did|will) (?:he|she|[A-Z][a-z]+) (?:get|receive|have)(?: back)?(?: in \(name(have.sign)))?$", ask),
           let got = change(have.value, have.sign, abroad), let left = got.0 - spent.value, left.numerator > 0, let back = change(left, abroad, have.sign) {
            return amount(back.0, sum: back.1, [Step("Change the money to \(name(abroad))", "Use the rate: should there be more of them or fewer?", [MathLine(got.1, show(got.0))]), Step("Take away what's spent", "Both are in \(name(abroad)) now.", [MathLine(show(got.0) - show(spent.value), show(left))]), Step("Change the rest back", "Do the opposite of what you did to change it.")], have.sign, question)
        }
        // "A pair of jeans costs £34 in London and €41.80 in Paris."
        let place = #"((?:the )?[A-Za-z]+(?: [A-Z][a-z]+)?)"#
        var prices: [(place: String, sign: String, value: Rational)] = [], thing: Set<String>?
        func add(_ what: String, _ cost: String, _ at: String) -> Bool {
            let stems = Set(Words.stems(what)).subtracting(["same", "an", "a", "the"].map(Words.stem))
            guard thing == nil || thing == stems || stems.isEmpty || stems == ["it"], let cost = coins(cost) else { return false }
            thing = thing ?? stems; prices.append((at, cost.sign, cost.value)); return true
        }
        for sentence in told {
            if let m = Words.groups("^(.+?) costs? (\(cash)) in \(place)(?:,? (?:and|but)|,) (?:(?:the same [a-z ]+?|it) costs? )?(\(cash)) in \(place)$", in: sentence) { guard prices.isEmpty, add(m[1], m[2], m[3]), add("", m[4], m[5]) else { return nil }; continue }
            if let m = Words.groups("^in \(place),? ((?:the same|an?|the|it)(?: [a-z ]+?)?) costs? (\(cash))$", in: sentence) { guard add(m[2], m[3], m[1]) else { return nil }; continue }
            if let m = Words.groups("^((?:the same|an?|the|it)(?: [a-z ]+?)?) costs? (\(cash)) in \(place)$", in: sentence) { guard add(m[1], m[2], m[3]) else { return nil }; continue }
            return nil
        }
        guard prices.count == 2, prices[0].sign != prices[1].sign, prices[0].place != prices[1].place else { return nil }
        func compared(in sign: String) -> (Rational, Rational, [Step])? {
            guard let at = prices.firstIndex(where: { $0.sign != sign }), let same = change(prices[at].value, prices[at].sign, sign), prices[1 - at].sign == sign else { return nil }
            let step = Step("Put both prices in \(name(sign))", "The one in \(prices[at].place) is \(said(prices[at].value, prices[at].sign)).", [MathLine(same.1, show(Rational.make(Int((same.0.double * 10000).rounded()), 10000) ?? same.0), relation: ((same.0 * Rational(10000))?.isInteger ?? false) ? "=" : "≈")])
            return at == 0 ? (same.0, prices[1].value, [step]) : (prices[0].value, same.0, [step])
        }
        if let m = Words.groups(#"^(?:work out|find|calculate|what is) the difference (?:in (?:the )?(?:costs?|prices?)|between the (?:2 )?(?:costs?|prices?))(?: of [a-z ]+?)?,? in (pounds|euros|dollars)$"#, in: ask), let want = sign(m[1]), let both = compared(in: want), both.0 != both.1, let gap = both.0 - both.1 {
            let isFirst = gap.numerator > 0, value = isFirst ? gap : Rational(0) - gap
            return value.flatMap { amount($0, sum: isFirst ? show(both.0) - show(both.1) : show(both.1) - show(both.0), both.2 + [Step("Take the smaller from the larger", "Both are in \(name(want)) now.")], want, question) }
        }
        if let m = Words.groups(#"^(?:in which (?:city|country|place|town|shop)|where|which (?:city|country|place|town|shop)) (?:is|are|has|sells) (?:the |it )?(?:[a-z ]+? )?(?:cheaper|better value|the cheaper price)[a-z ]*?(,? and by how much|,? and how much cheaper)?$"#, in: ask), let both = compared(in: rates[0].from), both.0 != both.1, let gap = both.0 - both.1 {
            let isSecond = gap.numerator > 0, own = prices[isSecond ? 1 : 0].place, sizes = [both.0, both.1].map { said($0, rates[0].from) }
            guard sizes[0] != sizes[1] else { return nil }
            var steps = both.2 + [Step("Compare them", "\(sizes[0]) in \(prices[0].place) and \(sizes[1]) in \(prices[1].place).")], answer = own
            if !m[1].isEmpty, let size = isSecond ? gap : Rational(0) - gap { answer += ", by " + said(size, rates[0].from); steps.append(Step("Take the smaller from the larger", "Both are in \(name(rates[0].from)) now.")) }
            return PlainAnswer.words(question.text, answer, steps)
        }
        return nil
    }
}
