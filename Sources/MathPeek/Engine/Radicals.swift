import Foundation

/// Equations with the unknown under a square root, √(2x + 1) = x − 1: the root is got on its own, both sides are squared,
/// and what comes out is put back in, because squaring lets in values that don't fit.
enum Radicals {
    /// Nil unless there's one root with `x` in it, and squaring leaves an equation of powers of `x`.
    static func solve(_ equation: Equation, _ x: String) -> ([Expr], [Step], String?, Bool)? {
        let side = Simplify.run(equation.left - equation.right)
        let terms: [Expr] = if case .add(let parts) = side { parts } else { [side] }
        var scale: Expr?, under: Expr?, rest: [Expr] = []
        for term in terms {
            let factors: [Expr] = if case .multiply(let parts) = term { parts } else { [term] }
            let roots = factors.filter { factor in if case .power(let base, let exponent) = factor { base.contains(x) && exponent == .half } else { false } }
            if roots.isEmpty {
                guard PolynomialForm(term, in: x) != nil else { return nil }
                rest.append(term)
                continue
            }
            let others = factors.filter { !roots.contains($0) }
            guard roots.count == 1, scale == nil, case .power(let base, _) = roots[0], others.allSatisfy({ !$0.contains(x) }), PolynomialForm(base, in: x) != nil else { return nil }
            under = base
            scale = Simplify.multiply(others)
        }
        guard let scale, let under, side.symbols == [x] else { return nil }
        let other = Simplify.expand(Simplify.run(.multiply([.minusOne, Simplify.add(rest), .power(scale, .minusOne)])))
        let root = Expr.power(under, .half)
        var steps: [Step] = []
        if MathLine(root, other).text != MathLine(equation.left, equation.right).text, MathLine(other, root).text != MathLine(equation.left, equation.right).text {
            steps.append(Step("Get the root on its own", "Do the same to both sides until there's nothing else with it.", [MathLine(root, other)]))
        }
        let squared = Equation(left: under, right: Simplify.expand(.power(other, .two)))
        steps.append(Step("Square both sides", "Squaring undoes the square root. Square the whole of the other side at once.", [MathLine(squared.left, squared.right)]))
        let problem = Problem(kind: .solve([squared], unknowns: [x]), text: "", usesDecimals: false)
        guard let inner = Solver.single(squared, x, problem) else { return nil }
        let values = inner.answers.compactMap { $0.relation == "=" ? $0.parts.last : nil }
        guard values.count == inner.answers.count else { return nil }
        return (values, steps + inner.steps.filter { $0.title != "Check" }, values.isEmpty ? inner.note : nil, false)
    }

    /// Whether `x` is under a root or inside a modulus somewhere in it.
    private static func canLetValuesIn(_ expr: Expr, _ x: String) -> Bool {
        switch expr {
        case .number, .symbol, .constant: return false
        case .add(let parts), .multiply(let parts): return parts.contains { canLetValuesIn($0, x) }
        case .power(let base, let exponent):
            if base.contains(x), let power = (exponent.symbols.isEmpty ? Simplify.run(exponent) : exponent).number?.rational, !power.isInteger, power.denominator % 2 == 0 { return true }
            return canLetValuesIn(base, x) || canLetValuesIn(exponent, x)
        case .function(let function, let argument): return (function == .abs && argument.contains(x)) || canLetValuesIn(argument, x)
        }
    }

    /// The values that fit the equation, with the step that shows the others don't: nil where they all do, or can't help but.
    static func checked(_ values: [Expr], in equation: Equation, _ x: String) -> ([Expr], Step)? {
        guard canLetValuesIn(equation.left, x) || canLetValuesIn(equation.right, x), !values.isEmpty, equation.left.symbols.union(equation.right.symbols) == [x] else { return nil }
        var kept: [Expr] = [], lines: [MathLine] = []
        for value in values {
            let left = equation.left.substituting(x, with: value), right = equation.right.substituting(x, with: value)
            guard value.symbols.isEmpty, let l = left.evaluate(), let r = right.evaluate() else {
                lines.append(MathLine(.symbol(x), value, suffix: "doesn't fit"))
                continue
            }
            let fits = abs(l - r) < 1e-6 * max(1, abs(l), abs(r))
            if fits { kept.append(value) }
            lines.append(MathLine(parts: [Simplify.run(left), Simplify.run(right)], relation: fits ? "=" : "≠", suffix: "when \(x) = \(Format.text(value))"))
        }
        guard kept.count < values.count else { return nil }
        return (kept, Step("Check each value in the equation", kept.isEmpty ? "None of them makes the two sides equal." : "Leave out what doesn't make the two sides equal.", lines).hinted(nil, "Put each one back into the question, as squaring can bring in values that don't fit. Leave out any that don't."))
    }

    /// Why an equation like that has no answer.
    static func reason(_ equation: Equation, _ x: String) -> String {
        func hasModulus(_ expr: Expr) -> Bool {
            switch expr {
            case .number, .symbol, .constant: false
            case .add(let parts), .multiply(let parts): parts.contains(where: hasModulus)
            case .power(let base, let exponent): hasModulus(base) || hasModulus(exponent)
            case .function(let function, let argument): function == .abs || hasModulus(argument)
            }
        }
        return hasModulus(equation.left) || hasModulus(equation.right) ? "a modulus is never negative." : "an even root (√, or a power like 1/2 or 1/4) is never negative, and no value of \(x) makes the two sides equal."
    }
}
