import Foundation

/// Powers of one number: "Express 8ˣ × 4ˣ⁺¹ as a power of 2", "Given that y = 3ˣ, express 9ˣ⁺¹ in terms of y".
extension PureLogs {
    /// What power of `base` this is: 8ˣ is 2 to the 3x. Nil where it isn't one.
    private static func exponent(_ expr: Expr, _ base: Rational) -> Expr? {
        switch expr {
        case .number(let number):
            guard let size = number.rational, size.numerator > 0, let power = ExactEquations.exactLog(size, base: base) else { return nil }
            return .number(.exact(power))
        case .multiply(let parts):
            var sum: [Expr] = []
            for part in parts { guard let power = exponent(part, base) else { return nil }; sum.append(power) }
            return .add(sum)
        case .power(let inside, let power): return exponent(inside, base).map { .multiply([$0, power]) }
        default: return nil
        }
    }

    static func asOnePower(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 1, let m = PureQuestion.whole(#"(?:express|write|give|simplify) (.+?),? (?:as|in the form|giving your answer as) (?:an? (?:single )?power of (\d+)|(\d+)\^\(?[a-zA-Z](?:[a-zA-Z]? ?[-+] ?[a-zA-Z])?\)?)"#, q.ask),
              let base = Int(m[2] + m[3]), base >= 2, let expr = q.exactMaths(m[1]), !expr.symbols.isEmpty, !expr.containsFunction, let power = exponent(expr, Rational(base)).map({ Simplify.expand(Simplify.run($0)) }) else { return nil }
        let answer = MathLine(.power(.integer(base), power))
        return Pure.told(Format.text(expr), [answer], [Step("Write each part as a power of \(base)", "A power of a power multiplies.", expr.factorList.compactMap { part in exponent(part, Rational(base)).map { MathLine(part, .power(.integer(base), Simplify.expand(Simplify.run($0)))) } }),
                                                      Step("Put the powers together", "Multiplying adds the powers, and dividing takes them away.", [answer])])
    }

    static func inTermsOfPower(_ q: PureQuestion) -> Problem? {
        let ask = #"(?:express|write|find) (.+?),? in terms of ([a-zA-Z])(?: only)?"#
        var text = "", given = "", name = ""
        if q.sentences.count == 2, let m = PureQuestion.whole(ask, q.ask) { (text, name, given) = (m[1], m[2], q.given[0]) }
        else if q.sentences.count == 1, let m = PureQuestion.whole(ask + ",? (?:where|given that|when|if) (.+)", q.ask) { (text, name, given) = (m[1], m[2], m[3]) }
        else { return nil }
        guard let m = PureQuestion.whole(#"([a-zA-Z]) ?= ?(\d+)\^\(?([a-zA-Z])\)?"#, given), let base = Int(m[2]), base >= 2, name == m[1], let expr = q.exactMaths(text), expr.symbols == [m[3]] else { return nil }
        let y = Expr.symbol(m[1]), x = m[3]
        var terms: [Expr] = [], lines: [MathLine] = []
        for term in expr.isSumOfTerms ?? [expr] {
            var numbers: [Expr] = [], powers: [Expr] = []
            for factor in term.factorList { if factor.contains(x) { guard let power = exponent(factor, Rational(base)) else { return nil }; powers.append(power) } else { numbers.append(factor) } }
            guard let form = Polynomial(Simplify.expand(Simplify.run(.add(powers + [.zero]))), in: x), form.degree <= 1 else { return nil }
            // B to the (ax + b) is B to the b, times yᵃ.
            let written = Simplify.run(.multiply(numbers + [.power(.integer(base), .number(.exact(form.coefficient(0)))), .power(y, .number(.exact(form.coefficient(1))))]))
            terms.append(written)
            if !powers.isEmpty { lines.append(MathLine(term, written)) }
        }
        guard !lines.isEmpty else { return nil }
        let answer = terms.count == 1 ? terms[0] : Expr.add(terms)
        return Pure.told(Format.text(expr), [MathLine(answer)], [Step("Write each part with \(base)^\(x)", "Adding powers is multiplying, and \(base)^(2\(x)) is (\(base)^\(x))².", lines)])
    }
}
