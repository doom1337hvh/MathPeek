import Foundation

/// Solves equations, and simultaneous equations, with the working.
enum Solver {
    static func solve(_ equations: [Equation], unknowns: [String], _ problem: Problem) -> Solution? {
        if equations.count == 1 { return single(equations[0], unknowns.first, problem) }
        return system(equations, unknowns, problem)
    }

    // MARK: One equation

    static func single(_ equation: Equation, _ unknown: String?, _ problem: Problem) -> Solution? {
        // (A log to a base is kept as ln over ln: it's shown the way it was asked.)
        let question = MathLine(Logs.shown(equation.left), Logs.shown(equation.right))
        // (With the letter up in a power or in a log, 1.05 is kept as 21/20: ln 1.05 as a decimal would leave an answer that's half worked out.)
        let equation = ExactEquations.withExactDecimals(equation, unknown)
        let symbols = equation.left.symbols.union(equation.right.symbols)
        guard let x = unknown ?? Parser.mainVariable(symbols) else {
            // No letters: is it true?
            let left = Simplify.run(equation.left), right = Simplify.run(equation.right)
            guard let l = left.evaluate(), let r = right.evaluate() else { return nil }
            let holds = abs(l - r) < 1e-9 * max(1, abs(l))
            return Solution(problem: problem, question: question, task: "Check",
                            answers: [MathLine(left, right, relation: holds ? "=" : "≠")],
                            steps: [Step("Work out each side", "", [MathLine(left, right, relation: holds ? "=" : "≠")])],
                            note: holds ? "It's true." : "It's false.")
        }
        // An angle inside a sine, cosine or tangent: every one in the range asked for.
        if problem.trig?.range != nil || !isCosineRule(equation, x), let angles = TrigEquations.solution(equation, x, problem) { return angles }
        // (Not to be solved as if x were degrees.)
        if TrigEquations.isMixed(equation, x) { return nil }
        var steps: [Step] = []
        var expression = Simplify.run(equation.left - equation.right)
        var denominator: Expr = .one, cleared = equation
        if Engine.hasSymbolicDenominator(expression), Simplify.together(expression) != expression {
            let together = Simplify.together(expression)
            let (top, bottom) = Simplify.numeratorAndDenominator(together)
            if bottom.contains(x) {
                // (Each side times it, if that leaves no fractions: x − 3 = 2(x + 1).)
                let sides = [equation.left, equation.right].map { Simplify.run(Simplify.together(.multiply([$0, bottom]))) }
                let isCleared = sides.allSatisfy { PolynomialForm($0, in: x) != nil } && Simplify.expand(sides[0] - sides[1]) == Simplify.expand(top)
                if isCleared { cleared = Equation(left: sides[0], right: sides[1]) }
                steps.append(Step("Clear the fractions", "Multiply both sides by \(Format.text(bottom)).",
                                  [isCleared ? MathLine(sides[0], sides[1]) : MathLine(Simplify.expand(top), .zero)]))
                denominator = bottom
                expression = Simplify.expand(top)
            }
        }
        var outcome: (answers: [Expr], steps: [Step], note: String?, approximate: Bool)?
        if let form = PolynomialForm(expression, in: x), form.coefficients.values.allSatisfy({ !$0.contains(x) }) {
            switch form.degree {
            case 0:
                let always = Simplify.run(form.coefficient(0)).isZero
                return Solution(problem: problem, question: question, task: "Solve for \(x)", answers: [], steps: steps,
                                note: always ? "Every value of \(x) works: both sides are always equal."
                                             : "There's no solution: the two sides can never be equal.")
            case 1:
                let found = linear(cleared, form, x)
                outcome = found
                // 4/(√3 − 1) is 2 + 2√3.
                if found.0.count == 1, let (top, bottom) = Optional(Simplify.numeratorAndDenominator(found.0[0])), bottom.isSumOfTerms != nil, Surds.hasRoot(bottom), let neat = Surds.worked(found.0[0])?.answer, neat != found.0[0] {
                    outcome = ([neat], found.1 + [Step("Rationalise the denominator", "Multiply the top and the bottom by \(Format.text(bottom)) with the sign of its root changed.", [MathLine(.multiply([top, .power(bottom, .minusOne)]), neat)])], found.2, found.3)
                }
            case 2:
                outcome = quadratic(form, x, rearranged: !equation.right.isZero || Simplify.run(equation.left) != equation.left)
            default:
                outcome = higher(form, x)
            }
        } else {
            // (log₂ x = log₂ 6 − 1 is x = 3 by the laws of logs, and only e^((ln 6/ln 2 − 1) ln 2) undone a step at a time.)
            let direct = isolate(equation, x), isTangled = direct?.0.contains(where: ExactEquations.isTangled) == true
            outcome = isTangled ? nil : direct ?? Radicals.solve(equation, x)
            if outcome == nil, let found = ExactEquations.solve(equation, x) {
                if let lines = found.lines {
                    return Solution(problem: problem, question: question, task: "Solve for \(x)", answers: lines, steps: steps + found.steps, note: found.note,
                                    plot: Engine.plot(of: [(Format.text(equation.left), equation.left), (Format.text(equation.right), equation.right)], marks: []))
                }
                outcome = (found.answers, found.steps, found.note, false)
            }
            outcome = outcome ?? direct ?? numeric(expression, x)
        }
        guard let (found, moreSteps, givenNote, approximate) = outcome else { return nil }
        var answers = found, note = givenNote
        steps += moreSteps
        // ln(9)/2 is ln 3.
        if !approximate, answers.contains(where: \.containsFunction) || answers.contains(where: { $0.symbols.isEmpty && $0.number == nil }) {
            let tidy = answers.map(ExactEquations.neat)
            if tidy != answers {
                answers = tidy
                steps.append(Step("Write it more simply", "", tidy.map { MathLine(.symbol(x), $0) }))
            }
        }
        // Squaring both sides, or taking a modulus off, can let in a value that doesn't fit the equation it came from.
        if !approximate, let (kept, step) = Radicals.checked(answers, in: equation, x) {
            answers = kept
            steps.append(step)
            if kept.isEmpty { note = "There's no solution: " + Radicals.reason(equation, x) }
        }
        // Values that would divide by zero aren't solutions.
        if !denominator.isOne {
            answers = answers.filter { value in
                guard let d = Simplify.run(denominator.substituting(x, with: value)).evaluate() else { return true }
                return abs(d) > 1e-12
            }
        }
        if !approximate, let check = checkStep(equation, x, answers) { steps.append(check) }
        // An angle found in degrees says so, with the same angle in the other measure beside it.
        let isAngle = note?.contains("between 0") == true
        let inDegrees = isAngle && note?.contains("°") == true
        let lines = answers.map { MathLine(.symbol(x), $0, relation: approximate ? "≈" : "=", suffix: inDegrees && $0.symbols.isEmpty ? "°" : nil) }
        var approximation: String?
        if isAngle {
            let both = answers.compactMap { value -> String? in
                guard let v = value.evaluate() else { return nil }
                let degrees = inDegrees ? v : v * 180 / .pi, radians = inDegrees ? v * .pi / 180 : v
                func short(_ number: Double, _ places: Double) -> String { Format.decimal((number * places).rounded() / places) }
                return inDegrees ? "\(short(degrees, 100))° is \(short(radians, 10000)) rad" : "\(short(radians, 10000)) rad is \(short(degrees, 100))°"
            }
            if !both.isEmpty { approximation = both.joined(separator: ", ") }
        } else if !approximate {
            let decimals = answers.compactMap { value -> String? in
                guard value.number?.rational?.isInteger != true, value.symbols.isEmpty, let v = value.evaluate(), Format.text(value) != Format.decimal(v) else { return nil }
                return "\(x) ≈ " + Format.decimal(v)
            }
            if !decimals.isEmpty { approximation = decimals.joined(separator: " or ") }
        }
        let marks = answers.compactMap { $0.evaluate() }
        return Solution(problem: problem, question: question, task: "Solve for \(x)", answers: lines,
                        approximation: approximation, steps: steps, note: answers.isEmpty ? (note ?? "There are no real solutions.") : note,
                        plot: Engine.plot(of: equation.right.isZero ? [(Format.text(equation.left), equation.left)]
                                                    : [(Format.text(equation.left), equation.left), (Format.text(equation.right), equation.right)],
                                          marks: marks))
    }

    /// ax + b = 0, shown as the moves people make: subtract, then divide.
    private static func linear(_ equation: Equation, _ form: PolynomialForm, _ x: String) -> ([Expr], [Step], String?, Bool) {
        // With letters in it, the brackets are multiplied out: C − B rather than −(B − C).
        func negated(_ b: Expr) -> Expr { b.symbols.isEmpty ? Simplify.run(-b) : Simplify.expand(Simplify.run(-b)) }
        let value = Simplify.run(negated(form.coefficient(0)) / form.coefficient(1))
        // The letter stays on the side with more of it, so nothing goes negative that needn't: 340 = 0.85f, 2 = 2x − 4.
        var equation = equation, form = form
        if let more = PolynomialForm(equation.right, in: x)?.coefficient(1), let left = PolynomialForm(equation.left, in: x),
           left.coefficient(1).isZero || (left.coefficient(1).evaluate() ?? 0) < (more.evaluate() ?? 0),
           // (−2x = 10 is one move as it is.)
           !(more.isZero && left.coefficient(0).isZero),
           let turned = PolynomialForm(Simplify.run(equation.right - equation.left), in: x), turned.degree == 1 {
            equation = Equation(left: equation.right, right: equation.left)
            form = turned
        }
        let solved = MathLine(.symbol(x), value)
        // T = 1/50 is there already, or there's only the other side to work out.
        if equation.left == .symbol(x), !equation.right.contains(x) {
            return ([value], [Step(Format.text(equation.right) == Format.text(value) ? "Collect the \(x) terms" : "Work out the other side", "", [solved])], nil, false)
        }
        var steps: [Step] = []
        let hasBrackets = Engine.containsBrackets(equation.left) || Engine.containsBrackets(equation.right)
        // x/2 − (x − 1)/3 = 4: the fractions go first. (x/3 − 2 = 5 is quicker as it is.)
        let sides = [equation.left, equation.right].map(Simplify.expand), numbers = sides.flatMap { side in
            PolynomialForm(side, in: x).map { [$0.coefficient(1), $0.coefficient(0)] } ?? []
        }.map { $0.number?.rational }
        if numbers.count == 4, numbers.allSatisfy({ $0 != nil }), !MathLine(equation.left, equation.right).text.contains("."),
           let share = form.coefficient(1).number?.rational, let rest = form.coefficient(0).number?.rational, !share.isInteger || !rest.isInteger {
            let times = numbers.compactMap { $0?.denominator }.reduce(1) { one, other in
                guard one < 10_000, other < 10_000 else { return 10_000 }
                var (p, q) = (one, other)
                while q != 0 { (p, q) = (q, p % q) }
                return one / p * other
            }
            let isQuicker = rest.isInteger && abs(share.numerator) == 1 && !hasBrackets
                || !equation.right.contains(x) && !isSum(equation.left)
            let whole = sides.map { Simplify.expand(.multiply([.integer(times), $0])) }
            if !isQuicker, times > 1, times < 10_000, let cleared = PolynomialForm(Simplify.run(whole[0] - whole[1]), in: x), cleared.degree == 1 {
                equation = Equation(left: whole[0], right: whole[1])
                form = cleared
                steps.append(Step("Clear the fractions", "Multiply every term by \(times)\(hasBrackets ? ", and multiply out the brackets" : "").", [MathLine(whole[0], whole[1])]))
            }
        }
        let a = form.coefficient(1), b = form.coefficient(0)
        if steps.isEmpty, hasBrackets {
            steps.append(Step("Expand the brackets", "",
                              [MathLine(Simplify.expand(equation.left), Simplify.expand(equation.right))]))
        }
        let left = PolynomialForm(equation.left, in: x), right = PolynomialForm(equation.right, in: x)
        var moves: [String] = []
        if let right, !right.coefficient(1).isZero {
            moves.append(describe(right.coefficient(1), times: x, side: "from"))
        }
        if let left, !left.coefficient(0).isZero {
            moves.append(describe(left.coefficient(0), times: nil, side: "from"))
        }
        let ax = Simplify.multiply([a, .symbol(x)]), minusB = negated(b), collected = MathLine(ax, minusB)
        // (4b = 28 has nothing to collect; 3x + 2x = 20 has.)
        let from = steps.last?.lines.first ?? MathLine(equation.left, equation.right)
        let isOneTerm = !isSum(from.parts[0]) && Simplify.run(from.parts[0]) == ax
        if !(moves.isEmpty && isOneTerm && Format.text(from.parts[1]) == Format.text(minusB)) {
            // One term each side already, 2E = 3 × 4², and only the arithmetic to do.
            let isOnItsOwn = moves.isEmpty && isOneTerm
            steps.append(Step(isOnItsOwn ? "Work out the other side" : moves.isEmpty ? "Collect the \(x) terms" : moves.joined(separator: ", and ").capitalizedFirst,
                              isOnItsOwn ? "" : moves.count == 1 && right?.coefficient(1).isZero == true ? "That leaves \(Format.text(ax)) on its own."
                                : "Get the \(x) terms on one side and the rest on the other.", [collected]))
        }
        if !a.isOne {
            // x/3 = 5 is undone by multiplying, and so is x/π = 3.
            let over = Simplify.run(.one / a), undo: String
            if a == .minusOne {
                undo = "Multiply both sides by −1"
            } else if let share = a.number?.rational, !share.isInteger, Format.text(a).contains("/") {
                undo = abs(share.numerator) == 1 ? "Multiply both sides by \(share.numerator < 0 ? "−" : "")\(share.denominator)"
                    : "Multiply both sides by \(share.denominator), then divide by \(Format.text(.integer(Int(share.numerator))))"
            } else if a.symbols.isEmpty, Format.text(equation.left).contains("/"), !Format.text(over).contains("/") {
                undo = "Multiply both sides by \(Format.text(over))"
            } else {
                undo = "Divide both sides by \(Format.text(a))"
            }
            steps.append(Step(undo, "", [solved]))
        }
        if steps.isEmpty { steps = [Step("Collect the \(x) terms", "", [solved])] }
        return ([value], steps, nil, false)
    }

    private static func isSum(_ expr: Expr) -> Bool { if case .add = expr { true } else { false } }

    /// "Subtract 3 from both sides" or "Add 3 to both sides".
    private static func describe(_ amount: Expr, times x: String?, side: String) -> String {
        let (coefficient, _) = Simplify.splitCoefficient(amount)
        let negative = coefficient.isNegative || amount.number?.isNegative == true
        let size = negative ? Simplify.run(-amount) : amount
        let term = x.map { Format.text(Simplify.multiply([size, .symbol($0)])) } ?? Format.text(size)
        return negative ? "add \(term) to both sides" : "subtract \(term) from both sides"
    }

    private static func quadratic(_ form: PolynomialForm, _ x: String, rearranged: Bool) -> ([Expr], [Step], String?, Bool) {
        var steps: [Step] = []
        let a = form.coefficient(2), b = form.coefficient(1), c = form.coefficient(0)
        let variable = Expr.symbol(x)
        let standard = Simplify.add([Simplify.multiply([a, Simplify.power(variable, .two)]), Simplify.multiply([b, variable]), c])
        if rearranged {
            steps.append(Step("Rearrange to equal zero", "Get everything on one side, in the form ax² + bx + c = 0.",
                              [MathLine(standard, .zero)]))
        }
        if let poly = Polynomial(standard, in: x) {
            // x(ax + b) = 0
            if c.isZero {
                let inner = Simplify.add([Simplify.multiply([a, variable]), b])
                steps.append(Step("Take out \(x) as a common factor", "", [MathLine(.multiply([variable, inner]), .zero)]))
                let other = Simplify.run(-b / a)
                steps.append(Step("Set each factor to zero", "If a product is zero, one of its factors is zero.",
                                  [MathLine(variable, .zero), MathLine(variable, other)]))
                return (sortedValues([.zero, other]), steps, nil, false)
            }
            let roots = poly.rationalRoots
            if !roots.isEmpty, !b.isZero {
                let (factors, _, factorSteps) = Engine.factorPolynomial(poly)
                steps += factorSteps.map { step in
                    var step = step
                    step.lines = step.lines.map { MathLine($0.parts[0], .zero) }
                    return step
                }
                let values = roots.map { Expr.number(.exact($0)) }
                steps.append(Step("Set each bracket to zero", "If a product is zero, one of its factors is zero.",
                                  factors.filter { $0.contains(x) }.map { MathLine($0, .zero) }))
                return (values, steps, roots.count == 1 ? "This is a repeated root." : nil, false)
            }
        }
        // No x term: x² on its own, then the square root of both sides.
        if b.isZero {
            let square = Simplify.expand(Simplify.run(-c / a))
            if !square.symbols.isEmpty || (square.evaluate() ?? -1) > 0 {
                // (With letters under it the root stays in one piece: √(2s/a), not √2√s/√a.)
                func hasRoot(_ expr: Expr) -> Bool {
                    switch expr {
                    case .add(let parts), .multiply(let parts): return parts.contains(where: hasRoot)
                    case .power(let base, let exponent): return exponent.number?.rational?.isInteger == false || hasRoot(base)
                    default: return false
                    }
                }
                let split = Simplify.power(square, .half)
                let isWhole = square.symbols.isEmpty || !hasRoot(split)
                let root = isWhole ? split : Expr.power(Simplify.run(Simplify.together(square)), .half)
                // (x² = 49 needn't become x² − 49 = 0 first.)
                steps = [Step("Get \(x)² on its own", "", [MathLine(Simplify.power(variable, .two), square)])]
                steps.append(Step("Take the square root of both sides", "A square root can be positive or negative.",
                                  [MathLine(variable, root), MathLine(variable, isWhole ? Simplify.run(-root) : -root)]))
                return (isWhole ? sortedValues([root, Simplify.run(-root)]) : [root, -root], steps, nil, false)
            }
        }
        // The quadratic formula.
        let discriminant = Simplify.run(Simplify.power(b, .two) - Simplify.multiply([.integer(4), a, c]))
        // (Not where the question has an a, b or c of its own.)
        let isClear = Set(["a", "b", "c"]).isDisjoint(with: Set([x]).union(a.symbols).union(b.symbols).union(c.symbols))
        steps.append(Step("Use the quadratic formula", "For ax² + bx + c = 0, x = (−b ± √(b² − 4ac)) / 2a.",
                          isClear ? [MathLine(.symbol("a"), a), MathLine(.symbol("b"), b), MathLine(.symbol("c"), c)] : []))
        steps.append(Step("Work out the discriminant", "b² − 4ac tells you how many real solutions there are.",
                          [MathLine(.add([.power(b, .two), .multiply([.minusOne, .multiply([.integer(4), a, c])])]), discriminant)]))
        if let d = discriminant.evaluate(), d < 0, discriminant.symbols.isEmpty {
            // Complex roots: −b/2a ± (√|D|/2a) i
            let real = Simplify.run(-b / (.two * a))
            let imaginary = Simplify.run(Simplify.power(Simplify.run(-discriminant), .half) / (.two * a))
            let i = Expr.symbol("i")
            let roots = [Simplify.add([real, Simplify.multiply([imaginary, i])]),
                         Simplify.add([real, Simplify.multiply([Simplify.run(-imaginary), i])])]
            steps.append(Step("The discriminant is negative", "So there are no real solutions. Using i = √−1, the complex solutions are:",
                              roots.map { MathLine(variable, $0) }))
            return ([], steps, "No real solutions. Complex: \(x) = " + roots.map(Format.text).joined(separator: " or "), false)
        }
        let root = Simplify.power(discriminant, .half)
        let values = [Expr.add([-b, root]), Expr.add([-b, -root])].map { top in
            tidiest([Simplify.run(.multiply([top, .power(Simplify.run(.two * a), .minusOne)])),
                     Simplify.expand(top / (.two * a))])
        }
        steps.append(Step("Put the numbers in", "", values.map { MathLine(variable, $0) }))
        if discriminant.isZero { return ([values[0]], steps, "This is a repeated root.", false) }
        return (sortedValues(values), steps, nil, false)
    }

    /// Cubics and above: the factor theorem, then whatever's left.
    private static func higher(_ form: PolynomialForm, _ x: String) -> ([Expr], [Step], String?, Bool)? {
        let standard = Simplify.add((0...form.degree).map { Simplify.multiply([form.coefficient($0), Simplify.power(.symbol(x), .integer($0))]) })
        guard let poly = Polynomial(standard, in: x) else { return nil }
        var steps = [Step("Rearrange to equal zero", "", [MathLine(standard, .zero)])]
        let (factors, remaining, factorSteps) = Engine.factorPolynomial(poly)
        steps += factorSteps
        var values: [Expr] = poly.rationalRoots.map { .number(.exact($0)) }
        var approximate = false
        if remaining.degree == 2, let (more, moreSteps, _, _) = Optional(quadratic(PolynomialForm(remaining.expr, in: x)!, x, rearranged: false)) {
            steps += moreSteps
            values += more
        } else if remaining.degree > 2 {
            let numeric = remaining.realRoots.map { Expr.number(.real($0)) }
            if !numeric.isEmpty {
                steps.append(Step("Find the other roots numerically", "What's left doesn't factorise into nice numbers.",
                                  numeric.map { MathLine(.symbol(x), $0, relation: "≈") }))
                if factors.isEmpty { approximate = true }
                values += numeric
            }
        }
        if !factors.isEmpty {
            steps.append(Step("Set each factor to zero", "", factors.map { MathLine($0, .zero) }))
        }
        return (sortedValues(values), steps, nil, approximate)
    }

    /// Undoes what's been done to the unknown, one move at a time: 2^x = 8, sin x = 0.5,
    /// (x + 1)² = 9, ln x = 2.
    private static func isolate(_ equation: Equation, _ x: String) -> ([Expr], [Step], String?, Bool)? {
        var left = Simplify.run(equation.left), right = Simplify.run(equation.right)
        if !left.contains(x) { swap(&left, &right) }
        guard left.contains(x), !right.contains(x) else { return nil }
        var branches: [Expr] = [right]
        var steps: [Step] = []
        var trigApplied = false
        for _ in 0..<12 {
            if left == .symbol(x) { break }
            switch left {
            case .add(let terms):
                let with = terms.filter { $0.contains(x) }, without = terms.filter { !$0.contains(x) }
                guard with.count == 1 else { return nil }
                let moved = Simplify.add(without)
                branches = branches.map { Simplify.run($0 - moved) }
                left = with[0]
                steps.append(Step(describe(moved, times: nil, side: "from").capitalizedFirst, "",
                                  branches.map { MathLine(left, $0) }))
            case .multiply(let factors):
                let with = factors.filter { $0.contains(x) }, without = factors.filter { !$0.contains(x) }
                guard with.count == 1 else { return nil }
                let divisor = Simplify.multiply(without)
                branches = branches.map { Simplify.run($0 / divisor) }
                left = with[0]
                let isDivision = (divisor.number?.rational.map { !$0.isInteger && $0.numerator == 1 }) ?? false
                let title = isDivision ? "Multiply both sides by \(Format.text(Simplify.run(.one / divisor)))"
                                       : "Divide both sides by \(Format.text(divisor))"
                steps.append(Step(title, "", branches.map { MathLine(left, $0) }))
            case .power(let base, let exponent) where base.contains(x) && !exponent.contains(x):
                let inverse = Simplify.run(.one / exponent)
                if let n = exponent.number?.integer, n % 2 == 0 {
                    branches = branches.flatMap { value -> [Expr] in
                        guard (value.evaluate() ?? 0) >= 0 else { return [] }
                        let root = Simplify.power(value, inverse)
                        return root.isZero ? [root] : [root, Simplify.run(-root)]
                    }
                    steps.append(Step("Take the square root of both sides" + (n == 2 ? "" : " (\(n)th root)"),
                                      "Remember the ± : both the positive and negative roots work.",
                                      branches.map { MathLine(base, $0) }))
                } else if let power = exponent.number?.rational, power.numerator % 2 == 0, power.denominator % 2 == 1 {
                    // x^(2/3) = 4: the cube root is squared, so it can be 2 or −2.
                    branches = branches.flatMap { value -> [Expr] in
                        guard (value.evaluate() ?? 0) >= 0 else { return [] }
                        let root = Simplify.power(value, inverse)
                        return root.isZero ? [root] : [root, Simplify.run(-root)]
                    }
                    steps.append(Step("Raise both sides to the power \(Format.text(inverse))", "The power has an even number on top, so the value can be positive or negative.", branches.map { MathLine(base, $0) }))
                } else {
                    branches = branches.map { Simplify.power($0, inverse) }
                    let title = exponent == .minusOne ? "Flip both sides" : "Raise both sides to the power \(Format.text(inverse))"
                    steps.append(Step(title, "", branches.map { MathLine(base, $0) }))
                }
                left = base
            case .power(let base, let exponent) where exponent.contains(x) && !base.contains(x):
                branches = branches.compactMap { value in
                    guard (value.evaluate() ?? 1) > 0 else { return nil }
                    return logarithm(value, base: base)
                }
                let explanation = base == .constant(.e) ? "ln undoes e^." : "Take logs, then divide by log \(Format.text(base))."
                steps.append(Step("Take logs of both sides", explanation, branches.map { MathLine(exponent, $0) }))
                left = exponent
            case .function(let function, let argument):
                switch function {
                case .ln:
                    branches = branches.map { Simplify.power(.constant(.e), $0) }
                    steps.append(Step("Raise e to both sides", "e^ undoes ln.", branches.map { MathLine(argument, $0) }))
                case .log:
                    branches = branches.map { Simplify.power(.integer(10), $0) }
                    steps.append(Step("Raise 10 to both sides", "10^ undoes log.", branches.map { MathLine(argument, $0) }))
                case .abs:
                    branches = branches.flatMap { [$0, Simplify.run(-$0)] }
                    steps.append(Step("Remove the modulus", "What's inside is either the value or minus it.",
                                      branches.map { MathLine(argument, $0) }))
                case .sec, .csc, .cot:
                    // cosec x = 2 is sin x = 1/2.
                    guard branches.allSatisfy({ !$0.isZero }) else { return nil }
                    let plain: MathFunction = function == .sec ? .cos : (function == .csc ? .sin : .tan)
                    branches = branches.map { Simplify.run(.one / $0) }
                    left = .function(plain, argument)
                    steps.append(Step("Turn both sides over", "\(Format.functionName(function)) is 1 over \(plain.rawValue).", branches.map { MathLine(left, $0) }))
                    continue
                case .asin, .acos, .atan:
                    // arcsin x = π/3 is x = sin(π/3), where the value is one an inverse sine can have.
                    let plain: MathFunction = function == .asin ? .sin : (function == .acos ? .cos : .tan), quarter = MathSettings.angles == .degrees ? 90 : Double.pi / 2
                    branches = branches.filter { value in
                        guard let size = value.evaluate() else { return false }
                        return function == .acos ? size >= -1e-12 && size <= 2 * quarter + 1e-12 : (function == .asin ? abs(size) <= quarter + 1e-12 : abs(size) < quarter - 1e-12)
                    }
                    guard !branches.isEmpty else { return nil }
                    branches = branches.map { TrigValues.exact(.function(plain, $0), true) ?? Simplify.apply(plain, $0) }
                    steps.append(Step("Take the \(plain == .sin ? "sine" : (plain == .cos ? "cosine" : "tangent")) of both sides", "It undoes \(Format.functionName(function)).", branches.map { MathLine(argument, $0) }))
                case .sin, .cos, .tan:
                    let inverse: MathFunction = function == .sin ? .asin : (function == .cos ? .acos : .atan)
                    let principal = branches.map { Simplify.apply(inverse, $0) }
                    steps.append(Step("Use the inverse \(function.rawValue)", "This gives the principal value.",
                                      principal.map { MathLine(argument, $0) }))
                    trigApplied = true
                    left = argument
                    branches = principal
                    continue
                default:
                    return nil
                }
                left = argument
            default:
                return nil
            }
        }
        guard left == .symbol(x) else { return nil }
        if trigApplied {
            // Every solution in one turn, found from the graph's symmetry and checked numerically.
            let f = Simplify.run(equation.left - equation.right)
            let degrees = MathSettings.angles == .degrees
            let range = degrees ? 0.0...360.0 : 0.0...(2 * Double.pi)
            // The cosine rule, cos A = (b² + c² − a²)/(2bc), is about an angle of a triangle: under half a turn.
            if isCosineRule(equation, x) {
                let half = degrees ? 180.0 : Double.pi
                let inside = roots(of: f, x, in: 0.0...half).filter { $0 > 1e-9 && $0 < half - 1e-9 }.map { exactAngle($0) }
                if inside.count == 1 {
                    return (inside, steps, degrees ? "An angle of a triangle, between 0° and 180°." : "An angle of a triangle, between 0 and π.", false)
                }
            }
            let values = roots(of: f, x, in: range).filter { $0 < range.upperBound - 1e-9 }.map { exactAngle($0) }
            steps.append(Step("Find every solution from " + (degrees ? "0° to 360°" : "0 to 2π"),
                              "Sine and cosine repeat every 360°, so there are usually two solutions in one turn.",
                              values.map { MathLine(.symbol(x), $0, suffix: degrees ? "°" : nil) }))
            return (values, steps, degrees ? "Solutions between 0° and 360°." : "Solutions between 0 and 2π.", false)
        }
        return (sortedValues(branches.map(Simplify.run)), steps, nil, false)
    }

    /// cos x = a sum of three squares over a product, as the cosine rule is written.
    private static func isCosineRule(_ equation: Equation, _ x: String) -> Bool {
        let sides = [equation.left, equation.right]
        guard let other = sides.first(where: { !$0.contains(x) }), sides.contains(.function(.cos, .symbol(x))), other.symbols.isEmpty else { return false }
        func squares(_ expr: Expr) -> Int {
            switch expr {
            case .power(let base, let exponent):
                if exponent == .two, base.number != nil { return 1 }
                return exponent == .minusOne ? 0 : squares(base)
            case .add(let parts): return parts.map(squares).reduce(0, +)
            case .multiply(let parts): return parts.map(squares).reduce(0, +)
            default: return 0
            }
        }
        return squares(other) == 3
    }

    /// log base `base` of `value`, exactly when it's whole: log₂ 8 = 3.
    private static func logarithm(_ value: Expr, base: Expr) -> Expr {
        if base == .constant(.e) { return Simplify.apply(.ln, value) }
        if let v = value.evaluate(), let b = base.evaluate(), v > 0, b > 0 {
            let exact = Foundation.log(v) / Foundation.log(b)
            if abs(exact - exact.rounded()) < 1e-12 { return .integer(Int(exact.rounded())) }
            if let r = nearbyFraction(exact) { return .number(.exact(r)) }
        }
        return Simplify.run(.function(.ln, value) / .function(.ln, base))
    }

    private static func nearbyFraction(_ value: Double) -> Rational? {
        for denominator in 2...12 {
            let top = (value * Double(denominator)).rounded()
            if abs(top / Double(denominator) - value) < 1e-12 { return Rational.make(Int(top), denominator) }
        }
        return nil
    }

    /// An angle as a nice value if it's close to one: 30, or π/6.
    private static func exactAngle(_ value: Double) -> Expr {
        if MathSettings.angles == .degrees {
            if abs(value - value.rounded()) < 1e-7 { return .integer(Int(value.rounded())) }
            return .number(.real(value))
        }
        if let k = nearbyFraction(value / .pi) ?? (abs(value / .pi - (value / .pi).rounded()) < 1e-9 ? Rational(Int((value / .pi).rounded())) : nil) {
            return Simplify.multiply([.number(.exact(k)), .pi])
        }
        return .number(.real(value))
    }

    /// When nothing else works: where the two sides cross, found numerically.
    private static func numeric(_ f: Expr, _ x: String) -> ([Expr], [Step], String?, Bool)? {
        let range = MathSettings.angles == .degrees && f.containsFunction ? -360.0...360.0 : -100.0...100.0
        // (Only a sin or a cos goes on for ever: anything else is looked at a long way past the ends too.)
        let found = roots(of: f, x, in: range) + (f.containsTrig ? [] : farRoots(of: f, x, past: range.upperBound))
        // (Whole numbers and simple fractions that fit exactly are exact answers.)
        let exact = found.compactMap { root in (1...12).lazy.compactMap { Rational.make(Int((root * Double($0)).rounded()), $0) }.first { abs($0.double - root) < 1e-7 } }.map { Expr.number(.exact($0)) }
        if !found.isEmpty, exact.count == found.count, exact.allSatisfy({ Simplify.run(f.substituting(x, with: $0)).isZero }) {
            return (exact, [Step("Find where both sides are equal", "This can't be rearranged for \(x), so look for the values that make the two sides equal. Each of these fits exactly.",
                                 exact.map { MathLine(.symbol(x), $0) })], nil, false)
        }
        let values = found.map { Expr.number(.real($0)) }
        let step = Step("Solve numerically", "This can't be rearranged for \(x), so MathPeek found where both sides are equal, between \(Format.decimal(range.lowerBound)) and \(Format.decimal(range.upperBound)).",
                        values.map { MathLine(.symbol(x), $0, relation: "≈") })
        return (values, [step], values.isEmpty ? "No solutions between \(Format.decimal(range.lowerBound)) and \(Format.decimal(range.upperBound))." : nil, true)
    }

    /// Where `f` is zero in `range`: sign changes, narrowed down by halving, and places where it touches zero and turns back.
    static func roots(of f: Expr, _ x: String, in range: ClosedRange<Double>) -> [Double] {
        let samples = 4000
        let width = (range.upperBound - range.lowerBound) / Double(samples)
        return roots(of: f, x, at: (0...samples).map { range.lowerBound + Double($0) * width })
    }

    /// The same further out, in steps that grow: ln x = 6.5 − x/1000 crosses past 600.
    private static func farRoots(of f: Expr, _ x: String, past end: Double) -> [Double] {
        let places = (0...600).map { end * Foundation.pow(1.04, Double($0)) }
        return (roots(of: f, x, at: places) + roots(of: f, x, at: places.reversed().map { -$0 })).filter { abs($0) > end + 1e-7 }
    }

    private static func roots(of f: Expr, _ x: String, at places: [Double]) -> [Double] {
        let terms: [Expr] = if case .add(let parts) = f { parts } else { [f] }
        func value(_ t: Double) -> Double? { f.evaluate([x: t]) }
        /// How big the parts are that come to it: 2^x − 3^x is tiny a long way below nought, but not beside 2^x.
        func size(_ t: Double) -> Double { terms.reduce(0) { $0 + abs($1.evaluate([x: t]) ?? 0) } }
        func isZero(_ v: Double, at t: Double) -> Bool { terms.count == 1 ? v == 0 && size(t + 1e-3) > 0 : size(t) > 0 && abs(v) < 1e-12 * min(1, size(t)) }
        func bisected(_ from: Double, _ to: Double, _ sign: Double) -> Double {
            var (low, high) = (from, to)
            for _ in 0..<100 {
                let middle = (low + high) / 2
                guard let mv = value(middle) else { break }
                if mv * sign < 0 { high = middle } else { low = middle }
            }
            return (low + high) / 2
        }
        var found: [Double] = []
        var previous: (Double, Double)?, before: (Double, Double)?, gap: Double?
        for t in places {
            guard let v = value(t) else {
                // Just before it stops being defined: ln(1 − x) = 5 is nearer to 1 than any sample.
                if let (pt, pv) = previous, let edge = edge(defined: pt, not: t, value), let last = value(edge), last * pv < 0, abs(last) > 1e-6 * size(edge) { found.append(bisected(pt, edge, pv)) }
                (previous, before, gap) = (nil, nil, t)
                continue
            }
            if let start = gap, let edge = edge(defined: t, not: start, value), let first = value(edge), first * v < 0, abs(first) > 1e-6 * size(edge) { found.append(bisected(edge, t, first)) }
            gap = nil
            if isZero(v, at: t) { found.append(t) }
            if let (pt, pv) = previous, pv * v < 0 {
                let root = bisected(pt, t, pv)
                // A jump across an asymptote isn't a root.
                if let rv = value(root), abs(rv) < 1e-6 * max(1, min(size(root), 1e6)) { found.append(root) }
            }
            // It comes down to zero and goes back up without crossing: a repeated root.
            if let (bt, bv) = before, let (_, pv) = previous, bv * v > 0, pv * v > 0, abs(pv) < abs(bv), abs(pv) <= abs(v) {
                var (low, high) = (bt, t)
                for _ in 0..<200 {
                    let a = low + (high - low) / 3, b = high - (high - low) / 3
                    guard let av = value(a), let bv = value(b) else { break }
                    if abs(av) < abs(bv) { high = b } else { low = a }
                }
                let turn = (low + high) / 2
                if let tv = value(turn), abs(tv) < 1e-11 * max(size(turn), 1e-300), size(turn) > 1e-9 { found.append(turn) }
            }
            before = previous
            previous = (t, v)
        }
        var distinct: [Double] = []
        for root in found.sorted() where !distinct.contains(where: { abs($0 - root) < 1e-7 * max(1, abs(root)) }) {
            // (A place where it isn't defined, with the value all round it heading for nought, is a hole: (x² − 9)/(x − 3) = 6 at 3.)
            let near = (root * 12).rounded() / 12
            if abs(near - root) < 1e-6, value(near) == nil { continue }
            distinct.append(abs(root) < 1e-12 ? 0 : root)
        }
        return distinct
    }

    /// The last place something is defined on the way to where it isn't.
    private static func edge(defined: Double, not: Double, _ value: (Double) -> Double?) -> Double? {
        var (inside, outside) = (defined, not)
        for _ in 0..<200 {
            let middle = (inside + outside) / 2
            if middle == inside || middle == outside { break }
            if value(middle) == nil { outside = middle } else { inside = middle }
        }
        return inside
    }

    private static func sortedValues(_ values: [Expr]) -> [Expr] {
        var unique: [Expr] = []
        for value in values where !unique.contains(value) { unique.append(value) }
        return unique.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
    }

    /// The shortest way to write it.
    static func tidiest(_ options: [Expr]) -> Expr {
        options.min { Format.text($0).count < Format.text($1).count } ?? options[0]
    }

    /// Puts the answer back into the question.
    private static func checkStep(_ equation: Equation, _ x: String, _ answers: [Expr]) -> Step? {
        guard let value = answers.first, value.number?.rational != nil, answers.count <= 3 else { return nil }
        let left = equation.left.substituting(x, with: value)
        let right = equation.right.substituting(x, with: value)
        guard let l = left.evaluate(), let r = right.evaluate(), abs(l - r) < 1e-6 * max(1, abs(l)) else { return nil }
        let leftValue = Simplify.run(left), rightValue = Simplify.run(right)
        return Step("Check", "Put \(x) = \(Format.text(value)) back in: both sides match.",
                    [MathLine(left, leftValue), MathLine(right, rightValue)])
    }

    // MARK: Simultaneous equations

    private static func system(_ equations: [Equation], _ given: [String], _ problem: Problem) -> Solution? {
        let symbols = equations.reduce(into: Set<String>()) { $0.formUnion($1.left.symbols.union($1.right.symbols)) }
        let unknowns = given.isEmpty ? symbols.sorted { order($0) < order($1) } : given
        guard !unknowns.isEmpty else { return nil }
        let question = MathLine(parts: [], relation: "")
        let labelled = equations.enumerated().map { MathLine($1.left, $1.right) }
        var steps = [Step("Number the equations", "", labelled)]
        steps[0].explanation = labelled.indices.map { "(\($0 + 1))" }.joined(separator: ", ")

        if let (values, moreSteps) = linearSystem(equations, unknowns) {
            steps += moreSteps
            let lines = zip(unknowns, values).map { MathLine(.symbol($0), $1) }
            var solution = Solution(problem: problem, question: question, task: "Solve the simultaneous equations",
                                    answers: lines, steps: steps)
            solution.answerSets = [lines]
            solution.question = MathLine(parts: equations.map { $0.left }, relation: ",")
            solution.question = labelled.first!
            return solution
        }
        // Linear, but elimination got nowhere: they contradict each other, or say the same thing.
        if let rows = linearRows(equations, unknowns), rows.count == unknowns.count {
            let contradictory = rank(rows.map { Array($0.dropLast()) }) < rank(rows)
            let line: (String, String) = contradictory
                ? ("The equations contradict each other", "No values can make them all true, so there's no solution.")
                : ("The equations say the same thing", "One can be made from the others, so there isn't one answer: every point on the line works.")
            steps.append(Step("Compare the equations", line.0 + "."))
            var solution = Solution(problem: problem, question: labelled.first!, task: "Solve the simultaneous equations",
                                    answers: [], steps: steps, note: line.0 + ". " + line.1)
            solution.answerSets = []
            return solution
        }
        // Not linear: rearrange one for a letter and substitute.
        for (index, equation) in equations.enumerated() {
            for variable in unknowns {
                guard let form = PolynomialForm(Simplify.run(equation.left - equation.right), in: variable), form.degree == 1,
                      let coefficient = Optional(form.coefficient(1)), coefficient.symbols.isEmpty else { continue }
                let expression = Simplify.expand(Simplify.run(-form.coefficient(0) / coefficient))
                steps.append(Step("Rearrange (\(index + 1)) for \(variable)", "", [MathLine(.symbol(variable), expression)]))
                let others = equations.enumerated().filter { $0.offset != index }.map { $0.element }
                let substituted = others.map { Equation(left: Simplify.run($0.left.substituting(variable, with: expression)),
                                                        right: Simplify.run($0.right.substituting(variable, with: expression))) }
                steps.append(Step("Substitute into the other equation", "", substituted.map { MathLine($0.left, $0.right) }))
                let remainingUnknowns = unknowns.filter { $0 != variable }
                guard substituted.count == 1, let first = remainingUnknowns.first,
                      let inner = single(substituted[0], first, problem) else { continue }
                steps += inner.steps.filter { $0.title != "Check" }
                var sets: [[MathLine]] = []
                for answer in inner.answers {
                    guard let value = answer.parts.last else { continue }
                    let back = Simplify.run(expression.substituting(first, with: value))
                    sets.append([MathLine(.symbol(first), value, relation: answer.relation), MathLine(.symbol(variable), back, relation: answer.relation)]
                        .sorted { order(Format.text($0.parts[0])) < order(Format.text($1.parts[0])) })
                }
                // (More letters than equations: no values came of it because one has no value given, not because there are none.)
                if sets.isEmpty, unknowns.count > equations.count { return nil }
                if !sets.isEmpty {
                    steps.append(Step("Substitute back", "Find \(variable) for each value of \(first).", sets.flatMap { $0 }))
                }
                var solution = Solution(problem: problem, question: labelled.first!, task: "Solve the simultaneous equations",
                                        answers: sets.flatMap { $0 }, steps: steps,
                                        note: sets.isEmpty ? "There are no real solutions." : nil)
                solution.answerSets = sets
                return solution
            }
        }
        return nil
    }

    private static func order(_ name: String) -> Int {
        ["x": 0, "y": 1, "z": 2][name] ?? 3 + Int(name.unicodeScalars.first?.value ?? 0)
    }

    /// The equations as rows of numbers, the coefficients then the right-hand side, if every one
    /// is linear.
    private static func linearRows(_ equations: [Equation], _ unknowns: [String]) -> [[Rational]]? {
        var matrix: [[Rational]] = []
        for equation in equations {
            let f = Simplify.expand(equation.left - equation.right)
            var row: [Rational] = []
            var rest = f
            for variable in unknowns {
                guard let form = PolynomialForm(rest, in: variable), form.degree <= 1 else { return nil }
                guard case .number(.exact(let c)) = Simplify.run(form.coefficient(1)) else {
                    if form.coefficient(1).isZero { row.append(Rational(0)); rest = form.coefficient(0); continue }
                    return nil
                }
                row.append(c)
                rest = form.coefficient(0)
            }
            guard case .number(.exact(let constant)) = Simplify.run(rest) else { return nil }
            row.append(constant.negated)
            matrix.append(row)
        }
        return matrix
    }

    /// How many of the rows are independent.
    private static func rank(_ rows: [[Rational]]) -> Int {
        var m = rows
        var rank = 0
        let columns = m.first?.count ?? 0
        for column in 0..<columns {
            guard let pivot = (rank..<m.count).first(where: { !m[$0][column].isZero }) else { continue }
            m.swapAt(rank, pivot)
            for row in 0..<m.count where row != rank && !m[row][column].isZero {
                guard let factor = m[row][column] / m[rank][column] else { continue }
                m[row] = zip(m[row], m[rank]).map { a, b in (b * factor).flatMap { a - $0 } ?? a }
            }
            rank += 1
            if rank == m.count { break }
        }
        return rank
    }

    /// Elimination, with exact fractions. Two unknowns are shown the way it's taught.
    private static func linearSystem(_ equations: [Equation], _ unknowns: [String]) -> ([Expr], [Step])? {
        let n = unknowns.count
        guard equations.count == n else { return nil }
        var matrix: [[Rational]] = []
        for equation in equations {
            let f = Simplify.expand(equation.left - equation.right)
            var row: [Rational] = []
            var rest = f
            for variable in unknowns {
                guard let form = PolynomialForm(rest, in: variable), form.degree <= 1 else { return nil }
                guard case .number(.exact(let c)) = Simplify.run(form.coefficient(1)) else {
                    if form.coefficient(1).isZero { row.append(Rational(0)); rest = form.coefficient(0); continue }
                    return nil
                }
                row.append(c)
                rest = form.coefficient(0)
            }
            guard case .number(.exact(let constant)) = Simplify.run(rest) else { return nil }
            row.append(constant.negated)
            matrix.append(row)
        }
        var steps: [Step] = []
        func line(_ row: [Rational]) -> MathLine {
            let left = Simplify.add(zip(row, unknowns).map { Simplify.multiply([.number(.exact($0)), .symbol($1)]) })
            return MathLine(left, .number(.exact(row[n])))
        }
        if n == 2 {
            let sameForm = matrix.map(line)
            if zip(sameForm, equations).contains(where: { $0.text != MathLine($1.left, $1.right).text }) {
                steps.append(Step("Write them in the same form", "", sameForm))
            }
            // Eliminate the letter whose coefficients are easiest to match.
            let target = abs(matrix[0][1].double) == abs(matrix[1][1].double) && abs(matrix[0][0].double) != abs(matrix[1][0].double) ? 1 : 0
            let keep = 1 - target
            let (p, q) = (matrix[0][target], matrix[1][target])
            guard !p.isZero || !q.isZero else { return nil }
            var top = matrix[0], bottom = matrix[1]
            if !p.isZero && !q.isZero && abs(p.double) != abs(q.double) {
                top = top.compactMap { $0 * q }
                bottom = bottom.compactMap { $0 * p }
                steps.append(Step("Match the \(unknowns[target]) coefficients",
                                  "Multiply (1) by \(Format.number(.exact(q))) and (2) by \(Format.number(.exact(p))).",
                                  [line(top), line(bottom)]).hinted(nil, "Multiply each equation by a number, so that they both have the same number of \(unknowns[target])."))
            }
            let combined: [Rational]
            if p.isZero || q.isZero {
                // One of them has no such letter in it already: there's nothing to eliminate.
                combined = p.isZero ? top : bottom
                guard !combined[keep].isZero else { return nil }
                steps.append(Step("Start with (\(p.isZero ? 1 : 2))", "It has no \(unknowns[target]) in it.", [line(combined)]))
            } else {
                let same = top[target] == bottom[target]
                combined = zip(top, bottom).compactMap { same ? $0 - $1 : $0 + $1 }
                guard combined.count == 3, !combined[keep].isZero else { return nil }
                steps.append(Step((same ? "Subtract" : "Add") + " the equations", "This eliminates \(unknowns[target]).", [line(combined)]))
            }
            guard let keepValue = combined[2] / combined[keep] else { return nil }
            steps.append(Step("Solve for \(unknowns[keep])", combined[keep] == Rational(1) ? "" : "Divide both sides by \(Format.number(.exact(combined[keep]))).", [MathLine(.symbol(unknowns[keep]), .number(.exact(keepValue)))]))
            // Back into (1), or (2) if (1) has no target term.
            let source = matrix[0][target].isZero ? matrix[1] : matrix[0]
            guard let product = source[keep] * keepValue, let remainder = source[2] - product,
                  let targetValue = remainder / source[target] else { return nil }
            let substituted = Simplify.add([Simplify.multiply([.number(.exact(source[target])), .symbol(unknowns[target])]),
                                            .multiply([.number(.exact(source[keep])), .number(.exact(keepValue))])])
            steps.append(Step("Substitute \(unknowns[keep]) = \(Format.number(.exact(keepValue))) into (\(source == matrix[0] ? 1 : 2))", "That leaves \(unknowns[target]) to find.",
                              [MathLine(substituted, .number(.exact(source[2]))),
                               MathLine(.symbol(unknowns[target]), .number(.exact(targetValue)))]))
            var values = [Expr](repeating: .zero, count: 2)
            values[target] = .number(.exact(targetValue))
            values[keep] = .number(.exact(keepValue))
            return (values, steps)
        }
        // Gaussian elimination for three or more.
        var m = matrix
        for column in 0..<n {
            guard let pivot = (column..<n).first(where: { !m[$0][column].isZero }) else { return nil }
            m.swapAt(column, pivot)
            for row in 0..<n where row != column && !m[row][column].isZero {
                guard let factor = m[row][column] / m[column][column] else { return nil }
                m[row] = zip(m[row], m[column]).compactMap { a, b in (b * factor).flatMap { a - $0 } }
                guard m[row].count == n + 1 else { return nil }
            }
            steps.append(Step("Eliminate \(unknowns[column]) from the other equations", "", m.map(line)))
        }
        let values = (0..<n).compactMap { m[$0][n] / m[$0][$0] }.map { Expr.number(.exact($0)) }
        guard values.count == n else { return nil }
        return (values, steps)
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
