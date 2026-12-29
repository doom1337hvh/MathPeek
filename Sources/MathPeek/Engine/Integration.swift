import Foundation

/// Integrals, by the methods taught at A level: the standard forms, trig identities, a function
/// beside its own derivative, partial fractions, substitution and parts. Whatever comes out is
/// differentiated and compared with what went in, and a definite integral is added up in slices
/// too, so a slip in a rule shows nothing rather than a wrong answer.
/// (Angles are in radians throughout: the caller sets that.)
enum Integration {
    typealias Found = (result: Expr, steps: [Step])

    // MARK: Indefinite

    /// An antiderivative (without its + C) and the working, or nil.
    static func antiderivative(_ f: Expr, _ x: String) -> Found? {
        let f = Simplify.run(f)
        guard let found = find(f, x, 0) else { return nil }
        let result = tidyLogs(found.result)
        guard isDerivative(result, of: f, x) else { return nil }
        return (result, finished(working(f, x, (found.steps.isEmpty ? result : found.result, found.steps)), found.result, result))
    }

    /// The last line with its logs tidied, as the answer has them.
    private static func finished(_ steps: [Step], _ raw: Expr, _ result: Expr) -> [Step] {
        guard raw != result, let last = steps.last?.lines.last, last.parts.count == 2, last.parts[1] == raw else { return steps }
        var steps = steps
        steps[steps.count - 1].lines[steps[steps.count - 1].lines.count - 1] = MathLine(last.parts[0], result, relation: last.relation)
        return steps
    }

    /// Whether F differentiates to f, tried at places all along the line.
    static func isDerivative(_ F: Expr, of f: Expr, _ x: String) -> Bool {
        let slope = Calculus.derivative(F, x)
        var values: [String: Double] = [:]
        for (index, letter) in F.symbols.union(f.symbols).subtracting([x]).sorted().enumerated() { values[letter] = 1.3 + 0.47 * Double(index) }
        var agreed = 0
        for place in [0.057, 0.31, 0.77, 1.23, 1.9, 2.6, 3.7, 5.3, 8.1, 12.7, 31.3, -0.13, -0.43, -1.17, -2.3, -4.9, -9.6] {
            values[x] = place
            guard let a = slope.evaluate(values), let b = f.evaluate(values), abs(a) < 1e9, abs(b) < 1e9 else { continue }
            guard abs(a - b) <= 1e-6 * max(1, abs(a), abs(b)) else { return false }
            agreed += 1
        }
        return agreed >= 2
    }

    // MARK: The working in words

    /// What a term integrated in one go goes by. A sine or cosine has the powers of each: sec² θ is (0, −2).
    private enum Rule: Hashable { case number, power, log, same, base, bracket, bracketLog, trig(Int, Int), inverseSine, inverseTangent, overQuadratic, other }

    private static func rule(_ term: Expr, _ x: String) -> (rule: Rule, inside: Expr?) {
        guard term.contains(x) else { return (.number, nil) }
        let core = Calculus.apart(term, x).core
        switch core {
        case .symbol: return (.power, nil)
        case .power(let base, let n) where !n.contains(x):
            if base == .symbol(x) { return (n == .minusOne ? .log : .power, nil) }
            if linear(base, x) != nil { return (n == .minusOne ? .bracketLog : .bracket, base) }
            if n == .fraction(-1, 2), rootOfSquares(base, n, x) != nil { return (.inverseSine, nil) }
            if n == .minusOne, let bottom = Polynomial(base, in: x), bottom.degree == 2 { return (.inverseTangent, base) }
        case .power(let base, let exponent) where !base.contains(x):
            return (base == .constant(.e) ? .same : .base, exponent)
        default: break
        }
        if let (a, b, angle) = sineAndCosine(core, x) { return (.trig(a, b), angle) }
        let (top, bottom) = Simplify.numeratorAndDenominator(core)
        return (Polynomial(bottom, in: x)?.degree == 2 && Polynomial(top, in: x)?.degree == 1 ? .overQuadratic : .other, nil)
    }

    /// sec θ tan θ as a power of sin θ and a power of cos θ: 1 and −2.
    private static func sineAndCosine(_ core: Expr, _ x: String) -> (a: Int, b: Int, angle: Expr)? {
        var a = 0, b = 0, angle: Expr?
        for factor in factors(core) {
            let (base, exponent) = Simplify.asPower(factor)
            guard case .function(let function, let inside) = base, function.takesAngle, let power = exponent.number?.integer, linear(inside, x) != nil, angle == nil || angle == inside else { return nil }
            angle = inside
            switch function {
            case .sin: a += power
            case .cos: b += power
            case .tan: a += power; b -= power
            case .sec: b -= power
            case .csc: a -= power
            default: a -= power; b += power
            }
        }
        return angle.map { (a, b, $0) }
    }

    /// "cos θ integrates to sin θ.": the fact in general, in a letter the question doesn't have.
    private static func fact(_ a: Int, _ b: Int, _ core: Expr, _ x: String) -> String? {
        let named: String, plain: String, result: String
        switch (a, b) {
        case (1, 0): (named, plain, result) = ("sin θ", "sin θ", "−cos θ")
        case (0, 1): (named, plain, result) = ("cos θ", "cos θ", "sin θ")
        case (1, -1): (named, plain, result) = ("tan θ", "sin θ/cos θ", "ln|sec θ|")
        case (-1, 1): (named, plain, result) = ("cot θ", "cos θ/sin θ", "ln|sin θ|")
        case (0, -1): (named, plain, result) = ("sec θ", "1/cos θ", "ln|sec θ + tan θ|")
        case (-1, 0): (named, plain, result) = ("cosec θ", "1/sin θ", "−ln|cosec θ + cot θ|")
        case (0, -2): (named, plain, result) = ("sec² θ", "1/cos² θ", "tan θ")
        case (-2, 0): (named, plain, result) = ("cosec² θ", "1/sin² θ", "−cot θ")
        case (1, -2): (named, plain, result) = ("sec θ tan θ", "sin θ/cos² θ", "sec θ")
        case (-2, 1): (named, plain, result) = ("cosec θ cot θ", "cos θ/sin² θ", "−cosec θ")
        case (-1, -1): (named, plain, result) = ("1/(sin θ cos θ)", "1/(sin θ cos θ)", "ln|tan θ|")
        default: return nil
        }
        // (Written with sines and cosines only, it has to be seen for what it is first.)
        let isPlain = named != plain && factors(core).allSatisfy { if case .function(let function, _) = Simplify.asPower($0).0 { function == .sin || function == .cos } else { false } }
        let said = isPlain ? "\(plain) is \(named), which integrates to \(result)." : "\(named) integrates to \(result)."
        return x == "θ" ? said.replacingOccurrences(of: "θ", with: "x") : said
    }

    /// How to integrate these when each is done in one go: only the rules they need.
    static func words(_ parts: [Expr], _ x: String) -> String {
        let terms = parts.flatMap(factorTerms), all = terms.map { rule($0, x) }, isOne = terms.count == 1
        let u = x == "u" ? "x" : "u"
        func has(_ rule: Rule) -> Bool { all.contains { $0.rule == rule } }
        func powers(_ rule: Rule) -> [Rational] {
            zip(terms, all).compactMap { term, kind in kind.rule == rule ? (Calculus.apart(term, x).core == .symbol(x) ? Rational(1) : Simplify.asPower(Calculus.apart(term, x).core).1.number?.rational) : nil }
        }
        var says: [String] = []
        let ofBrackets = powers(.bracket)
        if ofBrackets.contains(where: { $0.numerator < 0 }) { says.append("1/\(u)ⁿ is \(u)⁻ⁿ.") }
        if ofBrackets.contains(where: { $0.denominator == 2 }) { says.append("A square root is the power ½.") }
        if has(.power) || has(.bracket) {
            says.append("Add one to the power, then divide by the new power.")
            if (powers(.power) + ofBrackets).contains(where: { !$0.isInteger }) { says.append("Dividing by a fraction is multiplying by it upside down.") }
        }
        if has(.log) || has(.bracketLog) { says.append("One over \(u) integrates to ln|\(u)|.") }
        for (term, kind) in zip(terms, all) {
            if case .trig(let a, let b) = kind.rule, let fact = fact(a, b, Calculus.apart(term, x).core, x), !says.contains(fact) { says.append(fact) }
        }
        let exponents = all.filter { $0.rule == .same }.compactMap(\.inside)
        if !exponents.isEmpty { says.append(exponents.allSatisfy { $0 == .symbol(x) } ? "e to the power of \(x) stays the same." : "e to a power stays the same.") }
        let a = terms.contains { $0.contains("a") } ? "b" : "a"
        if has(.base) { says.append("\(a)^\(u) integrates to \(a)^\(u)/ln \(a).") }
        if has(.inverseSine) { says.append("1/√(a² − \(x)²) integrates to sin⁻¹(\(x)/a).") }
        if has(.inverseTangent) {
            if all.contains(where: { $0.rule == .inverseTangent && $0.inside.flatMap { Polynomial($0, in: x) }?.coefficient(1).isZero == false }) { says.append("Complete the square on the bottom first.") }
            says.append("1/(\(x)² + a²) integrates to (1/a) tan⁻¹(\(x)/a).")
        }
        if has(.overQuadratic) { says.append("A top that's a multiple of the bottom's derivative gives the log of the bottom. Any number left over gives an inverse tan.") }
        let slopes = all.compactMap { kind -> Expr? in
            guard ![.inverseTangent, .overQuadratic].contains(kind.rule), let inside = kind.inside, let k = linear(inside, x)?.a, !k.isOne else { return nil }
            return k
        }
        if !slopes.isEmpty {
            let front = slopes.allSatisfy { $0.symbols.isEmpty } ? "the number" : "what's"
            says.append(isOne ? "Then divide by \(front) in front of \(x)\(slopes[0].number?.isNegative == true ? ", with its minus sign" : "")." : "With a number in front of the \(x) inside, divide by that too.")
        }
        if has(.number) { says.append(isOne ? "What differentiates to a number? That number times \(x)." : "A number on its own gets \(x) beside it.") }
        let letters = terms.reduce(into: Set<String>()) { $0.formUnion($1.symbols) }.subtracting([x]).filter { $0.count == 1 }.sorted()
        if letters.count == 1 { says.append("Treat \(letters[0]) as an ordinary number.") }
        else if !letters.isEmpty { says.append("Treat \(letters.dropLast().joined(separator: ", ")) and \(letters[letters.count - 1]) as ordinary numbers.") }
        if isOne, ![.power, .number, .other].contains(all[0].rule), !Calculus.apart(terms[0], x).front.isOne { says.append("What's in front stays in front.") }
        // (As many as there's room for, the first always.)
        var length = 0
        return says.filter { length += $0.count + 1; return length < 175 || $0 == says[0] }.joined(separator: " ")
    }

    /// The moves for f: those there are, or the one rule it takes.
    private static func working(_ f: Expr, _ x: String, _ found: Found) -> [Step] {
        guard found.steps.isEmpty else { return found.steps }
        let (rule, inside) = rule(f, x), how = words([f], x), core = Format.text(Calculus.apart(f, x).core)
        let title: String
        switch rule {
        case .number: title = "Integrate the number"
        case .power: title = "Use the power rule"
        case .log: title = "Use a log for one over \(x)"
        case .bracketLog: title = "Use a log: it's one over a bracket"
        case .bracket: title = "Use the power rule on the bracket"
        case .same: title = inside == .symbol(x) ? "Integrate e^\(x)" : (inside.flatMap { linear($0, x) }?.b.isZero == false ? "Use the rule for e^(ax + b)" : "Use the rule for e^(kx)")
        case .base: title = "Use the rule for a^x"
        case .inverseSine: title = "Use the inverse sine rule"
        case .inverseTangent: title = "Use the inverse tan rule"
        default: title = core.count < 24 ? "Integrate \(core)" : "Integrate it"
        }
        return (rule == .power ? [powersStep([f], x)].compactMap { $0 } : []) + [Step(title, how, [MathLine(f, found.result, relation: "→")])]
    }

    /// One thing to know and nothing else to do: sin x, 1/x, eˣ.
    static func isKnown(_ f: Expr, _ x: String) -> Bool {
        let (rule, inside) = rule(run(f), x)
        guard Calculus.apart(run(f), x).front.isOne else { return false }
        switch rule {
        case .log: return true
        case .same, .trig: return inside == .symbol(x)
        default: return false
        }
    }

    /// The working of an integral with no limits. One that's only to be known is left as that.
    static func indefinite(_ steps: [Step], _ f: Expr, _ x: String, _ text: String) -> [Step] {
        if steps.count == 1, isKnown(f, x) {
            var step = steps[0]
            step.title = "Standard integral of \(Format.text(f))"
            return [step]
        }
        return Calculus.withoutPowers(steps, text)
    }

    /// 6/x² as 6x⁻² first. (1/x stays as it is: the power rule can't do it.)
    private static func powersStep(_ terms: [Expr], _ x: String) -> Step? { Calculus.powersStep(terms.filter { rule($0, x).rule == .power }, x) }

    /// The terms of a sum that are done in one go, all together.
    private static func allAtOnce(_ terms: [Expr], _ results: [Expr], _ x: String, isAll: Bool) -> [Step] {
        [powersStep(terms, x)].compactMap { $0 } + [Step(isAll ? "Integrate term by term" : "Integrate term by term, easy ones first", words(terms, x), zip(terms, results).map { MathLine($0, $1, relation: "→") })]
    }

    /// ∫ f dx as it's written.
    static func sign(_ f: Expr, _ x: String) -> Expr {
        let written = Format.text(f).replacingOccurrences(of: "/", with: "∕")
        let isSum = if case .add = f { true } else { false }
        return .symbol("∫ " + (isSum ? "(\(written))" : written) + " d\(x)")
    }

    private static func isSame(_ a: Found, _ b: Found) -> Bool { Format.text(tidyLogs(a.result)) == Format.text(tidyLogs(b.result)) }

    private static func run(_ e: Expr) -> Expr { Simplify.run(e) }
    private static func fn(_ f: MathFunction, _ e: Expr) -> Expr { .function(f, e) }
    private static func number(_ r: Rational) -> Expr { .number(.exact(r)) }

    /// Constants multiplied into a bracket of terms: 2(x e^x − e^x) is 2x e^x − 2e^x.
    static func spread(_ e: Expr) -> Expr {
        switch e {
        case .add(let terms):
            return Simplify.add(terms.map(spread))
        case .multiply(let factors):
            guard let place = factors.firstIndex(where: { if case .add = $0 { true } else { false } }), case .add(let terms) = factors[place] else { return e }
            var others = factors
            others.remove(at: place)
            return spread(Simplify.add(terms.map { Simplify.multiply(others + [$0]) }))
        default:
            return e
        }
    }

    /// ln|g|, without the bars where g can't be negative (x² + 1, eˣ + 3).
    private static func log(_ g: Expr, _ x: String) -> Expr { fn(.ln, isPositive(g, x) ? g : fn(.abs, g)) }

    private static func isPositive(_ g: Expr, _ x: String) -> Bool {
        if let polynomial = Polynomial(g, in: x), polynomial.degree == 2 {
            let (a, b, c) = (polynomial.coefficient(2).double, polynomial.coefficient(1).double, polynomial.coefficient(0).double)
            return a > 0 && b * b < 4 * a * c
        }
        func isPlus(_ e: Expr) -> Bool {
            switch e {
            case .number(let n): return !n.isNegative && !n.isZero
            case .constant: return true
            case .power(let base, _) where !base.contains(x): return isPlus(base)
            case .multiply(let parts): return parts.allSatisfy(isPlus)
            case .add(let parts): return parts.allSatisfy(isPlus)
            default: return false
            }
        }
        return isPlus(g)
    }

    /// ax + b as a and b.
    private static func linear(_ e: Expr, _ x: String) -> (a: Expr, b: Expr)? {
        guard e.contains(x), let form = PolynomialForm(e, in: x), form.degree == 1 else { return nil }
        let a = form.coefficient(1), b = form.coefficient(0)
        return a.contains(x) || b.contains(x) ? nil : (a, b)
    }

    private static func factors(_ e: Expr) -> [Expr] { if case .multiply(let parts) = e { parts } else { [e] } }

    private static func find(_ f: Expr, _ x: String, _ depth: Int) -> Found? {
        guard depth < 9 else { return nil }
        if !f.contains(x) { return (Simplify.multiply([f, .symbol(x)]), []) }
        if case .add(let terms) = f {
            var parts: [Expr] = [], easy: [(Expr, Expr)] = [], more: [Step] = []
            for term in terms {
                guard let part = find(term, x, depth + 1) else { return rational(f, x) ?? chain(f, x, depth, leftOver: false) }
                parts.append(part.result)
                if part.steps.isEmpty { easy.append((term, part.result)) } else { more += part.steps }
            }
            let sum = Simplify.add(parts)
            let steps = easy.isEmpty ? [] : allAtOnce(easy.map(\.0), easy.map(\.1), x, isAll: more.isEmpty)
            return (sum, more.isEmpty ? steps : steps + more + [Step("Put the pieces together", "Add up the integrals of the terms, keeping each sign and each number in front.", [MathLine(f, sum, relation: "→")])])
        }
        // A number, or a letter that isn't the one being integrated, stays in front.
        let all = factors(f)
        let constants = all.filter { !$0.contains(x) }
        if !constants.isEmpty {
            let rest = Simplify.multiply(all.filter { $0.contains(x) })
            // (A fraction to split up keeps its number: 5/((x + 1)(x − 4)).)
            if isFraction(rest, x), chain(rest, x, depth, leftOver: false) == nil, let whole = rational(f, x) { return whole }
            guard let part = find(rest, x, depth + 1) else { return nil }
            return (spread(Simplify.multiply(constants + [part.result])), part.steps)
        }
        if let result = standard(f, x) { return (result, standardSteps(f, x, result)) }
        if let found = trig(f, x, depth) { return found }
        if PolynomialForm(f, in: x) != nil {
            // A bracket to a big power isn't multiplied out if there's a way round it.
            if hasBigPower(f), let found = chain(f, x, depth, leftOver: false) ?? chain(f, x, depth, leftOver: true) { return found }
            return expanded(f, x, depth)
        }
        if let found = chain(f, x, depth, leftOver: false) {
            // (Multiplied out, or split up over the bottom, where that comes to the same with less to do.)
            if let plain = expanded(f, x, depth), plain.steps.last?.title.hasPrefix("Integrate term by term") == true, isSame(plain, found) { return plain }
            return found
        }
        if isFraction(f, x), let found = rational(f, x) { return found }
        if let found = expanded(f, x, depth) {
            // (Nothing's gained by multiplying out x + 3 times cos x: it's by parts either way.)
            if found.steps.contains(where: { $0.title.hasPrefix("Integrate by parts") }), let straight = parts(f, x, depth), isSame(straight, found) { return straight }
            return found
        }
        if let found = parts(f, x, depth) { return found }
        if let found = chain(f, x, depth, leftOver: true) { return found }
        return nil
    }

    private static func hasBigPower(_ e: Expr) -> Bool {
        factors(e).contains { if case .power(.add, let n) = $0, (n.number?.integer ?? 0) >= 3 { true } else { false } }
    }

    /// Brackets multiplied out, or a sum over one term split up: x(x + 1), (x² + 1)/x, (1 + sin x)².
    private static func expanded(_ f: Expr, _ x: String, _ depth: Int) -> Found? {
        let out = Simplify.expand(f)
        guard case .add(let terms) = out, out != f, terms.count <= 40, var found = find(out, x, depth + 2) else { return nil }
        var steps = [opening(f, out, x)]
        // cos² x + 2 sin x cos x + sin² x has 1 in it.
        let joined = run(Calculus.squaresOfSineAndCosine(out))
        if joined != out, let less = find(joined, x, depth + 2), isSame(less, found) {
            steps.append(Step("Use sin² θ + cos² θ = 1", "The two squares add up to one, which leaves less to integrate.", [MathLine(out, joined)]))
            found = less
        }
        return (found.result, steps + found.steps)
    }

    /// Brackets multiplied out or a fraction split up, whichever it is.
    private static func opening(_ f: Expr, _ out: Expr, _ x: String) -> Step {
        let (top, bottom) = Simplify.numeratorAndDenominator(f), line = [MathLine(f, out)]
        if bottom.contains(x) {
            let written = Format.text(bottom), name = written.count < 14 ? written : "the bottom"
            let isOpen = if case .add = top { true } else { false }
            return Step(isOpen ? "Divide each term on the top by \(name)" : "Multiply out the top, then divide by \(name)", "Write it as separate fractions, then simplify each one.", line)
        }
        let brackets = factors(f).reduce(0) { count, factor in
            let (base, exponent) = Simplify.asPower(factor)
            return if case .add = base { count + (exponent.isOne ? 1 : 2) } else { count }
        }
        return Step(brackets == 1 ? "Multiply out the bracket first" : "Multiply out the brackets first", "Then each term can be integrated on its own.", line)
    }

    // MARK: Standard forms

    /// The table of standard integrals, each with ax + b in place of x.
    private static func standard(_ f: Expr, _ x: String) -> Expr? {
        let v = Expr.symbol(x)
        if f == v { return run(.half * .power(v, .two)) }
        switch f {
        case .power(let base, let n) where !n.contains(x):
            if let (a, _) = linear(base, x) {
                if n == .minusOne { return run(log(base, x) / a) }
                let up = run(n + .one)
                return run(.power(base, up) / (up * a))
            }
            return rootOfSquares(base, n, x)
        case .power(let base, let exponent) where !base.contains(x):
            guard let (a, _) = linear(exponent, x) else { return nil }
            return run(f / (a * (base == .constant(.e) ? .one : fn(.ln, base))))
        case .function(let function, let inner):
            guard let (a, b) = linear(inner, x) else { return nil }
            switch function {
            case .sinh: return run(fn(.cosh, inner) / a)
            case .cosh: return run(fn(.sinh, inner) / a)
            case .ln: return Simplify.add([run((b.isZero ? v : inner / a) * f), run(-v)])
            case .log: return Simplify.add([run((b.isZero ? v : inner / a) * f), run(-v / fn(.ln, .integer(10)))])
            default: return nil
            }
        default:
            return nil
        }
    }

    /// The moves for the few of those that need working out: ln x by parts, and √(a² − x²).
    private static func standardSteps(_ f: Expr, _ x: String, _ result: Expr) -> [Step] {
        switch f {
        case .function(let function, let inner) where function == .ln || function == .log:
            guard let (a, _) = linear(inner, x) else { return [] }
            let v = run(inner == run(a * .symbol(x)) ? .symbol(x) : inner / a), du = Calculus.tidy(Calculus.derivative(f, x)), left = run(v * du)
            guard !left.contains(x) else { return [] }
            return partsSteps(f, f, .one, du, spread(v), left, [], result, x)
        case .power(let base, .half) where linear(base, x) == nil:
            guard let square = Polynomial(base, in: x), let ratio = square.coefficient(0) / square.coefficient(2).negated else { return [] }
            return [Step("Substitute \(x) = \(Format.text(run(number(ratio).squareRoot() * fn(.sin, .symbol(x == "θ" ? "u" : "θ")))))", "The root then comes out as a cosine. Swap dx as well, use the double angle formula, then go back to \(x).", [MathLine(f, result, relation: "→")])]
        default: return []
        }
    }

    /// 1/√(a² − x²) and √(a² − x²).
    private static func rootOfSquares(_ base: Expr, _ n: Expr, _ x: String) -> Expr? {
        guard n == .half || n == .fraction(-1, 2), let square = Polynomial(base, in: x), square.degree == 2, square.coefficient(1).isZero,
              square.coefficient(0).numerator > 0, square.coefficient(2).numerator < 0 else { return nil }
        let c = square.coefficient(0), d = square.coefficient(2).negated
        guard let ratio = d / c else { return nil }
        let v = Expr.symbol(x)
        let angle = run(fn(.asin, run(v * number(ratio).squareRoot())) / number(d).squareRoot())
        if n == .half { return Simplify.add([run(.half * v * .power(base, .half)), run(.half * number(c) * angle)]) }
        return angle
    }

    // MARK: Trig

    /// Products of sines, cosines and the rest: as powers of the sine and cosine of one angle, or by the identities.
    private static func trig(_ f: Expr, _ x: String, _ depth: Int) -> Found? {
        guard f.containsTrig else { return nil }
        // 1 + cos 2x is 2cos² x on the bottom of a fraction.
        if let halved = halved(f, x), let found = find(halved, x, depth + 1) {
            return (found.result, [Step("Use the double angle formula", "1 + cos 2θ = 2cos² θ and 1 − cos 2θ = 2sin² θ.", [MathLine(f, halved)])] + working(halved, x, found))
        }
        var kinds: [(function: MathFunction, angle: Expr, power: Int)] = []
        for factor in factors(f) {
            let (base, exponent) = Simplify.asPower(factor)
            guard case .function(let function, let angle) = base, function.takesAngle, let power = exponent.number?.integer, abs(power) <= 12, linear(angle, x) != nil else { return nil }
            kinds.append((function, angle, power))
        }
        let angles = kinds.reduce(into: [Expr]()) { if !$0.contains($1.angle) { $0.append($1.angle) } }
        if angles.count == 1, let (k, _) = linear(angles[0], x) {
            var a = 0, b = 0
            for kind in kinds {
                switch kind.function {
                case .sin: a += kind.power
                case .cos: b += kind.power
                case .tan: a += kind.power; b -= kind.power
                case .sec: b -= kind.power
                case .csc: a -= kind.power
                default: a -= kind.power; b += kind.power
                }
            }
            return powers(a, b, angles[0], k, f, x, depth)
        }
        guard angles.count == 2, let (first, _) = linear(angles[0], x), let (second, _) = linear(angles[1], x) else { return nil }
        // sin 2x with sin x or cos x beside it: 2 sin x cos x.
        for (small, big, ratio) in [(angles[0], angles[1], run(second / first)), (angles[1], angles[0], run(first / second))] where ratio == .two && run(big - .two * small).isZero {
            guard kinds.contains(where: { $0.angle == big && $0.function == .sin }), kinds.allSatisfy({ $0.angle != big || $0.function == .sin }) else { continue }
            let rewritten = run(f.replacing(fn(.sin, big), with: .two * fn(.sin, small) * fn(.cos, small)))
            guard rewritten != f, let found = find(rewritten, x, depth + 1) else { continue }
            return (found.result, [Step("Use sin 2θ = 2 sin θ cos θ", "Then everything has the same angle in it.", [MathLine(f, rewritten)])] + working(rewritten, x, found))
        }
        // Two different angles multiplied: a sum of two sines or cosines.
        guard kinds.count == 2, kinds.allSatisfy({ $0.power == 1 && [.sin, .cos].contains($0.function) }) else { return nil }
        func of(_ function: MathFunction, _ angle: Expr) -> Expr {
            // (Written with a positive angle: sin(−x) is −sin x, and cos(−x) is cos x.)
            guard let (a, _) = linear(angle, x), a.evaluate().map({ $0 < 0 }) == true else { return fn(function, angle) }
            let turned = fn(function, Simplify.expand(run(-angle)))
            return function == .sin ? run(-turned) : turned
        }
        var (one, two) = (kinds[0], kinds[1])
        if one.function == .cos, two.function == .sin { swap(&one, &two) }
        let sum = Simplify.expand(run(one.angle + two.angle)), difference = Simplify.expand(run(one.angle - two.angle))
        let rewritten: Expr, name: String
        switch (one.function, two.function) {
        case (.sin, .cos): (rewritten, name) = (.half * of(.sin, sum) + .half * of(.sin, difference), "2 sin A cos B = sin(A + B) + sin(A − B)")
        case (.cos, .cos): (rewritten, name) = (.half * of(.cos, sum) + .half * of(.cos, difference), "2 cos A cos B = cos(A + B) + cos(A − B)")
        default: (rewritten, name) = (.half * of(.cos, difference) - .half * of(.cos, sum), "2 sin A sin B = cos(A − B) − cos(A + B)")
        }
        let split = run(rewritten)
        guard let found = find(split, x, depth + 1) else { return nil }
        return (found.result, [Step("Turn the product into a sum", name + ".", [MathLine(f, split)])] + working(split, x, found))
    }

    private static func halved(_ f: Expr, _ x: String) -> Expr? {
        var changed = false
        let parts = factors(f).map { factor -> Expr in
            guard case .power(.add(let terms), let n) = factor, n.number?.isNegative == true, terms.count == 2, terms[1].isOne else { return factor }
            let (sign, rest) = Simplify.splitCoefficient(terms[0])
            guard abs(sign.double) == 1, case .function(.cos, let angle) = rest, linear(angle, x) != nil else { return factor }
            changed = true
            return .power(.two * .power(fn(sign.isNegative ? .sin : .cos, Simplify.expand(run(.half * angle))), .two), n)
        }
        return changed ? run(.multiply(parts)) : nil
    }

    /// sin^a θ cos^b θ, where θ = kx + c.
    private static func powers(_ a: Int, _ b: Int, _ angle: Expr, _ k: Expr, _ f: Expr, _ x: String, _ depth: Int) -> Found? {
        let s = fn(.sin, angle), c = fn(.cos, angle), t = fn(.tan, angle)
        func over(_ e: Expr) -> Expr { spread(run(e / k)) }
        func power(_ e: Expr, _ n: Int) -> Expr { Simplify.power(e, .integer(n)) }
        /// The integral of powers of one function u whose derivative is already there.
        func inTerms(of u: Expr, _ name: String, _ terms: [(Int, Rational)], sign: Int) -> Expr {
            over(.add(terms.map { n, amount in
                let part: Expr = n == -1 ? fn(.ln, fn(.abs, u)) : power(u, n + 1) / .integer(n + 1)
                return .number(.exact(sign < 0 ? amount.negated : amount)) * part
            }))
        }
        /// (1 ± u²)^m u^n, term by term.
        func binomial(_ m: Int, _ plus: Bool, _ n: Int) -> [(Int, Rational)] {
            var row = [1]
            for _ in 0..<m { row = zip([0] + row, row + [0]).map(+) }
            return row.enumerated().map { (n + 2 * $0.offset, Rational(plus || $0.offset % 2 == 0 ? $0.element : -$0.element)) }
        }
        /// Rewritten by an identity, then integrated.
        func identity(_ title: String, _ how: String, _ rewritten: Expr) -> Found? {
            let rewritten = run(Simplify.expand(run(rewritten)))
            guard rewritten != f, let found = find(rewritten, x, depth + 1) else { return nil }
            return (found.result, [Step(title, how, [MathLine(f, rewritten)])] + working(rewritten, x, found))
        }
        let letter = x == "u" ? "w" : "u"
        /// With u for one of the functions, where what it differentiates to is there as well. `ready` is f got ready for that.
        func substituted(_ u: Expr, _ terms: [(Int, Rational)], sign: Int, _ result: Expr, ready: Expr? = nil) -> Found {
            let inU = run(.add(terms.map { n, amount in .number(.exact(sign < 0 ? amount.negated : amount)) * power(.symbol(letter), n) }) / k)
            return (result, swapped(ready ?? f, x, u, letter, inU, find(inU, letter, min(depth + 1, 5)), result))
        }
        /// "Use sin² θ = 1 − cos² θ" with one factor kept back.
        func kept(_ title: String, _ back: String, _ u: String, _ parts: [Expr]) -> (step: Step, ready: Expr) {
            let ready = Expr.multiply(parts.filter { !$0.isOne })
            return (Step(title, "Keep one \(back) back and change the rest. Then it's ready for \(letter) = \(u).", [MathLine(f, ready)]), ready)
        }
        func raised(_ e: Expr, _ n: Int) -> Expr { n == 0 ? .one : (n == 1 ? e : .power(e, .integer(n))) }
        switch (a, b) {
        case (0, 0): return (.symbol(x), [])
        case (1, 0): return (over(-c), [])
        case (0, 1): return (over(s), [])
        case (1, -1): return (over(fn(.ln, fn(.abs, fn(.sec, angle)))), [])
        case (-1, 1): return (over(fn(.ln, fn(.abs, s))), [])
        case (0, -1): return (over(fn(.ln, fn(.abs, fn(.sec, angle) + t))), [])
        case (-1, 0): return (over(-fn(.ln, fn(.abs, fn(.csc, angle) + fn(.cot, angle)))), [])
        case (0, -2): return (over(t), [])
        case (-2, 0): return (over(-fn(.cot, angle)), [])
        case (1, -2): return (over(fn(.sec, angle)), [])
        case (-2, 1): return (over(-fn(.csc, angle)), [])
        case (-1, -1): return (over(fn(.ln, fn(.abs, t))), [])
        case (2, -2): return identity("Use tan² θ = sec² θ − 1", "There's no rule for tan² θ, but tan θ differentiates to sec² θ.", .power(fn(.sec, angle), .two) - .one)
        case (-2, 2): return identity("Use cot² θ = cosec² θ − 1", "There's no rule for cot² θ, but cot θ differentiates to −cosec² θ.", .power(fn(.csc, angle), .two) - .one)
        default: break
        }
        if b == 1 { return substituted(s, [(a, Rational(1))], sign: 1, inTerms(of: s, "u", [(a, Rational(1))], sign: 1)) }
        if a == 1, b > 0 { return substituted(c, [(b, Rational(1))], sign: -1, inTerms(of: c, "u", [(b, Rational(1))], sign: -1)) }
        if a == 1 { return substituted(fn(.sec, angle), [(-b - 2, Rational(1))], sign: 1, over(power(fn(.sec, angle), -b - 1) / .integer(-b - 1))) }
        if a + b == 0, a > 0 {
            // tan^n θ = tan^(n−2) θ (sec² θ − 1)
            guard let rest = powers(a - 2, 2 - a, angle, k, power(t, a - 2), x, depth + 1) else { return nil }
            let result = Simplify.add([over(power(t, a - 1) / .integer(a - 1)), run(-rest.result)].map(spread))
            let less = power(t, a - 2)
            return (result, [Step("Use tan² θ = sec² θ − 1", "Change just one tan² θ, then multiply out.", [MathLine(f, .add([.multiply([less, .power(fn(.sec, angle), .two)]), .multiply([.minusOne, less])]))])]
                    + (rest.steps.isEmpty ? [] : rest.steps)
                    + [Step("Integrate each part", "tan θ differentiates to sec² θ, so tanⁿ θ sec² θ integrates to tanⁿ⁺¹ θ/(n + 1).\(rest.steps.isEmpty ? fact(a - 2, 2 - a, t, x).map { " " + $0 } ?? "" : "")", [MathLine(f, result, relation: "→")])])
        }
        if a + b <= -2, (a + b) % 2 == 0 {
            let m = -(a + b) / 2 - 1
            if a >= 0 || b < 0 {
                let ready = m > 0 ? kept("Use sec² θ = 1 + tan² θ", "sec² θ", "tan θ", [raised(t, a), .power(fn(.sec, angle), .two), raised(.add([.one, .power(t, .two)]), m)]) : nil
                let found = substituted(t, binomial(m, true, a), sign: 1, inTerms(of: t, "u", binomial(m, true, a), sign: 1), ready: ready?.ready)
                return (found.result, (ready.map { [$0.step] } ?? []) + found.steps)
            }
            let cot = fn(.cot, angle), ready = m > 0 ? kept("Use cosec² θ = 1 + cot² θ", "cosec² θ", "cot θ", [raised(cot, b), .power(fn(.csc, angle), .two), raised(.add([.one, .power(cot, .two)]), m)]) : nil
            let found = substituted(cot, binomial(m, true, b), sign: -1, inTerms(of: cot, "u", binomial(m, true, b), sign: -1), ready: ready?.ready)
            return (found.result, (ready.map { [$0.step] } ?? []) + found.steps)
        }
        if a >= 3, a % 2 == 1 {
            let terms = binomial((a - 1) / 2, false, b), ready = kept("Use sin² θ = 1 − cos² θ", "sin θ", "cos θ", [s, raised(.add([.one, .multiply([.minusOne, .power(c, .two)])]), (a - 1) / 2), raised(c, b)])
            let found = substituted(c, terms, sign: -1, inTerms(of: c, "u", terms, sign: -1), ready: ready.ready)
            return (found.result, [ready.step] + found.steps)
        }
        if b >= 3, b % 2 == 1 {
            let terms = binomial((b - 1) / 2, false, a), ready = kept("Use cos² θ = 1 − sin² θ", "cos θ", "sin θ", [c, raised(.add([.one, .multiply([.minusOne, .power(s, .two)])]), (b - 1) / 2), raised(s, a)])
            let found = substituted(s, terms, sign: 1, inTerms(of: s, "u", terms, sign: 1), ready: ready.ready)
            return (found.result, [ready.step] + found.steps)
        }
        if a >= 0, b >= 0, a % 2 == 0, b % 2 == 0 {
            let double = fn(.cos, Simplify.expand(run(.two * angle)))
            let title = b == 0 ? "Use cos 2θ = 1 − 2sin² θ" : (a == 0 ? "Use cos 2θ = 2cos² θ − 1" : "Use the double angle formulas")
            let how = a > 0 && b > 0 ? "They turn sin² θ and cos² θ into cos 2θ. Then multiply out." : "There's no rule for \(b == 0 ? "sin² θ" : "cos² θ"), so turn this round to get it on its own.\(a + b > 2 ? " Then multiply out." : "")"
            return identity(title, how, .power(.half - .half * double, .integer(a / 2)) * .power(.half + .half * double, .integer(b / 2)))
        }
        if a > 0, a % 2 == 0, b < 0 { return identity("Use sin² θ = 1 − cos² θ", "Then split it into separate fractions.", .power(.one - .power(c, .two), .integer(a / 2)) * .power(c, .integer(b))) }
        if b > 0, b % 2 == 0, a < 0 { return identity("Use cos² θ = 1 − sin² θ", "Then split it into separate fractions.", .power(.one - .power(s, .two), .integer(b / 2)) * .power(s, .integer(a))) }
        return nil
    }

    // MARK: Substitution

    /// A bracket with what's common to its terms taken out, so that 2x + 2 cancels with x + 1.
    private static func factored(_ e: Expr) -> Expr {
        run(.multiply(factors(e).map { factor in
            let (base, exponent) = Simplify.asPower(factor)
            guard case .add = base, exponent.number != nil else { return factor }
            let (common, rest) = Engine.commonFactor(base)
            return common.isOne ? factor : .power(common, exponent) * .power(rest, exponent)
        }))
    }

    /// ∫ g(u) u′ dx = ∫ g(u) du, trying each inner part as u. With `leftOver`, an x still there is written in terms of u.
    private static func chain(_ f: Expr, _ x: String, _ depth: Int, leftOver: Bool) -> Found? {
        guard depth < 7 else { return nil }
        for inner in innerParts(f, x) {
            if let found = change(f, x, inner, x == "u" ? "w" : "u", depth, leftOver: leftOver) { return found }
        }
        return nil
    }

    private static func change(_ f: Expr, _ x: String, _ inner: Expr, _ u: String, _ depth: Int, leftOver: Bool) -> Found? {
        let du = run(Calculus.derivative(inner, x))
        guard !du.isZero, du.contains(x) || leftOver || linear(inner, x) == nil else { return nil }
        // (Both ways round: with the common factors taken out of brackets, and as it stands.)
        for (top, bottom) in [(f, du), (factored(f), factored(du))] {
            var inU = run(run(top / bottom).replacing(inner, with: .symbol(u)))
            if inU.contains(x) {
                guard leftOver, let turned = replacingRest(inU, inner, x, u) else { continue }
                inU = turned
            }
            guard inU.contains(u) || !inU.contains(x), let found = find(run(inU), u, depth + 2) else { continue }
            let back = spread(run(found.result.substituting(u, with: inner)))
            return (back, swapped(f, x, inner, u, run(inU), found, back, rest: leftOver && run(run(top / bottom).replacing(inner, with: .symbol(u))).contains(x) ? restInTerms(inner, x, u) : nil))
        }
        return nil
    }

    /// The moves of a substitution: u and du/dx, everything swapped for u, that integrated, and u put back.
    /// `rest` is what an x still there after dx has gone comes to.
    private static func swapped(_ f: Expr, _ x: String, _ inner: Expr, _ u: String, _ inU: Expr, _ found: Found?, _ back: Expr, rest: MathLine? = nil) -> [Step] {
        let slope = Calculus.tidy(Calculus.derivative(inner, x)), name = Format.text(inner)
        let why = rest == nil && slope.contains(x) ? "Its derivative is in there too, give or take a number. Find d\(u)/d\(x) first." : "It makes that part a single letter. Find d\(u)/d\(x) first."
        return [Step("Substitute \(u) = \(name)", why, [MathLine(.symbol("d\(u)/d\(x)"), slope)]),
                Step("Swap everything for \(u)", "Put d\(u) ÷ (d\(u)/d\(x)) in place of d\(x). " + (rest == nil ? "No \(x) should be left." : "Write any \(x) that's left in terms of \(u)."), (rest.map { [$0] } ?? []) + [MathLine(sign(f, x), sign(inU, u))])]
            + (found.map { working(inU, u, $0) } ?? [])
            + [Step("Put \(u) back in terms of \(x)", "\(u) is \(name).", [MathLine(f, back, relation: "→")])]
    }

    /// x in terms of u, for the x that's left: x² = u − 5.
    private static func restInTerms(_ inner: Expr, _ x: String, _ u: String) -> MathLine? {
        let terms = factorTerms(inner), moving = terms.filter { $0.contains(x) }
        guard moving.count == 1 else { return nil }
        let (front, core) = Calculus.apart(moving[0], x)
        return MathLine(core, run((.symbol(u) - .add(terms.filter { !$0.contains(x) } + [.zero])) / front))
    }

    /// The integral done with the substitution the question gives, or nil if it doesn't come out that way.
    static func substituted(_ f: Expr, _ x: String, _ inner: Expr, _ u: String) -> Found? {
        let f = run(f), inner = run(inner)
        guard inner.symbols == [x], u != x, !f.contains(u), let found = change(f, x, inner, u, 0, leftOver: true) else { return nil }
        let result = tidyLogs(found.result)
        return isDerivative(result, of: f, x) ? (result, found.steps) : nil
    }

    /// What's left in x once u = c h(x) + b has gone in: h is (u − b)/c.
    private static func replacingRest(_ e: Expr, _ inner: Expr, _ x: String, _ u: String) -> Expr? {
        let terms: [Expr] = if case .add(let parts) = inner { parts } else { [inner] }
        let moving = terms.filter { $0.contains(x) }, still = terms.filter { !$0.contains(x) }
        guard moving.count == 1 else { return nil }
        let shared = factors(moving[0])
        let c = Expr.multiply(shared.filter { !$0.contains(x) } + [.one]), h = Simplify.multiply(shared.filter { $0.contains(x) })
        let value = run((.symbol(u) - .add(still + [.zero])) / c)
        var turned: Expr
        if h == .symbol(x) {
            turned = e.substituting(x, with: value)
        } else if case .power(.symbol(x), let n) = h, let root = n.number?.rational, root.numerator == 1, root.denominator > 1 {
            turned = e.replacing(h, with: value).substituting(x, with: .power(value, .integer(root.denominator)))
        } else {
            turned = e.replacing(h, with: value)
        }
        turned = run(turned)
        return turned.contains(x) ? nil : turned
    }

    private static func innerParts(_ f: Expr, _ x: String) -> [Expr] {
        var inside: [Expr] = [], whole: [Expr] = []
        let v = Expr.symbol(x)
        func visit(_ e: Expr) {
            guard e.contains(x) else { return }
            switch e {
            case .function(let function, let argument):
                if argument != v { inside.append(argument) }
                if function != .abs { whole.append(e) }
                visit(argument)
            case .power(let base, let exponent):
                if base.contains(x), base != v { inside.append(base) }
                if exponent.contains(x), exponent != v { inside.append(exponent) }
                if base == v || !base.contains(x) { whole.append(e) }
                visit(base)
                visit(exponent)
            case .add(let items):
                inside.append(e)
                items.forEach(visit)
            case .multiply(let items):
                items.forEach(visit)
            default:
                break
            }
        }
        visit(f)
        return (inside + whole).reduce(into: [Expr]()) { if !$0.contains($1), $1 != f { $0.append($1) } }
    }

    // MARK: Parts

    /// ∫ u dv = uv − ∫ v du: a log (or an inverse sine or tangent) first as u, then a polynomial.
    private static func parts(_ f: Expr, _ x: String, _ depth: Int) -> Found? {
        guard depth < 8 else { return nil }
        let all = factors(f)
        // e^(ax) sin bx comes back to itself after two goes.
        if all.count == 2, let found = wave(all[0], all[1], x) ?? wave(all[1], all[0], x) {
            let isFirstWave = if case .function = all[0] { true } else { false }
            return (found, waveSteps(f, isFirstWave ? all[0] : all[1], isFirstWave ? all[1] : all[0], found, x))
        }
        func isFirst(_ e: Expr) -> Bool {
            let (base, exponent) = Simplify.asPower(e)
            guard case .function(let function, _) = base, let n = exponent.number?.integer, n >= 1 else { return false }
            return function == .ln || function == .log || (function.givesAngle && n == 1)
        }
        guard let u = all.first(where: isFirst) ?? all.first(where: { Polynomial($0, in: x) != nil || $0 == .symbol(x) || isPlainPower($0, x) }) else { return nil }
        let others = all.filter { $0 != u }
        guard !others.isEmpty || isFirst(u) else { return nil }
        let dv = others.isEmpty ? Expr.one : Simplify.multiply(others)
        guard let v = find(dv, x, depth + 1)?.result else { return nil }
        let du = Calculus.tidy(Calculus.derivative(u, x))
        let left = run(v * du)
        // (Going round for ever: what's left has to be simpler than what there was.)
        guard Format.text(left).count < Format.text(f).count + 30, let rest = find(left, x, depth + 1) ?? find(spread(left), x, depth + 1) else { return nil }
        let result = spread(Simplify.add([spread(run(u * v)), spread(run(-rest.result))]))
        return (result, partsSteps(f, u, dv, du, v, left, rest.steps, result, x))
    }

    /// The moves of integrating by parts: du/dx and v, both put into the formula, and the integral that leaves.
    private static func partsSteps(_ f: Expr, _ u: Expr, _ dv: Expr, _ du: Expr, _ v: Expr, _ left: Expr, _ rest: [Step], _ result: Expr, _ x: String) -> [Step] {
        let steps = [Step("Integrate by parts: find du/d\(x) and v",
                          (dv.isOne ? "Think of it as one times \(Format.text(u)). " : "") + "Take u = \(Format.text(u)) and dv/d\(x) = \(Format.text(dv)). Differentiate u, and integrate the other to get v.",
                          [MathLine(.symbol("du/d\(x)"), du), MathLine(.symbol("v"), v)]),
                     Step("Put them into the parts formula", "It's uv − ∫ v (du/d\(x)) d\(x).", [MathLine(sign(f, x), .add([spread(run(u * v)), .multiply([.minusOne, sign(left, x)])]))])]
        guard !rest.isEmpty else { return steps + [Step("Do the integral that's left", words([left], x) + " Mind the minus sign before it.", [MathLine(f, result, relation: "→")])] }
        // (The second time round it's "again".)
        let more = rest.map { step -> Step in
            var step = step
            step.title = step.title.replacingOccurrences(of: "Integrate by parts: ", with: "Integrate by parts again: ")
            return step
        }
        return steps + more + [Step("Put that in place of the integral", "Go back to the first line, and mind the minus sign before the integral.", [MathLine(f, result, relation: "→")])]
    }

    /// e^(ax) sin bx: by parts twice, until it comes round again.
    private static func waveSteps(_ f: Expr, _ u: Expr, _ dv: Expr, _ result: Expr, _ x: String) -> [Step] {
        guard case .power(_, let exponent) = dv, let (a, _) = linear(exponent, x) else { return [] }
        let v = run(dv / a), du = Calculus.tidy(Calculus.derivative(u, x)), left = run(v * du)
        let next = run(left / dv), nextSlope = Calculus.tidy(Calculus.derivative(next, x)), again = run(v * nextSlope)
        return [Step("Integrate by parts: find du/d\(x) and v", "Take u = \(Format.text(u)) and dv/d\(x) = \(Format.text(dv)). Differentiate u, and integrate the other to get v.", [MathLine(.symbol("du/d\(x)"), du), MathLine(.symbol("v"), v)]),
                Step("Put them into the parts formula", "It's uv − ∫ v (du/d\(x)) d\(x).", [MathLine(sign(f, x), .add([run(u * v), .multiply([.minusOne, sign(left, x)])]))]),
                Step("Integrate by parts again, the same way round", "Take the sine or cosine as u again, and e to the power as dv/d\(x).", [MathLine(sign(left, x), .add([run(next * v), .multiply([.minusOne, sign(again, x)])]))]),
                Step("Collect the integral you started with", "It has come back on the right. Get every one of it onto the left, then divide by how many there are.", [MathLine(f, result, relation: "→")])]
    }

    private static func isPlainPower(_ e: Expr, _ x: String) -> Bool {
        if case .power(.symbol(x), let n) = e, let whole = n.number?.integer, whole > 0 { return true }
        return false
    }

    /// e^(ax + c) times sin or cos of bx + d.
    private static func wave(_ exponential: Expr, _ trig: Expr, _ x: String) -> Expr? {
        guard case .power(.constant(.e), let exponent) = exponential, let (a, _) = linear(exponent, x), case .function(let function, let angle) = trig, function == .sin || function == .cos,
              let (b, _) = linear(angle, x) else { return nil }
        let s = fn(.sin, angle), c = fn(.cos, angle)
        let inside = function == .sin ? run(a * s - b * c) : run(b * s + a * c)
        return run(exponential * inside / run(a * a + b * b))
    }

    // MARK: Fractions

    private static func isFraction(_ f: Expr, _ x: String) -> Bool {
        let (top, bottom) = Simplify.numeratorAndDenominator(f)
        return bottom.contains(x) && Polynomial(bottom, in: x) != nil && Polynomial(top, in: x) != nil
    }

    /// One polynomial over another: divided out if it's top-heavy, then split into partial fractions.
    static func rational(_ f: Expr, _ x: String) -> Found? {
        let (rawTop, rawBottom) = Simplify.numeratorAndDenominator(Simplify.together(f))
        guard rawBottom.contains(x), var top = Polynomial(rawTop, in: x), var bottom = Polynomial(rawBottom, in: x), !top.isZero, bottom.degree <= 8 else { return nil }
        let shared = Polynomial.gcd(top, bottom)
        var now = f, steps: [Step] = []
        if shared.degree > 0, let (newTop, _) = top.divided(by: shared), let (newBottom, _) = bottom.divided(by: shared) {
            (top, bottom) = (newTop, newBottom)
            now = bottom.degree == 0 ? run(top.expr / bottom.expr) : .multiply([top.expr, .power(bottom.expr, .minusOne)])
            steps.append(Step("Factorise, then cancel", "Look for a factor that the top and the bottom share.", [MathLine(f, now)]))
        }
        var result: [Expr] = [], lines: [MathLine] = []
        var whole: Expr = .zero
        // (Over x or 3x², each term is divided by it.)
        let isOneTerm = if case .add = bottom.expr { false } else { true }
        if top.degree >= bottom.degree {
            guard let (quotient, rest) = top.divided(by: bottom), let part = find(quotient.expr, x, 5) else { return nil }
            whole = quotient.expr
            result.append(part.result)
            lines.append(MathLine(whole, part.result, relation: "→"))
            top = rest
        }
        if top.isZero {
            let answer = Simplify.add(result)
            return (answer, (steps.isEmpty ? [Step("Factorise, then cancel", "Look for a factor that the top and the bottom share.", [MathLine(f, whole)])] : steps) + working(whole, x, find(whole, x, 5) ?? (answer, [])))
        }
        guard let split = partialFractions(top, bottom, x) else { return nil }
        for piece in split {
            guard let part = integral(of: piece, x) else { return nil }
            result.append(part)
            lines.append(MathLine(piece.expr, part, relation: "→"))
        }
        let rewritten = Expr.add((whole.isZero ? [] : (factorTerms(whole))) + split.map(\.expr))
        let answer = Simplify.add(result)
        if isOneTerm {
            // (One power of x over another is one term, for the power rule.)
            guard !whole.isZero || split.count > 1 else { return (answer, steps.isEmpty ? [] : steps + working(rewritten, x, (answer, []))) }
            steps.append(opening(now, rewritten, x))
        } else {
            let left = Expr.multiply([top.expr, .power(bottom.expr, .minusOne)])
            if !whole.isZero {
                steps.append(Step("Divide the top by the bottom", "The top's power is as high as the bottom's, so divide first. What's left over stays over the bottom.",
                                  [MathLine(now, .add(factorTerms(whole) + (split.count > 1 ? [left] : split.map(\.expr))))]))
            }
            if split.count > 1 {
                steps += splitting(whole.isZero ? now : left, top, bottom, .add(split.map(\.expr)), x)
            } else if whole.isZero, split[0].factor.degree == 1, split[0].power > 1, case .add = rawBottom {
                steps.append(Step("Factorise the bottom", "It's the same bracket more than once, so write it as a power.", [MathLine(now, split[0].expr)]))
            }
        }
        if steps.isEmpty { return (answer, []) }
        let terms = (whole.isZero ? [] : factorTerms(whole)) + split.map(\.expr)
        return (answer, steps + (terms.count == 1 ? working(terms[0], x, (answer, [])) : [powersStep(terms, x)].compactMap { $0 } + [Step("Integrate each part", words(terms, x), lines)]))
    }

    /// The moves of partial fractions: letters over the factors, the bottom cleared, and values put in to find the letters.
    private static func splitting(_ f: Expr, _ top: Polynomial, _ bottom: Polynomial, _ split: Expr, _ x: String) -> [Step] {
        guard let pieces = partialFractions(top, bottom, x, isWhole: true), let lead = bottom.coefficients.last else { return [] }
        let factors = pieces.reduce(into: [(factor: Polynomial, power: Int)]()) { all, piece in
            if let k = all.firstIndex(where: { $0.factor == piece.factor }) { all[k].power = max(all[k].power, piece.power) } else { all.append((piece.factor, piece.power)) }
        }
        var leads = Rational(1)
        for (factor, power) in factors { for _ in 0..<power { guard let last = factor.coefficients.last, let next = leads * last else { return [] }; leads = next } }
        guard let scale = lead / leads else { return [] }
        func raised(_ e: Expr, _ n: Int) -> Expr { n == 1 ? e : .power(e, .integer(n)) }
        func product(_ parts: [Expr]) -> Expr { parts.isEmpty ? .one : (parts.count == 1 ? parts[0] : .multiply(parts)) }
        let number = scale == Rational(1) ? [] : [Expr.number(.exact(scale))]
        var steps: [Step] = [], letters = ["A", "B", "C", "D", "E", "F", "G", "H", "J", "K"].filter { $0 != x && !f.contains($0) }[...]
        let factorised = product(number + factors.map { raised($0.factor.expr, $0.power) })
        // (x² − 9 as brackets first.)
        let written = Simplify.numeratorAndDenominator(f).1
        if case .add = written { steps.append(Step("Factorise the bottom", "It splits into a fraction for each factor.", [MathLine(written, factorised)])) }
        var fractions: [Expr] = [], cleared: [Expr] = [], isRepeated = false, isSquare = false
        for piece in pieces {
            guard let letter = letters.popFirst() else { return steps }
            var over = Expr.symbol(letter)
            if piece.factor.degree == 2 { guard let second = letters.popFirst() else { return steps }; over = .add([.multiply([over, .symbol(x)]), .symbol(second)]); isSquare = true }
            if piece.power > 1 { isRepeated = true }
            fractions.append(.multiply([over, .power(raised(piece.factor.expr, piece.power), .minusOne)]))
            let others = number + factors.compactMap { other in
                let left = other.factor == piece.factor ? other.power - piece.power : other.power
                return left == 0 ? nil : raised(other.factor.expr, left)
            }
            cleared.append(product([over] + others))
        }
        let more = (isRepeated ? " A repeated factor needs one for each power." : "") + (isSquare ? " Over a factor with \(x)² in it, the top is Bx + C." : "")
        steps.append(Step("Split into partial fractions", "Give each factor its own fraction with a letter on top, then multiply everything by the bottom.\(more)", [MathLine(f, .add(fractions)), MathLine(top.expr, .add(cleared))]))
        steps.append(Step("Find the letters", "Put in values of \(x) that make a bracket zero, so one letter is left at a time.\(isRepeated || isSquare ? " Then any other value, or matching terms, gives the rest." : "")", [MathLine(f, split)]))
        return steps
    }

    static func factorTerms(_ e: Expr) -> [Expr] { if case .add(let parts) = e { parts } else { [e] } }

    /// One of the simple fractions: (bx + c)/(factor)^power, b being 0 where the factor is linear.
    struct Piece {
        var b = Rational(0)
        var c: Rational
        var factor: Polynomial
        var power: Int
        var expr: Expr {
            let top = Polynomial([c, b], variable: factor.variable).expr
            return Simplify.run(top * .power(.power(factor.expr, .integer(power)), .minusOne))
        }
    }

    /// The partial fractions of top/bottom (the top's degree being the lower): the factors of the bottom that are
    /// linear with fraction roots, and at most one quadratic besides. Nil if it doesn't break up like that.
    /// `isWhole` keeps the ones that come to nothing.
    static func partialFractions(_ top: Polynomial, _ bottom: Polynomial, _ x: String, isWhole: Bool = false) -> [Piece]? {
        var rest = bottom
        var linears: [(Polynomial, Int)] = []
        for root in bottom.rationalRoots {
            let factor = Polynomial([Rational(-root.numerator), Rational(root.denominator)], variable: x)
            var count = 0
            while let (quotient, remainder) = rest.divided(by: factor), remainder.isZero, rest.degree > 0 { rest = quotient; count += 1 }
            if count > 0 { linears.append((factor, count)) }
        }
        guard rest.degree == 0 || rest.degree == 2 else { return nil }
        // Each unknown number with the polynomial it multiplies once everything's over the bottom.
        var unknowns: [(piece: Piece, isX: Bool, multiple: Polynomial)] = []
        for (factor, count) in linears {
            var multiple = bottom
            for power in 1...count {
                guard let (quotient, remainder) = multiple.divided(by: factor), remainder.isZero else { return nil }
                multiple = quotient
                unknowns.append((Piece(c: Rational(1), factor: factor, power: power), false, multiple))
            }
        }
        if rest.degree == 2 {
            guard let (multiple, remainder) = bottom.divided(by: rest), remainder.isZero else { return nil }
            // (With whole numbers in it.)
            unknowns.append((Piece(c: Rational(1), factor: rest, power: 1), false, multiple))
            unknowns.append((Piece(c: Rational(1), factor: rest, power: 1), true, Polynomial([Rational(0)] + multiple.coefficients, variable: x)))
        }
        guard unknowns.count == bottom.degree else { return nil }
        var rows: [[Rational]] = (0..<bottom.degree).map { power in unknowns.map { $0.multiple.coefficient(power) } + [top.coefficient(power)] }
        guard let values = solve(&rows) else { return nil }
        var pieces: [Piece] = []
        for (unknown, value) in zip(unknowns, values) {
            if unknown.isX, let last = pieces.indices.last, pieces[last].factor == unknown.piece.factor { pieces[last].b = value; continue }
            var piece = unknown.piece
            piece.c = value
            pieces.append(piece)
        }
        return isWhole ? pieces : pieces.filter { !$0.b.isZero || !$0.c.isZero }
    }

    /// Simultaneous equations, a row each with its right-hand side last.
    private static func solve(_ rows: inout [[Rational]]) -> [Rational]? {
        let n = rows.count
        for column in 0..<n {
            guard let pivot = (column..<n).first(where: { !rows[$0][column].isZero }) else { return nil }
            rows.swapAt(column, pivot)
            let lead = rows[column][column]
            for j in 0...n { guard let value = rows[column][j] / lead else { return nil }; rows[column][j] = value }
            for i in 0..<n where i != column && !rows[i][column].isZero {
                let times = rows[i][column]
                for j in 0...n { guard let product = rows[column][j] * times, let value = rows[i][j] - product else { return nil }; rows[i][j] = value }
            }
        }
        return rows.map { $0[n] }
    }

    private static func integral(of piece: Piece, _ x: String) -> Expr? {
        let factor = piece.factor
        if factor.degree == 1 {
            guard let over = piece.c / factor.coefficient(1) else { return nil }
            if piece.power == 1 { return run(number(over) * log(factor.expr, x)) }
            guard let scaled = over / Rational(1 - piece.power) else { return nil }
            return run(number(scaled) * .power(factor.expr, .integer(1 - piece.power)))
        }
        // (bx + c)/(px² + qx + r): a log for as much of the top as is the bottom's derivative, and an inverse tan for the rest.
        let p = factor.coefficient(2), q = factor.coefficient(1), r = factor.coefficient(0)
        guard piece.power == 1, let twice = p * Rational(2), let logs = piece.b / twice, let used = logs * q, let left = piece.c - used else { return nil }
        var result: [Expr] = []
        if !logs.isZero { result.append(run(number(logs) * log(factor.expr, x))) }
        if !left.isZero {
            guard let pr = p * r, let fourTimes = pr * Rational(4), let qq = q * q, let below = fourTimes - qq, below.numerator > 0 else { return nil }
            let root = run(number(below).squareRoot())
            let inside = run((number(twice) * .symbol(x) + number(q)) / root)
            result.append(run(.two * number(left) / root * fn(.atan, spread(inside))))
        }
        return Simplify.add(result)
    }

    // MARK: Logs and powers of e tidied

    /// ln of a number as a sum of whole-number logs: ln(9/2) is 2 ln 3 − ln 2, ln √2 is ½ ln 2, ln 3e is ln 3 + 1.
    private static func logParts(_ argument: Expr) -> (primes: [Int: Rational], added: Expr)? {
        switch argument {
        case .function(.abs, let inside): return logParts(inside)
        case .number(.exact(let value)):
            guard value.numerator != 0 else { return nil }
            var primes: [Int: Rational] = [:]
            for (whole, sign) in [(abs(value.numerator), 1), (value.denominator, -1)] {
                var rest = whole, factor = 2
                while factor * factor <= rest, factor < 100_000 {
                    while rest % factor == 0 { rest /= factor; primes[factor] = Rational((primes[factor]?.numerator ?? 0) + sign) }
                    factor += 1
                }
                if rest > 1 { primes[rest] = Rational((primes[rest]?.numerator ?? 0) + sign) }
            }
            return (primes, .zero)
        case .constant(.e): return ([:], .one)
        case .power(.constant(.e), let exponent) where exponent.symbols.isEmpty: return ([:], exponent)
        case .power(let base, .number(.exact(let n))):
            guard let inside = logParts(base) else { return nil }
            var primes: [Int: Rational] = [:]
            for (prime, count) in inside.primes { guard let times = count * n else { return nil }; primes[prime] = times }
            return (primes, run(number(n) * inside.added))
        case .multiply(let parts):
            var primes: [Int: Rational] = [:], added: [Expr] = []
            for part in parts {
                guard let inside = logParts(part) else { return nil }
                for (prime, count) in inside.primes { guard let sum = (primes[prime] ?? Rational(0)) + count else { return nil }; primes[prime] = sum }
                added.append(inside.added)
            }
            return (primes, Simplify.add(added))
        default: return nil
        }
    }

    /// Logs of numbers put together, 2 ln 3 − ln 2 as ln(9/2), and e to the power of a log worked out: e^(2 ln 3) is 9.
    static func tidyLogs(_ e: Expr) -> Expr {
        switch e {
        case .number, .symbol, .constant: return e
        case .function(let function, let argument):
            let inside = tidyLogs(argument)
            if function == .ln, !inside.symbols.isEmpty {
                // ln|x²| is 2 ln|x|, and ln|e^x| is x.
                let (hasBars, bare): (Bool, Expr) = if case .function(.abs, let bare) = inside { (true, bare) } else { (false, inside) }
                if case .power(.constant(.e), let exponent) = bare { return exponent }
                if hasBars, case .power(let base, let exponent) = bare, exponent.number?.rational != nil { return Simplify.multiply([exponent, tidyLogs(fn(.ln, fn(.abs, base)))]) }
            }
            guard function == .ln, inside.symbols.isEmpty else { return Simplify.apply(function, inside) }
            return together([fn(.ln, inside)])
        case .power(let base, let exponent):
            let exponent = tidyLogs(exponent), base = tidyLogs(base)
            guard base == .constant(.e) else { return Simplify.power(base, exponent) }
            var outside: [Expr] = [], stays: [Expr] = []
            for term in factorTerms(exponent) {
                let (k, rest) = Simplify.splitCoefficient(term)
                if case .function(.ln, let argument) = rest, k.isExact { outside.append(Simplify.power(argument, .number(k))) } else { stays.append(term) }
            }
            return outside.isEmpty ? Simplify.power(base, exponent) : Simplify.multiply(outside + [Simplify.power(base, Simplify.add(stays))])
        case .multiply(let parts): return Simplify.multiply(parts.map(tidyLogs))
        case .add(let parts): return together(parts.map(tidyLogs))
        }
    }

    private static func together(_ terms: [Expr]) -> Expr {
        var primes: [Int: Rational] = [:], others: [Expr] = [], count = 0
        for term in terms.flatMap(factorTerms) {
            let (k, rest) = Simplify.splitCoefficient(term)
            guard case .function(.ln, let argument) = rest, let times = k.rational, argument.symbols.isEmpty, let parts = logParts(argument) else { others.append(term); continue }
            var next = primes
            for (prime, amount) in parts.primes {
                guard let scaled = amount * times, let sum = (next[prime] ?? Rational(0)) + scaled else { return Simplify.add(terms) }
                next[prime] = sum
            }
            primes = next
            count += 1
            others.append(run(number(times) * parts.added))
        }
        primes = primes.filter { !$0.value.isZero }
        guard count > 0, !primes.isEmpty else { return Simplify.add(others) }
        var bottom = 1, top = 0
        for amount in primes.values {
            guard let lcm = Rational.lcm(bottom, amount.denominator) else { return Simplify.add(terms) }
            bottom = lcm
        }
        for amount in primes.values { top = top == 0 ? abs(amount.numerator * (bottom / amount.denominator)) : Rational.gcd(top, abs(amount.numerator * (bottom / amount.denominator))) }
        guard let shared = Rational.make(top, bottom) else { return Simplify.add(terms) }
        var over = Rational(1), isBig = false
        for (prime, amount) in primes {
            guard let times = amount / shared, times.isInteger, abs(times.numerator) < 40, let factor = Rational(prime).power(times.numerator), let product = over * factor,
                  product.numerator < 1_000_000, product.denominator < 1_000_000 else { isBig = true; break }
            over = product
        }
        if isBig { return Simplify.add(others + primes.sorted { $0.key < $1.key }.map { run(number($0.value) * fn(.ln, .integer($0.key))) }) }
        let isUnder = over.double < 1
        guard let flipped = isUnder ? Rational(1) / over : over else { return Simplify.add(terms) }
        return Simplify.add(others + [run(number(isUnder ? shared.negated : shared) * fn(.ln, number(flipped)))])
    }

    // MARK: Definite

    static let infinity = Expr.symbol("∞")
    static func isInfinite(_ e: Expr) -> Bool { e.contains("∞") }

    enum Definite {
        /// The value, the antiderivative it came from and the working up to it.
        case exact(Expr, Expr, [Step])
        /// Added up in slices: there's no antiderivative to be had.
        case numeric(Double)
        /// It has no value, and why.
        case none(String)
        /// Nothing that can be made sure of.
        case unknown
    }

    static func definite(_ f: Expr, _ x: String, _ a: Expr, _ b: Expr, using substitution: (letter: String, inner: Expr)? = nil) -> Definite {
        let f = run(f), a = run(a), b = run(b)
        if isInfinite(a) || isInfinite(b) { return improper(f, x, a, b) }
        if a == b { return .exact(.zero, .zero, []) }
        let found = substitution.flatMap { substituted(f, x, $0.inner, $0.letter) } ?? antiderivative(f, x)
        func value(_ F: Expr) -> Expr { tidyLogs(spread(run(tidyLogs(spread(run(F.substituting(x, with: b)))) - tidyLogs(spread(run(F.substituting(x, with: a))))))) }
        // With another letter in it there's no adding up to check against.
        guard f.symbols.subtracting([x]).isEmpty, let low = a.evaluate(), let high = b.evaluate() else {
            guard let found, f.symbols.union(a.symbols).union(b.symbols).allSatisfy({ $0.count == 1 }) else { return .unknown }
            return .exact(value(found.result), found.result, found.steps)
        }
        // |x − 2| is one thing on one side of 2 and another on the other.
        if let split = splitModulus(f, x, low, high, a, b) { return split }
        let gaps = gaps(in: f, x, min(low, high), max(low, high))
        guard !gaps.isUndefined else { return .unknown }
        if let place = gaps.endless {
            return .none("This integral has no value: \(Format.text(f)) goes off to infinity at \(x) = \(Format.text(nice(place))), which is \(abs(place - low) < 1e-9 || abs(place - high) < 1e-9 ? "one of the limits" : "between the limits").")
        }
        guard let sum = sum(f, x, low, high, breaks: gaps.places) else { return .unknown }
        if let found {
            let exact = value(found.result)
            if let checked = exact.evaluate(), abs(checked - sum) <= 1e-6 * max(1, abs(sum)) { return .exact(exact, found.result, found.steps) }
        }
        return gaps.places.isEmpty ? .numeric(sum) : .unknown
    }

    /// A place found numerically, as it would be written: 2, 3/2, π/2.
    private static func nice(_ value: Double) -> Expr {
        for bottom in 1...12 where abs(value * Double(bottom) - (value * Double(bottom)).rounded()) < 1e-7 { return .fraction(Int((value * Double(bottom)).rounded()), bottom) }
        let turns = value / .pi
        for bottom in 1...12 where abs(turns * Double(bottom) - (turns * Double(bottom)).rounded()) < 1e-7 { return run(.fraction(Int((turns * Double(bottom)).rounded()), bottom) * .pi) }
        return .number(.real((value * 10000).rounded() / 10000))
    }

    private static func splitModulus(_ f: Expr, _ x: String, _ low: Double, _ high: Double, _ a: Expr, _ b: Expr) -> Definite? {
        var insides: [Expr] = []
        func visit(_ e: Expr) {
            switch e {
            case .function(.abs, let inside): if inside.contains(x), !insides.contains(inside) { insides.append(inside) }
            case .function(_, let inside): visit(inside)
            case .add(let parts), .multiply(let parts): parts.forEach(visit)
            case .power(let base, let exponent): visit(base); visit(exponent)
            default: break
            }
        }
        visit(f)
        guard !insides.isEmpty, low < high else { return nil }
        var places: [Rational] = []
        for inside in insides {
            guard let polynomial = Polynomial(inside, in: x), polynomial.rationalRoots.count == polynomial.realRoots.count else { return .unknown }
            places += polynomial.rationalRoots.filter { $0.double > low && $0.double < high && !places.contains($0) }
        }
        let ends = [a] + places.sorted().map(number) + [b]
        var total: [Expr] = [], pieces: [MathLine] = [], lines: [MathLine] = [], opened: [Expr] = []
        func span(_ from: Expr, _ to: Expr) -> Expr { .symbol("\(Format.text(from)) to \(Format.text(to))".replacingOccurrences(of: "/", with: "∕")) }
        for (from, to) in zip(ends, ends.dropFirst()) {
            guard let start = from.evaluate(), let end = to.evaluate() else { return .unknown }
            var piece = f
            for inside in insides {
                guard let sign = inside.evaluate([x: (start + end) / 2]) else { return .unknown }
                piece = piece.replacing(fn(.abs, inside), with: sign < 0 ? run(-inside) : inside)
            }
            guard case .exact(let value, _, _) = definite(Simplify.expand(run(piece)), x, from, to) else { return .unknown }
            total.append(value)
            opened.append(Simplify.expand(run(piece)))
            pieces.append(MathLine(span(from, to), opened[opened.count - 1], relation: ":"))
            lines.append(MathLine(span(from, to), value, relation: ":"))
        }
        let sum = tidyLogs(Simplify.add(total))
        var steps: [Step] = []
        if !places.isEmpty {
            steps.append(Step("Find where the modulus changes", "That's where what's inside the bars is zero.", places.sorted().map { MathLine(.symbol(x), number($0)) }))
        }
        steps.append(Step(places.isEmpty ? "Take the bars off" : "Take the bars off on each side", "Where what's inside is negative, change its sign. Where it's positive, leave it.", pieces))
        steps.append(Step(places.isEmpty ? "Integrate it between the limits" : "Integrate each piece between its own limits", words(opened, x), lines))
        if total.count > 1 { steps.append(Step("Add the pieces", "Together they make the whole integral.", [MathLine(.add(total), sum)])) }
        return .exact(sum, .zero, steps)
    }

    /// Where between two numbers a function can't be worked out. `endless` is a place it goes off to infinity
    /// too fast for the area under it to be finite.
    static func gaps(in f: Expr, _ x: String, _ low: Double, _ high: Double) -> (places: [Double], endless: Double?, isUndefined: Bool) {
        var bottoms: [Expr] = []
        func visit(_ e: Expr) {
            switch e {
            case .add(let parts), .multiply(let parts): parts.forEach(visit)
            case .power(let base, let exponent):
                if base.contains(x), exponent.number?.isNegative ?? true { bottoms.append(base) }
                visit(base)
                visit(exponent)
            case .function(let function, let inside):
                switch function {
                case .ln, .log: bottoms.append(inside)
                case .tan, .sec: bottoms.append(fn(.cos, inside))
                case .cot, .csc: bottoms.append(fn(.sin, inside))
                default: break
                }
                visit(inside)
            default: break
            }
        }
        visit(f)
        let samples = 600, width = (high - low) / Double(samples)
        var places: [Double] = []
        func add(_ place: Double) { if !places.contains(where: { abs($0 - place) < 1e-7 * max(1, abs(high - low)) }) { places.append(place) } }
        for g in bottoms where g.contains(x) {
            func at(_ t: Double) -> Double? { g.evaluate([x: t]) }
            let values = (0...samples).map { at(low + Double($0) * width) }
            let size = max(values.compactMap { $0.map(abs) }.max() ?? 1, 1e-12)
            for i in 0...samples {
                guard let here = values[i] else { continue }
                let place = low + Double(i) * width
                if abs(here) < 1e-13 * max(1, size) { add(place); continue }
                if i < samples, let next = values[i + 1], here * next < 0 {
                    var (from, to) = (place, place + width)
                    for _ in 0..<80 { let middle = (from + to) / 2; guard let m = at(middle) else { break }; if m * here < 0 { to = middle } else { from = middle } }
                    add((from + to) / 2)
                } else if i > 0, i < samples, let before = values[i - 1], let after = values[i + 1], abs(here) <= abs(before), abs(here) <= abs(after), abs(here) < size * 0.01 {
                    // Touching nought without crossing it.
                    var (from, to) = (place - width, place + width)
                    for _ in 0..<100 {
                        let one = from + (to - from) / 3, two = to - (to - from) / 3
                        guard let p = at(one), let q = at(two) else { break }
                        if abs(p) < abs(q) { to = two } else { from = one }
                    }
                    if let least = at((from + to) / 2), abs(least) < 1e-11 * size { add((from + to) / 2) }
                }
            }
        }
        var isUndefined = false
        for i in 0...samples {
            let place = low + Double(i) * width
            if f.evaluate([x: place]) == nil, !places.contains(where: { abs($0 - place) < width * 1e-3 }) {
                // (A root that's nought at the very end may come out a hair below it.)
                if i == 0 || i == samples, f.evaluate([x: place + (i == 0 ? 1 : -1) * width * 1e-9]) != nil { continue }
                isUndefined = true
                break
            }
        }
        // How fast it grows: 1/x or faster, and the area is endless.
        var endless: Double?
        for place in places where endless == nil {
            for side in [-1.0, 1.0] {
                func height(_ h: Double) -> Double? {
                    let t = place + side * h
                    guard t > low - 1e-12, t < high + 1e-12 else { return nil }
                    return f.evaluate([x: t]).map { abs($0) * h }
                }
                let step = max(high - low, 1e-6)
                guard let near = height(step * 1e-5), let far = height(step * 1e-3), far > 0, near > 0 else { continue }
                if Foundation.log(far / near) / Foundation.log(100) <= 0.02 { endless = place }
            }
        }
        return (places.sorted(), endless, isUndefined)
    }

    /// The area worked out in slices that crowd in at both ends, which copes with a graph that's upright there.
    static func sum(_ f: Expr, _ x: String, _ from: Double, _ to: Double, breaks: [Double] = []) -> Double? {
        let ends = [from] + (from < to ? breaks.sorted() : breaks.sorted(by: >)).filter { $0 > min(from, to) + 1e-9 && $0 < max(from, to) - 1e-9 } + [to]
        var total = 0.0
        for (a, b) in zip(ends, ends.dropFirst()) {
            guard let part = slices(f, x, a, b) else { return nil }
            total += part
        }
        return total
    }

    private static func slices(_ f: Expr, _ x: String, _ a: Double, _ b: Double, depth: Int = 0) -> Double? {
        func at(step h: Double) -> Double? {
            var total = 0.0
            var i = Int(-3.6 / h)
            while Double(i) * h <= 3.6 {
                let t = Double(i) * h
                i += 1
                let grown = Double.pi * sinh(t)
                // (From whichever end is nearer, so a place next to 0 keeps its figures.)
                let near = 1 / (1 + exp(abs(grown)))
                let place = grown < 0 ? a + (b - a) * near : b - (b - a) * near
                let weight = Double.pi * cosh(t) * near * (1 - near)
                guard weight > 1e-300 else { continue }
                guard let value = f.evaluate([x: place]) else {
                    if near < 1e-6 { continue }
                    return nil
                }
                total += value * weight
            }
            return total * h * (b - a)
        }
        var last: Double?
        for h in [1.0 / 8, 1.0 / 16, 1.0 / 32, 1.0 / 64] {
            guard let next = at(step: h) else { return nil }
            if let last, abs(next - last) <= 1e-10 * max(1, abs(next)) { return next }
            last = next
        }
        guard depth < 6 else { return nil }
        let middle = (a + b) / 2
        guard let one = slices(f, x, a, middle, depth: depth + 1), let two = slices(f, x, middle, b, depth: depth + 1) else { return nil }
        return one + two
    }

    /// To infinity: the parts of the antiderivative that die away.
    private static func improper(_ f: Expr, _ x: String, _ a: Expr, _ b: Expr) -> Definite {
        guard f.symbols == [x], let found = antiderivative(f, x) else { return .unknown }
        func isMinus(_ e: Expr) -> Bool { e != infinity }
        // Any place it isn't defined, out as far as matters.
        let low = isInfinite(a) ? -1000.0 : a.evaluate() ?? .nan, high = isInfinite(b) ? 1000.0 : b.evaluate() ?? .nan
        guard low.isFinite, high.isFinite, low < high, !isInfinite(a) || isMinus(a), !isInfinite(b) || !isMinus(b) else { return .unknown }
        let gaps = gaps(in: f, x, low, high)
        guard gaps.places.isEmpty, gaps.endless == nil, !gaps.isUndefined else { return .unknown }
        var isEndless = false
        func end(_ limit: Expr) -> Expr? {
            guard isInfinite(limit) else { return run(found.result.substituting(x, with: limit)) }
            let sign = isMinus(limit) ? -1.0 : 1.0
            let still = Simplify.add(factorTerms(found.result).filter { !$0.contains(x) })
            var moving = Simplify.add(factorTerms(found.result).filter { $0.contains(x) })
            var left: [Expr] = [still]
            for term in factorTerms(moving) {
                let (k, rest) = (Simplify.multiply(factors(term).filter { !$0.contains(x) }), Simplify.multiply(factors(term).filter { $0.contains(x) }))
                guard case .function(.atan, let inside) = rest, let slope = linear(inside, x)?.a.evaluate() else { continue }
                left.append(run(k * .half * .pi * .integer(slope * sign > 0 ? 1 : -1)))
                moving = Simplify.add([moving, run(-term)])
            }
            if moving.isZero { return Simplify.add(left) }
            let far = [1e3, 1e5, 1e7, 1e9].map { moving.evaluate([x: sign * $0]) }
            guard let one = far[0], let two = far[1], let three = far[2], let four = far[3] else { return nil }
            if abs(four) > abs(three) + 1, abs(three) > abs(two) + 1 { isEndless = true; return nil }
            guard abs(four) < 1e-3, abs(three) <= abs(two), abs(two) <= abs(one) else { return nil }
            return Simplify.add(left)
        }
        guard let upper = end(b), let lower = end(a) else {
            return isEndless ? .none("This integral has no value: the area under \(Format.text(f)) keeps growing for ever.") : .unknown
        }
        return .exact(tidyLogs(run(upper - lower)), found.result, found.steps)
    }

    // MARK: Solving on the way

    /// Whether two expressions are the same, tried with numbers.
    static func isSame(_ a: Expr, _ b: Expr, _ x: String) -> Bool {
        let letters = a.symbols.union(b.symbols).union([x]).sorted()
        var agreed = 0
        for start in [0.31, 0.83, 1.57, 2.71, 4.4, -0.37, -1.63] {
            let values = Dictionary(uniqueKeysWithValues: letters.enumerated().map { ($0.element, start + 0.59 * Double($0.offset)) })
            guard let p = a.evaluate(values), let q = b.evaluate(values) else { continue }
            guard abs(p - q) < 1e-7 * max(1, abs(p), abs(q)) else { return false }
            agreed += 1
        }
        return agreed >= 2
    }

    /// The fraction as its partial fractions, or nil if there's nothing to split.
    static func splitFraction(_ f: Expr, _ x: String) -> Expr? {
        let (rawTop, rawBottom) = Simplify.numeratorAndDenominator(Simplify.together(run(f)))
        guard rawBottom.contains(x), let top = Polynomial(rawTop, in: x), let bottom = Polynomial(rawBottom, in: x), let (whole, rest) = top.divided(by: bottom), !rest.isZero,
              let split = partialFractions(rest, bottom, x), split.count + (whole.isZero ? 0 : 1) > 1 else { return nil }
        return .add((whole.isZero ? [] : factorTerms(whole.expr)) + split.map(\.expr))
    }

    /// Every real root, in order: exactly where they're fractions or come from a quadratic, else as decimals.
    static func roots(of polynomial: Polynomial) -> [Expr]? {
        guard polynomial.degree >= 1 else { return nil }
        let plain = polynomial.rationalRoots
        var rest = polynomial
        for root in plain {
            let factor = Polynomial([Rational(-root.numerator), Rational(root.denominator)], variable: polynomial.variable)
            while let (quotient, remainder) = rest.divided(by: factor), remainder.isZero, rest.degree > 0 { rest = quotient }
        }
        var found = plain.map(number)
        if rest.degree == 2 {
            let (a, b, c) = (rest.coefficient(2), rest.coefficient(1), rest.coefficient(0))
            guard let bb = b * b, let ac = a * c, let four = ac * Rational(4), let under = bb - four else { return nil }
            if under.numerator > 0 {
                let root = number(under).squareRoot(), bottom = run(.two * number(a))
                found += [spread(run((number(b.negated) - root) / bottom)), spread(run((number(b.negated) + root) / bottom))]
            }
        } else if rest.degree > 2 {
            found += rest.realRoots.map { .number(.real($0)) }
        }
        return found.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
    }

    /// Where a function is nought in a range, in order. Nil where that can't be settled.
    static func zeros(of f: Expr, _ x: String, in range: ClosedRange<Double>) -> [Expr]? {
        func isInside(_ e: Expr) -> Bool { e.evaluate().map { $0 >= range.lowerBound - 1e-9 && $0 <= range.upperBound + 1e-9 } ?? false }
        if let polynomial = Polynomial(f, in: x) { return polynomial.degree < 1 ? (polynomial.isZero ? nil : []) : roots(of: polynomial)?.filter(isInside) }
        guard f.symbols == [x] else { return nil }
        // e^(−x) is never nought, however small it gets.
        if case .multiply(let parts) = f {
            let kept = parts.filter { part in if case .power(let base, _) = part, !base.contains(x), base.evaluate() ?? 0 > 0 { false } else { true } }
            if kept.count < parts.count { let rest = run(.multiply(kept + [.one])); return rest.contains(x) ? zeros(of: rest, x, in: range) : [] }
        }
        if case .power(let base, _) = f, !base.contains(x), base.evaluate() ?? 0 > 0 { return [] }
        var found: [Expr] = []
        func add(_ e: Expr) {
            guard let value = e.evaluate(), isInside(e), !found.contains(where: { abs(($0.evaluate() ?? 0) - value) < 1e-6 }), let height = f.evaluate([x: value]), abs(height) < 1e-8 else { return }
            // (Nought there, not only next to nothing all round it.)
            let around = [-0.01, 0.01].compactMap { f.evaluate([x: value + $0]).map(abs) }.max() ?? 1
            guard abs(height) <= 1e-4 * around else { return }
            found.append(e)
        }
        // eˣ = 2 is ln 2, not 0.693.
        for near in [1.0, -1.0] { if let exact = inverse(f, x, .zero, near: near), exact.symbols.isEmpty { add(exact) } }
        // Whole numbers and halves first: the end of a graph (√x at 0) and places it only touches aren't changes of sign.
        for half in Int(max(range.lowerBound, -60) * 2)...Int(min(range.upperBound, 60) * 2) { add(.fraction(half, 2)) }
        for root in Solver.roots(of: f, x, in: range) + (range.upperBound - range.lowerBound > 50 ? Solver.roots(of: f, x, in: max(range.lowerBound, -12)...min(range.upperBound, 12)) : []) {
            let tidy = nice(root)
            add((tidy.evaluate().flatMap { f.evaluate([x: $0]) } ?? 1).magnitude < 1e-9 ? tidy : .number(.real(root)))
        }
        guard found.count < 40 else { return nil }
        return found.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
    }

    /// What y is, given that H(y) = T: undone from the outside in. `near` is a value y has, which says which root is meant.
    static func inverse(_ H: Expr, _ y: String, _ T: Expr, near: Double) -> Expr? {
        if H == .symbol(y) { return T }
        switch H {
        case .add(let terms):
            let moving = terms.filter { $0.contains(y) }
            if moving.count == 2 { return ofTwoLogs(moving, y, tidyLogs(spread(run(T - .add(terms.filter { !$0.contains(y) } + [.zero])))), near: near) }
            guard moving.count == 1 else { return nil }
            return inverse(moving[0], y, tidyLogs(spread(run(T - .add(terms.filter { !$0.contains(y) } + [.zero])))), near: near)
        case .multiply(let parts):
            let moving = parts.filter { $0.contains(y) }
            guard moving.count == 1 else { return nil }
            return inverse(moving[0], y, tidyLogs(spread(run(T / .multiply(parts.filter { !$0.contains(y) } + [.one])))), near: near)
        case .power(let base, let exponent) where !exponent.contains(y):
            guard let n = exponent.number?.rational, !n.isZero, let up = Rational(1) / n else { return nil }
            var root = run(.power(up.isInteger && up.numerator > 0 ? T : Simplify.together(T), number(up)))
            // (Over one bottom, or as it is: whichever is shorter to write.)
            let other = run(.power(T, number(up)))
            if Format.text(other).count < Format.text(root).count { root = other }
            root = turned(root)
            if n.numerator % 2 == 0, let sign = base.evaluate([y: near]), sign < 0 { root = spread(run(-root)) }
            return inverse(base, y, root, near: near)
        case .power(let base, let exponent) where !base.contains(y):
            return inverse(exponent, y, tidyLogs(run(base == .constant(.e) ? fn(.ln, T) : fn(.ln, T) / fn(.ln, base))), near: near)
        case .function(let function, let inside):
            switch function {
            case .ln:
                let grown = tidyLogs(run(.power(.constant(.e), T)))
                if case .function(.abs, let bare) = inside {
                    guard let sign = bare.evaluate([y: near]) else { return nil }
                    return inverse(bare, y, sign < 0 ? run(-grown) : grown, near: near)
                }
                return inverse(inside, y, grown, near: near)
            case .atan: return inverse(inside, y, run(fn(.tan, T)), near: near)
            case .asin: return inverse(inside, y, run(fn(.sin, T)), near: near)
            default: return nil
            }
        default: return nil
        }
    }

    /// 2/(−x² − 1) as −2/(x² + 1).
    private static func turned(_ e: Expr) -> Expr {
        let parts: [Expr] = if case .multiply(let all) = e { all } else { [e] }
        for (index, part) in parts.enumerated() {
            guard case .power(.add(let terms), let n) = part, let power = n.number?.integer, power < 0, power % 2 != 0,
                  terms.allSatisfy(isTakenAway) else { continue }
            var changed = parts
            changed[index] = .power(run(.add(terms.map { run(-$0) })), n)
            return run(.multiply([.minusOne] + changed))
        }
        return e
    }

    /// y from k ln|A| − k ln|B| = T, where A and B are straight lines in y: A = e^(T/k) × B, which has only one y in it.
    private static func ofTwoLogs(_ terms: [Expr], _ y: String, _ T: Expr, near: Double) -> Expr? {
        func log(_ term: Expr) -> (k: Expr, line: PolynomialForm, inside: Expr)? {
            guard case .multiply(let parts) = run(term * .symbol("LOG")) else { return nil }
            let moving = parts.filter { $0.contains(y) }, still = parts.filter { !$0.contains(y) && $0 != .symbol("LOG") }
            guard moving.count == 1, case .function(.ln, let inside) = moving[0] else { return nil }
            var bare = inside
            if case .function(.abs, let within) = inside { bare = within }
            guard let line = PolynomialForm(bare, in: y), line.degree == 1 else { return nil }
            return (run(.multiply(still + [.one])), line, bare)
        }
        guard let one = log(terms[0]), let two = log(terms[1]), run(one.k + two.k).number?.rational?.isZero == true,
              let a = one.inside.evaluate([y: near]), let b = two.inside.evaluate([y: near]), abs(a) > 1e-9, abs(b) > 1e-9 else { return nil }
        let grown = tidyLogs(run(.power(.constant(.e), spread(run(T / one.k))))), E = a * b < 0 ? run(-grown) : grown
        // (3/x² in it goes on the top and bottom as 3 and x².)
        var over: [Expr] = [], under: [Expr] = []
        let factors: [Expr] = if case .multiply(let all) = E { all } else { [E] }
        for part in factors {
            if case .power(let base, let n) = part, let power = n.number?.integer, power < 0, !base.symbols.isEmpty { under.append(.power(base, .integer(-power))) } else { over.append(part) }
        }
        let N = run(.multiply(over + [.one])), D = run(.multiply(under + [.one]))
        let top = spread(run(Simplify.expand(run(N * two.line.coefficient(0) - D * one.line.coefficient(0))))), bottom = spread(run(Simplify.expand(run(D * one.line.coefficient(1) - N * two.line.coefficient(1)))))
        guard bottom.number?.rational?.isZero != true else { return nil }
        return Simplify.together(run(top / bottom))
    }

    private static func isTakenAway(_ e: Expr) -> Bool { e.number.map(\.isNegative) ?? Simplify.splitCoefficient(e).0.isNegative }

    /// (x² + 3)/(3 − x²), not (−x² − 3)/(x² − 3), and 2/(2 − x), not 1/(1 − x/2).
    static func upright(_ e: Expr) -> Expr {
        let parts: [Expr] = if case .multiply(let all) = e { all } else { [e] }
        guard let place = parts.firstIndex(where: { if case .power(.add, .minusOne) = $0 { true } else { false } }), case .power(.add(var down), _) = parts[place] else { return e }
        var top = run(.multiply(parts.indices.filter { $0 != place }.map { parts[$0] } + [.one])), scale = 1
        for term in down {
            guard let k = (term.number ?? Simplify.splitCoefficient(term).0).rational, let lcm = Rational.lcm(scale, k.denominator) else { return e }
            scale = lcm
        }
        if scale > 1 { (top, down) = (spread(run(Simplify.expand(run(.integer(scale) * top)))), down.map { run(.integer(scale) * $0) }) }
        if case .add(let up) = top, up.allSatisfy(isTakenAway) { (top, down) = (.add(up.map { run(-$0) }), down.map { run(-$0) }.reversed()) }
        return .multiply([top, .power(.add(down), .minusOne)])
    }

    /// Logs of numbers as so many of each of the logs named: ln 12 as 2 ln 2 + ln 3.
    static func split(_ terms: [Expr], into wanted: [Int]) -> [Expr]? {
        var primes: [Int: Rational] = [:]
        for term in terms {
            let (k, rest) = Simplify.splitCoefficient(term)
            guard case .function(.ln, let inside) = rest, let times = k.rational, let parts = logParts(inside), parts.added.isZero else { return nil }
            for (prime, count) in parts.primes { guard let scaled = count * times, let sum = (primes[prime] ?? Rational(0)) + scaled else { return nil }; primes[prime] = sum }
        }
        primes = primes.filter { !$0.value.isZero }
        guard Set(primes.keys).isSubset(of: Set(wanted)), Set(wanted).count == wanted.count, wanted.allSatisfy({ primes[$0] != nil }) else { return nil }
        return wanted.compactMap { base in primes[base].map { run(number($0) * fn(.ln, .integer(base))) } }
    }

    // MARK: Written out

    static func rounded(_ value: Double, figures: Int) -> Double { Double(String(format: "%.\(figures - 1)e", value)) ?? value }

    /// The + C at the end, whatever order the terms would sort in.
    static func withConstant(_ e: Expr, _ letter: String) -> Expr { .add(factorTerms(e) + [.symbol(letter)]) }

    /// F(b) − F(a), with what each comes to.
    static func limitsStep(_ F: Expr, _ x: String, _ a: Expr, _ b: Expr, _ value: Expr) -> Step {
        if isInfinite(a) || isInfinite(b) {
            return Step("Put in the limits", "See what it gets closer and closer to as \(x) \(isInfinite(b) ? "grows" : "goes to minus infinity"), and use that for the infinite limit. Then take away the bottom one from the top. F = \(Format.text(F)).", [MathLine(inRadians(value))])
        }
        let upper = tidyLogs(spread(run(F.substituting(x, with: b)))), lower = tidyLogs(spread(run(F.substituting(x, with: a))))
        // (Taking away what's negative needs its bracket.)
        let taken = isTakenAway(lower) ? Expr.add([inRadians(lower)]) : inRadians(lower)
        return Step("Put in the limits", limitsWords(F, x, a, b, lower), [MathLine(.add([inRadians(upper), .multiply([.minusOne, taken])]), inRadians(value))])
    }

    /// How to put the limits in, with what to look out for.
    static func limitsWords(_ F: Expr, _ x: String, _ a: Expr, _ b: Expr, _ lower: Expr) -> String {
        "Put in the top limit, then take away what the bottom one gives.\(a.isZero && !lower.isZero ? " Zero doesn't give zero here." : "")\(F.containsTrig ? " Work in radians." : "") That's F(\(Format.text(b))) − F(\(Format.text(a))), where F = \(Format.text(F))."
    }

    /// sin 1, where the 1 is in radians: kept from being written as sin 1°.
    static func inRadians(_ e: Expr) -> Expr {
        switch e {
        case .number, .symbol, .constant: e
        case .add(let parts): .add(parts.map(inRadians))
        case .multiply(let parts): .multiply(parts.map(inRadians))
        case .power(let base, let exponent): .power(inRadians(base), inRadians(exponent))
        case .function(let function, .number(let value)) where function.takesAngle: .function(function, .add([.number(value)]))
        case .function(let function, let inside): .function(function, inRadians(inside))
        }
    }
}
