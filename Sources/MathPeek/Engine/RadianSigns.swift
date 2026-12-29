import Foundation

/// Sines of numbers in radians, as they're shown. What's drawn once a sum is worked out goes by the app's own setting, and in
/// degrees that writes sin 1.1 as sin 1.1°. In a question worked in radians the number is put in brackets instead: sin(1.1).
extension Solution {
    func withoutDegreeSigns() -> Solution {
        func plain(_ expr: Expr) -> Expr {
            switch expr {
            case .number, .symbol, .constant: return expr
            case .add(let parts): return .add(parts.map(plain))
            case .multiply(let parts): return .multiply(parts.map(plain))
            case .power(let base, let exponent): return .power(plain(base), plain(exponent))
            case .function(let function, let inside):
                // (A product of one thing is that thing, and is written in brackets.)
                if function.takesAngle, case .number(let value) = inside, !value.isNegative { return .function(function, .multiply([inside])) }
                return .function(function, plain(inside))
            }
        }
        func plain(_ line: MathLine) -> MathLine {
            guard line.parts.contains(where: \.containsTrig) else { return line }
            var line = line
            line.parts = line.parts.map { plain($0) }
            return line
        }
        var solution = self
        solution.question = plain(question)
        solution.answers = answers.map { plain($0) }
        solution.answerSets = answerSets?.map { $0.map { plain($0) } }
        solution.steps = steps.map { step in
            guard step.lines.contains(where: { $0.parts.contains(where: \.containsTrig) }) else { return step }
            var step = step
            step.lines = step.lines.map { plain($0) }
            return step
        }
        return solution
    }
}
