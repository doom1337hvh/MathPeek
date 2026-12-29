import Foundation

/// The laws of logs, powers of x, formulas with their numbers to be put in, and equations asked for in words.
enum PureLogs {
    private typealias Q = PureQuestion

    // MARK: Logs as so many times a log

    /// What a log is to the base of: ln, log (to 10), a number, or a letter.
    private enum Base: Hashable {
        case e, ten, number(Int, Int), letter(String)
        var name: String {
            switch self {
            case .e: "ln"
            case .ten: "log"
            case .number(let top, let bottom): Rational.make(top, bottom).map(Logs.name) ?? "log"
            case .letter(let letter): "log" + (["a": "ₐ", "x": "ₓ", "n": "ₙ", "k": "ₖ", "p": "ₚ", "m": "ₘ"][letter] ?? "_" + letter)
            }
        }
        func text(_ inside: Expr) -> String { name + (Format.isAtomic(inside) ? " " + Format.text(inside) : "(" + Format.text(inside) + ")") }
        var expr: Expr {
            switch self {
            case .e: .constant(.e)
            case .ten: .integer(10)
            case .number(let top, let bottom): .fraction(top, bottom)
            case .letter(let letter): .symbol(letter)
            }
        }
    }

    private struct Term { var times: Rational; var of: Expr }

    /// 2 log₃ x + 4 log₃ y − 1: each log and how many of it, all to one base, and the plain number.
    private static func logs(_ expr: Expr) -> (base: Base, terms: [Term], constant: Rational)? {
        var base: Base?, terms: [Term] = [], constant = Rational(0)
        func add(_ expr: Expr, _ times: Rational) -> Bool {
            switch expr {
            case .number(let value):
                guard let number = value.rational, let part = number * times, let sum = constant + part else { return false }
                constant = sum
                return true
            case .add(let parts): return parts.allSatisfy { add($0, times) }
            case .multiply(let parts):
                var number = times, rest: [Expr] = [], under: Base?
                for part in parts {
                    if part.symbols.isEmpty, !part.containsFunction, let value = Simplify.run(part).number?.rational { guard let next = number * value else { return false }; number = next; continue }
                    if case .power(.function(.ln, let inside), let exponent) = part, Simplify.run(exponent) == .minusOne {
                        guard under == nil else { return false }
                        if let value = Simplify.run(inside).number?.rational { under = .number(value.numerator, value.denominator) } else if case .symbol(let name) = inside { under = .letter(name) } else { return false }
                        continue
                    }
                    rest.append(part)
                }
                if rest.isEmpty, under == nil { guard let sum = constant + number else { return false }; constant = sum; return true }
                guard rest.count == 1 else { return false }
                if let under {
                    guard case .function(.ln, let inside) = rest[0], base == nil || base == under else { return false }
                    base = under
                    terms.append(Term(times: number, of: inside))
                    return true
                }
                return add(rest[0], number)
            case .function(let function, let inside) where function == .ln || function == .log:
                let mine: Base = function == .ln ? .e : .ten
                guard base == nil || base == mine else { return false }
                base = mine
                terms.append(Term(times: times, of: inside))
                return true
            default: return false
            }
        }
        guard add(expr, Rational(1)), let base, !terms.isEmpty else { return nil }
        return (base, terms, constant)
    }

    private static func power(_ expr: Expr, _ times: Rational) -> Expr { Simplify.run(.power(expr, .number(.exact(times)))) }

    // MARK: One log

    /// "Write 2 log 3 + log 4 as a single logarithm", "Simplify log_a 12 − log_a 3", "log₂ 40 − log₂ 5"
    static func laws(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 1, q.ask.lowercased().contains("log") || q.ask.contains("ln") else { return nil }
        // (Left open for its answer, "log₂ 48 − log₂ 3 =", it's the same sum.)
        var text = q.ask.replacingOccurrences(of: #"\s*=\s*\??\s*$"#, with: "", options: .regularExpression), wantsOne = false, letter: String?
        if let m = Q.whole(#"(?:write|express|give|simplify|find|show that) (.+?),? (?:as|in terms of|giving your answer as|to) (?:a |one )?(?:single )?log(?:arithm)?(?: (?:to|in) (?:the )?base \w+)?"#, text) { (text, wantsOne) = (m[1], true) }
        else if let m = Q.whole(#"(?:write|express|give|show that) (.+?) (?:can be (?:written|expressed) )?(?:in the form|as) (ln|log(?:_\(?\w\)?)?) ?\(?([a-zA-Z])\)?"#, text) { (text, wantsOne, letter) = (m[1], true, m[3]) }
        else if let m = Q.whole(#"(?:simplify|find|work out|evaluate|calculate|state|write down|what is|without using a calculator,? find)(?: the)?(?: (?:exact )?value of)? (.+?)(?: fully)?"#, text) { text = m[1] }
        else { guard text.range(of: #"^[^a-zA-Z]*(?:log|ln)"#, options: .regularExpression) != nil else { return nil } }
        guard text.range(of: "log|ln", options: .regularExpression) != nil, let expr = q.exactMaths(text), let (base, terms, constant) = logs(expr) else { return nil }
        if let letter, terms.contains(where: { $0.of.contains(letter) }) { return nil }
        guard terms.allSatisfy({ abs($0.times.numerator) <= 12 && $0.times.denominator <= 6 && ($0.of.symbols.isEmpty ? ($0.of.evaluate() ?? -1) > 0 : true) }) else { return nil }
        let inside = Simplify.run(.multiply(terms.map { power($0.of, $0.times) }))
        guard !ExactEquations.hasDecimal(inside) else { return nil }
        var steps: [Step] = []
        let shown = Format.text(Logs.shown(expr))
        if terms.contains(where: { $0.times != Rational(1) && $0.times != Rational(-1) }) {
            let raised = terms.map { term -> (Rational, String) in
                let isNegative = term.times < Rational(0)
                return (Rational(isNegative ? -1 : 1), base.text(power(term.of, isNegative ? term.times.negated : term.times)))
            }
            steps.append(Step("Take the numbers in front inside", "n log a = log aⁿ.", [MathLine(.symbol(raised.enumerated().map { ($0.offset == 0 ? ($0.element.0 < Rational(0) ? "−" : "") : ($0.element.0 < Rational(0) ? " − " : " + ")) + $0.element.1 }.joined()))]))
        }
        if terms.count > 1 {
            steps.append(Step("Put them together", terms.contains { $0.times < Rational(0) } ? (terms.filter { $0.times.numerator > 0 }.count > 1 ? "Adding logs multiplies what's inside, and taking one away divides." : "Taking one log from another divides what's inside.") : "Adding logs multiplies what's inside.", [MathLine(.symbol(base.text(inside)))]))
        }
        // Whole when what's inside is a power of the base.
        if let number = inside.number?.rational ?? (inside.isOne ? Rational(1) : nil), number.numerator > 0 {
            var value: Rational?
            switch base {
            case .number(let top, let bottom): value = Rational.make(top, bottom).flatMap { ExactEquations.exactLog(number, base: $0) }
            case .ten: value = ExactEquations.exactLog(number, base: Rational(10))
            default: value = number == Rational(1) ? Rational(0) : nil
            }
            if let value, !wantsOne || terms.count > 1 || value.isZero, letter == nil {
                guard let total = value + constant else { return nil }
                steps.append(Step("Work out the log", "It's the power of \(Format.text(base.expr)) that makes \(Format.text(inside)).", [MathLine(.power(base.expr, .number(.exact(value))), inside), MathLine(.symbol(base.text(inside)), .number(.exact(value)))])
                    .hinted(nil, "A log asks a question: what power of the base makes the number inside?"))
                return Pure.told(shown, nil, total, steps)
            }
        } else if case .number(let top, let bottom) = base, let b = Rational.make(top, bottom), case .power(let under, let exponent) = inside, let number = under.number?.rational, let raised = exponent.number?.rational,
                  let value = ExactEquations.exactLog(number, base: b).flatMap({ $0 * raised }), let total = value + constant {
            // log₂ √2
            steps.append(Step("Write it as a power of \(Format.text(base.expr))", "", [MathLine(inside, .power(base.expr, .number(.exact(value))))]))
            return Pure.told(shown, nil, total, steps)
        }
        // (On its own, with nothing said about one log, a sum of logs that doesn't come out whole is a number to work out.)
        guard wantsOne || (terms.count > 1 && (inside.symbols.isEmpty == false || { if case .letter = base { true } else { Q.whole("simplify .+", q.ask) != nil } }())) else { return nil }
        var all = inside
        if !constant.isZero {
            // A plain number is a log as well: 3 = log₂ 8.
            guard wantsOne, constant.isInteger || base == .e else { return nil }
            let extra = Simplify.run(.power(base.expr, .number(.exact(constant))))
            all = Simplify.run(.multiply([extra, inside]))
            steps.append(Step("Write the number as a log too", "Any number is the log of the base raised to that number.", [MathLine(.number(.exact(constant)), .symbol(base.text(extra))), MathLine(.symbol(base.text(all)))]))
        }
        return Pure.told(shown, [MathLine(.symbol(base.text(all)))], steps, note: letter.map { "\($0) = \(Format.text(all))" })
    }

    // MARK: Logs in terms of others

    /// "Given that log₂ 3 = p and log₂ 5 = q, express log₂ 45 in terms of p and q", "Express log(x²y³) in terms of log x and log y"
    static func inTermsOf(_ q: PureQuestion) -> Problem? {
        var q = q
        // "Find, in terms of a, the simplest form of log₂(16x)"
        if let m = Q.whole(#"(?:find|express|write|give),? in terms of ([a-zA-Z](?:(?:, [a-zA-Z])* and(?:/or)? [a-zA-Z])?),? (?:the simplest form of )?(.+)"#, q.ask) { q.sentences[q.sentences.count - 1] = "express \(m[2]) in terms of \(m[1])" }
        guard q.ask.lowercased().contains("in terms of"), q.ask.lowercased().contains("log") || q.ask.contains("ln"), q.sentences.count <= 3,
              let m = Q.whole(#"(?:find|express|write|write down|give|state)(?: an expression for)? (.+?),? in terms of (.+)"#, q.ask), let target = q.exactMaths(m[1]), let (base, terms, constant) = logs(target) else { return nil }
        var known: [(name: Expr, of: Expr)] = []
        if q.sentences.count == 1 {
            // In terms of logs of the letters themselves.
            for part in m[2].replacingOccurrences(of: #",? and |, "#, with: "|", options: .regularExpression).split(separator: "|") {
                guard let expr = q.exactMaths(String(part)), let (other, of, zero) = logs(expr), other == base, of.count == 1, of[0].times == Rational(1), zero.isZero else { return nil }
                known.append((.symbol(base.text(of[0].of)), of[0].of))
            }
        } else {
            for sentence in q.given {
                for part in sentence.replacingOccurrences(of: #",? and |, "#, with: "|", options: .regularExpression).split(separator: "|") {
                    let sides = part.split(separator: "=").map(String.init)
                    guard sides.count == 2, let a = q.exactMaths(sides[0]), let b = q.exactMaths(sides[1]) else { return nil }
                    let (log, name) = logs(a) != nil ? (a, b) : (b, a)
                    guard case .symbol = name, let (other, of, zero) = logs(log), other == base, of.count == 1, of[0].times == Rational(1), zero.isZero else { return nil }
                    known.append((name, of[0].of))
                }
            }
            let asked = m[2].replacingOccurrences(of: #",? and |,? and/or |, "#, with: "|", options: .regularExpression).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            guard Set(asked) == Set(known.map { Format.text($0.name) }) else { return nil }
        }
        guard !known.isEmpty else { return nil }
        // Every number down to its primes, every letter as it is: how many of each there are has to come out the same.
        func parts(_ expr: Expr) -> [Expr: Rational]? {
            var result: [Expr: Rational] = [:]
            func add(_ expr: Expr, _ times: Rational) -> Bool {
                switch expr {
                case .number(let value):
                    guard let number = value.rational, number.numerator > 0 else { return false }
                    for (size, sign) in [(number.numerator, 1), (number.denominator, -1)] {
                        var left = size, prime = 2
                        guard left < 1_000_000_000 else { return false }
                        while left > 1 {
                            if prime * prime > left { prime = left }
                            while left % prime == 0 { left /= prime; guard let part = times * Rational(sign), let sum = (result[.integer(prime)] ?? Rational(0)) + part else { return false }; result[.integer(prime)] = sum }
                            prime += 1
                        }
                    }
                    return true
                case .multiply(let factors): return factors.allSatisfy { add($0, times) }
                case .power(let under, let exponent): guard let n = exponent.number?.rational, let all = n * times else { return false }; return add(under, all)
                case .symbol, .constant: guard let sum = (result[expr] ?? Rational(0)) + times else { return false }; result[expr] = sum; return true
                default: return false
                }
            }
            return add(Simplify.run(expr), Rational(1)) ? result.filter { !$0.value.isZero } : nil
        }
        var wanted: [Expr: Rational] = [:]
        for term in terms {
            guard let found = parts(term.of) else { return nil }
            for (key, value) in found { guard let part = value * term.times, let sum = (wanted[key] ?? Rational(0)) + part else { return nil }; wanted[key] = sum }
        }
        var columns: [[Expr: Rational]] = []
        for item in known { guard let found = parts(item.of) else { return nil }; columns.append(found) }
        // The log of the base itself is 1, and may be needed: log₂ 6 is 1 + log₂ 3.
        guard let ownBase = parts(base.expr) else { return nil }
        let isBaseKnown = known.contains { $0.of == base.expr }
        if !isBaseKnown { columns.append(ownBase) }
        let keys = Set(wanted.keys).union(columns.flatMap(\.keys)).sorted { Format.text($0) < Format.text($1) }
        guard let times = Pure.solved(keys.map { key in columns.map { $0[key] ?? Rational(0) } + [wanted[key] ?? Rational(0)] }) else { return nil }
        let pieces = zip(known, times).map { item, number in Simplify.multiply([.number(.exact(number)), item.name]) }.filter { !$0.isZero }
        guard let number = (isBaseKnown ? Rational(0) : times.last ?? Rational(0)) + constant else { return nil }
        let all = pieces + (number.isZero ? [] : [.number(.exact(number))])
        guard !all.isEmpty else { return nil }
        let shown = Format.text(Logs.shown(target))
        let made = zip(known, times).filter { !$0.1.isZero }.map { item, number -> Expr in number == Rational(1) ? item.of : .power(item.of, .number(.exact(number))) }
        let broken: Expr = made.count == 1 ? made[0] : .multiply(made)
        var steps: [Step] = []
        if terms.count == 1 {
            let whole: Expr = number == constant ? broken : .multiply([.power(base.expr, .number(.exact(times.last ?? Rational(0)))), broken])
            if !terms[0].of.symbols.isEmpty || made.count > 0 { steps.append(Step("Break up what's inside", "Write it with only the things whose logs you're to use.", [MathLine(terms[0].of, whole)])) }
        }
        steps.append(Step("Use the laws of logs", "log ab = log a + log b, log(a/b) = log a − log b, and log aⁿ = n log a." + (number == constant ? "" : " And \(base.text(base.expr)) = 1."), [MathLine(.symbol(shown), all.count == 1 ? all[0] : .add(all))]))
        // (2 log x, with room after the 2.)
        let written = zip(known, times).filter { !$0.1.isZero }.map { item, value -> String in
            let name = Format.text(item.name)
            if value == Rational(1) { return name }
            if value == Rational(-1) { return "−" + name }
            return Format.text(.number(.exact(value))) + (name.count > 1 ? " " : "") + name
        } + (number.isZero ? [] : [Format.number(.exact(number))])
        let whole = written.enumerated().map { $0.offset == 0 ? $0.element : ($0.element.hasPrefix("−") ? " − " + $0.element.dropFirst() : " + " + $0.element) }.joined()
        let isPlain = known.allSatisfy { Format.text($0.name).count == 1 }
        return Pure.told(shown, [MathLine(isPlain ? (all.count == 1 ? all[0] : .add(all)) : .symbol(whole))], steps)
    }

    // MARK: Powers of x

    /// "Express 1/√x as a power of x", "Write (x² + 3)/√x in the form x^p + 3x^q"
    static func asPowers(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count <= 2, let first = q.sentences.first else { return nil }
        var text = "", letter = "", form: Expr?
        if q.sentences.count == 1, let m = Q.whole(#"(?:express|write|give) (.+?) as (?:a |a single |one )?(?:power of |multiple of a power of )([a-z])"#, q.ask) { (text, letter) = (m[1], m[2]) }
        else if let m = Q.whole(#"(?:express|write|show that|given that) ?(.+?) (?:can be (?:written|expressed) )?in the form (.+?)"#, first), let shape = q.exactMaths(m[2]), let given = q.exactMaths(m[1]), given.symbols.count == 1, let x = given.symbols.first {
            // (Only where the form is powers of the letter with letters for powers.)
            let unknown = shape.symbols.subtracting([x])
            guard !unknown.isEmpty, m[2].contains("^") else { return nil }
            if q.sentences.count == 2 { guard let names = q.names(in: q.ask), Set(names) == unknown else { return nil } }
            (text, letter, form) = (m[1], x, shape)
        } else { return nil }
        guard let expr = q.exactMaths(text), expr.symbols == [letter], !expr.containsFunction else { return nil }
        // Every term as a number times a power.
        let whole = Simplify.expand(Simplify.run(expr))
        func piece(_ term: Expr) -> (times: Expr, power: Rational)? {
            var times: [Expr] = [], power = Rational(0)
            for factor in term.factorList {
                guard factor.contains(letter) else { times.append(factor); continue }
                let (base, exponent) = Simplify.asPower(factor)
                guard base == .symbol(letter), let n = exponent.number?.rational, let sum = power + n else { return nil }
                power = sum
            }
            return (Simplify.multiply(times), power)
        }
        let terms = whole.isSumOfTerms ?? [whole], pieces = terms.compactMap(piece)
        guard pieces.count == terms.count, pieces.contains(where: { !$0.power.isInteger || $0.power < Rational(0) }) || form != nil else { return nil }
        if form == nil { guard pieces.count == 1 else { return nil } }
        if let form {
            // The same number of terms, and the same numbers in front where the form says them.
            let shapes = form.isSumOfTerms ?? [form]
            guard shapes.count == pieces.count else { return nil }
            var left = pieces
            for shape in shapes {
                var times: [Expr] = [], hasLetter = false, own: Rational?
                for factor in shape.factorList {
                    if factor.contains(letter) { let (base, exponent) = Simplify.asPower(factor); guard base == .symbol(letter) else { return nil }; own = Simplify.run(exponent).number?.rational; continue }
                    if !factor.symbols.isEmpty { hasLetter = true }
                    times.append(factor)
                }
                let number = Simplify.multiply(times.map(Simplify.run))
                guard let index = left.firstIndex(where: { (hasLetter || $0.times == number) && (own == nil || own == $0.power) }) else { return nil }
                left.remove(at: index)
            }
        }
        func written(_ piece: (times: Expr, power: Rational)) -> String {
            if piece.power.isZero { return Format.text(piece.times) }
            let raised = piece.power == Rational(1) ? letter : (piece.power.isInteger && piece.power.numerator > 0 ? Format.text(.power(.symbol(letter), .number(.exact(piece.power)))) : "\(letter)^(\(Format.number(.exact(piece.power))))")
            if piece.times.isOne { return raised }
            if piece.times == .minusOne { return "−" + raised }
            return (piece.times.number?.rational?.isInteger == false ? "(\(Format.text(piece.times)))" : Format.text(piece.times)) + raised
        }
        let ordered = pieces.sorted { $1.power < $0.power }
        let answer = ordered.enumerated().map { index, item -> String in
            let text = written(item)
            return index == 0 ? text : (text.hasPrefix("−") ? " − " + text.dropFirst() : " + " + text)
        }.joined()
        return Pure.told(Format.text(expr), [MathLine(.symbol(answer))], [Step("Write roots and fractions as powers", "√x is x^(1/2), and 1/xⁿ is x to the power −n."), Step("Add the powers of what's multiplied", "And take away the power of what's divided by.", [MathLine(.symbol(answer))])])
    }

    // MARK: Formulas

    /// "N = 100e^{0.2t}. Find t when N = 500", "S = a/(1 − r) when a = 12 and r = 1/3"
    static func formula(_ q: PureQuestion) -> Problem? {
        guard (1...3).contains(q.sentences.count) else { return nil }
        let value = #"[a-zA-Z](?:_\w)? ?= ?[^=,]+?"#, list = "(" + value + "(?:(?:,? and |, )" + value + ")*)"
        var rule = "", values: [String] = [], wanted: String?
        let find = #"(?:find|work out|calculate|evaluate|determine|what is)"#
        let all = q.sentences
        if all.count == 1, let m = Q.whole("(?:" + find + " (?:the value of )?)?(.+?),? (?:when|if|given that|where|for|with) " + list, all[0]) { rule = m[1]; values = [m[2]] }
        else if all.count >= 2, let m = Q.whole(find + #" (?:the )?(?:exact )?(?:value of )?([a-zA-Z])(?:,? (?:when|if|given that|where|for|with) "# + list + ")?", all.last!) {
            rule = all[0]
            wanted = m[1]
            if !m[2].isEmpty { values.append(m[2]) }
            for sentence in all.dropFirst().dropLast() { guard Q.whole(list, sentence) != nil else { return nil }; values.append(sentence) }
        } else { return nil }
        // "The formula …", "…is given by …"
        if let m = Q.whole(#"(?:(?:the |a )?formula(?: is| for .+? is)? |use (?:the formula )?)(.+)"#, rule) { rule = m[1] }
        var known: [String: Expr] = [:], order: [String] = []
        for item in values.flatMap({ $0.replacingOccurrences(of: #",? and |, "#, with: "|", options: .regularExpression).split(separator: "|") }) {
            let sides = item.split(separator: "=").map { $0.trimmingCharacters(in: .whitespaces) }
            guard sides.count == 2, sides[0].count == 1, known[sides[0]] == nil, let number = q.exactMaths(sides[1]).map(Simplify.run), number.symbols.isEmpty else { return nil }
            known[sides[0]] = number
            order.append(sides[0])
        }
        let sides = rule.split(separator: "=").map(String.init)
        guard !known.isEmpty, (1...2).contains(sides.count), let right = q.exactMaths(sides.last!) else { return nil }
        let left = sides.count == 2 ? q.exactMaths(sides[0]) : nil
        if sides.count == 2, left == nil { return nil }
        let letters = (left?.symbols ?? []).union(right.symbols), missing = letters.subtracting(known.keys)
        guard Set(known.keys).isSubset(of: letters), !right.containsTrig, !(left?.containsTrig ?? false) else { return nil }
        // (x² + 1 when x = 3 has its own working already.)
        if sides.count == 1 { guard wanted == nil, missing.isEmpty, letters.count >= 2 else { return nil } } else { guard missing.count == 1, wanted == nil || missing == [wanted!] else { return nil } }
        func put(_ expr: Expr) -> Expr { known.reduce(expr) { $0.substituting($1.key, with: $1.value) } }
        // (1.5 as it's written, and not 3/2.)
        let given = order.map { name in "\(name) = " + Format.text(known[name]!.number?.rational.map { Pure.number($0, decimals: q.usesDecimals) } ?? known[name]!) }.joined(separator: " and ")
        let question = (left.map { Format.text($0) + " = " } ?? "") + Format.text(right)
        let isDecimal = q.usesDecimals
        func shown(_ value: Expr) -> (Expr, String?) {
            if let number = value.number?.rational { let own = Pure.number(number, decimals: isDecimal); return (own, own.number?.rational?.isInteger == false ? "≈ " + Format.decimal(number.double) : nil) }
            return (value, value.evaluate().map { "≈ " + Format.decimal($0) })
        }
        guard let left else {
            let value = Simplify.run(put(right))
            guard value.evaluate() != nil else { return nil }
            let (answer, near) = shown(value)
            return Pure.told(question, [MathLine(answer)], [Step("Put the numbers in", given, [MathLine(put(right), value)])], approximation: near)
        }
        let name = missing.first!
        if left == .symbol(name) || right == .symbol(name) {
            let other = left == .symbol(name) ? right : left, value = Simplify.run(put(other))
            guard value.evaluate() != nil else { return nil }
            let (answer, near) = shown(value)
            return Pure.told(question, [MathLine(.symbol(name), answer)], [Step("Put the numbers in", given, [MathLine(.symbol(name), put(other))]), Step("Work it out", "", [MathLine(.symbol(name), answer)])], approximation: near.map { "\(name) " + $0 })
        }
        let equation = Equation(left: put(left), right: put(right))
        guard let (found, steps) = ExactEquations.exact(equation, name), !found.isEmpty else { return nil }
        let kept = q.allowed(found, for: name)
        guard !kept.isEmpty else { return nil }
        let pairs = kept.map(shown)
        let near = pairs.compactMap { $0.1.map { "\(name) " + $0 } }
        // (12 = 1.5R needs only its one division, by the number that's on the page.)
        let turned = found.count == 1 ? found[0].evaluate().flatMap { ScienceFormulas.turnedOver(name, equation.left, equation.right, $0) } : nil
        let plain = turned ?? (found.count == 1 ? GivenFormula.solve(equation.left, equation.right, name, isWanted: true).flatMap { one in one.values.count == 1 && one.values[0].evaluate().flatMap { a in found[0].evaluate().map { abs(a - $0) <= 1e-9 * max(1, abs(a)) } } == true ? one.steps : nil } : nil)
        return Pure.told(question, pairs.map { MathLine(.symbol(name), $0.0) }, [Step("Put the numbers in", given, [plain == nil && !q.usesDecimals ? MathLine(equation.left, equation.right) : MathLine(GivenFormula.shown(equation.left), GivenFormula.shown(equation.right))])] + (plain ?? steps), approximation: near.isEmpty ? nil : near.joined(separator: " or "))
    }

    /// "Given that log₃(3b + 1) − log₃(a − 2) = −1, a > 2, express b in terms of a": the logs made into one and undone, then rearranged.
    static func rearranged(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 2 || q.sentences.count == 1, let m = Q.whole(#"(?:find|express|write|give)(?: an expression for)? ([a-zA-Z]) in terms of ([a-zA-Z])(?:,? (?:when|if|given that|where) (.+))?"#, q.ask), m[1] != m[2] else { return nil }
        let text = q.sentences.count == 2 ? (m[3].isEmpty ? q.given[0] : "") : m[3]
        // (What makes the logs possible, "a > 2", is only said so that they can be taken.)
        let plain = text.replacingOccurrences(of: #",? (?:(?:where|and|for|with) )?[a-zA-Z] ?(?:>|≥) ?-?\d+(?:/\d+)?(?:,? (?:and )?[a-zA-Z] ?(?:>|≥) ?-?\d+(?:/\d+)?)?$"#, with: "", options: .regularExpression).replacingOccurrences(of: #"^solve "#, with: "", options: [.regularExpression, .caseInsensitive])
        guard plain.lowercased().contains("log") || plain.contains("ln"), let equation = q.equation(PureQuestion.withoutDecimals(plain)), equation.left.symbols.union(equation.right.symbols) == [m[1], m[2]],
              let (without, steps) = ExactEquations.withoutLogs(equation) else { return nil }
        let y = m[1], side = Simplify.expand(Simplify.run(without.left - without.right))
        guard let form = PolynomialForm(side, in: y), form.degree >= 1, form.coefficients.values.allSatisfy({ !$0.contains(y) }) else { return nil }
        var answer: Expr
        if form.degree == 1 { answer = Simplify.run(-form.coefficient(0) / form.coefficient(1)) } else {
            // (yⁿ, where it's the log of y itself that's taken: y is positive.)
            guard form.degree <= 4, (1..<form.degree).allSatisfy({ Simplify.run(form.coefficient($0)).isZero }), Parser.expression("ln(\(y))").map({ log in [equation.left, equation.right].contains { Self.has(log, in: $0) } }) == true else { return nil }
            answer = Simplify.run(.power(Simplify.run(-form.coefficient(0) / form.coefficient(form.degree)), .number(.exact(Rational.make(1, form.degree)!))))
        }
        // One fraction, where that's what it is: (a − 5)/9.
        let together = Simplify.together(answer)
        if form.degree == 1, !together.containsFunction { answer = Simplify.run(together) }
        if let other = Polynomial(Simplify.expand(answer), in: m[2]), other.degree >= 1, let under = other.coefficients.reduce(Optional(1), { sum, next in sum.flatMap { Rational.lcm($0, next.denominator) } }), under > 1 {
            answer = .multiply([Simplify.expand(Simplify.multiply([.integer(under), other.expr])), .power(.integer(under), .minusOne)])
        }
        guard !answer.contains(y) else { return nil }
        return Pure.told("\(y) in terms of \(m[2])", [MathLine(.symbol(y), answer)], steps + [Step("Make \(y) the subject", "With the logs gone, get \(y) on its own.", [MathLine(without.left, without.right), MathLine(.symbol(y), answer)])])
    }

    /// "Show that ln(2(8x² + 2x)) − ln(4x) = ln(4x + 1)", and "Given that y = 3x², show that log₃ y = 1 + 2 log₃ x"
    static func shownEqual(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count <= 2, let m = Q.whole(#"(?:show|prove) that (.+)"#, q.ask), m[1].contains("log") || m[1].contains("ln"), let claim = q.equation(PureQuestion.withoutDecimals(m[1])) else { return nil }
        var left = claim.left, right = claim.right, steps: [Step] = []
        if q.sentences.count == 2 {
            guard let known = q.equation(PureQuestion.withoutDecimals(q.given[0])), case .symbol(let y) = known.left, !known.right.contains(y), !known.right.containsFunction, claim.left.contains(y) || claim.right.contains(y) else { return nil }
            (left, right) = (left.substituting(y, with: known.right), right.substituting(y, with: known.right))
            steps.append(Step("Put in what \(y) is", "", [MathLine(claim.left, Logs.shown(left))]))
        }
        guard !left.symbols.isEmpty, left.symbols == right.symbols, let (base, a, first) = logs(left), let (other, b, second) = logs(right), Format.text(base.expr) == Format.text(other.expr), !a.isEmpty, !b.isEmpty else { return nil }
        /// What it's the log of, all in one.
        func inside(_ terms: [(times: Rational, of: Expr)], _ constant: Rational) -> Expr { .multiply(terms.map { .power($0.of, .number(.exact($0.times))) } + (constant.isZero ? [] : [.power(base.expr, .number(.exact(constant)))])) }
        let one = inside(a.map { ($0.times, $0.of) }, first), two = inside(b.map { ($0.times, $0.of) }, second)
        // (The same whatever the letters are, not just the same for some.)
        let letters = left.symbols.sorted()
        var tried = 0
        for k in 1...8 {
            let values = Dictionary(uniqueKeysWithValues: letters.enumerated().map { ($0.element, 0.37 + 1.13 * Double(k) + 0.71 * Double($0.offset) * Double(k)) })
            guard let x = one.evaluate(values), let y = two.evaluate(values), x.isFinite, y.isFinite, x > 0, y > 0 else { continue }
            guard abs(x - y) < 1e-9 * max(x, y) else { return nil }
            tried += 1
        }
        guard tried >= 4 else { return nil }
        let together = Simplify.run(one), last = Simplify.run(two)
        if a.count > 1 || a.contains(where: { $0.times != Rational(1) }) || !first.isZero { steps.append(Step("Put the left side into one log", "Adding logs multiplies what's inside, taking one away divides, and a number in front is a power.", [MathLine(Logs.shown(left), .symbol(base.text(together)))])) }
        if b.count > 1 || b.contains(where: { $0.times != Rational(1) }) || !second.isZero { steps.append(Step("Do the same to the right side", second.isZero ? "" : "\(Format.number(.exact(second))) is \(base.text(Simplify.run(.power(base.expr, .number(.exact(second))))))." , [MathLine(Logs.shown(right), .symbol(base.text(last)))])) }
        steps.append(Step("They're the same", "", [MathLine(Logs.shown(claim.left), Logs.shown(claim.right))]).hinted("Compare the two sides", "Logs with the same base are equal when what's inside is equal."))
        return Pure.told("the two sides", [MathLine(Logs.shown(claim.left), Logs.shown(claim.right))], steps)
    }

    /// "Given that 2 log₂(x + 15) − log₂ x = 6, show that x² − 34x + 225 = 0"
    static func shownAsQuadratic(_ q: PureQuestion) -> Problem? {
        // (Or all in one: "Show that the equation 2log₃ x − log₃(x + 4) = 2 can be written as x² − 9x − 36 = 0".)
        guard q.sentences.count <= 2, let m = Q.whole(#"(?:show|prove) that (?:(?:the equation )?(.+?) (?:can be (?:written|rewritten|expressed|simplified|reduced)(?: as| to| in the form)?|is equivalent to|simplifies to|reduces to) )?(?:the (?:quadratic )?equation )?(.+)"#, q.ask), let claim = q.equation(m[2]),
              m[1].isEmpty == (q.sentences.count == 2), let equation = withoutRange(m[1].isEmpty ? q.given[0] : m[1], q)?.text.flatMap({ q.equation(PureQuestion.withoutDecimals($0)) }),
              equation.left.containsFunction || equation.right.containsFunction, !claim.left.containsFunction, !claim.right.containsFunction, claim.left.symbols.union(claim.right.symbols).count == 1,
              equation.left.symbols.union(equation.right.symbols) == claim.left.symbols.union(claim.right.symbols), let x = claim.left.symbols.union(claim.right.symbols).first,
              let (without, steps) = ExactEquations.withoutLogs(equation) else { return nil }
        guard let got = Polynomial(Simplify.expand(Simplify.run(without.left - without.right)), in: x), let said = Polynomial(Simplify.expand(Simplify.run(claim.left - claim.right)), in: x), got.degree == said.degree, got.degree >= 1,
              let times = got.leading / said.leading, zip(got.coefficients, said.coefficients).allSatisfy({ pair in pair.1 * times == pair.0 }) else { return nil }
        return Pure.told("the equation without logs", [MathLine(claim.left, claim.right)], steps + [Step("Multiply out and collect", "Bring everything to one side.", [MathLine(without.left, without.right), MathLine(claim.left, claim.right)])])
    }

    private static func has(_ part: Expr, in expr: Expr) -> Bool {
        if expr == part { return true }
        switch expr {
        case .number, .symbol, .constant: return false
        case .add(let parts), .multiply(let parts): return parts.contains { has(part, in: $0) }
        case .power(let base, let exponent): return has(part, in: base) || has(part, in: exponent)
        case .function(let function, let argument):
            // (log₁₀ of the same thing as well.)
            if case .function(_, let inside) = part, function == .log, inside == argument { return true }
            return has(part, in: argument)
        }
    }

    /// "Make t the subject of P = 20e^{0.3t}": where the letter is in a power or a log, or the numbers are decimals.
    static func subject(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 1, let m = Q.whole(#"(?:make|rearrange (?:the formula )?to make) ([a-zA-Z]) the subject of (?:the )?(?:formula |equation )?(.+)"#, q.ask) ?? Q.whole(#"rearrange (?:the )?(?:formula )?(.+?) to make ([a-zA-Z]) the subject"#, q.ask).map({ [$0[0], $0[2], $0[1]] }),
              let equation = q.equation(PureQuestion.withoutDecimals(m[2])) else { return nil }
        let name = m[1], letters = equation.left.symbols.union(equation.right.symbols)
        guard letters.contains(name), letters.count >= 2, equation.left.containsFunction || equation.right.containsFunction || hasLetterPower(equation.left, name) || hasLetterPower(equation.right, name) || (q.usesDecimals && isLinear(equation, name)) else { return nil }
        guard !equation.left.containsTrig, !equation.right.containsTrig else { return nil }
        return Problem(kind: .solve([equation], unknowns: [name]), text: "", usesDecimals: false)
    }

    private static func isLinear(_ equation: Equation, _ name: String) -> Bool { PolynomialForm(Simplify.expand(Simplify.run(equation.left - equation.right)), in: name)?.degree == 1 }

    /// Whether the letter is up in a power.
    private static func hasLetterPower(_ expr: Expr, _ name: String) -> Bool {
        switch expr {
        case .number, .symbol, .constant: false
        case .add(let parts), .multiply(let parts): parts.contains { hasLetterPower($0, name) }
        case .power(let base, let exponent): exponent.contains(name) || hasLetterPower(base, name)
        case .function(_, let argument): hasLetterPower(argument, name)
        }
    }

    // MARK: Equations asked for in words

    /// An equation without the "−1 < x < 2" or "x > 1/2" said before or after it, and what that lets through. Nil if a bound can't be read.
    private static func withoutRange(_ text: String, _ q: PureQuestion) -> (text: String?, about: String?, isIn: ((Double) -> Bool)?)? {
        let end = #"(-?[\d./]+)"#, range = "(?:" + end + #" ?([<≤]) ?([a-z]) ?([<≤]) ?"# + end + #"|([a-z]) ?([<>≤≥]) ?"# + end + ")"
        guard let m = Q.whole(range + ",? and (.+)", text) ?? Q.whole(#"(.+?),? (?:and |where |for |given that |in the interval |with )?"# + range, text).map({ [$0[0]] + $0[2...] + [$0[1]] }) else { return (text, nil, nil) }
        if !m[3].isEmpty {
            guard let low = q.rational(m[1])?.double, let high = q.rational(m[5])?.double else { return nil }
            let withLow = m[2] == "≤", withHigh = m[4] == "≤"
            return (m[9], m[3], { ($0 > low + 1e-9 || (withLow && abs($0 - low) < 1e-9)) && ($0 < high - 1e-9 || (withHigh && abs($0 - high) < 1e-9)) })
        }
        guard let bound = q.rational(m[8])?.double else { return nil }
        let sign = m[7]
        return (m[9], m[6], { abs($0 - bound) < 1e-9 ? "≤≥".contains(sign) : ("<≤".contains(sign) ? $0 < bound : $0 > bound) })
    }

    /// "Given that 2 log₄(2x + 3) = 1 + log₄ x + log₄(2x − 1), x > 1/2, show that 4x² − 16x − 9 = 0. Hence solve the equation": shown, then the first equation's own answers.
    static func shownThenSolved(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 2 || q.sentences.count == 3, let m = Q.whole(#"(?:solve(?:,? for [a-z],)?(?: (?:the|this) equation)?|find (?:the )?(?:exact )?(?:values? of [a-z]|solutions?(?: (?:of|to) (?:the|this) equation)?))(?: (.+))?"#, q.ask) else { return nil }
        var first = q
        first.sentences.removeLast()
        guard let shown = shownAsQuadratic(first), let last = Q.whole(#"(?:show|prove) that (.+)"#, first.ask) else { return nil }
        let given = first.sentences.count == 2 ? first.given[0] : (Q.whole("(?:the equation )?(.+?) (?:can be|is equivalent|simplifies|reduces) .+", last[1])?[1] ?? "")
        guard let taken = withoutRange(given, q), let text = taken.text, let equation = q.equation(PureQuestion.withoutDecimals(text)), let x = equation.left.symbols.union(equation.right.symbols).first else { return nil }
        // (It's the first equation that's to be solved: one said over again has to be that one.)
        if !m[1].isEmpty { guard let again = withoutRange(m[1], q)?.text.flatMap({ q.equation(PureQuestion.withoutDecimals($0)) }), again.left == equation.left, again.right == equation.right else { return nil } }
        guard let (values, _) = ExactEquations.exact(equation, x), !values.isEmpty, case .worded(_, let lines) = shown.kind, lines.count == 1, lines[0].parts.count == 2 else { return nil }
        let kept = q.allowed(values, for: x).filter { value in taken.isIn.map { inside in value.evaluate().map(inside) ?? false } ?? true }
        guard !kept.isEmpty, let all = ExactEquations.exact(Equation(left: lines[0].parts[0], right: lines[0].parts[1]), x) else { return nil }
        let near = kept.compactMap { value in value.number?.rational?.isInteger == true ? nil : value.evaluate().map { "\(x) ≈ " + Format.decimal($0) } }
        return Pure.told(Format.text(Logs.shown(equation.left)) + " = " + Format.text(Logs.shown(equation.right)), kept.map { MathLine(.symbol(x), $0) }, shown.lead + all.steps
                         + (kept.count < all.values.count ? [Step("Keep what works in the logs", "You can only take the log of a positive number.", kept.map { MathLine(.symbol(x), $0) })] : []), approximation: near.isEmpty ? nil : near.joined(separator: " or "))
    }

    /// "Given that |2x + 1| = 5, find the two possible values of |3x − 1|": something worked out from the x that fits.
    static func valueFrom(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 2, let m = Q.whole(#"(?:find|work out|calculate|determine|write down) (?:the )?(?:(?:two|exact|possible) )*values? of (.+)"#, q.ask), q.given[0].range(of: #"\||log|ln|\^\(?[a-z]"#, options: .regularExpression) != nil,
              let wanted = q.exactMaths(m[1]), let taken = withoutRange(q.given[0], q), let text = taken.text, let equation = q.equation(PureQuestion.withoutDecimals(text)) else { return nil }
        let letters = equation.left.symbols.union(equation.right.symbols)
        guard letters.count == 1, let x = letters.first, wanted.symbols == letters, wanted != .symbol(x), !wanted.containsTrig, !equation.left.containsTrig, !equation.right.containsTrig, let (values, steps) = ExactEquations.exact(equation, x), !values.isEmpty else { return nil }
        let kept = q.allowed(values, for: x).filter { value in taken.isIn.map { inside in value.evaluate().map(inside) ?? false } ?? true }
        var found: [Expr] = []
        for value in kept {
            // (|3x − 1| with a number in is that number without its minus.)
            var result = Simplify.run(wanted.substituting(x, with: value))
            if result.number == nil, let size = result.evaluate(), abs(size - size.rounded()) < 1e-9, value.number?.rational != nil { result = .integer(Int(size.rounded())) }
            guard result.evaluate() != nil, !ExactEquations.hasDecimal(result) else { return nil }
            if !found.contains(where: { abs(($0.evaluate() ?? 0) - (result.evaluate() ?? 1)) < 1e-9 }) { found.append(result) }
        }
        guard !found.isEmpty else { return nil }
        return Pure.told(Format.text(wanted), found.map { MathLine($0) }, steps + [Step("Put \(kept.count > 1 ? "each" : "it") into \(Format.text(wanted))", "", zip(kept, found.count == kept.count ? found : kept.map { Simplify.run(wanted.substituting(x, with: $0)) }).map { MathLine(wanted.substituting(x, with: $0.0), $0.1) })])
    }

    /// "Find, to 3 significant figures, the solution of 5^x = 8", "Given that 3^{2x} = 5, find the exact value of x", "Find the real roots of …"
    static func solutions(_ q: PureQuestion) -> Problem? {
        var text: String?, name: String?
        // (A solution in the form a + ln b comes out that way.)
        let ask = q.ask.replacingOccurrences(of: #",? in the form [^,=]*(?:ln|log)[^,=]*,"#, with: "", options: .regularExpression)
        if q.sentences.count == 1, let m = Q.whole(#"(?:find|state|write down|determine|work out|calculate|obtain),? (?:all )?(?:of )?(?:the )?(?:two |three )?(?:exact )?(?:real )?(?:roots?|solutions?|values? of ([a-z]))(?: (?:of|to|for which|that satisfy|which satisfy|satisfying|such that|given that|when|if))? (?:the )?(?:equation )?(.+)"#, ask) {
            (name, text) = (m[1].isEmpty ? nil : m[1], m[2])
        } else if q.sentences.count == 2, let names = q.names(in: q.ask), names.count == 1 { (text, name) = (q.given[0], names[0]) }
        // Where it's to be solved: "Solve ln(4 − 2x) + ln(9 − 3x) = 2 ln(x + 1), −1 < x < 2", "Given that 0 < x < 4 and log₅(4 − x) − 2 log₅ x = 1, find x", "Solve, for x, …"
        var about: String?, isIn: ((Double) -> Bool)?
        if q.sentences.count == 1, text == nil, let m = Q.whole(#"solve(,? for [a-z],)?(?: the equation)? (.+)"#, q.ask) {
            guard let taken = withoutRange(m[2], q) else { return nil }
            guard !m[1].isEmpty || taken.about != nil else { return nil }
            (text, about, isIn) = taken
        } else if let given = text {
            guard let taken = withoutRange(given, q) else { return nil }
            (text, about, isIn) = taken
        }
        guard let text, let equation = q.equation(PureQuestion.withoutDecimals(text)) else { return nil }
        let letters = equation.left.symbols.union(equation.right.symbols)
        guard letters.count == 1, let x = letters.first, name == nil || name == x, about == nil || about == x, !equation.left.containsTrig, !equation.right.containsTrig else { return nil }
        guard let (values, _) = ExactEquations.exact(equation, x), !values.isEmpty else { return nil }
        let kept = q.allowed(values, for: x).filter { value in isIn.map { inside in value.evaluate().map(inside) ?? false } ?? true }
        if kept.count == values.count {
            var problem = Problem(kind: .solve([equation], unknowns: [x]), text: "Solve " + text, usesDecimals: false)
            // "f(k) = 20", where f is known: what's solved is the rule with k in it.
            if let call = Q.whole(#" ?([a-zA-Z])\(([a-z])\) ?= ?[^=]+"#, text), let function = q.functions[call[1]], equation.right.symbols.isEmpty {
                let name = "\(call[1])(\(call[2]))", isSame = call[2] == function.letter
                problem.lead = [Step("Make \(name)'s rule equal \(Format.text(equation.right))", isSame ? "\(name) is just a name for the rule, so that makes an equation to solve." : "Put \(call[2]) in place of \(function.letter) in the rule. That makes an equation to solve.",
                                     [MathLine(parts: [.symbol(name), equation.left, equation.right])])]
            }
            return problem
        }
        guard !kept.isEmpty, let steps = ExactEquations.exact(equation, x)?.steps else { return nil }
        return Pure.told(Format.text(equation.left) + " = " + Format.text(equation.right), kept.map { MathLine(.symbol(x), $0) }, steps + [Step("Keep what the question allows", "Look back at what it says about \(x).", kept.map { MathLine(.symbol(x), $0) })])
    }
}
