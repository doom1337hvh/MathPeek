import Foundation

/// Shares told by how they compare ("Ann gets twice as much as Bob", "Cat gets £5 more than Ann"), and a ratio that
/// changes when some are added or taken away. Each thing told is an equation; there has to be exactly one answer to all of them.
enum RelationWords {
    typealias Unit = NumberWords.Unit

    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static func said(_ value: Rational, _ unit: Unit = .none) -> String { NumberWords.said(value, unit) }

    static func problem(_ given: NumberQuestion) -> Problem? {
        var question = given
        question.takeAccuracy()
        return compared(question) ?? known(question) ?? changed(question)
    }

    private static let multiples = ["twice": Rational(2), "double": Rational(2), "three times": Rational(3), "four times": Rational(4), "five times": Rational(5), "six times": Rational(6), "ten times": Rational(10), "treble": Rational(3), "half": Rational.make(1, 2)!, "a third": Rational.make(1, 3)!, "a quarter": Rational.make(1, 4)!, "two thirds": Rational.make(2, 3)!, "three quarters": Rational.make(3, 4)!]

    /// "Ann has £8 more than Bob. Bob has £12. Cat has half as much as Ann. How much does Cat have?": one is told, and the rest follow from it.
    private static func known(_ question: NumberQuestion) -> Problem? {
        guard has(#"\b(?:as (?:much|many|old|tall|heavy|long)|more|less|fewer|older|younger|taller|shorter|heavier|lighter|times)\b"#, question.text), !has(#"\bratio\b|%"#, question.text) else { return nil }
        var rest = Telling(question.text)
        let who = #"((?-i:[A-Z])[a-z]+)(?:'s [a-z]+)?"#, gets = #"(?:gets?|got|has|had|is|was|earns?|earned|scores?|scored|sells?|sold|saves?|saved|weighs?|weighed|collects?|collected|raises?|raised|wins?|won)"#
        let noun = #"(?: (?!than\b|as\b|that\b|and\b)[a-z]+)?"#, how = #"(?:much|many|old|tall|heavy|long)"#
        struct Fact { var a: String, b: String, times: Rational, plus: Rational, unit: Unit? }
        var facts: [Fact] = [], told: [(String, Telling.Amount)] = []
        guard let last = NumberQuestion.sentences(rest.text).last, has(#"^(?:\#(PercentWords.ask)|how (?:much|many|old|tall|heavy|long))\b"#, last), !has(#"\d"#, last) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: last, with: " ")
        while let found = rest.take(#"\b\#(who) \#(gets) (\#(multiples.keys.sorted { $0.count > $1.count }.joined(separator: "|"))|\d+(?:\.\d+)? times) as \#(how)\#(noun) as \#(who)(?: \#(gets)| does)?\b"#) {
            let word = found[2].lowercased()
            guard let times = multiples[word] ?? NumberWords.size(word.replacingOccurrences(of: " times", with: "")) else { return nil }
            facts.append(Fact(a: found[1], b: found[3], times: times, plus: Rational(0), unit: nil))
        }
        while let found = rest.take(#"\b\#(who) \#(gets) (£?\d+(?:\.\d+)?)(?: ?(\#(NumberQuestion.unitWord)|years?))?\#(noun) (more|less|fewer|older|younger|taller|shorter|heavier|lighter)\#(noun) than \#(who)(?: \#(gets)| does)?\b"#) {
            guard let size = NumberWords.size(found[2]) else { return nil }
            let isUp = has(#"^(?:more|older|taller|heavier)$"#, found[4])
            facts.append(Fact(a: found[1], b: found[5], times: Rational(1), plus: isUp ? size : size.negated, unit: found[2].hasPrefix("£") ? .money : found[3].isEmpty || found[3].lowercased().hasPrefix("year") ? .count("") : .measure(found[3])))
        }
        guard (1...4).contains(facts.count) else { return nil }
        while let found = rest.take(#"\b\#(who) \#(gets) (£?\d+(?:\.\d+)?)(?: ?(\#(NumberQuestion.unitWord))\b)?(?: (?:years old|(?!more\b|less\b|fewer\b|times\b|each\b|and\b|on\b|to\b|per\b|an\b|a\b)[a-z]+))?(?=[.,]| and)"#) {
            guard let size = NumberWords.size(found[2]) else { return nil }
            told.append((found[1], Telling.Amount(value: size, unit: found[2].hasPrefix("£") ? .money : found[3].isEmpty ? .count("") : .measure(found[3]), said: found[2], noun: "")))
        }
        // One of them is told, and everybody else hangs from that one.
        guard told.count == 1, !rest.has(#"[\d£%]"#), rest.isSpent(allowing: "and"), let first = told.first, facts.allSatisfy({ $0.a != $0.b && ($0.unit == nil || $0.unit == first.1.unit) }) else { return nil }
        let unit = first.1.unit
        var sizes = [first.0: first.1.value], order = [first.0], lines: [MathLine] = [], left = facts
        while let at = left.firstIndex(where: { (sizes[$0.a] == nil) != (sizes[$0.b] == nil) }) {
            let fact = left.remove(at: at)
            if let from = sizes[fact.b] {
                guard let value = (from * fact.times).flatMap({ $0 + fact.plus }), value.numerator > 0 else { return nil }
                sizes[fact.a] = value; order.append(fact.a)
                lines.append(MathLine(parts: [.symbol(fact.a), .symbol(fact.plus.isZero ? "\(said(fact.times)) × \(said(from, unit))" : "\(said(from, unit)) \(fact.plus.numerator > 0 ? "+" : "−") \(said(fact.plus.numerator > 0 ? fact.plus : fact.plus.negated, unit))"), .symbol(said(value, unit))]))
            } else if let from = sizes[fact.a] {
                guard let value = (from - fact.plus).flatMap({ $0 / fact.times }), value.numerator > 0 else { return nil }
                sizes[fact.b] = value; order.append(fact.b)
                lines.append(MathLine(parts: [.symbol(fact.b), .symbol(fact.plus.isZero ? "\(said(from, unit)) ÷ \(said(fact.times))" : "\(said(from, unit)) \(fact.plus.numerator > 0 ? "−" : "+") \(said(fact.plus.numerator > 0 ? fact.plus : fact.plus.negated, unit))"), .symbol(said(value, unit))]))
            } else { return nil }
        }
        guard left.isEmpty, !has(#"\b(?:left|after|now|each|percentage|fraction|ratio|not|average|mean|years?'? time|ago|will)\b"#, last) else { return nil }
        if case .count = unit { guard sizes.values.allSatisfy(\.isInteger) else { return nil } }
        var steps = [Step("Work from the one that's told", "\(first.0) is told: \(said(first.1.value, unit)).", lines)]
        func finish(_ value: Rational, _ name: String) -> Problem? {
            guard let answer = NumberWords.answer(.exact(value), unit, question.form, steps: &steps) else { return nil }
            return NumberWords.told(name, answer, steps)
        }
        let asked = order.filter { has("(?-i:\\b\($0)\\b)", last) }
        if has(#"\b(?:altogether|in total|total|between them|in all|sum)\b"#, last) {
            guard asked.isEmpty || asked.count == order.count, !has(#"\b(?:more|less|fewer|difference)\b"#, last), let all = order.reduce(Optional(Rational(0)), { a, b in a.flatMap { $0 + sizes[b]! } }) else { return nil }
            steps.append(Step("Add them all", "", [line(order.map { said(sizes[$0]!, unit) }.joined(separator: " + "), said(all, unit))]))
            return finish(all, "altogether")
        }
        if has(#"\b(?:more|less|fewer|older|younger|taller|heavier|difference)\b"#, last) {
            guard asked.count == 2, let a = sizes[asked[0]], let b = sizes[asked[1]], let gap = a.double > b.double ? a - b : b - a, gap.numerator > 0 else { return nil }
            steps.append(Step("Find the difference", "", [line("\(said(a.double > b.double ? a : b, unit)) − \(said(a.double > b.double ? b : a, unit))", said(gap, unit))]))
            return finish(gap, "the difference")
        }
        guard asked.count == 1, asked[0] != first.0, let value = sizes[asked[0]] else { return nil }
        return finish(value, asked[0])
    }

    /// The one solution of some equations (each row's numbers, then what they come to), or nil where there isn't exactly one.
    static func solved(_ rows: [[Rational]], _ count: Int) -> [Rational]? {
        var rows = rows, done = 0
        for column in 0..<count {
            guard let pivot = (done..<rows.count).first(where: { !rows[$0][column].isZero }) else { return nil }
            rows.swapAt(done, pivot)
            let top = rows[done][column]
            guard let scaled = all(rows[done].map { $0 / top }) else { return nil }
            rows[done] = scaled
            for index in rows.indices where index != done && !rows[index][column].isZero {
                let times = rows[index][column]
                guard let next = all(zip(rows[index], rows[done]).map { a, b in (b * times).flatMap { a - $0 } }) else { return nil }
                rows[index] = next
            }
            done += 1
        }
        // (Anything told twice has to agree.)
        guard rows[done...].allSatisfy({ $0[count].isZero }) else { return nil }
        return (0..<count).map { rows[$0][count] }
    }
    private static func all(_ row: [Rational?]) -> [Rational]? { row.contains { $0 == nil } ? nil : row.map { $0! } }

    /// "Ann, Bob and Cat share £450. Ann gets twice as much as Bob. Bob gets three times as much as Cat. How much does Cat get?"
    private static func compared(_ question: NumberQuestion) -> Problem? {
        guard has(#"\b(?:as much|as many|more|less|fewer|same|times the)\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        let name = #"((?-i:[A-Z])[a-z]+)"#
        guard let head = groups(#"(?<![,a-z] )(?<!and )\b\#(name), \#(name),? and \#(name)(?: (?:all|each|have|will|decide to|agree to))* (?:share[ds]?|have|has|had|divide[ds]?|split|won|win|earn(?:ed)?|raised?|collect(?:ed)?|sold|sell|scored?)\b"#, in: rest.text)
                ?? groups(#"\b(?:between|among|amongst|to) \#(name), \#(name),? and \#(name)\b"#, in: rest.text)
                ?? groups(#"(?<![,a-z] )(?<!and )\b\#(name) and \#(name)(?: (?:have|will|decide to|agree to))* (?:share[ds]?|have|has|had|divide[ds]?|split|won|win|earn(?:ed)?|raised?|collect(?:ed)?|sold|sell|scored?)\b"#, in: rest.text)
                ?? groups(#"\b(?:between|to) \#(name) and \#(name)\b"#, in: rest.text) else { return nil }
        let names = Array(head.dropFirst()), count = names.count
        guard Set(names).count == count, let last = NumberQuestion.sentences(rest.text).last, has(#"^(?:\#(PercentWords.ask)|how (?:much|many))\b"#, last) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: last, with: " ")
        func at(_ who: String) -> Int? { names.firstIndex { $0.lowercased() == who.lowercased() } }
        let zero = Rational(0), one = Rational(1), who = "(" + names.joined(separator: "|") + ")", gets = #"(?:gets?|got|has|have|had|receives?|received|is given|was given|wins?|won|takes?|took|earns?|earned|scores?|scored|sells?|sold|raises?|raised|collects?|collected|saves?|saved)"#
        var rows: [[Rational]] = [], total: Rational?, facts: [String] = []
        func relation(_ a: Int, _ b: Int, times: Rational, plus: Rational) {
            var row = Array(repeating: zero, count: count + 1)
            row[a] = one; row[b] = times.negated; row[count] = plus
            rows.append(row)
        }
        let noun = #"(?: (?!than\b|as\b|that\b|and\b)[a-z]+)?"#
        // How many times as much; so much more; the same.
        while let found = rest.take(#"\b\#(who) \#(gets) (?:(\#(multiples.keys.sorted { $0.count > $1.count }.joined(separator: "|"))|\d+(?:\.\d+)? times|\d+/\d+) (?:as (?:much|many)\#(noun) as|(?:of )?(?:the )?(?:amount|number)?(?: of [a-z]+)?(?: that| as)?|of what|what)|the same (?:amount|number)?(?: of [a-z]+)?(?: as| that)?|as (?:much|many)\#(noun) as) \#(who)(?: \#(gets)| does)?\b"#) {
            guard let a = at(found[1]), let b = at(found[3]), a != b else { return nil }
            let word = found[2].lowercased()
            guard let times = word.isEmpty ? one : multiples[word] ?? NumberWords.size(word.replacingOccurrences(of: " times", with: "")) else { return nil }
            relation(a, b, times: times, plus: zero); facts.append(found[0].trimmingCharacters(in: .whitespaces))
        }
        while let found = rest.take(#"\b\#(who) \#(gets) (£?\d+(?:\.\d+)?)%? (?:more|less|fewer)\#(noun) than \#(who)(?: \#(gets)| does)?\b"#) {
            guard let a = at(found[1]), let b = at(found[3]), a != b, let size = NumberWords.size(found[2]) else { return nil }
            let isUp = has(#"\bmore\b"#, found[0])
            if found[0].contains("%") { guard let share = size / Rational(100), let times = isUp ? one + share : one - share else { return nil }; relation(a, b, times: times, plus: zero) }
            else { relation(a, b, times: one, plus: isUp ? size : size.negated) }
            facts.append(found[0].trimmingCharacters(in: .whitespaces))
        }
        while let found = rest.take(#"\b\#(who) and \#(who)(?: each| both)? \#(gets) (?:the same|an equal)(?: amount| number)?(?: as each other)?\b"#) {
            guard let a = at(found[1]), let b = at(found[2]), a != b else { return nil }
            relation(a, b, times: one, plus: zero); facts.append(found[0].trimmingCharacters(in: .whitespaces))
        }
        while let found = rest.take(#"\bthe ratio of (?:the amount )?\#(who)(?:'s (?:share|money|amount))?(?: gets)? to (?:the amount )?\#(who)(?:'s (?:share|money|amount))?(?: gets)? is (\d+) ?: ?(\d+)"#) {
            guard let a = at(found[1]), let b = at(found[2]), a != b, let x = Int(found[3]), let y = Int(found[4]), let times = Rational.make(x, y) else { return nil }
            relation(a, b, times: times, plus: zero); facts.append(found[0].trimmingCharacters(in: .whitespaces))
        }
        guard rows.count >= 1, rows.count == count - 1 else { return nil }
        guard let amount = rest.takeAmount(), !rest.has(#"[\d%]"#), rest.isSpent(allowing: "total|altogether|between|all|each|only|both|combined|sold|and") else { return nil }
        total = amount.value
        guard has(#"\b(?:share[ds]?|divide[ds]?|split|total|altogether|between them|in all|combined)\b"#, question.text), let total else { return nil }
        guard let shares = solved(rows + [Array(repeating: one, count: count) + [total]], count), shares.allSatisfy({ $0.numerator > 0 }) else { return nil }
        // In terms of one of them, the way it's worked out: the one that leaves whole numbers of it.
        func written(_ base: Int) -> [(Rational, Rational)]? {
            var fixed = Array(repeating: zero, count: count + 1); fixed[base] = one
            guard let still = solved(rows + [fixed], count) else { return nil }
            fixed[count] = one
            guard let next = solved(rows + [fixed], count) else { return nil }
            var terms: [(Rational, Rational)] = []
            for (a, b) in zip(next, still) { guard let times = a - b else { return nil }; terms.append((times, b)) }
            return terms
        }
        let choices = names.indices.compactMap { base in written(base).map { (base, $0) } }
        guard let (base, terms) = choices.first(where: { $0.1.allSatisfy { $0.0.isInteger } }) ?? choices.first, let sum = terms.reduce(Optional(zero), { a, b in a.flatMap { $0 + b.0 } }), let extra = terms.reduce(Optional(zero), { a, b in a.flatMap { $0 + b.1 } }) else { return nil }
        let unit = amount.unit
        func term(_ pair: (Rational, Rational)) -> String {
            let x = pair.0 == one ? "x" : "\(said(pair.0))x"
            return pair.1.isZero ? x : pair.1.numerator > 0 ? "\(x) + \(said(pair.1))" : "\(x) − \(said(pair.1.negated))"
        }
        var steps = [Step("Call \(names[base])'s share x", "Write the others from what's told.", names.indices.map { line(names[$0], term(terms[$0])) }),
                     Step("Add them up", "Together they make \(said(total, unit)).", [line(term((sum, extra)), said(total)), line("x", said(shares[base], unit))])]
        func finish(_ value: Rational?, _ what: String) -> Problem? {
            guard let value, value.numerator > 0, let answer = NumberWords.answer(.exact(value), unit, question.form, steps: &steps) else { return nil }
            return NumberWords.told(what, answer, steps)
        }
        let asked = names.indices.filter { has("(?-i:\\b\(names[$0])\\b)", last) }
        guard !has(#"\b(?:left|spend|after|now|percentage|fraction|ratio|not)\b"#, last), !has(#"\d"#, last) else { return nil }
        if has(#"\b(?:more|less|fewer)\b[^.?]*\bthan\b|\bdifference\b"#, last) {
            guard asked.count == 2 else { return nil }
            let gap = shares[asked[0]].double > shares[asked[1]].double ? shares[asked[0]] - shares[asked[1]] : shares[asked[1]] - shares[asked[0]]
            steps.append(Step("Find the difference", "", [line(asked.sorted { shares[$0].double > shares[$1].double }.map { said(shares[$0], unit) }.joined(separator: " − "), gap.map { said($0, unit) } ?? "")]))
            return finish(gap, "the difference")
        }
        if asked.isEmpty || asked.count == count, has(#"\b(?:each|all|every|shares)\b"#, last) || asked.count == count {
            var lines: [MathLine] = []
            for index in names.indices { guard let answer = NumberWords.answer(.exact(shares[index]), unit, question.form, steps: &steps) else { return nil }; lines.append(MathLine(parts: [.symbol(names[index])] + answer.parts, suffix: answer.suffix)) }
            var problem = Problem(kind: .worded(question: "each share", answers: lines), text: "", usesDecimals: false)
            problem.lead = steps
            return problem
        }
        guard asked.count == 1 else { return nil }
        if asked[0] != base { steps.append(Step("Find \(names[asked[0]])'s share", "", [line(term(terms[asked[0]]), said(shares[asked[0]], unit))])) }
        return finish(shares[asked[0]], "\(names[asked[0]])'s share")
    }

    /// "The ratio of red counters to blue counters is 3 : 5. 6 red counters are added. The ratio is now 1 : 1. How many blue counters are there?"
    private static func changed(_ question: NumberQuestion) -> Problem? {
        guard question.text.contains(":"), has(#"\bnow\b|\bbecomes?\b|\bnew ratio\b|\bthen\b|\bafter\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        let one = #"([a-z]+(?: [a-z]+)?)"#, pair = #"(\d+) ?: ?(\d+)(?! ?:)"#
        guard let first = rest.take(#"\bthe ratio of (?:the )?(?:number of )?\#(one) to (?:the )?(?:number of )?\#(one)(?: (?:in|at|on) (?:a|the|an|his|her) [a-z ]+?)? (?:is|was) \#(pair)"#), let a = Int(first[3]), let b = Int(first[4]),
              let second = rest.take(#"\b(?:the )?(?:new )?ratio(?: of (?:the )?(?:number of )?\#(one) to (?:the )?(?:number of )?\#(one)(?: (?:in|at|on) (?:the|his|her) [a-z ]+?)?)? (?:is now|becomes|is then|is|changes to)(?: now)? \#(pair)"#), let c = Int(second[3]), let d = Int(second[4]), a > 0, b > 0, c > 0, d > 0 else { return nil }
        // The names, with what both are called left out: "red counters", "blue counters".
        let own = [PercentWords.words(first[1]).subtracting(PercentWords.words(first[2])), PercentWords.words(first[2]).subtracting(PercentWords.words(first[1]))]
        guard own.allSatisfy({ !$0.isEmpty }) else { return nil }
        func which(_ text: String) -> Int? { let words = PercentWords.words(text), hits = [0, 1].filter { !own[$0].isDisjoint(with: words) }; return hits.count == 1 ? hits[0] : nil }
        if !second[1].isEmpty { guard which(second[1]) == 0, which(second[2]) == 1 else { return nil } }
        guard let last = NumberQuestion.sentences(rest.text).last, has(#"^(?:\#(PercentWords.ask)|how many)\b"#, last), let target = which(last) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: last, with: " ")
        // What's added or taken away.
        var shift = [Rational(0), Rational(0)], told: [String] = []
        let plus = #"(?:added|add|adds|put|puts|join|joins|joined|arrive|arrives|arrived|enter|enters|come|comes|came|bought|buys|given|extra|more|placed)"#, minus = #"(?:removed|remove|removes|taken|takes|take|leave|leaves|left|eats|eaten|sold|sells|lost|loses|gives away|broken|used|go home|fly away)"#
        while let found = rest.take(#"[^.§]*?\b(\d+) [^.\d]*"#) {
            guard let n = Rational.parse(found[1]), let side = which(found[0]) else { return nil }
            let isUp = has("\\b\(plus)\\b", found[0]), isDown = has("\\b\(minus)\\b", found[0])
            guard isUp != isDown, !has(#"\b(?:each|every|half|twice|times|and)\b"#, found[0]) || !has(#"\b(?:each|every|half|twice|times)\b"#, found[0]) else { return nil }
            guard shift[side].isZero else { return nil }
            shift[side] = isUp ? n : n.negated
            told.append("\(said(n)) \(isUp ? "more" : "fewer") \(side == 0 ? first[1] : first[2])")
        }
        guard !told.isEmpty, !rest.has(#"\d"#), rest.isSpent(allowing: "then|now|some|more|and|after|given|also") else { return nil }
        // (a k + p) d = (b k + q) c
        guard let top = shift[1] * Rational(c), let less = shift[0] * Rational(d), let right = top - less, a * d != b * c, let k = right / Rational(a * d - b * c), k.numerator > 0, k.isInteger else { return nil }
        guard let before = Rational(target == 0 ? a : b) * k, let after = before + shift[target], after.numerator > 0, let other = (Rational(target == 0 ? b : a) * k).flatMap({ $0 + shift[1 - target] }), other.numerator > 0 else { return nil }
        // Before or after, where it makes a difference.
        let isNow = has(#"\bnow\b|\bafter\b|\bat the end\b|\bthen\b"#, last), isThen = has(#"\b(?:original\w*|at the start|to start with|initially|before|to begin with|at first|were there)\b"#, last)
        guard isNow != isThen || shift[target].isZero else { return nil }
        func side(_ part: Int, _ shift: Rational) -> String { let x = part == 1 ? "x" : "\(part)x"; return shift.isZero ? x : shift.numerator > 0 ? "\(x) + \(said(shift))" : "\(x) − \(said(shift.negated))" }
        let value = isNow && !isThen ? after : before
        let steps = [Step("Call one part x", "There are \(side(a, Rational(0))) and \(side(b, Rational(0))) to start with; then \(told.joined(separator: " and ")).", [line("\(side(a, shift[0])) : \(side(b, shift[1]))", "\(c) : \(d)")]),
                     Step("Multiply across", "", [line("\(d == 1 ? "" : "\(d)")(\(side(a, shift[0])))", "\(c == 1 ? "" : "\(c)")(\(side(b, shift[1])))"), line("x", said(k))]),
                     Step("Find how many", "", [line(side(target == 0 ? a : b, value == before ? Rational(0) : shift[target]), said(value))])]
        return NumberWords.told("how many", said(value), steps)
    }
}
