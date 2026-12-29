import Foundation

/// Binomial expansions: the first few terms, one term or its coefficient, a letter found from a coefficient, and where an expansion works.
enum PureBinomial {
    private typealias Q = PureQuestion

    /// So many of each power of x, up to a power where it's been cut off (nil if that's all there is).
    struct Series { var terms: [Rational: Expr]; var upTo: Rational? }

    static func problem(_ q: PureQuestion) -> Problem? {
        let lower = q.sentences.joined(separator: " ").lowercased()
        guard lower.contains("expan") || lower.contains("coefficient") || lower.contains("term") || lower.contains("binomial") else { return nil }
        return validity(q) ?? firstTerms(q) ?? oneTerm(q) ?? letter(q)
    }

    // MARK: What's expanded

    private static let of = #"(?:the )?(?:(?:binomial |series |full )?expansion of )?(?:the (?:function|expression) )?"#

    /// The expression in the letter it's expanded in: two terms to a power, on its own or multiplied by something.
    private static func expression(_ text: String, _ q: PureQuestion) -> (expr: Expr, x: String, others: Set<String>)? {
        // ("…of (1 + 2x)⁵ in ascending powers of x", "|x| < 1/4")
        let plain = text.replacingOccurrences(of: #",? (?:in ascending powers of [a-z]|for \|[^|]+\| ?< ?\S+|(?:where )?\|[^|]+\| ?< ?\S+)$"#, with: "", options: [.regularExpression, .caseInsensitive])
        guard let expr = q.exactMaths(plain).map(powersTidied), !expr.containsFunction else { return nil }
        let letters = expr.symbols
        guard let x = letters.contains("x") ? "x" : (letters.count == 1 ? letters.first : nil), hasPower(expr, x) else { return nil }
        return (expr, x, letters.subtracting([x]))
    }

    /// Its powers as plain numbers (−2, 1/2), with everything else left as it's written.
    static func powersTidied(_ expr: Expr) -> Expr {
        switch expr {
        case .number, .symbol, .constant: expr
        case .add(let parts): .add(parts.map(powersTidied))
        case .multiply(let parts): .multiply(parts.map(powersTidied))
        case .power(let base, let exponent):
            // (1/√(1 − 4x) is one power, −1/2.)
            if case .power(let inner, let other) = powersTidied(base), let a = other.number?.rational, let b = Simplify.run(exponent).number?.rational, let both = a * b { .power(inner, .number(.exact(both))) }
            // (Each bracket of ((1 + x)(1 − 2x))⁻¹ is a power of its own.)
            else if case .multiply(let parts) = powersTidied(base), Simplify.run(exponent).number?.integer != nil { powersTidied(.multiply(parts.map { .power($0, exponent) })) }
            else { .power(powersTidied(base), Simplify.run(exponent)) }
        case .function(let function, let argument): .function(function, powersTidied(argument))
        }
    }

    /// Whether some bracket with `x` in it is raised to a power.
    private static func hasPower(_ expr: Expr, _ x: String) -> Bool {
        switch expr {
        case .number, .symbol, .constant, .function: false
        case .add(let parts), .multiply(let parts): parts.contains { hasPower($0, x) }
        case .power(let base, _): (base.contains(x) && base.isSumOfTerms != nil) || hasPower(base, x)
        }
    }

    // MARK: Series

    /// The terms up to a power of x, with letters allowed in the coefficients. Nil where it has no such expansion.
    static func series(_ expr: Expr, _ x: String, upTo limit: Rational) -> Series? {
        guard expr.contains(x) else { return Series(terms: expr.isZero ? [:] : [Rational(0): expr], upTo: nil) }
        switch expr {
        case .symbol: return Series(terms: [Rational(1): .one], upTo: nil)
        case .add(let parts):
            var sum = Series(terms: [:], upTo: nil)
            for part in parts {
                guard let next = series(part, x, upTo: limit) else { return nil }
                for (power, value) in next.terms { sum.terms[power] = Simplify.expand(Simplify.run((sum.terms[power] ?? .zero) + value)) }
                sum.upTo = least(sum.upTo, next.upTo)
            }
            sum.terms = sum.terms.filter { !$0.value.isZero }
            return sum
        case .multiply(let parts):
            // (Something with x under the line first goes down before the rest comes up: (1 + x)⁵/x² needs two more powers than it seems.)
            var product = Series(terms: [Rational(0): .one], upTo: nil)
            for part in parts {
                guard let next = series(part, x, upTo: limit), let all = multiplied(product, next, limit) else { return nil }
                product = all
            }
            return product
        case .power(let base, let exponent):
            guard let power = exponent.number?.rational else { return nil }
            if base == .symbol(x) { return Series(terms: [power: .one], upTo: nil) }
            // (All of what's in the bracket, however far that goes: the 2x² of (2x² − 1/x)⁹ comes down again.)
            guard let inside = series(base, x, upTo: Rational(60)), inside.upTo == nil, !inside.terms.isEmpty else { return nil }
            if power.isInteger, power.numerator >= 0 {
                guard power.numerator <= 40 else { return nil }
                return whole(inside, power.numerator, limit)
            }
            // a(1 + u)ⁿ, for a power that never ends.
            guard let constant = inside.terms[Rational(0)], !inside.terms.keys.contains(where: { $0 < Rational(0) }) else {
                guard inside.terms.count == 1, let (only, value) = inside.terms.first, let raised = only * power else { return nil }
                return Series(terms: [raised: Simplify.run(.power(value, exponent))], upTo: nil)
            }
            if constant.symbols.isEmpty { guard let value = constant.evaluate(), value > 0 || (power.isInteger && value != 0) else { return nil } } else { return nil }
            var u = inside
            u.terms[Rational(0)] = nil
            u.terms = u.terms.mapValues { Simplify.expand(Simplify.run($0 / constant)) }
            guard let step = u.terms.keys.min(by: { $0 < $1 }) else { return nil }
            let front = Simplify.run(.power(constant, exponent))
            var sum = Series(terms: [Rational(0): .one], upTo: limit), raised = Series(terms: [Rational(0): .one], upTo: nil), times = Rational(1), j = 0
            while let reach = step * Rational(j + 1), !(limit < reach) {
                guard let top = power - Rational(j), let next = (times * top).flatMap({ $0 / Rational(j + 1) }), let more = multiplied(raised, u, limit) else { return nil }
                times = next
                raised = more
                for (place, value) in raised.terms { sum.terms[place] = Simplify.expand(Simplify.run((sum.terms[place] ?? .zero) + .number(.exact(times)) * value)) }
                j += 1
                if j > 40 { return nil }
            }
            sum.terms = sum.terms.mapValues { Simplify.expand(Simplify.run(front * $0)) }.filter { !$0.value.isZero }
            return sum
        default:
            return nil
        }
    }

    /// Everything up to a power of x for certain. (Something over x² brings later terms back down, so it may have to go further to be sure.)
    static func series(_ expr: Expr, _ x: String, reaching power: Rational) -> Series? {
        for extra in [0, 2, 6, 12] {
            guard let limit = larger(power, Rational(0)) + Rational(extra), let all = series(expr, x, upTo: limit) else { return nil }
            if all.upTo.map({ !($0 < power) }) ?? true { return all }
        }
        return nil
    }

    private static func least(_ a: Rational?, _ b: Rational?) -> Rational? {
        guard let a else { return b }
        guard let b else { return a }
        return a < b ? a : b
    }

    private static func multiplied(_ a: Series, _ b: Series, _ limit: Rational) -> Series? {
        var result: [Rational: Expr] = [:]
        let lowA = a.terms.keys.min(by: { $0 < $1 }) ?? Rational(0), lowB = b.terms.keys.min(by: { $0 < $1 }) ?? Rational(0)
        // Cut off where the first missing term of either would come in.
        var upTo: Rational?
        if let cut = a.upTo { guard let end = cut + lowB else { return nil }; upTo = end }
        if let cut = b.upTo { guard let end = cut + lowA else { return nil }; upTo = least(upTo, end) }
        var isCut = false
        for (p, value) in a.terms {
            for (r, other) in b.terms {
                guard let power = p + r else { return nil }
                // (Only what's certain to be past the end is left out: a later factor may bring it down again.)
                if let upTo, upTo < power { continue }
                if lowA.numerator >= 0, lowB.numerator >= 0, limit < power { isCut = true; continue }
                result[power] = Simplify.expand(Simplify.run((result[power] ?? .zero) + value * other))
            }
        }
        if isCut { upTo = least(upTo, limit) }
        return Series(terms: result.filter { !$0.value.isZero }, upTo: upTo)
    }

    /// A whole power, from the binomial formula where there are two terms and by multiplying where there are more.
    private static func whole(_ inside: Series, _ n: Int, _ limit: Rational) -> Series? {
        guard inside.terms.count == 2 else {
            var product = Series(terms: [Rational(0): .one], upTo: nil)
            for _ in 0..<n { guard let next = multiplied(product, inside, limit) else { return nil }; product = next }
            return product
        }
        let two = inside.terms.sorted { $0.key < $1.key }
        var result: [Rational: Expr] = [:], times = Rational(1), isCut = false
        for r in 0...n {
            if r > 0 { guard let next = (times * Rational(n - r + 1)).flatMap({ $0 / Rational(r) }) else { return nil }; times = next }
            guard let low = two[0].key * Rational(n - r), let high = two[1].key * Rational(r), let power = low + high else { return nil }
            if two[0].key.numerator >= 0, limit < power { isCut = true; continue }
            let value = Simplify.expand(Simplify.run(.multiply([.number(.exact(times)), .power(two[0].value, .integer(n - r)), .power(two[1].value, .integer(r))])))
            result[power] = Simplify.expand(Simplify.run((result[power] ?? .zero) + value))
        }
        return Series(terms: result.filter { !$0.value.isZero }, upTo: isCut ? limit : nil)
    }

    private static func ordered(_ terms: [Rational: Expr], _ x: String) -> [Expr] {
        terms.sorted { $0.key < $1.key }.map { power, value in term(value, power, x) }
    }

    private static func term(_ value: Expr, _ power: Rational, _ x: String) -> Expr {
        if value.isSumOfTerms != nil, !power.isZero { return .multiply([value, Simplify.power(.symbol(x), .number(.exact(power)))]) }
        return Simplify.multiply([value, Simplify.power(.symbol(x), .number(.exact(power)))])
    }

    // MARK: The working

    /// The power this is made of, for showing the formula with its numbers in: (a + bx)ⁿ, and whatever multiplies it.
    private static func bracket(_ expr: Expr, _ x: String) -> (base: Expr, power: Rational)? {
        switch expr {
        case .power(let base, let exponent):
            guard let power = exponent.number?.rational, base.contains(x) else { return nil }
            if base.isSumOfTerms != nil { return (base, power) }
            // 1/(1 + x)² and 1/√(1 + x): one power inside another.
            guard let (inner, times) = bracket(base, x), let all = times * power else { return nil }
            return (inner, all)
        case .multiply(let parts):
            let found = parts.compactMap { bracket($0, x) }
            return found.count == 1 ? found[0] : nil
        default: return nil
        }
    }

    /// The working for every term of (x + 2)⁵: nil for anything but a bracket of two terms in one letter.
    static func whole(_ expr: Expr) -> [Step]? {
        guard expr.symbols.count == 1, let x = expr.symbols.first, case .power(_, let exponent) = expr, let n = exponent.number?.integer, n > 0 else { return nil }
        let steps = working(expr, x, n + 1)
        return steps.isEmpty ? nil : steps + [Step("Work out each term", termHow, [MathLine(Simplify.expand(expr))])]
    }

    private static let termHow = "Raise everything in a bracket to its power, the number as well as the letter, then multiply. Watch the minus signs."

    private static func working(_ expr: Expr, _ x: String, _ shown: Int) -> [Step] {
        guard let (base, n) = bracket(expr, x), let inside = series(base, x, upTo: Rational(20)), inside.terms.count == 2 else { return [] }
        let two = inside.terms.sorted { $0.key < $1.key }
        let first = term(two[0].value, two[0].key, x), second = term(two[1].value, two[1].key, x)
        func bracketed(_ expr: Expr) -> String { Format.isAtomic(expr) ? Format.text(expr) : "(\(Format.text(expr)))" }
        let digits = Array("⁰¹²³⁴⁵⁶⁷⁸⁹")
        func raised(_ k: Int) -> String { k == 1 ? "" : String(String(k).compactMap { $0.wholeNumberValue.map { digits[$0] } }) }
        if n.isInteger, n.numerator > 0 {
            let power = n.numerator, count = min(shown, power + 1, 5)
            let parts = (0..<count).map { r -> String in
                var pieces: [String] = []
                if r > 0, r < power { pieces.append("\(String(String(power).compactMap { $0.wholeNumberValue.map { digits[$0] } }))C\(String(String(r).compactMap { $0.wholeNumberValue.map { Array("₀₁₂₃₄₅₆₇₈₉")[$0] } }))") }
                if power - r > 0, !first.isOne { pieces.append(bracketed(first) + raised(power - r)) }
                if r > 0 { pieces.append(bracketed(second) + raised(r)) }
                return pieces.isEmpty ? "1" : pieces.joined(separator: " × ")
            }
            return [Step("Use the binomial expansion", "Put a = \(Format.text(first)), b = \(Format.text(second)) and n = \(power) into the formula. (a + b)ⁿ = aⁿ + ⁿC₁aⁿ⁻¹b + ⁿC₂aⁿ⁻²b² + …", [MathLine(.symbol(parts.joined(separator: " + ") + (count <= power ? " + …" : "")))])]
        }
        // Not a whole number: 1 has to come first.
        var steps: [Step] = [], u = second
        let power = Format.number(.exact(n))
        if !first.isOne {
            u = Simplify.run(second / first)
            let front = Simplify.run(.power(first, .number(.exact(n))))
            steps.append(Step("Take \(Format.text(first)) out of the bracket", "The expansion needs a 1 in front, and what comes out has the power \(power) too.",
                              [MathLine(.power(base, .number(.exact(n))), .multiply([front, .power(.add([.one, u]), .number(.exact(n)))]))]))
        }
        guard let less = n - Rational(1), let lesser = n - Rational(2) else { return steps }
        let a = bracketed(.number(.exact(n))), b = bracketed(.number(.exact(less))), c = bracketed(.number(.exact(lesser))), v = bracketed(u)
        let sum = ["1", "\(a)\(v)", "\(a)\(b)/2 × \(v)²", "\(a)\(b)\(c)/6 × \(v)³"].prefix(max(2, min(shown, 4))).joined(separator: " + ")
        steps.append(Step("Use the expansion of (1 + u)ⁿ", "Put u = \(Format.text(u)) and n = \(power) into the formula. (1 + u)ⁿ = 1 + nu + n(n − 1)/2! u² + n(n − 1)(n − 2)/3! u³ + …", [MathLine(.symbol(sum + " + …"))]))
        return steps
    }

    // MARK: The first few terms

    private static let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6]

    private static func firstTerms(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 1, let (expr, x, found) = expanded(q.ask, q) else { return nil }
        let terms = ordered(found.terms, x)
        let answer: Expr = terms.count == 1 ? terms[0] : .add(terms)
        let steps = working(expr, x, terms.count) + [Step("Work out each term", termHow, terms.map { MathLine($0) })]
        return Pure.told("the expansion of \(Format.text(expr))", [MathLine(answer)], steps, note: isEndless(expr, x) ? valid(expr, x).map { "It works for \($0.text)." } : nil)
    }

    /// "Find the first 3 terms of (1 − x/2)⁸. Use your expansion to estimate 0.995⁸": the x that makes the bracket the number, put into the terms.
    static func estimate(_ q: PureQuestion) -> Problem? {
        let about = #"(?:find|estimate|obtain|calculate|work out|approximate|deduce)(?: (?:an?|the))?(?: (?:approximation|estimate|approximate value|value))?(?: (?:for|to|of))?(?: the value of)? "#, use = #"(?:use|using) (?:your |the |this )?(?:expansion|answer|series|result|first \w+ terms)(?: (?:in|from|to) (?:part )?\(?[a-z]\)?)?"#
        var wantedText = "", given = q.given.first ?? "", stated: Rational?
        let number = #"([a-z]) ?= ?(-?[\d./]+)"#
        // ("By substituting x = 1/100 into your expansion, find …" may have come apart at its comma.)
        var sentences = q.sentences
        if sentences.count == 3, sentences[1].range(of: #"^(?:by )?(?:substituting|using|use|letting|taking|putting|setting)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { sentences = [sentences[0], sentences[1] + ", " + sentences[2]] }
        let ask = sentences.last!
        if sentences.count == 2, let m = Q.whole(#"(?:by using (?:a suitable|an appropriate) value (?:of|for) [a-z],? )?"# + use + #"(?: with a suitable value (?:of|for) [a-z])?,? (?:to )?"# + about + "(.+)", ask) { wantedText = m[1] }
        // "By substituting x = 1/100 into your expansion, find an approximation to √23"
        else if sentences.count == 2, let m = Q.whole("(?:by )?(?:substituting|substitute|using|use|letting|taking|putting|setting) " + number + #"(?: (?:in|into|to|with) (?:your |the |this )?(?:expansion|answer|series|result))?,? (?:to |and )?"# + about + "(.+)", ask) ?? Q.whole(use + " (?:with|when|and) " + number + ",? (?:to )?" + about + "(.+)", ask) {
            (stated, wantedText) = (q.exactMaths(m[2]).flatMap { Simplify.run($0).number?.rational }, m[3])
            guard stated != nil else { return nil }
        // All in one: "Use the first three terms of the expansion of (1 − x)^(1/2) with x = 0.02 to estimate √0.98"
        } else if sentences.count == 1, let m = Q.whole(#"(?:use|using) (the first (?:\d+|\w+) terms (?:of|in) .+?),? (?:with|when|and) "# + number + ",? (?:to )?" + about + "(.+)", ask) {
            (given, stated, wantedText) = ("find " + m[1], q.exactMaths(m[3]).flatMap { Simplify.run($0).number?.rational }, m[4])
            guard stated != nil else { return nil }
        } else { return nil }
        guard let (expr, x, found) = expanded(given, q), case .power(let base, let power) = expr, let n = power.number?.rational, !n.isZero, let line = Polynomial(Simplify.expand(Simplify.run(base)), in: x), line.degree == 1,
              let target = q.exactMaths(wantedText), target.symbols.isEmpty else { return nil }
        var value = Rational(0), scale = Rational(1)
        if let stated {
            // What the bracket comes to with that x, and how many of it the number wanted is: √1.08 is 3/5 of √3.
            let root = n.denominator
            guard root <= 4, let inside = (line.leading * stated).flatMap({ $0 + line.coefficient(0) }), inside > Rational(0), abs((line.leading.double * stated.double) / line.coefficient(0).double) < 1,
                  let bracket = inside.power(n.numerator), let all = Simplify.run(.power(target, .integer(root))).number?.rational, all > Rational(0), let times = all / bracket,
                  let top = Rational.exactRoot(times.numerator, root), let under = Rational.exactRoot(times.denominator, root), let found = Rational.make(top, under) else { return nil }
            (value, scale) = (stated, found)
        } else {
            guard n.isInteger, n.numerator > 0, case .power(let wanted, let raised) = target, Simplify.run(raised).number?.rational == n, let number = Simplify.run(wanted).number?.rational,
                  let made = (number - line.coefficient(0)).flatMap({ $0 / line.leading }), abs(made.double) < 0.2 else { return nil }
            value = made
        }
        var total = Rational(0), parts: [Expr] = []
        for (power, times) in found.terms.sorted(by: { $0.key < $1.key }) {
            guard power.isInteger, let size = times.number?.rational, let raised = value.power(power.numerator), let part = size * raised, let next = total + part else { return nil }
            total = next
            parts.append(Pure.number(part, decimals: true))
        }
        guard let answer = total * scale, let exact = target.evaluate(), abs(answer.double - exact) < abs(exact) * 0.05 else { return nil }
        let near = Format.decimal(total.double), shown = q.rounded(answer.double) ?? Format.decimal(answer.double), inside = line.leading.double * value.double + line.coefficient(0).double
        var steps = [
            stated == nil ? Step("Find the \(x) that makes it", "The bracket has to be \(Format.decimal(inside)).", [MathLine(line.expr, .number(.real(inside))), MathLine(.symbol(x), .number(.real(value.double)))])
                : Step("See what the bracket comes to", "Put the value of \(x) into it.", [MathLine(line.expr, .number(.real(inside)))]),
            Step("Work out the expansion", "Use the binomial expansion, as far as the terms you're asked for.", [MathLine(.add(ordered(found.terms, x)))]),
            Step("Put \(x) = \(Format.decimal(value.double)) into it", "", [MathLine(.add(parts), .symbol(near))])]
        if scale != Rational(1) { steps.append(Step("Turn it into what's wanted", "\(Format.text(target)) is \(Format.number(.exact(scale))) times \(Format.text(.power(.number(.real(inside)), power))).", [MathLine(.symbol("\(Format.number(.exact(scale))) × \(near)"), .symbol(shown), relation: "≈")])) }
        return Pure.told("an estimate for \(Format.text(target))", [MathLine(.symbol(shown), relation: "≈")], steps)
    }

    /// "Express f(x) in partial fractions. Hence find the expansion of f(x), up to and including the term in x²": both, one after the other. And "f(x) = …. Find the expansion of f(x)".
    static func named(_ q: PureQuestion) -> Problem? {
        var sentences = q.sentences
        guard sentences.count >= 2, sentences.count <= 3, sentences.last!.lowercased().contains("expan") else { return nil }
        if let m = Q.whole(#"([a-zA-Z])\(x\) ?[=≡] ?(.+)"#, sentences[0]) {
            guard sentences.dropFirst().contains(where: { $0.contains(m[1] + "(x)") }) else { return nil }
            sentences = sentences.dropFirst().map { $0.replacingOccurrences(of: "(?<![A-Za-z])" + m[1] + #"\(x\)"#, with: NSRegularExpression.escapedTemplate(for: "(" + m[2].replacingOccurrences(of: #",? ?\|x\| ?< ?\S+$"#, with: "", options: .regularExpression) + ")"), options: .regularExpression) }
        }
        guard let (expr, x, found) = expanded(sentences.last!, q) else { return nil }
        let terms = ordered(found.terms, x), answer: Expr = terms.count == 1 ? terms[0] : .add(terms)
        let last = working(expr, x, terms.count) + [Step("Work out each term", termHow, terms.map { MathLine($0) })], note = isEndless(expr, x) ? valid(expr, x).map { "It works for \($0.text)." } : nil
        if sentences.count == 1 { return Pure.told("the expansion of \(Format.text(expr))", [MathLine(answer)], last, note: note) }
        guard sentences.count == 2, let whole = PurePolynomials.askedInPartialFractions(sentences[0], q), let split = PurePolynomials.partial(whole), case .worded(_, let lines) = split.kind, lines.count == 1, let sum = lines[0].parts.last,
              let parts = sum.isSumOfTerms else { return nil }
        // (The same fraction in both, or the one doesn't come from the other.)
        guard let a = expr.substituting(x, with: .number(.real(0.137))).evaluate(), let b = whole.substituting(x, with: .number(.real(0.137))).evaluate(), abs(a - b) < 1e-9 * max(1, abs(a)) else { return nil }
        var steps = split.lead
        for part in parts where part.contains(x) {
            guard let one = series(part, x, upTo: found.terms.keys.max(by: { $0 < $1 }) ?? Rational(2)) else { return nil }
            steps.append(Step("Expand \(Format.text(part))", "Write the bottom as a bracket to a negative power, and use the binomial expansion.", [MathLine(.add(ordered(one.terms, x)))]))
        }
        steps.append(Step("Add them together", "Collect the terms with the same power of \(x).", [MathLine(answer)]))
        return Pure.told("the partial fractions and the expansion", [MathLine(sum, answer, relation: "≈")], steps, note: note)
    }

    /// "The first three terms in the expansion of (1 + ax)ⁿ are 1 − 6x + 27x². Find a and n": two coefficients, and two letters.
    static func fromTerms(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 2, let wanted = q.names(in: q.ask), wanted.count <= 2 else { return nil }
        let given = q.given[0].replacingOccurrences(of: #",? ?\bin ascending powers of [a-z]\b,?"#, with: "", options: .regularExpression).replacingOccurrences(of: #"[-+,]? ?\.\.\.$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        guard let m = Q.whole(#"the first (?:three|3) (?:non-zero )?terms (?:of|in) (?:the )?(?:(?:binomial |series )?expansion of )?(.+?) are (.+)"#, given) ?? Q.whole(#"(?:the (?:binomial |series )?expansion of )?(\(1 ?[-+][^()]+\)\^\(?[a-z]\)?) ?(?:=|≡|≈|is) ?(1 ?[-+].+)"#, given),
              case .power(let base, .symbol(let n))? = q.exactMaths(m[1]) else { return nil }
        let letters = base.symbols.subtracting([n])
        guard letters.count == 2, letters.contains("x"), let a = letters.first(where: { $0 != "x" }), Set(wanted).isSubset(of: [a, n]), let line = PolynomialForm(Simplify.run(base), in: "x"), line.degree == 1, line.coefficient(0).isOne,
              let inner = PolynomialForm(line.coefficient(1), in: a), inner.degree == 1, Simplify.run(inner.coefficient(0)).isZero, let scale = inner.coefficient(1).number?.rational else { return nil }
        // "1, −6x and 27x²", or added up
        let terms = m[2].contains(",") ? m[2].replacingOccurrences(of: #",? and |, ?"#, with: " | ", options: .regularExpression).components(separatedBy: " | ").map { "(\($0))" }.joined(separator: " + ") : m[2]
        guard let sum = q.exactMaths(terms), let found = Polynomial(Simplify.expand(Simplify.run(sum)), in: "x"), found.degree == 2, found.coefficient(0) == Rational(1) else { return nil }
        let one = found.coefficient(1), two = found.coefficient(2)
        guard !one.isZero, let square = one * one, let twice = two * Rational(2), let under = square - twice, !under.isZero, let power = square / under, !power.isZero, power != Rational(1), let slope = (one / power).flatMap({ $0 / scale }) else { return nil }
        func number(_ value: Rational) -> Expr { .number(.exact(value)) }
        let answers = wanted.map { MathLine(.symbol($0), number($0 == n ? power : slope)) }
        let u = Format.text(line.coefficient(1))
        guard wanted.allSatisfy({ !q.allowed([number($0 == n ? power : slope)], for: $0).isEmpty }) else { return nil }
        return Pure.told(wanted.joined(separator: " and "), Pure.together(answers), [
            Step("Write the coefficients with \(a) and \(n)", "The expansion starts 1 + \(n)(\(u)x) + \(n)(\(n) − 1)/2 (\(u)x)².", [MathLine(.symbol("\(n)(\(u))"), number(one)), MathLine(.symbol("\(n)(\(n) − 1)/2 × (\(u))²"), number(two))]),
            Step("Put \(u) = \(Format.text(number(one)))/\(n) into the second", "", [MathLine(.symbol("\(Format.text(number(square)))(\(n) − 1)/(2\(n))"), number(two)), MathLine(.symbol(n), number(power))]),
            Step("Then find \(a)", "Put \(n) into the first coefficient.", [MathLine(.symbol(a), number(slope))])])
    }

    /// The first terms asked for, and what they're the expansion of.
    private static func expanded(_ asked: String, _ q: PureQuestion) -> (expr: Expr, x: String, found: Series)? {
        var ask = asked.replacingOccurrences(of: #",? (?:where |for |given that |if |when |valid for )?\|[^|]+\| ?< ?\S+$"#, with: "", options: [.regularExpression, .caseInsensitive])
        // ("in ascending powers of x" can stand anywhere: "Find the first 3 terms of the binomial expansion, in ascending powers of x, of …")
        let order = #"(?i),? ?\bin (?:ascending|increasing) powers of [a-z]\b,?"#
        if ask.range(of: #"^(?:expand|find the (?:binomial )?expansion of) [^,]+,? in (?:ascending|increasing) powers of [a-z]$"#, options: [.regularExpression, .caseInsensitive]) == nil {
            ask = ask.replacingOccurrences(of: order, with: " ", options: .regularExpression).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        }
        let start = #"(?:find|write down|work out|obtain|determine|calculate|state|expand|give|show that)"#
        let number = #"(\d+|two|three|four|five|six)"#, powers = #"(?:,? in (?:ascending|increasing) powers of [a-z],?)?"#
        let until = #",? (?:up to(?: and including)?|as far as|to|until|including terms up to(?: and including)?) (?:the |and including the )?(?:term(?:s)? (?:in|containing|involving) )?([a-z])(?:\^\((\d+)\))?(?: term)?"#
        var text = "", count: Int?, limit: Rational?
        func word(_ text: String) -> Int? { counts[text.lowercased()] ?? Int(text) }
        if let m = Q.whole(start + " the first " + number + #" (?:non-zero )?terms,?"# + powers + #",? (?:of|in) "# + of + "(.+?)" + powers, ask) {
            (count, text) = (word(m[1]), m[2])
        } else if let m = Q.whole(#"(?:find |write down |obtain )?(?:expand |the (?:binomial |series )?expansion of )(.+?)"# + powers + #",? (?:giving|finding|writing down|stating|and (?:write down|find|give|state)) the first "# + number + #" (?:non-zero )?terms(?: only)?"# + powers, ask) {
            (text, count) = (m[1], word(m[2]))
        } else if let m = Q.whole(start + #" (?:the )?"# + powers + of + "(.+?)" + powers + until, ask) ?? Q.whole(start + " " + of + "(.+?)" + until + powers, ask) {
            (text, limit) = (m[1], m[3].isEmpty ? Rational(1) : Int(m[3]).map { Rational($0) })
            guard text.contains(m[2]) else { return nil }
        } else if let m = Q.whole(#"(?:expand|find the (?:binomial )?expansion of) (.+?),? in (?:ascending|increasing) powers of [a-z]"#, ask) {
            text = m[1]
        } else { return nil }
        guard let (expr, x, others) = expression(text, q), others.isEmpty || others.count <= 2 else { return nil }
        var found: Series?
        if let count {
            guard count >= 1, count <= 8 else { return nil }
            // Further and further, until there are enough.
            for reach in stride(from: count - 1, through: 24, by: 1) {
                guard let tried = series(expr, x, upTo: Rational(reach)) else { return nil }
                if tried.upTo == nil || tried.terms.keys.filter({ !(tried.upTo! < $0) }).count >= count { found = tried; break }
            }
            guard let all = found, all.terms.count >= count else { return nil }
            let kept = all.terms.sorted { $0.key < $1.key }.prefix(count)
            found = Series(terms: Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) }), upTo: all.upTo)
        } else if let limit {
            guard limit.numerator <= 12, let all = series(expr, x, reaching: limit) else { return nil }
            found = Series(terms: all.terms.filter { !(limit < $0.key) }, upTo: all.upTo)
        } else {
            guard let all = series(expr, x, upTo: Rational(40)), all.upTo == nil, all.terms.count <= 12 else { return nil }
            found = all
        }
        guard let found, found.terms.count >= 1, !found.terms.values.contains(where: ExactEquations.hasDecimal) else { return nil }
        return (expr, x, found)
    }

    private static func isEndless(_ expr: Expr, _ x: String) -> Bool { bracket(expr, x).map { !$0.power.isInteger || $0.power.numerator < 0 } ?? false }

    // MARK: One term

    /// Which power of x is wanted: "x³", "x", or 0 for the constant term.
    private static func oneTerm(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 1 else { return nil }
        let start = #"(?:find|write down|work out|obtain|determine|calculate|state|what is|give)"#
        let inside = #",? (?:in|of) "# + of + "(.+)"
        var text = "", power = Rational(0), isCoefficient = true, name = ""
        if let m = Q.whole(start + #" (?:the value of )?the (coefficient of|term in|term containing|term involving|term with) (?:the )?(?:term (?:in )?)?([a-z])(?:\^\((-?\d+)\))?(?: term)?"# + inside, q.ask) {
            isCoefficient = m[1].lowercased() == "coefficient of"
            power = m[3].isEmpty ? Rational(1) : Rational(Int(m[3])!)
            text = m[4]
            guard text.contains(m[2]) else { return nil }
            name = m[2]
        } else if let m = Q.whole(start + #" (?:the value of )?the (?:constant term|term (?:which is |that is )?independent of ([a-z])|term without [a-z])"# + inside, q.ask) {
            text = m[2]
        } else { return nil }
        guard let (expr, x, others) = expression(text, q), others.isEmpty, name.isEmpty || name == x else { return nil }
        // (Powers of x that come down again need terms from past the one that's wanted.)
        guard let all = series(expr, x, reaching: power) else { return nil }
        let value = all.terms[power] ?? .zero
        guard value.symbols.isEmpty, !ExactEquations.hasDecimal(value) else { return nil }
        let steps = working(expr, x, 4) + oneTermWorking(expr, x, power, value)
        if isCoefficient || power.isZero {
            guard let number = value.number?.rational else { return Pure.told("the coefficient of \(Format.text(term(.one, power, x)))", [MathLine(value)], steps, approximation: value.evaluate().map { "≈ " + Format.decimal($0) }) }
            return Pure.told(power.isZero ? "the constant term" : "the coefficient of \(Format.text(term(.one, power, x)))", nil, number, steps)
        }
        return Pure.told("the term in \(Format.text(term(.one, power, x)))", [MathLine(term(value, power, x))], steps)
    }

    private static func larger(_ a: Rational, _ b: Rational) -> Rational { a < b ? b : a }

    /// Which piece of the expansion gives the term: ⁷C₃ × 2⁴ × (5x)³.
    private static func oneTermWorking(_ expr: Expr, _ x: String, _ power: Rational, _ value: Expr) -> [Step] {
        let result = MathLine(term(value, power, x))
        guard case .power(let base, let exponent) = expr, let n = exponent.number?.integer, n > 0, let two = series(base, x, upTo: Rational(20))?.terms.sorted(by: { $0.key < $1.key }), two.count == 2 else {
            return [Step("Collect what goes with \(power.isZero ? "no \(x)" : Format.text(term(.one, power, x)))", power.isZero ? "Pick out every pair that multiplies to a plain number." : "Pick out every pair that multiplies to that power.", [result])]
        }
        let first = term(two[0].value, two[0].key, x), second = term(two[1].value, two[1].key, x)
        guard let r = (0...n).first(where: { r in (two[0].key * Rational(n - r)).flatMap { low in (two[1].key * Rational(r)).flatMap { low + $0 } } == power }), let ways = choose(n, r) else { return [Step("Work it out", "", [result])] }
        return [Step("Pick out the term with \(power.isZero ? "no \(x) left" : Format.text(term(.one, power, x)))", "It's the one with \(Format.text(second)) to the power \(r): there are \(ways) ways of choosing it.",
                     [MathLine(.multiply([.integer(ways), .power(first, .integer(n - r)), .power(second, .integer(r))]), result.parts[0])])
            .hinted(nil, "Every term is ⁿCᵣ × (first part)ⁿ⁻ʳ × (second part)ʳ. Choose the r that gives the power of \(x) you want.")]
    }

    static func choose(_ n: Int, _ r: Int) -> Int? {
        guard r >= 0, r <= n else { return nil }
        var result = Rational(1)
        for k in 0..<min(r, n - r) { guard let next = (result * Rational(n - k)).flatMap({ $0 / Rational(k + 1) }) else { return nil }; result = next }
        return result.isInteger ? result.numerator : nil
    }

    // MARK: A letter from a coefficient

    /// "The coefficient of x² in the expansion of (1 + kx)⁶ is 60. Given that k is positive, find k."
    private static func letter(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count >= 2, let wanted = q.names(in: q.ask), wanted.count == 1 else { return nil }
        let name = wanted[0]
        var expansion: String?, claims: [String] = [], ready: (expr: Expr, x: String, found: Series)?
        for sentence in q.given {
            // "Find the first 3 terms of the expansion of (2 + kx)⁷. Given that the coefficient of x² is 6 times the coefficient of x, find k"
            if ready == nil, claims.isEmpty, q.sentences.count == 3, let first = expanded(sentence, q), first.expr.symbols.subtracting([first.x]) == [name] { ready = first; continue }
            let sentence = ready == nil ? sentence : sentence.replacingOccurrences(of: #",? in (?:this|the|your) expansion\b(?! of)"#, with: "", options: .regularExpression)
            // "In the expansion of (1 + kx)⁶, the coefficient of x² is 60"
            if let m = Q.whole(#"in (?:the )?(?:(?:binomial |series )?expansion of )?(.+?)(?:,? in ascending powers of [a-z])?,? (the (?:coefficient|constant|term).+)"#, sentence) { expansion = m[1]; claims.append(m[2]) } else { claims.append(sentence) }
        }
        guard claims.count == 1 else { return nil }
        let which = #"the (?:coefficients? of ([a-z])(?:\^\((\d+)\))?|constant term|term independent of [a-z])"#
        var left: (Rational, String)?, right: (Rational, Rational)?, value: Expr?, text = expansion
        func power(_ letter: String, _ raised: String) -> Rational { letter.isEmpty ? Rational(0) : (raised.isEmpty ? Rational(1) : Rational(Int(raised)!)) }
        let given = claims[0]
        let times = #"(equal to|the same as|(?:\d+|twice|double|three|four|five|six|ten|half)(?: times)?)"#
        if let m = Q.whole(which + #"(?:,? (?:in|of) "# + of + #"(.+?))? is "# + times + " " + which + "(?:,? (?:in|of) " + of + "(.+?))?", given) {
            left = (power(m[1], m[2]), m[1])
            let words = ["twice": 2, "double": 2, "three": 3, "four": 4, "five": 5, "six": 6, "ten": 10], first = m[4].lowercased().replacingOccurrences(of: " times", with: "")
            let factor = ["equal to", "the same as"].contains(first) ? Rational(1) : (first == "half" ? Rational.make(1, 2) : (words[first] ?? Int(first)).map { Rational($0) })
            guard let factor else { return nil }
            right = (power(m[5], m[6]), factor)
            if !m[3].isEmpty { text = m[3] } else if !m[7].isEmpty { text = m[7] }
        } else if let m = Q.whole(which + #"(?:,? (?:in|of) "# + of + #"(.+?))? is (?:equal to )?(.+)"#, given), let number = q.exactMaths(m[4]), number.symbols.isSubset(of: [name]) {
            left = (power(m[1], m[2]), m[1])
            value = number
            if !m[3].isEmpty { text = m[3] }
        }
        guard let left, let text = text ?? (ready == nil ? nil : "") else { return nil }
        guard ready == nil || text.isEmpty else { return nil }
        let plain = text.replacingOccurrences(of: #",? in ascending powers of [a-z]$"#, with: "", options: .regularExpression)
        // The power itself may be the letter: (1 + x)ⁿ.
        if let m = Q.whole(#"\((.+)\)\^\(?([a-z])\)?"#, plain), m[2] == name, right == nil, let value, let inside = q.exactMaths(m[1]), !inside.contains(name) {
            guard let x = inside.symbols.count == 1 ? inside.symbols.first : nil, let two = series(inside, x, upTo: Rational(20))?.terms, two.count == 2, two[Rational(0)]?.isOne == true, let k = two[Rational(1)], left.0.isInteger, (1...4).contains(left.0.numerator) else { return nil }
            let r = left.0.numerator
            let ways = Expr.multiply((0..<r).map { $0 == 0 ? .symbol(name) : .add([.symbol(name), .integer(-$0)]) } + [.fraction(1, (1...r).reduce(1, *))])
            let equation = Equation(left: Simplify.expand(.multiply([ways, .power(k, .integer(r))])), right: value)
            guard let (values, steps) = ExactEquations.exact(equation, name) else { return nil }
            let kept = values.filter { $0.number?.integer.map { $0 >= r } ?? false }
            guard kept.count == 1 else { return nil }
            return Pure.told(name, [MathLine(.symbol(name), kept[0])], [Step("Write the coefficient with \(name) in it", "There are n(n − 1)… ways over \(r)! of choosing \(r) of the brackets.", [MathLine(.multiply([ways, .power(k, .integer(r))]), value)])] + steps
                             + (kept.count < values.count ? [Step("Keep the one that can be a power", "\(name) counts brackets, so it's a positive whole number.", [MathLine(.symbol(name), kept[0])])] : []))
        }
        guard let (expr, x, others) = ready.map({ ($0.expr, $0.x, [name]) }) ?? expression(plain, q), others == [name], left.1.isEmpty || left.1 == x else { return nil }
        let furthest = larger(left.0, right?.0 ?? Rational(0))
        guard let all = series(expr, x, reaching: furthest) else { return nil }
        let mine = all.terms[left.0] ?? .zero
        let other = right.map { Simplify.expand(Simplify.run(.number(.exact($0.1)) * (all.terms[$0.0] ?? .zero))) } ?? value!
        guard mine.contains(name) || other.contains(name), let (values, inner) = ExactEquations.exact(Equation(left: mine, right: other), name), !values.isEmpty else { return nil }
        // (With nothing left of the x the question has gone: k = 0 is only an answer where that's allowed.)
        let kept = q.allowed(values, for: name).filter { right == nil || !$0.isZero }
        guard !kept.isEmpty else { return nil }
        var steps = working(expr, x, 4)
        steps.append(Step("Write down what the question says", right == nil ? "The coefficient of \(Format.text(term(.one, left.0, x))) is \(Format.text(mine))." : "", [MathLine(mine, other)])
            .hinted("Turn what you're told into an equation", right == nil ? "Put the coefficient of \(Format.text(term(.one, left.0, x))) from your expansion equal to the value in the question." : "Take the two coefficients from your expansion, and link them as the question says."))
        steps += inner
        if kept.count < values.count { steps.append(Step("Keep what the question allows", "Look back at what it says about \(name).", kept.map { MathLine(.symbol(name), $0) })) }
        let decimals = kept.compactMap { value in value.number?.rational?.isInteger == true ? nil : value.evaluate().map { "\(name) ≈ " + Format.decimal($0) } }
        return Pure.told(name, kept.map { MathLine(.symbol(name), $0) }, steps, approximation: decimals.isEmpty ? nil : decimals.joined(separator: " or "),
                         note: ready.map { "The expansion starts \(Format.text(.add(ordered($0.found.terms, x))))." })
    }

    // MARK: Where it works

    /// |x| < 1/3, for a power that isn't a positive whole number. (Several brackets: the tightest of them.)
    private static func valid(_ expr: Expr, _ x: String) -> MathLine? {
        var least: Rational?, isFine = true
        func look(_ expr: Expr) {
            switch expr {
            case .add(let parts), .multiply(let parts): parts.forEach(look)
            case .power(let base, let exponent):
                guard base.contains(x), base != .symbol(x) else { return }
                guard let n = exponent.number?.rational else { isFine = false; return }
                if case .power = base { look(base); return }
                if n.isInteger, n.numerator >= 0 { look(base); return }
                guard let line = Polynomial(Simplify.expand(base), in: x), line.degree >= 1, line.coefficients.filter({ !$0.isZero }).count == 2, !line.coefficient(0).isZero, let size = line.coefficient(0) / line.leading else { isFine = false; return }
                let positive = size < Rational(0) ? size.negated : size
                guard line.degree == 1 || positive == Rational(1) else { isFine = false; return }
                if least == nil || positive < least! { least = positive }
            default: break
            }
        }
        look(expr)
        guard isFine, let least else { return nil }
        return MathLine(.function(.abs, .symbol(x)), .number(.exact(least)), relation: "<")
    }

    private static func validity(_ q: PureQuestion) -> Problem? {
        guard q.ask.lowercased().contains("valid") || q.ask.lowercased().contains("converge") else { return nil }
        let start = #"(?:find|state|write down|give|determine|what is|for what|for which) (?:the )?(?:set of |range of )?(?:values?|range) (?:of (?:values of )?)?([a-z])(?: is| for which)?(?: is)? "#
        let expansion = #"(?:the|this|your) (?:binomial |series )?expansion(?: of (.+?))? (?:is )?(?:valid|converges)"#
        var text: String?
        if q.sentences.count == 1, let m = Q.whole(start + expansion, q.ask) { text = m[2] }
        guard let text, let expr = q.exactMaths(text).map(powersTidied), expr.symbols.count == 1, let x = expr.symbols.first, let answer = valid(expr, x), let (base, _) = bracket(expr, x) else { return nil }
        guard let two = series(base, x, upTo: Rational(9))?.terms, let first = two[Rational(0)], let (power, value) = two.first(where: { !$0.key.isZero }) else { return nil }
        let u = Simplify.run(term(value, power, x) / first)
        return Pure.told("where the expansion works", [answer], [Step("Write it as (1 + u)ⁿ", first.isOne ? "u is what comes after the 1." : "Take \(Format.text(first)) out of the bracket first. Then u is what comes after the 1.", [MathLine(.symbol("u"), u)]),
                                                                  Step("Use |u| < 1", "An expansion that never ends only works when u is between −1 and 1.", [MathLine(.function(.abs, u), .one, relation: "<"), answer])])
    }
}
