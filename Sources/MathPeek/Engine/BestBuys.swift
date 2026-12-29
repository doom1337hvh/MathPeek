import Foundation

/// Which is better value: each price is shared out over what you get for it, and the smallest wins. Amounts can be weights, volumes, lengths or numbers of things,
/// prices in pounds or pence, with a percentage off one of them.
enum BestBuys {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\b(?:best|better) (?:value|buy|deal)\b|\bwhich (?:shop|store|supermarket|website|pack|offer|deal|box|bag) (?:is|has|sells|offers) (?:the )?(?:[a-z ]+ )?(?:cheaper|cheapest|lower price|lowest price)\??\s*$"#, input), input.contains(where: \.isNumber), let question = PlainQuestion.read(input) else { return nil }
        guard var found = compared(question) else { return nil }
        found.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    private struct Offer {
        var amount: Rational, unit: String, said: String, price: Rational, paid: String
        /// "Shop A", "Large"
        var name: String
        var off: Rational?
        var start: Int
    }

    private static let sizes: [String: (kind: String, size: Int)] = ["g": ("g", 1), "gram": ("g", 1), "kg": ("g", 1000), "kilogram": ("g", 1000), "ml": ("ml", 1), "millilitre": ("ml", 1), "cl": ("ml", 10), "l": ("ml", 1000), "litre": ("ml", 1000),
                                                                     "cm": ("cm", 1), "m": ("cm", 100), "metre": ("cm", 100)]

    private static func compared(_ question: PlainQuestion) -> Problem? {
        var text = Words.numbered(Words.grouped(question.text))
        guard !Words.has(#"\bfree\b|\bprice of\b|\bhalf price\b|\bextra\b|\bVAT\b|\bplus\b|\bdelivery\b|\bneeds?\b|\bexchange\b|\$|€|\bratio\b|\bat least\b|\bvoucher\b|\bper cent\b"#, text) else { return nil }
        // Money off one of them, taken out first.
        var discounts: [(Rational, String)] = []
        for m in Words.every(#"(?:there is |you get |gives? |has |with )?(?:a )?(\d+)% (?:off|discount on|reduction on) ((?:[^.,]|\.(?=\d))+)"#, in: text) {
            guard let part = Words.value(m[1]), part < Rational(100), let left = (Rational(100) - part).flatMap({ $0 / Rational(100) }) else { return nil }
            discounts.append((left, m[2])); text = text.replacingOccurrences(of: m[0], with: " ")
        }
        guard !text.contains("%"), discounts.count <= 1 else { return nil }
        // Each amount and each price, in the order they're written.
        enum Piece { case amount(Rational, unit: String, said: String), price(Rational, said: String) }
        guard let regex = Patterns.expression(pattern: #"£ ?(\d+(?:\.\d\d?)?)(?!\d|\.\d)|(?<![\w.])(\d+) ?p(?:ence)?\b(?! ?(?:ack|ens?))|(?<![\w.£])(\d+(?:\.\d+)?)[ -]?(kilograms?|kg|grams?|g|millilitres?|ml|cl|litres?|l|metres?|cm|m)\b|\b(?:packs?|box|boxes|bags?|packets?|tubs?|multipacks?) of (\d+)(?: ([a-z]+))?|(?<![\w.£])(\d+)(?: ([a-z]+(?: (?:bags|rolls|cards|bars|pens|tablets|cans))?))?"#, options: [.caseInsensitive]) else { return nil }
        var pieces: [(piece: Piece, at: NSRange)] = []
        let whole = NSRange(text.startIndex..., in: text), ns = text as NSString
        for match in regex.matches(in: text, range: whole) {
            func group(_ n: Int) -> String? { match.range(at: n).location == NSNotFound ? nil : ns.substring(with: match.range(at: n)) }
            let said = ns.substring(with: match.range).trimmingCharacters(in: .whitespaces)
            if let pounds = group(1), let value = Words.value(pounds) { pieces.append((.price(value, said: said), match.range)) }
            else if let pence = group(2), let value = Words.value(pence).flatMap({ $0 / Rational(100) }) { pieces.append((.price(value, said: said), match.range)) }
            else if let amount = group(3), let unit = group(4), let value = Words.value(amount), let size = sizes[unit.lowercased()] ?? sizes[String(unit.lowercased().dropLast())], let base = value * Rational(size.size) { pieces.append((.amount(base, unit: size.kind, said: said), match.range)) }
            else if let count = group(5) ?? group(7), let value = Words.value(count) {
                let noun = Words.stem((group(6) ?? group(8) ?? "").components(separatedBy: " ").last ?? "")
                // ("2 sizes", "2 shops" say how many offers there are.)
                if ["siz", "shop", "offer", "pack", "typ", "supermarket", "jar", "box", "bottl", "tin", "brand", "company", "size", "deal"].contains(noun), value == Rational(2) || value == Rational(3) { continue }
                pieces.append((.amount(value, unit: ["for", "cost", "at", "in", "or", "and", "are", "is", ""].contains(noun) ? "" : "#" + noun, said: said.replacingOccurrences(of: #" (?:for|costs?|at|in|or|and|are|is)$"#, with: "", options: .regularExpression)), match.range))
            } else { return nil }
        }
        // They go in pairs, all the same way round.
        guard pieces.count >= 4, pieces.count % 2 == 0, pieces.count <= 8 else { return nil }
        var offers: [Offer] = [], isAmountFirst: Bool?
        for index in stride(from: 0, to: pieces.count, by: 2) {
            let (a, b) = (pieces[index], pieces[index + 1])
            let between = ns.substring(with: NSRange(location: a.at.location + a.at.length, length: b.at.location - a.at.location - a.at.length))
            guard !between.contains(". ") || between.count < 30, between.count < 60 else { return nil }
            // What it's called: "Shop A", "Small:", "A large tin of beans".
            let from = index == 0 ? 0 : pieces[index - 1].at.location + pieces[index - 1].at.length
            let before = ns.substring(with: NSRange(location: from, length: a.at.location - from))
            let name = Words.every(#"\b(Shop|Store|Supermarket|Pack|Box|Offer|Brand|Company|Type|Bag|Tin|Jar) ([A-Z])\b"#, in: before, exact: true).last.map { "\($0[1]) \($0[2])" } ?? Words.every(#"\b(small|medium|large|regular|big|giant|family|standard)\b"#, in: before + between).last.map { $0[1].lowercased().prefix(1).uppercased() + $0[1].lowercased().dropFirst() } ?? ""
            switch (a.piece, b.piece) {
            case (.amount(let n, let unit, let said), .price(let price, let paid)):
                guard isAmountFirst != false else { return nil }; isAmountFirst = true
                offers.append(Offer(amount: n, unit: unit, said: said, price: price, paid: paid, name: name, start: a.at.location))
            case (.price(let price, let paid), .amount(let n, let unit, let said)):
                guard isAmountFirst != true else { return nil }; isAmountFirst = false
                offers.append(Offer(amount: n, unit: unit, said: said, price: price, paid: paid, name: name, start: a.at.location))
            default: return nil
            }
        }
        // All of the same thing. (One can leave out what it is: "6 eggs for £1.50 or 10 for £2.30".)
        let units = Set(offers.map(\.unit).filter { !$0.isEmpty })
        guard units.count <= 1, offers.allSatisfy({ $0.amount.numerator > 0 && $0.price.numerator > 0 }) else { return nil }
        let unit = units.first ?? "", isMeasured = !unit.isEmpty && !unit.hasPrefix("#")
        guard !isMeasured || offers.allSatisfy({ !$0.unit.isEmpty }) else { return nil }
        if Set(offers.map(\.name)).count < offers.count { for at in offers.indices { offers[at].name = "" } }
        for (left, target) in discounts {
            let fits = offers.indices.filter { at in
                let said = offers[at].said.lowercased().replacingOccurrences(of: #"s$"#, with: "", options: .regularExpression)
                return (!offers[at].name.isEmpty && Words.has("\\b\(NSRegularExpression.escapedPattern(for: offers[at].name))\\b", target)) || target.lowercased().contains(said)
            }
            guard fits.count == 1 else { return nil }
            offers[fits[0]].off = left
        }
        // The price of a handy amount: 100 g, 100 ml, 1 metre or one of them.
        let per = isMeasured ? (unit == "cm" ? Rational(100) : Rational(100)) : Rational(1), perName = isMeasured ? (unit == "cm" ? "metre" : "100 \(unit)") : "each"
        var costs: [Rational] = [], lines: [MathLine] = [], cuts: [MathLine] = []
        for offer in offers {
            var price = offer.price
            if let off = offer.off { guard let less = price * off else { return nil }; cuts.append(MathLine(PlainAnswer.decimal(price) * PlainAnswer.decimal(off), PlainAnswer.decimal(less))); price = less }
            guard let lots = offer.amount / per, let cost = price / lots else { return nil }
            costs.append(cost)
            lines.append(MathLine(.symbol(offer.name.isEmpty ? offer.said : offer.name), .symbol("\(PlainAnswer.money(price)) ÷ \(PlainAnswer.figures(lots) == PlainAnswer.written(lots) ? PlainAnswer.written(lots) : PlainAnswer.figures(lots)) = \(coin(cost))")))
        }
        guard let least = costs.min(by: { $0 < $1 }), let best = costs.firstIndex(of: least) else { return nil }
        let others = costs.enumerated().filter { $0.offset != best }.map(\.element)
        var steps = cuts.isEmpty ? [] : [Step("Take off the discount", "What share of the full price is left to pay? Find that share of it.", cuts)]
        steps.append(Step(isMeasured ? "Find the price of \(unit == "cm" ? "1 metre" : perName) of each" : "Find the price of one of each", "Divide the price by how many \(isMeasured ? (unit == "cm" ? "metres" : "lots of \(perName)") : "") there are.".replacingOccurrences(of: "  ", with: " "), lines)
            .hinted(isMeasured ? "Find the price of the same amount of each" : nil, isMeasured ? "Pick an easy amount, then divide each price by how many lots of it there are." : nil))
        if others.contains(least) { return others.count == 1 ? PlainAnswer.words(question.text, "They're the same value (\(coin(least)) \(isMeasured ? "per " + perName : "each"))", steps) : nil }
        // (The prices have to look different where they're written.)
        guard others.allSatisfy({ coin($0) != coin(least) }) else { return nil }
        steps.append(Step("Pick the cheapest", "The smallest price for the same amount is the better value."))
        let offer = offers[best], tail = "\(coin(least)) \(isMeasured ? "per " + perName : "each")"
        return PlainAnswer.words(question.text, "\(offer.name.isEmpty ? "" : offer.name + ": ")\(offer.said) for \(offer.paid) (\(tail))", steps)
    }

    /// 52p, 7.42p, £1.20.
    private static func coin(_ value: Rational) -> String {
        guard value.double < 1, let pence = value * Rational(100) else { return value.isInteger || (value * Rational(100))?.isInteger == true ? PlainAnswer.money(value) : "£" + String(format: "%.3f", value.double) }
        return PlainAnswer.figures(pence) + "p"
    }
}
