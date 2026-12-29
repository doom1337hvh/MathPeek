import Foundation

/// Stories that come to a line of algebra: things bought at so much each, a formula given for a cost or a time, numbers one after another, a side worked out
/// from a perimeter. Each sentence is read for what it tells, and one that isn't understood means no answer.
extension EquationWords {
    // MARK: Shopping

    /// What's paid: "£2.50", "35 pence", "20p", "£x", "a pence".
    private static let money = "(£ ?)?(\\d+(?:\\.\\d+)?|\\d*(?-i:[a-z]))(?: ?(p|pence|pounds?))?(?![a-z\\d])"
    private static let notThings: Set<String> = ["total", "cost", "costs", "price", "bill", "change", "he", "she", "they", "it", "altogether", "each", "of", "and", "than", "more", "less", "both", "all", "off", "pack", "packs", "box", "boxes"]

    /// An amount of money, in pence where it says so and in pounds where it says that.
    private struct Price {
        var size: Expr, isPence: Bool
        init?(_ sign: String, _ size: String, _ word: String) {
            guard sign.isEmpty != word.isEmpty, let value = Parser.expression(size) else { return nil }
            self.size = value
            isPence = sign.isEmpty && !word.lowercased().hasPrefix("pound")
        }
        func written(inPence: Bool) -> Expr { inPence == isPence ? size : inPence ? .multiply([.integer(100), size]) : .multiply([.fraction(1, 100), size]) }
    }

    /// "Apples cost a pence each. Bananas cost b pence each. Write down an expression for the total cost of 5 apples and 3 bananas", "Leo buys x badges at £3
    /// each and a cap for £5. He spends £26 altogether. Find the value of x."
    static func shopping(_ text: String) -> Problem? {
        // Two things said in one sentence are two sentences.
        var lines = text
        for pattern in ["(?:,? and|,) (?=(?:(?:a|an|one|each) )?(?:[a-z]+ )?[a-z]+ costs? )", "(?:,? and|,) (?=(?:(?:he|she|they) )?(?:spends?|spent|pays?|paid) )"] { lines = lines.replacingOccurrences(of: pattern, with: ". ", options: [.regularExpression, .caseInsensitive]) }
        var said = sentences(lines)
        guard (2...6).contains(said.count) else { return nil }
        let ask = said.removeLast()
        var prices: [String: Price] = [:], bought: [(count: Expr, name: String)] = [], paid: Price?, all: [Price] = []
        func price(_ name: String, _ found: Price?) -> Bool {
            let words = name.lowercased().split(separator: " ").map(String.init)
            guard let found, prices[single(name)] == nil, !words.contains(where: notThings.contains), let first = words.first, count(first) == nil || words.count == 1 else { return false }
            prices[single(name)] = found; all.append(found)
            return true
        }
        /// "5 apples and 3 bananas", "x badges at £3 each and a cap for £5"
        func list(_ text: String) -> [(count: Expr, name: String)]? {
            var items: [(count: Expr, name: String)] = []
            for part in text.replacingOccurrences(of: ",? and |, ", with: "\n", options: [.regularExpression, .caseInsensitive]).split(separator: "\n") {
                guard let found = whole("(\\d+|(?-i:[b-zA-Z])|a|an|one|two|three|four|five|six|seven|eight|nine|ten) ((?:[a-z]+ )?[a-z]+)(?: (?:at|for|costing|priced at|that costs?|which costs?) (?:a cost of )?\(money)( each)?)?", String(part)) else { return nil }
                let isOne = ["a", "an", "one", "1"].contains(found[1].lowercased())
                guard let many = isOne ? .one : count(found[1]).map(exact) ?? Parser.expression(found[1]) else { return nil }
                if !found[4].isEmpty {
                    guard !found[6].isEmpty || isOne, price(found[2], Price(found[3], found[4], found[5])) else { return nil }
                }
                guard !items.contains(where: { $0.name == single(found[2]) }) else { return nil }
                items.append((many, single(found[2])))
            }
            return items
        }
        let who = "(?:he|she|they|i|the [a-z]+|(?-i:[A-Z][a-z]+)(?: [a-z]+)?)", inAll = "(?: (?:altogether|in total|in all))?"
        for line in said {
            if let found = whole("(?:\(who) (?:spends?|spent|pays?|paid)|(?:the|his|her|their) (?:total )?(?:cost|bill|price) (?:is|was|comes to)|it costs? (?:him|her|them|\(who)))(?: a total of)? \(money)\(inAll)", line) {
                guard paid == nil, let total = Price(found[1], found[2], found[3]) else { return nil }
                paid = total; all.append(total)
            } else if let found = whole("(?:the (?:cost|price) of )?(?:(?:a|an|one|each|every|the) )?((?:[a-z]+ )?[a-z]+) (?:costs?|is|are|(?:is|are) sold (?:for|at)) \(money)(?: (?:(more|less) than (?:(?:a|an|one|each|the) )?((?:[a-z]+ )?[a-z]+)|each))?", line) {
                guard var one = Price(found[2], found[3], found[4]) else { return nil }
                if !found[5].isEmpty {
                    // "A ruler costs 10 pence more than a pen"
                    guard let from = prices[single(found[6])], from.isPence == one.isPence else { return nil }
                    one.size = .add([from.size, found[5].lowercased() == "more" ? one.size : Simplify.run(-one.size)])
                }
                guard price(found[1], one) else { return nil }
            } else if let found = whole("\(who) (?:buys?|bought|orders?|ordered|wants(?: to buy)?|gets) (.+)", line) {
                guard bought.isEmpty, let items = list(found[1]) else { return nil }
                bought = items
            } else { return nil }
        }
        guard !prices.isEmpty else { return nil }
        /// What a list comes to.
        func cost(_ items: [(count: Expr, name: String)], inPence: Bool) -> (sum: Expr, tidy: Expr)? {
            let parts = items.compactMap { item in prices[item.name].map { price -> Expr in item.count.isOne ? price.written(inPence: inPence) : .multiply([price.written(inPence: inPence), item.count]) } }
            guard parts.count == items.count, let first = parts.first else { return nil }
            let sum = parts.count == 1 ? first : Expr.add(parts)
            return (sum, Simplify.expand(sum))
        }
        /// (Money in decimals: 0.35n and not 7n/20.)
        func decimal(_ expr: Expr) -> Expr { IntegralReading.decimals(expr) }
        let isPence = Set(all.map(\.isPence)).count == 1 ? all[0].isPence : true
        let letters = "(?:,? in terms of (?-i:[a-z])(?:(?:, (?-i:[a-z]))* and (?-i:[a-z]))?,?)?", unit = "(?:,? in (pence|pounds),?)?"
        if let found = whole("(?:\(find)|write|give) (?:down )?an expression\(letters) for (?:the (?:total )?(?:cost|price|amount)|how much)\(unit)\(letters)(?: (?:of|for) (.+?)| (?:that )?\(who) (?:spends?|pays?|spent|paid)(?: altogether| in total)?|(?: it costs)?)\(unit)\(letters)", ask) {
            guard paid == nil, found[2].isEmpty != bought.isEmpty || ["his shopping", "her shopping", "the shopping", "this", "these"].contains(found[2].lowercased()) else { return nil }
            let items = bought.isEmpty ? list(found[2]) : bought, asked = (found[1] + found[3]).lowercased(), inPence = asked.isEmpty ? isPence : asked == "pence"
            guard let items, found[1].isEmpty || found[3].isEmpty, let (sum, tidy) = cost(items, inPence: inPence), !tidy.symbols.isEmpty else { return nil }
            let isTurned = items.contains { prices[$0.name]?.isPence != inPence }
            return told("the cost", [MathLine(decimal(tidy))], [Step(items.count == 1 && items[0].count.isOne ? "Take the price" : "Multiply each price by how many", isTurned ? "£1 is 100p, so \(inPence ? "pounds are multiplied by 100 to make pence" : "pence are divided by 100 to make pounds")." : "", [MathLine(sum)]),
                                                               Step("Collect it up", "\(Engine.containsBrackets(sum) ? "Multiply out the brackets" : "Write it without the × signs"), and add up any terms that match. The cost is in \(inPence ? "pence" : "pounds").", [MathLine(decimal(tidy))])])
        }
        // What was spent makes an equation.
        guard let paid, paid.size.symbols.isEmpty, let (sum, _) = cost(bought, inPence: isPence) else { return nil }
        guard sum.symbols.count == 1, let x = sum.symbols.first, let (value, steps) = solved(Equation(left: sum, right: paid.written(inPence: isPence)), x, positive: true) else { return nil }
        let lead = [Step("Make an equation", "Each price times how many, all added up, is what was spent, in \(isPence ? "pence" : "pounds").", [MathLine(sum, paid.written(inPence: isPence))])] + steps
        let isCount = bought.contains { $0.count == .symbol(x) }
        // (Things come in whole numbers.)
        guard !isCount || value.number?.integer != nil else { return nil }
        if whole("\(find) (?:the )?(?:value of )?\(x)", ask) != nil { return told("find \(x)", [MathLine(.symbol(x), decimal(value))], lead) }
        guard isCount, let found = whole("(?:how many|(?:\(find)) (?:the number of|how many)) ((?:[a-z]+ )?[a-z]+?) (?:does|did|do|that|has|have|\(who))?(?: ?\(who))? ?(?:buys?|bought|orders?|ordered|gets?)?", ask), bought.contains(where: { $0.name == single(found[1]) && $0.count == .symbol(x) }) else { return nil }
        return told("how many", [MathLine(value)], lead)
    }

    // MARK: A formula given in a story

    private static let changes = #"\b(?:more|less|than|discount|off|reduced|increases?d?|extra|another|each|per|twice|half|double|doubled|both|share|split|between|vat|first|remaining|left|change|difference|again|also)\b|%"#

    /// "The cost, £C, of hiring a van for d days is given by the formula C = 45 + 30d. Kim pays £225 to hire a van. For how many days did she hire the van?"
    static func givenFormula(_ text: String) -> Problem? {
        guard let found = groups(#"(?-i:(?<![A-Za-z])([A-Za-z]) ?= ?([\dA-Za-z(][^=,?]*?))(?=[.,]? (?-i:[A-Z][a-z])|[.,] )"#, text), let right = Parser.expression(found[2]), right.symbols.count == 1, let n = right.symbols.first, n != found[1], let place = text.range(of: found[0]) else { return nil }
        let result = found[1], before = String(text[..<place.lowerBound]), after = String(text[place.upperBound...])
        guard after.range(of: changes, options: [.regularExpression, .caseInsensitive]) == nil, before.range(of: "[=\\d]", options: .regularExpression) == nil else { return nil }
        /// What a letter counts: pounds, or the word after it.
        func unit(_ letter: String) -> String? {
            let all = before + " " + after
            if all.range(of: "£ ?\(letter)(?![A-Za-z])", options: .regularExpression) != nil { return "£" }
            guard let word = groups("(?-i:(?<![A-Za-z'])\(letter)) ([a-z]{1,})(?![a-z])", all)?[1].lowercased(), !["is", "the", "of", "in", "and", "when", "for", "to", "where", "by", "has", "are", "can", "at", "on", "that", "which", "be"].contains(word) else { return nil }
            return word == "pounds" ? "£" : single(word)
        }
        guard let one = unit(result), let other = unit(n), one != other else { return nil }
        let lines = sentences(after), ask = lines.last?.lowercased() ?? ""
        guard (1...3).contains(lines.count) else { return nil }
        // One amount is told, and its unit says which letter it is.
        let amounts = "(£) ?(\\d+(?:\\.\\d+)?)|(?<![\\d.£])(\\d+(?:\\.\\d+)?) ?([a-z]+)"
        guard let regex = Patterns.expression(pattern: amounts, options: [.caseInsensitive]) else { return nil }
        let told1 = regex.matches(in: after, range: NSRange(after.startIndex..., in: after)).map { match in (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: after).map { String(after[$0]) } ?? "" } }
        guard told1.count == 1, let amount = told1.first, let size = Rational.parse(amount[2] + amount[3]), after.filter(\.isNumber).count == (amount[2] + amount[3]).filter(\.isNumber).count else { return nil }
        let of = amount[1].isEmpty ? ["p", "pence"].contains(amount[4].lowercased()) ? "" : single(amount[4]) : "£"
        guard of == one || of == other else { return nil }
        let isForward = of == other, asked = isForward ? one : other
        /// How each kind of amount is asked for.
        func isAsked(_ unit: String, _ letter: String) -> Bool {
            if ask.range(of: "\\b(?:value of )?\(letter.lowercased())$", options: .regularExpression) != nil { return true }
            if unit == "£" { return ask.range(of: "\\bhow much\\b|\\b(?:cost|price|charge|bill|amount|pay|fare|fee|money)\\b", options: .regularExpression) != nil && !ask.contains("how many") }
            if ask.range(of: "\\b(?:how many|number of) (?:[a-z]+ )?([a-z]+)", options: .regularExpression).map({ ask[$0].split(separator: " ").contains { single(String($0)) == unit } }) ?? false { return true }
            if ["hour", "minute", "day", "week", "second"].contains(unit) { return ask.contains("how long") || ask.range(of: "\\btime\\b", options: .regularExpression) != nil }
            if ["mile", "km", "kilometre", "metre", "m"].contains(unit) { return ask.contains("how far") || ask.contains("distance") }
            if ["kg", "g", "gram", "kilogram"].contains(unit) { return ask.contains("weigh") || ask.contains("mass") }
            return false
        }
        guard isAsked(asked, isForward ? result : n) else { return nil }
        let letter = isForward ? result : n, given = isForward ? n : result
        let formula = MathLine(.symbol(result), right)
        var steps = [Step("Put in what's known", "\(given) is \(shown(size)).", [isForward ? MathLine(.symbol(result), right.substituting(n, with: exact(size))) : MathLine(exact(size), right)])], value: Expr
        if isForward { value = Simplify.run(right.substituting(n, with: exact(size))) } else {
            guard let (found, working) = solved(Equation(left: exact(size), right: right), n, positive: true) else { return nil }
            value = found; steps += working
        }
        guard let amount = value.number?.rational, amount.numerator >= 0, asked == "£" || amount.isInteger || !["day", "person", "people", "guest", "item", "ticket", "book", "student"].contains(asked) else { return nil }
        value = IntegralReading.decimals(value)
        if asked == "£" {
            let pounds = amount.isInteger ? "£\(shown(amount))" : "£" + String(format: "%.2f", amount.double)
            guard amount * Rational(100) != nil, (amount * Rational(100))!.isInteger else { return nil }
            return told(formula.text, [MathLine(.symbol(pounds))], steps + [Step("Work it out", "", [MathLine(.symbol(letter), value)])])
        }
        return told(formula.text, [MathLine(value)], steps + (isForward ? [Step("Work it out", "", [MathLine(.symbol(letter), value)])] : []))
    }

    // MARK: Numbers one after another

    /// "The sum of three consecutive even numbers is 72. Find the numbers", "The product of two consecutive positive integers is 132. Work out the smaller one."
    static func consecutive(_ text: String) -> Problem? {
        var words = text.lowercased().replacingOccurrences(of: #"[.,?](?!\d)"#, with: "", options: .regularExpression), sign = ""
        // ("Both integers are negative", said on its own.)
        if let said = groups(" (?:both|all|the)(?: of)?(?: the)? (?:\\w+ )?(?:integers|numbers|of them) are (positive|negative)(?= )", words), let place = words.range(of: said[0]) { sign = said[1]; words.removeSubrange(place) }
        let some = "(two|three|four|five|six|\\d) consecutive ((?:(?:positive|negative|even|odd|whole) )*)(integers|numbers|multiples of (\\d+))", size = "(−?\\d+)"
        let which = "(?:(largest|smallest|greatest|least|larger|smaller|greater|bigger|biggest|highest|lowest|middle|first|second|third|last)(?: (?:one|integer|number|even number|odd number|multiple))?(?: of (?:the|these) (?:\\w+ )?(?:integers|numbers|multiples)| of them)?|(?:\\w+ )?(?:integers|numbers|multiples))"
        guard let found = groups("^(?:(?:the )?(sum|total|product) of \(some) is \(size)|\(some) (?:have a (sum|total|product) of|(add up) to) \(size)) (?:\(find)) (?:the |all |both )*(?:value of )?(?:the )?\(which)$", words) else { return nil }
        let isFirst = !found[1].isEmpty, kinds = found[isFirst ? 3 : 8].split(separator: " ").map(String.init) + (sign.isEmpty ? [] : [sign]), how = isFirst ? found[1] : found[11] + found[12], pick = found[14]
        guard let n = count(found[isFirst ? 2 : 7])?.numerator, (2...6).contains(n), let total = Int(found[isFirst ? 6 : 13].replacingOccurrences(of: "−", with: "-")) else { return nil }
        let multiple = Int(found[isFirst ? 5 : 10]), isEven = kinds.contains("even"), isOdd = kinds.contains("odd"), isPositive = kinds.contains("positive") || kinds.contains("whole"), isNegative = kinds.contains("negative")
        guard !(isEven && isOdd), multiple == nil || !(isEven || isOdd), multiple != 0 else { return nil }
        let gap = multiple ?? (isEven || isOdd ? 2 : 1), x = Expr.symbol("n"), terms = (0..<n).map { $0 == 0 ? x : .add([x, .integer(gap * $0)]) }
        func fits(_ first: Int) -> Bool {
            (!isEven || first % 2 == 0) && (!isOdd || first % 2 != 0) && (multiple == nil || first % gap == 0) && (!isPositive || first > 0) && (!isNegative || first + gap * (n - 1) < 0)
        }
        var firsts: [Int] = [], lead = [Step("Write them with a letter", "Call the first one n. Each is \(gap) more than the one before.", [MathLine(.symbol(terms.map(Format.text).joined(separator: ", ")))])]
        if how == "product" {
            guard n == 2, let (values, steps) = AlgebraTasks.roots(Equation(left: .multiply(terms), right: .integer(total)), "n") else { return nil }
            firsts = values.compactMap { $0.number?.integer }.filter(fits)
            lead += [Step("Make an equation", "Multiply them together, and put that equal to \(Format.number(.integer(total))).", [MathLine(.multiply(terms), .integer(total))])] + steps
            if values.count > firsts.count, firsts.count == 1 { lead.append(Step("Keep the one that fits", "The numbers are \(kinds.joined(separator: " "))\(kinds.isEmpty ? "whole numbers" : "").", [MathLine(x, .integer(firsts[0]))])) }
        } else {
            let extra = gap * n * (n - 1) / 2
            guard (total - extra) % n == 0 else { return nil }
            firsts = [(total - extra) / n].filter(fits)
            guard let first = firsts.first else { return nil }
            lead += [Step("Make an equation", "Add them all up, and put that equal to \(Format.number(.integer(total))).", [MathLine(.add([.multiply([.integer(n), x]), .integer(extra)]), .integer(total))]), Step("Solve it", "Take the number away from both sides, then divide both sides by what n is multiplied by.", [MathLine(x, .integer(first))])]
        }
        // (12 and 14 or −14 and −12, where it isn't said which: no one answer.)
        guard firsts.count == 1, let first = firsts.first else { return nil }
        let all = (0..<n).map { first + gap * $0 }, listed = MathLine(.symbol(all.map { Format.number(.integer($0)) }.joined(separator: ", ")))
        lead.append(Step("Write them all", "Put your value of n into each one.", [listed]))
        let picked: Int
        switch pick {
        case "": return told("consecutive numbers", [listed], lead)
        case "largest", "greatest", "biggest", "highest", "last": picked = all[n - 1]
        case "larger", "greater", "bigger": guard n == 2 else { return nil }; picked = all[1]
        case "smaller": guard n == 2 else { return nil }; picked = first
        case "middle": guard n % 2 == 1 else { return nil }; picked = all[n / 2]
        case "second": picked = all[1]
        case "third": guard n > 2 else { return nil }; picked = all[2]
        default: picked = first
        }
        return told("consecutive numbers", [MathLine(.integer(picked))], lead)
    }

    // MARK: A side from a perimeter

    /// "The perimeter of a square is (12x + 20) cm. Write an expression for the length of one side of the square."
    static func side(_ text: String) -> Problem? {
        let kind = "(square|rhombus|equilateral triangle|regular (?:pentagon|hexagon|octagon|decagon))", unit = "(?: ?(?:cm|mm|km|m|metres|centimetres))?"
        // ("A regular hexagon has a perimeter of 18x − 12 cm" is the same thing said the other way round.)
        let text = text.replacingOccurrences(of: "^(?:a|an|the|this) \(kind) has (?:a )?perimeter (?:of )?", with: "perimeter of a $1 is ", options: [.regularExpression, .caseInsensitive])
        guard let found = whole("(?:the )?perimeter of (?:a|an|the|this) \(kind) (?:is|=) \\(?([^.]*?[a-z][^.]*?)\\)?\(unit)[.] (?:\(find)|write|give) an expression(?:,? in terms of [a-z](?: and [a-z])?,?)? for (?:the )?(?:length of )?(?:(?:one|each|a|the) )?side(?: length)?(?: of (?:the|this) (?:square|rhombus|triangle|pentagon|hexagon|octagon|decagon|shape))?(?:,? in terms of [a-z](?: and [a-z])?)?[.]?", text),
              let around = Parser.expression(found[2]), !around.symbols.isEmpty, let sides = ["square": 4, "rhombus": 4, "equilateral triangle": 3, "regular pentagon": 5, "regular hexagon": 6, "regular octagon": 8, "regular decagon": 10][found[1].lowercased()] else { return nil }
        let one = Expr.multiply([around, .fraction(1, sides)]), answer = Simplify.expand(one)
        return told("one side", [MathLine(answer)], [Step("Divide the perimeter by \(sides)", "All \(sides) sides are the same length.", [MathLine(one, answer)])])
    }
}
