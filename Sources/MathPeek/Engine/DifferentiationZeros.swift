import Foundation

/// Where a function is nought: every place, exactly. What a stationary point, a given gradient and
/// an increasing function all come down to.
extension Differentiation {
    typealias Range = CalculusWords.Range

    /// All of the zeros of `f` that are in the ranges given, smallest first; nil where they can't
    /// be found exactly or one might have been missed.
    static func zeros(_ f: Expr, _ x: String, within ranges: [Range] = []) -> [Expr]? {
        let mine = ranges.filter { $0.letter == x }
        let simple = Simplify.run(f)
        guard simple.symbols.isSubset(of: [x]), let found = exact(simple, x, mine, 0) else { return nil }
        var kept: [(Expr, Double)] = []
        for root in found {
            let root = neat(root)
            guard let value = root.evaluate() else { return nil }
            guard mine.allSatisfy({ $0.contains(value) }), !kept.contains(where: { abs($0.1 - value) < 1e-9 }) else { continue }
            // (A zero of the top of a fraction isn't one where the bottom is nought too.)
            guard let there = simple.evaluate([x: value]) else { continue }
            guard abs(there) < 1e-6 * max(1, abs(value)) else { return nil }
            kept.append((root, value))
        }
        // The graph has the last word: nowhere else may it cross the axis.
        let low = mine.compactMap { $0.low?.evaluate() }.max() ?? -60, high = mine.compactMap { $0.high?.evaluate() }.min() ?? 60
        guard low < high else { return nil }
        for (a, b) in [(low, high), (max(low, -4), min(high, 4))] where a < b {
            for seen in crossings(of: simple, x, in: a...b) where mine.allSatisfy({ $0.contains(seen) }) && !kept.contains(where: { abs($0.1 - seen) < 1e-5 * max(1, abs(seen)) }) { return nil }
        }
        return kept.sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// Where a graph goes through the axis, seen by trying values. (Not where it only gets close
    /// to it, as x e^(−x) does.)
    private static func crossings(of f: Expr, _ x: String, in range: ClosedRange<Double>) -> [Double] {
        var found: [Double] = [], previous: (Double, Double)?
        for k in 0...3000 {
            // (Not on the whole numbers, where a zero would be stepped on and not through.)
            let t = range.lowerBound + (range.upperBound - range.lowerBound) * (Double(k) + 0.123) / 3000.2
            guard let v = f.evaluate([x: t]), v != 0 else { previous = nil; continue }
            if let (pt, pv) = previous, (pv < 0) != (v < 0) {
                var (low, high) = (pt, t), isWhole = true
                for _ in 0..<80 {
                    let middle = (low + high) / 2
                    guard let there = f.evaluate([x: middle]) else { isWhole = false; break }
                    if (there < 0) == (pv < 0) { low = middle } else { high = middle }
                }
                // (A jump from one side to the other, at a break in the graph, isn't one.)
                if isWhole, abs(f.evaluate([x: (low + high) / 2]) ?? 1) < 1e-6 * max(1, max(abs(pv), abs(v))) { found.append((low + high) / 2) }
            }
            previous = (t, v)
        }
        return found
    }

    private static func exact(_ f: Expr, _ x: String, _ ranges: [Range], _ depth: Int) -> [Expr]? {
        guard depth < 8 else { return nil }
        guard f.contains(x) else { return f.isZero ? nil : [] }
        switch f {
        case .symbol: return [.zero]
        case .multiply(let factors):
            var all: [Expr] = []
            for factor in factors where factor.contains(x) {
                guard let some = exact(factor, x, ranges, depth + 1) else { return nil }
                all += some
            }
            return all
        case .power(let base, let exponent):
            // A power of e, or of any positive number, is never nought; nor is 1 over anything.
            if exponent.contains(x) { return !base.contains(x) && (base.evaluate() ?? 0) > 0 ? [] : nil }
            guard let e = exponent.number else { return nil }
            return e.isNegative ? [] : exact(base, x, ranges, depth + 1)
        case .function(let function, let inside):
            switch function {
            case .ln, .log: return exact(Simplify.run(inside - .one), x, ranges, depth + 1)
            case .abs: return exact(inside, x, ranges, depth + 1)
            case .sec, .csc: return []
            default: return turns(f, x, ranges)
            }
        case .add(let terms):
            if let polynomial = Polynomial(f, in: x) { return zeros(of: polynomial) }
            // 4πr³ − 1000 and πr² − 6r: whole powers, with numbers like π in front of them.
            if !f.containsTrig, let form = PolynomialForm(f, in: x), form.degree >= 1 {
                let powers = (0...form.degree).filter { !form.coefficient($0).isZero }
                let (last, first) = (form.coefficient(form.degree), powers.first ?? 0)
                guard last.evaluate() != nil else { return nil }
                let atNought: [Expr] = first > 0 ? [.zero] : []
                if powers.count == 1 { return [.zero] }
                if powers.count == 2 {
                    return rootsOfPower(form.degree - first, Simplify.run(-(form.coefficient(first) / last))).map { atNought + $0 }
                }
                if powers.count == 3, form.degree - first == 2 {
                    let (a, b, c) = (last, form.coefficient(first + 1), form.coefficient(first))
                    let inside = Simplify.run(b * b - .integer(4) * a * c)
                    guard let size = inside.evaluate() else { return nil }
                    if size < 0 { return atNought }
                    return atNought + [-.one, .one].map { sign in neat((-b + sign * Simplify.run(inside.squareRoot())) / (.two * a)) }
                }
            }
            if f.containsTrig { 
                let (common, rest) = shared(terms)
                if !common.isEmpty, let rest, rest != f {
                    // e^(−x)(cos x − sin x): the power of e is never nought.
                    var all: [Expr] = []
                    for factor in common + [rest] { guard let some = exact(factor, x, ranges, depth + 1) else { return nil }; all += some }
                    return all
                }
                return turns(f, x, ranges)
            }
            let (common, rest) = shared(terms)
            if !common.isEmpty, let rest, rest != f {
                var all: [Expr] = []
                for factor in common + [rest] { guard let some = exact(factor, x, ranges, depth + 1) else { return nil }; all += some }
                return all
            }
            return inAnother(f, x, ranges, depth) ?? {
                let whole = Simplify.together(f)
                return whole == f ? nil : exact(Simplify.numeratorAndDenominator(whole).0, x, ranges, depth + 1)
            }()
        default: return nil
        }
    }

    /// The zeros of a polynomial: fractions first, then what's left as a quadratic.
    static func zeros(of polynomial: Polynomial) -> [Expr]? {
        var left = polynomial, found: [Expr] = []
        for root in polynomial.rationalRoots {
            found.append(.number(.exact(root)))
            guard let negative = Rational(0) - root else { return nil }
            let factor = Polynomial([negative, Rational(1)], variable: polynomial.variable)
            while left.degree >= 1, let (quotient, remainder) = left.divided(by: factor), remainder.isZero { left = quotient }
        }
        if left.degree <= 0 { return found }
        if left.degree == 2 {
            let (a, b, c) = (Expr.number(.exact(left.coefficient(2))), Expr.number(.exact(left.coefficient(1))), Expr.number(.exact(left.coefficient(0))))
            let inside = Simplify.run(b * b - .integer(4) * a * c)
            guard let size = inside.evaluate() else { return nil }
            if size < 0 { return found }
            let root = Simplify.run(inside.squareRoot())
            return found + [-.one, .one].map { sign in neat((-b + sign * root) / (.two * a)) }
        }
        // In powers of x²: x⁴ − 8x² + 3.
        if left.coefficients.indices.allSatisfy({ $0 % 2 == 0 || left.coefficient($0).isZero }), let squares = zeros(of: Polynomial(stride(from: 0, through: left.degree, by: 2).map(left.coefficient), variable: left.variable)) {
            return found + squares.flatMap { square -> [Expr] in
                guard let size = square.evaluate(), size >= 0 else { return [] }
                let root = neat(square.squareRoot())
                return [neat(-root), root]
            }
        }
        // x³ = 250
        if left.degree >= 1, (1..<left.degree).allSatisfy({ left.coefficient($0).isZero }), let value = left.coefficient(0) / left.coefficient(left.degree), let other = Rational(0) - value, let roots = rootsOfPower(left.degree, .number(.exact(other))) {
            return found + roots
        }
        return left.realRoots.isEmpty ? found : nil
    }

    /// xⁿ = value
    private static func rootsOfPower(_ n: Int, _ value: Expr) -> [Expr]? {
        guard n >= 1, let size = value.evaluate() else { return nil }
        if n == 1 { return [value] }
        if size == 0 { return [.zero] }
        if n % 2 == 0 {
            guard size > 0 else { return [] }
            let root = neat(.power(value, .fraction(1, n)))
            return [neat(-root), root]
        }
        let root = neat(.power(size < 0 ? Simplify.run(-value) : value, .fraction(1, n)))
        return [size < 0 ? neat(-root) : root]
    }

    /// What every term of a sum can be divided by, and what's left when it is. A letter on the
    /// bottom of a fraction comes out too: 2x − 16/x² is x⁻²(2x³ − 16).
    private static func shared(_ terms: [Expr]) -> ([Expr], Expr?) {
        let split = terms.map { term -> [Expr: Number] in
            let factors: [Expr] = if case .multiply(let parts) = term { parts } else { [term] }
            var powers: [Expr: Number] = [:]
            for factor in factors where factor.number == nil {
                let (base, exponent) = Simplify.asPower(factor)
                if let e = exponent.number { powers[base] = e } else { powers[factor] = .one }
            }
            return powers
        }
        var common: [Expr] = []
        for base in Set(split.flatMap(\.keys)) where !base.symbols.isEmpty {
            let powers = split.map { $0[base] ?? .zero }
            guard let least = powers.min(by: { $0.double < $1.double }), !least.isZero else { continue }
            common.append(Simplify.power(base, .number(least)))
        }
        // Powers of e, e^(−x) and x e^(−x), are the same factor when they're raised to the same thing.
        guard !common.isEmpty else { return ([], nil) }
        let rest = Simplify.expand(.add(terms.map { term in Simplify.run(.multiply([term] + common.map { .power($0, .minusOne) })) }))
        return (common, rest)
    }

    /// x + √x as u² + u, e^(2x) − 3e^x as u² − 3u, and a ln x + b.
    private static func inAnother(_ f: Expr, _ x: String, _ ranges: [Range], _ depth: Int) -> [Expr]? {
        // Powers of x that are fractions.
        var bottoms: [Int] = [], rates: [Rational] = [], logs = Set<Expr>()
        func look(_ e: Expr) {
            switch e {
            case .power(.symbol(x), let exponent): if let q = exponent.number?.rational { bottoms.append(q.denominator) }
            case .power(.constant(.e), let exponent):
                if let line = Polynomial(exponent, in: x), line.degree == 1, line.coefficient(0).isZero { rates.append(line.coefficient(1)) }
            case .power(let a, let b): look(a); look(b)
            case .add(let parts), .multiply(let parts): parts.forEach(look)
            case .function(.ln, let inside): logs.insert(inside)
            case .function(_, let a): look(a)
            default: break
            }
        }
        look(f)
        let u = "¤"
        if let q = bottoms.reduce(1, { Rational.lcm($0, $1) ?? $0 }) as Int?, q > 1 {
            func swap(_ e: Expr) -> Expr {
                switch e {
                case .symbol(x): return .power(.symbol(u), .integer(q))
                case .power(.symbol(x), let exponent): return .power(.symbol(u), Simplify.run(exponent * .integer(q)))
                case .power(let a, let b): return .power(swap(a), b)
                case .add(let parts): return .add(parts.map(swap))
                case .multiply(let parts): return .multiply(parts.map(swap))
                case .function(let g, let a): return .function(g, swap(a))
                default: return e
                }
            }
            let inU = Simplify.run(swap(f))
            guard !inU.contains(x), let found = exact(inU, u, [], depth + 1) else { return nil }
            return found.compactMap { root in (root.evaluate() ?? -1) < 0 && q % 2 == 0 ? nil : neat(.power(root, .integer(q))) }
        }
        if let first = rates.first, !f.containsTrig {
            // The slowest of them, which the others are whole powers of.
            let slowest = rates.min { abs($0.double) < abs($1.double) } ?? first
            func swap(_ e: Expr) -> Expr? {
                switch e {
                case .symbol(x): return nil
                case .power(.constant(.e), let exponent):
                    guard let line = Polynomial(exponent, in: x), line.degree == 1, line.coefficient(0).isZero, let times = line.coefficient(1) / slowest, times.isInteger else { return nil }
                    return .power(.symbol(u), .integer(times.numerator))
                case .power(let a, let b): return b.contains(x) ? nil : swap(a).map { .power($0, b) }
                case .add(let parts): let all = parts.compactMap(swap); return all.count == parts.count ? .add(all) : nil
                case .multiply(let parts): let all = parts.compactMap(swap); return all.count == parts.count ? .multiply(all) : nil
                case .function: return nil
                default: return e
                }
            }
            guard let inU = swap(f), let found = exact(Simplify.run(inU), u, [], depth + 1) else { return nil }
            return found.compactMap { root in (root.evaluate() ?? -1) <= 0 ? nil : neat(.function(.ln, root) / .number(.exact(slowest))) }
        }
        if logs.count == 1, let inside = logs.first {
            let line = f.replacing(.function(.ln, inside), with: .symbol(u))
            guard !line.contains(x), let polynomial = Polynomial(line, in: u), let values = zeros(of: polynomial) else { return nil }
            var all: [Expr] = []
            for value in values {
                guard let form = PolynomialForm(Simplify.run(inside), in: x), form.degree == 1 else { return nil }
                all.append(neat((.power(.constant(.e), value) - form.coefficient(0)) / form.coefficient(1)))
            }
            return all
        }
        return nil
    }

    /// Where something with a sin or a cos in it is nought, between the values the question gives:
    /// with none given there's no end of them.
    private static func turns(_ f: Expr, _ x: String, _ ranges: [Range]) -> [Expr]? {
        guard let low = ranges.compactMap({ $0.low?.evaluate() }).max(), let high = ranges.compactMap({ $0.high?.evaluate() }).min(), low < high, high - low < 60 else { return nil }
        var found = Solver.roots(of: f, x, in: low...high)
        // Where it touches the axis without crossing, it's level there.
        for level in Solver.roots(of: Simplify.run(Calculus.derivative(f, x)), x, in: low...high) where abs(f.evaluate([x: level]) ?? 1) < 1e-9 && !found.contains(where: { abs($0 - level) < 1e-6 }) { found.append(level) }
        return found.map { value in
            for bottom in [1, 2, 3, 4, 5, 6, 8, 9, 10, 12, 15, 16, 18, 24] {
                let top = value / .pi * Double(bottom)
                if abs(top - top.rounded()) < 1e-8 { return Simplify.run(.fraction(Int(top.rounded()), bottom) * .pi) }
            }
            return .number(.real(value))
        }
    }
}
