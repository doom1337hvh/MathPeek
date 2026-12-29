import Foundation

/// A recipe printed as a list: "Here are the ingredients for 12 biscuits. 150 g flour, 100 g butter, 2 eggs". How much of one
/// thing for some other number of them, how many of them so much of one thing makes, or the most that can be made with what's there.
enum RecipeWords {
    typealias Unit = NumberWords.Unit

    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static func said(_ value: Rational, _ unit: Unit = .none) -> String { NumberWords.said(value, unit) }

    private struct Item { var amount: Rational, unit: Unit, name: Set<String>, said: String }

    static func problem(_ given: NumberQuestion) -> Problem? {
        guard has(#"\b(?:recipe|ingredients)\b"#, given.text), !has(#"\b(?:cost|costs|price|£|ratio|percent\w*)\b|%|\d ?: ?\d"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        let text = question.text
        // How many the list is for, in the sentence that brings it in.
        let bring = #"\b(?:recipe|ingredients)\b(?: (?:for|to|of|making|make|makes|that|will|which|needed|used|are|is|serves|serving|in|a|the|this|making))* (\d+) ([a-z]+(?: (?!are\b|is\b|here\b)[a-z]+)?)"#
        guard let head = groups(bring, in: text), let made = Rational.parse(head[1]), made.numerator > 0, let start = text.range(of: head[0]) else { return nil }
        let thing = PercentWords.words(head[2])
        var after = String(text[start.upperBound...])
        // The words up to the first amount: "are shown below", "Ingredients:".
        guard let first = after.range(of: #"\d"#, options: .regularExpression), !has(#"\#(PercentWords.ask)|\?"#, String(after[..<first.lowerBound])) else { return nil }
        after = String(after[first.lowerBound...])
        // The list goes on until a sentence that isn't part of it.
        let entry = #"(\d+ \d+/\d+|\d+/\d+|\d+(?:\.\d+)?) ?(?:(\#(NumberQuestion.unitWord)|(?:tea|table|dessert)?spoons?(?:fuls?)?|tsp|tbsp|cups?|tins?|pints?|cloves?|pinch(?:es)?|slices?)\b )?(?:of )?((?!\#(NumberQuestion.unitWord)\b)[a-z]+(?:[ -](?!and\b|\d)[a-z]+){0,2})"#
        var items: [Item] = []
        while let found = groups("^(?:[ ,.;•-]|and )*\(entry)(?=[ ,.;•-]|$)", in: after), items.count < 12 {
            guard let size = NumberWords.size(found[1]) else { return nil }
            var name = found[3]
            // ("2 eggs How much …": the list's last line runs into the question.)
            if let cut = groups(#"^(.*?) (?:\#(PercentWords.ask)|how|he|she|they|[a-z]+ (?:wants|has|needs|makes|uses|is))\b"#, in: name) { name = cut[1] }
            guard let range = after.range(of: found[0]) else { return nil }
            let taken = found[0].count - (found[3].count - name.count)
            items.append(Item(amount: size, unit: found[2].isEmpty ? .count("") : .measure(found[2].lowercased()), name: PercentWords.words(name), said: name))
            after = String(after[after.index(range.lowerBound, offsetBy: taken)...])
            if has(#"^ ?\. ?(?!\d)"#, after) { break }
        }
        guard !items.isEmpty, items.allSatisfy({ !$0.name.isEmpty }) else { return nil }
        var rest = Telling(after)

        /// The item some words name, where it's only one.
        func item(_ words: Set<String>) -> Item? {
            let fits = items.filter { !$0.name.isDisjoint(with: words) }
            return fits.count == 1 ? fits[0] : fits.filter { $0.name.isSubset(of: words) }.count == 1 ? fits.first { $0.name.isSubset(of: words) } : nil
        }
        guard let asked = NumberQuestion.sentences(rest.text).last, has(#"^(?:\#(PercentWords.ask)|how (?:much|many))\b"#, asked), !has(#"\b(?:more|left|extra|each|cost|not)\b"#, asked) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ")

        var telling = Telling(asked)
        let wanted = telling.takeAmounts()
        // "How many biscuits can he make with 500 g of flour?", "He has 900 g of flour and 250 g of butter. What is the greatest number he can make?"
        let asksMany = has(#"\bhow many\b|\bnumber of\b"#, asked) && !thing.isDisjoint(with: PercentWords.words(asked)) && has(#"\bmake\b|\bmade\b|\bserve\b"#, asked)
        if asksMany {
            var stock: [(Item, Rational)] = []
            var there = rest.text + " " + asked
            while let found = groups(entry, in: there) {
                guard let size = NumberWords.size(found[1]), let one = item(PercentWords.words(found[3])), let range = there.range(of: found[0]) else { return nil }
                let unit: Unit = found[2].isEmpty ? .count("") : .measure(found[2].lowercased())
                guard let (need, has) = PercentWords.same(Telling.Amount(value: one.amount, unit: one.unit, said: "", noun: ""), Telling.Amount(value: size, unit: unit, said: "", noun: "")), need.numerator > 0, let times = has / need else { return nil }
                stock.append((one, times))
                there.replaceSubrange(range, with: " ¤ ")
            }
            var over = Telling(there)
            _ = over.take(#"\b(?:how many|\#(PercentWords.ask)) [^.?]*[.?]?$"#)
            guard !stock.isEmpty, !has(#"\d"#, there), over.isSpent(allowing: "only|each|others?"), stock.count == 1 || stock.count == items.count || has(#"\b(?:plenty|enough|lots) of (?:all )?(?:the )?other"#, there), let least = stock.map(\.1).min(by: { $0.double < $1.double }), let number = least * made else { return nil }
            let whole = number.numerator / number.denominator
            guard whole > 0 else { return nil }
            var steps = [Step("Find how many times the recipe each one allows", "", stock.map { line($0.0.said, "\(NumberWords.said($0.1)) times") })
                .hinted(stock.count > 1 ? "How many times could you make it with each?" : "How many times could you make it?", "Divide how much there is by how much the recipe needs, in the same unit.")]
            if stock.count > 1 { steps.append(Step("The smallest is the limit", "When that one runs out, no more can be made.", [])) }
            steps.append(Step("Multiply by the \(NumberWords.written(made)) it makes", number.isInteger ? "The recipe makes \(NumberWords.written(made)) each time." : "The recipe makes \(NumberWords.written(made)) each time. Only whole ones count.", [line("\(said(least)) × \(said(made))", said(number))]))
            return NumberWords.told("how many can be made", "\(whole)", steps)
        }
        // "How much flour is needed for 30 biscuits?", or "Tom wants to make 30 biscuits. How much flour does he need?"
        let number: Telling.Amount
        if wanted.count == 1 { number = wanted[0]; guard rest.isSpent(), !rest.has(#"\d"#) else { return nil } } else {
            guard wanted.isEmpty, let one = rest.takeAmount(), !rest.has(#"\d"#), rest.isSpent() else { return nil }
            number = one
        }
        guard case .count = number.unit, !PercentWords.words(number.noun).isDisjoint(with: thing) || has(#"\bpeople\b"#, number.noun) && has("people", head[2]), number.value.isInteger, let one = item(PercentWords.words(asked).subtracting(thing)), let scale = number.value / made, let value = one.amount * scale else { return nil }
        var steps = [Step("Find how many times bigger it is", "The recipe is for \(said(made)).", [line("\(said(number.value)) ÷ \(said(made))", said(scale))]), Step("Multiply the \(one.said) by that", "Everything in the recipe is scaled by the same amount.", [line("\(said(one.amount, one.unit)) × \(said(scale))", said(value, one.unit))])]
        guard let answer = NumberWords.answer(.exact(value), one.unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told("how much \(one.said)", answer, steps)
    }
}
