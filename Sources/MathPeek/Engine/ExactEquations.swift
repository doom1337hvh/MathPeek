import Foundation

/// Equations with the unknown in a power, a log or a modulus, solved exactly the way they're done by hand: the logs made into one,
/// both sides written as powers of the same number, y put for 2^x, the modulus taken off both ways.
enum ExactEquations {
    struct Found {
        var answers: [Expr]
        var steps: [Step]
        var note: String?
        /// The answer where it isn't a list of values: x ≤ 2.
        var lines: [MathLine]?
    }

    /// How many equations made from other equations this one is inside.
    @TaskLocal private static var depth = 0

    /// Nil where none of these ways fits, or where what comes out isn't exact.
    static func solve(_ equation: Equation, _ x: String) -> Found? {
        depth < 5 ? $depth.withValue(depth + 1) { solved(equation, x) } : nil
    }

    private static func solved(_ equation: Equation, _ x: String) -> Found? {
        guard equation.left.symbols.union(equation.right.symbols) == [x], !equation.left.containsTrig, !equation.right.containsTrig else { return nil }
        // (Term by term: taking away "ln x − ln 2" takes away ln x and adds ln 2.)
        let side = Simplify.run(.add(terms(Simplify.run(equation.left)) + terms(Simplify.run(equation.right)).map { Simplify.run(-$0) }))
        guard side.contains(x), !hasDecimal(side) else { return nil }
        if hasModulus(side, x) { return modulus(equation, side, x) }
        let found = factors(side, x) ?? logs(side, x) ?? hiddenLog(side, x) ?? exponentials(side, x) ?? hiddenRoot(side, x)
        guard var found else { return nil }
        // Whatever the way there, only what fits the equation is an answer.
        let fitting = found.answers.filter { fits($0, equation, x) }
        guard fitting.count == found.answers.count else { return nil }
        found.answers = sorted(found.answers)
        return found
    }

    /// (ln 8 + 9)/3 as ln 2 + 3: a log divided by a number that its inside is a power for.
    static func neat(_ value: Expr) -> Expr {
        guard value.containsFunction || value.symbols.isEmpty, value.number == nil else { return value }
        // −1/(3 − e²) is 1/(e² − 3), and −(ln 2 − 4) is 4 − ln 2: the minus goes into the bracket where something in it is taken away.
        if case .multiply(var parts) = value, let sign = parts.firstIndex(where: { $0.number?.isNegative == true }), let index = parts.firstIndex(where: { factor in
            if case .add = factor { return true }
            if case .power(.add, .minusOne) = factor { return true }
            return false
        }) {
            func turned(_ terms: [Expr]) -> Expr? {
                let other = terms.map { Simplify.run(-$0) }
                func isTaken(_ term: Expr) -> Bool { Simplify.splitCoefficient(term).0.isNegative || term.number?.isNegative == true }
                let plus = other.filter { !isTaken($0) }
                return plus.isEmpty || plus.count < terms.count - plus.count ? nil : .add(plus + other.filter(isTaken))
            }
            var bracket: Expr?
            if case .add(let terms) = parts[index] { bracket = turned(terms) }
            if case .power(.add(let terms), let power) = parts[index] { bracket = turned(terms).map { .power($0, power) } }
            if let bracket, let number = parts[sign].number {
                parts[index] = bracket
                let size = number * Number.exact(Rational(-1))
                if size.isOne { parts.remove(at: sign) } else { parts[sign] = .number(size) }
                return parts.count == 1 ? parts[0] : .multiply(parts)
            }
        }
        var logs: [(times: Rational, of: Rational)] = [], rest: [Expr] = []
        for term in terms(Simplify.expand(value)) {
            if term.number != nil { rest.append(term); continue }
            let (number, other) = Simplify.splitCoefficient(term)
            guard case .function(.ln, .number(let inside)) = other, let times = number.rational, let of = inside.rational else { return value }
            logs.append((times, of))
        }
        guard logs.count == 1, logs[0].times.denominator > 1, logs[0].of.numerator > 0, let top = Rational.exactRoot(logs[0].of.numerator, logs[0].times.denominator),
              let bottom = Rational.exactRoot(logs[0].of.denominator, logs[0].times.denominator), let root = Rational.make(top, bottom) else { return value }
        return Simplify.run(.add(rest + [.multiply([.integer(logs[0].times.numerator), .function(.ln, .number(.exact(root)))])]))
    }

    // MARK: Helpers

    /// The exact solutions of an equation, with their steps: nil if there might be others or they're only approximate.
    static func exact(_ equation: Equation, _ x: String) -> (values: [Expr], steps: [Step])? {
        let problem = Problem(kind: .solve([equation], unknowns: [x]), text: "", usesDecimals: false)
        guard let solution = Solver.single(equation, x, problem), solution.note?.hasPrefix("Every value") != true, solution.note?.hasPrefix("No solutions between") != true else { return nil }
        let values = solution.answers.compactMap { $0.relation == "=" && $0.parts.count == 2 && $0.parts[0] == .symbol(x) ? $0.parts[1] : nil }
        guard values.count == solution.answers.count, !values.contains(where: hasDecimal) else { return nil }
        return (values, solution.steps.filter { $0.title != "Check" })
    }

    /// The equation with its decimals as exact fractions, where its letter is in a power or a log. Otherwise as it is.
    static func withExactDecimals(_ equation: Equation, _ unknown: String?) -> Equation {
        guard hasDecimal(equation.left) || hasDecimal(equation.right), let x = unknown ?? Parser.mainVariable(equation.left.symbols.union(equation.right.symbols)), isRaised(equation.left, x) || isRaised(equation.right, x),
              let left = exactDecimals(equation.left), let right = exactDecimals(equation.right) else { return equation }
        return Equation(left: left, right: right)
    }

    /// Whether the letter is up in a power, or in a log.
    private static func isRaised(_ expr: Expr, _ x: String) -> Bool {
        switch expr {
        case .number, .symbol, .constant: false
        case .add(let parts), .multiply(let parts): parts.contains { isRaised($0, x) }
        case .power(let base, let exponent): exponent.contains(x) || isRaised(base, x)
        case .function(let function, let argument): (function == .ln || function == .log) && argument.contains(x)
        }
    }

    private static func exactDecimals(_ expr: Expr) -> Expr? {
        func all(_ parts: [Expr]) -> [Expr]? {
            let exact = parts.compactMap(exactDecimals)
            return exact.count == parts.count ? exact : nil
        }
        switch expr {
        case .number(let value):
            guard value.rational == nil else { return expr }
            return RoundedNumber.exact(value.double).map { .number(.exact($0)) }
        case .symbol, .constant: return expr
        case .add(let parts): return all(parts).map { .add($0) }
        case .multiply(let parts): return all(parts).map { .multiply($0) }
        case .power(let base, let exponent): return exactDecimals(base).flatMap { base in exactDecimals(exponent).map { .power(base, $0) } }
        case .function(let function, let argument): return exactDecimals(argument).map { .function(function, $0) }
        }
    }

    static func hasDecimal(_ expr: Expr) -> Bool {
        switch expr {
        case .number(let value): value.rational == nil
        case .symbol, .constant: false
        case .add(let parts), .multiply(let parts): parts.contains(where: hasDecimal)
        case .power(let base, let exponent): hasDecimal(base) || hasDecimal(exponent)
        case .function(_, let argument): hasDecimal(argument)
        }
    }

    static func hasModulus(_ expr: Expr, _ x: String) -> Bool { !moduluses(expr, x).isEmpty }

    /// What each modulus with `x` in it is of.
    private static func moduluses(_ expr: Expr, _ x: String) -> [Expr] {
        switch expr {
        case .number, .symbol, .constant: []
        case .add(let parts), .multiply(let parts): parts.flatMap { moduluses($0, x) }
        case .power(let base, let exponent): moduluses(base, x) + moduluses(exponent, x)
        case .function(.abs, let argument): argument.contains(x) ? [argument] + moduluses(argument, x) : []
        case .function(_, let argument): moduluses(argument, x)
        }
    }

    private static func fits(_ value: Expr, _ equation: Equation, _ x: String) -> Bool {
        guard let v = value.evaluate(), let l = equation.left.evaluate([x: v]), let r = equation.right.evaluate([x: v]) else { return false }
        return abs(l - r) < 1e-7 * max(1, abs(l), abs(r))
    }

    private static func sorted(_ values: [Expr]) -> [Expr] {
        var unique: [Expr] = []
        for value in values where !unique.contains(where: { abs(($0.evaluate() ?? .nan) - (value.evaluate() ?? .nan)) < 1e-10 }) { unique.append(value) }
        return unique.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
    }

    private static func terms(_ expr: Expr) -> [Expr] { if case .add(let parts) = expr { parts } else { [expr] } }
    private static func factorList(_ expr: Expr) -> [Expr] { if case .multiply(let parts) = expr { parts } else { [expr] } }

    /// The letter to put for the thing that keeps coming up.
    private static func stand(_ x: String) -> String { x == "y" ? "u" : "y" }

    /// The number this is a whole power of, taken as far as it goes: 8 is 2³, 1/9 is 3⁻², 4/9 is (3/2)⁻². (1 is a power of anything, and
    /// gives nil.)
    static func primitive(_ value: Rational) -> (base: Rational, power: Int)? {
        guard value.numerator > 0, value != Rational(1) else { return nil }
        let isUpsideDown = value < Rational(1)
        let (top, bottom) = isUpsideDown ? (value.denominator, value.numerator) : (value.numerator, value.denominator)
        for power in stride(from: 40, through: 2, by: -1) {
            guard let a = Rational.exactRoot(top, power), let b = Rational.exactRoot(bottom, power), let base = Rational.make(a, b), base != Rational(1) else { continue }
            return (base, isUpsideDown ? -power : power)
        }
        guard let base = Rational.make(top, bottom) else { return nil }
        return (base, isUpsideDown ? -1 : 1)
    }

    /// log of `a` to the base `b` where it's a whole number or a fraction: log₄ 8 is 3/2.
    static func exactLog(_ a: Rational, base b: Rational) -> Rational? {
        if a == Rational(1) { return Rational(0) }
        guard let top = primitive(a), let bottom = primitive(b), top.base == bottom.base else { return nil }
        return Rational.make(top.power, bottom.power)
    }

    // MARK: Something times something is zero

    /// (x − 2)eˣ = 0, x²eˣ = 4eˣ: whatever is in every term comes out in front, and one of the factors must be zero.
    private static func factors(_ side: Expr, _ x: String) -> Found? {
        var parts = factorList(side), steps: [Step] = []
        if case .add(let sum) = side {
            guard let first = sum.first else { return nil }
            // What's in every term: a power of x, or an e to the same power.
            var common: [Expr] = []
            for factor in factorList(first) where factor.contains(x) {
                let (base, exponent) = Simplify.asPower(factor)
                let others = sum.map { term in factorList(term).map(Simplify.asPower).first { $0.0 == base }?.1 }
                guard !others.contains(where: { $0 == nil }) else { continue }
                if exponent.number != nil {
                    let powers = others.compactMap { $0?.number?.rational }
                    guard powers.count == sum.count, let least = powers.min(by: { $0 < $1 }), least.numerator > 0 else { continue }
                    common.append(Simplify.power(base, .number(.exact(least))))
                } else if others.allSatisfy({ $0 == exponent }) {
                    // (The same power in every term: e^x − e^(−x) has nothing to take out.)
                    common.append(factor)
                }
            }
            guard !common.isEmpty else { return nil }
            let inner = Simplify.expand(Simplify.add(sum.map { Simplify.multiply([$0] + common.map { Simplify.power($0, .minusOne) }) }))
            guard common.contains(where: { $0.contains(x) }), inner.contains(x) else { return nil }
            parts = common + [inner]
            steps.append(Step("Take out \(Format.text(Simplify.multiply(common))) as a common factor", "", [MathLine(.multiply(parts), .zero)]))
        }
        let withX = parts.filter { $0.contains(x) }
        guard withX.count > 1 || (withX.count == 1 && Simplify.asPower(withX[0]).0.contains(x) && parts.count > 1) else { return nil }
        guard withX.contains(where: { PolynomialForm($0, in: x) == nil }) else { return nil }
        var values: [Expr] = [], lines: [MathLine] = [], never: [String] = []
        for part in withX {
            let (base, exponent) = Simplify.asPower(part)
            if !base.contains(x) {
                guard (base.evaluate() ?? 0) > 0 else { return nil }
                never.append(Format.text(part))
                continue
            }
            guard let power = exponent.number?.rational else { return nil }
            // (Something it's divided by can't be zero, and doesn't make the whole zero.)
            if power.numerator < 0 { continue }
            guard let (found, _) = exact(Equation(left: base, right: .zero), x) else { return nil }
            lines += found.map { MathLine(.symbol(x), $0) }
            values += found
        }
        // (ln x isn't defined at 0, whatever it's multiplied by.)
        let zero = Equation(left: side, right: .zero)
        let kept = values.filter { fits($0, zero, x) }
        steps.append(Step("Set each factor to zero", "If a product is zero, one of its factors is zero." + (never.isEmpty ? "" : " \(never.joined(separator: " and ")) is always positive, so it's never zero."), lines))
        if kept.count < values.count { steps.append(Step("Leave out what the equation can't take", "", kept.map { MathLine(.symbol(x), $0) })) }
        return Found(answers: kept, steps: steps, note: kept.isEmpty ? "There's no solution: none of the factors can be zero." : nil)
    }

    // MARK: Logs

    /// What a log is to the base of.
    private enum Base: Equatable {
        case e, ten, number(Rational)
        func text(_ argument: Expr) -> String {
            let inside = Format.isAtomic(argument) ? " " + Format.text(argument) : "(" + Format.text(argument) + ")"
            switch self {
            case .e: return "ln" + inside
            case .ten: return "log" + inside
            case .number(let value): return Logs.name(value) + inside
            }
        }
        var expr: Expr {
            switch self {
            case .e: .constant(.e)
            case .ten: .integer(10)
            case .number(let value): .number(.exact(value))
            }
        }
    }

    /// e^(… ln 2 …): a log undone one step at a time, where the laws of logs give a plain number.
    static func isTangled(_ expr: Expr) -> Bool {
        switch expr {
        case .number, .symbol, .constant: false
        case .add(let parts), .multiply(let parts): parts.contains(where: isTangled)
        case .power(let base, let exponent): exponent.containsFunction || isTangled(base)
        case .function(_, let argument): isTangled(argument)
        }
    }

    /// Logs with other letters in them, log₃(3b + 1) − log₃(a − 2) = −1, as an equation without logs. Nil unless every term is a log to
    /// the same base or a number.
    static func withoutLogs(_ equation: Equation) -> (equation: Equation, steps: [Step])? {
        let side = Simplify.run(.add(terms(Simplify.run(equation.left)) + terms(Simplify.run(equation.right)).map { Simplify.run(-$0) }))
        var constant = Rational(0), found: [LogTerm] = [], others: [Expr] = []
        for term in terms(side) {
            if let number = term.number {
                guard let rational = number.rational, let sum = constant + rational else { return nil }
                constant = sum
            } else if !term.containsFunction {
                // (The 2x of ln y = 2x + ln 5.)
                others.append(term)
            } else {
                guard let log = logTerm(term) else { return nil }
                found.append(log)
            }
        }
        guard let base = found.first?.base, found.allSatisfy({ $0.base == base && $0.times.isInteger && abs($0.times.numerator) <= 6 }), abs(constant.double) <= 12, base == .e || constant.isInteger else { return nil }
        func product(_ isWanted: (Rational) -> Bool) -> Expr { Simplify.multiply(found.filter { isWanted($0.times) }.map { Simplify.power($0.of, .integer(abs($0.times.numerator))) }) }
        let top = product { $0 > Rational(0) }, bottom = product { $0 < Rational(0) }
        let whole = bottom.isOne ? top : top / bottom, power = Simplify.run(.add([.number(.exact(constant.negated))] + others.map { Simplify.run(-$0) })), raised = Simplify.run(.power(base.expr, power))
        return (Equation(left: top, right: Simplify.multiply([raised, bottom])), [
            Step("Write it as one log", "log a + log b = log ab, log a − log b = log(a/b), and n log a = log aⁿ.", [MathLine(.symbol(base.text(whole)), power)]),
            Step("Undo the log", "The log is the power that \(Format.text(base.expr)) is raised to.", [MathLine(whole, raised)])])
    }

    private struct LogTerm { var times: Rational; var of: Expr; var base: Base }

    /// 2 log₃(x + 1) as so many times a log. (log₃ is written as ln over ln 3.)
    private static func logTerm(_ term: Expr) -> LogTerm? {
        var times = Rational(1), argument: Expr?, isTen = false, under: Rational?
        for factor in factorList(term) {
            switch factor {
            case .number(let value):
                guard let rational = value.rational, let next = times * rational else { return nil }
                times = next
            case .function(let function, let inside) where function == .ln || function == .log:
                guard argument == nil else { return nil }
                argument = inside
                isTen = function == .log
            case .power(.function(.ln, .number(let value)), .minusOne):
                guard under == nil, let rational = value.rational else { return nil }
                under = rational
            default:
                return nil
            }
        }
        guard let argument, !(isTen && under != nil) else { return nil }
        return LogTerm(times: times, of: argument, base: isTen ? .ten : (under.map { .number($0) } ?? .e))
    }

    /// log₂ x + log₂(x − 2) = 3: the logs made into one, and undone.
    private static func logs(_ side: Expr, _ x: String) -> Found? {
        var constant = Rational(0), found: [LogTerm] = []
        for term in terms(side) {
            if let number = term.number {
                guard let rational = number.rational, let sum = constant + rational else { return nil }
                constant = sum
            } else {
                guard let log = logTerm(term) else { return nil }
                found.append(log)
            }
        }
        let withX = found.filter { $0.of.contains(x) }
        guard !withX.isEmpty, withX.allSatisfy({ PolynomialForm(Simplify.numeratorAndDenominator($0.of).0, in: x) != nil }) else { return nil }
        // One base for all of them: log₄ is half of log₂.
        var base = withX[0].base
        var steps: [Step] = []
        if found.contains(where: { $0.base != base }) {
            var least: Rational?
            for log in found {
                guard case .number(let value) = log.base, let (root, _) = primitive(value), least == nil || least == root else { return nil }
                least = root
            }
            guard let least else { return nil }
            for index in found.indices {
                guard case .number(let value) = found[index].base, let power = exactLog(value, base: least), let times = found[index].times / power else { return nil }
                found[index].times = times
                found[index].base = .number(least)
            }
            base = .number(least)
            steps.append(Step("Write every log in base \(Format.number(.exact(least)))", "Divide by the log of the old base: log₄ x is log₂ x over log₂ 4, which is 2.",
                              [MathLine(.symbol(sum(found)), .number(.exact(constant.negated)))]))
        }
        // Whole numbers of each log.
        var scale = 1
        for log in found { guard let next = Rational.lcm(scale, log.times.denominator), next <= 12 else { return nil }; scale = next }
        guard let total = constant * Rational(scale) else { return nil }
        let powers = found.compactMap { ($0.times * Rational(scale))?.numerator }
        guard powers.count == found.count, powers.allSatisfy({ abs($0) <= 8 }) else { return nil }
        if case .e = base {} else if !total.isInteger { return nil }
        guard abs(total.double) <= 30 else { return nil }
        func product(_ wanted: (Int) -> Bool) -> Expr {
            Simplify.multiply(zip(found, powers).filter { wanted($0.1) }.map { Simplify.power($0.0.of, .integer(abs($0.1))) })
        }
        let top = product { $0 > 0 }, bottom = product { $0 < 0 }
        let target = total.negated
        let isOnlyLogs = target.numerator == 0
        let law = "log a + log b = log ab, log a − log b = log(a/b), and n log a = log aⁿ."
        if isOnlyLogs {
            if found.count > 2 || powers.contains(where: { abs($0) > 1 }) {
                steps.append(Step("Make each side one log", law, [MathLine(.symbol(base.text(top)), .symbol(base.text(bottom)))]))
            }
            steps.append(Step("Take the logs off", "If the logs are equal, so are the things they're logs of.", [MathLine(top, bottom)]))
        } else {
            let whole = bottom.isOne ? top : top / bottom
            let raised = Simplify.run(.power(base.expr, .number(.exact(target))))
            if found.count > 1 || powers.contains(where: { abs($0) > 1 }) || scale > 1 {
                steps.append(Step("Write it as one log", law, [MathLine(.symbol(base.text(whole)), .number(.exact(target)))]))
            }
            steps.append(Step("Undo the log", "The log is the power that \(Format.text(base.expr)) is raised to.",
                              [MathLine(whole, .power(base.expr, .number(.exact(target))))] + (raised.number != nil ? [MathLine(whole, raised)] : [])))
        }
        let raised = Simplify.run(.power(base.expr, .number(.exact(target))))
        let equation = Equation(left: Simplify.expand(top), right: Simplify.expand(Simplify.multiply([raised, bottom])))
        if !isOnlyLogs, !bottom.isOne { steps.append(Step("Multiply both sides by \(Format.text(bottom))", "That clears the fraction.", [MathLine(equation.left, equation.right)])) }
        let same = Simplify.run(equation.left - equation.right)
        guard same.contains(x) else {
            return same.isZero ? nil : Found(answers: [], steps: steps, note: "There's no solution: the two sides can never be equal.")
        }
        guard let (values, inner) = exact(equation, x) else { return nil }
        steps += inner
        var kept: [Expr] = [], dropped: [(Expr, Expr, Double)] = []
        for value in values {
            guard let v = value.evaluate() else { return nil }
            if let bad = withX.first(where: { ($0.of.evaluate([x: v]) ?? -1) <= 1e-12 }) { dropped.append((value, bad.of, bad.of.evaluate([x: v]) ?? 0)) } else { kept.append(value) }
        }
        if !dropped.isEmpty {
            let why = dropped.map { "\(x) = \(Format.text($0.0)) would make \(Format.text($0.1)) \(abs($0.2) < 1e-12 ? "zero" : "negative")" }
            steps.append(Step("Check what each log is of", "You can only take the log of a positive number, and \(why.joined(separator: ", and ")), so leave \(why.count == 1 ? "it" : "them") out.",
                              kept.map { MathLine(.symbol(x), $0) }).hinted(nil, "You can only take the log of a positive number. Put each value back in, and leave out any that breaks this."))
        }
        return Found(answers: kept, steps: steps, note: kept.isEmpty ? (values.isEmpty ? "There's no solution." : "There's no solution: you can only take the log of a positive number.") : nil)
    }

    private static func sum(_ logs: [LogTerm]) -> String {
        Format.text(.add(logs.map { log in
            let name = Expr.symbol(log.base.text(log.of))
            return log.times == Rational(1) ? name : .multiply([.number(.exact(log.times)), name])
        }))
    }

    /// (ln x)² − 5 ln x + 6 = 0, log₂ x + 2 log_x 2 = 3: an equation for the log first.
    private static func hiddenLog(_ side: Expr, _ x: String) -> Found? {
        var insides: [(MathFunction, Expr)] = [], numbers: [Rational] = [], under: Rational?
        func look(_ expr: Expr) {
            switch expr {
            case .number, .symbol, .constant: break
            case .add(let parts), .multiply(let parts): parts.forEach(look)
            case .power(let base, let exponent):
                if case .function(.ln, .number(let value)) = base, let rational = value.rational, exponent.number?.isNegative == true { under = rational }
                look(base)
                look(exponent)
            case .function(let function, let argument):
                if argument.contains(x) { if !insides.contains(where: { $0.0 == function && $0.1 == argument }) { insides.append((function, argument)) } } else if let value = argument.number?.rational { numbers.append(value) }
                look(argument)
            }
        }
        look(side)
        guard let (function, inside) = insides.min(by: { Format.text($0.1).count < Format.text($1.1).count }), function == .ln || function == .log else { return nil }
        // ln x² beside ln x is 2 ln x.
        var side = side
        for (other, argument) in insides where argument != inside {
            guard other == function, case .power(let base, let exponent) = argument, base == inside, exponent.number != nil else { return nil }
            side = replacing(.function(other, argument), with: .multiply([exponent, .function(function, inside)]), in: side)
        }
        // The base the logs are to: under a line as ln 3, or what log_x is the log of.
        var base = Base.e
        if function == .log { base = .ten } else if let number = under ?? numbers.first(where: { $0.numerator > 0 && $0 != Rational(1) }) { base = .number(under ?? primitive(number)?.base ?? number) }
        let letter = stand(x)
        let one: Expr = if case .number(let value) = base { .multiply([.symbol(letter), .function(.ln, .number(.exact(value)))]) } else { .symbol(letter) }
        let swapped = Simplify.run(replacing(.function(function, inside), with: one, in: side))
        guard !swapped.contains(x), swapped.contains(letter), !swapped.containsFunction, let (values, inner) = exact(Equation(left: swapped, right: .zero), letter) else { return nil }
        let name = base.text(inside)
        var steps = [Step("Put \(letter) for \(name)", "Then it's an equation for \(letter).", [MathLine(swapped, .zero)])]
        steps += inner
        guard !values.isEmpty else { return Found(answers: [], steps: steps, note: "There's no solution: no value of \(name) fits.") }
        var answers: [Expr] = [], lines: [MathLine] = []
        for value in values {
            let raised = Simplify.run(.power(base.expr, value))
            guard let (found, _) = exact(Equation(left: inside, right: raised), x) else { return nil }
            lines.append(MathLine(.symbol(name), value))
            lines += found.map { MathLine(.symbol(x), $0) }
            answers += found
        }
        steps.append(Step("Put \(name) back", "\(name) = \(letter) means \(Format.text(inside)) = \(Format.text(base.expr)) to the power \(letter).", lines))
        return Found(answers: answers, steps: steps, note: nil)
    }

    private static func replacing(_ old: Expr, with new: Expr, in expr: Expr) -> Expr {
        if expr == old { return new }
        switch expr {
        case .number, .symbol, .constant: return expr
        case .add(let parts): return .add(parts.map { replacing(old, with: new, in: $0) })
        case .multiply(let parts): return .multiply(parts.map { replacing(old, with: new, in: $0) })
        case .power(let base, let exponent): return .power(replacing(old, with: new, in: base), replacing(old, with: new, in: exponent))
        case .function(let function, let argument): return .function(function, replacing(old, with: new, in: argument))
        }
    }

    // MARK: The unknown in a power

    /// What a power is a power of, at its simplest: 2 for 8ˣ, e for e²ˣ.
    private enum Root: Hashable {
        case e, number(Int, Int)
        var expr: Expr { switch self { case .e: .constant(.e); case .number(let top, let bottom): .fraction(top, bottom) } }
        var log: Expr { switch self { case .e: .one; case .number: .function(.ln, expr) } }
    }

    private struct PowerTerm {
        var times: Expr
        /// Each base as it's written, with its power.
        var powers: [(base: Expr, exponent: Polynomial)]
        /// The same as powers of the simplest bases.
        var roots: [Root: Polynomial]
    }

    private static func root(_ base: Expr) -> (Root, Rational)? {
        switch base {
        case .constant(.e): return (.e, Rational(1))
        case .number(let value):
            guard let rational = value.rational, let (root, power) = primitive(rational) else { return nil }
            return (.number(root.numerator, root.denominator), Rational(power))
        case .power(let inner, let exponent):
            guard let (root, power) = root(inner), let times = exponent.number?.rational, let total = power * times else { return nil }
            return (root, total)
        default: return nil
        }
    }

    private static func scaled(_ polynomial: Polynomial, by factor: Rational) -> Polynomial? {
        let coefficients = polynomial.coefficients.compactMap { $0 * factor }
        return coefficients.count == polynomial.coefficients.count ? Polynomial(coefficients, variable: polynomial.variable) : nil
    }

    private static func sum(_ a: Polynomial, _ b: Polynomial) -> Polynomial? {
        let count = max(a.coefficients.count, b.coefficients.count)
        let coefficients = (0..<count).compactMap { a.coefficient($0) + b.coefficient($0) }
        return coefficients.count == count ? Polynomial(coefficients, variable: a.variable) : nil
    }

    private static func powerTerm(_ term: Expr, _ x: String) -> PowerTerm? {
        var result = PowerTerm(times: .one, powers: [], roots: [:]), times: [Expr] = []
        for factor in factorList(term) {
            guard factor.contains(x) else { times.append(factor); continue }
            guard case .power(let base, let exponent) = factor, !base.contains(x), let polynomial = Polynomial(Simplify.expand(exponent), in: x),
                  let (root, power) = root(base), let total = scaled(polynomial, by: power) else { return nil }
            result.powers.append((base, polynomial))
            guard let all = result.roots[root].map({ sum($0, total) }) ?? total else { return nil }
            result.roots[root] = all
        }
        result.times = Simplify.multiply(times)
        return result
    }

    private static func exponentials(_ side: Expr, _ x: String) -> Found? {
        let all = terms(Simplify.expand(side))
        let withX = all.filter { $0.contains(x) }, constant = Simplify.add(all.filter { !$0.contains(x) })
        let powers = withX.compactMap { powerTerm($0, x) }
        guard powers.count == withX.count, powers.allSatisfy({ !$0.powers.isEmpty }) else { return nil }
        switch (powers.count, constant.isZero) {
        case (1, false): return twoTerms(powers[0], nil, constant, x)
        case (2, true): return twoTerms(powers[0], powers[1], .zero, x)
        case (1, true): return Found(answers: [], steps: [], note: "There's no solution: a power of a positive number is never zero.")
        default: return hiddenPower(powers, constant, x)
        }
    }

    /// One power against another, or against a number: 3^(x+1) = 2^(2x−1), 9ˣ = 27^(x−1).
    private static func twoTerms(_ first: PowerTerm, _ second: PowerTerm?, _ constant: Expr, _ x: String) -> Found? {
        // times₁ × left = −times₂ × right, or = −constant.
        let ratio = Simplify.run(-(second?.times ?? constant) / first.times)
        guard let value = ratio.evaluate(), ratio.symbols.isEmpty else { return nil }
        guard value > 0 else { return Found(answers: [], steps: [], note: "There's no solution: a power of a positive number is always positive.") }
        func written(_ term: PowerTerm) -> Expr { .multiply(term.powers.map { .power($0.base, $0.exponent.expr) }) }
        func tidy(_ expr: Expr) -> Expr { if case .multiply(let parts) = expr, parts.count == 1 { parts[0] } else { expr } }
        let left = tidy(written(first)), right: Expr = second.map { ratio.isOne ? tidy(written($0)) : .multiply([ratio] + $0.powers.map { .power($0.base, $0.exponent.expr) }) } ?? ratio
        var steps: [Step] = []
        if !first.times.isOne || (second == nil && constant != Simplify.run(-ratio)) { steps.append(Step("Get the power on its own", "Do the same to both sides until there's nothing else with it.", [MathLine(left, right)])) }
        // The number as powers of simple bases too.
        var numbers: [Root: Rational] = [:], isKnown = true
        for factor in factorList(ratio) where !factor.isOne {
            guard let (root, power) = root(factor), let total = (numbers[root] ?? Rational(0)) + power else { isKnown = false; break }
            numbers[root] = total
        }
        let roots = Set(first.roots.keys).union(second.map { Set($0.roots.keys) } ?? []).union(numbers.keys)
        if isKnown, roots.count == 1, let root = roots.first, let mine = first.roots[root] {
            var other = Polynomial([numbers[root] ?? Rational(0)], variable: x)
            if let theirs = second?.roots[root] { guard let total = sum(other, theirs) else { return nil }; other = total }
            if first.powers.count > 1 || root.expr != first.powers[0].base || second.map({ $0.powers.count > 1 || $0.powers[0].base != root.expr }) ?? true || !ratio.isOne {
                steps.append(Step("Write both sides as powers of \(Format.text(root.expr))", "", [MathLine(.power(root.expr, mine.expr), .power(root.expr, other.expr))])
                    .hinted("Write both sides as powers of one number", "Look for a number that both of them are powers of. Then a power of a power multiplies the two."))
            }
            let equation = Equation(left: mine.expr, right: other.expr)
            steps.append(Step("Make the powers equal", "Powers of the same number are only equal when the powers are the same.", [MathLine(equation.left, equation.right)]))
            guard Simplify.run(equation.left - equation.right).contains(x) else { return Found(answers: [], steps: steps, note: "There's no solution: the two sides can never be equal.") }
            guard let (values, inner) = exact(equation, x) else { return nil }
            return Found(answers: values, steps: steps + inner, note: values.isEmpty ? "There are no real solutions." : nil)
        }
        // Logs of both sides, which bring the powers down.
        let all = first.powers.map { ($0.base, $0.exponent, 1) } + (second?.powers.map { ($0.base, $0.exponent, -1) } ?? [])
        guard all.allSatisfy({ $0.1.degree <= 1 }) else { return nil }
        func log(_ base: Expr) -> Expr { Simplify.run(.function(.ln, base)) }
        func brought(_ term: PowerTerm) -> [Expr] {
            term.powers.map { base, exponent in
                let log = log(base)
                return log.isOne ? exponent.expr : (exponent.expr.isSum ? .multiply([exponent.expr, log]) : Simplify.multiply([exponent.expr, log]))
            }
        }
        func added(_ parts: [Expr]) -> Expr { parts.count == 1 ? parts[0] : .add(parts) }
        steps.append(Step("Take logs of both sides", "The log of a power is the power times the log, so the powers come down in front.",
                          [MathLine(added(brought(first)), added((ratio.isOne ? [] : [log(ratio)]) + (second.map(brought) ?? [])))]))
        var slope: [Expr] = [], rest: [Expr] = ratio.isOne ? [] : [log(ratio)]
        for (base, exponent, sign) in all {
            guard let a = exponent.coefficient(1) * Rational(sign), let b = exponent.coefficient(0) * Rational(-sign) else { return nil }
            slope.append(Simplify.multiply([.number(.exact(a)), log(base)]))
            rest.append(Simplify.multiply([.number(.exact(b)), log(base)]))
        }
        let times = Simplify.add(slope), total = Simplify.add(rest)
        guard let bottom = times.evaluate(), abs(bottom) > 1e-12 else { return nil }
        steps.append(Step("Get the \(x) terms on one side", "Multiply out the brackets, then take \(x) out as a factor.", [MathLine(.multiply([.symbol(x), times]), total)]))
        var answer = Simplify.run(total / times)
        steps.append(Step("Divide by what \(x) is multiplied by", "That leaves \(x) on its own.", [MathLine(.symbol(x), answer)]))
        // One log over another, where the numbers let it be: (ln 3 + ln 2)/(2 ln 3 − ln 2) is ln 6/ln 4.5.
        if let top = combined(total), let under = combined(times) {
            let isFlipped = under < Rational(1)
            if let a = isFlipped ? Rational(1) / top : top, let b = isFlipped ? Rational(1) / under : under {
                let one = Simplify.run(.function(.ln, .number(.exact(a))) / .function(.ln, .number(.exact(b))))
                if one != answer { steps.append(Step("Write it with one log on each line", "Adding logs multiplies, and taking away divides.", [MathLine(.symbol(x), one)])) }
                answer = one
            }
        }
        return Found(answers: [answer], steps: steps, note: nil)
    }

    /// 2 ln 3 − ln 2 is the log of 9/2. Nil unless it's whole numbers of logs of numbers, and the number is a short one.
    static func combined(_ expr: Expr) -> Rational? {
        var result = Rational(1)
        if expr.isZero { return result }
        for term in terms(expr) {
            guard let log = logTerm(term), log.base == .e, log.times.isInteger, abs(log.times.numerator) <= 12, let of = log.of.number?.rational,
                  let power = of.power(log.times.numerator), let next = result * power else { return nil }
            result = next
        }
        return max(abs(result.numerator), result.denominator) < 100_000 ? result : nil
    }

    /// 4ˣ − 5(2ˣ) + 4 = 0: a quadratic (or more) in 2ˣ.
    private static func hiddenPower(_ powers: [PowerTerm], _ constant: Expr, _ x: String) -> Found? {
        let roots = Set(powers.flatMap { $0.roots.keys })
        guard roots.count == 1, let root = roots.first, powers.allSatisfy({ $0.roots[root]?.degree == 1 }) else { return nil }
        let slopes = powers.map { $0.roots[root]!.coefficient(1) }
        // The smallest step the powers go up in: 2ˣ and 4ˣ go up in xs, e^(x/2) and eˣ in halves.
        var bottom = 1
        for slope in slopes { guard let next = Rational.lcm(bottom, slope.denominator) else { return nil }; bottom = next }
        let tops = slopes.compactMap { ($0 * Rational(bottom))?.numerator }
        guard tops.count == slopes.count, let step = Rational.make(tops.reduce(0) { Rational.gcd($0, abs($1)) }, bottom), step.numerator > 0 else { return nil }
        let letter = stand(x)
        var parts: [(Expr, Int)] = constant.isZero ? [] : [(constant, 0)]
        for (term, slope) in zip(powers, slopes) {
            guard let k = slope / step, k.isInteger, abs(k.numerator) <= 6 else { return nil }
            let shift = term.roots[root]!.coefficient(0)
            parts.append((Simplify.run(.multiply([term.times, .power(root.expr, .number(.exact(shift)))])), k.numerator))
        }
        let least = min(0, parts.map(\.1).min() ?? 0)
        let polynomial = Simplify.add(parts.map { Simplify.multiply([$0.0, Simplify.power(.symbol(letter), .integer($0.1 - least))]) })
        guard polynomial.contains(letter), let (values, inner) = exact(Equation(left: polynomial, right: .zero), letter) else { return nil }
        let power = Expr.power(root.expr, Simplify.multiply([.number(.exact(step)), .symbol(x)]))
        let shown: Expr = if step.isInteger, step.numerator > 1, case .number(let top, let under) = root, let whole = Rational.make(top, under)?.power(step.numerator) { .power(.number(.exact(whole)), .symbol(x)) } else { power }
        let name = Format.text(shown)
        var steps = [Step("Put \(letter) for \(name)", "Every term is a power of \(name)" + (least < 0 ? ". Then multiply through by \(Format.text(Simplify.power(.symbol(letter), .integer(-least))))." : "."), [MathLine(polynomial, .zero)])]
        steps += inner
        var answers: [Expr] = [], lines: [MathLine] = [], negative: [String] = []
        for value in values {
            guard let v = value.evaluate() else { return nil }
            guard v > 1e-12 else { negative.append(Format.text(value)); continue }
            lines.append(MathLine(shown, value))
            let answer: Expr
            if case .e = root {
                answer = Simplify.run(.function(.ln, value) / .number(.exact(step)))
            } else if case .number(let top, let under) = root, let base = Rational.make(top, under), let number = value.number?.rational, let exact = exactLog(number, base: base), let divided = exact / step {
                answer = .number(.exact(divided))
            } else if case .power(let base, _) = shown, step.isInteger {
                answer = Simplify.run(.function(.ln, value) / .function(.ln, base))
            } else {
                answer = Simplify.run(.function(.ln, value) / (.number(.exact(step)) * root.log))
            }
            answers.append(answer)
        }
        let why = negative.isEmpty ? "" : "\(name) is always positive, so it can't be \(negative.joined(separator: " or "))."
        if answers.isEmpty { return Found(answers: [], steps: steps, note: "There's no solution: " + (why.isEmpty ? "no value of \(name) fits." : why)) }
        steps.append(Step("Put \(name) back", why.isEmpty ? "\(letter) stood for \(name)." : why, lines).hinted(nil, "\(letter) stood for \(name), which is always positive, so leave out any value that isn't."))
        steps.append(Step("Take logs", "A log undoes the power: if aˣ = b, then x = log b ÷ log a.", answers.map { MathLine(.symbol(x), $0) }))
        return Found(answers: answers, steps: steps, note: nil)
    }

    // MARK: Fractional powers

    /// x − 5√x + 6 = 0, x^(2/3) − x^(1/3) − 6 = 0: an equation for the root first.
    private static func hiddenRoot(_ side: Expr, _ x: String) -> Found? {
        var parts: [(Expr, Rational)] = [], bottom = 1
        for term in terms(Simplify.expand(side)) {
            var times: [Expr] = [], power = Rational(0)
            for factor in factorList(term) {
                guard factor.contains(x) else { times.append(factor); continue }
                let (base, exponent) = Simplify.asPower(factor)
                guard base == .symbol(x), let value = exponent.number?.rational, let total = power + value else { return nil }
                power = total
            }
            guard let next = Rational.lcm(bottom, power.denominator) else { return nil }
            bottom = next
            parts.append((Simplify.multiply(times), power))
        }
        guard bottom > 1, bottom <= 6 else { return nil }
        let powers = parts.compactMap { ($0.1 * Rational(bottom))?.numerator }
        guard powers.count == parts.count, powers.allSatisfy({ abs($0) <= 12 }) else { return nil }
        let least = min(0, powers.min() ?? 0), letter = stand(x)
        let polynomial = Simplify.add(zip(parts, powers).map { Simplify.multiply([$0.0, Simplify.power(.symbol(letter), .integer($1 - least))]) })
        guard let (values, inner) = exact(Equation(left: polynomial, right: .zero), letter) else { return nil }
        let name = Format.text(Simplify.power(.symbol(x), .fraction(1, bottom)))
        var steps = [Step("Put \(letter) for \(name)", "Every power of \(x) is a power of \(name).", [MathLine(polynomial, .zero)])]
        steps += inner
        var answers: [Expr] = [], lines: [MathLine] = [], dropped = false
        for value in values {
            guard let v = value.evaluate() else { return nil }
            // (√x is never negative, and what's divided by isn't zero.)
            if (bottom % 2 == 0 && v < -1e-12) || (least < 0 && abs(v) < 1e-12) { dropped = true; continue }
            let whole = Simplify.expand(.power(value, .integer(bottom)))
            lines += [MathLine(.symbol(name), value), MathLine(.symbol(x), whole)]
            answers.append(whole)
        }
        steps.append(Step("Put \(name) back", dropped && bottom % 2 == 0 ? "\(name) is never negative, so leave the negative value out." : "", lines)
            .hinted(nil, "\(letter) stood for \(name)." + (bottom % 2 == 0 ? " That's never negative, so leave out any value that is." : "")))
        return Found(answers: answers, steps: steps, note: answers.isEmpty ? "There's no solution: \(name) is never negative." : nil)
    }

    // MARK: Moduluses

    private struct Pieces { var values: [Expr] = []; var spans: [(from: Expr?, to: Expr?)] = [] }

    /// Everywhere `side` is zero, found a stretch at a time between the places where what's inside a modulus changes sign.
    private static func pieces(_ side: Expr, _ insides: [Expr], _ x: String) -> Pieces? {
        var turns: [Expr] = []
        for inside in insides {
            guard let (values, _) = exact(Equation(left: inside, right: .zero), x) else { return nil }
            turns += values
        }
        turns = sorted(turns)
        let places = turns.compactMap { $0.evaluate() }
        guard places.count == turns.count else { return nil }
        var result = Pieces()
        for index in 0...turns.count {
            let from = index > 0 ? places[index - 1] : nil, to = index < places.count ? places[index] : nil
            let middle = switch (from, to) { case (nil, nil): 0.5; case (nil, let to?): to - 1; case (let from?, nil): from + 1; case (let from?, let to?): (from + to) / 2 }
            var piece = side
            for inside in insides {
                guard let value = inside.evaluate([x: middle]) else { return nil }
                piece = replacing(.function(.abs, inside), with: value < 0 ? .multiply([.minusOne, inside]) : inside, in: piece)
            }
            piece = Simplify.expand(Simplify.run(piece))
            guard piece.contains(x) else {
                if piece.isZero { result.spans.append((index > 0 ? turns[index - 1] : nil, index < turns.count ? turns[index] : nil)) }
                continue
            }
            guard let (values, _) = exact(Equation(left: piece, right: .zero), x) else { return nil }
            result.values += values.filter { value in
                guard let v = value.evaluate() else { return false }
                return (from == nil || v >= from! - 1e-10) && (to == nil || v <= to! + 1e-10)
            }
        }
        result.values = sorted(result.values)
        return result
    }

    private static func modulus(_ equation: Equation, _ side: Expr, _ x: String) -> Found? {
        var insides: [Expr] = []
        for inside in moduluses(side, x) where !insides.contains(inside) { insides.append(inside) }
        guard insides.count <= 4, !insides.contains(where: { hasModulus($0, x) }), let found = pieces(side, insides, x) else { return nil }
        var steps: [Step] = []
        // |A| = B, or |A| = k|B|: with a plus and with a minus.
        let parts = terms(side), withBars = parts.filter { hasModulus($0, x) }
        var ways: (Expr, Expr)?
        func bars(_ term: Expr) -> (Expr, Expr)? {
            let factors = factorList(term)
            guard let index = factors.firstIndex(where: { if case .function(.abs, _) = $0 { true } else { false } }), case .function(_, let inside) = factors[index] else { return nil }
            var others = factors
            others.remove(at: index)
            return others.contains { $0.contains(x) } ? nil : (inside, Simplify.multiply(others))
        }
        if withBars.count == 1, let (inside, times) = bars(withBars[0]) {
            let other = Simplify.expand(Simplify.run(-Simplify.add(parts.filter { !hasModulus($0, x) }) / times))
            ways = (inside, other)
            if MathLine(.function(.abs, inside), other).text != MathLine(equation.left, equation.right).text { steps.append(Step("Get the modulus on its own", "Do the same to both sides until there's nothing else with it.", [MathLine(.function(.abs, inside), other)])) }
        } else if withBars.count == 2, parts.count == 2, let (a, m) = bars(withBars[0]), let (b, n) = bars(withBars[1]) {
            let ratio = Simplify.run(-n / m)
            guard let value = ratio.evaluate() else { return nil }
            if value > 0 { ways = (a, Simplify.expand(Simplify.multiply([ratio, b]))) }
        }
        if let (inside, other) = ways {
            let minus = Simplify.expand(Simplify.run(-other))
            steps.append(Step("Take the modulus off", withBars.count == 2 ? "The insides are either the same size with the same sign, or with opposite signs." : "What's inside is either the other side or minus it.",
                              [MathLine(inside, other), MathLine(inside, minus)]))
            var tried: [Expr] = []
            for way in [other, minus] where Simplify.expand(inside - way).contains(x) {
                guard let (values, _) = exact(Equation(left: inside, right: way), x) else { return nil }
                tried += values
            }
            tried = sorted(tried)
            if found.spans.isEmpty {
                if !tried.isEmpty { steps.append(Step("Solve each one", "They're two ordinary equations now.", tried.map { MathLine(.symbol(x), $0) })) }
                let dropped = tried.filter { value in !found.values.contains { abs(($0.evaluate() ?? 0) - (value.evaluate() ?? 0)) < 1e-9 } }
                if !dropped.isEmpty {
                    steps.append(Step("Check them in the equation", "A modulus is never negative, so the other side can't be. Leave out \(dropped.map { "\(x) = \(Format.text($0))" }.joined(separator: " and ")).",
                                      found.values.map { MathLine(.symbol(x), $0) }).hinted(nil, "A modulus is never negative, so the other side can't be. Put each value back in, and leave out any that breaks this."))
                }
            }
        } else {
            let turns = insides.map { Format.text($0) + " = 0" }.joined(separator: " and ")
            steps.append(Step("Split it where what's inside changes sign", "Each modulus is what's inside it where that's positive, and minus it where that's negative. The changes are at \(turns).", []).hinted(nil, "Find where each inside is 0. On one side of that a modulus is its inside, and on the other it's minus its inside."))
            if !found.values.isEmpty { steps.append(Step("Solve it on each stretch", "Keep only the values that lie in the stretch they were found for.", found.values.map { MathLine(.symbol(x), $0) })) }
        }
        guard found.spans.isEmpty else {
            // Whole stretches of values: joined up where they touch.
            var spans: [(from: Expr?, to: Expr?)] = []
            for span in found.spans {
                if let last = spans.last, let to = last.to, to == span.from { spans[spans.count - 1].to = span.to } else { spans.append(span) }
            }
            func isIn(_ value: Expr) -> Bool {
                let v = value.evaluate() ?? .nan
                return spans.contains { ($0.from?.evaluate() ?? -.infinity) <= v + 1e-10 && v - 1e-10 <= ($0.to?.evaluate() ?? .infinity) }
            }
            guard spans.count == 1, found.values.allSatisfy(isIn), let span = spans.first, span.from != nil || span.to != nil else { return nil }
            let line = PureInequalities.line(x, from: span.from, isFromIn: true, to: span.to, isToIn: true)
            steps.append(Step("See where the two sides are the same", "All along this stretch both sides are the same expression, so every value there fits.", [line]).hinted(nil, "A modulus is the same as its inside when that's 0 or more, and minus its inside when that's 0 or less."))
            return Found(answers: [], steps: steps, note: "Every value of \(x) there makes the two sides equal.", lines: [line])
        }
        var note: String?
        if found.values.isEmpty { note = "There's no solution: " + (ways != nil && withBars.count == 1 ? "a modulus is never negative." : "the two sides are never equal.") }
        return Found(answers: found.values, steps: steps, note: note)
    }
}

private extension Expr {
    var isSum: Bool { if case .add = self { true } else { false } }
}

/// How logs are written.
enum Logs {
    /// log₃
    static func name(_ base: Rational) -> String {
        let digits = Array("₀₁₂₃₄₅₆₇₈₉")
        guard base.isInteger, base.numerator > 0 else { return "log_(\(Format.number(.exact(base))))" }
        return "log" + String(String(base.numerator).compactMap { $0.wholeNumberValue.map { digits[$0] } })
    }

    /// The same expression for reading, with ln x over ln 3 written log₃ x, as the question had it.
    static func shown(_ expr: Expr) -> Expr {
        switch expr {
        case .number, .symbol, .constant: return expr
        case .add(let parts): return .add(parts.map(shown))
        case .power(let base, let exponent): return .power(shown(base), shown(exponent))
        case .function(let function, let argument): return .function(function, shown(argument))
        case .multiply(let parts):
            var left = parts
            guard let under = left.firstIndex(where: { if case .power(.function(.ln, .number(let value)), .minusOne) = $0 { value.rational?.isInteger == true } else { false } }),
                  case .power(.function(.ln, .number(let base)), _) = left[under], let number = base.rational else { return .multiply(parts.map(shown)) }
            left.remove(at: under)
            guard let index = left.firstIndex(where: { if case .function(.ln, _) = $0 { true } else { false } }), case .function(_, let argument) = left[index] else { return .multiply(parts.map(shown)) }
            let inside = shown(argument)
            left[index] = .symbol(name(number) + (Format.isAtomic(inside) ? " " + Format.text(inside) : "(" + Format.text(inside) + ")"))
            return left.count == 1 ? left[0] : shown(.multiply(left))
        }
    }
}
