import Foundation

/// Inequalities that aren't a straight line: |2x + 1| ≥ 7, 3/(x − 2) < 1, 2^x > 100, cubics. The two sides are made equal, and a value
/// is tried on each stretch of the number line in between.
enum PureInequalities {
    struct Condition { var left: Expr, relation: String, right: Expr }
    struct Stretch { var from: Expr?; var isFromIn: Bool; var to: Expr?; var isToIn: Bool }
    struct Answer { var lines: [MathLine]; var steps: [Step]; var note: String?; var stretches: [Stretch] = [] }

    /// Every value of `x` that fits all the conditions. Nil unless the ends are known exactly.
    static func solve(_ conditions: [Condition], _ x: String) -> Answer? {
        var ends: [Expr] = [], crossings: [Expr] = []
        for condition in conditions {
            let sides = [condition.left, condition.right]
            guard sides.allSatisfy({ $0.symbols.isSubset(of: [x]) && !$0.containsTrig && !ExactEquations.hasDecimal($0) }) else { return nil }
            // Where the sides are equal,
            let difference = Simplify.run(condition.left - condition.right)
            guard difference.contains(x) else { return nil }
            guard let equal = zeros(of: difference, x) else { return nil }
            crossings += equal
            // and where one of them isn't defined.
            for side in sides {
                for hole in holes(in: side, x) {
                    guard let places = zeros(of: hole, x) else { return nil }
                    ends += places
                }
            }
        }
        let points = sorted(crossings + ends)
        let places = points.compactMap { $0.evaluate() }
        guard places.count == points.count else { return nil }
        func holds(_ value: Double, allowing: Double = 0) -> Bool {
            conditions.allSatisfy { condition in
                guard let l = condition.left.evaluate([x: value]), let r = condition.right.evaluate([x: value]) else { return false }
                let isEqual = abs(l - r) < 1e-9 * max(1, abs(l), abs(r))
                switch condition.relation {
                case "<": return l < r && !isEqual
                case ">": return l > r && !isEqual
                case "≤": return l < r || isEqual
                default: return l > r || isEqual
                }
            }
        }
        // Each stretch, with a plain number in it to try, and each point between.
        var pieces: [(from: Expr?, isFromIn: Bool, to: Expr?, isToIn: Bool)] = [], tried: [MathLine] = []
        for index in 0...points.count {
            let from = index > 0 ? places[index - 1] : nil, to = index < places.count ? places[index] : nil
            let value = trial(from, to)
            let isIn = holds(value)
            if conditions.count == 1, points.count <= 4 {
                let condition = conditions[0], number = Expr.number(Rational.make(Int((value * 4).rounded()), 4).flatMap { $0.double == value ? .exact($0) : nil } ?? .real(value))
                func side(_ expr: Expr) -> Expr? {
                    let exact = Simplify.run(expr.substituting(x, with: number))
                    if exact.number?.rational != nil { return exact }
                    return expr.evaluate([x: value]).map { .number(.real(($0 * 1000).rounded() / 1000)) }
                }
                if let l = side(condition.left), let r = side(condition.right) {
                    tried.append(MathLine(l, r, relation: isIn ? condition.relation : ["<": "≥", ">": "≤", "≤": ">", "≥": "<"][condition.relation]!, suffix: "when \(x) = \(Format.text(number)), so this part \(isIn ? "fits" : "doesn't")"))
                } else {
                    tried.append(MathLine(.symbol("nothing"), .symbol("when \(x) = \(Format.text(number))"), relation: "comes out"))
                }
            }
            if isIn {
                let start: Expr? = index > 0 ? points[index - 1] : nil, end: Expr? = index < points.count ? points[index] : nil
                // (Joined on to the stretch before, where the point between fits too.)
                if let last = pieces.last, last.isToIn, let edge = last.to?.evaluate(), let from, abs(edge - from) < 1e-12 {
                    pieces[pieces.count - 1].to = end
                    pieces[pieces.count - 1].isToIn = to.map { holds($0) } ?? false
                } else {
                    pieces.append((start, from.map { holds($0) } ?? false, end, to.map { holds($0) } ?? false))
                }
            } else if index < points.count, holds(places[index]) {
                // A point on its own, unless the next stretch takes it in.
                let next = trial(places[index], index + 1 < places.count ? places[index + 1] : nil)
                if !holds(next) { pieces.append((points[index], true, points[index], true)) }
            }
        }
        var steps: [Step] = []
        let shown = sorted(crossings)
        if !shown.isEmpty { steps.append(Step("Find where the two sides are equal", "Solve it with an equals sign in place of the inequality sign.", shown.map { MathLine(.symbol(x), $0) })) }
        if !ends.isEmpty { steps.append(Step("Mark where it isn't defined", "Look for a value that would make you divide by 0, or that a root or log can't take.", sorted(ends).map { MathLine(.symbol(x), $0, relation: "≠") })) }
        steps.append(Step("Try a value on each part of the number line", points.isEmpty ? "The two sides are never equal, so one value settles it." : "It can only change from true to false at \(points.count == 1 ? "that value" : "those values"). Try an easy number in each part, to see which fit.", tried))
        if pieces.isEmpty { return Answer(lines: [], steps: steps, note: "There's no solution: no value of \(x) fits.") }
        if pieces.count == 1, pieces[0].from == nil, pieces[0].to == nil { return Answer(lines: [], steps: steps, note: "Every value of \(x) works.") }
        return Answer(lines: pieces.map { line(x, from: $0.from, isFromIn: $0.isFromIn, to: $0.to, isToIn: $0.isToIn) }, steps: steps, note: nil, stretches: pieces.map { Stretch(from: $0.from, isFromIn: $0.isFromIn, to: $0.to, isToIn: $0.isToIn) })
    }

    /// x > 3, x ≤ −1, −2 < x < 8, or x = 0 for a single point.
    static func line(_ x: String, from: Expr?, isFromIn: Bool, to: Expr?, isToIn: Bool) -> MathLine {
        switch (from, to) {
        case (nil, let to?): return MathLine(.symbol(x), to, relation: isToIn ? "≤" : "<")
        case (let from?, nil): return MathLine(.symbol(x), from, relation: isFromIn ? "≥" : ">")
        case (let from?, let to?):
            if from == to { return MathLine(.symbol(x), from) }
            return MathLine(.symbol("\(Format.text(from)) \(isFromIn ? "≤" : "<") \(x) \(isToIn ? "≤" : "<") \(Format.text(to))"))
        default: return MathLine(.symbol(x), .symbol("any value"))
        }
    }

    /// {x: x < −2} ∪ {x: x > 5}
    static func inSetNotation(_ lines: [MathLine], _ x: String) -> MathLine {
        MathLine(.symbol(lines.map { "{\(x): \($0.text)}" }.joined(separator: " ∪ ")))
    }

    private static func trial(_ from: Double?, _ to: Double?) -> Double {
        switch (from, to) {
        case (nil, nil): return 0
        case (nil, let to?): return to > 0 ? 0 : to.rounded(.up) - 1
        case (let from?, nil): return from < 0 ? 0 : from.rounded(.down) + 1
        case (let from?, let to?):
            if from < 0, to > 0 { return 0 }
            let whole = from.rounded(.down) + 1
            if whole < to { return whole }
            let quarter = (from * 4).rounded(.down) / 4 + 0.25
            return quarter < to ? quarter : (from + to) / 2
        }
    }

    /// Where an expression is zero, exactly: nil if that can't be said.
    private static func zeros(of expr: Expr, _ x: String) -> [Expr]? {
        let equation = Equation(left: expr, right: .zero)
        let problem = Problem(kind: .solve([equation], unknowns: [x]), text: "", usesDecimals: false)
        guard let solution = Solver.single(equation, x, problem) else { return nil }
        if solution.answers.isEmpty { return solution.note?.hasPrefix("There's no solution") == true || solution.note?.contains("no real solutions") == true || solution.note?.contains("No real solutions") == true ? [] : nil }
        let values = solution.answers.compactMap { $0.relation == "=" && $0.parts.count == 2 && $0.parts[0] == .symbol(x) ? $0.parts[1] : nil }
        return values.count == solution.answers.count && !values.contains(where: ExactEquations.hasDecimal) ? values : nil
    }

    /// What can't be zero (or less) in it: what's divided by, what a log is of, what's under a square root.
    private static func holes(in expr: Expr, _ x: String) -> [Expr] {
        switch expr {
        case .number, .symbol, .constant: return []
        case .add(let parts), .multiply(let parts): return parts.flatMap { holes(in: $0, x) }
        case .power(let base, let exponent):
            var found = holes(in: base, x) + holes(in: exponent, x)
            if base.contains(x), let power = exponent.number, power.isNegative || power.rational?.isInteger == false { found.append(base) }
            return found
        case .function(let function, let argument):
            return holes(in: argument, x) + (function == .ln || function == .log ? (argument.contains(x) ? [argument] : []) : [])
        }
    }

    private static func sorted(_ values: [Expr]) -> [Expr] {
        var unique: [Expr] = []
        for value in values where !unique.contains(where: { abs(($0.evaluate() ?? .nan) - (value.evaluate() ?? .nan)) < 1e-10 }) { unique.append(value) }
        return unique.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
    }
}
