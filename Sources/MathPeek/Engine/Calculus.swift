import Foundation

/// Differentiation and integration, with the rules used named in the working.
enum Calculus {
    // MARK: Differentiation

    static func differentiate(_ expr: Expr, _ x: String, order: Int, _ problem: Problem) -> Solution? {
        var steps: [Step] = []
        var current = Simplify.run(expr)
        let isNamed = problem.text.range(of: #"(?:product|quotient) rule"#, options: [.regularExpression, .caseInsensitive]) != nil
        for round in 1...max(order, 1) {
            let name = derivativeName(round, x, problem), (more, next) = working(current, x, named: name, isAgain: round > 1, isWhole: order <= 1 && problem.lead.isEmpty, keepsProducts: isNamed)
            // (The working before it may have come to it already: dy/du × du/dx.)
            if !isReached(problem.lead, name, next) { steps += round == 1 ? withoutPowers(more, problem.text) : more }
            current = next
        }
        let name = derivativeName(order, x, problem)
        let plot = Engine.plot(of: [("y", expr), (name, current)])
        return Solution(problem: problem, question: MathLine(expr), task: order == 2 ? "Differentiate twice" : (order == 3 ? "Differentiate three times" : "Differentiate"),
                        answers: [MathLine(.symbol(name), current)], steps: steps, plot: plot)
    }

    /// dy/dx, d²y/dx²; or what the question calls it (ds/dt, f″(x)), for the one it asks for.
    private static func derivativeName(_ order: Int, _ x: String, _ problem: Problem) -> String {
        let power = ["", "²", "³", "⁴"][min(max(order, 1), 4) - 1]
        guard let named = problem.derivativeName else { return "d\(power)y/d\(x)\(power)" }
        if let letter = named.first, named.contains("′") { return "\(letter)" + Differentiation.primes(order) + named.filter { $0 != "′" }.dropFirst() }
        let letter = named.filter(\.isLetter).dropFirst().first.map(String.init) ?? "y"
        return "d\(power)\(letter)/d\(x)\(power)"
    }

    /// The working for one derivative, and the derivative. `named` is what the derivative is called: dy/dx.
    static func working(_ expr: Expr, _ x: String, named name: String? = nil, isAgain: Bool = false, isWhole: Bool = false, keepsProducts: Bool = false) -> (steps: [Step], derivative: Expr) {
        let simple = Simplify.run(expr), whole = differentiated(simple, x)
        return (explain(simple, x, whole, Setting(name: name, isAgain: isAgain, isWhole: isWhole, keepsProducts: keepsProducts)), whole)
    }

    /// Whether the working has already come to the derivative.
    static func isReached(_ steps: [Step], _ name: String, _ derivative: Expr) -> Bool {
        steps.contains { $0.lines.contains { $0.parts.count > 1 && $0.parts[0] == .symbol(name) && $0.parts.last == derivative } }
    }

    /// The derivative, written tidily; a quotient keeps its bottom squared, (…)/(x − 1)².
    static func differentiated(_ expr: Expr, _ x: String) -> Expr {
        let (_, rest) = Simplify.splitCoefficient(expr)
        if rest == expr, let (u, v) = quotient(expr, x) {
            let top = squaresOfSineAndCosine(Simplify.expand(derivative(u, x) * v - u * derivative(v, x)))
            // The top may have fractions of its own, 1/x or 1/(2√x): they go under with the rest.
            let (upper, lower) = Engine.hasSymbolicDenominator(top) ? Simplify.numeratorAndDenominator(Simplify.together(top)) : (top, Expr.one)
            var options = [Simplify.run(.multiply([upper, .power(lower, .minusOne), .power(.power(v, .two), .minusOne)])), tidy(derivative(expr, x))]
            // (1 + cos x)/(1 + cos x)² is 1 over 1 + cos x.
            let opened = Simplify.expand(v)
            for sign in [Expr.one, .minusOne] where Simplify.expand(upper - sign * opened).isZero { options.append(Simplify.run(.multiply([sign, .power(lower, .minusOne), .power(v, .minusOne)]))) }
            return neatest(options)
        }
        return tidy(derivative(expr, x))
    }

    /// The tidiest of the ways to write a derivative.
    static func tidy(_ raw: Expr) -> Expr {
        let simplified = squaresOfSineAndCosine(Simplify.run(raw))
        var options = [simplified, squaresOfSineAndCosine(Simplify.expand(simplified))]
        if Engine.hasSymbolicDenominator(simplified) { options.append(Simplify.together(simplified)) }
        return neatest(options)
    }

    /// The shortest that doesn't have a fraction inside a fraction, which nobody leaves an answer as.
    private static func neatest(_ options: [Expr]) -> Expr {
        let plain = options.filter { !hasFractionInFraction($0) }
        return Solver.tidiest(plain.isEmpty ? options : plain)
    }

    private static func hasFractionInFraction(_ expr: Expr) -> Bool {
        func isUnder(_ e: Expr) -> Bool { if case .power(let base, let exponent) = e, !base.symbols.isEmpty { exponent.number?.isNegative ?? false } else { false } }
        switch expr {
        case .multiply(let factors):
            if factors.contains(where: isUnder), factors.contains(where: { if case .add(let terms) = $0 { terms.contains(where: Engine.hasSymbolicDenominator) } else { false } }) { return true }
            return factors.contains(where: hasFractionInFraction)
        case .add(let terms): return terms.contains(where: hasFractionInFraction)
        case .power(let base, let exponent): return exponent.number?.isNegative == true && Engine.hasSymbolicDenominator(base) || hasFractionInFraction(base)
        default: return false
        }
    }

    /// 3 sin²u + 3 cos²u is 3: seen wherever two terms of a sum differ only in that.
    static func squaresOfSineAndCosine(_ expr: Expr) -> Expr {
        switch expr {
        case .multiply(let factors):
            var done = factors.map(squaresOfSineAndCosine)
            // sin u over cos u is tan u, and the other way up cot u.
            for (up, down, name) in [(MathFunction.sin, MathFunction.cos, MathFunction.tan), (.cos, .sin, .cot)] {
                for (k, factor) in done.enumerated() {
                    let (base, power) = Simplify.asPower(factor)
                    guard case .function(up, let angle) = base, let n = power.number?.integer, n > 0,
                          let j = done.firstIndex(where: { Simplify.asPower($0) == (.function(down, angle), .integer(-n)) }) else { continue }
                    done[k] = Simplify.power(.function(name, angle), .integer(n))
                    done.remove(at: j)
                    break
                }
            }
            return done == factors ? expr : Simplify.run(.multiply(done))
        case .add(let terms):
            // Each term as what it multiplies, with the angle of its sin² or cos² set apart.
            func apart(_ term: Expr) -> (isSine: Bool, angle: Expr, rest: Expr)? {
                let factors: [Expr] = if case .multiply(let parts) = term { parts } else { [term] }
                for (k, factor) in factors.enumerated() {
                    guard case .power(.function(let function, let angle), .number(let two)) = factor, two.integer == 2, function == .sin || function == .cos else { continue }
                    var rest = factors
                    rest.remove(at: k)
                    return (function == .sin, angle, rest.isEmpty ? .one : Simplify.run(.multiply(rest)))
                }
                return nil
            }
            for i in terms.indices {
                guard let a = apart(terms[i]) else { continue }
                for j in terms.indices where j > i {
                    guard let b = apart(terms[j]), a.isSine != b.isSine, a.angle == b.angle, a.rest == b.rest else { continue }
                    var left = terms
                    left.remove(at: j)
                    left[i] = a.rest
                    return squaresOfSineAndCosine(Simplify.run(.add(left)))
                }
            }
            return expr
        default: return expr
        }
    }

    // MARK: Differentiation, a move at a time

    /// What the working is for.
    private struct Setting {
        /// dy/dx, which the last line says.
        var name: String?
        /// A second derivative, or a third.
        var isAgain = false
        /// The whole of the question, and not a part of a longer one.
        var isWhole = false
        /// The question names the product or the quotient rule, so nothing's multiplied out first.
        var keepsProducts = false
    }

    /// What a term needs.
    private enum Rule: Hashable { case number, line, power, same, base, both, fact(MathFunction), product, quotient, chain }

    /// What multiplies the part with the letter in it, and that part: 3a sin(kx) as 3a and sin(kx).
    static func apart(_ term: Expr, _ x: String) -> (front: Expr, core: Expr) {
        guard term.contains(x) else { return (term, .one) }
        guard case .multiply(let factors) = term else { return (.one, term) }
        let mine = factors.filter { $0.contains(x) }, rest = factors.filter { !$0.contains(x) }
        return (rest.isEmpty ? .one : Simplify.run(.multiply(rest)), mine.count == 1 ? mine[0] : .multiply(mine))
    }

    private static func rule(_ term: Expr, _ x: String) -> Rule {
        let (_, core) = apart(term, x)
        if !core.contains(x) { return .number }
        if core == .symbol(x) { return .line }
        if quotient(core, x) != nil { return .quotient }
        switch core {
        case .multiply: return .product
        case .power(let base, let exponent) where base == .symbol(x) && !exponent.contains(x): return .power
        case .power(let base, let exponent) where base.contains(x) && exponent.contains(x): return .both
        default: break
        }
        if hasInner(core, x) { return .chain }
        switch core {
        case .power(.constant(.e), _): return .same
        case .power: return .base
        case .function(let function, _): return .fact(function)
        default: return .power
        }
    }

    private static func isHard(_ rule: Rule) -> Bool { [.product, .quotient, .chain, .both].contains(rule) }

    /// The working for one differentiation: the easy terms, then the rule each of the others needs.
    private static func explain(_ expr: Expr, _ x: String, _ whole: Expr, _ setting: Setting) -> [Step] {
        let last = setting.name.map { MathLine(.symbol($0), whole) }
        if !setting.keepsProducts, let (title, how, plain) = opened(expr, x) {
            var rest = setting
            rest.isAgain = false
            return [Step(setting.isAgain ? "Differentiate again: \(title.prefix(1).lowercased() + title.dropFirst())" : title, how, [MathLine(expr, plain)])] + explain(plain, x, whole, rest)
        }
        guard case .add(let terms) = expr, expr.contains(x) else { return single(expr, x, whole, setting) }
        let hard = terms.filter { isHard(rule($0, x)) }, easy = terms.filter { !hard.contains($0) }
        var steps: [Step] = []
        // (2 + e^(3x) is all in the one term.)
        let isOnlyNumbers = easy.allSatisfy { !$0.contains(x) }
        if hard.count == 1, isOnlyNumbers {
            var steps = moves(hard[0], x, whole, setting, isPart: false)
            if !steps.isEmpty { steps[0].explanation += " A number on its own goes to zero." }
            return steps
        }
        if !easy.isEmpty, !isOnlyNumbers {
            if !setting.isAgain, let powers = powersStep(easy, x) { steps.append(powers) }
            steps.append(Step(setting.isAgain ? "Differentiate again, term by term" : (hard.isEmpty ? "Differentiate term by term" : "Differentiate term by term, easy ones first"), rules(easy, x, setting.isAgain),
                              easy.map { MathLine($0, tidy(derivative($0, x)), relation: "→") }))
        }
        for term in hard {
            var part = setting
            part.isAgain = setting.isAgain && steps.isEmpty
            part.name = nil
            steps += moves(term, x, tidy(derivative(term, x)), part, isPart: true)
        }
        guard let last else { return steps }
        if hard.isEmpty { steps[steps.count - 1].lines.append(last) } else {
            steps.append(Step("Put the pieces together", "Add up the derivatives of the terms, keeping each sign.", [last]))
        }
        return steps
    }

    /// One term with a rule of its own to know: x⁵, sin x, 2ˣ.
    private static func single(_ expr: Expr, _ x: String, _ whole: Expr, _ setting: Setting) -> [Step] {
        let rule = rule(expr, x), lines = [setting.name.map { MathLine(.symbol($0), whole) } ?? MathLine(expr, whole, relation: "→")]
        if isHard(rule) { return moves(expr, x, whole, setting, isPart: false) }
        let how = rules([expr], x, setting.isAgain), written = Format.text(expr), again = setting.isAgain ? "Differentiate again" : nil
        switch rule {
        case .power:
            return (setting.isAgain ? [] : [powersStep([expr], x)].compactMap { $0 }) + [Step(again.map { $0 + " with the power rule" } ?? "Use the power rule", how, lines)]
        case .base:
            return [Step(again ?? "Use the rule for a^\(x)", how, lines)]
        case .same where again == nil && setting.isWhole:
            return [Step("Standard derivative of e^\(x)", how, lines)]
        case .fact(let function) where again == nil && setting.isWhole:
            return [Step("Standard derivative of \(Format.functionName(function))", how, lines)]
        default:
            return [Step(again ?? (written.count < 24 ? "Differentiate \(written)" : "Differentiate it"), how, lines)]
        }
    }

    /// What to do with the terms there are, said in general: only the rules they need.
    private static func rules(_ terms: [Expr], _ x: String, _ isAgain: Bool) -> String {
        let all = terms.map { rule($0, x) }
        var says: [String] = []
        if isAgain { says += powerWords(terms, x) }
        if all.contains(.power) { says.append("Multiply by the power, then take one off the power.") }
        else if all.contains(.line) { says.append("A number times \(x) leaves just the number.") }
        for case .fact(let function) in all where !says.contains(fact(function, x)) { says.append(fact(function, x)) }
        if all.contains(.same) { says.append("e to the power of \(x) stays the same.") }
        let a = terms.contains { $0.contains("a") } ? "b" : "a"
        if all.contains(.base) { says.append("\(a)^\(x) differentiates to \(a)^\(x) ln \(a).") }
        let letters = terms.reduce(into: Set<String>()) { $0.formUnion($1.symbols) }.subtracting([x]).filter { $0.count == 1 }.sorted()
        if letters.count == 1 { says.append("Treat \(letters[0]) as an ordinary number.") }
        else if !letters.isEmpty { says.append("Treat \(letters.dropLast().joined(separator: ", ")) and \(letters[letters.count - 1]) as ordinary numbers.") }
        if all.contains(.number) { says.append(all.count == 1 ? "It never changes, so its gradient is zero." : "A number on its own goes to zero.") }
        if all.count == 1, all[0] != .power, all[0] != .line, all[0] != .number, !apart(terms[0], x).front.isOne { says.append("What's in front stays in front.") }
        // (As many as there's room for, the first always.)
        var length = 0
        return says.filter { length += $0.count + 1; return length < 160 || $0 == says[0] }.joined(separator: " ")
    }

    /// "sin θ differentiates to cos θ.": the fact in general, in a letter the question doesn't have.
    private static func fact(_ function: MathFunction, _ x: String) -> String {
        let t = x == "θ" ? "x" : "θ", u = x == "u" ? "x" : "u"
        switch function {
        case .sin: return "sin \(t) differentiates to cos \(t)."
        case .cos: return "cos \(t) differentiates to −sin \(t)."
        case .tan: return "tan \(t) differentiates to sec² \(t)."
        case .sec: return "sec \(t) differentiates to sec \(t) tan \(t)."
        case .csc: return "cosec \(t) differentiates to −cosec \(t) cot \(t)."
        case .cot: return "cot \(t) differentiates to −cosec² \(t)."
        case .asin: return "sin⁻¹ \(u) differentiates to 1/√(1 − \(u)²)."
        case .acos: return "cos⁻¹ \(u) differentiates to −1/√(1 − \(u)²)."
        case .atan: return "tan⁻¹ \(u) differentiates to 1/(1 + \(u)²)."
        case .sinh: return "sinh \(u) differentiates to cosh \(u)."
        case .cosh: return "cosh \(u) differentiates to sinh \(u)."
        case .tanh: return "tanh \(u) differentiates to sech² \(u)."
        case .ln: return "ln \(u) differentiates to 1/\(u)."
        case .log: return "log \(u) differentiates to 1/(\(u) ln 10)."
        case .abs: return "|\(u)| differentiates to \(u)/|\(u)|."
        }
    }

    /// How to differentiate these, for a move that does it all in one go.
    static func words(_ parts: [Expr], _ x: String) -> String {
        let terms = parts.map(Simplify.run).flatMap { part -> [Expr] in if case .add(let terms) = part { terms } else { [part] } }
        let easy = terms.filter { !isHard(rule($0, x)) }, all = terms.map { rule($0, x) }
        var says = easy.contains { $0.contains(x) } ? [rules(easy, x, true)] : []
        for (rule, name) in [(Rule.product, "product"), (.quotient, "quotient"), (.chain, "chain")] where all.contains(rule) && says.joined().count < 90 { says.append("You'll need the \(name) rule.") }
        return says.joined(separator: " ")
    }

    // MARK: Solving what it's put equal to

    /// How an equation like `gap` = 0 is solved, said in general.
    static func solvingWords(_ gap: Expr, _ x: String) -> String {
        let simple = Simplify.run(gap)
        func isPower(_ e: Expr) -> Bool { if case .power(.constant(.e), let power) = e { power.contains(x) } else { false } }
        if case .multiply(let factors) = simple, factors.contains(where: isPower), factors.contains(where: { !isPower($0) && $0.contains(x) }) { return "e to a power is never zero, so the other part must be." }
        if let whole = Polynomial(Simplify.expand(simple), in: x) { return solvingWords(whole) }
        let (top, bottom) = Simplify.numeratorAndDenominator(Simplify.together(simple))
        if bottom.contains(x), let whole = Polynomial(Simplify.expand(top), in: x) { return "Multiply every term by the bottom first. " + solvingWords(whole) }
        let terms: [Expr] = if case .add(let parts) = simple { parts.filter { $0.contains(x) } } else { [simple] }
        guard terms.count == 1 else { return "" }
        switch apart(terms[0], x).core {
        case let core where isPower(core): return "Get the power of e on its own, then take ln of both sides."
        case .function(.ln, _): return "Get the ln on its own, then make each side a power of e."
        case .function(let function, _) where function.takesAngle: return "Get \(Format.functionName(function)) on its own, then find every angle that fits."
        case .power(let base, _) where base == .symbol(x): return "Get the power of \(x) on its own, then undo the power."
        default: return ""
        }
    }

    private static func solvingWords(_ whole: Polynomial) -> String {
        let x = whole.variable, powers = whole.coefficients.indices.filter { !whole.coefficient($0).isZero }
        guard let top = powers.last, top > 0 else { return "" }
        if top == 1 { return "Get \(x) on its own." }
        if powers.count == 1 { return "Only one value of \(x) makes this zero." }
        if powers.count == 2, powers[0] == 0 { return top % 2 == 0 ? "Get the power of \(x) on its own, then take the root. It can be plus or minus." : "Get the power of \(x) on its own, then take the root." }
        if powers[0] > 0 { return "Take out the common factor, then make each part zero." }
        if top == 2 { return "It's a quadratic: factorise it, or use the formula." }
        if powers.allSatisfy({ $0 % 2 == 0 }) { return "It's a quadratic in \(x)²." }
        return "Try small whole numbers to find a factor, then divide by it."
    }

    /// e^(−x) − x e^(−x) as e^(−x) and 1 − x, the bracket it's multiplied by.
    private static func sharedPower(_ expr: Expr, _ x: String) -> (power: Expr, rest: Expr)? {
        guard case .add(let terms) = Simplify.run(expr) else { return nil }
        var shared: Expr?, rest: [Expr] = []
        for term in terms {
            var factors: [Expr] = if case .multiply(let parts) = term { parts } else { [term] }
            guard let k = factors.firstIndex(where: { if case .power(.constant(.e), let power) = $0 { power.contains(x) } else { false } }), shared == nil || shared == factors[k] else { return nil }
            shared = factors.remove(at: k)
            rest.append(factors.isEmpty ? .one : Simplify.run(.multiply(factors)))
        }
        let bracket = Expr.add(rest)
        return shared.flatMap { bracket.contains(x) ? ($0, bracket) : nil }
    }

    /// Two moves: put it equal to something, for the reason given, then solve that.
    static func solving(_ left: Expr, to right: Expr = .zero, _ x: String, _ found: [MathLine], _ title: String, _ why: String) -> [Step] {
        var steps = [Step(title, why, [MathLine(left, right)])], gap = Simplify.run(left - right)
        if right.isZero, let (power, bracket) = sharedPower(left, x) {
            steps.append(Step("Take out \(Format.text(power)) as a factor", "It's never zero, so the bracket must be.", [MathLine(.multiply([power, bracket]), .zero)]))
            gap = bracket
        }
        return found.isEmpty ? steps : steps + [Step("Solve for \(x)", solvingWords(gap, x), found)]
    }

    // MARK: Written as powers

    /// 6/x² or 4√x written as a power, 6x⁻² or 4x^(1/2): nil when a term is one already.
    private static func asPower(_ term: Expr, _ x: String) -> Expr? {
        let (front, core) = apart(term, x)
        guard case .power(let base, let exponent) = core, base == .symbol(x), let n = exponent.number?.rational, n.numerator < 0 || exponent == .half || exponent == .fraction(1, 3) else { return nil }
        // (Kept from being written back as a fraction or a root.)
        let raised = Expr.power(base, .multiply(n.isInteger ? [.integer(n.numerator)] : [.integer(n.numerator), .power(.integer(n.denominator), .minusOne)]))
        return front.isOne ? raised : .multiply([front, raised])
    }

    private static func powerWords(_ terms: [Expr], _ x: String) -> [String] {
        let powers = terms.filter { asPower($0, x) != nil }.compactMap { term in if case .power(_, let e) = apart(term, x).core { e.number?.rational } else { nil } }
        var says: [String] = []
        if powers.contains(where: { $0.numerator < 0 }) { says.append("1/\(x)ⁿ is \(x)⁻ⁿ.") }
        if powers.contains(where: { $0.denominator == 2 }) { says.append("A square root is the power ½.") }
        if powers.contains(where: { $0.denominator == 3 }) { says.append("A cube root is the power ⅓.") }
        return says
    }

    /// The move before the power rule, where there's no power to see yet.
    static func powersStep(_ terms: [Expr], _ x: String) -> Step? {
        let lines = terms.compactMap { term in asPower(term, x).map { MathLine(term, $0) } }
        return lines.isEmpty ? nil : Step(lines.count == 1 ? "Write it as a power of \(x)" : "Write them as powers of \(x)", powerWords(terms, x).joined(separator: " "), lines)
    }

    /// Without that move, when the question has them as powers already: x^(−2).
    static func withoutPowers(_ steps: [Step], _ text: String) -> [Step] {
        guard text.range(of: #"\^ ?[({]? ?[-−]|⁻|\^ ?[({]? ?\d+ ?/|\^ ?[({]? ?\d*\.\d|\^ ?[½⅓⅔¼¾]"#, options: .regularExpression) != nil, !text.contains("√") else { return steps }
        return steps.filter { !$0.title.hasPrefix("Write it as a power of ") && !$0.title.hasPrefix("Write them as powers of ") }
    }

    /// What's quicker with the brackets multiplied out, or the fraction split up, before differentiating.
    private static func opened(_ expr: Expr, _ x: String) -> (title: String, how: String, plain: Expr)? {
        let (_, core) = apart(expr, x)
        func isPlain(_ e: Expr) -> Bool { if case .add(let terms) = e { terms.allSatisfy { [.number, .line, .power].contains(rule($0, x)) } } else { false } }
        if let (u, v) = quotient(core, x) {
            guard case .add = Simplify.expand(u), [.line, .power].contains(rule(v, x)) else { return nil }
            let plain = Simplify.expand(expr)
            guard isPlain(plain) else { return nil }
            let isOpen = if case .add = u { true } else { false }
            return (isOpen ? "Divide each term on the top by \(Format.text(v))" : "Multiply out the top, then divide by \(Format.text(v))", (isOpen ? "" : "Divide every term. ") + "Dividing powers of \(x) takes one power from the other.", plain)
        }
        guard case .multiply(let factors) = core, let whole = Polynomial(core, in: x), whole.degree <= 4, !factors.contains(where: { if case .power(.add, let n) = $0 { (n.number?.integer ?? 9) > 2 } else { false } }) else { return nil }
        let plain = Simplify.expand(expr)
        guard isPlain(plain) else { return nil }
        let isOne = factors.filter { if case .add = Simplify.asPower($0).0 { true } else { false } }.count == 1
        return ("Multiply out the bracket\(isOne ? "" : "s") first", "Then each term is just a power of \(x).", plain)
    }

    // MARK: Products, quotients, and one thing inside another

    /// The moves for a term that needs the product, the quotient or the chain rule, which come to `whole`.
    private static func moves(_ term: Expr, _ x: String, _ whole: Expr, _ setting: Setting, isPart: Bool) -> [Step] {
        let (front, core) = apart(term, x)
        // "Use the chain rule", and on which term where there are more: "Use the chain rule on 5e^(3x)".
        func title(_ rule: String) -> String {
            let about = " on " + Format.text(term)
            return (setting.isAgain ? "Differentiate again with the \(rule)" : "Use the \(rule)") + (isPart && about.count < 24 ? about : "")
        }
        let find = isPart || setting.isAgain ? "" : ": find u′ and v′"
        // dy/dx = what the rule gives = the same, tidied.
        func came(_ ways: Expr...) -> MathLine {
            var parts = [setting.name.map { .symbol($0) } ?? term]
            for way in ways + [whole] where Format.text(way) != Format.text(parts[parts.count - 1]) { parts.append(way) }
            return MathLine(parts: parts, relation: setting.name == nil ? "→" : "=")
        }
        func times(_ e: Expr) -> Expr { front.isOne ? e : .multiply([front, e]) }
        func needs(_ part: Expr, _ name: String) -> String? {
            switch rule(part, x) {
            case .chain: "\(name) needs the chain rule."
            case .product: "\(name) needs the product rule too."
            case .quotient: "\(name) needs the quotient rule too."
            default: nil
            }
        }
        if let (u, v) = quotient(core, x) {
            let du = tidy(derivative(u, x)), dv = tidy(derivative(v, x)), square = Expr.power(Simplify.power(v, .two), .minusOne)
            let top = Expr.add([Simplify.run(du * v), Simplify.run(-(u * dv))]), open = Simplify.expand(top), neat = squaresOfSineAndCosine(open)
            var steps = [Step(title("quotient rule") + find, (["Call the top u and the bottom v, and differentiate each one."] + [needs(u, "u"), needs(v, "v")].compactMap { $0 }).joined(separator: " "),
                              [MathLine(.symbol("u′"), du), MathLine(.symbol("v′"), dv)])]
            func count(_ e: Expr) -> Int { if case .add(let terms) = e { terms.count } else { 1 } }
            let put = "Put them into the quotient rule", how = "It's (u′v − uv′)/v²."
            if setting.isAgain {
                steps[0].explanation = how + " " + steps[0].explanation
                steps[0].lines.append(came(times(.multiply([top, square]))))
                return steps
            }
            if Format.text(open).contains("sin²"), Format.text(open).contains("cos²"), count(neat) < count(open) {
                let one = times(.multiply([top, square])), two = times(.multiply([open, square])), t = x == "θ" ? "x" : "θ"
                steps.append(Step(put, how, [Format.text(one) == Format.text(two) ? MathLine(one) : MathLine(one, two)]))
                steps.append(Step("Use sin² \(t) + cos² \(t) = 1 on the top", "Then see if anything cancels.", [came()]))
            } else {
                steps.append(Step(put, how, [came(times(.multiply([top, square])))]))
            }
            return steps
        }
        if case .multiply(let factors) = core {
            let u = factors[0], v = factors.count == 2 ? factors[1] : Expr.multiply(Array(factors.dropFirst()))
            let du = tidy(derivative(u, x)), dv = tidy(derivative(v, x))
            let parts = [MathLine(.symbol("u′"), du), MathLine(.symbol("v′"), dv)], put = came(times(.add([Simplify.run(du * v), Simplify.run(u * dv)])))
            let named = "Here u = \(Format.text(u)) and v = \(Format.text(v)).", more = [needs(u, "u"), needs(v, "v")].compactMap { $0 }
            // (The second time round it's one move: u′ and v′ may be what they were before.)
            if setting.isAgain { return [Step(title("product rule"), (["It's u′v + uv′.", named] + more).joined(separator: " "), parts + [put])] }
            return [Step(title(factors.count > 2 ? "product rule twice" : "product rule") + find, (["Call the two parts u and v, and differentiate each one.", named] + more).joined(separator: " "), parts),
                    Step("Put them into the product rule", "It's u′v + uv′.", [put])]
        }
        if case .function(.ln, let inside) = core, front.symbols.isEmpty, let split = logs(inside, x) {
            let plain = front.isOne ? split : Simplify.expand(front * split)
            return [Step("Split the log up first", "ln(ab) = ln a + ln b, and ln(a/b) = ln a − ln b.", [MathLine(term, plain)])] + explain(plain, x, whole, Setting(name: setting.name, isAgain: setting.isAgain))
        }
        if let inner = innerFunction(core, x) {
            let isPower: Bool = if case .power(let base, _) = core { !base.contains(x) } else { false }
            let more: String? = switch rule(inner, x) {
            case .chain: "That needs the chain rule too."
            case .product: "That needs the product rule."
            case .quotient: "That needs the quotient rule."
            default: nil
            }
            return [Step(title("chain rule"), ([chainWords(core, x)] + [more].compactMap { $0 }).joined(separator: " "),
                         [MathLine(.symbol(isPower ? "power′" : "inside′"), tidy(derivative(inner, x))), came()])]
        }
        return [Step("Write it as a power of e first", "uᵛ is e^(v ln u). Then use the chain rule, and the product rule on v ln u.", [came()])]
    }

    /// How the chain rule goes, for what's on the outside.
    private static func chainWords(_ core: Expr, _ x: String) -> String {
        switch core {
        case .power(.constant(.e), _): return "e to a power stays the same. Then multiply by the derivative of the power."
        case .power(let base, _) where !base.contains(x): return "aᵘ differentiates to aᵘ ln a. Then multiply by the derivative of the power."
        case .power(let base, let exponent):
            var first = "", isTrig = false
            if exponent == .half { first = "A square root is the power ½. " }
            else if exponent == .fraction(1, 3) { first = "A cube root is the power ⅓. " }
            else if exponent.number?.isNegative == true { first = "One over something is a negative power of it. " }
            else if case .function(let function, _) = base, function.takesAngle, let n = exponent.number?.integer, (2...4).contains(n) {
                let raised = ["²", "³", "⁴"][n - 2], t = x == "θ" ? "x" : "θ", name = Format.functionName(function)
                first = "\(name)\(raised) \(t) means (\(name) \(t))\(raised). "
                isTrig = true
            }
            return first + (isTrig ? "Multiply by the power, take one off it, then multiply by the derivative of \(Format.text(base))." : "Multiply by the power, take one off it and keep the inside. Then multiply by the derivative of the inside.")
        case .function(let function, _): return fact(function, x) + " Keep the inside as it is, then multiply by its derivative."
        default: return "Differentiate the outside and keep the inside. Then multiply by the derivative of the inside."
        }
    }

    /// ln((x + 1)/(x − 1)) as ln(x + 1) − ln(x − 1).
    private static func logs(_ inside: Expr, _ x: String) -> Expr? {
        guard case .multiply(let factors) = inside, factors.filter({ $0.contains(x) }).count > 1 else { return nil }
        var parts: [Expr] = []
        for factor in factors {
            let (base, power) = Simplify.asPower(factor)
            guard base.contains(x) || (factor.evaluate() ?? -1) > 0, let n = power.number?.rational, !n.isInteger || n.numerator % 2 != 0 || !base.contains(x) else { return nil }
            parts.append(Simplify.run(power * .function(.ln, base)))
        }
        return .add(parts)
    }

    /// u/v when a term is a fraction with the letter on the bottom.
    private static func quotient(_ expr: Expr, _ x: String) -> (Expr, Expr)? {
        let (top, bottom) = Simplify.numeratorAndDenominator(expr)
        guard bottom.contains(x), top.contains(x) else { return nil }
        return (top, bottom)
    }

    private static func hasInner(_ expr: Expr, _ x: String) -> Bool { innerFunction(expr, x) != nil }

    /// What's inside a function of a function, like 3x + 1 in sin(3x + 1).
    private static func innerFunction(_ expr: Expr, _ x: String) -> Expr? {
        switch expr {
        // (ln|u| goes as ln u does.)
        case .function(.ln, .function(.abs, let argument)): return argument != .symbol(x) && argument.contains(x) ? argument : nil
        case .function(_, let argument) where argument != .symbol(x) && argument.contains(x): return argument
        case .power(let base, let exponent) where !exponent.contains(x) && base != .symbol(x) && base.contains(x): return base
        case .power(let base, let exponent) where !base.contains(x) && exponent != .symbol(x) && exponent.contains(x): return exponent
        default: return nil
        }
    }

    static func derivative(_ expr: Expr, _ x: String) -> Expr {
        guard expr.contains(x) else { return .zero }
        switch expr {
        case .symbol: return .one
        case .add(let terms): return .add(terms.map { derivative($0, x) })
        case .multiply(let factors):
            let constant = factors.filter { !$0.contains(x) }
            let variable = factors.filter { $0.contains(x) }
            let products: [Expr] = variable.indices.map { i in
                .multiply(variable.enumerated().map { j, factor in j == i ? derivative(factor, x) : factor })
            }
            return .multiply(constant + [.add(products)])
        case .power(let base, let exponent):
            if !exponent.contains(x) {
                // Power rule and chain rule: n u^(n−1) u′
                return .multiply([exponent, .power(base, Simplify.run(exponent - .one)), derivative(base, x)])
            }
            if !base.contains(x) {
                // a^u = a^u ln a · u′
                let log: Expr = base == .constant(.e) ? .one : .function(.ln, base)
                return .multiply([expr, log, derivative(exponent, x)])
            }
            // u^v = u^v (v′ ln u + v u′/u)
            return .multiply([expr, .add([.multiply([derivative(exponent, x), .function(.ln, base)]),
                                          .multiply([exponent, derivative(base, x), .power(base, .minusOne)])])])
        // The log of a product, a quotient or a power is a sum of logs, each with an easy
        // derivative: ln((x + 1)/(x − 1)) gives 1/(x + 1) − 1/(x − 1). And ln|u| goes as ln u does.
        case .function(.ln, .function(.abs, let u)): return derivative(.function(.ln, u), x)
        case .function(.ln, .multiply(let factors)) where factors.contains(where: { $0.contains(x) }):
            return .add(factors.filter { $0.contains(x) }.map { derivative(.function(.ln, $0), x) })
        case .function(.ln, .power(let base, let exponent)) where !exponent.contains(x):
            return .multiply([exponent, derivative(.function(.ln, base), x)])
        case .function(let function, let u):
            let outer: Expr = switch function {
            case .sin: .function(.cos, u)
            case .cos: -.function(.sin, u)
            case .tan: .power(.function(.sec, u), .two)
            case .sec: .multiply([.function(.sec, u), .function(.tan, u)])
            case .csc: -.multiply([.function(.csc, u), .function(.cot, u)])
            case .cot: -.power(.function(.csc, u), .two)
            case .asin: .power(.one - .power(u, .two), .fraction(-1, 2))
            case .acos: -.power(.one - .power(u, .two), .fraction(-1, 2))
            case .atan: .power(.one + .power(u, .two), .minusOne)
            case .sinh: .function(.cosh, u)
            case .cosh: .function(.sinh, u)
            case .tanh: .one - .power(.function(.tanh, u), .two)
            case .ln: .power(u, .minusOne)
            case .log: .power(.multiply([u, .function(.ln, .integer(10))]), .minusOne)
            case .abs: .multiply([u, .power(.function(.abs, u), .minusOne)])
            }
            return .multiply([outer, derivative(u, x)])
        default:
            return .zero
        }
    }

    // MARK: Integration

    /// The methods are in `Integration`; this sets the answer out.
    static func integrate(_ expr: Expr, _ x: String, from: Expr?, to: Expr?, _ problem: Problem) -> Solution? {
        let integrand = Simplify.run(expr)
        let question = MathLine(expr)
        guard let from, let to else {
            guard let (found, steps) = Integration.antiderivative(integrand, x) else {
                return Solution(problem: problem, question: question, task: "Integrate", answers: [], steps: [],
                                note: "MathPeek can't integrate this exactly. Give limits (from a to b) to get a number.")
            }
            let constant = found.contains("C") ? "c" : "C"
            return Solution(problem: problem, question: question, task: "Integrate", answers: [MathLine(Integration.withConstant(problem.usesDecimals ? IntegralReading.decimals(found) : found, constant))],
                            steps: Integration.indefinite(steps, integrand, x, problem.text), note: "\(constant) is any constant: differentiating it gives 0.",
                            plot: Engine.plot(of: [("y", integrand), ("∫", found)]))
        }
        let a = Simplify.run(from), b = Simplify.run(to)
        let task = "Integrate from \(Format.text(a)) to \(Format.text(b))"
        let marks = [a.evaluate(), b.evaluate()].compactMap { $0 }
        func plot() -> Plot? { marks.count == 2 ? Engine.plot(of: [("y", integrand)], marks: marks) : nil }
        switch Integration.definite(integrand, x, a, b) {
        case .exact(let value, let antiderivative, var steps):
            steps = withoutPowers(steps, problem.text)
            if !antiderivative.isZero { steps.append(Integration.limitsStep(antiderivative, x, a, b, value)) }
            let (answer, approximation) = Engine.presentNumber(value, decimals: problem.usesDecimals)
            return Solution(problem: problem, question: question, task: task, answers: [MathLine(Integration.inRadians(answer))],
                            approximation: approximation, steps: steps, plot: plot())
        case .numeric(let value):
            let rounded = Integration.rounded(value, figures: 6)
            return Solution(problem: problem, question: question, task: task, answers: [MathLine(.number(.real(rounded)), relation: "≈")],
                            steps: [Step("Integrate numerically", "There's no neat formula for this one, so MathPeek added up thin slices under the curve.",
                                         [MathLine(.number(.real(rounded)), relation: "≈")])], plot: plot())
        case .none(let why):
            return Solution(problem: problem, question: question, task: task, answers: [], steps: [], note: why)
        case .unknown:
            return nil
        }
    }
}

extension Expr {
    /// Replaces every occurrence of `target`.
    func replacing(_ target: Expr, with replacement: Expr) -> Expr {
        if self == target { return replacement }
        switch self {
        case .add(let parts): return .add(parts.map { $0.replacing(target, with: replacement) })
        case .multiply(let parts):
            // Also a power of the target: x² when replacing x² in x⁴, and so on.
            return .multiply(parts.map { $0.replacing(target, with: replacement) })
        case .power(let base, let exponent):
            if case .power(let tBase, let tExponent) = target, tBase == base,
               let ratio = Simplify.run(exponent / tExponent).number?.integer {
                return .power(replacement, .integer(ratio))
            }
            return .power(base.replacing(target, with: replacement), exponent.replacing(target, with: replacement))
        case .function(let f, let argument): return .function(f, argument.replacing(target, with: replacement))
        default: return self
        }
    }
}
