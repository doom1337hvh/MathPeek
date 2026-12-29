import Foundation

/// The rest of the statistics that's done by a formula: a table of probabilities and its mean and variance, E(aX + b) and Var(aX + b),
/// means and variances from Σx and Σx², coded data, standardised scores, and P(A ∪ B) with its relations.
/// Each takes the question's amounts out one by one, and answers only if none is left.
enum ChanceTables {
    static func problem(_ question: StatsText, _ input: String) -> Problem? {
        opposite(question, input) ?? table(question, input) ?? moments(question, input) ?? events(question, input) ?? spreads(question, input) ?? sums(question, input) ?? coded(question, input) ?? score(question, input)
    }

    private static let N = #"((?<![\d.])-?\d+(?:\.\d+)?(?:/\d+)?)(?!\d|\.\d|/| ?%)"#
    private static func n(_ value: Expr) -> Expr { Paper.shown(value) }
    /// Decimals where the question has them; 3/4 stays 3/4.
    private static func told(_ name: String, _ value: Expr, _ question: StatsText, _ steps: [Step], _ input: String, symbol: String? = nil) -> Problem? {
        Paper.told(name, value, unit: nil, decimals: question.has(#"\d\.\d"#) || !question.has(#"\d/\d"#), name: symbol, steps, text: input)
    }

    // MARK: One probability from its opposite

    /// "P(X ≤ 3) = 0.6496. Find P(X > 3)."
    private static func opposite(_ question: StatsText, _ input: String) -> Problem? {
        guard question.count(#"\bP ?\("#) == 2, !question.has("~") else { return nil }
        var text = question
        guard let given = text.takeCased(#"\bP ?\( ?([A-Z]) ?([<>≤≥=]) ?(-?\d+(?:\.\d+)?) ?\) ?= ?(\d+(?:\.\d+)?(?:/\d+)?)(?!\d|\.\d|/)"#), var ask = text.ask(), text.isEmptyStory,
              let wanted = ask.takeCased(#"\bP ?\( ?([A-Z]) ?([<>≤≥≠]) ?(-?\d+(?:\.\d+)?) ?\)"#), ask.isEmptyStory, wanted[1] == given[1], wanted[3] == given[3],
              ["≤": ">", "<": "≥", ">": "≤", "≥": "<", "=": "≠"][given[2]] == wanted[2], let p = PaperText.value(given[4]), (0...1).contains(Paper.size(p)) else { return nil }
        let value = Paper.worked(.one - p), name = "P(\(wanted[1]) \(wanted[2]) \(wanted[3].replacingOccurrences(of: "-", with: "−")))"
        return told(name, value, question, [Step("Take it from 1", "It's everything the other one leaves out.", [MathLine(.symbol(name), .add([.one, .multiply([.minusOne, n(p)])]), n(value))])], input)
    }

    // MARK: A table of probabilities

    private static func table(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"P ?\( ?X ?= ?x ?\)|P ?\( ?X ?= ?\d"#), !question.has(#"~|\bgiven that X\b|\|"#) else { return nil }
        var text = question
        /// Each value, with its probability as an expression in k, p or the like.
        var rows: [(x: Expr, p: Expr)] = []
        let list = #"((?:-?\d+(?:\.\d+)?(?:/\d+)?(?: ?, ?| and |,? and | ))+-?\d+(?:\.\d+)?(?:/\d+)?)(?!\d|\.\d)"#
        func numbers(_ list: String) -> [Expr] {
            guard let regex = Patterns.expression(pattern: #"-?\d+(?:\.\d+)?(?:/\d+)?"#) else { return [] }
            return regex.matches(in: list, range: NSRange(list.startIndex..., in: list)).compactMap { Range($0.range, in: list).flatMap { PaperText.value(String(list[$0])) } }
        }
        let item = #"-?(?:\d+(?:\.\d+)?)?(?:/\d+)?[a-z]?\d*(?:\^2)?(?: ?[-+] ?(?:\d+(?:\.\d+)?)?[a-z]?)?(?:/\d+)?"#
        if let m = text.takeCased(#"\bP ?\( ?X ?= ?x ?\) ?= ?([^=,;:]{1,40}?),?(?: (?:for|where|when))? \(?x ?(?:=|∈) ?\{? ?\#(list)\}?\)?"#) {
            // P(X = x) = k(5 − x) for x = 1, 2, 3, 4
            guard let rule = Parser.expression(m[1]), rule.contains("x"), rule.symbols.count <= 2 else { return nil }
            rows = numbers(m[2]).map { ($0, Simplify.run(rule.substituting("x", with: $0))) }
        } else if let xs = text.takeCased(#"(?<![=(] ?)\bx ?:? ?\#(list)(?=[ .,;]*(?:and )?(?:P ?\(|p ?:))"#), let ps = text.takeCased(#"\bP ?\( ?X ?= ?x ?\) ?:? ?((?:\#(item)(?: ?, ?| and |,? and | )){1,9}\#(item))(?![\w(])"#) {
            // A table, a row at a time.
            let parts = ps[1].replacingOccurrences(of: " and ", with: ",").components(separatedBy: ps[1].contains(",") ? "," : " ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let values = numbers(xs[1]), chances = parts.compactMap { Parser.expression($0) }
            guard values.count == chances.count, chances.count == parts.count else { return nil }
            rows = Array(zip(values, chances)).map { ($0.0, $0.1) }
        } else {
            // P(X = 1) = 0.2, P(X = 2) = a …
            while let m = text.takeCased(#"\bP ?\( ?X ?= ?(-?\d+(?:\.\d+)?) ?\) ?= ?(-?(?:\d+(?:\.\d+)?(?:/\d+)?)?[a-z]?(?![\w.]\d|/))"#) {
                guard let x = PaperText.value(m[1]), let p = Parser.expression(m[2]), !m[2].isEmpty else { return nil }
                rows.append((x, p))
            }
        }
        guard (2...12).contains(rows.count), Set(rows.map(\.x)).count == rows.count, let ask0 = text.ask() else { return nil }
        var ask = ask0
        let letters = rows.reduce(into: Set<String>()) { $0.formUnion($1.p.symbols) }
        guard letters.count <= 1, text.isEmptyStory || !text.paper.hasNumbersLeft && !text.isLeft(#"[=<>≤≥]|\bP\b|\bE ?\(|\bVar\b"#) else { return nil }
        var steps: [Step] = []
        // The letter in it: they all add up to 1.
        if let letter = letters.first {
            let total = Simplify.run(.add(rows.map(\.p)))
            guard let k = linear(total, letter) else { return nil }
            steps.append(Step("Make the probabilities add up to 1", "Write each one with \(letter) in it, add them all, and put that equal to 1.", [MathLine(.add(rows.map { n($0.p) }), .one), MathLine(total, .one), MathLine(.symbol(letter), n(k))]))
            rows = rows.map { ($0.x, Paper.worked($0.p.substituting(letter, with: k))) }
            if ask.takeCased(#"\b(?:the )?(?:value of )?(?:the constant )?\#(letter)\b"#) != nil {
                guard ask.isEmptyStory, rows.allSatisfy({ (0...1).contains(Paper.size($0.p)) }) else { return nil }
                return told(letter, k, question, steps, input, symbol: letter)
            }
        }
        // (A chance that's more than 1, or a table that doesn't add up, was misread.)
        guard rows.allSatisfy({ (0...1).contains(Paper.size($0.p)) }), abs(rows.reduce(0) { $0 + Paper.size($1.p) } - 1) < 1e-9 else { return nil }
        let mean = Paper.worked(.add(rows.map { $0.x * $0.p })), square = Paper.worked(.add(rows.map { $0.x * $0.x * $0.p })), variance = Paper.worked(square - mean * mean)
        let meanStep = Step("Find E(X)", "Multiply each value by its probability, then add them all up.", [MathLine(.symbol("E(X)"), .add(rows.map { .multiply([n($0.x), n($0.p)]) }), n(mean))])
        let squareStep = Step("Find E(X²)", "Do the same with each value squared. The probabilities stay as they are.", [MathLine(.symbol("E(X²)"), .add(rows.map { .multiply([.power(n($0.x), .two), n($0.p)]) }), n(square))])
        let varianceStep = Step("Use Var(X) = E(X²) − (E(X))²", "The mean of the squares, minus the square of the mean.", [MathLine(.symbol("Var(X)"), .add([n(square), .multiply([.minusOne, .power(n(mean), .two)])]), n(variance))])
        func line(_ name: String, _ value: Expr) -> MathLine { MathLine(.symbol(name), Paper.answer(value, decimals: question.has(#"\d\.\d"#) || !question.has(#"\d/\d"#)).value) }
        // P(X > 2), from the table.
        if let m = ask.takeCased(#"\bP ?\(([^()|]+)\)"#) {
            guard ask.isEmptyStory, let event = Chances.Event(m[1], of: "X") else { return nil }
            func number(_ end: Chances.Event.End?) -> Double?? { switch end { case nil: .some(nil); case .number(let value)?: .some(Paper.size(value)); default: nil } }
            guard let low = number(event.low), let high = number(event.high) else { return nil }
            let chosen = rows.filter { row in
                let x = Paper.size(row.x)
                if let low, event.includesLow ? x < low - 1e-9 : x <= low + 1e-9 { return false }
                if let high, event.includesHigh ? x > high + 1e-9 : x >= high - 1e-9 { return false }
                return true
            }
            let value = Paper.worked(chosen.isEmpty ? .zero : .add(chosen.map(\.p)))
            steps.append(Step("Add the ones it includes", chosen.isEmpty ? "None of the values is in it." : "X = \(chosen.map { Paper.text($0.x) }.joined(separator: ", ")).", [MathLine(.symbol("P(\(event.name))"), .add(chosen.isEmpty ? [.zero] : chosen.map { n($0.p) }), n(value))]))
            return told("P(\(event.name))", value, question, steps, input)
        }
        // E(3X + 1) and Var(3X + 1).
        if ask.isLeft(#"\b(?:E|Var) ?\( ?(?:[-\d]|X ?[-+])"#), let m = ask.takeCased(#"\b(E|Var) ?\( ?(-?\d*(?:\.\d+)?) ?X ?([-+] ?\d+(?:\.\d+)?)? ?\)"#) {
            guard ask.isEmptyStory, let a = PaperText.value(m[2].isEmpty ? "1" : (m[2] == "-" ? "-1" : m[2])), let b = PaperText.value(m[3].isEmpty ? "0" : m[3].replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "+", with: "")) else { return nil }
            steps.append(meanStep)
            if m[1] == "Var" { steps += [squareStep, varianceStep] }
            return changed(m[1] == "Var", a, b, m[1] == "Var" ? variance : mean, question, steps, input)
        }
        var answers: [MathLine] = [], names: [String] = []
        if ask.take(#"\bE ?\( ?X\^2 ?\)"#) != nil { steps.append(squareStep); answers.append(line("E(X²)", square)); names.append("E(X²)") }
        if ask.take(#"\bE ?\( ?X ?\)|\b(?:the )?(?:mean|expected value|expectation)(?: of X)?\b|\bμ"#) != nil { steps.append(meanStep); answers.append(line("E(X)", mean)); names.append("E(X)") }
        let wantsDeviation = ask.take(#"\b(?:the )?standard deviation(?: of X)?\b"#) != nil
        if ask.take(#"\bVar ?\( ?X ?\)|\b(?:the )?variance(?: of X)?\b|σ\^2"#) != nil || wantsDeviation {
            if !names.contains("E(X)") { steps.append(meanStep) }
            if !names.contains("E(X²)") { steps.append(squareStep) }
            steps.append(varianceStep)
            if wantsDeviation {
                let sd = Paper.worked(variance.squareRoot())
                steps.append(Step("Take the square root", "The standard deviation is the square root of the variance.", [MathLine(.power(n(variance), .half), Engine.presentNumber(sd, decimals: true).0, relation: sd.number == nil ? "≈" : "=")]))
                answers.append(line("σ", sd)); names.append("standard deviation")
            } else { answers.append(line("Var(X)", variance)); names.append("Var(X)") }
        }
        guard !answers.isEmpty, ask.isEmptyStory else { return nil }
        if answers.count == 1 { answers[0].parts.removeFirst() }
        return Paper.told(names.joined(separator: " and "), answers, steps, text: input)
    }

    /// The letter in c + dk = 1.
    private static func linear(_ total: Expr, _ letter: String) -> Expr? {
        let at0 = Paper.worked(total.substituting(letter, with: .zero)), at1 = Paper.worked(total.substituting(letter, with: .one)), at2 = Paper.worked(total.substituting(letter, with: .two))
        let slope = Paper.worked(at1 - at0)
        guard slope.number != nil, Paper.size(slope) != 0, abs(Paper.size(at2) - Paper.size(at1) - Paper.size(slope)) < 1e-9 else { return nil }
        return Paper.worked((.one - at0) / slope)
    }

    // MARK: E(aX + b)

    private static func changed(_ isVariance: Bool, _ a: Expr, _ b: Expr, _ of: Expr, _ question: StatsText, _ lead: [Step], _ input: String) -> Problem? {
        let inside = (a == .one ? "X" : (a == .minusOne ? "−X" : Paper.text(a) + "X")) + (b == .zero ? "" : (Paper.size(b) < 0 ? " − " + Paper.text(Paper.worked(-b)) : " + " + Paper.text(b)))
        let value = isVariance ? Paper.worked(a * a * of) : Paper.worked(a * of + b)
        let step = isVariance
            ? Step("Use Var(aX + b) = a²Var(X)", "Adding a number moves every value the same, so the spread doesn't change. Multiplying is squared.", [MathLine(.symbol("Var(\(inside))"), .multiply([.power(n(a), .two), n(of)]), n(value))])
            : Step("Use E(aX + b) = aE(X) + b", "Do to the mean just what's done to X.", [MathLine(.symbol("E(\(inside))"), .add([.multiply([n(a), n(of)]), n(b)]), n(value))])
        return told((isVariance ? "Var(" : "E(") + inside + ")", value, question, lead + [step], input)
    }

    private static func moments(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:E|Var) ?\("#), !question.has(#"~|\bP ?\("#) else { return nil }
        var text = question
        var mean: Expr?, square: Expr?, variance: Expr?
        if let m = text.takeCased(#"\bE ?\( ?X\^2 ?\) ?= ?\#(N)"#) { square = PaperText.value(m[1]) }
        if let m = text.takeCased(#"\bE ?\( ?X ?\) ?= ?\#(N)"#) { mean = PaperText.value(m[1]) }
        if let m = text.takeCased(#"\bVar ?\( ?X ?\) ?= ?\#(N)"#) { variance = PaperText.value(m[1]) }
        guard var ask = text.ask(), text.isEmptyStory, [mean, square, variance].contains(where: { $0 != nil }) else { return nil }
        if ask.take(#"\b(?:the )?standard deviation(?: of (?-i:X))?\b"#) != nil {
            guard ask.isEmptyStory else { return nil }
            var steps: [Step] = []
            if variance == nil, let mean, let square {
                variance = Paper.worked(square - mean * mean)
                steps = [Step("Use Var(X) = E(X²) − (E(X))²", "The mean of the squares, minus the square of the mean.", [MathLine(.symbol("Var(X)"), .add([n(square), .multiply([.minusOne, .power(n(mean), .two)])]), n(variance!))])]
            } else if mean != nil || square != nil { return nil }
            guard let variance, Paper.size(variance) >= 0 else { return nil }
            let sd = Paper.worked(variance.squareRoot())
            steps.append(Step("Take the square root", "The standard deviation is the square root of the variance.", [MathLine(.symbol("σ"), .power(n(variance), .half), Paper.answer(sd, decimals: true).value)]))
            return told("standard deviation", sd, question, steps, input)
        }
        guard let m = ask.takeCased(#"\b(E|Var) ?\( ?(-?\d*(?:\.\d+)?) ?X(\^2)? ?([-+] ?\d+(?:\.\d+)?)? ?\)|\b(E|Var) ?\( ?(\d+(?:\.\d+)?) ?([-+]) ?(\d*(?:\.\d+)?) ?X ?\)"#), ask.isEmptyStory else { return nil }
        // 3 − 2X is −2X + 3.
        let isTurned = !m[5].isEmpty, kind = isTurned ? m[5] : m[1]
        let aText = isTurned ? (m[7] == "-" ? "-" : "") + (m[8].isEmpty ? "1" : m[8]) : (m[2].isEmpty ? "1" : (m[2] == "-" ? "-1" : m[2]))
        let bText = isTurned ? m[6] : (m[4].isEmpty ? "0" : m[4].replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "+", with: ""))
        guard let a = PaperText.value(aText), let b = PaperText.value(bText) else { return nil }
        var steps: [Step] = []
        let isPlain = a == .one && b == .zero
        if !m[3].isEmpty {
            // E(X²) from the mean and the variance.
            guard kind == "E", isPlain, square == nil, let mean, let variance else { return nil }
            let value = Paper.worked(variance + mean * mean)
            return told("E(X²)", value, question, [Step("Turn Var(X) = E(X²) − (E(X))² round", "Add (E(X))² to both sides: E(X²) = Var(X) + (E(X))².", [MathLine(.symbol("E(X²)"), .add([n(variance), .power(n(mean), .two)]), n(value))])], input)
        }
        if kind == "E" {
            guard let mean, square == nil, variance == nil || question.count(#"\bfind\b|\bwork out\b|\bcalculate\b"#) == 1, !isPlain else { return nil }
            return changed(false, a, b, mean, question, [], input)
        }
        if variance == nil, let mean, let square {
            let value = Paper.worked(square - mean * mean)
            guard Paper.size(value) >= 0 else { return nil }
            variance = value
            steps = [Step("Use Var(X) = E(X²) − (E(X))²", "The mean of the squares, minus the square of the mean.", [MathLine(.symbol("Var(X)"), .add([n(square), .multiply([.minusOne, .power(n(mean), .two)])]), n(value))])]
            if isPlain { return told("Var(X)", value, question, steps, input) }
        }
        guard let variance, !isPlain else { return nil }
        return changed(true, a, b, variance, question, steps, input)
    }

    // MARK: Two events

    /// "Determine whether A and B are independent": P(A)P(B) beside P(A ∩ B).
    private static func independence(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:whether|if|are|test|show|explain)\b[^.]*\bindependent\b"#), !question.has(#"~|\bmutually\b|\bgiven that\b[^.]*\bindependent\b"#) else { return nil }
        var text = question
        text.dropForms()
        guard let m = text.takeCased(#"(?i:(?:\b(?:state|determine|explain|decide|show|test|find out|say|with a reason|giving a reason|giving a reason for your answer|hence|justify|and|,|by calculation)\b,? ?)*\b(?:whether(?: or not)?|if|are)(?: the)?(?: two)?(?: events)?) ([A-Z]) and ([A-Z])(?: are)?(?: \(?statistically\)?)? independent(?: events)?(?: or not)?(?:,? (?:giving a reason|with a reason|justifying your answer|giving a reason for your answer))?"#), m[1] != m[2] else { return nil }
        let A = m[1], B = m[2]
        text.drop(#"\b(?:justify|explain|give a reason for) your answer\b|\b(?:give|show) (?:a reason|reasons|your working|your reasoning)\b"#)
        var facts: [String: Expr] = [:]
        while let f = text.takeCased(#"\bP ?\( ?([A-Z] ?(?:[∩∪|] ?[A-Z] ?)?)\) ?= ?\#(N)"#) {
            guard let value = PaperText.value(f[2]), (0...1).contains(Paper.size(value)), facts[f[1].filter { $0 != " " }] == nil else { return nil }
            facts[f[1].filter { $0 != " " }] = value
        }
        text.drop(#"\bevents?\b|\btwo\b|\b(?-i:\#(A)) and (?-i:\#(B))\b"#)
        guard text.isEmptyStory, let a = facts.removeValue(forKey: A), facts.count <= 2, facts.count >= 1 else { return nil }
        let b = facts.removeValue(forKey: B)
        guard facts.count == 1, let fact = facts.first else { return nil }
        func verdict(_ same: Bool, _ steps: [Step]) -> Problem? {
            Paper.told("independence", [MathLine(.symbol(same ? "\(A) and \(B) are independent" : "\(A) and \(B) aren't independent"))], steps, text: input)
        }
        if [A + "|" + B, B + "|" + A].contains(fact.key) {
            // Knowing one happened changes nothing.
            guard let alone = fact.key.hasPrefix(A) ? a : b else { return nil }
            let X = String(fact.key.first!), Y = String(fact.key.last!), same = abs(Paper.size(alone) - Paper.size(fact.value)) < 1e-9
            return verdict(same, [Step("Compare P(\(X) | \(Y)) with P(\(X))", same ? "They're the same, so \(Y) happening makes no difference to \(X)." : "They're different, so \(Y) happening changes the chance of \(X).", [MathLine(.symbol("P(\(X) | \(Y))"), n(fact.value)), MathLine(.symbol("P(\(X))"), n(alone))])])
        }
        guard let b else { return nil }
        var both = fact.value, steps: [Step] = []
        if [A + "∪" + B, B + "∪" + A].contains(fact.key) {
            both = Paper.worked(a + b - fact.value)
            guard Paper.size(both) >= -1e-9 else { return nil }
            steps.append(Step("Find P(\(A) ∩ \(B))", "P(\(A) ∪ \(B)) = P(\(A)) + P(\(B)) − P(\(A) ∩ \(B)), turned round.", [MathLine(.symbol("P(\(A) ∩ \(B))"), .add([n(a), n(b), .multiply([.minusOne, n(fact.value)])]), n(both))]))
        } else { guard [A + "∩" + B, B + "∩" + A].contains(fact.key) else { return nil } }
        guard Paper.size(both) <= min(Paper.size(a), Paper.size(b)) + 1e-9 else { return nil }
        let product = Paper.worked(a * b), same = abs(Paper.size(product) - Paper.size(both)) < 1e-9
        steps.append(Step("Multiply P(\(A)) and P(\(B))", "If they're independent, that comes to P(\(A) ∩ \(B)).", [MathLine(.symbol("P(\(A)) × P(\(B))"), .multiply([n(a), n(b)]), n(product))]))
        steps.append(Step("Compare it with P(\(A) ∩ \(B))", same ? "They're the same, so the events are independent." : "They're different, so the events aren't independent.", [MathLine(n(product), n(both), relation: same ? "=" : "≠")]))
        return verdict(same, steps)
    }

    private static func events(_ question: StatsText, _ input: String) -> Problem? {
        if let found = independence(question, input) { return found }
        guard question.has(#"\bP ?\( ?[A-Z]'? ?(?:[∩∪|] ?[A-Z]'? ?)?\)"#), !question.has(#"~|\bP ?\( ?[A-Z] ?[=<>≤≥]"#) else { return nil }
        var text = question
        let inside = #"\bP ?\( ?(\(?[A-Z] ?(?:[∩∪|] ?[A-Z]'? ?\)?)?'?|[A-Z]' ?(?:[∩∪|] ?[A-Z]'? ?)?) ?\)"#
        func tidy(_ name: String) -> String { name.replacingOccurrences(of: " ", with: "") }
        var facts: [String: Expr] = [:]
        while let m = text.takeCased(inside + #" ?= ?\#(N)"#) {
            guard let value = PaperText.value(m[2]), (0...1).contains(Paper.size(value)), facts[tidy(m[1])] == nil else { return nil }
            facts[tidy(m[1])] = value
        }
        let letters = Set(text.text.replacingOccurrences(of: #"\bP(?= ?\()"#, with: "", options: .regularExpression).matches(#"(?<=[(∩∪| ])[A-Z](?=[' )∩∪|])"#))
        let independent = text.take(#"\b(?:(?:events? )?(?-i:[A-Z]) and (?-i:[A-Z])|(?:the )?(?:two )?events|they)(?: (?:are|is))? (?:statistically )?independent(?: events)?\b"#) != nil
        let exclusive = text.take(#"\b(?:(?:events? )?(?-i:[A-Z]) and (?-i:[A-Z])|(?:the )?(?:two )?events|they)(?: (?:are|is))? mutually exclusive(?: events)?\b"#) != nil
        guard !(independent && exclusive), !question.has(#"\bnot (?:independent|mutually)|\bwhether\b|\bare .{3,30}(?:independent|exclusive)\?"#) else { return nil }
        text.drop(#"\b(?:the )?(?:two )?events? (?-i:[A-Z]) and (?-i:[A-Z])(?: are such that)?|(?-i:\b[A-Z]) and (?-i:[A-Z]) are (?:two )?events(?: such that)?"#)
        guard var ask = text.ask() ?? (question.has(#"[?=] ?$"#) ? StatsText.piece(text.rest) : nil), let m = ask.takeCased(inside), !facts.isEmpty else { return nil }
        ask.drop(#"[?=]"#)
        guard ask.isEmptyStory, text.isEmptyStory || text.rest == ask.rest || !text.paper.hasNumbersLeft && !text.isLeft(#"\bP ?\(|[=<>|∩∪]|\bindependent|\bexclusive"#) else { return nil }
        let wanted = tidy(m[1])
        // One event alone.
        let named = letters.sorted()
        guard (1...2).contains(named.count), let A = named.first else { return nil }
        let B = named.count == 2 ? named[1] : "?"
        var a: Expr?, b: Expr?, both: Expr?, steps: [Step] = []
        let AB = "P(\(A) ∩ \(B))"
        func take(_ name: String) -> Expr? { facts.removeValue(forKey: name) }
        func one(_ value: Expr) -> Expr { Paper.worked(.one - value) }
        func minus(_ x: Expr, _ y: Expr) -> Expr { .add([x, .multiply([.minusOne, y])]) }
        a = take(A); b = take(B)
        if a == nil, let other = take(A + "'") { a = one(other); steps.append(Step("Take P(\(A)′) from 1", "\(A) either happens or it doesn't.", [MathLine(.symbol("P(\(A))"), minus(.one, n(other)), n(a!))])) }
        if b == nil, let other = take(B + "'") { b = one(other); steps.append(Step("Take P(\(B)′) from 1", "\(B) either happens or it doesn't.", [MathLine(.symbol("P(\(B))"), minus(.one, n(other)), n(b!))])) }
        both = take("\(A)∩\(B)") ?? take("\(B)∩\(A)")
        if exclusive { guard both == nil else { return nil }; both = .zero; steps.append(Step("Mutually exclusive events can't happen together", "", [MathLine(.symbol(AB), .zero)]).hinted("Think what mutually exclusive means", "What does it tell you about \(AB)?")) }
        var union = take("\(A)∪\(B)") ?? take("\(B)∪\(A)")
        if union == nil, let neither = take("\(A)'∩\(B)'") ?? take("(\(A)∪\(B))'") { union = one(neither); steps.append(Step("Take what's outside both from 1", "Everything else is in \(A) ∪ \(B).", [MathLine(.symbol("P(\(A) ∪ \(B))"), minus(.one, n(neither)), n(union!))])) }
        var givenB = take("\(A)|\(B)"), givenA = take("\(B)|\(A)")
        let onlyA = take("\(A)∩\(B)'"), onlyB = take("\(A)'∩\(B)") ?? take("\(B)∩\(A)'")
        // (Anything else said isn't understood.)
        guard facts.isEmpty else { return nil }
        // Work outwards until nothing new comes.
        for _ in 0..<5 {
            // Everything in the union but what's in the one alone is the other.
            if a == nil, let union, let onlyB { a = Paper.worked(union - onlyB); steps.append(Step("Take what's in \(B) alone off the union", "That leaves all of \(A).", [MathLine(.symbol("P(\(A))"), minus(n(union), n(onlyB)), n(a!))])) }
            if b == nil, let union, let onlyA { b = Paper.worked(union - onlyA); steps.append(Step("Take what's in \(A) alone off the union", "That leaves all of \(B).", [MathLine(.symbol("P(\(B))"), minus(n(union), n(onlyA)), n(b!))])) }
            if both == nil {
                if independent, let a, let b { both = Paper.worked(a * b); steps.append(Step("Multiply P(\(A)) and P(\(B))", "They're independent, so \(AB) is one times the other.", [MathLine(.symbol(AB), .multiply([n(a), n(b)]), n(both!))])) }
                else if let a, let b, let union { both = Paper.worked(a + b - union); steps.append(Step("Use P(\(A) ∪ \(B)) = P(\(A)) + P(\(B)) − \(AB)", "Turn it round for \(AB): add the two, then take the union away.", [MathLine(.symbol(AB), .add([n(a), n(b), .multiply([.minusOne, n(union)])]), n(both!))])) }
                else if let given = givenB, let b { both = Paper.worked(given * b); steps.append(Step("Use P(\(A) | \(B)) = \(AB) ÷ P(\(B))", "Multiply both sides by P(\(B)) to get \(AB).", [MathLine(.symbol(AB), .multiply([n(given), n(b)]), n(both!))])) }
                else if let given = givenA, let a { both = Paper.worked(given * a); steps.append(Step("Use P(\(B) | \(A)) = \(AB) ÷ P(\(A))", "Multiply both sides by P(\(A)) to get \(AB).", [MathLine(.symbol(AB), .multiply([n(given), n(a)]), n(both!))])) }
                else if let a, let onlyA { both = Paper.worked(a - onlyA); steps.append(Step("Take off what's in \(A) alone", "The rest of \(A) is in \(B) as well.", [MathLine(.symbol(AB), minus(n(a), n(onlyA)), n(both!))])) }
                else if let b, let onlyB { both = Paper.worked(b - onlyB); steps.append(Step("Take off what's in \(B) alone", "The rest of \(B) is in \(A) as well.", [MathLine(.symbol(AB), minus(n(b), n(onlyB)), n(both!))])) }
            }
            func missing(_ X: String, _ other: Expr?, _ only: Expr?, _ given: Expr?) -> Expr? {
                guard let both else {
                    // Independent: u = a + b − ab.
                    if independent, let other, let union, Paper.size(other) < 1 {
                        let value = Paper.worked((union - other) / (.one - other))
                        steps.append(Step("Use P(\(A) ∪ \(B)) = P(\(A)) + P(\(B)) − P(\(A))P(\(B))", "They're independent, so \(AB) is P(\(A))P(\(B)). Put in what you know, then solve.", [MathLine(n(union), .add([n(other), .multiply([n(one(other)), .symbol("P(\(X))")])])), MathLine(.symbol("P(\(X))"), n(value))]))
                        return value
                    }
                    return nil
                }
                if let only { let value = Paper.worked(both + only); steps.append(Step("Add the two parts of \(X)", "Part of it is in the other one too, and part of it isn't.", [MathLine(.symbol("P(\(X))"), .add([n(both), n(only)]), n(value))])); return value }
                if let union, let other { let value = Paper.worked(union + both - other); steps.append(Step("Use P(\(A) ∪ \(B)) = P(\(A)) + P(\(B)) − \(AB)", "Turn it round for P(\(X)).", [MathLine(.symbol("P(\(X))"), .add([n(union), n(both), .multiply([.minusOne, n(other)])]), n(value))])); return value }
                if let given, Paper.size(given) > 0 { let value = Paper.worked(both / given); steps.append(Step("A conditional probability divides \(AB) by P(\(X))", "So divide by it to get P(\(X)).", [MathLine(.symbol("P(\(X))"), .multiply([n(both), .power(n(given), .minusOne)]), n(value))])); return value }
                if independent, let other, Paper.size(other) > 0 { let value = Paper.worked(both / other); steps.append(Step("Use \(AB) = P(\(A))P(\(B))", "They're independent. Divide by the chance you know.", [MathLine(.symbol("P(\(X))"), .multiply([n(both), .power(n(other), .minusOne)]), n(value))])); return value }
                return nil
            }
            if a == nil { a = missing(A, b, onlyA, givenA) }
            if b == nil { b = missing(B, a, onlyB, givenB) }
        }
        _ = (givenA, givenB); givenA = nil; givenB = nil
        func result(_ name: String, _ line: Expr, _ value: Expr, _ title: String, _ why: String = "") -> Problem? {
            let value = Paper.worked(value)
            guard (-1e-12...1 + 1e-12).contains(Paper.size(value)) else { return nil }
            return told(name, value, question, steps + [Step(title, why, [MathLine(.symbol(name), line, n(value))])], input)
        }
        for value in [a, b, both, union] { if let value, !(0...1).contains(Paper.size(value)) { return nil } }
        if let a, let both, Paper.size(both) > Paper.size(a) + 1e-9 { return nil }
        if let b, let both, Paper.size(both) > Paper.size(b) + 1e-9 { return nil }
        switch wanted {
        case A, B:
            guard !steps.isEmpty, let value = wanted == A ? a : b else { return nil }
            return told("P(\(wanted))", value, question, steps, input)
        case A + "'", B + "'":
            guard let value = wanted.hasPrefix(A) ? a : b else { return nil }
            return result("P(\(wanted.dropLast())′)", minus(.one, n(value)), .one - value, "Take it from 1", "\(wanted.dropLast())′ is everything that isn't \(wanted.dropLast()).")
        case "\(A)∩\(B)", "\(B)∩\(A)":
            guard let both, !steps.isEmpty else { return nil }
            return told(AB, both, question, steps, input)
        case "\(A)∪\(B)", "\(B)∪\(A)":
            guard let a, let b, let both else { return nil }
            return result("P(\(A) ∪ \(B))", exclusive ? .add([n(a), n(b)]) : .add([n(a), n(b), .multiply([.minusOne, n(both)])]), a + b - both, exclusive ? "Add them" : "Use P(\(A) ∪ \(B)) = P(\(A)) + P(\(B)) − \(AB)", exclusive ? "They have nothing in common, so nothing gets counted twice." : "Adding the two counts what's in both twice, so take it off once.")
        case "\(A)|\(B)":
            guard let b, let both, Paper.size(b) > 0 else { return nil }
            return result("P(\(A) | \(B))", .multiply([n(both), .power(n(b), .minusOne)]), both / b, "Use P(\(A) | \(B)) = \(AB) ÷ P(\(B))", "\(B) has happened, so it's out of \(B) now.")
        case "\(B)|\(A)":
            guard let a, let both, Paper.size(a) > 0 else { return nil }
            return result("P(\(B) | \(A))", .multiply([n(both), .power(n(a), .minusOne)]), both / a, "Use P(\(B) | \(A)) = \(AB) ÷ P(\(A))", "\(A) has happened, so it's out of \(A) now.")
        case "\(A)∩\(B)'", "\(B)'∩\(A)":
            guard let a, let both else { return nil }
            return result("P(\(A) ∩ \(B)′)", minus(n(a), n(both)), a - both, "Take the overlap off \(A)", "What's in \(A) but not in \(B) is all of \(A) without the part in both.")
        case "\(A)'∩\(B)", "\(B)∩\(A)'":
            guard let b, let both else { return nil }
            return result("P(\(A)′ ∩ \(B))", minus(n(b), n(both)), b - both, "Take the overlap off \(B)", "What's in \(B) but not in \(A) is all of \(B) without the part in both.")
        case "\(A)'∩\(B)'", "\(B)'∩\(A)'", "(\(A)∪\(B))'":
            guard let whole = union ?? { if let a, let b, let both { Paper.worked(a + b - both) } else { nil } }() else { return nil }
            if union == nil, let a, let b, let both { steps.append(Step("Use P(\(A) ∪ \(B)) = P(\(A)) + P(\(B)) − \(AB)", "Adding the two counts what's in both twice, so take it off once.", [MathLine(.symbol("P(\(A) ∪ \(B))"), .add([n(a), n(b), .multiply([.minusOne, n(both)])]), n(whole))])) }
            return result("P(\(A)′ ∩ \(B)′)", minus(.one, n(whole)), .one - whole, "Neither is what the union leaves")
        case "\(A)'∪\(B)'", "(\(A)∩\(B))'":
            guard let both else { return nil }
            return result("P(\(A)′ ∪ \(B)′)", minus(.one, n(both)), .one - both, "Everything but the overlap")
        case "\(A)'∪\(B)":
            guard let a, let both else { return nil }
            return result("P(\(A)′ ∪ \(B))", .add([.one, .multiply([.minusOne, n(a)]), n(both)]), .one - a + both, "Everything but \(A) alone")
        case "\(A)∪\(B)'":
            guard let b, let both else { return nil }
            return result("P(\(A) ∪ \(B)′)", .add([.one, .multiply([.minusOne, n(b)]), n(both)]), .one - b + both, "Everything but \(B) alone")
        case "\(A)|\(B)'":
            guard let a, let b, let both, Paper.size(b) < 1 else { return nil }
            return result("P(\(A) | \(B)′)", .multiply([n(Paper.worked(a - both)), .power(n(one(b)), .minusOne)]), (a - both) / (.one - b), "P(\(A) ∩ \(B)′) ÷ P(\(B)′)")
        case "\(B)|\(A)'":
            guard let a, let b, let both, Paper.size(a) < 1 else { return nil }
            return result("P(\(B) | \(A)′)", .multiply([n(Paper.worked(b - both)), .power(n(one(a)), .minusOne)]), (b - both) / (.one - a), "P(\(B) ∩ \(A)′) ÷ P(\(A)′)")
        case "\(A)'|\(B)":
            guard let b, let both, Paper.size(b) > 0 else { return nil }
            return result("P(\(A)′ | \(B))", .multiply([n(Paper.worked(b - both)), .power(n(b), .minusOne)]), (b - both) / b, "P(\(A)′ ∩ \(B)) ÷ P(\(B))")
        case "\(B)'|\(A)":
            guard let a, let both, Paper.size(a) > 0 else { return nil }
            return result("P(\(B)′ | \(A))", .multiply([n(Paper.worked(a - both)), .power(n(a), .minusOne)]), (a - both) / a, "P(\(A) ∩ \(B)′) ÷ P(\(A))")
        case "\(A)'|\(B)'", "\(B)'|\(A)'":
            guard let a, let b, let both else { return nil }
            let rest = wanted.hasPrefix(A) ? one(b) : one(a), X = wanted.hasPrefix(A) ? A : B, Y = wanted.hasPrefix(A) ? B : A, neither = Paper.worked(.one - a - b + both)
            guard Paper.size(rest) > 0, Paper.size(neither) >= 0 else { return nil }
            steps.append(Step("Find what's outside both", "P(\(A) ∪ \(B)) = P(\(A)) + P(\(B)) − \(AB), taken from 1.", [MathLine(.symbol("P(\(A)′ ∩ \(B)′)"), .add([.one, .multiply([.minusOne, .add([n(a), n(b), .multiply([.minusOne, n(both)])])])]), n(neither))]))
            return result("P(\(X)′ | \(Y)′)", .multiply([n(neither), .power(n(rest), .minusOne)]), neither / rest, "P(\(A)′ ∩ \(B)′) ÷ P(\(Y)′)")
        default: return nil
        }
    }

    // MARK: Σx and Σx²

    /// S_xx = Σx² − (Σx)²/n, and S_xy = Σxy − ΣxΣy/n.
    private static func spreads(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bS_?(?:xx|yy|xy)\b"#), !question.has(#"\b(?:regression|correlation|gradient|line|coded?|p?mcc)\b|\br ?="#) else { return nil }
        var text = question
        // The formula, where it's written out.
        text.drop(#"\bS_?(?:xx|yy|xy) ?= ?Σ ?\(?[xy]\^?2?y? ?\)? ?- ?[^.;,]*?n(?![a-z])(?:x\^2)?"#)
        var known: [String: Expr] = [:]
        for (name, pattern) in [("x2", #"Σ ?x ?\^ ?2"#), ("y2", #"Σ ?y ?\^ ?2"#), ("xy", #"Σ ?xy"#), ("x", #"Σ ?x(?! ?\^|y)"#), ("y", #"Σ ?y(?! ?\^)"#), ("n", #"\bn"#)] {
            if let m = text.takeCased(pattern + #" ?= ?\#(N)"#) { known[name] = PaperText.value(m[1]) }
        }
        guard var ask = text.ask(), text.isEmptyStory, let m = ask.takeCased(#"\bS_?(xx|yy|xy)\b"#), ask.isEmptyStory, let count = known["n"], let whole = count.number?.integer, whole > 1 else { return nil }
        let a = String(m[1].first!), b = String(m[1].last!)
        guard let products = known[a == b ? a + "2" : "xy"], let first = known[a], let second = known[b], known.count == (a == b ? 3 : 4) || known.count > 3 && question.count(#"\bS_?(?:xx|yy|xy)\b"#) >= 1 else { return nil }
        let value = Paper.worked(products - first * second / count)
        guard a != b || Paper.size(value) >= 0 else { return nil }
        let name = "S" + (a == "x" ? "ₓ" : "ᵧ") + (b == "x" ? "ₓ" : "ᵧ"), top: Expr = a == b ? .power(n(first), .two) : .multiply([n(first), n(second)])
        return told(name, value, question, [Step(a == b ? "Put the numbers in \(name) = Σ\(a)² − (Σ\(a))²∕n" : "Put the numbers in \(name) = Σxy − ΣxΣy∕n", a == b ? "Square the total, divide that by n, then take it away." : "Multiply the two totals, divide that by n, then take it away.", [MathLine(.symbol(name), .add([n(products), .multiply([.minusOne, top, .power(n(count), .minusOne)])]), n(value))])], input, symbol: name)
    }

    private static func sums(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"Σ ?\(?[xyft]"#), !question.has(#"Σ ?f|Σ ?xy|\by\b.*\bx\b|Σ ?\(|\bfrequency|[<>≤≥]|\bS_?xx\b|\bcombined\b|\bremoved\b|\badded\b|\bmore\b"#) else { return nil }
        var text = question
        var total: Expr?, squares: Expr?, count: Expr?, mean: Expr?
        if let m = text.takeCased(#"Σ ?[xyt] ?\^ ?2 ?(?:=|is) ?\#(N)"#) { squares = PaperText.value(m[1]) }
        if let m = text.takeCased(#"Σ ?[xyt](?! ?\^) ?(?:=|is) ?\#(N)"#) { total = PaperText.value(m[1]) }
        if let m = text.takeCased(#"\bn ?(?:=|is) ?\#(N)"#) ?? text.take(#"\b(?:a )?(?:random )?(?:sample|set) of (\d+)(?= [a-z])"#) ?? text.take(#"\b(\d+)(?= (?:[a-z]+ )?(?:values|observations|numbers|data|items|people|students|measurements|results|readings|pupils|children|boys|girls|men|women|days|times)\b)"#) { count = PaperText.value(m[1]) }
        if let m = text.takeCased(#"\b(?:xbar|ybar|(?:the )?mean) ?(?:=|is|of) ?\#(N)"#) { mean = PaperText.value(m[1]) }
        // (Formulas for it, written out, are what's about to be used.)
        text.drop(#"\b(?:variance|mean|standard deviation|σ\^2|σ|xbar|s\^2) ?= ?[^.;]*Σ[^.;]*(?=[.;])"#)
        guard var ask = text.ask(), let n0 = count, let n1 = n0.number?.integer, n1 > 1, !text.paper.hasNumbersLeft, !text.isLeft(#"[=Σ]"#) else { return nil }
        let isUnbiased = question.has(#"\bunbiased\b|\bs\^2\b|\bdivisor n - 1\b"#)
        ask.drop(#"\b(?:an |the )?(?:unbiased )?estimates? (?:of|for)\b|\b(?:of|for) (?:the |these |this )?(?:data|values|numbers|sample|population|x|set|observations|\w+ values)\b"#)
        if isUnbiased, question.has(#"\bunbiased\b"#), !question.has(#"\bvariance\b|\bmean\b"#) { return nil }
        let wantsMean = ask.take(#"\b(?:the )?mean\b(?: of x)?|\bxbar\b|\bμ"#) != nil, wantsVariance = ask.take(#"\b(?:the )?variance\b|σ\^2|\bs\^2"#) != nil, wantsDeviation = ask.take(#"\b(?:the )?standard deviation\b|σ|\bs\b"#) != nil
        guard ask.isEmptyStory, wantsMean || wantsVariance || wantsDeviation, !(wantsVariance && wantsDeviation && wantsMean && false) else { return nil }
        var steps: [Step] = [], answers: [MathLine] = [], names: [String] = []
        if mean == nil, let total {
            let value = Paper.worked(total / n0)
            mean = value
            steps.append(Step("Use mean = Σx ÷ n", "Share the total equally between the n values.", [MathLine(.symbol("x̄"), .multiply([n(total), .power(n(n0), .minusOne)]), n(value))]))
        } else if mean != nil, total != nil { return nil }
        guard let mean else { return nil }
        if wantsMean {
            guard total != nil else { return nil }
            answers.append(MathLine(.symbol("mean"), Paper.answer(mean, decimals: true).value)); names.append("mean")
        }
        if wantsVariance || wantsDeviation {
            guard let squares else { return nil }
            let plain = Paper.worked(squares / n0 - mean * mean)
            guard Paper.size(plain) >= 0 else { return nil }
            let variance: Expr
            if isUnbiased {
                variance = Paper.worked(plain * n0 / (n0 - .one))
                steps.append(Step("Find the sum of squares about the mean", "Sₓₓ = Σx² − nx̄².", [MathLine(.symbol("Sₓₓ"), .add([n(squares), .multiply([.minusOne, n(n0), .power(n(mean), .two)])]), n(Paper.worked(plain * n0)))]))
                steps.append(Step("Divide by n − 1", "That's what makes the estimate unbiased.", [MathLine(.symbol("s²"), .multiply([n(Paper.worked(plain * n0)), .power(n(Paper.worked(n0 - .one)), .minusOne)]), Paper.answer(variance, decimals: true).value)]))
            } else {
                variance = plain
                steps.append(Step("Use variance = Σx² ÷ n − mean²", "The mean of the squares, minus the square of the mean.", [MathLine(.symbol("σ²"), .add([.multiply([n(squares), .power(n(n0), .minusOne)]), .multiply([.minusOne, .power(n(mean), .two)])]), Paper.answer(variance, decimals: true).value)]))
            }
            if wantsVariance { answers.append(MathLine(.symbol("variance"), Paper.answer(variance, decimals: true).value)); names.append("variance") }
            if wantsDeviation {
                let sd = Paper.worked(variance.squareRoot())
                steps.append(Step("Take the square root", "The standard deviation is the square root of the variance.", [MathLine(.power(Paper.answer(variance, decimals: true).value, .half), Paper.answer(sd, decimals: true).value, relation: sd.number == nil ? "≈" : "=")]))
                answers.append(MathLine(.symbol("standard deviation"), Paper.answer(sd, decimals: true).value)); names.append("standard deviation")
            }
        } else if squares != nil, !wantsMean { return nil }
        if answers.count == 1 { answers[0].parts.removeFirst() }
        return Paper.told(names.joined(separator: " and "), answers, steps, text: input)
    }

    // MARK: Coded data

    /// y = (x − 50)/10 or y = 2x + 3: a mean goes through the whole of it, a spread only through the multiplying.
    private static func coded(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bcod(?:ed|ing)\b|\btransform\w*|\b[yzut] ?= ?"#), question.has(#"\bmean\b|\bdeviation\b|\bvariance\b"#), !question.has("~|Σ|\\bgradient\\b|\\bline\\b|\\bregression\\b") else { return nil }
        var text = question
        let D = #"\d+(?:\.\d+)?"#
        guard let m = text.takeCased(#"(?<![-+*/^)\d] )(?<![-+*/^)\w])([a-z]) ?= ?(?:\(? ?([a-z]) ?([-+]) ?(\#(D)) ?\)? ?/ ?(\#(D))|(-?\#(D)) ?([a-z])(?: ?([-+]) ?(\#(D)))?|([a-z]) ?([-+]) ?(\#(D))|(-?\#(D)) ?\( ?([a-z]) ?([-+]) ?(\#(D)) ?\)|([a-z]) ?/ ?(\#(D))(?: ?([-+]) ?(\#(D)))?)(?![\w(^]|\.\d| ?[-+/*])"#) else { return nil }
        let y = m[1]
        // y = ax + b.
        var a = Expr.one, b = Expr.zero, x = ""
        func signed(_ sign: String, _ size: String) -> Expr? { PaperText.value(size).map { sign == "-" ? Paper.worked(-$0) : $0 } }
        if !m[2].isEmpty {
            // (x − 50)/10 has its bracket: x − 50/10 is something else.
            guard m[0].contains("("), let shift = signed(m[3], m[4]), let over = PaperText.value(m[5]), Paper.size(over) != 0 else { return nil }
            x = m[2]; a = Paper.worked(.one / over); b = Paper.worked(shift / over)
        } else if !m[7].isEmpty {
            guard let times = PaperText.value(m[6]) else { return nil }
            x = m[7]; a = times
            if !m[8].isEmpty { guard let shift = signed(m[8], m[9]) else { return nil }; b = shift }
        } else if !m[10].isEmpty {
            guard let shift = signed(m[11], m[12]) else { return nil }
            x = m[10]; b = shift
        } else if !m[14].isEmpty {
            guard let times = PaperText.value(m[13]), let shift = signed(m[15], m[16]) else { return nil }
            x = m[14]; a = times; b = Paper.worked(times * shift)
        } else {
            guard let over = PaperText.value(m[18]), Paper.size(over) != 0 else { return nil }
            x = m[17]; a = Paper.worked(.one / over)
            if !m[19].isEmpty { guard let shift = signed(m[19], m[20]) else { return nil }; b = shift }
        }
        guard x != y, Paper.size(a) != 0 else { return nil }
        // What's known, of x or of y.
        var known: [String: (mean: Expr?, sd: Expr?, variance: Expr?)] = [:]
        let of = #"(?: of(?: the)?(?: coded| original)?(?: data| values?)?,? ?([a-z])?(?: values| data)?)?"#
        for _ in 0..<4 {
            guard let f = text.take(#"\b(?:(?:a|the|its) )?(mean|standard deviation|variance)\#(of) ?(?:is|are|=|of|,)? ?\#(N)"#) else { break }
            guard let value = PaperText.value(f[3]) else { return nil }
            // "The mean of x is 15 and the standard deviation is 4": of the same.
            let whose = f[2].isEmpty ? (f[0].contains("coded") ? y : known.keys.first) : f[2]
            guard let whose, whose == x || whose == y else { return nil }
            var one = known[whose] ?? (nil, nil, nil)
            switch f[1].lowercased() { case "mean": one.mean = value; case "variance": one.variance = value; default: one.sd = value }
            known[whose] = one
        }
        guard known.count == 1, let from = known.first, var ask = text.ask(), !text.paper.hasNumbersLeft, !text.isLeft(#"[=<>]"#) else { return nil }
        let target = from.key == x ? y : x
        guard ask.takeCased(#"\bof (?:the )?(?:coded |original |uncoded )?(?:data |values? )?(?:of )?\#(target)\b(?: values)?|\bof the (?:original|coded) (?:data|values?)\b"#) != nil else { return nil }
        let wantsMean = ask.take(#"\b(?:the )?mean\b"#) != nil, wantsDeviation = ask.take(#"\b(?:the )?standard deviation\b"#) != nil, wantsVariance = ask.take(#"\b(?:the )?variance\b"#) != nil
        guard ask.isEmptyStory, wantsMean || wantsDeviation || wantsVariance else { return nil }
        var steps: [Step] = [], answers: [MathLine] = [], names: [String] = []
        let isForwards = target == y, size = Paper.worked(Paper.size(a) < 0 ? -a : a)
        if wantsMean {
            guard let mean = from.value.mean else { return nil }
            let value = isForwards ? Paper.worked(a * mean + b) : Paper.worked((mean - b) / a)
            steps.append(Step(isForwards ? "Code the mean" : "Undo the coding for the mean", "The mean goes through all of it: the multiplying and the adding.", isForwards ? [MathLine(.symbol("mean of \(target)"), .add([.multiply([n(a), n(mean)]), n(b)]), n(value))]
                : [MathLine(n(mean), .add([.multiply([n(a), .symbol(x)]), n(b)])), MathLine(.symbol("mean of \(target)"), n(value))]))
            answers.append(MathLine(.symbol("mean"), n(value))); names.append("mean")
        }
        if wantsDeviation || wantsVariance {
            guard let sd = from.value.sd ?? from.value.variance.map({ Paper.worked($0.squareRoot()) }) else { return nil }
            let value = isForwards ? Paper.worked(sd * size) : Paper.worked(sd / size)
            steps.append(Step(isForwards ? "Code the standard deviation" : "Undo the coding for the standard deviation", "Adding or subtracting doesn't change how spread out the values are. Only multiplying or dividing does.",
                              [MathLine(.symbol("standard deviation of \(target)"), .multiply([Paper.answer(sd, decimals: true).value, isForwards ? n(size) : n(Paper.worked(.one / size))]), Paper.answer(value, decimals: true).value)]))
            if wantsDeviation { answers.append(MathLine(.symbol("standard deviation"), Paper.answer(value, decimals: true).value)); names.append("standard deviation") }
            if wantsVariance {
                let squared = Paper.worked(value * value)
                steps.append(Step("Square it", "The variance is the standard deviation squared.", [MathLine(.symbol("variance of \(target)"), n(squared))]))
                answers.append(MathLine(.symbol("variance"), n(squared))); names.append("variance")
            }
        }
        if answers.count == 1 { answers[0].parts.removeFirst() }
        return Paper.told(names.joined(separator: " and "), answers, steps, text: input)
    }

    // MARK: Standardised scores

    private static func score(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bstandardi[sz]ed (?:score|value)s?\b|\bz[- ](?:value|score)s?\b"#), !question.has(#"~|\bprobability\b|\bP ?\(|\bmore than one\b|\bwhich\b|\bbetter\b|\bboth\b|\bcompare"#) else { return nil }
        var text = question
        // The formula itself, written out.
        text.drop(#"\b(?:use |using )?(?:the )?(?:formula )?(?:standardi[sz]ed (?:score|value)|z) ?= ?\(? ?(?:value|score|x|raw score|mark) ?- ?(?:mean|μ|xbar) ?\)? ?(?:/|÷|divided by) ?(?:the )?(?:standard deviation|σ|s\.?d\.?)"#)
        var mean: Expr?, sd: Expr?, value: Expr?
        if let m = text.take(#"\b(?:a |the )?mean(?: (?:mark|score|height|value|time|weight|mass|length))?,? ?(?:of|is|was|=|:)? ?\#(N)"#) ?? text.takeCased(#"μ ?= ?\#(N)"#) { mean = PaperText.value(m[1]) }
        if let m = text.take(#"\b(?:a |the )?standard deviation,? ?(?:of|is|was|=|:)? ?\#(N)"#) ?? text.takeCased(#"σ ?= ?\#(N)"#) { sd = PaperText.value(m[1]) }
        if let m = text.take(#"\b(?:a |the )?standardi[sz]ed (?:score|value) (?:of|is|was|=) ?\#(N)"#) {
            // The other way: the mark from its score.
            guard let z = PaperText.value(m[1]), let mean, let sd, var ask = text.ask(), !text.paper.hasNumbersLeft, ask.take(#"\b(?:the |her |his |their )?(?:actual |raw |original )?(?:mark|score|value|height|time|weight|mass|length|data value)\b(?: \w+){0,3}"#) != nil, ask.isEmptyStory else { return nil }
            let x = Paper.worked(mean + z * sd)
            return told("value", x, question, [Step("Undo the standardising", "value = mean + standardised score × standard deviation.", [MathLine(.symbol("value"), .add([n(mean), .multiply([n(z), n(sd)])]), n(x))])], input)
        }
        guard let mean, let sd, Paper.size(sd) > 0 else { return nil }
        // One number's left: the value, wherever it's said.
        guard let m = text.take(N) else { return nil }
        value = PaperText.value(m[1])
        guard let value, !text.paper.hasNumbersLeft, text.isLeft(#"\bstandardi[sz]ed (?:score|value)|\bz[- ](?:value|score)"#), !text.isLeft(#"\bvariance\b|[=<>%]"#) || question.has(#"\bx ?= ?"#) else { return nil }
        let z = Paper.worked((value - mean) / sd)
        return told("standardised score", z, question, [Step("Take the mean off, then divide by the standard deviation", "It says how many standard deviations the value is from the mean.", [MathLine(.symbol("z"), .multiply([.add([n(value), .multiply([.minusOne, n(mean)])]), .power(n(sd), .minusOne)]), Paper.answer(z, decimals: true).value)])], input)
    }
}

extension String {
    /// Every piece a pattern matches.
    func matches(_ pattern: String) -> [String] {
        guard let regex = Patterns.expression(pattern: pattern) else { return [] }
        return regex.matches(in: self, range: NSRange(startIndex..., in: self)).compactMap { Range($0.range, in: self).map { String(self[$0]) } }
    }
}
