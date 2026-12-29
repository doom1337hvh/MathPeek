import Foundation

/// Working for sums the engine only gives the answer to: powers inside a longer sum, ln and e undoing each other.
enum ExactSteps {
    /// 9^(1/2) + 8^(−1/3): each power on its own, before the adding. None where no part has a power that's a fraction or negative.
    static func powersFirst(_ terms: [Expr]) -> [Step] {
        func hasPower(_ expr: Expr) -> Bool {
            switch expr {
            case .power(let base, let exponent):
                guard base.symbols.isEmpty, exponent != .minusOne, let index = Simplify.run(exponent).number?.rational else { return hasPower(base) }
                return !index.isInteger || index.numerator < 0
            case .multiply(let parts): return parts.contains(where: hasPower)
            default: return false
            }
        }
        let lines = terms.filter(hasPower).map { MathLine($0, Simplify.run($0)) }
        guard !lines.isEmpty, lines.allSatisfy({ $0.parts[1].number?.rational != nil && Format.text($0.parts[0]) != Format.text($0.parts[1]) }) else { return [] }
        return [Step("Work out each power first", "The bottom of a fraction power is a root, and the top is a power. A minus power means 1 over it.", lines)]
    }

    /// ln e³, e^(2 ln 3), ln(1/e²): what each comes to without a calculator. None unless every log and every power of e in it goes.
    static func logsUndone(_ expr: Expr) -> [Step] {
        let e = Expr.constant(.e)
        func has(_ part: Expr, _ test: (Expr) -> Bool) -> Bool {
            if test(part) { return true }
            switch part {
            case .add(let parts), .multiply(let parts): return parts.contains { has($0, test) }
            case .power(let base, let exponent): return has(base, test) || has(exponent, test)
            case .function(_, let inside): return has(inside, test)
            default: return false
            }
        }
        func isLog(_ part: Expr) -> Bool { if case .function(.ln, _) = part { true } else { false } }
        var lines: [MathLine] = [], isWhole = true, takesNumberIn = false
        func look(_ part: Expr) {
            switch part {
            case .add(let parts), .multiply(let parts): parts.forEach(look)
            case .function(.ln, let inside) where has(inside, { $0 == e }): add(part)
            case .power(e, let index) where has(index, isLog):
                if !isLog(index) { takesNumberIn = true }
                add(part)
            case .number, .symbol: break
            default: isWhole = false
            }
        }
        func add(_ part: Expr) {
            let value = Simplify.run(part)
            guard !has(value, { $0 == e || isLog($0) }) else { isWhole = false; return }
            lines.append(MathLine(part, value))
        }
        look(expr)
        guard isWhole, !lines.isEmpty else { return [] }
        return [Step("Use ln and e to undo each other", "ln(eᵃ) = a, and e^(ln a) = a.\(takesNumberIn ? " Take any number in front of the ln inside first: n ln a = ln aⁿ." : " Write roots and fractions as powers of e first.")", lines)]
    }
}
