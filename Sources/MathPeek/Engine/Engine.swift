import Foundation

/// Works problems out exactly, with the working a teacher would show.
enum Engine {
    static func solve(_ problem: Problem, angles: AngleUnit) -> Solution? {
        let worked: Solution? = MathSettings.$angles.withValue(problem.angles ?? angles) {
            switch problem.kind {
            case .evaluate(let expr): evaluate(expr, problem)
            case .simplify(let expr): simplify(expr, problem)
            case .expand(let expr): expand(expr, problem)
            case .factorise(let expr): factorise(expr, problem)
            case .substitute(let expr, let values): substitute(expr, values, problem)
            case .remainder(let expr, let modulus): Modular.remainder(expr, modulus: modulus, problem)
            case .sequence(let terms): Sequences.nthTerm(terms, problem).map(SequenceWords.inDecimals)
            case .diagram(let diagram, let find): diagram.solutions.first { $0.problem.text == find }
            case .worded(let question, let answers):
                Solution(problem: problem, question: MathLine(.symbol(question)), task: "Work out", answers: answers, approximation: problem.approximation, steps: [], note: problem.note)
            case .solve(let equations, let unknowns): Solver.solve(equations, unknowns: unknowns, problem)
            case .differentiate(let expr, let variable, let order):
                MathSettings.$angles.withValue(.radians) { Calculus.differentiate(expr, variable, order: order, problem) }
            case .integrate(let expr, let variable, let from, let to):
                MathSettings.$angles.withValue(.radians) { Calculus.integrate(expr, variable, from: from, to: to, problem) }
            }
        }
        guard var solution = worked else { return nil }
        // 10 sin 63° ÷ sin 52° is wanted as a number: there's no neater way to write it.
        switch problem.kind {
        case .evaluate, .solve, .substitute:
            let written = solution.answers
            for index in written.indices {
                guard let last = written[index].parts.last, last.symbols.isEmpty, last.containsTrig,
                      let value = MathSettings.$angles.withValue(problem.angles ?? angles, operation: { last.evaluate() }), value.isFinite else { continue }
                solution.answers[index].parts[written[index].parts.count - 1] = .number(.real(value))
            }
            if solution.answers != written, solution.answers.allSatisfy({ $0.parts.last?.number != nil }) { solution.approximation = nil }
        default:
            break
        }
        if problem.isTogether { solution.answerSets = [solution.answers] }
        if let unit = problem.unit { solution = Quantities.dressed(solution, unit) }
        if let aside = problem.aside {
            solution.approximation = aside.approximation
            solution.note = aside.note
            solution.plot = aside.plot
            if aside.belongTogether, solution.answers.count > 1 { solution.answerSets = [solution.answers] }
        }
        // sin⁻¹(0.5) is an angle: 30°.
        if case .evaluate(let sum) = problem.kind, TrigValues.isAngle(sum), (problem.angles ?? angles) == .degrees,
           solution.answers.count == 1, solution.answers[0].suffix == nil {
            if solution.answers[0].parts.last?.number != nil { solution.answers[0].suffix = "°" }
            else if let approximation = solution.approximation { solution.approximation = approximation + "°" }
        }
        // arccos(−1/2), arctan 1 + arctan √3: angles worth knowing. And cosec 74°, which few calculators have a key for.
        if case .evaluate(let sum) = problem.kind, !solution.answers.isEmpty, let first = MathSettings.$angles.withValue(problem.angles ?? angles, operation: { TrigValues.inverses(sum) }) {
            let isAlone: Bool = if case .function = sum { true } else { false }
            solution.steps = first + (isAlone ? solution.steps.filter { $0.title.hasPrefix("Round") } : solution.steps)
        }
        if !problem.lead.isEmpty { solution.steps = problem.lead + solution.steps }
        if problem.wantsTermNumber {
            // A term's number counts from 1: other solutions of the equation aren't terms.
            let terms = solution.answers.filter { ($0.parts.last?.number?.rational).map { $0.isInteger && $0.numerator > 0 } ?? false }
            solution.answers = terms
            solution.note = terms.isEmpty ? "It isn't a term of the sequence: n would have to be a positive whole number." : nil
        }
        // (Calculus is in radians whatever the setting.)
        let isCalculus = switch problem.kind { case .differentiate, .integrate: true; default: false }
        return isCalculus || (problem.angles ?? angles) == .radians ? solution.withoutDegreeSigns() : solution
    }

    // MARK: Arithmetic

    static func evaluate(_ expr: Expr, _ problem: Problem) -> Solution? {
        if SumLines.hasNoughtToNought(expr) {
            return Solution(problem: problem, question: MathLine(expr), task: "Work out", answers: [], approximation: nil, steps: [], note: "0 to the power 0 has no agreed value.")
        }
        // Sines, cosines and tangents that come out exactly.
        if expr.containsTrig, let exact = TrigValues.solution(expr, problem) { return exact }
        // Fractions are added over a common denominator, and divided by multiplying by one turned upside down.
        if !problem.usesDecimals, let fractions = FractionSums.worked(expr, problem.text) ?? fractionSteps(expr) {
            let (answer, approximation) = presentNumber(fractions.result, decimals: false)
            return Solution(problem: problem, question: MathLine(expr), task: "Work out", answers: [MathLine(answer)],
                            approximation: approximation, steps: fractions.steps, note: fractions.result.evaluate().flatMap { checked(problem, $0, answer) })
        }
        // Square roots multiplied, divided, in brackets or under a fraction: kept exact, with
        // the roots combined and nothing irrational left on the bottom.
        if !problem.usesDecimals, let worked = Surds.worked(expr) {
            let (answer, approximation) = presentNumber(worked.answer, decimals: false)
            var note: String?
            if let actual = worked.answer.evaluate() { note = checked(problem, actual, answer) }
            return Solution(problem: problem, question: MathLine(expr), task: "Work out", answers: [MathLine(answer)], approximation: approximation,
                            steps: worked.isPlainSum ? (surdSteps(expr) ?? []) : worked.steps, note: note)
        }
        // Roots that aren't whole, and powers that are fractions or negative: how each is
        // done by hand, where order of operations alone would only state the answer.
        if !problem.usesDecimals, let working = surdSteps(expr) ?? powerSteps(expr, isRoot: problem.text.contains(where: { "√∛".contains($0) }) || problem.text.lowercased().contains("root"), isNamed: problem.lead.contains { $0.title.hasPrefix("Find the number that ") || $0.title.hasPrefix("Find the number whose ") }) {
            let (answer, approximation) = presentNumber(Simplify.run(expr), decimals: false)
            return Solution(problem: problem, question: MathLine(expr), task: "Work out", answers: [MathLine(answer)], approximation: approximation, steps: working,
                            note: answer.evaluate().flatMap { checked(problem, $0, answer) })
        }
        if let whole = SumLines.writtenOut(expr) {
            return Solution(problem: problem, question: MathLine(expr), task: "Write it out", answers: [MathLine(.symbol(whole.digits))], approximation: nil,
                            steps: [Step("Move the point \(whole.places) places", "Multiplying by 10 to the power \(whole.places) moves the point \(whole.places) places to the right. Fill the empty places with noughts.")])
        }
        let (sums, value) = orderOfOperations(expr, decimals: problem.usesDecimals), undone = ExactSteps.logsUndone(expr)
        let steps = undone.isEmpty ? sums.count > 1 ? sums : [] : undone
        guard let value else {
            return Solution(problem: problem, question: MathLine(expr), task: "Work out", answers: [],
                            steps: sums, note: undefinedReason(expr))
        }
        let (answer, approximation) = presentNumber(value, decimals: problem.usesDecimals)
        var note: String?
        if let actual = value.evaluate() { note = checked(problem, actual, answer) }
        // c² or cos X worked out: c or X too.
        if let undo = problem.undo, let actual = value.evaluate(), actual.isFinite {
            let radians = problem.angles == .radians
            func angle(_ inverse: Double) -> String {
                radians ? Format.decimal(inverse) : Format.decimal(inverse * 180 / .pi) + "°"
            }
            switch undo.function {
            case "sin" where abs(actual) <= 1: note = "So \(undo.name) = sin⁻¹(\(Format.text(answer))) = \(angle(asin(actual)))"
            case "cos" where abs(actual) <= 1: note = "So \(undo.name) = cos⁻¹(\(Format.text(answer))) = \(angle(acos(actual)))"
            case "tan": note = "So \(undo.name) = tan⁻¹(\(Format.text(answer))) = \(angle(atan(actual)))"
            case nil where undo.power == 3: note = "So \(undo.name) = \(Format.decimal(cbrt(actual)))"
            case nil where undo.power == 2 && actual > 0: note = "So \(undo.name) = ±\(Format.decimal(actual.squareRoot()))"
            default: break
            }
        }
        return Solution(problem: problem, question: MathLine(expr), task: "Work out", answers: [MathLine(answer)],
                        approximation: approximation, steps: steps, note: note)
    }

    /// What to say about an answer that's already written after the sum: right, right as far as it was rounded, or wrong.
    private static func checked(_ problem: Problem, _ actual: Double, _ answer: Expr) -> String? {
        guard let written = problem.writtenAnswer, let expected = written.evaluate() else { return nil }
        var text = problem.writtenText ?? Format.text(written)
        // (4 2/3 is said as it was written, not as the 4 + 2/3 it stands for.)
        if text.range(of: #"^[−]?\d+ \+ \d+/\d+$"#, options: .regularExpression) != nil, !problem.text.replacingOccurrences(of: " ", with: "").contains(text.replacingOccurrences(of: " ", with: "")) { text = text.replacingOccurrences(of: " + ", with: " ") }
        if abs(expected - actual) < 1e-9 * max(abs(actual), actual == 0 ? 1 : 0) { return "It says = \(text): that's right." }
        // "56/70 × 100 = 80%": the hundredths are already in the sum.
        if text.hasSuffix("%"), abs(expected * 100 - actual) < 1e-9 * max(1, abs(actual)) { return "It says = \(text): that's right." }
        if let places = rounding(of: actual, to: text) { return "It says = \(text): that's right to \(places)." }
        // "2/5 = 45%": what's put right is a percentage too.
        if text.hasSuffix("%"), problem.unit == nil, expected != 0, actual / expected > 0.1, actual / expected < 10 { return "It says = \(text), but the answer is \(Format.decimal(actual * 100))%." }
        return "It says = \(text), but the answer is \(withUnit(answer, actual, problem.unit))."
    }

    /// The answer as the note about it says it: £12.55, 36 W, 65%.
    private static func withUnit(_ answer: Expr, _ actual: Double, _ unit: Quantities.Unit?) -> String {
        switch unit {
        case .money(let sign)?: (actual < 0 ? "−" : "") + sign + (abs(actual - actual.rounded()) < 1e-9 && abs(actual) < 1e15 ? String(Int(abs(actual).rounded())) : String(format: "%.2f", abs(actual)))
        case .measure(let name)?: MathLine(answer, suffix: name).text
        case nil: Format.text(answer)
        }
    }

    /// How a number was rounded to what's written, "1 decimal place" or "3 significant figures", if that's all that's different.
    private static func rounding(of actual: Double, to text: String) -> String? {
        let plain = text.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: ",", with: "")
        guard let digits = plain.range(of: #"^-?\d+(?:\.\d+)?"#, options: .regularExpression), let written = Double(plain[digits]), written != 0 else { return nil }
        let rest = plain[digits.upperBound...].trimmingCharacters(in: .whitespaces)
        // The number rounded is the front of one in standard form.
        var size = actual
        if rest.hasPrefix("×") || rest.hasPrefix("*") || rest.hasPrefix("x") {
            guard let whole = Parser.expression(plain)?.evaluate() ?? Parser.expression(plain.replacingOccurrences(of: #"\s*[A-Za-zΩ°%][^×]*$"#, with: "", options: .regularExpression))?.evaluate(), whole != 0 else { return nil }
            size = actual / (whole / written)
        } else if rest.contains("%"), abs(actual) < 1 { size = actual * 100 }
        let places = plain[digits].split(separator: ".").dropFirst().first?.count ?? 0
        let scale = pow(10, Double(places))
        guard abs(size * scale - (size * scale).rounded()) > 1e-9 else { return nil }
        // (Half way may have been rounded either way by a calculator that holds 2.675 as 2.67499….)
        if abs(size - written) <= 0.5 / scale * (1 + 1e-9), places > 0 || abs(written) >= 10 { return places == 0 ? "the nearest whole number" : "\(places) decimal place\(places == 1 ? "" : "s")" }
        // 1230 for 1234.6: three figures or more kept, and noughts after them.
        let kept = plain[digits].filter(\.isNumber).replacingOccurrences(of: #"^0+|0+$"#, with: "", options: .regularExpression).count
        guard places == 0, kept >= 3 || (kept == 2 && abs(written) >= 1000) else { return nil }
        let unit = pow(10, floor(log10(abs(written))) - Double(kept) + 1)
        return abs(size - written) <= 0.5 * unit * (1 + 1e-9) ? "\(kept) significant figures" : nil
    }

    /// The largest whole number whose square divides `value`, and what's left.
    private static func squareFactor(of value: Int) -> (outside: Int, inside: Int) {
        var outside = 1, inside = value
        var factor = 2
        while factor * factor <= inside {
            while inside % (factor * factor) == 0 {
                inside /= factor * factor
                outside *= factor
            }
            factor += 1
        }
        return (outside, inside)
    }

    private static func swapping(_ expr: Expr, _ old: Expr, for new: Expr) -> Expr {
        if expr == old { return new }
        switch expr {
        case .add(let parts): return .add(parts.map { swapping($0, old, for: new) })
        case .multiply(let parts): return .multiply(parts.map { swapping($0, old, for: new) })
        case .power(let base, let exponent): return .power(swapping(base, old, for: new), swapping(exponent, old, for: new))
        case .function(let function, let argument): return .function(function, swapping(argument, old, for: new))
        default: return expr
        }
    }

    /// Square roots added, taken away or multiplied by whole numbers: √44 + √99 + √275. Each
    /// root has its square factor taken out, then roots of the same number are collected.
    private static func surdSteps(_ expr: Expr) -> [Step]? {
        var roots: [Int] = []
        var isPlain = true
        func look(_ expr: Expr) {
            switch expr {
            case .number(let value): if value.rational == nil { isPlain = false }
            case .power(.number(let under), let exponent) where exponent == .half:
                if let whole = under.integer, whole > 1 { if !roots.contains(whole) { roots.append(whole) } } else { isPlain = false }
            case .add(let parts), .multiply(let parts): parts.forEach(look)
            default: isPlain = false
            }
        }
        look(expr)
        guard isPlain, !roots.isEmpty else { return nil }
        // (√16 + 2 is 4 + 2: with every root whole there's nothing to take out of one.)
        if roots.allSatisfy({ squareFactor(of: $0).inside == 1 }) { return nil }
        var lines: [MathLine] = []
        var rewritten = expr
        for under in roots {
            let (outside, inside) = squareFactor(of: under)
            guard outside > 1 else { continue }
            let root = Expr.power(.integer(under), .half)
            let simple: Expr = inside == 1 ? .integer(outside) : .multiply([.integer(outside), .power(.integer(inside), .half)])
            if inside == 1 {
                lines.append(MathLine(root, simple))
            } else {
                lines.append(MathLine(parts: [root, .power(.multiply([.integer(outside * outside), .integer(inside)]), .half), simple]))
            }
            rewritten = swapping(rewritten, root, for: simple)
        }
        let value = Simplify.run(expr)
        guard !lines.isEmpty || roots.count > 1 else { return nil }
        var steps: [Step] = []
        if !lines.isEmpty {
            steps.append(Step(lines.count == 1 ? "Take the square number out of √\(roots.first { squareFactor(of: $0).outside > 1 } ?? 0)" : "Take the square number out of each root",
                              "Write what's under the root as a square number times what's left: the root of the square number is whole.", lines))
        }
        // (2√5 − 6 and −6 + 2√5 are the same terms: there's nothing to collect.)
        func terms(_ sum: Expr) -> Set<String> { if case .add(let parts) = sum { Set(parts.map(Format.text)) } else { [Format.text(sum)] } }
        if terms(rewritten) != terms(value) {
            if case .add = expr {
                steps.append(Step("Collect the roots that are the same", "Roots of the same number add up like letters do: 2√11 + 3√11 is 5√11.", [MathLine(rewritten, value)])
                    .hinted(nil, "Roots of the same number add up like letters do: add or take away the numbers in front, and leave the root as it is."))
            } else {
                // 5√8 is 5 × 2√2.
                steps.append(Step("Multiply by the number in front", "Multiply the whole numbers together. The root stays as it is.", [MathLine(rewritten, value)]))
            }
        }
        return steps.isEmpty ? nil : steps
    }

    /// A number to a negative power or a fraction power: 27^(2/3), (9/16)^(−3/2).
    private static func powerSteps(_ expr: Expr, isRoot: Bool = false, isNamed: Bool = false) -> [Step]? {
        // (√(3² + 4²) is a sum to work out first, in the usual order.)
        if isRoot, case .power(let inside, _) = expr {
            func hasSum(_ part: Expr) -> Bool {
                switch part {
                case .add: true
                case .multiply(let parts): parts.contains(where: hasSum) || parts.filter { $0.number != nil }.count > 1
                case .power(let base, let index): index != .minusOne || hasSum(base)
                default: false
                }
            }
            if hasSum(inside) { return nil }
        }
        guard case .power(let base, let exponent) = expr, let under = Simplify.run(base).number?.rational, under.numerator > 0,
              let index = exponent.number?.rational ?? Simplify.run(exponent).number?.rational, !index.isInteger || index.numerator < 0,
              under != Rational(1) else { return nil }
        var steps: [Step] = []
        // (√(98/2), and (2 1/4)^(1/2).)
        if Format.text(base) != Format.text(.number(.exact(under))) {
            steps.append(Step(isRoot ? "Work out what's under the root first" : "Work out what's in the bracket first", under.isInteger ? "The \(isRoot ? "root" : "power") is of all of it." : "Get it as one fraction, in its lowest terms. For a mixed number, multiply the whole number by the bottom and add the top.", [MathLine(base, .number(.exact(under)))]))
        }
        var current = under, power = index
        func number(_ value: Rational) -> Expr { .number(.exact(value)) }
        /// A power as it's written, minus sign and all (the usual way of writing 8⁻¹ is 1/8, which is the answer).
        func written(_ base: Rational, _ index: Rational) -> Expr {
            let minus = index.numerator < 0
            if index.isInteger { return .power(number(base), .symbol((minus ? "−" : "") + "\(abs(index.numerator))")) }
            // (A fraction as one, which is written in brackets: 27^(−1/3) isn't 27⁻¹ ÷ 3.)
            return .power(number(base), minus ? .multiply([.symbol("−\(abs(index.numerator))"), .power(.integer(index.denominator), .minusOne)]) : number(index))
        }
        if power.numerator < 0, let flipped = Rational(1) / current {
            let positive = power.negated
            steps.append(Step("A negative power turns the number upside down", "A number to a negative power is 1 over it to the positive power.",
                              [MathLine(written(current, power), positive == Rational(1) ? number(flipped) : written(flipped, positive))])
                .hinted(current.isInteger ? "Deal with the minus in the power first" : "Turn the fraction upside down first",
                        current.isInteger ? "A number to a negative power is 1 over it to the same power without the minus." : "That's what the minus in the power does. Then the power is positive."))
            current = flipped
            power = positive
        }
        if power.denominator > 1 {
            guard let top = Rational.exactRoot(current.numerator, power.denominator), let bottom = Rational.exactRoot(current.denominator, power.denominator),
                  let root = Rational.make(top, bottom) else { return steps.isEmpty ? nil : steps }
            let name = power.denominator == 2 ? "square root" : (power.denominator == 3 ? "cube root" : "\(power.denominator)th root")
            // (The question said which root it is, and nothing's left after it.)
            if isNamed, steps.isEmpty, power.numerator == 1 { return [] }
            let made = power.denominator == 2 ? "The number that makes it when multiplied by itself." : "The number that makes it when \(power.denominator) of them are multiplied together."
            let both = current.isInteger ? "" : " Do the top and the bottom separately."
            steps.append(Step(isRoot ? "Take the \(name)" : "The bottom of the power is a root", isRoot ? made + both : "Take the \(name) first.",
                              [MathLine(.power(number(current), .fraction(1, power.denominator)), number(root))])
                .hinted(isRoot ? nil : power.numerator == 1 ? "Take the \(name)" : "Take the \(name) first", isRoot ? nil : "The bottom of the power says which root to take." + both))
            current = root
            power = Rational(power.numerator)
        }
        if power != Rational(1), let value = current.power(power.numerator) {
            steps.append(Step("Then the power", index.isInteger ? "Multiply that many of them together." : "The top of the power says how many of them to multiply together.", [MathLine(.power(number(current), number(power)), number(value))]))
        }
        if let last = steps.last, last.title == "Then the power" {
            let times = power.numerator
            steps[steps.count - 1] = last.hinted(times == 2 ? "Now square it" : times == 3 ? "Now cube it" : "Now raise it to the power \(times)",
                (times == 2 ? "Multiply it by itself." : times == 3 ? "Multiply three of them together." : "Multiply \(times) of them together.") + (current.isInteger ? "" : " Do the top and the bottom separately."))
        }
        return steps.isEmpty ? nil : steps
    }

    /// Why a sum has no answer.
    static func undefinedReason(_ expr: Expr) -> String {
        if case .multiply(let factors) = expr, factors.contains(where: {
            if case .power(let base, let e) = $0, e.number?.isNegative == true, Simplify.run(base).isZero { return true }
            return false
        }) { return "Can't divide by zero." }
        return "This has no real answer."
    }

    /// An exact answer, or a decimal if the question used decimals; and a decimal
    /// approximation of an exact fraction or surd.
    static func presentNumber(_ value: Expr, decimals: Bool) -> (Expr, String?) {
        guard let double = value.evaluate() else { return (value, nil) }
        if case .number(.exact(let rational)) = value {
            if rational.isInteger { return (value, nil) }
            if decimals { return (.number(.real(double)), nil) }
            return (value, "≈ " + Format.decimal(double))
        }
        if case .number = value { return (value, nil) }
        if decimals { return (.number(.real(double)), nil) }
        // A surd or π: keep it exact, with its value.
        return (value, "≈ " + Format.decimal(double))
    }

    /// Works a sum out the way it's taught: the innermost operations first, a line per round.
    static func orderOfOperations(_ expr: Expr, decimals: Bool = false) -> ([Step], Expr?) {
        var current = expr
        var steps: [Step] = []
        let underRoot = "Work out what's under the root"
        for _ in 0..<12 {
            if isValue(current) { break }
            guard let (next, title, explanation) = reduceOnce(current, decimals: decimals) else { return (steps, nil) }
            if next == current { break }
            // A round that only rewrites (1 ÷ 3 as 1/3) isn't worth a line.
            if Format.text(next) != Format.text(current) {
                if title == underRoot, steps.last?.title == underRoot {
                    // (Still under it: √(3² + 4²) is squared, then added.)
                    steps[steps.count - 1].lines.append(MathLine(next))
                } else if title == "Powers and roots", steps.last?.title == underRoot {
                    // The root, which is what all that was for.
                    let isCube = Format.text(current).contains("∛"), isExact = Simplify.run(next).number?.rational?.isInteger ?? false
                    steps.append(Step(isCube ? "Find the cube root" : "Find the square root", decimals && !isExact ? "Use the \(isCube ? "∛" : "√") key on your calculator, and keep all the digits for now." : isCube ? "The number that makes it when three of them are multiplied together." : "The number that makes it when multiplied by itself.", [MathLine(next)]))
                } else {
                    steps.append(Step(title, explanation, [MathLine(next)]))
                }
            }
            current = next
        }
        let value = Simplify.run(current)
        return (steps, value.evaluate() != nil ? value : nil)
    }

    /// A number as written: 3, −3, 1/2.
    private static func isValue(_ expr: Expr) -> Bool {
        switch expr {
        case .number: true
        case .multiply(let factors): factors.count == 2 && factors[0] == .minusOne && factors[1].number != nil
        default: false
        }
    }

    /// Works out every operation whose parts are already numbers, in one round. Nil if
    /// something can't be worked out (dividing by zero).
    private static func reduceOnce(_ expr: Expr, decimals: Bool) -> (Expr, String, String)? {
        var kinds = Set<String>()
        var failed = false
        func reduce(_ e: Expr, insideBrackets: Bool, underRoot: Bool = false) -> Expr {
            if isValue(e) { return e }
            let children: [Expr]
            switch e {
            case .add(let parts), .multiply(let parts): children = parts
            case .power(let b, let x): children = [b, x]
            case .function(_, let a): children = [a]
            default: return e
            }
            // Division by a number is part of its multiplication.
            let ready = children.allSatisfy { child in
                if isValue(child) { return true }
                if case .power(let b, let x) = child, isValue(b), x == .minusOne { return true }
                return false
            }
            // (Nor is 10 × 9 × 8 done two numbers at a time.)
            func isProduct(_ part: Expr) -> Bool { if case .multiply(let inner) = part { inner.allSatisfy { isValue($0) || isProduct($0) } } else { false } }
            if ready || isProduct(e) {
                let value = Simplify.run(e)
                guard value.number != nil || value.evaluate() != nil else { failed = true; return e }
                switch e {
                case .add: kinds.insert(underRoot ? "under" : insideBrackets ? "brackets" : "add")
                case .multiply: kinds.insert(underRoot ? "under" : insideBrackets ? "brackets" : "multiply")
                case .power: kinds.insert("power")
                default: kinds.insert("function")
                }
                guard let v = value.evaluate() else { return value }
                if decimals, case .number(.exact(let r)) = value, !r.isInteger { return .number(.real(v)) }
                // Surds and logs stay exact unless the question used decimals.
                return value.number != nil || !decimals ? value : .number(.real(v))
            }
            let isProduct: Bool = if case .multiply = e { true } else if case .power = e { true } else if case .function = e { true } else { false }
            switch e {
            case .add(let parts): return .add(parts.map { reduce($0, insideBrackets: insideBrackets, underRoot: underRoot) })
            // (A product in a product, 2 × 3 ÷ 4 × 5, has no brackets round it.)
            case .multiply(let parts): return .multiply(parts.map { part in
                if case .power(let b, let x) = part, isValue(b), x == .minusOne { return part }
                if case .multiply = part { return reduce(part, insideBrackets: insideBrackets, underRoot: underRoot) }
                return reduce(part, insideBrackets: isProduct)
            })
            case .power(let b, let x): return .power(reduce(b, insideBrackets: true, underRoot: x == .half || x == .fraction(1, 3)), reduce(x, insideBrackets: true))
            case .function(let f, let a): return .function(f, reduce(a, insideBrackets: true))
            default: return e
            }
        }
        let next = reduce(expr, insideBrackets: false)
        guard !failed else { return nil }
        guard next != expr else { return (expr, "", "") }
        let (title, explanation): (String, String) =
            if kinds.contains("under"), !kinds.contains("brackets") { ("Work out what's under the root", "The root is of all of it, so that comes first.") }
            else if kinds.contains("brackets") { ("Brackets first", "Work out what's inside the brackets.") }
            else if kinds.contains("power") || kinds.contains("function") { ("Powers and roots", "These come before ×, ÷, + and −.") }
            else if kinds.contains("multiply") { ("Multiply and divide", "× and ÷ come before + and −.") }
            else { ("Add and subtract", "Left to right.") }
        return (next, title, explanation)
    }

    // MARK: Algebra

    static func simplify(_ expr: Expr, _ problem: Problem) -> Solution? {
        var steps: [Step] = []
        let simplified = Simplify.run(expr)
        let result: Expr
        if let (answer, working) = AlgebraForms.fraction(expr) {
            steps = working
            result = answer
        } else if let fractionSteps = fractionSteps(expr) {
            steps = fractionSteps.steps
            result = fractionSteps.result
        } else if hasSymbolicDenominator(simplified) {
            let together = Simplify.together(expr), laws = AlgebraForms.laws(expr, together, problem.text)
            steps = laws
            if laws.isEmpty {
            steps.append(Step("Use a common denominator", "Write everything as one fraction, then multiply out the top.",
                              [MathLine(together)]))
            }
            result = together
        } else {
            let expanded = Simplify.expand(expr)
            if containsBrackets(expr), Format.text(expanded).count < 3 * max(Format.text(simplified).count, 12) {
                let way = bracketWay(expr)
                steps.append(Step("Expand the brackets", way.how, [MathLine(expandedUncollected(expr))]).hinted(way.title, way.how))
                if expanded != expandedUncollected(expr) {
                    steps.append(Step("Collect like terms", collecting(expandedUncollected(expr)), [MathLine(expanded)]))
                }
                result = expanded
            } else {
                steps = AlgebraForms.laws(expr, simplified, problem.text)
                if steps.isEmpty, simplified != expr, termCount(expr) > termCount(simplified) {
                    steps.append(Step("Collect like terms", collecting(expr), [MathLine(simplified)]))
                }
                result = simplified
            }
        }
        if steps.isEmpty { steps = ExactSteps.logsUndone(expr) }
        let decimals = result.symbols.isEmpty ? presentNumber(result, decimals: problem.usesDecimals).1 : nil
        return Solution(problem: problem, question: MathLine(expr), task: "Simplify", answers: [MathLine(result)],
                        approximation: decimals, steps: steps, plot: plot(of: [("y", result)]))
    }

    /// Adding fractions with number denominators, the way it's taught: h/6 + 2h/9 over 18.
    private static func fractionSteps(_ expr: Expr) -> (steps: [Step], result: Expr)? {
        guard case .add(let rawTerms) = expr else { return nil }
        let terms = rawTerms.map(Simplify.run)
        var parts: [(sign: Int, top: Expr, bottom: Int)] = []
        for term in terms {
            let (coefficient, rest) = Simplify.splitCoefficient(term)
            if case .number(let n) = term, let r = n.rational {
                parts.append((r.numerator < 0 ? -1 : 1, .integer(abs(r.numerator)), r.denominator))
                continue
            }
            guard let r = coefficient.rational else { return nil }
            let (restTop, restBottom) = Simplify.numeratorAndDenominator(rest)
            guard restBottom.isOne else { return nil }
            parts.append((r.numerator < 0 ? -1 : 1, Simplify.multiply([.integer(abs(r.numerator)), restTop]), r.denominator))
        }
        let denominators = Set(parts.map(\.bottom))
        guard parts.count >= 2, denominators.contains(where: { $0 > 1 }), denominators.count > 1 || parts.contains(where: { $0.bottom > 1 }) else { return nil }
        var common = 1
        for part in parts {
            guard let next = Rational.lcm(common, part.bottom) else { return nil }
            common = next
        }
        func fraction(_ top: Expr, _ bottom: Int) -> Expr { .multiply([top, .power(.integer(bottom), .minusOne)]) }
        func signed(_ sign: Int, _ e: Expr) -> Expr { sign < 0 ? .multiply([.minusOne, e]) : e }
        var steps = ExactSteps.powersFirst(rawTerms)
        let rewritten = parts.map { part -> (Expr, Expr) in
            let factor = common / part.bottom
            let newTop = Simplify.multiply([.integer(factor), part.top])
            return (fraction(part.top, part.bottom), fraction(newTop, common))
        }
        if denominators.count > 1 || denominators.first != common {
            let bottoms = denominators.filter { $0 > 1 }.sorted().map(String.init)
            let list = bottoms.count < 3 ? bottoms.joined(separator: " and ") : bottoms.dropLast().joined(separator: ", ") + " and " + bottoms[bottoms.count - 1]
            steps.append(Step("Find a common denominator", bottoms.count == 1 ? "Everything can go over \(common)." : "The lowest common multiple of \(list) is \(common).")
                .hinted(nil, bottoms.count == 1 ? "What isn't a fraction yet can go over \(common) too." : "Find the smallest number that \(list) \(bottoms.count == 2 ? "both" : "all") go into."))
            steps.append(Step("Rewrite each fraction over \(common)",
                              "Multiply the top and bottom of each by the same number.",
                              rewritten.filter { $0.0 != $0.1 }.map { MathLine($0.0, $0.1) }))
        }
        var newTops: [Expr] = []
        var newFractions: [Expr] = []
        for (part, pair) in zip(parts, rewritten) {
            let newFraction: Expr = pair.1
            if case .multiply(let f) = newFraction { newTops.append(signed(part.sign, f[0])) } else { newTops.append(part.top) }
            newFractions.append(signed(part.sign, newFraction))
        }
        let sum = Simplify.run(.add(newTops)), added = Simplify.expand(sum)
        let isTakenAway = parts.dropFirst().contains { $0.sign < 0 }
        let takesSum = zip(parts, newTops).dropFirst().contains { part, _ in if part.sign < 0, case .add = part.top { true } else { false } }
        steps.append(Step(isTakenAway ? parts.count == 2 ? "Subtract the numerators" : "Combine the numerators" : "Add the numerators",
                          "The denominator stays the same." + (takesSum ? " Keep what's after a minus in a bracket, because the minus changes every sign in it." : ""),
                          [MathLine(.add(newFractions), fraction(sum, common))]))
        if added != sum {
            steps.append(Step("Multiply out the top", takesSum ? "Watch the minus: it changes every sign in its bracket. Then collect like terms." : "Then collect like terms.", [MathLine(fraction(added, common))]))
        }
        // (A number that goes into every term of the top and into the bottom cancels: (2x + 4)/2 is x + 2.)
        if case .add(let terms) = added {
            let numbers = terms.map { term -> Int? in if case .number(let value) = term { value.integer } else { Simplify.splitCoefficient(term).0.integer } }
            let shared = numbers.reduce(common) { Rational.gcd($0, abs($1 ?? 1)) }
            if shared > 1 {
                let result = Simplify.run(fraction(Simplify.expand(.multiply([.fraction(1, shared), added])), common / shared))
                steps.append(Step("Simplify", "Divide the top and the bottom by \(shared).", [MathLine(result)]))
                return (steps, result)
            }
        }
        let result = Simplify.run(fraction(added, common))
        if result != Simplify.run(.multiply([added, .power(.integer(common), .minusOne)])) || hasCommonFactor(added, common) {
            steps.append(Step("Simplify", "Cancel any common factor of the top and bottom.", [MathLine(result)]))
        }
        return (steps, result)
    }

    private static func hasCommonFactor(_ top: Expr, _ bottom: Int) -> Bool {
        let (coefficient, _) = Simplify.splitCoefficient(top)
        guard let n = coefficient.integer else { return false }
        return Rational.gcd(abs(n), bottom) > 1
    }

    static func hasSymbolicDenominator(_ expr: Expr) -> Bool {
        switch expr {
        case .power(let base, let exponent): !base.symbols.isEmpty && (exponent.number?.isNegative ?? false)
        case .add(let parts), .multiply(let parts): parts.contains(where: hasSymbolicDenominator)
        default: false
        }
    }

    static func containsBrackets(_ expr: Expr) -> Bool {
        switch expr {
        case .multiply(let parts): parts.contains { if case .add = $0 { true } else { containsBrackets($0) } }
        case .power(let base, let exponent):
            if case .add = base, let n = exponent.number?.integer, n > 1 { true } else { false }
        case .add(let parts): parts.contains(where: containsBrackets)
        default: false
        }
    }

    private static func termCount(_ expr: Expr) -> Int {
        if case .add(let parts) = expr { return parts.map(termCount).reduce(0, +) }
        return 1
    }

    /// How like terms are collected, in the sum as it stands.
    private static func collecting(_ sum: Expr) -> String {
        func terms(_ e: Expr) -> [Expr] { if case .add(let parts) = e { parts.flatMap(terms) } else { [e] } }
        let all = terms(sum)
        if let first = all.first, first.number == nil, all.allSatisfy({ $0 == first }) { return "Count how many lots of \(Format.text(first)) there are." }
        return "Add up the terms with the same letters and powers." + (Format.text(sum).contains("−") ? " Each term keeps the sign in front of it." : "")
    }

    /// How the brackets of an expression are multiplied out, by what's done to them: a number outside, a square, one bracket times another.
    private static func bracketWay(_ expr: Expr) -> (title: String?, how: String) {
        var squared = 0, doubled = 0, single = 0, divided: [Expr] = [], hasMinus = false
        func factors(_ e: Expr) -> [Expr] { if case .multiply(let parts) = e { parts.flatMap(factors) } else { [e] } }
        func look(_ e: Expr) {
            if case .add(let parts) = e { parts.forEach(look); return }
            var brackets = 0, isSquared = false, outside: [Expr] = []
            for factor in factors(e) {
                if case .add = factor { brackets += 1 }
                else if case .power(.add, let n) = factor, let n = n.number?.integer, n > 1 { isSquared = true }
                else { outside.append(factor) }
            }
            guard brackets > 0 || isSquared else { return }
            if Simplify.run(.multiply([.one] + outside)).number?.isNegative ?? Simplify.splitCoefficient(Simplify.run(.multiply([.one] + outside))).0.isNegative { hasMinus = true }
            if isSquared { squared += 1 } else if brackets > 1 { doubled += 1 } else {
                single += 1
                if outside.count == 1, case .power(.number(let size), .minusOne) = outside[0], size.integer != nil { divided.append(.number(size)) }
            }
        }
        look(expr)
        let minus = hasMinus ? " A minus in front changes every sign inside." : ""
        if squared > 0 { return (single + doubled == 0 ? squared == 1 ? "Square the bracket first" : "Square the brackets first" : nil, "It's the bracket times itself: every term in one times every term in the other." + minus) }
        if doubled > 0 { return (nil, "Multiply every term in one bracket by every term in the other." + minus) }
        if single == 1, divided.count == 1, let by = divided.first { return ("Divide each term on the top by \(Format.text(by))", "Every term is divided, not only the first.") }
        return (single == 1 ? "Expand the bracket" : nil, "Multiply each term inside by what's outside." + minus)
    }

    /// Brackets multiplied out but like terms not yet collected, to show that step.
    static func expandedUncollected(_ expr: Expr) -> Expr {
        func products(_ e: Expr) -> [Expr] {
            switch e {
            case .add(let parts): return parts.flatMap(products)
            case .multiply(let factors):
                var terms: [Expr] = [.one]
                for factor in factors {
                    let pieces = products(factor)
                    terms = terms.flatMap { t in pieces.map { Simplify.multiply([t, $0]) } }
                }
                return terms
            case .power(let base, let exponent):
                if case .add = base, let n = exponent.number?.integer, n > 1, n <= 6 {
                    return products(.multiply(Array(repeating: base, count: n)))
                }
                return [Simplify.run(e)]
            default:
                return [Simplify.run(e)]
            }
        }
        let terms = products(expr)
        return terms.count == 1 ? terms[0] : .add(terms)
    }

    static func expand(_ expr: Expr, _ problem: Problem) -> Solution? {
        // Brackets of numbers and roots are a sum to work out.
        if expr.symbols.isEmpty, !problem.usesDecimals, Surds.worked(expr) != nil { return evaluate(expr, problem) }
        // (x + 2)⁵: nobody multiplies five brackets out one by one.
        if case .power(_, let exponent) = expr, let n = exponent.number?.integer, n > 4, let working = PureBinomial.whole(expr) {
            return Solution(problem: problem, question: MathLine(expr), task: "Expand", answers: [MathLine(Simplify.expand(expr))], steps: working, plot: plot(of: [("y", Simplify.expand(expr))]))
        }
        var steps: [Step] = []
        let uncollected = expandedUncollected(expr)
        let result = Simplify.expand(expr)
        if case .power(let base, let exponent) = expr, case .add = base, let n = exponent.number?.integer, n > 1, n <= 4 {
            steps.append(Step("Write out the power", "A power of a bracket is the bracket multiplied by itself.",
                              [MathLine(.multiply(Array(repeating: base, count: n)))]))
        }
        // Three brackets multiplied: two of them first.
        func factors(_ e: Expr) -> [Expr] {
            if case .multiply(let parts) = e { return parts.flatMap(factors) }
            if case .power(let base, let exponent) = e, case .add = base, let n = exponent.number?.integer, n > 1, n <= 4 { return Array(repeating: base, count: n) }
            return [e]
        }
        let multiplied = factors(expr), brackets = multiplied.filter { $0.isSumOfTerms != nil }
        var last = uncollected
        if brackets.count == 3 {
            let between = Expr.multiply(multiplied.filter { $0.isSumOfTerms == nil } + [Simplify.expand(.multiply([brackets[0], brackets[1]])), brackets[2]])
            last = expandedUncollected(between)
            steps.append(Step("Multiply out two of the brackets", "Every term in one times every term in the other. Then collect like terms.", [MathLine(between)]))
            steps.append(Step("Multiply by the third bracket", "Multiply every term in the long bracket by every term in the other.", [MathLine(last)]))
        } else {
            steps.append(Step("Multiply out", steps.isEmpty ? bracketWay(expr).how : "Multiply every term in one bracket by every term in the other.",
                              [MathLine(uncollected)]))
        }
        if last != result {
            steps.append(Step("Collect like terms", collecting(last), [MathLine(result)]))
        }
        return Solution(problem: problem, question: MathLine(expr), task: "Expand", answers: [MathLine(result)],
                        steps: steps, plot: plot(of: [("y", result)]))
    }

    static func factorise(_ expr: Expr, _ problem: Problem) -> Solution? {
        // Terms alike written out apart, 3x − 22x + 7, are a power lost in the reading
        // (3x² − 22x + 7): nobody asks for that to be factorised, and its answer would be to
        // another question.
        func terms(_ expr: Expr) -> [Expr] {
            if case .add(let parts) = expr { return parts.flatMap(terms) }
            return [expr]
        }
        if terms(expr).count > terms(Simplify.run(expr)).count { return nil }
        // A big number squared beside letters, as in 100a² − 816², is a letter that was read
        // as a digit (b as 6): an answer to that would be to a different question.
        func hasSquaredNumber(_ expr: Expr) -> Bool {
            switch expr {
            case .power(.number(let base), .number(let exponent)): return (base.integer ?? 0) >= 10 && (exponent.integer ?? 0) >= 2
            case .add(let parts), .multiply(let parts): return parts.contains(where: hasSquaredNumber)
            case .power(let base, let exponent): return hasSquaredNumber(base) || hasSquaredNumber(exponent)
            case .function(_, let argument): return hasSquaredNumber(argument)
            default: return false
            }
        }
        if !expr.symbols.isEmpty, hasSquaredNumber(expr) { return nil }
        if let (answer, working) = AlgebraForms.factorise(expr) {
            return Solution(problem: problem, question: MathLine(expr), task: "Factorise", answers: [MathLine(answer)], steps: working)
        }
        let expanded = Simplify.expand(expr)
        // One term, x² on its own, has nothing to factorise: more of it was there to read.
        guard case .add = expanded else { return nil }
        var steps: [Step] = []
        let (common, rest) = commonFactor(expanded)
        var factors: [Expr] = []
        if !common.isOne {
            steps.append(Step("Take out the common factor", "Every term is a multiple of \(Format.text(common)).",
                              [MathLine(.multiply([common, rest]))]).hinted(common == .minusOne ? "Take out the minus" : nil, AlgebraForms.commonWay(common)))
            factors.append(common)
        }
        let symbols = rest.symbols
        if symbols.count == 1, let variable = symbols.first, let poly = Polynomial(rest, in: variable), poly.degree >= 2 {
            let (linear, remaining, polySteps) = factorPolynomial(poly)
            // (What was taken out stays in front.)
            steps += common.isOne ? polySteps : polySteps.map { step in
                var step = step
                step.lines = step.lines.map { line in MathLine(.multiply([common] + (line.parts[0].factorList))) }
                return step
            }
            factors += linear
            if !(remaining.degree == 0 && remaining.coefficient(0) == Rational(1)) { factors.append(remaining.expr) }
        } else if case .add(let terms) = rest, terms.count == 2,
                  let squares = [(terms[0], terms[1]), (terms[1], terms[0])].lazy.compactMap({ pair -> (Expr, Expr)? in
                      // One square take away another, with more than one letter between them: 100a² − 81b².
                      guard let first = squareRoot(of: pair.0), let second = squareRoot(of: Simplify.run(-pair.1)) else { return nil }
                      return (first, second)
                  }).first {
            let sum = Expr.add([squares.0, squares.1]), difference = Expr.add([squares.0, .multiply([.minusOne, squares.1])])
            steps.append(Step("Difference of two squares", "a² − b² = (a + b)(a − b), with a = \(Format.text(squares.0)) and b = \(Format.text(squares.1)).",
                              [MathLine(.multiply(factors + [sum, difference]))]).hinted(nil, AlgebraForms.squaresWay))
            factors += [sum, difference]
        } else {
            factors.append(rest)
        }
        if factors.count > 1, let tidier = AlgebraForms.withoutMinusInFront(factors) {
            factors = tidier
            let line = MathLine(factors.count > 1 ? .multiply(factors) : factors[0])
            // 100 − x² is one square take away another as it stands.
            if common == .minusOne, steps.count == 2, case .add(let terms) = expanded, terms.count == 2,
               let number = terms.first(where: { $0.number != nil })?.number?.integer, number > 0, let a = Rational.exactRoot(number, 2),
               let b = terms.first(where: { $0.number == nil }).flatMap({ squareRoot(of: Simplify.run(-$0)) }) {
                steps = [Step("Difference of two squares", "a² − b² = (a + b)(a − b), with a = \(a) and b = \(Format.text(b)).", [line]).hinted(nil, AlgebraForms.squaresWay)]
            } else {
                steps.append(Step("Take the minus into a bracket", "It changes the sign of everything in that bracket.", [line]))
            }
        }
        let result = Simplify.multiply(factors.filter { !$0.isOne }.isEmpty ? [.one] : factors.filter { !$0.isOne })
        // (The same bracket twice or more is a power of it: (x − 1)²(x + 3).)
        var gathered: [(base: Expr, times: Int)] = []
        for factor in factors {
            if factor.isSumOfTerms != nil, let index = gathered.firstIndex(where: { $0.base == factor }) { gathered[index].times += 1 } else { gathered.append((factor, 1)) }
        }
        let brackets = gathered.map { $0.times == 1 ? $0.base : .power($0.base, .integer($0.times)) }
        let display: Expr = factors.count > 1 ? (brackets.count == 1 ? brackets[0] : .multiply(brackets)) : result
        if steps.isEmpty { steps.append(Step("It doesn't factorise", "There's no common factor, and no whole-number roots.")) }
        else if case .add = expr, containsBrackets(expr) { steps.insert(Step("Multiply out the brackets", "Then collect the terms, so there's one expression to factorise.", [MathLine(expanded)]), at: 0) }
        return Solution(problem: problem, question: MathLine(expr), task: "Factorise", answers: [MathLine(display)],
                        steps: steps, plot: plot(of: [("y", expanded)]))
    }

    /// The square root of a term like 100a² or 81b²y⁴, where it's whole numbers and whole powers.
    private static func squareRoot(of term: Expr) -> Expr? {
        let (coefficient, letters) = Simplify.splitCoefficient(term)
        guard let value = coefficient.rational, value.numerator > 0, let top = Rational.exactRoot(value.numerator, 2),
              let bottom = Rational.exactRoot(value.denominator, 2), let number = Rational.make(top, bottom) else { return nil }
        var parts: [Expr] = number == Rational(1) ? [] : [.number(.exact(number))]
        let factors: [Expr]
        if case .multiply(let all) = letters { factors = all } else if letters.isOne { factors = [] } else { factors = [letters] }
        for factor in factors {
            guard case .power(let base, let exponent) = factor, case .symbol = base, let power = exponent.number?.integer, power > 0, power % 2 == 0 else { return nil }
            parts.append(power == 2 ? base : .power(base, .integer(power / 2)))
        }
        return parts.isEmpty ? .one : (parts.count == 1 ? parts[0] : .multiply(parts))
    }

    /// The largest number and power of each letter that divides every term: 6x² + 9x = 3x(2x + 3).
    static func commonFactor(_ expr: Expr) -> (Expr, Expr) {
        let terms: [Expr] = if case .add(let parts) = expr { parts } else { [expr] }
        guard terms.count > 1 else { return (.one, expr) }
        var numeric: Int?
        var lowest: [String: Int]?
        for term in terms {
            var (coefficient, rest) = Simplify.splitCoefficient(term)
            if case .number(let value) = term { (coefficient, rest) = (value, .one) }
            guard let n = coefficient.integer else { return (.one, expr) }
            numeric = numeric.map { Rational.gcd($0, abs(n)) } ?? abs(n)
            var powers: [String: Int] = [:]
            let factors: [Expr] = if case .multiply(let parts) = rest { parts } else { [rest] }
            for factor in factors {
                if case .symbol(let name) = factor { powers[name, default: 0] += 1 }
                if case .power(.symbol(let name), let e) = factor, let k = e.number?.integer, k > 0 { powers[name, default: 0] += k }
            }
            if let current = lowest {
                lowest = current.reduce(into: [:]) { result, entry in
                    if let k = powers[entry.key] { result[entry.key] = min(entry.value, k) }
                }
            } else {
                lowest = powers
            }
        }
        // Take out a minus sign if the first term is negative.
        let firstNegative = Simplify.splitCoefficient(terms[0]).0.isNegative
        var common: [Expr] = [.integer((numeric ?? 1) * (firstNegative ? -1 : 1))]
        for (name, k) in (lowest ?? [:]).sorted(by: { $0.key < $1.key }) where k > 0 {
            common.append(Simplify.power(.symbol(name), .integer(k)))
        }
        let factor = Simplify.multiply(common)
        guard !factor.isOne else { return (.one, expr) }
        return (factor, Simplify.expand(Simplify.run(expr / factor)))
    }

    /// Splits a polynomial into linear factors from its fraction roots (the factor theorem),
    /// with what's left over.
    static func factorPolynomial(_ poly: Polynomial) -> ([Expr], Polynomial, [Step]) {
        var remaining = poly
        var factors: [Expr] = []
        var steps: [Step] = []
        let x = Expr.symbol(poly.variable)
        if poly.degree == 2 {
            let (a, b, c) = (poly.coefficient(2), poly.coefficient(1), poly.coefficient(0))
            let roots = poly.rationalRoots
            if !roots.isEmpty, let ac = a * c {
                let explanation = b.isZero ? "It's the difference of two squares: a² − b² = (a + b)(a − b)."
                    : a == Rational(1) ? "Find two numbers that multiply to \(Format.number(.exact(c))) and add to \(Format.number(.exact(b)))."
                    : "Find two numbers that multiply to a × c = \(Format.number(.exact(ac))) and add to b = \(Format.number(.exact(b)))."
                var pair: [Expr] = []
                for root in (roots.count == 1 ? [roots[0], roots[0]] : roots) {
                    // (qx − p) for the root p/q
                    pair.append(Simplify.run(.add([.multiply([.integer(root.denominator), x]), .integer(-root.numerator)])))
                }
                let scale = (a / Rational(roots.count == 1 ? roots[0].denominator * roots[0].denominator : roots.map(\.denominator).reduce(1, *))) ?? Rational(1)
                factors = (scale == Rational(1) ? [] : [Expr.number(.exact(scale))]) + pair
                // (x² − 6x − 7 = 0: "multiply to −7" would have the answer 7 in it, so there it's said without the numbers.)
                func sizes(_ values: [Rational]) -> Set<Int> { Set(values.flatMap { $0.isInteger ? [abs($0.numerator)] : [abs($0.numerator), $0.denominator] }) }
                let isNamed = !b.isZero && !sizes([a == Rational(1) ? c : ac, b]).isDisjoint(with: sizes(roots.filter { $0.isInteger && $0.numerator > 0 }))
                let letter = poly.variable, plain = a == Rational(1) ? "Find two numbers that multiply to give the number on the end, and add to give the number in front of \(letter)."
                    : "Find two numbers that multiply to a × c and add to b, where a is in front of \(letter)², b is in front of \(letter) and c is on its own."
                steps.append(Step("Factorise", explanation, [MathLine(.multiply(factors))]).hinted(nil, isNamed ? plain : nil))
                return (factors, Polynomial([Rational(1)], variable: poly.variable), steps)
            }
            return ([], poly, steps)
        }
        let special = inSquares(poly)
        for root in poly.rationalRoots {
            // Down to a quadratic; that's factorised the usual way.
            guard remaining.degree > 2 else { break }
            // (2x + 1 for the root −1/2, not x + 1/2 with a 2 left over.)
            let linear = Polynomial([Rational(-root.numerator), Rational(root.denominator)], variable: poly.variable)
            guard let (quotient, remainder) = remaining.divided(by: linear), remainder.isZero else { continue }
            steps.append(Step("Use the factor theorem",
                              "f(\(Format.number(.exact(root)))) = 0, so (\(Format.text(linear.expr))) is a factor.",
                              [MathLine(.multiply(factors + [linear.expr, quotient.expr]))])
                .hinted(nil, "Try small numbers in place of \(poly.variable) until one makes it 0. If \(poly.variable) = a does, (\(poly.variable) − a) divides into it."))
            factors.append(linear.expr)
            remaining = quotient
        }
        if remaining.degree == 2, let (more, rest, moreSteps) = Optional(factorPolynomial(remaining)), !more.isEmpty {
            let all = factors + more
            // (With the factors found already in front.)
            let whole = moreSteps.map { step in
                var step = step
                step.lines = step.lines.map { MathLine(.multiply(factors + $0.parts[0].factorList)) }
                return step
            }
            return (all, rest, special ?? steps + whole)
        }
        return (factors, remaining, factors.isEmpty ? steps : special ?? steps)
    }

    /// The steps to factorise x³ − 9x and x⁴ − 5x² + 4, which take no trying of numbers: x comes out of every term, and only even powers are a
    /// quadratic in x². Nil for anything else.
    private static func inSquares(_ poly: Polynomial) -> [Step]? {
        let x = poly.variable, zero = poly.coefficient(0).isZero
        // The quadratic (in x, or in x²) that's left once x is out: a, b and c.
        let shift = zero ? 1 : 0, gap = poly.degree - shift == 2 ? 1 : 2
        guard poly.degree - shift == 2 * gap, !poly.coefficient(shift).isZero,
              (0...poly.degree).allSatisfy({ ($0 - shift) % gap == 0 && $0 >= shift || poly.coefficient($0).isZero }) else { return nil }
        let inner = Polynomial([0, 1, 2].map { poly.coefficient(shift + $0 * gap) }, variable: x)
        guard !inner.rationalRoots.isEmpty else { return nil }
        let front: [Expr] = zero ? [.symbol(x)] : []
        var steps: [Step] = []
        let left = Polynomial(Array(poly.coefficients.dropFirst(shift)), variable: x)
        if zero { steps.append(Step("Take out \(x) as a common factor", "Every term has \(x) in it.", [MathLine(.multiply(front + [left.expr]))])) }
        let (split, _, how) = factorPolynomial(inner)
        guard let first = how.first else { return nil }
        // Each bracket in x² in place of x.
        let pieces = split.map { gap == 1 ? $0 : Simplify.run($0.substituting(x, with: .power(.symbol(x), .two))) }
        let isSquares = inner.coefficient(1).isZero
        steps.append(Step(gap == 1 ? first.title : isSquares ? "Difference of two squares" : "Treat it as a quadratic in \(x)²",
                          gap == 1 ? first.explanation : isSquares ? "\(x)⁴ is \(x)² squared, so it's a² − b² = (a + b)(a − b)." : first.explanation,
                          [MathLine(.multiply(front + pieces))]))
        // (x² − 4 goes further.)
        let further = pieces.map { piece -> [Expr] in
            guard gap == 2, let own = Polynomial(piece, in: x), own.degree == 2 else { return [piece] }
            let (more, rest, _) = factorPolynomial(own)
            return more.isEmpty ? [piece] : more + (rest.degree == 0 ? [] : [rest.expr])
        }
        if further.contains(where: { $0.count > 1 }) {
            steps.append(Step("Split any bracket that still factorises", "One like \(x)² − a² is a difference of two squares: (\(x) + a)(\(x) − a).", [MathLine(.multiply(front + further.flatMap { $0 }))]))
        }
        return steps
    }

    static func substitute(_ expr: Expr, _ values: [String: Expr], _ problem: Problem) -> Solution? {
        var substituted = expr
        for (name, value) in values { substituted = substituted.substituting(name, with: value) }
        let assignment = values.sorted { $0.key < $1.key }.map { "\($0.key) = \(Format.text($0.value))" }.joined(separator: ", ")
        var steps = [Step("Substitute", "Put \(assignment) into the formula.", [MathLine(substituted)])
            .hinted(values.count == 1 ? "Put the number in place of \(values.first!.key)" : "Put the numbers in place of the letters", FractionSums.standardWay(expr, Array(values.values)) ?? "Then work it out in the usual order: powers first, then × and ÷, then + and −.")]
        if substituted.containsTrig, var exact = TrigValues.solution(substituted, problem) {
            exact.question = MathLine(expr)
            exact.task = "Find the value when \(assignment)"
            exact.steps = steps + exact.steps
            return exact
        }
        let (more, value) = orderOfOperations(substituted)
        steps += more
        guard let value else {
            return Solution(problem: problem, question: MathLine(expr), task: "Substitute", answers: [], steps: steps,
                            note: undefinedReason(substituted))
        }
        let (answer, approximation) = presentNumber(value, decimals: problem.usesDecimals)
        return Solution(problem: problem, question: MathLine(expr), task: "Find the value when \(assignment)",
                        answers: [MathLine(answer)], approximation: approximation, steps: steps)
    }

    // MARK: Graphs

    /// A graph of expressions in one letter, if they have one.
    static func plot(of functions: [(String, Expr)], marks: [Double] = []) -> Plot? {
        let symbols = functions.reduce(into: Set<String>()) { $0.formUnion($1.1.symbols) }
        guard symbols.count == 1, let variable = symbols.first else { return nil }
        // Around the answers, with room either side; otherwise the middle of the axes.
        let half: Double
        let center: Double
        if let low = marks.min(), let high = marks.max() {
            center = (low + high) / 2
            half = marks.count > 1 ? max((high - low) * 0.9 + 1.5, 3) : max(abs(center) * 0.6, 5)
        } else {
            center = 0
            half = 10
        }
        let usesDegrees = MathSettings.angles == .degrees && functions.contains { $0.1.containsFunction }
        let range = usesDegrees ? -360.0...360.0 : (center - half)...(center + half)
        return Plot(functions: functions.map { (label: $0.0, expr: $0.1) }, variable: variable, marks: marks, range: range)
    }
}
