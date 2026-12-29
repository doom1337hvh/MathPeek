import Foundation

/// Making a letter the subject of a formula, and completing the square, with the working.
enum Formulas {
    // MARK: Changing the subject

    /// `x` on its own: ax + b = cx + d gives x = (d − b)/(a − c), and V = 4/3 πr³ gives r = ³√(3V/(4π)). Nil where x can't be got on its own.
    static func subject(_ x: String, of equation: Equation) -> (answer: Expr, steps: [Step])? {
        // (1.8 is worked with as 9/5, so that F = 1.8C + 32 turns round to 5(F − 32)/9 and not to 0.5555555556(F − 32).)
        let precise = Equation(left: exactly(equation.left), right: exactly(equation.right))
        guard precise == equation else {
            guard let (answer, steps) = subject(x, of: precise) else { return nil }
            func decimal(_ line: MathLine) -> MathLine { MathLine(parts: line.parts.map(IntegralReading.decimals), relation: line.relation, suffix: line.suffix) }
            return (IntegralReading.decimals(answer), steps.map { Step($0.title, $0.explanation, $0.lines.map(decimal)) })
        }
        guard equation.left.contains(x) || equation.right.contains(x), equation.left.symbols.union(equation.right.symbols).count > 1 else { return nil }
        if equation.left == .symbol(x), !equation.right.contains(x) { return nil }
        guard let left = ManyLetters.fraction(equation.left), let right = ManyLetters.fraction(equation.right) else { return throughRoots(x, equation) }
        guard let shared = ManyLetters.common(left.bottom, right.bottom), let extra = right.bottom.divided(by: shared), var common = left.bottom.times(extra).map(whole(left.bottom, right.bottom)),
              var l = left.top.times(common).flatMap({ $0.divided(by: left.bottom) }), var r = right.top.times(common).flatMap({ $0.divided(by: right.bottom) }) else { return nil }
        var steps: [Step] = []
        // (l/g = ¼T²/π²: the 4 is cleared along with the rest.)
        if common.number != Rational(1), let size = bottoms(l, r), size > 1, let a = l.scaled(by: Rational(size)), let b = r.scaled(by: Rational(size)), let whole = common.scaled(by: Rational(size)) { (l, r, common) = (a, b, whole) }
        guard let all = l.minus(r) else { return nil }
        let multiplied = MathLine(l.expr, r.expr)
        if common.number != Rational(1) {
            steps.append(Step("Multiply both sides by \(Format.text(common.expr))", "This clears the fractions.\(hasBrackets(equation) ? " Multiply out any brackets as you go." : "")", [multiplied]))
        } else if hasBrackets(equation) {
            steps.append(Step("Multiply out the brackets", "Multiply each term inside by what's outside.", [multiplied]))
        }
        let powers = all.coefficients(in: x)
        let used = powers.keys.filter { $0 > 0 && !(powers[$0]?.isZero ?? true) }.sorted()
        guard let n = used.first, used.count == 1, let front = powers[n] else { return nil }
        // front·xⁿ = rest, with the x terms on the side that leaves fewer minus signs.
        var a = front, rest = (powers[0] ?? .zero).negated
        if minuses(a) + minuses(rest) > minuses(a.negated) + minuses(rest.negated) || (a.number.map { $0.numerator < 0 } ?? false) { a = a.negated; rest = rest.negated }
        let power = Simplify.power(.symbol(x), .integer(n)), name = Format.text(power)
        guard let xTerms = a.times(ManyLetters(terms: [[x: n]: Rational(1)])), var low = ManyLetters.lowest(rest, a) else { return nil }
        // (5x + 2)/(3 − x) and not (−5x − 2)/(x − 3).
        if low.bottom.terms.count > 1, minuses(low.top) + minuses(low.bottom) > minuses(low.top.negated) + minuses(low.bottom.negated) { low = (low.top.negated, low.bottom.negated) }
        let collected = MathLine(xTerms.expr, rest.expr)
        // (V = πr²h has its r² term on its own already: turning it round isn't a move, unless it's the only one.)
        let isThere = (l == xTerms && r == rest || r == xTerms && l == rest) && (n > 1 || a.number != Rational(1))
        if !isThere, collected.text != (steps.last?.lines.first?.text ?? MathLine(equation.left, equation.right).text) {
            let isBoth = l.letters.contains(x) && r.letters.contains(x), side = l.letters.contains(x) ? l : r
            let others = side.minus(xTerms).flatMap { $0.letters.contains(x) ? nil : $0 }
            if !isBoth, let others, others.terms.count == 1, let size = others.terms.values.first {
                let isAdded = size.numerator > 0
                steps.append(Step("\(isAdded ? "Subtract" : "Add") \(Format.text((isAdded ? others : others.negated).expr)) \(isAdded ? "from" : "to") both sides", "That leaves \(a.number == Rational(1) ? name : "the \(name) term") on its own.", [collected]))
            } else {
                steps.append(Step(isBoth ? "Get every \(name) term on one side" : "Get the \(name) term on its own", isBoth ? "Do the same to both sides, and move everything else to the other side."
                    : others == nil && a.terms.count == 1 ? "It has a minus in front, so add it to both sides. Then move everything else to the other side." : "Do the same to both sides, and move everything else to the other side.", [collected]))
            }
        }
        if a.terms.count > 1 {
            steps.append(Step("Take \(name) out as a factor", "It's in every term on that side.", [MathLine(.multiply([power, a.expr]), rest.expr)]))
        }
        let value = AlgebraForms.written(low.top, over: low.bottom, multiplied: true)
        // ½at² = s − ut: the 2 first.
        if let size = bottoms(a, .zero), size > 1, let whole = a.scaled(by: Rational(size)), let up = rest.scaled(by: Rational(size)) {
            a = whole
            let line = a.number == Rational(1) ? MathLine(power, value) : a.times(ManyLetters(terms: [[x: n]: Rational(1)])).map { MathLine($0.expr, up.expr) }
            steps.append(Step("Multiply both sides by \(size)", "This clears the fraction.", line.map { [$0] } ?? []))
        }
        if a.number != Rational(1) {
            steps.append(Step("Divide both sides by \(a.terms.count > 1 ? "(\(Format.text(a.expr)))" : Format.text(a.expr))", "That undoes the multiplying, and leaves \(name) on its own.", [MathLine(power, value)]))
        }
        guard n > 1 else { return (value, steps) }
        let answer = rooted(low, n)
        steps.append(rootStep(x, n, answer))
        return (answer, steps)
    }

    /// The same with its decimals as fractions.
    private static func exactly(_ e: Expr) -> Expr {
        switch e {
        case .number(.real(let size)):
            var top = size, bottom = 1
            for _ in 0..<6 where top != top.rounded() { top = ((top * 10) * 1e6).rounded() / 1e6; bottom *= 10 }
            guard top == top.rounded(), abs(top) < 1e12, let value = Rational.make(Int(top), bottom) else { return e }
            return .number(.exact(value))
        case .number, .symbol, .constant: return e
        case .add(let parts): return .add(parts.map(exactly))
        case .multiply(let parts): return .multiply(parts.map(exactly))
        case .power(let base, let exponent): return .power(exactly(base), exactly(exponent))
        case .function(let function, let inside): return .function(function, exactly(inside))
        }
    }

    /// The bottoms' numbers have to go into what both sides are multiplied by.
    private static func whole(_ a: ManyLetters, _ b: ManyLetters) -> (ManyLetters) -> ManyLetters {
        { common in
            let number = Rational.lcm(abs(a.commonNumber.numerator), abs(b.commonNumber.numerator)) ?? 1
            return common.plain.scaled(by: Rational(number)) ?? common
        }
    }

    /// The smallest number that clears the fractions in front of the terms of both.
    private static func bottoms(_ a: ManyLetters, _ b: ManyLetters) -> Int? {
        (Array(a.terms.values) + Array(b.terms.values)).reduce(1 as Int?) { all, one in all.flatMap { Rational.lcm($0, one.denominator) } }
    }

    private static func minuses(_ part: ManyLetters) -> Int { part.terms.values.filter { $0.numerator < 0 }.count }

    private static func hasBrackets(_ equation: Equation) -> Bool { Engine.containsBrackets(equation.left) || Engine.containsBrackets(equation.right) }

    private static func rooted(_ value: (top: ManyLetters, bottom: ManyLetters), _ n: Int) -> Expr {
        let index = Expr.fraction(1, n)
        if n == 2, let top = value.top.squareRoot, let bottom = value.bottom.squareRoot { return AlgebraForms.written(top, over: bottom, multiplied: false) }
        let under = AlgebraForms.written(value.top, over: value.bottom, multiplied: true)
        return .power(under, index)
    }

    private static func rootStep(_ x: String, _ n: Int, _ answer: Expr) -> Step {
        n % 2 == 1 ? Step("Take the \(n == 3 ? "cube" : "\(n)th") root of both sides", n == 3 ? "The cube root undoes the cube." : "The root undoes the power.", [MathLine(.symbol(x), answer)])
            : Step("Take the \(n == 2 ? "square" : "\(n)th") root of both sides", "\(n == 2 ? "The square root undoes the square" : "The root undoes the power"). It can be + or −, but where \(x) stands for a size, such as a length, it's the positive one.", [MathLine(.symbol(x), answer)])
    }

    /// Where x is under a square root, or in a bracket that's squared: undone from the outside in. y = √(x + 4), k = √((m + 2)/n), y = (x + 1)².
    private static func throughRoots(_ x: String, _ equation: Equation) -> (answer: Expr, steps: [Step])? {
        var inside = equation.left, outside = equation.right
        if !inside.contains(x) { swap(&inside, &outside) }
        guard inside.contains(x), !outside.contains(x) else { return nil }
        var steps: [Step] = []
        for _ in 0..<8 {
            // Once there's no root left round the letter, it's a formula like any other.
            if ManyLetters.fraction(inside) != nil {
                if inside == .symbol(x) { return (outside, steps) }
                guard ManyLetters.fraction(outside) != nil, let more = subject(x, of: Equation(left: inside, right: outside)) else { return nil }
                return (more.answer, steps + more.steps)
            }
            switch inside {
            case .add(let terms):
                let others = terms.filter { !$0.contains(x) }
                guard others.count == terms.count - 1, let term = terms.first(where: { $0.contains(x) }) else { return nil }
                outside = Simplify.run(outside - Simplify.add(others))
                inside = term
                steps.append(Step("Get the root on its own", "Undo what's added to it or taken away from it, on both sides.", [MathLine(inside, outside)]))
            case .multiply(let factors):
                let others = factors.filter { !$0.contains(x) }
                guard others.count == factors.count - 1, let factor = factors.first(where: { $0.contains(x) }) else { return nil }
                outside = Simplify.run(outside / Simplify.multiply(others))
                inside = factor
                let by = Simplify.multiply(others), part = by.number?.rational
                // (½√… is undone by doubling.)
                steps.append(Step(part.map { $0.numerator == 1 && $0.denominator > 1 } == true ? "Multiply both sides by \(part!.denominator)" : "Divide both sides by \(Format.text(by))", "That leaves the root on its own.", [MathLine(inside, outside)]))
            case .power(let base, let exponent):
                guard let power = exponent.number?.rational, power.numerator == 1, power.denominator > 1 else { return nil }
                let n = power.denominator
                outside = squared(outside, n)
                inside = base
                steps.append(Step(n == 2 ? "Square both sides" : "Raise both sides to the power \(n)", "This undoes the root.", [MathLine(inside, outside)]))
            default: return nil
            }
        }
        return nil
    }

    private static func squared(_ expr: Expr, _ n: Int) -> Expr {
        guard let (top, bottom) = ManyLetters.fraction(expr), let up = top.power(n), let down = bottom.power(n), top.terms.count == 1, let low = ManyLetters.lowest(up, down) else { return .power(expr, .integer(n)) }
        return AlgebraForms.quotient(low.top.expr, low.bottom.expr)
    }

    // MARK: Completing the square

    /// a(x + p)² + q for a quadratic.
    struct Square {
        var x: String
        var a: Rational, p: Rational, q: Rational
        var steps: [Step]

        /// 2(x + 3)² − 7; or 7 − (x + 3)², with the number first, where the bracket has a minus in front.
        func text(numberFirst: Bool = false) -> String {
            func number(_ value: Rational) -> String { Format.text(.number(.exact(value))) }
            let inside = p.isZero ? x : "\(x) \(p.numerator < 0 ? "−" : "+") \(number(p.numerator < 0 ? p.negated : p))"
            let bracket = p.isZero ? "\(x)²" : "(\(inside))²"
            let size = a.numerator < 0 ? a.negated : a
            let front = size == Rational(1) ? "" : (size.isInteger ? number(size) : "(\(number(size)))")
            if numberFirst, a.numerator < 0, !q.isZero { return "\(number(q)) − \(front)\(bracket)" }
            let start = (a.numerator < 0 ? "−" : "") + front + bracket
            return q.isZero ? start : "\(start) \(q.numerator < 0 ? "−" : "+") \(number(q.numerator < 0 ? q.negated : q))"
        }
    }

    /// Where a quadratic turns, from its square: (x − 3)² + 2 turns at (3, 2). `isSquare`: it's written that way already. Nil for anything else.
    static func turning(_ expr: Expr, isSquare written: Bool = false) -> [Step]? {
        guard expr.symbols.count == 1, let x = expr.symbols.first, let quadratic = Polynomial(Simplify.expand(expr), in: x), quadratic.degree == 2, let square = square(expr) else { return nil }
        // (The letter only there inside a squared bracket.)
        let with = (expr.isSumOfTerms ?? [expr]).filter { $0.contains(x) }
        let isSquare = written || with.count == 1 && with[0].factorList.filter { $0.contains(x) }.allSatisfy { if case .power(.add, .two) = $0 { true } else { false } }
        let isPlain = quadratic.coefficient(1).isZero, q = Format.text(.number(.exact(square.q))), inside = Format.text(.number(.exact(square.p.negated)))
        return (isSquare || isPlain ? [] : square.steps) + [Step("Read off the turning point", isPlain ? "\(x)² is never less than 0, so it turns where \(x) = 0. What's left then is \(q)."
                                                                 : "A square is never less than 0, so it turns where the bracket is 0. That's when \(x) = \(inside), and what's left then is \(q).")
            .hinted(nil, isPlain ? "\(x)² is never less than 0, so it turns where \(x)² is 0. What's left then?" : "A square is never less than 0, so it turns where the bracket is 0. Which \(x) does that, and what's left then?")]
    }

    static func square(_ expr: Expr) -> Square? {
        guard expr.symbols.count == 1, let x = expr.symbols.first, let quadratic = Polynomial(Simplify.expand(expr), in: x), quadratic.degree == 2 else { return nil }
        let a = quadratic.coefficient(2), b = quadratic.coefficient(1), c = quadratic.coefficient(0)
        guard let half = b / a, let p = half / Rational(2), let square = p * p, let taken = a * square, let q = c - taken else { return nil }
        func number(_ value: Rational) -> String { Format.text(.number(.exact(value))) }
        var steps: [Step] = []
        let inner = Polynomial([Rational(0), half, Rational(1)], variable: x)
        if a != Rational(1) {
            steps.append(Step("Take \(number(a)) out of the \(x) terms", "Divide the \(x)² and \(x) terms by it to see what goes in the bracket." + (c.isZero ? "" : " The number on the end stays outside."), [MathLine(.symbol("\(a == Rational(-1) ? "−" : number(a))(\(Format.text(inner.expr)))\(c.isZero ? "" : " \(c.numerator < 0 ? "−" : "+") \(number(c.numerator < 0 ? c.negated : c))")"))]))
        }
        let bracket = "(\(x) \(p.numerator < 0 ? "−" : "+") \(number(p.numerator < 0 ? p.negated : p)))²"
        steps.append(Step("Halve the number in front of \(x)", "Half of \(number(half)) is \(number(p)), so that goes in the bracket. Squaring the bracket gives \(number(square)) too much, so take it away.",
                          [MathLine(inner.expr, .symbol("\(bracket) − \(number(square))"))])
            .hinted(nil, "That goes in the bracket with \(x). Then take away its square, because squaring the bracket adds that much extra."))
        let whole = Square(x: x, a: a, p: p, q: q, steps: [])
        // (With no number on the end, and nothing in front, that's all there is.)
        if !c.isZero || a != Rational(1) {
            steps.append(Step("Put the numbers together", a == Rational(1) ? "" : "The \(number(square)) taken away is multiplied by \(number(a)) as well.", [MathLine(.symbol(whole.text(numberFirst: a.numerator < 0)))])
                .hinted(nil, a == Rational(1) ? "Combine the number you took away with the number on the end." : "The number you took away is inside the bracket, so multiply it by \(number(a)) as well." + (c.isZero ? "" : " Then add on the number at the end.")))
        }
        return Square(x: x, a: a, p: p, q: q, steps: steps)
    }
}
