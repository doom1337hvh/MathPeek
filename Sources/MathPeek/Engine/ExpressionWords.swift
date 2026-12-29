import Foundation

/// Algebra written from words: "Pens cost 20p each… the total cost of x pens and y rulers", "Sam has n sweets. He eats 3…", "£40 plus £15 for each day",
/// "5 less than y"; and the same phrases with "a number" in them, which make an equation: "Three times a number plus 4 is 19".
enum ExpressionWords {
    static func problem(_ text: String) -> Problem? {
        let lines = sentences(text)
        guard (1...5).contains(lines.count) else { return nil }
        return aboutNumber(lines) ?? pairOfNumbers(lines) ?? formula(lines) ?? changing(lines) ?? packs(lines)
    }

    private static let write = "(?:write|write down|find|give|work out)"
    private static let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "twelve": 12, "twenty": 20]

    private static func whole(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = Patterns.expression(pattern: "^(?:\(pattern))$", options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { index in Range(match.range(at: index), in: text).map { String(text[$0]) } ?? "" }
    }
    private static func sentences(_ text: String) -> [String] {
        text.replacingOccurrences(of: #"[.?!;](?= |$)"#, with: "\n", options: .regularExpression).split(separator: "\n").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ,:")) }.filter { !$0.isEmpty }
    }
    private static func count(_ word: String) -> Rational? { counts[word.lowercased()].map { Rational($0) } ?? Rational.parse(word) }
    private static func exact(_ value: Rational) -> Expr { .number(.exact(value)) }
    private static func told(_ question: String, _ answers: [MathLine], _ steps: [Step]) -> Problem {
        var problem = Problem(kind: .worded(question: question, answers: answers), text: "", usesDecimals: false)
        problem.lead = steps
        return problem
    }
    /// "pens" and "pen" are the same thing.
    private static func single(_ word: String) -> String {
        let word = word.lowercased()
        for (plural, one) in [("children", "child"), ("ies", "y"), ("ches", "ch"), ("shes", "sh"), ("sses", "ss"), ("xes", "x"), ("oes", "o")] where word.hasSuffix(plural) { return String(word.dropLast(plural.count)) + one }
        return word.hasSuffix("s") && !word.hasSuffix("ss") ? String(word.dropLast()) : word
    }

    // MARK: Phrases

    /// "three times a number plus 4", "5 less than y", "the product of 3 and n": what it comes to. Nil where it could be read two ways.
    private static func phrase(_ text: String, _ base: [String: Expr]) -> Expr? {
        let text = text.trimmingCharacters(in: .whitespaces), size = "(\\d+(?:\\.\\d+)?|one|two|three|four|five|six|seven|eight|nine|ten|twelve|twenty|[a-z])"
        func amount(_ word: String) -> Expr? { word.count == 1 && word.first!.isLetter ? base[word] : count(word).map(exact) }
        if let known = base[text.lowercased()] { return known }
        if let value = count(text) { return exact(value) }
        // ("The sum of x and 3 multiplied by 2": the three, or all of it? It isn't said.)
        func isPlain(_ part: String) -> Bool { part.range(of: #"\b(?:multiplied|divided|plus|add|minus|subtract|take away|squared|cubed)\b|\btimes \d"#, options: [.regularExpression, .caseInsensitive]) == nil }
        if let parts = whole("(?:the sum of )(.+?) and (.+)", text), !parts[2].contains(" and "), isPlain(parts[2]), let a = phrase(parts[1], base), let b = phrase(parts[2], base) { return .add([a, b]) }
        if let parts = whole("(?:the product of )(.+?) and (.+)", text), !parts[2].contains(" "), let a = phrase(parts[1], base), let b = phrase(parts[2], base) { return .multiply([a, b]) }
        if let parts = whole("\(size) (more|greater|bigger|less|smaller|fewer) than (.+)", text), let by = amount(parts[1]), !parts[3].contains(" and "), isPlain(parts[3]), let from = phrase(parts[3], base) {
            return .add([from, ["more", "greater", "bigger"].contains(parts[2].lowercased()) ? by : Simplify.run(-by)])
        }
        // (The last thing done, with a simple phrase in front: "three times a number plus 4" is 3n + 4. "The square of x plus 3" could be either.)
        if let parts = whole("(.+) (plus|add|minus|subtract|take away) \(size)", text), let by = amount(parts[3]), !parts[1].lowercased().hasPrefix("the "), let from = phrase(parts[1], base) { return .add([from, ["plus", "add"].contains(parts[2].lowercased()) ? by : Simplify.run(-by)]) }
        if let parts = whole("(\\S+|a number|the number) (multiplied by|times|divided by) \(size)", text), let by = amount(parts[3]), let from = phrase(parts[1], base) { return parts[2].lowercased() == "divided by" ? .multiply([from, .power(by, .minusOne)]) : .multiply([by, from]) }
        if let parts = whole("(?:(twice|double|half|half of|(\\S+) times|the square of|the cube of)) (\\S+|a number|the number|the same number)", text), let of = phrase(parts[3], base) {
            switch parts[1].lowercased() {
            case "twice", "double": return .multiply([.two, of])
            case "half", "half of": return .multiply([.fraction(1, 2), of])
            case "the square of": return .power(of, .two)
            case "the cube of": return .power(of, .integer(3))
            default: return amount(parts[2]).map { .multiply([$0, of]) }
            }
        }
        if let parts = whole("(\\S+|a number|the number) (squared|cubed)", text), let of = phrase(parts[1], base) { return .power(of, parts[2].lowercased() == "squared" ? .two : .integer(3)) }
        return nil
    }

    /// "Three times a number plus 4 is 19. What is the number?", "Write an expression for 5 less than y"
    private static func aboutNumber(_ lines: [String]) -> Problem? {
        if lines.count == 1, let parts = whole("\(write) an (?:algebraic )?expression(?:,? in terms of [a-z](?: and [a-z])?,?)? for:? (.+)", lines[0]), !parts[1].contains(",") {
            let letters = Set(parts[1].split(separator: " ").filter { $0.count == 1 && $0.first!.isLetter && $0 != "a" }.map(String.init))
            guard !letters.isEmpty, let expr = phrase(parts[1], Dictionary(uniqueKeysWithValues: letters.map { ($0, Expr.symbol($0)) })), expr.symbols == letters else { return nil }
            let tidy = Simplify.run(expr)
            // (“6 less than twice y” is said the other way round from how it's written.)
            let turned = whole("(\\S+) (more|greater|bigger|less|smaller|fewer) than (.+)", parts[1]).map { said in
                "Start with “\(said[3])”. “\(said[1]) \(said[2]) than” means \(["more", "greater", "bigger"].contains(said[2].lowercased()) ? "add \(said[1]) to that" : "take \(said[1]) away from that")."
            }
            let step = Step("Write the words as algebra", "“\(parts[1])”", [MathLine(tidy)])
            return told("the expression", [MathLine(tidy)], [turned.map { step.hinted(nil, $0) } ?? step])
        }
        guard lines.count == 2 || lines.count == 3, whole("(?:find|work out|what is|what was|calculate|determine) the (?:number|value of the number)", lines[lines.count - 1]) != nil else { return nil }
        let x = Expr.symbol("n"), base = ["a number": x, "the number": x, "the same number": x], number = "(−?\\d+(?:\\.\\d+)?)"
        let said = lines.dropLast().joined(separator: ", ")
        var left: Expr?, right: Expr?
        let gives = "(?: ?,? ?(?:and )?(?:the (?:answer|result) is|gives|to give|you get|equals|is equal to|is))"
        if let parts = whole("(?:when |if )?\(number.replacingOccurrences(of: "−?", with: "")) is (added to|subtracted from|taken away from) (.+?),?\(gives) \(number)", said), let by = count(parts[1]), let from = phrase(parts[3], base) {
            (left, right) = (.add([from, exact(parts[2].lowercased() == "added to" ? by : by.negated)]), SequenceWords.value(parts[4]).map(exact))
        } else if let parts = whole("(?:when |if )?(a number) is (multiplied by \\S+|divided by \\S+|doubled|halved|squared|trebled|tripled),? (?:and )?(?:then )?(?:(\\S+) is (?:then )?(added|subtracted|taken away),?)?\(gives) \(number)", said) {
            let how = parts[2].lowercased(), by = how.split(separator: " ").last.flatMap { count(String($0)) }
            let first: Expr? = how.hasPrefix("mult") ? by.map { .multiply([exact($0), x]) } : how.hasPrefix("div") ? by.map { .multiply([x, .power(exact($0), .minusOne)]) } : how == "doubled" ? .multiply([.two, x]) : how == "halved" ? .multiply([x, .fraction(1, 2)]) : how == "squared" ? .power(x, .two) : .multiply([.integer(3), x])
            if parts[3].isEmpty { left = first } else if let then = count(parts[3]), let first { left = .add([first, exact(parts[4].lowercased() == "added" ? then : then.negated)]) }
            right = SequenceWords.value(parts[5]).map(exact)
        } else if let parts = whole("(.+?) (?:is|equals|gives|is equal to|is the same as) (.+)", said) {
            left = phrase(parts[1], base); right = phrase(parts[2], base)
        }
        guard let left, let right, left.symbols.union(right.symbols) == ["n"], let solution = Engine.solve(Problem(kind: .solve([Equation(left: left, right: right)], unknowns: ["n"]), text: "", usesDecimals: false), angles: .degrees), solution.answers.count == 1, solution.answers[0].relation == "=", let value = solution.answers[0].parts.last, value.number?.rational != nil else { return nil }
        return told("the number", [MathLine(value)], [Step("Write it as an equation", "Call the number n. Write what's done to it on one side, and what that comes to on the other.", [MathLine(left, right)])] + solution.steps.filter { $0.title != "Check" })
    }

    // MARK: Two numbers

    /// "Two numbers have a sum of 20 and a difference of 6", "Two numbers add up to 25. One is 7 more than the other."
    private static func pairOfNumbers(_ lines: [String]) -> Problem? {
        guard lines.count == 2 || lines.count == 3, let ask = whole("(?:find|work out|what are|what is|calculate) (?:the (?:two |value of the two )?numbers|both numbers|the (?:value of the )?(larger|smaller|bigger|greater) (?:number|of the (?:two )?numbers))", lines[lines.count - 1]) else { return nil }
        let said = lines.dropLast().joined(separator: ". "), n = "(\\d+(?:\\.\\d+)?)", times = "(twice|double|(?:\\S+) times)"
        var sum: Rational?, gap: Rational?, factor: Rational?
        if let parts = whole("two (?:whole )?numbers have a sum of \(n) and a difference of \(n)|the sum of two (?:whole )?numbers is \(n)(?: and|\\.) (?:their|the) difference (?:between them )?is \(n)|two (?:whole )?numbers have a difference of \(n) and a sum of \(n)|the difference between two (?:whole )?numbers is \(n)(?: and|\\.) their sum is \(n)", said) {
            sum = Rational.parse(parts[1] + parts[3] + parts[6] + parts[8]); gap = Rational.parse(parts[2] + parts[4] + parts[5] + parts[7])
        } else if let parts = whole("(?:two (?:whole )?numbers (?:add up to|have a (?:sum|total) of|add to|total)|the (?:sum|total) of two (?:whole )?numbers is) \(n)(?: and|\\.) one (?:number |of (?:them|the numbers) )?is (?:(\\S+) (more|less|greater|bigger|larger|smaller) than|\(times)) the other(?: number| one)?", said) {
            sum = Rational.parse(parts[1])
            if !parts[2].isEmpty { gap = count(parts[2]); guard gap != nil else { return nil } }
            else { factor = ["twice", "double"].contains(parts[4].lowercased()) ? Rational(2) : count(String(parts[4].split(separator: " ")[0])); guard factor != nil else { return nil } }
        }
        guard let sum else { return nil }
        let x = Expr.symbol("x"), other: Expr, small: Rational?
        if let gap { other = .add([x, exact(gap)]); small = (sum - gap).flatMap { $0 / Rational(2) } } else if let factor, let parts = factor + Rational(1) { other = .multiply([exact(factor), x]); small = sum / parts } else { return nil }
        guard let small, let big = sum - small, small < big else { return nil }
        let steps = [Step("Use a letter", "Call the smaller number x. The other is \(Format.text(other)).", [MathLine(.add([x, other]), exact(sum))])
            .hinted(nil, "Call the smaller number x. Write the other one using x, then add the two together to make an equation."), Step("Solve it", "Collect the x terms and get x on its own. That's the smaller number, and the other comes from it.", [MathLine(x, exact(small)), MathLine(other, exact(big))])]
        if ask[1].isEmpty { return told("the numbers", [MathLine(.symbol("\(Format.text(exact(small))) and \(Format.text(exact(big)))"))], steps) }
        return told("the number", [MathLine(exact(ask[1].lowercased() == "smaller" ? small : big))], steps)
    }

    // MARK: Formulas

    /// "The cost of hiring a van is £40 plus £15 for each day. Write a formula for the cost, £C, of hiring the van for d days."
    private static func formula(_ lines: [String]) -> Problem? {
        guard (2...3).contains(lines.count), let first = whole("[a-z' −-]+? £(\\d+(?:\\.\\d+)?)(?: (?:fixed charge|call[− -]out(?: fee| charge)?|booking fee|deposit|standing charge|to start))? ?,? ?(?:plus|and then|and|\\+) £(\\d+(?:\\.\\d+)?) (?:for each|for every|per|an|a) ([a-z]+)(?: (?:travelled|driven|used|hired|worked|of (?:work|hire|use|labour)|(?:that )?(?:it|he|she|they|the [a-z]+) (?:works?|travels?|drives?|is hired|is used)))?", lines[0]),
              let fixed = Rational.parse(first[1]), let rate = Rational.parse(first[2]) else { return nil }
        let money = "£? ?((?-i:[A-Z]))(?: pounds)?", ask: [String]
        if lines.count == 2, let found = whole("\(write) (?:down )?(?:a |the )?(?:formula|equation) for the (?:total )?(?:cost|charge|price|amount|bill)(?:[a-z ]*?),? ?\(money),?(?: [a-z ]+?)? (?:for|for a journey of|of a journey of|of travelling|to travel) ((?-i:[a-z])) ([a-z]+)", lines[1]) { ask = found }
        else if lines.count == 3, let found = whole("the (?:total )?(?:cost|charge|price|bill)(?: of [a-z ]+?)? for ((?-i:[a-z])) ([a-z]+) is \(money)", lines[1]), let last = whole("\(write) (?:down )?(?:a |the )?(?:formula|equation) for ([A-Z]) in terms of ([a-z])", lines[2]), last[1] == found[3], last[2] == found[1] { ask = [found[0], found[3], found[1], found[2]] }
        else { return nil }
        guard single(ask[3]) == single(first[3]) else { return nil }
        let rule = Simplify.run(.add([.multiply([exact(rate), .symbol(ask[2])]), exact(fixed)]))
        return told("the formula", [MathLine(.symbol(ask[1]), rule)], [Step("Multiply the rate by how many", "£\(first[2]) for each \(single(first[3])) is \(Format.text(Simplify.run(.multiply([exact(rate), .symbol(ask[2])])))) for \(ask[2]) of them."), Step("Add what's paid once", "", [MathLine(.symbol(ask[1]), rule)])])
    }

    // MARK: Amounts that change, and packs

    /// "Sam has n sweets. He eats 3 of them. Write an expression for the number of sweets he has left."
    private static func changing(_ lines: [String]) -> Problem? {
        guard (3...4).contains(lines.count), let first = whole("((?-i:[A-Z][a-z]+)) has ([b-z]) ([a-z]+)", lines[0]) else { return nil }
        let who = "(?:he|she|they|\(first[1]))", x = Expr.symbol(first[2])
        var total: Expr = x, said: [String] = []
        for line in lines.dropFirst().dropLast() {
            guard let parts = whole("(?:then )?\(who) (?:then )?(?:(eats|loses|sells|uses|spends|gives away|gives)|(buys|finds|gets|wins|is given|collects|picks)) (\\S+)(?: (more|of them|of the \(first[3])|\(first[3])|more \(first[3])|of \\S+ \(first[3])))?( (?:away|to (?:his|her|a) [a-z]+|to [A-Z][a-z]+))?", line), let by = count(parts[3]) ?? nil,
                  parts[1].isEmpty || !parts[4].contains("more") else { return nil }
            total = .add([total, exact(parts[1].isEmpty ? by : by.negated)])
            said.append(line)
        }
        guard whole("\(write) (?:down )?an expression(?:,? in terms of \(first[2]),?)? for (?:the (?:total )?number of \(first[3])|how many \(first[3])) (?:that )?\(who) (?:now )?has(?: left| now)?(?:,? in terms of \(first[2]))?", lines[lines.count - 1]) != nil else { return nil }
        let tidy = Simplify.run(total)
        return told("the expression", [MathLine(tidy)], [Step("Start with \(first[2])", said.joined(separator: ". ") + ".", [MathLine(tidy)])])
    }

    /// "A box contains 12 eggs. Write an expression for the number of eggs in b boxes."
    private static func packs(_ lines: [String]) -> Problem? {
        guard lines.count == 2, let first = whole("(?:there are (\\d+) ([a-z]+) in (?:a|each|every|one) ([a-z]+)|(?:a|each|every|one) ([a-z]+) (?:contains|holds|has) (\\d+) ([a-z]+))", lines[0]), let each = Rational.parse(first[1] + first[5]) else { return nil }
        let thing = first[2] + first[6], pack = first[3] + first[4]
        guard let ask = whole("\(write) (?:down )?an expression(?:,? in terms of [a-z],?)? for the (?:total )?number of \(thing) (?:there are )?in ([b-z]) ([a-z]+)", lines[1]), single(ask[2]) == single(pack) else { return nil }
        let total = Expr.multiply([exact(each), .symbol(ask[1])])
        return told("the expression", [MathLine(Simplify.run(total))], [Step("Multiply by how many", "Each \(single(pack)) has \(first[1] + first[5]), so \(ask[1]) of them have \(ask[1]) times as many.", [MathLine(Simplify.run(total))])])
    }
}
