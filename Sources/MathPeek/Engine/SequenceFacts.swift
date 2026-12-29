import Foundation

/// Sequence questions that go by facts: "An arithmetic sequence has first term 7 and common difference 4", "k, 2k + 1, 4k − 1 are the first three terms",
/// a gap in a row, and the terms that fit something, "How many terms are less than 100?".
enum SequenceFacts {
    typealias W = SequenceWords

    // MARK: A first term and a difference

    static func problem(_ question: W.Question) -> Problem? {
        if !question.terms.isEmpty { return unknown(question) }
        if question.words.contains("fibonacci") { return letters(question.words) }
        guard question.rule == nil, question.words.range(of: "arithmetic|geometric|common (?:difference|ratio)|\\bd = |\\br = ", options: .regularExpression) != nil else { return nil }
        var words = question.words, terms: [Int: Rational] = [:], change: (kind: String, value: Rational)?, kind = ""
        let size = "(\(W.number))"
        func take(_ pattern: String, _ use: ([String]) -> Bool) -> Bool {
            var isGood = true
            while isGood, let found = W.groups(pattern, words), let range = words.range(of: found[0]) {
                isGood = use(found)
                words.replaceSubrange(range, with: "F")
            }
            return isGood
        }
        func say(_ named: String) -> Bool {
            guard ["arithmetic", "geometric"].contains(named) else { return named.isEmpty }
            defer { kind = named }
            return kind.isEmpty || kind == named
        }
        let of = "(?: of (?:a|an|the|this) (?:\(W.kinds) )?\(W.noun))?"
        let isRead = take("(?:the |a )?\\b(\\d+)(?:st|nd|rd|th) term\(of) ?(?:is|=|of|equals)? ?\(size)(?![\\d/.])") { found in
            guard let k = Int(found[1]), let value = W.value(found[3]), terms[k] == nil else { return false }
            terms[k] = value
            return say(found[2])
        } && take("(?:the |a )?common (difference|ratio)\(of) ?(?:is|=|of)? ?\(size)(?![\\d/.])") { found in
            guard change == nil, let value = W.value(found[3]) else { return false }
            change = (found[1], value)
            return say(found[2]) && say(found[1] == "difference" ? "arithmetic" : "geometric")
        } && take("\\b(?:the )?([adr]) = \(size)(?![\\d/.])") { found in
            guard let value = W.value(found[2]) else { return false }
            if found[1] == "a" { guard terms[1] == nil else { return false }; terms[1] = value; return true }
            guard change == nil else { return false }
            change = (found[1] == "d" ? "difference" : "ratio", value)
            return say(found[1] == "d" ? "arithmetic" : "geometric")
        }
        guard isRead, terms.count + (change == nil ? 0 : 1) == 2,
              let asked = W.groups("^(?:(?:in |for )?(?:a|an|the|this) \(W.kinds) \(W.noun)(?: (?:has|with|where|the))? )?(?:the )?F(?: (?:and )?(?:the |its |a )?F) (.+)$", words), say(asked[1] == "linear" ? "arithmetic" : asked[1]), !kind.isEmpty else { return nil }

        // The first term, and what's added or multiplied by each time.
        var steps: [Step] = [], first: Rational, by: Rational
        let isAdding = kind == "arithmetic"
        if let change {
            guard let (k, value) = terms.first else { return nil }
            by = change.value
            let back: Rational? = isAdding ? (by * Rational(k - 1)).flatMap { value - $0 } : by.power(k - 1).flatMap { value / $0 }
            guard k > 0, let back else { return nil }
            first = back
            if k > 1 { steps.append(Step("Go back to the first term", "The \(W.ordinal(k)) term is \(k - 1) step\(k == 2 ? "" : "s") after it.", [MathLine(isAdding ? .add([W.exact(value), .multiply([.integer(-(k - 1)), W.exact(by)])]) : W.exact(value) / .power(W.exact(by), .integer(k - 1)), W.exact(first))])) }
        } else {
            let known = terms.sorted { $0.key < $1.key }, j = known[0].key, k = known[1].key
            guard j > 0 else { return nil }
            if isAdding {
                guard let gap = known[1].value - known[0].value, let step = gap / Rational(k - j), let start = (step * Rational(j - 1)).flatMap({ known[0].value - $0 }) else { return nil }
                (by, first) = (step, start)
                steps.append(Step("Find the common difference", "Take one term from the other, then share that equally between the steps. From the \(W.ordinal(j)) term to the \(W.ordinal(k)) is \(k - j) step\(k - j == 1 ? "" : "s").", [MathLine(.multiply([.add([W.exact(known[1].value), W.exact(known[0].value.negated)]), .power(.integer(k - j), .minusOne)]), W.exact(step))]))
            } else {
                // (Two steps apart, the ratio could be positive or negative.)
                guard (k - j) % 2 == 1, let times = known[1].value / known[0].value, let top = Rational.exactRoot(times.numerator, k - j), let bottom = Rational.exactRoot(times.denominator, k - j), let ratio = Rational.make(top, bottom),
                      let start = ratio.power(j - 1).flatMap({ known[0].value / $0 }) else { return nil }
                (by, first) = (ratio, start)
                steps.append(Step("Find the common ratio", k - j == 1 ? "Divide one term by the one before." : "There are \(k - j) multiplications from the \(W.ordinal(j)) term to the \(W.ordinal(k)). Divide one term by the other, then take that root.", [MathLine(W.exact(known[1].value) / W.exact(known[0].value), W.exact(times))] + (k - j == 1 ? [] : [MathLine(.symbol("r"), W.exact(ratio))])))
            }
            if j > 1 { steps.append(Step("Go back to the first term", isAdding ? "Take the difference away once for each step back." : "Divide by the ratio once for each step back.", [MathLine(.symbol("first term"), W.exact(first))])) }
        }
        guard let known = isAdding ? W.arithmetic(first: first, step: by, steps) : W.geometric(first: first, ratio: by, steps), !by.isZero else { return nil }
        let row = "\(kind) sequence", at = "(?: (?:of|in|for) (?:the|this) (?:\(W.kinds) )?\(W.noun))?"
        if let parts = W.whole("\(W.find) (?:the )?(\\d+)(?:st|nd|rd|th) term\(at)", asked[2]), let k = Int(parts[1]), (1...10000).contains(k), terms[k] == nil, let value = known.term(k) {
            if k == 1 { return W.told(row, [MathLine(value)], steps) }
            let sum: Expr = isAdding ? .add([W.exact(first), .multiply([.integer(k - 1), W.exact(by)])]) : .multiply([W.exact(first), .power(W.exact(by), .integer(k - 1))])
            return W.told(row, [MathLine(value)], steps + [Step(isAdding ? "Add the difference \(k - 1) times" : "Multiply by the ratio \(k - 1) times", "Getting from the 1st term to the \(W.ordinal(k)) takes \(k - 1) steps.", [MathLine(sum, value)])])
        }
        if W.whole("\(W.find) (?:an? (?:expression|formula) for )?(?:the )?nth term\(at)", asked[2]) != nil, let rule = known.rule {
            return W.told(row, [MathLine(rule)], steps + [Step("Write the nth term", isAdding ? "The first term, and the difference added n − 1 times." : "The first term, multiplied by the ratio n − 1 times.", [MathLine(isAdding ? .add([W.exact(first), .multiply([.add([.symbol("n"), .minusOne]), W.exact(by)])]) : rule, rule)])])
        }
        if let parts = W.whole("\(W.find) (?:the )?(?:(1)th term and (?:the )?)?common (difference|ratio)\(at)|\(W.find) (?:the )?common (difference|ratio) and (?:the )?(1)th term\(at)", asked[2]), change == nil, terms[1] == nil, !(parts[1] + parts[4]).isEmpty, (parts[2] + parts[3] == "difference") == isAdding {
            return W.told(row, [MathLine(.symbol("first term a = \(W.shown(first)), common \(isAdding ? "difference d" : "ratio r") = \(W.shown(by))"))], steps)
        }
        if let parts = W.whole("\(W.find) (?:the )?common (difference|ratio)\(at)", asked[2]), change == nil, (parts[1] == "difference") == isAdding { return W.told(row, [MathLine(W.exact(by))], steps.filter { !$0.title.hasPrefix("Go back") }) }
        if let parts = W.whole("\(W.find) (?:the )?sum of (?:the )?first (\\d+) terms\(at)", asked[2]), let n = Int(parts[1]) { return sum(n, first, by, isAdding, steps, row) }
        return nil
    }

    /// The first so many terms added up.
    static func sum(_ n: Int, _ first: Rational, _ by: Rational, _ isAdding: Bool, _ steps: [Step], _ row: String) -> Problem? {
        guard (1...1000).contains(n) else { return nil }
        if isAdding {
            guard let double = first * Rational(2), let run = by * Rational(n - 1), let inside = double + run, let half = Rational.make(n, 2), let total = half * inside else { return nil }
            return W.told(row, [MathLine(W.exact(total))], steps + [Step("Use the sum formula", "Sₙ = n/2 (2a + (n − 1)d), with a = \(W.shown(first)), d = \(W.shown(by)) and n = \(n).",
                                                                     [MathLine(.multiply([.fraction(n, 2), .add([.multiply([.two, W.exact(first)]), .multiply([.integer(n - 1), W.exact(by)])])]), W.exact(total))])])
        }
        guard n <= 40, let power = by.power(n), let top = power - Rational(1), let bottom = by - Rational(1), !bottom.isZero, let share = top / bottom, let total = first * share else { return nil }
        return W.told(row, [MathLine(W.exact(total))], steps + [Step("Use the sum formula", "Sₙ = a(rⁿ − 1)/(r − 1), with a = \(W.shown(first)), r = \(W.shown(by)) and n = \(n).", [MathLine(.symbol("S"), W.exact(total))])])
    }

    /// "The first two terms of a Fibonacci sequence are a and b. Work out the 6th term in terms of a and b", or "Show that the 6th term is 3a + 5b".
    /// "The sum of the first n terms of a sequence is n² + 2n. Find the 4th term."
    static func fromSum(_ input: String) -> Problem? {
        guard let parts = W.groups("^(?:[^.?]*?\\. )??(?:the )?sum of (?:the )?first n terms of (?:a|an|the|this) (?:\(W.kinds) )?\(W.noun) is (?:given by )?([^.?=A-Za-z]*n[^.?=]*)[.] ?\(W.find) (?:the )?(\\d+)(?:st|nd|rd|th) term(?: of (?:the|this) \(W.noun))?[.?]?$", input), input.hasPrefix(parts[0]),
              let rule = Parser.expression(parts[2]), rule.symbols == ["n"], let line = Polynomial(rule, in: "n"), (1...3).contains(line.degree), let k = Int(parts[3]), (1...1000).contains(k), let zero = W.put(0, into: rule), zero.isZero,
              let up = W.put(k, into: rule), let before = W.put(k - 1, into: rule), let a = up.number?.rational, let b = before.number?.rational, let term = a - b else { return nil }
        let steps = [Step("Add up the first \(k)", "Put n = \(k) into the sum.", [MathLine(rule.substituting("n", with: .integer(k)), up)])] + (k == 1 ? [] : [Step("Add up the first \(k - 1)", "Put n = \(k - 1) into the sum.", [MathLine(rule.substituting("n", with: .integer(k - 1)), before)]), Step("Take one from the other", "What's left is the \(W.ordinal(k)) term.", [MathLine(.add([up, W.exact(b.negated)]), W.exact(term))])])
        return W.told("the \(W.ordinal(k)) term", [MathLine(W.exact(term))], steps)
    }

    private static func letters(_ words: String) -> Problem? {
        guard let parts = W.whole("(?:the 1th 2|the 1th and 2th|the 2 1th) terms (?:of|in) (?:a|this) fibonacci \(W.noun) are ([a-z]) and ([a-z])(?: respectively)? \(W.find) (?:an expression for )?(?:the )?(\\d+)(?:st|nd|rd|th) term(?: of (?:the|this) \(W.noun))?(?:(?: as an expression)? in terms of \\1 and \\2)?", words.replacingOccurrences(of: "first 2 terms", with: "1th 2 terms")),
              parts[1] != parts[2], let k = Int(parts[3]), (3...12).contains(k) else { return nil }
        var all: [Expr] = [.symbol(parts[1]), .symbol(parts[2])]
        while all.count < k { all.append(Simplify.expand(all[all.count - 1] + all[all.count - 2])) }
        return W.told("fibonacci sequence", [MathLine(all[k - 1])], [Step("Add the two before each time", "Each term is the two before it added together.", (2..<k).map { MathLine(.symbol("\(W.ordinal($0 + 1)) term"), all[$0]) })])
    }

    // MARK: A letter among the terms, a gap in the row

    /// "k, 2k + 1, 4k − 1 are the first three terms of an arithmetic sequence. Find the value of k."
    private static func unknown(_ question: W.Question) -> Problem? {
        let terms = question.terms.compactMap { $0 }
        guard terms.count == question.terms.count, terms.count >= 3, question.numbers == nil else { return nil }
        let letters = terms.reduce(into: Set<String>()) { $0.formUnion($1.symbols) }
        guard letters.count == 1, let x = letters.first else { return nil }
        let told = "(?:T are (?:the )?(?:(?:first )?(\\d+) )?(?:consecutive )?terms (?:of|in) (?:a|an) (arithmetic|linear|geometric) \(W.noun)|(?:the )?(?:first )?(\\d+)?(?: consecutive)? ?terms (?:of|in) (?:a|an) (arithmetic|linear|geometric) \(W.noun) are T|(?:a|an) (arithmetic|linear|geometric) \(W.noun) (?:starts|begins|has terms)(?: with)? T)"
        guard let parts = W.whole("\(told) (?:\(W.find) (?:the )?(?:possible )?(?:values? of )?\(x)|\(W.find) (?:the )?(positive) value of \(x)|\(W.find) (?:the )?(\\d+(?:st|nd|rd|th) term|nth term|common difference|common ratio)(?: of (?:the|this) \(W.noun))?)", question.words) else { return nil }
        for count in [parts[1], parts[3]] where !count.isEmpty && Int(count) != terms.count { return nil }
        let isGeometric = (parts[2] + parts[4] + parts[5]) == "geometric"
        let equation = isGeometric ? Equation(left: .power(terms[1], .two), right: .multiply([terms[0], terms[2]])) : Equation(left: .add([terms[1], Simplify.run(-terms[0])]), right: .add([terms[2], Simplify.run(-terms[1])]))
        var problem = Problem(kind: .solve([equation], unknowns: [x]), text: "", usesDecimals: false)
        problem.lead = [Step(isGeometric ? "The ratios are equal" : "The differences are equal", isGeometric ? "The second over the first is the third over the second. Multiplied across, the middle term squared is the other two multiplied." : "The second take away the first is the third take away the second.", [MathLine(equation.left, equation.right)])
            .hinted(isGeometric ? "Write two ratios that are equal" : "Write two differences that are equal", isGeometric ? "Second ÷ first is the same as third ÷ second. Multiplied across, that's the middle term squared = first × third." : "Second minus first is the same as third minus second.")]
        guard let solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty else { return nil }
        // Every other term has to fit too, and a geometric one can't have a nought in it.
        let good = solution.answers.compactMap { $0.relation == "=" ? $0.parts.last : nil }.filter { value in
            let put = terms.map { Simplify.run($0.substituting(x, with: value)) }
            guard !isGeometric || !put.contains(where: \.isZero) else { return false }
            return W.sequence(put, isGeometric ? "geometric" : "arithmetic") != nil
        }
        let kept = parts[6].isEmpty ? good : good.filter { ($0.evaluate() ?? 0) > 0 }
        if !parts[7].isEmpty {
            // The terms with the letter's value in them, and then what's asked of those.
            guard kept.count == 1, let known = W.sequence(terms.map { Simplify.run($0.substituting(x, with: kept[0])) }, isGeometric ? "geometric" : "arithmetic") else { return nil }
            let listed = terms.map { Format.text(Simplify.run($0.substituting(x, with: kept[0]))) }.joined(separator: ", ")
            let answer: Expr?
            if parts[7] == "nth term" { answer = known.rule }
            else if parts[7].hasPrefix("common") { answer = parts[7].hasSuffix("ratio") == isGeometric ? known.change : nil }
            else { answer = Int(parts[7].prefix(while: \.isNumber)).flatMap { (1...1000).contains($0) ? known.term($0) : nil } }
            guard let answer else { return nil }
            return W.told(question.row, [MathLine(answer)], problem.lead + solution.steps.filter { $0.title != "Check" } + [Step("Put \(x) = \(Format.text(kept[0])) in", "The terms are \(listed).", [MathLine(answer)]).hinted(nil, "That gives you the terms. Then find what's asked for.")])
        }
        if kept.count == solution.answers.count, kept.count == 1 { return problem }
        guard !kept.isEmpty, kept.count == 1 || question.words.contains("values") else { return nil }
        return W.told(question.row, kept.map { MathLine(.symbol(x), $0) }, problem.lead + solution.steps)
    }

    /// 4, 9, …, 19, 24: the gap, from the steps on each side of it.
    static func missing(_ question: W.Question, _ kind: String) -> Problem? {
        let known = question.terms.enumerated().compactMap { place, term in term?.number?.rational.map { (place + 1, $0) } }
        guard let gap = question.terms.firstIndex(where: { $0 == nil }), question.terms.filter({ $0 == nil }).count == 1, known.count == question.terms.count - 1, known.count >= 3 || (known.count == 2 && kind == "arithmetic") else { return nil }
        let (j, a) = known[0], (k, b) = known[1]
        if ["", "arithmetic", "linear", "number"].contains(kind), let step = (b - a).flatMap({ $0 / Rational(k - j) }), !step.isZero, let first = (step * Rational(j - 1)).flatMap({ a - $0 }), let line = W.arithmetic(first: first, step: step, []),
           known.allSatisfy({ line.number($0.0) == $0.1 }), let value = line.term(gap + 1) {
            return W.told(question.row, [MathLine(value)], [Step("Find how it goes up", "The terms go up by \(W.shown(step)) each time.").hinted(nil, "Take a term from the one after it. A jump over the gap counts as two steps."), Step("Fill the gap", "Work from a term next to it.", [MathLine(value)])])
        }
        guard ["", "geometric", "number"].contains(kind), let pair = zip(known.dropFirst(), known).first(where: { $0.0 == $1.0 + 1 }), let ratio = pair.0.1 / pair.1.1, let first = ratio.power(pair.1.0 - 1).flatMap({ pair.1.1 / $0 }),
              let line = W.geometric(first: first, ratio: ratio, []), known.allSatisfy({ line.number($0.0) == $0.1 }), let value = line.term(gap + 1) else { return nil }
        return W.told(question.row, [MathLine(value)], [Step("Find how it changes", "Each term is \(W.shown(ratio)) times the one before.").hinted(nil, "Divide a term by the one just before it."), Step("Fill the gap", "Work from a term next to it.", [MathLine(value)])])
    }

    // MARK: Terms by their number

    /// The 5th term, the first three terms, the sum or the ratio of two of them.
    static func terms(_ question: W.Question, _ words: String, _ made: (String) -> W.Sequence?) -> Problem? {
        let row = question.row, place = "(?:the )?(\\d+)(?:st|nd|rd|th)"
        func steps(_ known: W.Sequence) -> [Step] {
            guard let rule = known.rule, !known.steps.isEmpty else { return known.steps }
            return known.steps + [Step("Find the nth term", W.nthTermHow(known), [MathLine(.symbol("nth term"), rule)])]
        }
        func worked(_ known: W.Sequence, _ k: Int, _ value: Expr) -> Step {
            guard let rule = known.rule else { return Step("Carry it on to the \(W.ordinal(k)) term", "Do the same again each time, one term after another.", [MathLine(.symbol("… " + (max(k - 4, 1)...k).compactMap(known.term).map(Format.text).joined(separator: ", ")))]) }
            return Step("Put n = \(k) in", "", [MathLine(rule.substituting("n", with: .integer(k)), value)])
        }
        if let parts = W.whole("\(W.find) (?:the )?(?:value of )?\(place) (?:term|number)\(W.at)", words), let k = Int(parts[1]), let known = made(parts[2]) {
            guard (1...10000).contains(k), let value = known.term(k) else { return nil }
            return W.told(row, [MathLine(value)], steps(known) + [worked(known, k, value)])
        }
        if let parts = W.whole("\(W.find) (?:the )?(twice|double|half|\\d+ times) \(place) term\(W.at)", words), let k = Int(parts[2]), (1...10000).contains(k), let known = made(parts[3]), let value = known.term(k),
           let times = parts[1] == "half" ? Rational.make(1, 2) : ["twice", "double"].contains(parts[1]) ? Rational(2) : Int(parts[1].dropLast(6)).map({ Rational($0) }) {
            let answer = Simplify.run(W.exact(times) * value)
            return W.told(row, [MathLine(answer)], steps(known) + [worked(known, k, value), Step("Then take \(parts[1])\(parts[1] == "half" ? " of" : "") that", "", [MathLine(.multiply([W.exact(times), value]), answer)])])
        }
        if let parts = W.whole("\(W.find) (?:the )?first (\\d+) terms\(W.at)", words), question.rule != nil, let count = Int(parts[1]), (2...10).contains(count), let known = made(parts[2]), let rule = question.rule {
            let all = (1...count).compactMap(known.term)
            guard all.count == count else { return nil }
            return W.told(row, [MathLine(.symbol(all.map(Format.text).joined(separator: ", ")))], [Step("Put n = 1, 2, 3, … into the rule", "", (1...min(count, 4)).map { MathLine(rule.substituting("n", with: .integer($0)), all[$0 - 1]) })])
        }
        if let parts = W.whole("\(W.find) (?:the )?sum of (?:the )?first (\\d+) terms\(W.at)", words), let n = Int(parts[1]), let known = made(parts[2]) {
            if known.kind == "arithmetic" || known.kind == "geometric", let first = known.number(1), let by = known.change?.number?.rational { return sum(n, first, by, known.kind == "arithmetic", known.steps, row) }
            guard let line = known.rule.flatMap({ Polynomial($0, in: "n") }), line.degree == 1, let first = known.number(1) else { return nil }
            return sum(n, first, line.leading, true, [Step("Find the first term and the difference", "The first term is \(W.shown(first)), and the terms go up by \(W.shown(line.leading)) each time.").hinted(nil, "Put n = 1 in for the first term. The number in front of n is the difference.")], row)
        }
        guard let parts = W.whole("\(W.find) (?:the )?(?:(sum|total|difference|product|ratio|mean) (?:of|between) )?\(place)(?: term)? (?:and|to|from) \(place) terms?\(W.at)", words), let j = Int(parts[2]), let k = Int(parts[3]), let known = made(parts[4]),
              (1...10000).contains(j), (1...10000).contains(k), let one = known.term(j), let other = known.term(k) else { return nil }
        let both = Step("Work out both terms", known.rule == nil ? "Carry the sequence on until you reach them." : "Put each term's number in place of n.", [MathLine(.symbol("\(W.ordinal(j)) term"), one), MathLine(.symbol("\(W.ordinal(k)) term"), other)])
        if parts[1].isEmpty {
            guard words.contains(" and ") else { return nil }
            return W.told(row, [MathLine(.symbol("\(Format.text(one)) and \(Format.text(other))"))], steps(known) + [both])
        }
        guard let a = one.number?.rational, let b = other.number?.rational else { return nil }
        var working: MathLine, title: String
        switch parts[1] {
        case "sum", "total":
            guard let total = a + b else { return nil }
            (title, working) = ("Add them", MathLine(.add([one, other]), W.exact(total)))
        case "difference":
            guard let gap = max(a, b) - min(a, b) else { return nil }
            (title, working) = ("Take one from the other", MathLine(.add([W.exact(max(a, b)), W.exact(min(a, b).negated)]), W.exact(gap)))
        case "product":
            guard let product = a * b else { return nil }
            (title, working) = ("Multiply them", MathLine(.multiply([one, other]), W.exact(product)))
        case "mean":
            guard let total = a + b, let mean = total / Rational(2) else { return nil }
            (title, working) = ("Add them and halve it", MathLine(.multiply([.add([one, other]), .fraction(1, 2)]), W.exact(mean)))
        default:
            guard a > Rational(0), b > Rational(0), let share = a / b else { return nil }
            (title, working) = ("Write the ratio in its simplest form", MathLine(.symbol("\(Format.text(one)) : \(Format.text(other))"), .symbol("\(share.numerator) : \(share.denominator)")))
        }
        return W.told(row, [MathLine(working.parts[1])], steps(known) + [both, Step(title, "", [working])])
    }

    // MARK: Terms that fit something

    /// Which term is 101, whether 97 is one, how many are under 100, the first that's over 200.
    static func search(_ question: W.Question, _ words: String, _ made: (String) -> W.Sequence?) -> Problem? {
        let row = question.row, size = "(−?\\d+(?:\\.\\d+)?)"
        func intro(_ known: W.Sequence, _ rule: Expr) -> [Step] { known.steps + (question.terms.isEmpty ? [] : [Step("Find the nth term", W.nthTermHow(known), [MathLine(.symbol("nth term"), rule)])]) }
        /// How n is found, by what the rule has in it. (`isAsked`: whether there's such a term at all.)
        func finding(_ known: W.Sequence, isAsked: Bool) -> String {
            (known.rule.flatMap { Polynomial($0, in: "n") }?.degree == 1 ? "Undo what's been done to n, one step at a time." : "Get everything on one side, so it equals 0, and find n.") + (isAsked ? " A place in the sequence has to be a whole number, 1 or more." : "")
        }
        /// Where a value comes in the sequence, or where it would.
        func place(of wanted: Rational, _ kind: String) -> (known: W.Sequence, steps: [Step], n: Int?, near: Expr?)? {
            guard let known = made(kind), let rule = known.rule, let side = Polynomial(Simplify.expand(rule - W.exact(wanted)), in: "n"), (1...2).contains(side.degree) else { return nil }
            let lead = intro(known, rule) + [Step("Set it equal to \(W.shown(wanted))", "The n that solves it is the term's place in the sequence.", [MathLine(rule, W.exact(wanted))])]
            let good = side.rationalRoots.filter { $0.isInteger && $0.numerator > 0 }
            guard good.count <= 1 else { return nil }
            let near = side.degree == 1 ? side.rationalRoots.first.map(W.exact) : nil
            return (known, lead, good.first?.numerator, near)
        }
        let member = "(?:a (?:term|number) (?:in|of)|in|part of)"
        let named = "(?: (?:the|this|a|an))?(?: \(W.kinds))?(?: \(W.noun))?(?:(?: (?:which|that))? (?:starts|begins|goes)(?: with)?| with terms)?(?: T| nth term is R)?"
        // "Which term of the sequence is 101?"
        if let parts = W.whole("(?:which|what) (?:number )?term\(W.at) (?:is(?: equal to)?|has (?:a |the )?value(?: of)?|equals) \(size)", words).map({ [$0[2], $0[1]] })
            ?? W.whole("\(W.find) (?:the )?(?:term number|position) of \(size)\(W.at)", words).map({ [$0[1], $0[2]] })
            ?? W.whole("\(size) is \(member)\(named) (?:which term is it|\(W.find) the (?:term number|number of (?:the|this) term|position of (?:the|this) term|value of n))", words).map({ [$0[1], $0[2]] }),
           let wanted = W.value(parts[0]) {
            guard let (known, steps, n, _) = place(of: wanted, parts[1]), let n else { return nil }
            return W.told(row, [MathLine(.symbol("n"), .integer(n))], steps + [Step("Solve it", "It's the \(W.ordinal(n)) term.", [MathLine(.symbol("n"), .integer(n))]).hinted(nil, finding(known, isAsked: false))])
        }
        // "Is 97 a term of the sequence?", "Tom says 97 is a term of the sequence. Is he correct?", "Show that 97 is not a term of the sequence"
        let asks: [(String, Bool?)] = [("(?:is|could|can|does) (?:the number )?\(size) (?:be )?(?:also )?\(member)\(named)", nil), ("(?:is|could) \(size) (?:be )?a term", nil),
                                       ("[a-z]+ (?:says|thinks|claims) (?:that )?\(size) is \(member)\(named) is (?:he|she|[a-z]+) (?:correct|right)", nil),
                                       ("(?:show that|explain why|prove that) \(size) (?:is not|isn't|cannot be|can't be) (?:\(member)\(named)|a term)", false), ("(?:show that|explain why|prove that) \(size) is (?:\(member)\(named)|a term)", true)]
        for (pattern, claim) in asks {
            guard let parts = W.whole(pattern, words), let wanted = W.value(parts[1]) else { continue }
            guard let (known, steps, n, near) = place(of: wanted, parts.count > 2 ? parts[2] : ""), claim == nil || claim == (n != nil) else { return nil }
            if let n { return W.told(row, [MathLine(.symbol("Yes, it's the \(W.ordinal(n)) term"))], steps + [Step("Solve it", "n is a whole number, so it's in the sequence.", [MathLine(.symbol("n"), .integer(n))]).hinted(nil, finding(known, isAsked: true))]) }
            return W.told(row, [MathLine(.symbol("No, it isn't a term"))], steps + [Step("Solve it", "n has to be a whole number that's 1 or more, and it isn't.", near.map { [MathLine(.symbol("n"), $0)] } ?? []).hinted(nil, finding(known, isAsked: true))])
        }
        // "How many terms are between 20 and 50?"
        if let parts = W.whole("how many (?:of the )?(?:terms|numbers)\(W.at)(?: that)?(?: are| lie)? between \(size) and \(size)", words) ?? W.whole("how many (?:terms|numbers)(?: that)?(?: are| lie)? between \(size) and \(size)(?: are)?\(W.at)", words).map({ [$0[0], $0[3], $0[1], $0[2]] }),
           let low = W.value(parts[2]), let high = W.value(parts[3]), low < high, let known = made(parts[1]), let rule = known.rule, let line = Polynomial(rule, in: "n"), line.degree == 1 {
            let places = (1...20000).filter { known.number($0).map { $0 > low && $0 < high } ?? false }
            // (Where an end is a term itself, "between" could go either way.)
            guard let start = places.first, let end = places.last, end < 19000, ![start - 1, end + 1].contains(where: { $0 > 0 && [low, high].contains(known.number($0)) }) else { return nil }
            return W.told(row, [MathLine(.integer(places.count))], intro(known, rule) + [Step("Find the first and last that fit", "Set the nth term equal to each limit to see roughly where n is.", [MathLine(.symbol("\(W.ordinal(start)) term"), known.term(start) ?? .zero), MathLine(.symbol("\(W.ordinal(end)) term"), known.term(end) ?? .zero)]), Step("Count from one to the other", "n goes from \(start) to \(end).", [MathLine(.integer(places.count))]).hinted(nil, "Take the first one's place from the last one's, then add 1 so that both ends count.")])
        }
        // "Sam says that 85 cannot be a term. Is he right?"
        if let parts = W.whole("[a-z]+ (?:says|thinks|claims) (?:that )?\(size) (?:is not|isn't|cannot be|can't be|could not be) (?:\(member)\(named)|a term) is (?:he|she|[a-z]+) (?:correct|right)", words), let wanted = W.value(parts[1]) {
            guard let (known, steps, n, near) = place(of: wanted, parts[2]) else { return nil }
            if let n { return W.told(row, [MathLine(.symbol("No, it's the \(W.ordinal(n)) term"))], steps + [Step("Solve it", "n is a whole number, so it's in the sequence.", [MathLine(.symbol("n"), .integer(n))]).hinted(nil, finding(known, isAsked: true))]) }
            return W.told(row, [MathLine(.symbol("Yes, it isn't a term"))], steps + [Step("Solve it", "n has to be a whole number that's 1 or more, and it isn't.", near.map { [MathLine(.symbol("n"), $0)] } ?? []).hinted(nil, finding(known, isAsked: true))])
        }
        // "How many terms are less than 100?", "Work out the first term that is over 200", "the largest term less than 100", "the first negative term"
        let test = "(?:(?:that is |that are |which is |which are |to be |is |are )?(over|under|above|below|greater than|more than|bigger than|less than|smaller than|at least|at most) \(size)|(?:that is |which is |to be )?a (multiple) of \(size)|(?:that are |are )?(positive|negative))"
        var ask = "", kind = "", how = "", limit: Rational?
        if let parts = W.whole("how many (?:of the )?(?:terms|numbers)\(W.at) \(test)", words) { (ask, kind, how, limit) = ("count", parts[1], parts[2] + parts[4] + parts[6], W.value(parts[3] + parts[5]) ?? (parts[6].isEmpty ? nil : Rational(0))) }
        else if let parts = W.whole("\(W.find) (?:the )?(?:value of )?(?:the )?(first|largest|greatest|biggest|highest|smallest|least|lowest|\\d+(?:st|nd|rd|th)) (?:term|number)\(W.at) \(test)", words) { (ask, kind, how, limit) = (parts[1], parts[2], parts[3] + parts[5] + parts[7], W.value(parts[4] + parts[6]) ?? (parts[7].isEmpty ? nil : Rational(0))) }
        else if let parts = W.whole("\(W.find) (?:the )?(?:value of )?(?:the )?(first|largest|greatest|biggest|highest|smallest|least|lowest|\\d+(?:st|nd|rd|th)) (?:term|number) \(test)\(W.at)", words) { (ask, kind, how, limit) = (parts[1], parts[7], parts[2] + parts[4] + parts[6], W.value(parts[3] + parts[5]) ?? (parts[6].isEmpty ? nil : Rational(0))) }
        else if let parts = W.whole("how many (?:terms|numbers) \(test)(?: are(?: there)?)?\(W.at)", words) { (ask, kind, how, limit) = ("count", parts[6], parts[1] + parts[3] + parts[5], W.value(parts[2] + parts[4]) ?? (parts[5].isEmpty ? nil : Rational(0))) }
        else if let parts = W.whole("\(W.find) (?:the )?(?:value of )?(?:the )?(first|largest|greatest|smallest|least) (positive|negative) term\(W.at)", words) { (ask, kind, how, limit) = (parts[1], parts[3], parts[2], Rational(0)) }
        else if let parts = W.whole("how many (positive|negative) terms (?:are there(?: in (?:the|this) sequence)?|does (?:the|this) sequence have)", words) { (ask, how, limit) = ("count", parts[1], Rational(0)) }
        guard !ask.isEmpty, let limit, let known = made(kind), let rule = known.rule, let line = Polynomial(rule, in: "n"), line.degree == 1, let a = known.number(1), let b = known.number(2), how != "multiple" || limit > Rational(0) else { return nil }
        let isUp = b > a
        func fits(_ value: Rational) -> Bool {
            switch how {
            case "over", "above", "greater than", "more than", "bigger than", "positive": value > limit
            case "under", "below", "less than", "smaller than", "negative": value < limit
            case "at least": value >= limit
            case "at most": value <= limit
            default: (value / limit)?.isInteger == true
            }
        }
        let far = 20000
        let places = (1...far).filter { known.number($0).map(fits) ?? false }
        guard let start = places.first, let end = places.last else { return nil }
        let goesOn = end > far - 200
        let sign = ["over": ">", "above": ">", "greater than": ">", "more than": ">", "bigger than": ">", "positive": ">", "at least": "≥", "at most": "≤"][how] ?? "<"
        var setUp = intro(known, rule)
        if how != "multiple" {
            let compared = ["positive": "Positive means more than 0.", "negative": "Negative means less than 0."][how] ?? "Compare the nth term with \(W.shown(limit)), using <, >, ≤ or ≥."
            setUp.append(Step("Write what's wanted as an inequality", compared, [MathLine(rule, W.exact(limit), relation: sign)]))
            // Where n has to be, from the first term and the step.
            if let step = b - a, let rest = limit - a, let along = rest / step, let edge = along + Rational(1) {
                let turned = ["<": ">", ">": "<", "≤": "≥", "≥": "≤"][sign] ?? sign
                setUp.append(Step("Solve it for n", "Do the same to both sides, as in an equation.\(isUp ? "" : " If you divide by a minus number, turn the sign round.")", [MathLine(.symbol("n"), W.exact(edge), relation: isUp ? sign : turned)]))
            }
        }
        if ask == "count" {
            guard !goesOn, how != "multiple" else { return nil }
            return W.told(row, [MathLine(.integer(places.count))], setUp + [Step("Count the whole numbers that fit", "n goes from \(start) to \(end).", [MathLine(.integer(places.count))]).hinted(nil, "n is a whole number that's 1 or more.")])
        }
        let chosen: Int?
        if ask == "first" || ask == "1th" { chosen = how == "multiple" || start > 1 ? start : nil }
        else if let k = Int(ask.prefix(while: \.isNumber)) { chosen = places.count >= k && (start > 1 || how == "multiple") ? places[k - 1] : nil }
        else if ["largest", "greatest", "biggest", "highest"].contains(ask) { chosen = isUp ? (goesOn ? nil : end) : start }
        else { chosen = isUp ? start : (goesOn ? nil : end) }
        guard let chosen, let value = known.term(chosen) else { return nil }
        return W.told(row, [MathLine(value)], setUp + [how == "multiple"
            ? Step("Look for a multiple of \(W.shown(limit))", "Work along the terms until one divides by \(W.shown(limit)). The one that fits is n = \(chosen).", [MathLine(rule.substituting("n", with: .integer(chosen)), value)]).hinted(nil, "Work along the terms until one divides by it.")
            : Step("Work out that term", "The one that fits is n = \(chosen).", [MathLine(rule.substituting("n", with: .integer(chosen)), value)]).hinted("Choose n and work out that term", "n has to be a whole number. Pick the one that's wanted and put it into the nth term.")])
    }
}
