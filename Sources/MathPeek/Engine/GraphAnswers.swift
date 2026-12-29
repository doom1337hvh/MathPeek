import Foundation

/// Works out what `GraphReader` was asked, from what the question's sentences said.
extension GraphReader {
    enum Slope { case level(Expr), upright }
    /// y = mx + c, or x = `cut` for a line straight up.
    struct Straight { var slope: Slope; var cut: Expr; var steps: [Step] }

    // MARK: Writing things

    /// With the letters that have been found put in.
    func put(_ expr: Expr) -> Expr {
        var expr = expr
        for (letter, value) in letterValues where expr.contains(letter) { expr = expr.substituting(letter, with: value) }
        return Self.tidy(expr)
    }

    /// A coordinate the way it's written: a decimal where it ends, a fraction where it doesn't.
    static func coordinate(_ expr: Expr) -> String {
        if let value = expr.number?.rational, !value.isInteger {
            var rest = value.denominator
            for p in [2, 5] { while rest % p == 0 { rest /= p } }
            if rest == 1, value.denominator <= 1000 { return Format.decimal(value.double) }
        }
        return wordy(expr)
    }

    static func written(_ point: Point) -> String { "(\(coordinate(point.x)), \(coordinate(point.y)))" }

    /// A number as it was meant to be given: rounded, or a decimal where the question's own numbers are.
    func shown(_ value: Expr) -> (line: Expr, step: Step?) {
        guard let double = value.evaluate(), value.symbols.isEmpty else { return (value, nil) }
        let isWhole = value.number?.rational?.isInteger ?? false
        if let places = notes.places ?? notes.figures.map({ double == 0 ? $0 : $0 - 1 - Int(floor(log10(abs(double)))) }), !isWhole || places < 0 {
            let scale = pow(10, Double(places)), rounded = (double * scale + (double < 0 ? -1e-9 : 1e-9)).rounded() / scale
            var text = places > 0 ? String(format: "%.\(places)f", rounded) : String(format: "%.0f", rounded)
            text = text.replacingOccurrences(of: "-", with: "−")
            return (.symbol(text), Step("Round it", "", [MathLine(value, .symbol(Format.decimal(double)), relation: "≈"), MathLine(.symbol(text))]))
        }
        if !isWhole, notes.asDecimal || (notes.usesDecimals && value.number != nil) { return (.number(.real(double)), nil) }
        return (value, nil)
    }

    static func name(_ call: String) -> String {
        call.replacingOccurrences(of: #"\^ ?\(? ?-1 ?\)?"#, with: "⁻¹", options: .regularExpression).replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "/", with: "∕").replacingOccurrences(of: "^2", with: "²")
    }

    func told(_ question: String, _ answers: [MathLine], _ steps: [Step]) -> Problem {
        var problem = Problem(kind: .worded(question: question.replacingOccurrences(of: "/", with: "∕"), answers: answers), text: "", usesDecimals: false)
        problem.lead = lettersUsed + Self.once(steps)
        // An exact answer with a root or a fraction in it is given as a decimal too.
        if answers.count == 1, let value = answers[0].parts.last, value.symbols.isEmpty, let size = value.evaluate() {
            var isDecimal = false
            if case .number(.real) = value { isDecimal = true }
            if !isDecimal, value.number?.rational?.isInteger != true { problem.approximation = "≈ " + Format.decimal(size) }
        }
        return problem
    }

    /// The same step twice over, once from each end of a line, is said once. So is a line that only says again what the one before it did.
    static func once(_ all: [Step]) -> [Step] {
        var kept: [Step] = [], steps = all
        for index in steps.indices {
            for line in steps[index].lines.indices where steps[index].lines[line].relation == "=" {
                let parts = steps[index].lines[line].parts
                let different = parts.enumerated().filter { $0.offset == 0 || Format.text($0.element) != Format.text(parts[$0.offset - 1]) }.map(\.element)
                // (3 = 3 is what shows a point is on a line.)
                if different.count > 1 || parts.count == 1 || !parts[0].symbols.isEmpty { steps[index].lines[line].parts = different }
            }
            if index > 0, let last = steps[index - 1].lines.last?.text, !steps[index].lines.isEmpty, steps[index].lines.allSatisfy({ $0.text == last }), steps[index].title.hasPrefix("Collect") || steps[index].title.hasPrefix("Expand") { steps[index].title = "" }
        }
        for step in steps where !step.title.isEmpty && !kept.contains(where: { $0.title == step.title && $0.lines.map(\.text) == step.lines.map(\.text) && $0.explanation == step.explanation }) { kept.append(step) }
        return kept
    }

    // MARK: Functions

    /// What a rule gives for something put into it.
    private func apply(_ name: Character, _ argument: Expr, turnedRound: Bool, _ lines: inout [MathLine]) -> Expr? {
        guard let rule = rules[name] else { return nil }
        if turnedRound {
            guard let back = try? inverse(name) else { return nil }
            let filled = back.rule.substituting(rule.letter, with: argument), result = Self.neatest(filled)
            lines.append(MathLine(parts: [.symbol("\(name)⁻¹(\(Self.wordy(argument)))"), filled, result]))
            return result
        }
        let filled = rule.body.substituting(rule.letter, with: argument), result = Self.neatest(filled)
        guard result.symbols.isEmpty ? result.evaluate() != nil : true else { return nil }
        let head = Expr.symbol("\(name)(\(Self.wordy(argument)))")
        lines.append(Format.text(filled) == Format.text(result) ? MathLine(head, result) : MathLine(parts: [head, filled, result]))
        return result
    }

    /// The shortest right way of writing it, multiplied out where it's only sums and powers.
    static func neatest(_ expr: Expr) -> Expr {
        let out = tidy(expr)
        if let letter = out.symbols.first, out.symbols.count == 1, let form = PolynomialForm(out, in: letter) {
            // (15x/2 + 5/2 is written over one number.)
            let bottoms = form.coefficients.values.compactMap { $0.number?.rational?.denominator }
            if bottoms.contains(where: { $0 > 1 }), form.coefficients.count > 1 {
                let whole = Simplify.run(Simplify.together(out))
                return Format.text(whole).count <= Format.text(out).count ? whole : out
            }
            return out
        }
        if out.symbols.isEmpty { return out }
        return [out, Simplify.run(expr), Simplify.run(Simplify.together(expr))].min { Format.text($0).count < Format.text($1).count } ?? out
    }

    /// Maths with functions in it: fg(2), 3f(x) + 1, f⁻¹(5), (f ∘ g)(3), f(g(2)). Each call is worked out and put back.
    func value(_ raw: String, _ lines: inout [MathLine]) -> Expr? {
        let c = Array(raw)
        var out = "", stand: [(String, Expr)] = []
        var spare = "QWZVJKRUGHwvqzjuk".map(String.init).filter { letter in !raw.contains(letter) && !functions.contains(Character(letter)) && !rules.values.contains { $0.body.contains(letter) || $0.letter == letter } }
        var i = 0
        func close(_ open: Int) -> Int? {
            var depth = 0
            for j in open..<c.count { if c[j] == "(" { depth += 1 } else if c[j] == ")" { depth -= 1; if depth == 0 { return j } } }
            return nil
        }
        func skip(_ j: Int) -> Int { var j = j; while j < c.count, c[j] == " " { j += 1 }; return j }
        /// "⁻¹", "^-1", "^(-1)", "²", "^2" between a function and its bracket: how many times it's used, −1 for turned round.
        func power(_ j: Int) -> (Int, Int) {
            let rest = String(c[j...])
            if let found = GraphWords.groups(#"^ ?(?:⁻¹|\^ ?\(? ?- ?1 ?\)?) ?(?=\()"#, in: rest) { return (-1, j + found[0].count) }
            if let found = GraphWords.groups(#"^ ?(?:([²³])|\^ ?\(?([23])\)?) ?(?=\()"#, in: rest) { return (found[1] == "²" || found[2] == "2" ? 2 : 3, j + found[0].count) }
            return (1, skip(j))
        }
        while i < c.count {
            let isStart = i == 0 || !c[i - 1].isLetter || functions.contains(c[i]) && !functions.contains(c[i - 1])
            if isStart, functions.contains(c[i]) || (c[i] == "(" && i + 1 < c.count && functions.contains(c[skip(i + 1) < c.count ? skip(i + 1) : i + 1])) {
                // The names, on their own or in a bracket with a ring between them.
                let bracketed = c[i] == "("
                var names: [Character] = [], j = bracketed ? skip(i + 1) : i
                while j < c.count, functions.contains(c[j]) || (c[j] == "∘" && !names.isEmpty) || (c[j] == " " && !names.isEmpty && skip(j) < c.count && c[skip(j)] == "∘") || (c[j] == " " && j > 0 && c[j - 1] == "∘") { if functions.contains(c[j]) { names.append(c[j]) }; j += 1 }
                var isWhole = !names.isEmpty
                if bracketed { j = skip(j); if isWhole, j < c.count, c[j] == ")" { j += 1 } else { isWhole = false } }
                if isWhole {
                    let (times, open) = power(j)
                    if open < c.count, c[open] == "(", let end = close(open) {
                        guard names.allSatisfy({ rules[$0] != nil }), let inside = value(String(c[(open + 1)..<end]), &lines), !spare.isEmpty else { return nil }
                        var result = inside
                        if times == -1 {
                            // (fg)⁻¹ undoes f first; in fg⁻¹(x) only g is turned round.
                            if bracketed { for name in names { guard let next = apply(name, result, turnedRound: true, &lines) else { return nil }; result = next } }
                            else { for (index, name) in names.reversed().enumerated() { guard let next = apply(name, result, turnedRound: index == 0, &lines) else { return nil }; result = next } }
                        } else {
                            guard times == 1 || names.count == 1 || bracketed else { return nil }
                            for _ in 0..<times { for name in names.reversed() { guard let next = apply(name, result, turnedRound: false, &lines) else { return nil }; result = next } }
                        }
                        let letter = spare.removeFirst()
                        stand.append((letter, result))
                        out += "(" + letter + ")"
                        i = end + 1
                        continue
                    }
                }
                if functions.contains(c[i]), rules[c[i]] != nil { return nil }
            }
            out.append(c[i]); i += 1
        }
        guard var expr = Self.expression(out) else { return nil }
        for (letter, result) in stand { expr = expr.substituting(letter, with: result) }
        return expr
    }

    /// f turned round.
    func inverse(_ name: Character) throws -> (rule: Expr, steps: [Step]) {
        guard let rule = rules[name] else { throw Stuck() }
        return try Self.turnedRound(rule, "\(name)")
    }

    static func turnedRound(_ rule: Rule, _ name: String?) throws -> (rule: Expr, steps: [Step]) {
        let x = rule.letter, y = x == "y" ? "t" : "y"
        guard rule.body.contains(x) else { throw Stuck() }
        let problem = Problem(kind: .solve([Equation(left: .symbol(y), right: rule.body)], unknowns: [x]), text: "", usesDecimals: false)
        let turned = Engine.solve(problem, angles: .degrees).flatMap { $0.answers.isEmpty || !$0.answers.allSatisfy { $0.relation == "=" && !$0.parts.isEmpty } ? nil : $0 }
        let undone = undone(rule.body, x, y)
        var options = undone.map(\.options) ?? turned?.answers.compactMap { $0.parts.last } ?? []
        /// Whether a way back really goes back, tried where the rule can be used.
        func undoes(_ back: Expr) -> Bool {
            let low = rule.low?.double, high = rule.high?.double
            let tries: [Double] = low != nil ? [0.7, 1.9, 4.3].map { low! + $0 } : high != nil ? [0.7, 1.9, 4.3].map { high! - $0 } : [-3.3, -1.7, 0.6, 1.3, 2.9, 5.7]
            var worked = 0
            // (A letter whose value isn't known yet is tried as some number too.)
            let letters = Dictionary(uniqueKeysWithValues: rule.body.symbols.subtracting([x]).sorted().enumerated().map { ($1, 1.7 + Double($0) * 0.9) })
            for x0 in tries {
                guard high == nil || x0 <= high!, let y0 = rule.body.evaluate(letters.merging([x: x0]) { a, _ in a }) else { continue }
                guard let back = back.evaluate(letters.merging([y: y0]) { a, _ in a }) else { return false }
                if abs(back - x0) > 1e-6 * max(1, abs(x0)) { return false }
                worked += 1
            }
            return worked > 0
        }
        options = options.filter(undoes)
        guard options.count == 1, options[0].symbols.contains(y), !options[0].contains(x) else { throw Stuck() }
        let back = options[0].substituting(y, with: .symbol(x))
        var answer = [back, Simplify.run(Simplify.expand(back)), Simplify.run(Simplify.together(back))].min { Format.text($0).count < Format.text($1).count } ?? back
        // (x + 3)/(2 − x) rather than (−x − 3)/(x − 2).
        let (top, bottom) = Simplify.numeratorAndDenominator(answer)
        if let up = PolynomialForm(top, in: x), let down = PolynomialForm(bottom, in: x), up.degree == 1, down.degree == 1, Self.isNegative(Self.tidy(up.coefficient(1))) {
            let over = Expr.multiply([Self.tidy(.multiply([.minusOne, top])), .power(Self.tidy(.multiply([.minusOne, bottom])), .minusOne)])
            if undoes(over.substituting(x, with: .symbol(y))) { answer = over }
        }
        let called = Expr.symbol(name.map { "\($0)⁻¹(\(x))" } ?? "inverse")
        var steps = [Step(name.map { "Write \(y) for \($0)(\(x))" } ?? "Make \(x) the subject", name == nil ? "The inverse goes backwards, so get \(x) on its own." : "Then make \(x) the subject.", [MathLine(.symbol(y), rule.body)])]
        steps += undone?.steps ?? turned?.steps.filter { $0.title != "Check" } ?? []
        if (undone?.options.count ?? turned?.answers.count ?? 0) > 1 { steps.append(Step("Choose the right root", "Only one of the two gives back the values \(x) is allowed.", [MathLine(.symbol(x), options[0])])) }
        steps.append(Step("Swap the letters", "The inverse takes each answer back to where it came from, so \(x) goes in place of \(y).", [MathLine(called, answer)]))
        return (answer, steps)
    }

    /// Where the letter comes only once, what's been done to it is undone one thing at a time: the last thing done first.
    private static func undone(_ body: Expr, _ x: String, _ y: String) -> (options: [Expr], steps: [Step])? {
        func count(_ expr: Expr) -> Int {
            switch expr {
            case .symbol(let name): return name == x ? 1 : 0
            case .add(let parts), .multiply(let parts): return parts.reduce(0) { $0 + count($1) }
            case .power(let base, let exponent): return count(base) + 2 * count(exponent)
            case .function(_, let inside): return 2 * count(inside)
            default: return 0
            }
        }
        guard count(body) == 1 else { return nil }
        var left = body, right = Expr.symbol(y), steps: [Step] = [], options: [Expr] = []
        for _ in 0..<12 {
            if left == .symbol(x) { return (options.isEmpty ? [right] : options, steps) }
            guard options.isEmpty else { return nil }
            var title = "", why = ""
            switch left {
            case .add(let parts):
                let rest = parts.filter { count($0) == 0 }
                guard rest.count < parts.count, !rest.isEmpty else { return nil }
                let off = Simplify.run(.add(rest)), kept = parts.filter { count($0) > 0 }
                title = isNegative(off) ? "Add \(size(off)) to both sides" : "Take \(wordy(off)) from both sides"
                left = kept.count == 1 ? kept[0] : .add(kept); right = Simplify.run(right - off)
            case .multiply(let parts):
                let rest = parts.filter { count($0) == 0 }, kept = parts.filter { count($0) > 0 }
                guard kept.count == 1 else { return nil }
                if case .power(let bottom, .number(let power)) = kept[0], power.rational == Rational(-1) {
                    // 5/(x + 2) = y: what's on the bottom is 5/y.
                    title = "Swap the bottom with \(y)"; why = "Multiply both sides by \(wordy(bottom)), then divide both by \(y)."
                    left = bottom; right = Simplify.run(.add(rest.isEmpty ? [.one] : [.multiply(rest)]) / right)
                    break
                }
                guard !rest.isEmpty else { return nil }
                let by = Simplify.run(.multiply(rest))
                guard let value = by.number?.rational, !value.isZero else { return nil }
                let turnedOver = Rational.make(value.denominator, value.numerator)
                title = value.denominator != 1 && abs(value.numerator) == 1 ? "Multiply both sides by \(wordy(.number(.exact(turnedOver ?? value))))" : "Divide both sides by \(wordy(by))"
                left = kept[0]; right = Simplify.run(right / by)
            case .power(let base, let exponent):
                guard let power = exponent.number?.rational else { return nil }
                if power == Rational(-1) { title = "Turn both sides upside down"; left = base; right = Simplify.run(.power(right, .minusOne)) }
                else if power.numerator == 1, (2...3).contains(power.denominator) {
                    title = power.denominator == 2 ? "Square both sides" : "Cube both sides"
                    left = base; right = .power(right, .integer(power.denominator))
                } else if power.denominator == 1, power.numerator == 2 || power.numerator == 3 {
                    title = power.numerator == 2 ? "Take the square root of both sides" : "Take the cube root of both sides"
                    let root = Expr.power(right, .number(.exact(Rational.make(1, power.numerator)!)))
                    left = base; right = root
                    if power.numerator == 2 {
                        // Two ways back, for the last step to choose between: what's left has to be undone for each.
                        guard let one = undone(base, x, "\u{1}") else { return nil }
                        options = [root, .multiply([.minusOne, root])].map { Simplify.run(one.options[0].substituting("\u{1}", with: $0)) }
                        steps.append(Step(title, "A square root can be positive or negative.", options.map { MathLine(.symbol(x), $0) }))
                        return (options, steps)
                    }
                } else { return nil }
            default: return nil
            }
            steps.append(Step(title, why, [MathLine(right, left)]))
        }
        return nil
    }

    // MARK: Points

    func place(_ words: PointWords, _ depth: Int = 0) throws -> Point {
        guard depth < 12 else { throw Stuck() }
        switch words {
        case .at(let x, let y): return Point(x: put(x), y: put(y))
        case .name(let name):
            if let known = points[name] {
                if case .name(let same) = known, same == name { throw Stuck() }
                return try place(known, depth + 1)
            }
            if let known = try halfKnown[name].flatMap({ try on(name, $0.axis, $0.value) }) { return known }
            // (O is the origin, unless it's said to be something else.)
            if name == "O", !middles.contains(where: { if case .two(let a, let b) = $0.1 { [Self.called(a), Self.called(b)].contains("O") } else { false } }), !diagonals.contains("O"), circles.values.allSatisfy({ $0.equation != nil }) { return Point(x: .zero, y: .zero) }
            // The other end of a line whose middle is known.
            for (middle, ends) in middles {
                guard case .two(let a, let b) = ends else { continue }
                var other: PointWords?, otherName = ""
                if case .name(name) = a { other = b } else if case .name(name) = b { other = a }
                guard let other else { continue }
                if case .name(let n) = other { otherName = n }
                let m = try place(middle, depth + 1), known = try place(other, depth + 1)
                let x = put(.integer(2) * m.x - known.x), y = put(.integer(2) * m.y - known.y)
                let step = Step("Go as far again", "The midpoint is halfway, so \(name) is as far beyond it as \(otherName.isEmpty ? "the other end" : otherName) is before it: double the midpoint and take away \(otherName.isEmpty ? "the other end" : otherName).",
                                [MathLine(.symbol("x"), .integer(2) * m.x - known.x, x), MathLine(.symbol("y"), .integer(2) * m.y - known.y, y)])
                return Point(x: x, y: y, steps: m.steps + known.steps + [step])
            }
            // The corner of a parallelogram opposite one that's known.
            if let at = diagonals.firstIndex(of: name), points[name] == nil, depth < 4 {
                let c = diagonals, all = [1, 2, 3].map { c[(at + $0) % 4] }
                if all.allSatisfy({ points[$0] != nil }) {
                    let next = try place(.name(all[0]), depth + 1), across = try place(.name(all[1]), depth + 1), before = try place(.name(all[2]), depth + 1)
                    let x = put(next.x + before.x - across.x), y = put(next.y + before.y - across.y)
                    return Point(x: x, y: y, steps: next.steps + across.steps + before.steps + [
                        Step("Go the same way as the opposite side", "\(all[2])\(name) goes the same way as \(all[1])\(all[0]), so start at \(all[2]) and add what takes \(all[1]) to \(all[0]).",
                             [MathLine(.symbol("x"), before.x + (next.x - across.x), x), MathLine(.symbol("y"), before.y + (next.y - across.y), y)])])
                }
            }
            // "P lies on the line y = x + 1 and on the line 2x + y = 10."
            let through = lines.filter { $0.value.equation != nil && $0.value.points.contains { if case .name(name) = $0 { true } else { false } } }.keys.sorted()
            if through.count == 2, points[name] == nil, placing.insert(name).inserted {
                defer { placing.remove(name) }
                return try meet(.key(through[0]), .key(through[1]), depth + 1)
            }
            throw Stuck()
        case .middle(let ends):
            let (a, b) = try both(ends, depth + 1)
            let x = put((a.x + b.x) / .two), y = put((a.y + b.y) / .two)
            let step = Step("Go halfway", "The midpoint of \(Self.written(a)) and \(Self.written(b)): add the x-coordinates and halve, then the same for the y-coordinates.",
                            [MathLine(.symbol("x"), (a.x + b.x) / .two, x), MathLine(.symbol("y"), (a.y + b.y) / .two, y)])
                .hinted(nil, "The midpoint is halfway between the ends. Add the two x-coordinates and halve, then the same for y.")
            return Point(x: x, y: y, steps: a.steps + b.steps + [step])
        case .meeting(let first, let second): return try meet(first, second, depth + 1)
        case .turning(let graph, let least): return try turningPoint(graph, least).point
        case .centre(let key):
            guard let circle = circles[key] else { throw Stuck() }
            return try centre(circle, depth + 1)
        case .image(let from, let graph):
            let start = try place(from, depth + 1)
            return try moved(start, by: shift(graph))
        case .common(let pair, let index): return try common(pair, index)
        case .height(let graph):
            let rule = try rule(graph), y = put(rule.substituting("x", with: .zero))
            guard y.symbols.isEmpty, y.evaluate() != nil else { throw Stuck() }
            return Point(x: .zero, y: y, steps: [Step("On the y-axis, x is 0", "", [MathLine(.symbol("y"), rule.substituting("x", with: .zero), y)]).hinted("Put x = 0 in the equation", "Every point on the y-axis has x = 0.")])
        case .shifted(let from, let across, let up, let mirror):
            let start = try place(from, depth + 1)
            if let mirror {
                let step = mirror == "x" ? Step("Change the sign of y", "Reflecting in the x-axis swaps up and down. x stays the same.", [MathLine(.symbol("y"), put(-start.y))])
                    : Step("Change the sign of x", "Reflecting in the y-axis swaps left and right. y stays the same.", [MathLine(.symbol("x"), put(-start.x))])
                return Point(x: mirror == "x" ? start.x : put(-start.x), y: mirror == "x" ? put(-start.y) : start.y, steps: start.steps + [step])
            }
            let x = put(start.x + across), y = put(start.y + up)
            return Point(x: x, y: y, steps: start.steps + [Step("Add how far it moves", "Across goes on x, up goes on y.", [MathLine(.symbol("x"), start.x + across, x), MathLine(.symbol("y"), start.y + up, y)])])
        case .root(let graph, let index):
            let roots = try crossings(graph)
            guard roots.count == 2 else { throw Stuck() }
            return Point(x: roots[index], y: .zero, steps: try crossingSteps(graph))
        }
    }

    func both(_ ends: Ends, _ depth: Int = 0) throws -> (Point, Point) {
        switch ends {
        case .two(let a, let b): return (try place(a, depth + 1), try place(b, depth + 1))
        case .line(let line):
            guard let facts = facts(of: line), facts.points.count == 2 else { throw Stuck() }
            return (try place(facts.points[0], depth + 1), try place(facts.points[1], depth + 1))
        }
    }

    /// A point known by one coordinate and the line or curve it's on: put into its equation, that gives the other.
    private func on(_ name: String, _ axis: String, _ words: NumberWords) throws -> Point? {
        func isHere(_ points: [PointWords]) -> Bool { points.contains { if case .name(name) = $0 { true } else { false } } }
        let equations = try lines.keys.sorted().compactMap { key -> Equation? in
            guard let facts = lines[key], isHere(facts.points) else { return nil }
            if let equation = facts.equation { return equation }
            // (Worked out from what else is known of the line, without the point itself.)
            lines[key]?.points.removeAll { isHere([$0]) }
            defer { lines[key] = facts }
            let found = try straight(.key(key))
            return switch found.slope { case .level(let m): Equation(left: .symbol("y"), right: Simplify.run(m * .symbol("x") + found.cut)); case .upright: Equation(left: .symbol("x"), right: found.cut) }
        }
            + curves.keys.sorted().compactMap { key in curves[key].flatMap { facts in isHere(facts.points) ? facts.rule.map { Equation(left: .symbol("y"), right: $0) } : nil } }
        guard equations.count == 1 else { return nil }
        let (value, lead) = try amount(words), other = axis == "x" ? "y" : "x"
        let filled = Equation(left: equations[0].left.substituting(axis, with: value), right: equations[0].right.substituting(axis, with: value))
        guard value.symbols.isEmpty, filled.left.symbols.union(filled.right.symbols) == [other],
              let solution = Engine.solve(Problem(kind: .solve([filled], unknowns: [other]), text: "", usesDecimals: false), angles: .degrees),
              solution.answers.count == 1, solution.answers[0].relation == "=", let found = solution.answers[0].parts.last, found.symbols.isEmpty else { throw Stuck() }
        let step = Step("Put \(axis) = \(Self.coordinate(value)) in the equation", "Then there's only \(other) left to find.", [MathLine(filled.left, filled.right)])
        let rest = solution.steps.filter { $0.title != "Check" }
        // (y = 4² − 6 × 4 + 13 only has to be worked out.)
        let isPlain = filled.left == .symbol(other), working = isPlain ? [Step(step.title, "That gives \(other).", [MathLine(parts: [.symbol(other), filled.right, found])])] : [step] + rest
        return Point(x: axis == "x" ? value : found, y: axis == "x" ? found : value, steps: lead + working)
    }

    func centre(_ circle: CircleFacts, _ depth: Int) throws -> Point {
        if let across = circle.diameter { return try place(.middle(across), depth) }
        if let centre = circle.centre { return try place(centre, depth) }
        guard let equation = circle.equation else { throw Stuck() }
        let all = put(equation.left - equation.right)
        guard let inX = PolynomialForm(all, in: "x"), inX.degree == 2, let inY = PolynomialForm(inX.coefficient(0), in: "y"), inY.degree == 2,
              inX.coefficient(2) == inY.coefficient(2), let a = inX.coefficient(2).number, !a.isZero, inX.coefficient(1).symbols.isEmpty, inY.coefficient(1).symbols.isEmpty else { throw Stuck() }
        let x = put(-inX.coefficient(1) / (.two * .number(a))), y = put(-inY.coefficient(1) / (.two * .number(a)))
        return Point(x: x, y: y)
    }

    private func onCircle(_ point: Point, _ circle: CircleFacts) -> Bool {
        guard let equation = circle.equation else { return true }
        return put((equation.left - equation.right).substituting("x", with: point.x).substituting("y", with: point.y)).isZero
    }

    /// r², from what a circle's said to be.
    func radiusSquared(_ circle: CircleFacts) throws -> (Expr, [Step]) {
        let middle = try centre(circle, 0)
        if let equation = circle.equation {
            let all = put(equation.left - equation.right), a = PolynomialForm(all, in: "x")?.coefficient(2) ?? .one
            let rest = all.substituting("x", with: .zero).substituting("y", with: .zero)
            return (put(middle.x * middle.x + middle.y * middle.y - rest / a), [])
        }
        if let radius = circle.radius { let (r, steps) = try amount(radius); return (put(r * r), steps + [Step("Square the radius", "A circle's equation has r² in it, not r.", [MathLine(.power(.symbol("r"), .two), put(r * r))])]) }
        guard let point = try circle.through.map({ try place($0) }) ?? circle.diameter.map({ try both($0).0 }) else { throw Stuck() }
        let across = put(point.x - middle.x), up = put(point.y - middle.y), square = put(across * across + up * up)
        return (square, point.steps + [Step("Find r²", "The radius goes from \(Self.written(middle)) to \(Self.written(point)). By Pythagoras, r² is how far across squared plus how far up squared.", [MathLine(.power(.symbol("r"), .two), .power(across, .two) + .power(up, .two), square)])])
    }

    /// The equation of a curve that's only known by where it turns or where it crosses the x-axis, and a point it goes through.
    private func built(_ facts: CurveFacts) throws -> (Expr, [Step]) {
        let x = Expr.symbol("x"), points = try facts.points.map { try place($0) }
        guard points.count == 1, facts.least == nil, facts.symmetry == nil, !facts.turnsOnAxis else { throw Stuck() }
        let through = points[0], shape: Expr, start: Step
        var up = Expr.zero
        if let turning = facts.turning, facts.roots.isEmpty {
            let turn = try place(turning.point)
            shape = .power(turn.x.isZero ? x : Simplify.run(x - turn.x), .two); up = turn.y
            start = Step("Write it from its turning point", "It turns at \(Self.written(turn)), so the bracket is 0 there. y = a(x − p)² + q turns at (p, q).", [MathLine(.symbol("y"), Simplify.run(.multiply([.symbol("a"), shape]) + up))])
        } else if facts.turning == nil, facts.roots.count == 2 {
            shape = .multiply(facts.roots.map { $0.isZero ? x : Simplify.run(x - $0) })
            start = Step("Write it from where it crosses the x-axis", "Each bracket is 0 at one of the two places.", [MathLine(.symbol("y"), .multiply([.symbol("a"), shape]))])
        } else { throw Stuck() }
        let size = put(shape.substituting("x", with: through.x))
        guard !size.isZero, size.symbols.isEmpty, through.y.symbols.isEmpty, up.symbols.isEmpty else { throw Stuck() }
        let a = put((through.y - up) / size)
        guard !a.isZero else { throw Stuck() }
        if let least = facts.turning?.isLeast, let value = a.evaluate(), (value > 0) != least { throw Stuck() }
        let whole = Simplify.run((a.isOne ? shape : .multiply([a, shape])) + up)
        return (whole, [start, Step("Find a", "Put in x = \(Self.coordinate(through.x)), y = \(Self.coordinate(through.y)). The curve goes through that point, so only a is left to find.", [MathLine(through.y, Simplify.run(.multiply([size, .symbol("a")]) + up)), MathLine(.symbol("a"), a)])])
    }

    // MARK: Lines

    func facts(of line: LineWords) -> LineFacts? {
        switch line {
        case .key(let key):
            if var known = lines[key] {
                // "L1 is parallel to L2" says as much of L2 as it does of L1.
                for (name, other) in lines.sorted(by: { $0.key < $1.key }) where name != key {
                    if other.parallel.contains(where: { if case .key(key) = $0 { true } else { false } }) { known.parallel.append(.key(name)) }
                    if other.perpendicular.contains(where: { if case .key(key) = $0 { true } else { false } }) { known.perpendicular.append(.key(name)) }
                }
                guard let more = sides[key] else { return known }
                var both = known
                both.parallel += more.parallel; both.perpendicular += more.perpendicular; both.points += more.points
                return both
            }
            guard key.count == 2 else { return nil }
            var facts = sides[key] ?? LineFacts()
            guard key.allSatisfy(\.isLetter) else { return nil }
            facts.points = key.map { .name(String($0)) } + facts.points
            return facts
        case .facts(let facts):
            // "The line that passes through B and C" is a side of ABCD, so it's known which way that goes.
            guard facts.points.count == 2, case .name(let a) = facts.points[0], case .name(let b) = facts.points[1], a.count == 1, b.count == 1, let more = sides[Self.side(a + b)] else { return facts }
            var both = facts
            both.parallel += more.parallel; both.perpendicular += more.perpendicular; both.points += more.points
            return both
        case .axis(let axis): return LineFacts(equation: Equation(left: .symbol(axis == "x" ? "y" : "x"), right: .zero))
        }
    }

    static func rise(_ a: Point, _ b: Point) -> Slope {
        let across = tidy(b.x - a.x)
        return across.isZero ? .upright : .level(tidy((b.y - a.y) / across))
    }

    private func risen(_ a: Point, _ b: Point) throws -> (Slope, [Step]) {
        guard !(put(a.x - b.x).isZero && put(a.y - b.y).isZero) else { throw Stuck() }
        let slope = Self.rise(a, b)
        guard case .level(let m) = slope else {
            return (.upright, a.steps + b.steps + [Step("The x-coordinates are the same", "\(Self.written(a)) and \(Self.written(b)) are one above the other, so the line goes straight up.", []).hinted("Compare the two x-coordinates", "They say how far across the line goes.")])
        }
        let step = Step("Find the gradient", "Gradient is the change in y over the change in x, from \(Self.written(a)) to \(Self.written(b)).",
                        [MathLine(.symbol("m"), put(b.y - a.y) / put(b.x - a.x), m)])
            .hinted(nil, "Divide the change in y by the change in x. Take the two points in the same order on the top and the bottom.")
        return (.level(m), a.steps + b.steps + [step])
    }

    /// Every way there is of finding a line's gradient. They all have to agree.
    private func slopes(_ facts: LineFacts, _ depth: Int) throws -> [(Slope, [Step])] {
        var found: [(Slope, [Step])] = []
        if let equation = facts.equation {
            guard let form = Self.lineForm(Equation(left: put(equation.left), right: put(equation.right))) else { throw Stuck() }
            if form.b.isZero {
                found.append((.upright, []))
            } else {
                let m = put(-form.a / form.b), rule = put(-form.a * .symbol("x") / form.b - form.c / form.b)
                let text = Self.wordy(equation.left) + " = " + Self.wordy(equation.right)
                let isReady = equation.left == .symbol("y") && (Format.text(equation.right) == Format.text(rule) || Self.isInOrder(equation.right))
                found.append((.level(m), isReady
                    ? [Step("Read off the gradient of \(text)", "In y = mx + c, m is the gradient: the number in front of x.", [MathLine(.symbol("m"), m)]).hinted(m.isZero ? (rule.isZero ? "Picture the x-axis" : "Picture the line \(text)") : nil, m.isZero ? "y never changes along it. The gradient is how far y goes up for every 1 across." : nil)]
                    : Self.madeSubject(equation, form, rule, "Rearrange \(text) into y = mx + c") + [Step("Read off the gradient", "In y = mx + c, m is the gradient: the number in front of x.", [MathLine(.symbol("m"), m)])]))
            }
        }
        if let gradient = facts.gradient {
            let (value, steps) = try amount(gradient, depth + 1)
            found.append((.level(value), steps))
        }
        // (A point that isn't known yet says nothing of the line: the rest may.)
        let known = facts.points.compactMap { try? place($0, depth + 1) }
        if known.count >= 2 { found.append(try risen(known[0], known[1])) }
        for other in facts.parallel {
            guard let (slope, steps) = try? direction(other, depth + 1) else { continue }
            let line: [MathLine] = if case .level(let m) = slope { [MathLine(.symbol("m"), m)] } else { [] }
            found.append((slope, steps + [Step("Keep the same gradient", "Parallel lines have the same gradient.", line)]))
        }
        func turned(_ slope: Slope, _ steps: [Step], _ why: String) -> (Slope, [Step]) {
            switch slope {
            case .upright: return (.level(.zero), steps + [Step("It goes straight across", "\(why) a line straight up is level: its gradient is 0.", []).hinted("Think which way the line goes", "It's at right angles to a line that goes straight up.")])
            case .level(let m):
                if m.isZero { return (.upright, steps + [Step("It goes straight up", "\(why) a level line goes straight up.", []).hinted("Think which way the line goes", "It's at right angles to a level line.")]) }
                let new = put(-(.one / m))
                return (.level(new), steps + [Step("Turn the gradient over and change its sign", "Perpendicular gradients multiply to −1.", [MathLine(.symbol("m"), new)])])
            }
        }
        for other in facts.perpendicular {
            guard let (slope, steps) = try? direction(other, depth + 1) else { continue }
            found.append(turned(slope, steps, "The line at right angles to"))
        }
        if let ends = facts.bisects {
            let (a, b) = try both(ends, depth + 1), (slope, steps) = try risen(a, b)
            found.append(turned(slope, steps, "The line at right angles to"))
        }
        if let (key, at) = facts.touches {
            guard let circle = circles[key] else { throw Stuck() }
            let middle = try centre(circle, depth + 1), point = try place(at, depth + 1)
            guard onCircle(point, circle) else { throw Stuck() }
            let slope = Self.rise(middle, point)
            let line: [MathLine] = if case .level(let m) = slope { [MathLine(.symbol("m"), put(point.y - middle.y) / put(point.x - middle.x), m)] } else { [] }
            let step = Step("Find the gradient of the radius", "It goes from the centre \(Self.written(middle)) to \(Self.written(point)). A tangent is at right angles to it.", line)
                .hinted(nil, "Go from the centre to the point: the change in y over the change in x. The tangent is at right angles to the radius.")
            found.append(turned(slope, [step], "The line at right angles to"))
        }
        return found
    }

    /// The points a line is known to go through, where it crosses the axes among them.
    private func passes(_ facts: LineFacts, _ depth: Int) throws -> [Point] {
        var found = facts.points.compactMap { try? place($0, depth + 1) }
        if let cut = facts.yCut { let (value, steps) = try amount(cut, depth + 1); found.append(Point(x: .zero, y: value, steps: steps)) }
        if let cut = facts.xCut { let (value, steps) = try amount(cut, depth + 1); found.append(Point(x: value, y: .zero, steps: steps)) }
        if let ends = facts.bisects { found.append(try place(.middle(ends), depth + 1)) }
        if let touch = facts.touches { found.append(try place(touch.at, depth + 1)) }
        return found
    }

    func direction(_ line: LineWords, _ depth: Int = 0) throws -> (Slope, [Step]) {
        guard depth < 12, let facts = facts(of: line) else { throw Stuck() }
        if case .key(let key) = line {
            guard visiting.insert(key).inserted else { throw Stuck() }
        }
        defer { if case .key(let key) = line { visiting.remove(key) } }
        if let first = try slopes(facts, depth).first { return first }
        let known = try passes(facts, depth)
        guard known.count >= 2 else { throw Stuck() }
        return try risen(known[0], known[1])
    }

    func straight(_ line: LineWords, _ depth: Int = 0) throws -> Straight {
        guard depth < 12, let facts = facts(of: line) else { throw Stuck() }
        if let equation = facts.equation {
            guard let form = Self.lineForm(Equation(left: put(equation.left), right: put(equation.right))) else { throw Stuck() }
            if form.b.isZero { return Straight(slope: .upright, cut: put(-form.c / form.a), steps: []) }
            let m = put(-form.a / form.b), c = put(-form.c / form.b)
            let isReady = equation.left == .symbol("y")
            return Straight(slope: .level(m), cut: c, steps: isReady ? [] : Self.madeSubject(equation, form, put(m * .symbol("x") + c), "Make y the subject"))
        }
        let (slope, steps) = try direction(line, depth + 1), known = try passes(facts, depth)
        guard case .level(let m) = slope else {
            guard let point = known.first else { throw Stuck() }
            return Straight(slope: .upright, cut: point.x, steps: steps + point.steps)
        }
        if facts.yCut != nil, let cut = known.first(where: { $0.x.isZero }) { return Straight(slope: slope, cut: cut.y, steps: steps + cut.steps) }
        guard let point = known.last(where: { $0.x.isZero }) ?? known.first else { throw Stuck() }
        let c = put(point.y - m * point.x)
        let mx = Simplify.run(m * .symbol("x"))
        let step = point.x.isZero ? Step("See where it crosses the y-axis", "It goes through \(Self.written(point)), so c is \(Self.coordinate(c)).", [MathLine(.symbol("c"), c)]).hinted(nil, "One of the points has x = 0, so it's on the y-axis. Its y is the c in y = mx + c.")
            : Step("Find c", "Put \(Self.written(point)) into y = \(m.isZero ? "" : Self.wordy(mx) + " + ")c. The point's x and y go into y = mx + c, so only c is left to find.", [MathLine(point.y, m * point.x + .symbol("c")), MathLine(.symbol("c"), c)])
        return Straight(slope: slope, cut: c, steps: steps + point.steps + [step])
    }

    private func meet(_ first: LineWords, _ second: LineWords, _ depth: Int) throws -> Point {
        for (one, other) in [(first, second), (second, first)] {
            guard case .axis(let axis) = one else { continue }
            var line = try straight(other, depth)
            // (2x + 3y = 12: 0 goes straight in for the other letter, without making y the subject.)
            var filled: [MathLine] = []
            if let equation = facts(of: other)?.equation, case .level = line.slope {
                line.steps = []
                let letter = axis == "y" ? "x" : "y", put0 = MathLine(put(equation.left.substituting(letter, with: .zero)), put(equation.right.substituting(letter, with: .zero)))
                if put0.parts[0] != .symbol(axis) { filled = [put0] }
            }
            if axis == "y" {
                guard case .level = line.slope else { throw Stuck() }
                return Point(x: .zero, y: line.cut, steps: line.steps + [Step("On the y-axis, x is 0", "", filled + [MathLine(.symbol("y"), line.cut)]).hinted("Put x = 0 in the equation", "Every point on the y-axis has x = 0.")])
            }
            guard case .level(let m) = line.slope else { return Point(x: line.cut, y: .zero, steps: line.steps) }
            guard !m.isZero else { throw Stuck() }
            let x = put(-line.cut / m)
            return Point(x: x, y: .zero, steps: line.steps + [Step("On the x-axis, y is 0", "", (filled.isEmpty ? [MathLine(.zero, put(m * .symbol("x") + line.cut))] : filled) + [MathLine(.symbol("x"), x)]).hinted("Put y = 0 in the equation", "Every point on the x-axis has y = 0. Then solve for x.")])
        }
        let a = try straight(first, depth), b = try straight(second, depth), x = Expr.symbol("x")
        switch (a.slope, b.slope) {
        case (.level(let m), .level(let n)):
            guard !put(m - n).isZero else { throw Stuck() }
            let across = put((b.cut - a.cut) / (m - n)), up = put(m * across + a.cut)
            return Point(x: across, y: up, steps: a.steps + b.steps + [
                Step("Make the two equal", "Where the lines cross they have the same y.", [MathLine(put(m * x + a.cut), put(n * x + b.cut))]),
                Step("Solve for x", "Get the x terms on one side and the numbers on the other.", [MathLine(x, across)]),
                Step("Find y", "Put \(Self.wordy(across)) in place of x in one of them.", [MathLine(.symbol("y"), up)])])
        case (.upright, .level(let m)): return Point(x: a.cut, y: put(m * a.cut + b.cut), steps: b.steps + [Step("Put x = \(Self.wordy(a.cut)) in the other line's equation", "Every point on the upright line has that x.", [MathLine(.symbol("y"), put(m * a.cut + b.cut))])])
        case (.level(let m), .upright): return Point(x: b.cut, y: put(m * b.cut + a.cut), steps: a.steps + [Step("Put x = \(Self.wordy(b.cut)) in the other line's equation", "Every point on the upright line has that x.", [MathLine(.symbol("y"), put(m * b.cut + a.cut))])])
        default: throw Stuck()
        }
    }

    // MARK: Curves

    private func known(_ curve: CurveWords) -> CurveFacts? {
        switch curve {
        case .current: return currentCurve.flatMap { curves[$0] }
        case .named(let name): return curves[name]
        case .equation(let rule): return CurveFacts(rule: rule)
        case .moved(let moved): return CurveFacts(moved: moved)
        }
    }

    func rule(_ curve: CurveWords) throws -> Expr {
        guard let rule = known(curve)?.rule else { throw Stuck() }
        return put(rule) == rule || letterValues.isEmpty ? rule : put(rule)
    }

    /// How y = f(x) was moved to make a curve.
    private func shift(_ curve: CurveWords) throws -> Moved {
        guard let moved = known(curve)?.moved else { throw Stuck() }
        return moved
    }

    private func moved(_ from: Point, by moved: Moved) throws -> Point {
        let b = Expr.number(.exact(moved.b)), a = Expr.number(.exact(moved.a)), c = Expr.number(.exact(moved.c)), d = Expr.number(.exact(moved.d))
        let x = put((from.x - c) / b), y = put(a * from.y + d)
        var steps: [Step] = []
        if !put(x - from.x).isZero {
            var words: String
            if moved.b == Rational(1) { words = "Adding \(Self.wordy(c)) to x inside the bracket moves the graph \(Self.size(c)) left." ; if moved.c.numerator < 0 { words = "Taking \(Self.size(c)) off x inside the bracket moves the graph \(Self.size(c)) right." } }
            else if moved.b == Rational(-1), moved.c.isZero { words = "f(−x) reflects the graph in the y-axis: x changes sign." }
            else { words = "What's in the bracket has to come to the old x." }
            steps.append(Step("Change the x-coordinate", words, [MathLine(.symbol("x"), x)]))
        }
        if !put(y - from.y).isZero {
            var words: [String] = []
            if moved.a == Rational(-1) { words.append("−f(x) reflects the graph in the x-axis: y changes sign.") } else if moved.a != Rational(1) { words.append("Every y is multiplied by \(Self.wordy(a)).") }
            if !moved.d.isZero { words.append(moved.d.numerator < 0 ? "Taking away \(Self.size(d)) moves it \(Self.size(d)) down." : "Adding \(Self.wordy(d)) moves it \(Self.wordy(d)) up.") }
            steps.append(Step("Change the y-coordinate", words.joined(separator: " "), [MathLine(.symbol("y"), y)]))
        }
        if steps.isEmpty { steps = [Step("The point stays where it is", "", [])] }
        return Point(x: x, y: y, steps: from.steps + steps)
    }

    /// Where a curve turns: worked out from a quadratic rule, from where its graph was before it moved, or halfway between its roots (x only).
    func turningPoint(_ curve: CurveWords, _ isLeast: Bool?) throws -> (point: Point, isLeast: Bool?) {
        guard let facts = known(curve) else { throw Stuck() }
        if let moved = facts.moved {
            guard moved != Moved(), let base = curves["f"]?.turning else { throw Stuck() }
            // Turned upside down, its lowest point is its highest.
            let was = base.isLeast, now = was.map { moved.a.numerator < 0 ? !$0 : $0 }
            if let isLeast { guard let now, now == isLeast else { throw Stuck() } }
            return (try self.moved(try place(base.point), by: moved), now)
        }
        let rule = try rule(curve)
        guard let (a, p, q, steps) = Self.completed(rule) else { throw Stuck() }
        let opensUp = a.evaluate().map { $0 > 0 }
        if let isLeast { guard opensUp == isLeast else { throw Stuck() } }
        if let was = facts.was, let (_, _, _, before) = Self.completed(was.rule) {
            let how = was.mirror == "x" ? "Reflecting in the x-axis changes the sign of y. x stays the same." : was.mirror == "y" ? "Reflecting in the y-axis changes the sign of x. y stays the same."
                : "The whole graph moves together, so its turning point goes the same way. Right adds to x, and up adds to y."
            return (Point(x: p, y: q, steps: before + [Step(was.mirror == nil ? "Move the turning point" : "Reflect the turning point", how, [MathLine(.symbol("x"), p), MathLine(.symbol("y"), q)])]), opensUp)
        }
        return (Point(x: p, y: q, steps: facts.steps + steps), opensUp)
    }

    /// a(x − p)² + q, with letters among the numbers or not.
    static func completed(_ rule: Expr) -> (a: Expr, p: Expr, q: Expr, steps: [Step])? {
        guard let form = PolynomialForm(rule, in: "x"), form.degree == 2, !form.coefficients.values.contains(where: { $0.contains("x") }) else { return nil }
        let a = form.coefficient(2), b = form.coefficient(1), c = form.coefficient(0)
        let p = tidy(-b / (.two * a)), q = tidy(c - b * b / (.integer(4) * a)), x = Expr.symbol("x")
        let square = Expr.power(p.isZero ? x : Simplify.run(x - p), .two)
        let whole = Simplify.run((a.isOne ? square : a * square) + q)
        var steps: [Step] = []
        let same = { (e: Expr) in Format.text(e).filter { $0 != " " } }
        if same(rule) != same(whole), !b.isZero || same(tidy(rule)) != same(rule) {
            let first = same(tidy(rule)) != same(rule) && !rule.symbols.isEmpty && isProduct(rule) ? "Multiply the brackets out first. " : ""
            steps.append(Step("Complete the square", first + (b.isZero ? "Then the x² is the square." : a.isOne ? "Halve the number in front of x: that goes in the bracket with x. Then take its square off again." : "Take the number in front of x² out of the x terms. Then halve what's in front of x for the bracket, and take off what its square adds."), [MathLine(rule, whole)]))
        }
        let opensUp = a.evaluate().map { $0 > 0 }
        steps.append(Step(p.isZero ? "Find where the square is 0" : "Find where the bracket is 0", "A square is never less than 0, so y is \(opensUp == false ? "biggest" : "smallest") when the \(p.isZero ? "square" : "bracket") is 0.", [MathLine(x, p), MathLine(.symbol("y"), q)]))
        return (a, p, q, steps)
    }

    /// y = x² + bx + c from where it turns: written with a bracket squared, multiplied out, then compared part by part.
    static func fromTurning(_ rule: Expr, _ turn: Point) -> (made: PolynomialForm, steps: [Step])? {
        guard let form = PolynomialForm(rule, in: "x"), form.degree == 2 else { return nil }
        let a = form.coefficient(2), x = Expr.symbol("x"), square = Expr.power(turn.x.isZero ? x : Simplify.run(x - turn.x), .two), whole = Simplify.run((a.isOne ? square : a * square) + turn.y), out = tidy(whole)
        guard let made = PolynomialForm(out, in: "x") else { return nil }
        let start = Step("Write the curve from its turning point", "It turns at \(written(turn)), so the bracket is 0 there. Multiply out, then compare it with \(wordy(rule)).", [MathLine(parts: [.symbol("y"), whole, out])])
            .hinted(nil, "y = a(x − p)² + q turns at (p, q), and a is the number in front of x². Then multiply it out.")
        return (made, [start] + [1, 0].map { k in
            Step(k == 1 ? "Match what goes with x" : "Match the numbers on their own", "It's the same curve as \(wordy(rule)), so they have to be the same.", [MathLine(form.coefficient(k), made.coefficient(k))])
        })
    }

    /// Where a curve crosses the x-axis, the lowest first.
    func crossings(_ curve: CurveWords) throws -> [Expr] {
        let rule = try rule(curve)
        let problem = Problem(kind: .solve([Equation(left: rule, right: .zero)], unknowns: ["x"]), text: "", usesDecimals: false)
        guard rule.symbols == ["x"], let solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty, solution.answers.allSatisfy({ $0.relation == "=" }) else { throw Stuck() }
        return solution.answers.compactMap { $0.parts.last }.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
    }

    /// −2x + 3, x/2 + 1: an x term and a number, so there's nothing to rearrange.
    private static func isInOrder(_ right: Expr) -> Bool {
        guard case .add(let parts) = right, parts.count == 2, parts.filter({ $0.contains("x") }).count == 1 else { return false }
        func hasSum(_ expr: Expr) -> Bool {
            switch expr {
            case .add: return true
            case .multiply(let parts): return parts.contains(where: hasSum)
            case .power(let base, _): return hasSum(base)
            default: return false
            }
        }
        return !parts.contains(where: hasSum)
    }

    /// ax + by + c = 0 into y = mx + c, one move at a time: the y term on its own, then divided by what's in front of it.
    private static func madeSubject(_ equation: Equation, _ form: (a: Expr, b: Expr, c: Expr), _ rule: Expr, _ title: String) -> [Step] {
        let y = Expr.symbol("y"), last = MathLine(y, rule), rearranged = "Get y on its own, so it's in the form y = mx + c."
        guard let size = form.b.number?.rational, size != Rational(1) else { return [Step(title, rearranged, [MathLine(equation.left, equation.right), last])] }
        // (−4y = 20 − 3x with whatever sign it has in the question.)
        let isFlipped = !equation.left.contains("y") && equation.right.contains("y"), b = isFlipped ? tidy(-form.b) : form.b, other = tidy(isFlipped ? form.a * .symbol("x") + form.c : -(form.a * .symbol("x") + form.c))
        guard let front = b.number?.rational else { return [Step(title, rearranged, [MathLine(equation.left, equation.right), last])] }
        let alone = front == Rational(1) ? y : tidy(b * y), text = MathLine(alone, other)
        let isAlone = [equation.left, equation.right].contains { Format.text(tidy($0)) == Format.text(alone) }
        let by = wordy(b), over = front.numerator == 1 ? "Multiply every term by \(front.denominator)" : front == Rational(-1) ? "Change the sign of every term" : "Divide every term by \(by)"
        let start = "Start with \(wordy(equation.left)) = \(wordy(equation.right)). "
        return (isAlone ? [] : [Step("Get the y term on its own", start + "Add or subtract the same thing on both sides until only the y term is left on one of them.", [text])])
            + (front == Rational(1) ? [] : [Step(over, (isAlone ? start : "") + "That leaves y on its own, in the form y = mx + c.", [last])])
    }

    private static func isProduct(_ expr: Expr) -> Bool { if case .multiply = expr { true } else { false } }

    /// The working for where a curve crosses the x-axis.
    private func crossingSteps(_ curve: CurveWords) throws -> [Step] {
        let rule = try rule(curve), start = Step("On the x-axis, y is 0", "Solve \(Self.wordy(rule)) = 0.", [MathLine(rule, .zero)]).hinted("Put y = 0 in the equation", "Every point on the x-axis has y = 0. Then solve for x.")
        let working = Engine.solve(Problem(kind: .solve([Equation(left: rule, right: .zero)], unknowns: ["x"]), text: "", usesDecimals: false), angles: .degrees)?.steps.filter { $0.title != "Check" } ?? []
        guard working.isEmpty else { return [start] + working }
        return [Step(start.title, start.explanation, try crossings(curve).map { MathLine(.symbol("x"), $0) }).hinted(start.hint?.title, start.hint?.how)]
    }

    /// How to work out what a function gives, as the question writes it: f(3), fg(x), f⁻¹(2).
    /// fg(x) = f(x²) = x² − 7 for each, where every one is a function of a function (the lines in between are f and g said again).
    private func wholes(_ calls: [String]) -> [MathLine]? {
        var lines: [MathLine] = []
        for call in calls where isCall(call) || Self.expression(call) == nil {
            guard GraphWords.has(#"^ ?[a-zA-Z]{2,3} ?\([^()]*\) ?$"#, call) else { return nil }
            var trace: [MathLine] = []
            guard value(call, &trace) != nil, let last = trace.last else { return nil }
            lines.append(MathLine(parts: [.symbol(Self.name(call))] + last.parts))
        }
        return lines.isEmpty ? nil : lines
    }

    private func callHow(_ raw: String) -> String {
        let names = "[" + String(rules.keys.sorted()) + "]", turned = #"(?:⁻¹|\^\(?-1\)?)"#, raw = Self.tight(raw)
        let isTurned = GraphWords.has(names + turned, raw)
        let isInside = [names + "{2,}\(turned)?\\(", names + "\(turned)?\\([^()]*" + names + "\(turned)?\\(", names + #"(?:²|³|\^\(?[23]\)?)\("#, "∘"].contains { GraphWords.has($0, raw) }
        if isInside { return "Start with the function nearest the bracket, and put what it gives into the next one." + (isTurned ? " For an inverse, make the letter the subject of its rule first." : "") }
        return isTurned ? "Turn the rule round first: write y for it, make the letter the subject, then swap the two. Then put in what's in the bracket." : "Put what's in the bracket in place of the letter in the rule."
    }

    // MARK: Numbers

    func amount(_ words: NumberWords, _ depth: Int = 0) throws -> (Expr, [Step]) {
        guard depth < 12 else { throw Stuck() }
        func joined(_ a: NumberWords, _ b: NumberWords, _ title: String, _ how: (Expr, Expr) -> Expr) throws -> (Expr, [Step]) {
            let (x, one) = try amount(a, depth + 1), (y, two) = try amount(b, depth + 1), all = how(x, y), value = put(all)
            return (value, one + two + [Step(title, "", [MathLine(all, value)])])
        }
        switch words {
        case .radius(let key):
            guard let circle = circles[key] else { throw Stuck() }
            let (square, steps) = try radiusSquared(circle)
            guard square.symbols.isEmpty, (square.evaluate() ?? 0) > 0 else { throw Stuck() }
            let r = Simplify.run(.power(square, .number(.exact(.make(1, 2)!))))
            return (r, steps + [Step("Take the square root", "The equation of a circle has r² in it, not r.", [MathLine(.power(.symbol("r"), .two), square), MathLine(.symbol("r"), r)])])
        case .value(let raw):
            var trace: [MathLine] = []
            guard let value = value(raw, &trace) else { throw Stuck() }
            return (put(value), trace.isEmpty ? [] : [Step("Use the function's rule", callHow(raw), trace)])
        case .gradient(let line):
            guard case (.level(let m), let steps) = try direction(line, depth + 1) else { throw Stuck() }
            return (m, steps)
        case .yCut(let line):
            let point = try meet(line, .axis("y"), depth + 1)
            return (point.y, point.steps)
        case .xCut(let line):
            let point = try meet(line, .axis("x"), depth + 1)
            return (point.x, point.steps)
        case .curveCut(let curve):
            let value = put(try rule(curve).substituting("x", with: .zero))
            return (value, [Step("On the y-axis, x is 0", "", [MathLine(.symbol("y"), value)]).hinted("Put x = 0 in the equation", "Every point on the y-axis has x = 0.")])
        case .distance(let ends):
            let (a, b) = try both(ends, depth + 1), across = put(b.x - a.x), up = put(b.y - a.y), square = put(across * across + up * up)
            let size = Simplify.run(.power(square, .half))
            let step = Step("Use Pythagoras", "From \(Self.written(a)) to \(Self.written(b)) is \(Self.size(across)) across and \(Self.size(up)) up or down.",
                            [MathLine(.symbol("distance²"), .power(Self.isNegative(across) ? put(-across) : across, .two) + .power(Self.isNegative(up) ? put(-up) : up, .two), square), MathLine(.symbol("distance"), size)])
                .hinted(nil, "Find how far across and how far up it is. Square both, add, then take the square root.")
            return (size, a.steps + b.steps + [step])
        case .across(let point):
            if case .turning(let curve, _) = point, let facts = known(curve), facts.rule == nil, facts.moved == nil, facts.roots.count == 2 {
                let x = put((facts.roots[0] + facts.roots[1]) / .two)
                return (x, [Step("Go halfway", "A quadratic graph is symmetrical, so it turns halfway between where it crosses the x-axis.", [MathLine(.symbol("x"), (facts.roots[0] + facts.roots[1]) / .two, x)])])
            }
            let found = try place(point, depth + 1)
            return (found.x, found.steps)
        case .up(let point):
            let found = try place(point, depth + 1)
            return (found.y, found.steps)
        case .scaled(let factor, let of, let word):
            let (value, steps) = try amount(of, depth + 1), all = Expr.number(.exact(factor)) * value, result = put(all)
            return (result, steps + [Step("Find \(word) that", "", [MathLine(all, result)])])
        case .sum(let a, let b): return try joined(a, b, "Add them") { $0 + $1 }
        case .product(let a, let b): return try joined(a, b, "Multiply them") { $0 * $1 }
        case .difference(let a, let b):
            let (x, _) = try amount(a, depth + 1), (y, _) = try amount(b, depth + 1)
            // The bigger take away the smaller.
            guard let one = x.evaluate(), let two = y.evaluate() else { throw Stuck() }
            return one >= two ? try joined(a, b, "Take the smaller from the bigger") { $0 - $1 } : try joined(b, a, "Take the smaller from the bigger") { $0 - $1 }
        case .flipped(let of, let negative):
            let (value, steps) = try amount(of, depth + 1)
            guard !value.isZero else { throw Stuck() }
            let result = put((negative ? .minusOne : .one) / value)
            return (result, steps + [Step(negative ? "Turn it over and change its sign" : "Turn it upside down", negative ? "The negative reciprocal is −1 divided by the number." : "The reciprocal is 1 divided by the number.", [MathLine(result)])])
        case .best(let curve, let least):
            let (point, _) = try turningPoint(curve, least)
            return (point.y, point.steps)
        case .roots(let curve, let how):
            let roots = try crossings(curve)
            guard roots.count == 2 else { throw Stuck() }
            let all: Expr = how == "sum" ? roots[0] + roots[1] : how == "product" ? roots[0] * roots[1] : roots[1] - roots[0], value = put(all)
            return (value, try crossingSteps(curve) + [Step(how == "sum" ? "Add them" : how == "product" ? "Multiply them" : "Take the smaller from the bigger", "", [MathLine(all, value)])])
        case .meetings(let pair):
            let (value, steps, _) = try meetingCount(pair)
            guard value.symbols.isEmpty, let size = value.evaluate() else { throw Stuck() }
            let count = value.isZero ? 0 : size > 0 ? 1 : -1
            return (.integer(count + 1), steps + [Step("See how many solutions there are", count == 0 ? "b² − 4ac is 0, so there's one: they touch." : count > 0 ? "b² − 4ac is more than 0, so there are two." : "b² − 4ac is less than 0, so there are none.").hinted(nil, Self.countHow)])
        case .count(let curve):
            let (count, steps) = try number(ofRoots: curve)
            return (.integer(count), steps)
        case .corner(let line):
            let a = try meet(line, .axis("x"), depth + 1), b = try meet(line, .axis("y"), depth + 1)
            guard !a.x.isZero, !b.y.isZero, a.x.symbols.isEmpty, b.y.symbols.isEmpty else { throw Stuck() }
            return try amount(.triangle([.at(.zero, .zero), .at(a.x, a.y), .at(b.x, b.y)]), depth + 1)
        case .disc(let key, let isArea):
            guard let circle = circles[key] else { throw Stuck() }
            let (square, steps) = try radiusSquared(circle)
            guard square.symbols.isEmpty, (square.evaluate() ?? 0) > 0 else { throw Stuck() }
            let r = put(.power(square, .half)), pi = Expr.constant(.pi), value = Simplify.run(isArea ? pi * square : .two * pi * r)
            return (value, steps + [isArea ? Step("Multiply r² by π", "The area of a circle is πr². In x² + y² = r², the number on its own is r².", [MathLine(.symbol("area"), value)])
                                           : Step("Find the radius, then 2πr", "The number on its own in x² + y² = r² is r².", [MathLine(.symbol("r"), r), MathLine(.symbol("circumference"), value)])])
        case .triangle(let corners):
            let p = try corners.map { try place($0, depth + 1) }
            // Where a side is level or straight up, that's the base.
            for (one, two, top) in [(0, 1, 2), (1, 2, 0), (0, 2, 1)] {
                let across = put(p[two].x - p[one].x), up = put(p[two].y - p[one].y)
                guard across.isZero != up.isZero, across.symbols.isEmpty, up.symbols.isEmpty else { continue }
                let base = across.isZero ? up : across, height = across.isZero ? put(p[top].x - p[one].x) : put(p[top].y - p[one].y)
                func plus(_ e: Expr) -> Expr { Self.isNegative(e) ? put(-e) : e }
                guard !height.isZero else { throw Stuck() }
                let sum = Expr.half * plus(base) * plus(height), area = put(sum)
                return (area, Self.once(p.flatMap(\.steps)) + [Step("Half the base times the height", "The corners are \(p.map(Self.written).joined(separator: ", ")).", [MathLine(sum, area)])])
            }
            // No side to stand it on: straight from the coordinates.
            guard p.allSatisfy({ $0.x.symbols.isEmpty && $0.y.symbols.isEmpty }) else { throw Stuck() }
            let parts = (0..<3).map { p[$0].x * put(p[($0 + 1) % 3].y - p[($0 + 2) % 3].y) }, all = Expr.add(parts), twice = put(all)
            guard !twice.isZero, twice.evaluate() != nil else { throw Stuck() }
            let area = put(.half * (Self.isNegative(twice) ? put(-twice) : twice))
            return (area, Self.once(p.flatMap(\.steps)) + [Step("Use the coordinates", "The corners are \(p.map(Self.written).joined(separator: ", ")). Multiply each x by the difference of the other two y-coordinates, going round in order, and add.", [MathLine(all, twice)]),
                                                           Step("Halve it", "An area is positive, so leave out any minus.", [MathLine(.symbol("area"), area)])])
        }
    }

    private static let countHow = "Less than 0 means none. Exactly 0 means one, and more than 0 means two."
    private static let reachHow = "See whether it turns above or below the x-axis, and whether it opens up or down."

    /// How many times a quadratic curve crosses the x-axis, from where it turns.
    private func number(ofRoots curve: CurveWords) throws -> (Int, [Step]) {
        guard let (a, p, q, steps) = Self.completed(try rule(curve)), let opens = a.evaluate(), let turn = q.evaluate() else { throw Stuck() }
        let place = "It turns at (\(Self.coordinate(p)), \(Self.coordinate(q))) and \(opens > 0 ? "opens upwards" : "opens downwards")"
        if q.isZero { return (1, steps + [Step("Look at where it turns", "\(place), so it only touches the x-axis, once.", []).hinted(nil, Self.reachHow)]) }
        return (turn > 0) == (opens > 0) ? (0, steps + [Step("Look at where it turns", "\(place), so it never reaches the x-axis.", []).hinted(nil, Self.reachHow)])
                                         : (2, steps + [Step("Look at where it turns", "\(place), so it crosses the x-axis twice.", []).hinted(nil, Self.reachHow)])
    }

    // MARK: Letters to find

    /// Everything said that has to come out equal.
    private func equalFacts() throws -> [Fact] {
        var found: [Fact] = []
        func same(_ a: (Slope, [Step]), _ b: (Slope, [Step]), _ title: String, _ why: String, timesMinusOne: Bool = false) throws {
            switch (a.0, b.0) {
            case (.level(let m), .level(let n)):
                found.append(timesMinusOne ? Fact(left: m * n, right: .minusOne, steps: a.1 + b.1 + [Step(title, why, [MathLine(m * n, .minusOne)])])
                                           : Fact(left: m, right: n, steps: a.1 + b.1 + [Step(title, why, [MathLine(m, n)])]))
            case (.upright, .upright) where !timesMinusOne: break
            case (.upright, .level(let m)) where timesMinusOne, (.level(let m), .upright) where timesMinusOne: found.append(Fact(left: m, right: .zero, steps: a.1 + b.1))
            default: throw Stuck()
            }
        }
        for key in Set(lines.keys).union(sides.keys).sorted() {
            guard let facts = facts(of: .key(key)), !facts.isEmpty else { continue }
            visiting = [key]
            defer { visiting = [] }
            let ways = try slopes(facts, 0)
            for other in ways.dropFirst() { try same(ways[0], other, "The two gradients are the same", "It's one line, so it has only one gradient.") }
            let known = try passes(facts, 0)
            if let equation = facts.equation {
                for point in known {
                    let left = equation.left.substituting("x", with: point.x).substituting("y", with: point.y), right = equation.right.substituting("x", with: point.x).substituting("y", with: point.y)
                    found.append(Fact(left: left, right: right, steps: point.steps + [Step("Put the point in the equation", "\(Self.written(point)) is on the line, so x = \(Self.coordinate(point.x)) and y = \(Self.coordinate(point.y)) fit its equation.", [MathLine(left, right)]).hinted(nil, "Put the point's x and y in place of the letters. They fit, because the point is on the line.")]))
                }
            } else if known.count >= 2, let first = ways.first {
                // (The first two points gave a gradient already.)
                let start = known[0]
                for (index, point) in known.enumerated().dropFirst() where !(index == 1 && facts.points.count >= 2) {
                    guard facts.bisects == nil, facts.touches == nil else { throw Stuck() }
                    try same(first, try risen(start, point), "The gradient is the same all the way along", "It's a straight line, so any two points on it give the same gradient.")
                }
            }
        }
        for (one, two, isParallel) in relations {
            try same(try direction(one), try direction(two), isParallel ? "Parallel lines have the same gradient" : "Perpendicular gradients multiply to −1", "That makes an equation to solve.", timesMinusOne: !isParallel)
        }
        for pair in tangents {
            let (value, steps, _) = try meetingCount(pair)
            found.append(Fact(left: value, right: .zero, steps: steps + [Step("A tangent touches once", "So there's only one solution, and b² − 4ac is 0.", [MathLine(value, .zero)]).hinted("Use the fact that it touches once", "There's only one solution, so b² − 4ac is 0.")]))
        }
        for (words, key) in onCircles {
            guard let equation = circles[key]?.equation else { throw Stuck() }
            let point = try place(words), sides = [equation.left, equation.right].map { $0.substituting("x", with: point.x).substituting("y", with: point.y) }
            found.append(Fact(left: sides[0], right: sides[1], steps: point.steps + [Step("Put the point in the equation", "\(Self.written(point)) is on the circle, so x = \(Self.coordinate(point.x)) and y = \(Self.coordinate(point.y)) fit its equation.", [MathLine(sides[0], sides[1])]).hinted(nil, "Put the point's x and y in place of the letters. They fit, because the point is on the circle.")]))
        }
        for (middle, ends) in middles {
            guard case .two(let a, let b) = ends, let p = try? place(a), let q = try? place(b) else { continue }
            let m = try place(middle)
            for (one, two, half, axis) in [(p.x, q.x, m.x, "x"), (p.y, q.y, m.y, "y")] {
                found.append(Fact(left: (one + two) / .two, right: half, steps: [Step("The \(axis)-coordinate of the midpoint is halfway", "", [MathLine((one + two) / .two, half)]).hinted("Write an equation for the \(axis)-coordinates", "The midpoint is halfway: add the two ends' \(axis)-coordinates and halve.")]))
            }
        }
        for key in curves.keys.sorted() {
            guard let facts = curves[key], let rule = facts.rule, key != "new" else { continue }
            for words in facts.points {
                let point = try place(words), right = rule.substituting("x", with: point.x)
                found.append(Fact(left: point.y, right: right, steps: point.steps + [Step("Put the point in the equation", "\(Self.written(point)) is on the curve, so x = \(Self.coordinate(point.x)) and y = \(Self.coordinate(point.y)) fit its equation.", [MathLine(point.y, right)]).hinted(nil, "Put the point's x and y in place of the letters. They fit, because the point is on the curve.")]))
            }
            for root in facts.roots {
                let left = rule.substituting("x", with: root)
                found.append(Fact(left: left, right: .zero, steps: [Step("On the x-axis, y is 0", "", [MathLine(left, .zero)]).hinted("Put in the x where it crosses the x-axis", "y is 0 there, so that makes an equation to solve.")]))
            }
            let saysTurn = facts.turning != nil || facts.least != nil || facts.symmetry != nil || facts.turnsOnAxis
            guard saysTurn else { continue }
            guard let (a, p, q, steps) = Self.completed(rule) else { throw Stuck() }
            func opens(_ least: Bool?) throws { if let least, let a = a.evaluate(), (a > 0) != least { throw Stuck() } }
            if let (words, least) = facts.turning {
                try opens(least)
                let turn = try place(words)
                if a.symbols.isEmpty, turn.x.symbols.isEmpty, turn.y.symbols.isEmpty, let form = PolynomialForm(rule, in: "x"), let working = Self.fromTurning(rule, turn) {
                    // The other way round is easier: write the curve from its turning point, multiply out and compare.
                    for k in [1, 0] { found.append(Fact(left: form.coefficient(k), right: working.made.coefficient(k), steps: [working.steps[0], working.steps[2 - k]])) }
                } else {
                    let compare = steps + [Step("Compare it with \(Self.written(turn))", "Match the two x-coordinates, then the two y-coordinates.", [MathLine(p, turn.x), MathLine(q, turn.y)])]
                    found.append(Fact(left: p, right: turn.x, steps: compare)); found.append(Fact(left: q, right: turn.y, steps: compare))
                }
            }
            if let least = facts.least {
                try opens(facts.isLeast)
                let (value, more) = try amount(least)
                found.append(Fact(left: q, right: value, steps: more + steps + [Step("The \(facts.isLeast ? "least" : "greatest") value is \(Self.coordinate(value))", "", [MathLine(q, value)]).hinted("Use the \(facts.isLeast ? "least" : "greatest") value", "It's the y-coordinate of the turning point.")]))
            }
            if let line = facts.symmetry { found.append(Fact(left: p, right: line, steps: steps + [Step("The line of symmetry goes through the turning point", "", [MathLine(p, line)]).hinted("Use the line of symmetry", "It goes through the turning point, so that's the turning point's x.")])) }
            if facts.turnsOnAxis { found.append(Fact(left: q, right: .zero, steps: steps + [Step("On the x-axis, y is 0", "", [MathLine(q, .zero)]).hinted("Make the turning point's y equal 0", "It's on the x-axis, and y is 0 there.")])) }
        }
        for (a, b) in equalities {
            let (x, one) = try amount(a), (y, two) = try amount(b)
            if case .distance = a { found.append(Fact(left: put(x * x), right: put(y * y), steps: one + two + [Step("Square both sides", "That gets rid of the square roots.", [MathLine(put(x * x), put(y * y))])])) }
            else { found.append(Fact(left: x, right: y, steps: one + two)) }
        }
        for raw in said {
            guard let (left, right) = Self.sides(raw) else { throw Stuck() }
            guard isCall(raw) else { continue }
            var trace: [MathLine] = []
            guard let l = value(left, &trace), let r = value(right, &trace) else { throw Stuck() }
            // "fg(x) = 6x + d" for every x: what goes with x is the same on both sides, and so is what doesn't.
            if let x = rules.values.first?.letter, l.contains(x), r.contains(x), case .letters(let asked)? = wanted.first, !asked.contains(x), !said.contains(where: { Self.sides($0)?.0 == x }) {
                guard let one = PolynomialForm(Self.tidy(l), in: x), let two = PolynomialForm(Self.tidy(r), in: x) else { throw Stuck() }
                let first = Step("Write out each side", callHow(raw), wholes([left, right]) ?? trace)
                for k in Set(one.coefficients.keys).union(two.coefficients.keys).sorted(by: >) {
                    let a = one.coefficient(k), b = two.coefficient(k)
                    guard !Self.tidy(a - b).isZero else { continue }
                    found.append(Fact(left: a, right: b, steps: [first, Step(k == 0 ? "Compare what has no \(x)" : "Compare what goes with \(k == 1 ? x : "\(x)" + (k == 2 ? "²" : "³"))", "The two sides are the same for every \(x).", [MathLine(a, b)])]))
                }
                continue
            }
            found.append(Fact(left: l, right: r, steps: [Step("Write out \(Self.name(left))\(isCall(right) ? " and \(Self.name(right))" : "")", callHow(raw), wholes([left, right]) ?? trace), Step("Make \(isCall(right) ? "them equal" : "it equal \(Self.wordy(Self.tidy(r)))")", "The question says so, and that makes an equation to solve.", [MathLine(Self.neatest(l), Self.neatest(r))])]))
        }
        return found
    }

    /// The letters worked out from everything said: a letter that comes on its own first, then the ones that depended on it.
    private func solve(_ given: [Fact], for asked: [String]) throws -> (values: [String: [Expr]], steps: [Step]) {
        var pending = given, values: [String: [Expr]] = [:], steps: [Step] = [], waiting: [(String, Expr)] = []
        func fill(_ letter: String, _ value: Expr) {
            for index in pending.indices { pending[index].left = pending[index].left.substituting(letter, with: value); pending[index].right = pending[index].right.substituting(letter, with: value) }
            for (key, all) in values { values[key] = all.map { Self.tidy($0.substituting(letter, with: value)) } }
        }
        for _ in 0..<12 {
            // What's already true says nothing more; what can't be true means something was misread.
            var left: [Fact] = []
            for fact in pending {
                let gap = Simplify.run(Simplify.together(fact.left - fact.right))
                if Self.tidy(gap).isZero { continue }
                if gap.symbols.isEmpty { if let size = gap.evaluate(), abs(size) < 1e-9 { continue }; throw Stuck() }
                left.append(fact)
            }
            pending = left
            guard !pending.isEmpty else { break }
            if let index = pending.firstIndex(where: { $0.left.symbols.union($0.right.symbols).count == 1 }) {
                let fact = pending.remove(at: index), letter = fact.left.symbols.union(fact.right.symbols).first!
                let problem = Problem(kind: .solve([Equation(left: fact.left, right: fact.right)], unknowns: [letter]), text: "", usesDecimals: false)
                guard let solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty, solution.answers.allSatisfy({ $0.relation == "=" || notes.places != nil || notes.figures != nil }) else { throw Stuck() }
                var options = solution.answers.compactMap { $0.parts.last }
                if notes.positive.contains(letter) || (sign > 0 && asked == [letter]) { options = options.filter { ($0.evaluate() ?? -1) > 0 } }
                if notes.negative.contains(letter) || (sign < 0 && asked == [letter]) { options = options.filter { ($0.evaluate() ?? 1) < 0 } }
                options = within(options, letter)
                if let rule = rules.values.first(where: { $0.letter == letter }), rules.count == 1, rule.low != nil || rule.high != nil {
                    options = options.filter { value in value.evaluate().map { $0 >= (rule.low?.double ?? -.infinity) && $0 <= (rule.high?.double ?? .infinity) } ?? false }
                }
                // A number raised to a power of x is never negative on an exam's graph: y = kaˣ.
                if options.count == 2, given.contains(where: { Self.isBase(letter, $0.left) || Self.isBase(letter, $0.right) }) || curves.values.contains(where: { $0.rule.map { Self.isBase(letter, $0) } ?? false }) { options = options.filter { ($0.evaluate() ?? -1) > 0 } }
                guard !options.isEmpty else { throw Stuck() }
                // (b = −6 is there already: nothing to solve.)
                let isFound = fact.left == .symbol(letter) && fact.right.symbols.isEmpty || fact.right == .symbol(letter) && fact.left.symbols.isEmpty
                steps += fact.steps + (isFound ? [] : solution.steps.filter { $0.title != "Check" })
                values[letter] = options
                if options.count > 1 {
                    // Two values are an answer only where nothing else depends on which.
                    guard pending.allSatisfy({ !$0.left.contains(letter) && !$0.right.contains(letter) }) else { throw Stuck() }
                } else { fill(letter, options[0]) }
                continue
            }
            // Two or more letters in each: one of them made the subject and put in the others.
            guard pending.count >= 2 else { break }
            var done = false
            search: for (index, fact) in pending.enumerated() {
                for letter in fact.left.symbols.union(fact.right.symbols).sorted() {
                    guard let form = PolynomialForm(fact.left - fact.right, in: letter), form.degree == 1, !form.coefficient(1).isZero,
                          pending.enumerated().contains(where: { $0.offset != index && ($0.element.left.contains(letter) || $0.element.right.contains(letter)) }) else { continue }
                    let value = Simplify.run(Simplify.together(-form.coefficient(0) / form.coefficient(1)))
                    let used = pending.remove(at: index)
                    steps += used.steps + [Step("Make \(letter) the subject", "Get \(letter) on its own in one equation, ready to put in the other.", [MathLine(.symbol(letter), value)])]
                    fill(letter, value)
                    for other in pending.indices { pending[other].steps.append(Step("Put that in place of \(letter)", "Then there's no \(letter) in the other equation.", [MathLine(Self.tidy(pending[other].left), Self.tidy(pending[other].right))])) }
                    values[letter] = [value]
                    waiting.insert((letter, value), at: 0)
                    done = true
                    break search
                }
            }
            if !done { break }
        }
        // "a = 5 − b", once b is known.
        for (letter, before) in waiting { if let value = values[letter]?.first, value.symbols.isEmpty { steps.append(Step("Find \(letter)", "Put what you've found into the equation for \(letter).", [MathLine(parts: [.symbol(letter), before, value])])) } }
        // (A letter still in terms of another isn't known.)
        return (values.filter { $0.value.allSatisfy { $0.symbols.isEmpty } }, Self.once(steps))
    }

    /// Those a letter is allowed to be.
    private func within(_ values: [Expr], _ letter: String) -> [Expr] {
        guard let limit = limits[letter] else { return values }
        limits[letter]?.isUsed = true
        return values.filter { value in value.evaluate().map { $0 >= (limit.low?.double ?? -.infinity) && $0 <= (limit.high?.double ?? .infinity) } ?? false }
    }

    private static func isBase(_ letter: String, _ expr: Expr) -> Bool {
        switch expr {
        case .power(let base, let exponent): return base == .symbol(letter) && exponent.contains("x") || isBase(letter, base)
        case .add(let parts), .multiply(let parts): return parts.contains { isBase(letter, $0) }
        default: return false
        }
    }

    // MARK: The answer

    func answer() throws -> Problem {
        let found = try whole()
        // (A second question, whether it's a maximum, that only a turning point can answer.)
        if notes.saysWhichTurn { guard wanted.count == 1, case .turning? = wanted.first else { throw Stuck() } }
        // (What a letter can be has to have made a difference somewhere, or it was said of something not understood.)
        guard limits.values.allSatisfy(\.isUsed) else { throw Stuck() }
        return found
    }

    private func whole() throws -> Problem {
        guard !wanted.isEmpty, wanted.count <= 3 else { throw Stuck() }
        if wanted.count == 1, case .letters(let letters) = wanted[0] { return try found(letters) }
        // Every other fact has to fit, and gives the letters in what's asked their values.
        var facts = try equalFacts()
        // "Find f(x) when x = 3": said of the letter in what's asked.
        for raw in said where !isCall(raw) { if let (letter, value) = Self.sides(raw), let value = Self.expression(value) { facts.append(Fact(left: .symbol(letter), right: value, steps: [])) } }
        if !facts.isEmpty {
            let (values, steps) = try solve(facts, for: [])
            for (letter, all) in values { guard all.count == 1 else { throw Stuck() }; letterValues[letter] = all[0] }
            lettersUsed = steps
            guard Set(facts.flatMap { $0.left.symbols.union($0.right.symbols) }).subtracting(values.keys).isEmpty else { throw Stuck() }
        }
        if wanted.count == 1 { return try one(wanted[0]) }
        // Two or three things asked for at once, each a number, an equation or a point.
        var parts: [String] = [], steps: [Step] = []
        for each in wanted {
            let problem = try one(each)
            // "Find an expression for fg(x) and hence solve fg(x) = 16."
            if case .solve = each {
                guard let solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty,
                      solution.answers.allSatisfy({ $0.relation == "=" && $0.parts.count == 2 && $0.parts[1].symbols.isEmpty }) else { throw Stuck() }
                parts.append(solution.answers.map { Self.wordless($0.text) }.joined(separator: " or "))
                steps += solution.steps
                continue
            }
            guard case .worded(let question, let answers) = problem.kind, answers.count == 1 else { throw Stuck() }
            if case .completed = each { parts.append(Self.wordless(answers[0].text)); steps += problem.lead; continue }
            parts.append(answers[0].parts.count > 1 ? Self.wordless(answers[0].text) : "\(question) = \(Self.wordless(answers[0].text))")
            steps += problem.lead
        }
        return told("Work out", [MathLine(.symbol(parts.joined(separator: ", ")))], steps)
    }

    /// (A slash in words would be drawn as a fraction.)
    private static func wordless(_ text: String) -> String { text.replacingOccurrences(of: "/", with: "∕") }

    private func check(_ expr: Expr) throws {
        let letters = expr.symbols.subtracting(["x", "y"])
        guard inTermsOf.map({ letters.isSubset(of: $0) }) ?? (letters.count <= 2) else { throw Stuck() }
    }

    private func one(_ wanted: Wanted) throws -> Problem {
        switch wanted {
        case .letters: throw Stuck()
        case .number(let words):
            var (value, steps) = try amount(words)
            try check(value)
            guard value.symbols.isDisjoint(with: ["x", "y"]) else { throw Stuck() }
            var shown = shown(value)
            // (A reciprocal is a fraction turned over, so that's how it's left.)
            if case .flipped = words, notes.places == nil, notes.figures == nil, !notes.asDecimal { shown.line = value }
            if let step = shown.step { steps.append(step) }
            return told(label(words), [MathLine(shown.line)], steps)
        case .points(let words):
            // "crosses the x-axis at A and B": which is which isn't said.
            if !eitherWay.isEmpty {
                let names = Set(words.compactMap { if case .name(let name) = $0 { name } else { nil } })
                guard names == eitherWay || names.isDisjoint(with: eitherWay) else { throw Stuck() }
            }
            let places = try words.map { try place($0) }
            guard notes.places == nil, notes.figures == nil else { throw Stuck() }
            for place in places { try check(place.x); try check(place.y); guard place.x.symbols.union(place.y.symbols).isDisjoint(with: ["x", "y"]) else { throw Stuck() } }
            var isCentre = false; if words.count == 1, case .centre = words[0] { isCentre = true }
            return told(isCentre ? "centre" : "coordinates", [MathLine(.symbol(places.map(Self.written).joined(separator: " and ")))], places.flatMap(\.steps))
        case .coordinates(let axis, let ends):
            let (a, b) = try both(ends), values = [a, b].map { axis == "x" ? $0.x : $0.y }.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
            guard values.allSatisfy({ $0.symbols.isEmpty && $0.evaluate() != nil }), !(axis == "y" && put(values[0] - values[1]).isZero) else { throw Stuck() }
            let steps = (a.steps + b.steps).filter { axis == "y" || $0.title != "Find each y" }, shown = values.map { self.shown($0) }
            return told("\(axis)-coordinates", shown.map { MathLine(.symbol(axis), $0.line) }, steps + shown.compactMap(\.step))
        case .turning(let curve, let least):
            let (point, isLeast) = try turningPoint(curve, least)
            try check(point.x); try check(point.y)
            var problem = told(isLeast == nil || least == nil ? "Turning point" : isLeast! ? "Minimum point" : "Maximum point", [MathLine(.symbol(Self.written(point)))], point.steps)
            if notes.saysWhichTurn { guard let isLeast else { throw Stuck() }; problem = told("Turning point", [MathLine(.symbol("\(Self.written(point)), a \(isLeast ? "minimum" : "maximum")"))], point.steps) }
            problem.note = isLeast.map { $0 ? "It's a minimum: the curve is U-shaped." : "It's a maximum: the curve is an upside-down U." }
            return problem
        case .onAxes(let curve):
            let rule = try rule(curve), roots = try crossings(curve), height = put(rule.substituting("x", with: .zero))
            guard notes.places == nil, notes.figures == nil, height.symbols.isEmpty, height.evaluate() != nil else { throw Stuck() }
            // (Through the origin, both axes are crossed at once.)
            let places = roots.map { "(\(Self.coordinate($0)), 0)" } + (height.isZero ? [] : ["(0, \(Self.coordinate(height)))"])
            return told("Where y = \(Self.wordy(rule)) crosses the axes", [MathLine(.symbol(places.joined(separator: ", ")))],
                        try crossingSteps(curve) + [Step("On the y-axis, x is 0", "", [MathLine(.symbol("y"), height)]).hinted("Put x = 0 in the equation", "Every point on the y-axis has x = 0.")])
        case .completed(let expr): return try completed(expr)
        case .equation(var words):
            // "m = 4, c = −1": the line's gradient and where it crosses the y-axis.
            if facts(of: words)?.isEmpty ?? true, said.count == 2 {
                let given = Dictionary(said.compactMap { Self.sides($0) }, uniquingKeysWith: { a, _ in a })
                if let m = given["m"], let c = given["c"] { words = .facts(LineFacts(gradient: .value(m), yCut: .value(c))) }
            }
            // "Write down the equation of a line parallel to …": any will do but the line itself.
            if let facts = facts(of: words), facts.parallel.count == 1, facts.points.isEmpty, facts.yCut == nil, facts.xCut == nil, facts.equation == nil, facts.perpendicular.isEmpty, notes.form == nil, equalities.isEmpty, said.isEmpty {
                let other = try straight(facts.parallel[0])
                guard case .level(let m) = other.slope, m.symbols.isEmpty, other.cut.symbols.isEmpty else { throw Stuck() }
                let cut = Expr.integer(other.cut.isOne ? 2 : 1), steps = try direction(words).1
                var problem = try equation(Straight(slope: .level(m), cut: cut, steps: steps))
                problem.note = "Any number will do in place of \(Self.wordy(cut)), except \(Self.wordy(other.cut))."
                return problem
            }
            let line = try straight(words)
            try check(line.cut)
            return try equation(line)
        case .rearranged(let equation):
            return try self.equation(try straight(.facts(LineFacts(equation: equation))))
        case .curveEquation(let curve):
            guard let facts = known(curve) else { throw Stuck() }
            if let moved = facts.moved {
                guard moved != Moved() else { throw Stuck() }
                let text = Self.written(moved)
                return told("Equation of the new graph", [MathLine(.symbol("y"), .symbol(text))], [Step("Move the graph", "What changes x goes inside the bracket, what changes y goes outside it.\(moved.a == Rational(1) && moved.b == Rational(1) ? " Inside, right is minus and left is plus." : "")", [MathLine(.symbol("y"), .symbol(text))])])
            }
            if facts.rule == nil {
                let (rule, steps) = try built(facts), out = Self.tidy(rule)
                guard notes.form == nil || Self.isSquareForm(notes.form!) && facts.turning != nil || GraphWords.has(#"^y ?= ?a? ?x\s*(?:\^ ?\(?2\)?|²) ?[+-] ?b ?x ?\+ ?c$"#, notes.form!) else { throw Stuck() }
                let wantsOut = notes.form.map { !Self.isSquareForm($0) } ?? (facts.turning == nil)
                return told("Equation of the curve", [MathLine(.symbol("y"), wantsOut ? out : rule)], steps + [Step(wantsOut ? "Put a in and multiply out" : "Put a in", "It takes the place of a in the curve's equation.", [MathLine(.symbol("y"), wantsOut ? out : rule)])])
            }
            guard curves["new"] != nil, let rule = facts.rule else { throw Stuck() }
            let wantsOut = notes.form.map { GraphWords.has(#"x\s*(?:\^ ?\(?2\)?|²) ?[+-] ?b ?x"#, $0) } ?? false
            guard notes.form == nil || wantsOut || GraphWords.has(#"^y ?= ?m ?x"#, notes.form!) else { throw Stuck() }
            let final = wantsOut ? Self.tidy(rule) : rule
            return told("Equation of the new graph", [MathLine(.symbol("y"), final)], facts.steps + (wantsOut && Format.text(final) != Format.text(rule) ? [Step("Multiply out", "Every part of one bracket times every part of the other. Then collect like terms.", [MathLine(.symbol("y"), final)])] : []))
        case .circleEquation(let key):
            guard let circle = circles[key], circle.equation == nil, notes.form == nil || GraphWords.has(#"x\s*²|x\^2|\(x"#, notes.form!) else { throw Stuck() }
            let middle = try centre(circle, 0), (square, steps) = try radiusSquared(circle)
            guard square.symbols.isEmpty, middle.x.symbols.isEmpty, middle.y.symbols.isEmpty, (square.evaluate() ?? 0) > 0 else { throw Stuck() }
            let left = [("x", middle.x), ("y", middle.y)].map { letter, at in Expr.power(at.isZero ? .symbol(letter) : Simplify.run(.symbol(letter) - at), .two) }
            return told("Equation of the circle", [MathLine(.add(left), square)], steps + [Step("Write the equation", "A circle with centre (a, b) and radius r is (x − a)² + (y − b)² = r².", [MathLine(.add(left), square)])])
        case .symmetry(let curve):
            let (point, _) = try turningPoint(curve, nil)
            return told("Line of symmetry", [MathLine(.symbol("x"), point.x)], point.steps)
        case .roots(let curve, let asPoints):
            let rule = try rule(curve)
            guard rule.symbols == ["x"] else { throw Stuck() }
            if asPoints {
                let roots = try crossings(curve)
                guard notes.places == nil, notes.figures == nil else { throw Stuck() }
                return told("Where y = \(Self.wordy(rule)) crosses the x-axis", [MathLine(.symbol(roots.map { "(\(Self.coordinate($0)), 0)" }.joined(separator: " and ")))],
                            try crossingSteps(curve))
            }
            return try solved(Equation(left: rule, right: .zero), "x", [Step("At a root, y is 0", "", [MathLine(parts: [.symbol("y"), rule, .zero])]).hinted("Make y equal 0", "The roots are where the graph meets the x-axis, and y is 0 there.")])
        case .expression(let raw): return try expression(raw)
        case .inverse(let raw): return try expression(raw)
        case .inverseOf(let body, let letter):
            let (rule, steps) = try Self.turnedRound(Rule(letter: letter, body: body), nil)
            return told("Inverse of y = \(Self.wordy(body))", [MathLine(.symbol("y"), rule)], steps.map { step in
                var step = step
                for index in step.lines.indices where step.lines[index].parts.first == .symbol("inverse") { step.lines[index].parts[0] = .symbol("y") }
                return step
            })
        case .solve(let raw, _):
            guard let (left, right) = Self.sides(raw) else { throw Stuck() }
            var trace: [MathLine] = []
            guard let l = value(left, &trace), let r = value(right, &trace) else { throw Stuck() }
            let equation = Equation(left: Self.neatest(l), right: Self.neatest(r)), letters = l.symbols.union(r.symbols)
            guard letters.count == 1, let letter = letters.first else { throw Stuck() }
            // (What's solved is only on the card if a step says it.)
            let name = Self.name(left), whole = Self.wordy(equation.right), makes = "Make \(isCall(right) ? "them" : "it") equal\(isCall(right) ? "" : " \(whole)")"
            guard isCall(left), !isCall(right), let last = trace.last?.parts.last, Format.text(last) == Format.text(equation.left) else {
                return try solved(equation, letter, [Step("Write out each side", callHow(raw), wholes([left, right]) ?? trace)])
            }
            let equal = MathLine(parts: [.symbol(name), equation.left, equation.right])
            return try solved(equation, letter, trace.count == 1 && GraphWords.has(#"^[a-zA-Z]\([a-zθ]\)$"#, Self.tight(left)) ? [Step("Make \(name)'s rule equal \(whole)", "\(name) is just a name for the rule, so that makes an equation to solve.", [equal])]
                              : [Step("Write out \(name)", callHow(raw), trace), Step(makes, "That makes an equation to solve.", [equal])])
        case .excluded(let name):
            guard let key = name.first, let rule = rules[key] else { throw Stuck() }
            let (_, bottom) = Simplify.numeratorAndDenominator(Simplify.run(Simplify.together(rule.body)))
            guard bottom.contains(rule.letter), !Self.hasRoot(rule.body) else { throw Stuck() }
            return try solved(Equation(left: bottom, right: .zero), rule.letter, [Step("Find what makes the bottom 0", "Nothing can be divided by 0, so that value of \(rule.letter) can't be used.", [MathLine(parts: [.symbol("bottom"), bottom, .zero])])])
        case .range(let name): return try range(name)
        case .transformation(let from, let to): return try transformation(from, to)
        case .check(let claim): return try verdict(claim)
        }
    }

    /// Everything f(x) can be: a straight line between its ends, or a quadratic from its turning point.
    private func range(_ name: Character) throws -> Problem {
        guard let rule = rules[name], let form = PolynomialForm(Self.tidy(rule.body), in: rule.letter), rule.body.symbols == [rule.letter], (1...2).contains(form.degree), limits[rule.letter] == nil else { throw Stuck() }
        let called = "\(name)(\(rule.letter))"
        /// An end of the range: where it is, and whether it's reached.
        typealias End = (value: Expr, isIn: Bool)
        var ends: [End] = [], steps: [Step] = []
        if rule.low != nil || rule.high != nil {
            guard let found = GraphWords.groups("^(?:([^<>≤≥]+)([<≤]))?\(rule.letter)(?:([<≤>≥])([^<>≤≥]+))?$", in: rule.written) else { throw Stuck() }
            var given: [(String, Bool)] = []
            if !found[1].isEmpty { given.append((found[1], found[2] == "≤")) }
            if !found[3].isEmpty { given.append((found[4], "≤≥".contains(found[3]))) }
            for (raw, isIn) in given {
                guard let at = Self.expression(raw), at.symbols.isEmpty else { throw Stuck() }
                let value = put(rule.body.substituting(rule.letter, with: at))
                ends.append((value, isIn))
                steps.append(Step("Find \(name)(\(Self.coordinate(at)))", "Put it in place of \(rule.letter) in the rule. It's one end of what \(rule.letter) can be.", [MathLine(.symbol("\(name)(\(Self.coordinate(at)))"), value)]))
            }
        }
        func size(_ end: End) -> Double { end.value.evaluate() ?? 0 }
        var low: End?, high: End?
        if form.degree == 1 {
            guard let slope = form.coefficient(1).evaluate(), !ends.isEmpty else { throw Stuck() }
            if ends.count == 2 { (low, high) = size(ends[0]) < size(ends[1]) ? (ends[0], ends[1]) : (ends[1], ends[0]) }
            else if (rule.low != nil) == (slope > 0) { low = ends[0] } else { high = ends[0] }
        } else {
            guard let (a, p, q, more) = Self.completed(rule.body.substituting(rule.letter, with: .symbol("x"))), let up = a.evaluate().map({ $0 > 0 }), let turn = p.evaluate() else { throw Stuck() }
            let isBetween = turn >= (rule.low?.double ?? -.infinity) && turn <= (rule.high?.double ?? .infinity)
            // (Right on an end that's left out: nothing reaches it.)
            if isBetween, let on = [rule.low, rule.high].compactMap({ $0?.double }).first(where: { abs($0 - turn) < 1e-12 }), let end = ends.first(where: { abs(size($0) - (q.evaluate() ?? 0)) < 1e-12 }), !end.isIn { _ = on; throw Stuck() }
            if isBetween { steps = more + [Step("See where it turns", "\(up ? "Its least" : "Its greatest") value is \(Self.coordinate(q)), when \(rule.letter) = \(Self.coordinate(p)).", []).hinted(nil, "The turning point is as \(up ? "low" : "high") as the graph goes, so its height is an end of the range.")] + steps }
            let isOpen = rule.low == nil || rule.high == nil
            let edges = ends.sorted { size($0) < size($1) }
            if up {
                low = isBetween ? (q, true) : edges.first
                high = isOpen ? nil : edges.last
            } else {
                high = isBetween ? (q, true) : edges.last
                low = isOpen ? nil : edges.first
            }
            if ends.count == 2, abs(size(ends[0]) - size(ends[1])) < 1e-12, ends[0].isIn != ends[1].isIn { throw Stuck() }
        }
        let answer: String
        switch (low, high) {
        case (let low?, let high?): answer = "\(Self.coordinate(low.value)) \(low.isIn ? "≤" : "<") \(called) \(high.isIn ? "≤" : "<") \(Self.coordinate(high.value))"
        case (let low?, nil): answer = "\(called) \(low.isIn ? "≥" : ">") \(Self.coordinate(low.value))"
        case (nil, let high?): answer = "\(called) \(high.isIn ? "≤" : "<") \(Self.coordinate(high.value))"
        default: throw Stuck()
        }
        steps.append(Step("Write down everything \(called) can be", low != nil && high != nil ? "From the lowest value to the highest. Use < at an end that isn't reached." : "The graph carries on for ever \(low != nil ? "up" : "down") from there, so there's only one end.", [MathLine(.symbol(answer))]))
        return told("Range of \(name)", [MathLine(.symbol(answer))], steps)
    }

    private static func hasRoot(_ expr: Expr) -> Bool {
        switch expr {
        case .power(let base, let exponent): return exponent.number?.rational?.isInteger != true || hasRoot(base)
        case .add(let parts), .multiply(let parts): return parts.contains(where: hasRoot)
        case .function: return true
        default: return false
        }
    }

    private func label(_ words: NumberWords) -> String {
        switch words {
        case .gradient: return "gradient"
        case .yCut, .curveCut: return "y-intercept"
        case .xCut: return "x-intercept"
        case .distance(.two(.name(let a), .name(let b))): return a + b
        case .distance: return "distance"
        case .across: return "x-coordinate"
        case .up: return "y-coordinate"
        case .best(_, let least): return least ? "Least value" : "Greatest value"
        case .triangle, .corner: return "area"
        case .radius: return "radius"
        case .disc(_, let isArea): return isArea ? "area" : "circumference"
        case .flipped(_, let negative): return negative ? "Negative reciprocal" : "Reciprocal"
        case .value(let raw): return Self.name(raw)
        default: return "value"
        }
    }

    /// The equation of a line, in the form asked for.
    private func equation(_ line: Straight) throws -> Problem {
        let x = Expr.symbol("x"), y = Expr.symbol("y")
        let form = notes.form.map { Self.tight($0).lowercased().replacingOccurrences(of: "form", with: "") }
        guard case .level(let m) = line.slope else {
            guard form == nil || form == "x=a" || form == "x=k" else { throw Stuck() }
            return told("Equation of the line", [MathLine(x, line.cut)], line.steps + [Step("Write the equation", "Every point on it has the same x-coordinate.", [MathLine(x, line.cut)])])
        }
        // The x term first, as in y = mx + c, even where it's the negative one.
        let mx = Simplify.run(m * x), right: Expr = m.isZero ? line.cut : line.cut.isZero ? mx : .add([mx, line.cut])
        let plain = Step("Write the equation", "Put m and c into y = mx + c.", [MathLine(y, right)])
        guard let form, !GraphWords.has(#"^y=[a-z]x\+[a-z]$"#, form) else { return told("Equation of the line", [MathLine(y, right)], line.steps + [plain]) }
        // ay = bx + c, in whole numbers.
        if GraphWords.has(#"^[a-z]y=[a-z]x\+[a-z]$"#, form) {
            guard let gradient = m.number?.rational, let cut = line.cut.number?.rational, let scale = Rational.lcm(gradient.denominator, cut.denominator),
                  let p = (gradient * Rational(scale))?.numerator, let q = (cut * Rational(scale))?.numerator else { throw Stuck() }
            let answer = MathLine(Self.ordered([(scale, "y")]), Self.ordered([(p, "x"), (q, "")]))
            return told("Equation of the line", [answer], line.steps + [plain] + (scale == 1 ? [] : [Step("Write it with whole numbers", "Multiply everything by \(scale).", [answer]).hinted(nil, "Multiply every term by a number that gets rid of the fractions.")]))
        }
        // ax + by + c = 0, ax + by = c or ay + bx = c, in whole numbers.
        guard let shape = GraphWords.groups(#"^[a-z]([xy])[+-][a-z]([xy])(?:[+-][a-z]=(0)|=([a-z])|=(0))$"#, in: form), shape[1] != shape[2], shape[5].isEmpty || line.cut.isZero, let gradient = m.number?.rational, let cut = line.cut.number?.rational,
              let scale = Rational.lcm(gradient.denominator, cut.denominator), let p = (gradient * Rational(scale))?.numerator, let q = (cut * Rational(scale))?.numerator else { throw Stuck() }
        // scale·y = px + q, so px − scale·y + q = 0, with the first number positive.
        let shared = max(Rational.gcd(Rational.gcd(abs(p), scale), abs(q)), 1), startsWithX = shape[1] == "x", allTogether = !shape[3].isEmpty
        let flip = startsWithX ? (p < 0 ? -1 : 1) : -1
        let a = flip * p / shared, b = -flip * scale / shared, c = flip * q / shared
        let terms = Self.ordered((startsWithX ? [(a, "x"), (b, "y")] : [(b, "y"), (a, "x")]) + (allTogether ? [(c, "")] : []))
        let answer = MathLine(terms, .integer(allTogether ? 0 : -c))
        return told("Equation of the line", [answer], line.steps + [plain, Step("Write it with whole numbers", "\(scale == 1 ? "" : "Multiply everything by \(scale). ")\(allTogether ? "Get everything on one side, with 0 on the other." : "Get the x and y terms on the same side.")", [answer])
            .hinted(nil, "\(scale == 1 ? "" : "Multiply every term by the bottom of the fraction. ")\(allTogether ? "Get everything on one side, with 0 on the other." : "Get the x and y terms on the same side.")")])
    }

    /// 3x − 4y + 5, in that order.
    private static func ordered(_ terms: [(Int, String)]) -> Expr {
        let parts = terms.filter { $0.0 != 0 }.map { number, letter -> Expr in letter.isEmpty ? .integer(number) : (number == 1 ? .symbol(letter) : .multiply([.integer(number), .symbol(letter)])) }
        return parts.count == 1 ? parts[0] : .add(parts)
    }

    /// An equation solved, with only the answers that were asked for.
    private func solved(_ equation: Equation, _ letter: String, _ lead: [Step]) throws -> Problem {
        var problem = Problem(kind: .solve([equation], unknowns: [letter]), text: "", usesDecimals: notes.usesDecimals)
        problem.lead = lettersUsed + Self.once(lead)
        guard let solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty else { throw Stuck() }
        let isRounded = notes.places != nil || notes.figures != nil
        let rule = rules.count == 1 ? rules.values.first : nil, isLimited = rule?.low != nil || rule?.high != nil
        guard sign != 0 || isRounded || isLimited || limits[letter] != nil || notes.usesDecimals || notes.asDecimal || notes.positive.contains(letter) || notes.negative.contains(letter) else {
            guard solution.answers.allSatisfy({ $0.relation == "=" }) else { throw Stuck() }
            return problem
        }
        var values = solution.answers.compactMap { $0.parts.last }
        if sign > 0 || notes.positive.contains(letter) { values = values.filter { ($0.evaluate() ?? -1) > 0 } }
        if sign < 0 || notes.negative.contains(letter) { values = values.filter { ($0.evaluate() ?? 1) < 0 } }
        if isLimited { values = values.filter { value in value.evaluate().map { $0 >= (rule?.low?.double ?? -.infinity) && $0 <= (rule?.high?.double ?? .infinity) } ?? false } }
        values = within(values, letter)
        guard !values.isEmpty else { throw Stuck() }
        let shown = values.map { self.shown($0) }
        return told("Solve for \(letter)", shown.map { MathLine(.symbol(letter), $0.line) }, solution.steps + shown.compactMap(\.step))
    }

    /// a(x + b)² + c, or a − (x + b)² where that's the form.
    private func completed(_ expr: Expr, _ lead: [Step] = []) throws -> Problem {
        guard let form = notes.form.map(Self.tight), let (a, p, q, _) = Self.completed(expr) else { throw Stuck() }
        let x = Expr.symbol("x"), square = Expr.power(p.isZero ? x : Simplify.run(x - p), .two), isTurned = GraphWords.has(#"^[a-z]-"#, form)
        // A form with nothing in front of its bracket only fits x² on its own.
        guard isTurned ? (Simplify.run(-a).isOne || GraphWords.has(#"^[a-z]-[a-z]"#, form)) : (a.isOne || GraphWords.has(#"^[a-z]\("#, form)), !isTurned || (a.evaluate() ?? 0) < 0 else { throw Stuck() }
        let answer: Expr = isTurned ? .add([q, a * square]) : .add([a.isOne ? square : a * square] + (q.isZero ? [] : [q]))
        var steps = lead
        if !a.isOne { steps.append(Step("Take \(Self.wordy(a)) out of the x terms", "Divide the x² term and the x term by it, and leave the number on its own outside.", [MathLine(a * Self.tidy((expr - Self.tidy(expr.substituting("x", with: .zero))) / a) + Self.tidy(expr.substituting("x", with: .zero)))])) }
        steps.append(Step("Complete the square", "Half the number in front of x goes in the bracket. Then take away what squaring it adds.", [MathLine(expr, answer)]))
        return told("Complete the square", [MathLine(answer)], steps)
    }

    /// fg(x), f(2) + f(5), f⁻¹(x).
    private func expression(_ raw: String) throws -> Problem {
        if let form = notes.form {
            // f⁻¹(x) as (x + a)/b, (ax + b)/c or ax + b.
            if let found = GraphWords.groups(#"^([a-zA-Z]) ?(?:⁻¹|\^ ?\(? ?-1 ?\)?) ?\( ?x ?\)$"#, in: raw), let name = found[1].first {
                let (back, steps) = try inverse(name), x = Expr.symbol("x"), shape = Self.tight(form)
                guard let line = PolynomialForm(Self.tidy(back), in: "x"), line.degree == 1, let m = line.coefficient(1).number?.rational, let c = line.coefficient(0).number?.rational, !c.isZero else { throw Stuck() }
                var top = Expr.zero, bottom = Rational(1)
                if GraphWords.has(#"^\(?x[+-][a-z]\)?/[a-z]$"#, shape), let b = Rational(1) / m, let a = c / m { top = .add([x, .number(.exact(a))]); bottom = b }
                else if GraphWords.has(#"^\(?[a-z]x[+-][a-z]\)?/[a-z]$"#, shape), let many = Rational.lcm(m.denominator, c.denominator), let p = m * Rational(many), let q = c * Rational(many) {
                    top = .add([p == Rational(1) ? x : .multiply([.number(.exact(p)), x]), .number(.exact(q))]); bottom = Rational(many)
                } else if GraphWords.has(#"^[a-z]x[+-][a-z]$"#, shape) { top = Self.tidy(back) } else { throw Stuck() }
                guard bottom.isInteger || bottom.denominator == 1 else { throw Stuck() }
                let called = Self.name(raw), answer = bottom == Rational(1) ? top : Expr.multiply([top, .power(.number(.exact(bottom)), .minusOne)])
                var all = steps
                if !all.isEmpty, let last = all[all.count - 1].lines.last?.parts.last, Format.text(last) != Format.text(answer) { all.append(Step("Write it in the form asked for", "Set yours out like the question's, so every letter has a number to match.", [MathLine(.symbol(called), answer)])) }
                return told(called, [MathLine(.symbol(called), answer)], all)
            }
            var trace: [MathLine] = []
            guard let result = value(raw, &trace).map({ Self.tidy($0) }), result.symbols == ["x"], let polynomial = PolynomialForm(result, in: "x") else { throw Stuck() }
            if Self.isSquareForm(form) { return try completed(result, [Step("Use the rule", callHow(raw), trace)]) }
            // ax² + bx + c, as many terms as it turns out to have.
            guard GraphWords.has(#"^[a-z]?x(?:²|\^2)(?:[+-][a-z]x)?(?:[+-][a-z])?$|^[a-z]x[+-][a-z]$"#, Self.tight(form)), polynomial.degree == (GraphWords.has("²|\\^2", form) ? 2 : 1),
                  polynomial.coefficients.count <= Self.tight(form).filter({ "+-".contains($0) }).count + 1 else { throw Stuck() }
            return told(Self.name(raw), [MathLine(.symbol(Self.name(raw)), result)], [Step("Put what's in the bracket in place of the letter, then multiply out", "", trace).hinted("Put the bracket in place of the letter", callHow(raw) + " Then multiply out and collect like terms.")])
        }
        // "fg(6) - 4": more likely one of the answers to choose from, −4, read as part of the sum.
        guard !GraphWords.has(#"^[a-zA-Z]{1,3} ?\([^()]*\) ?- ?\d+$"#, raw) else { throw Stuck() }
        let called = Self.name(raw)
        // The whole of it is one function turned round: how that's done is the answer's working.
        if let found = GraphWords.groups(#"^([a-zA-Z]) ?(?:⁻¹|\^ ?\(? ?-1 ?\)?) ?\( ?([a-zθ]) ?\)$"#, in: raw), let name = found[1].first, let rule = rules[name] {
            guard rule.letter == found[2] else { throw Stuck() }
            let (back, steps) = try inverse(name)
            try check(back.substituting(rule.letter, with: .symbol("x")))
            return told(called, [MathLine(.symbol(called), back)], steps)
        }
        var trace: [MathLine] = []
        guard var result = value(raw, &trace) else { throw Stuck() }
        for (letter, value) in letterValues { result = result.substituting(letter, with: value) }
        result = Self.neatest(result)
        guard result.symbols.isEmpty || inTermsOf != nil || result.symbols.count <= 2 else { throw Stuck() }
        let calls = GraphWords.every(#"[a-zA-Z]{2,}\("#, in: Self.tight(raw)).count
        var steps = [Step(calls > 0 ? "Work from the inside out" : "Use the rule", calls > 0 ? "The function nearest the bracket goes first." : "Put what's in the bracket in place of the letter.", trace)]
        let composites = GraphWords.every(#"[a-zA-Z]{2,}\([^()]*\)"#, in: Self.tight(raw)).map { $0[0] }
        if composites.count > 1, let lines = wholes(composites) { steps[0].lines = lines }
        let isSingle = trace.last?.parts.last.map { Format.text($0) == Format.text(result) } ?? false
        if !isSingle { steps.append(Step("Put them together", "Do what the question does with the values you've found.", [MathLine(result)])) }
        guard result.symbols.isEmpty else {
            return told(called, [MathLine(.symbol(called), result)], steps)
        }
        guard result.evaluate() != nil else { throw Stuck() }
        let shown = shown(result)
        if let step = shown.step { steps.append(step) }
        return told(called, [MathLine(shown.line)], steps)
    }

    /// The letters asked for.
    private func found(_ letters: [String]) throws -> Problem {
        var facts = try equalFacts()
        var given: [String: Expr] = [:]
        for raw in said where !isCall(raw) { if let (letter, value) = Self.sides(raw), let value = Self.expression(value) { given[letter] = value } }
        // "Find y when x = 4", on a line or a curve that's given.
        if letters.count == 1, given.count == 1, let (letter, value) = given.first, Set([letters[0], letter]) == ["x", "y"], facts.isEmpty {
            let equations = lines.values.compactMap(\.equation) + curves.values.compactMap(\.rule).map { Equation(left: .symbol("y"), right: $0) }
            guard equations.count == 1 else { throw Stuck() }
            let filled = Equation(left: equations[0].left.substituting(letter, with: value), right: equations[0].right.substituting(letter, with: value))
            guard filled.left.symbols.union(filled.right.symbols) == [letters[0]] else { throw Stuck() }
            return try solved(filled, letters[0], [Step("Put \(letter) = \(Self.wordy(value)) in", "Then there's only \(letters[0]) left to find.", [MathLine(filled.left, filled.right)])])
        }
        // "y = 3x + c passes through (2, 1). Work out the value of y when x = −1": c first, then the same again.
        if letters.count == 1, given.count == 1, let (letter, value) = given.first, Set([letters[0], letter]) == ["x", "y"], !facts.isEmpty {
            let equations = lines.values.compactMap(\.equation) + curves.values.compactMap(\.rule).map { Equation(left: .symbol("y"), right: $0) }
            guard equations.count == 1, inTermsOf == nil else { throw Stuck() }
            let (values, steps) = try solve(facts, for: [])
            guard Set(facts.flatMap { $0.left.symbols.union($0.right.symbols) }) == Set(values.keys), values.values.allSatisfy({ $0.count == 1 }), !values.keys.contains("x"), !values.keys.contains("y") else { throw Stuck() }
            for (name, all) in values { letterValues[name] = all[0] }
            let whole = Equation(left: put(equations[0].left), right: put(equations[0].right))
            let filled = Equation(left: whole.left.substituting(letter, with: value), right: whole.right.substituting(letter, with: value))
            guard filled.left.symbols.union(filled.right.symbols) == [letters[0]] else { throw Stuck() }
            return try solved(filled, letters[0], steps + [Step("Put \(letter) = \(Self.wordy(value)) in \(MathLine(whole.left, whole.right).text)", "Then there's only \(letters[0]) left to find.", [MathLine(filled.left, filled.right)])])
        }
        // "Write 3y = 6x + 9 in the form y = mx + c. Write down m and c."
        for (letter, value) in given { facts.append(Fact(left: .symbol(letter), right: value, steps: [])) }
        guard !facts.isEmpty else { throw Stuck() }
        if let inTermsOf { return try rearranged(facts, letters, inTermsOf) }
        let (values, steps) = try solve(facts, for: letters)
        guard letters.allSatisfy({ values[$0] != nil }) else { throw Stuck() }
        if letters.count == 1, let all = values[letters[0]] {
            let shown = all.map { self.shown($0) }
            return told("Find \(letters[0])", shown.map { MathLine(.symbol(letters[0]), $0.line) }, steps + shown.compactMap(\.step))
        }
        guard letters.allSatisfy({ values[$0]!.count == 1 }) else { throw Stuck() }
        return told("Find \(letters.joined(separator: " and "))", [MathLine(.symbol(letters.map { "\($0) = \(Self.wordy(shown(values[$0]![0]).line))" }.joined(separator: ", ")))], steps)
    }

    /// One letter in terms of others.
    private func rearranged(_ facts: [Fact], _ letters: [String], _ others: Set<String>) throws -> Problem {
        let live = facts.filter { !Self.tidy(Simplify.run(Simplify.together($0.left - $0.right))).isZero }
        guard letters.count == 1, live.count == 1, notes.places == nil, notes.figures == nil, live[0].left.symbols.union(live[0].right.symbols) == others.union(letters) else { throw Stuck() }
        // (A gradient made of the letters, (b − 4)/(a − 3) = 2/3: multiplied up, nothing is left dividing by a letter that needn't be.)
        var gap = live[0].left - live[0].right, isDivided = false
        for _ in 0..<3 {
            let (top, bottom) = Simplify.numeratorAndDenominator(Simplify.together(gap))
            if bottom.symbols.isEmpty { break }
            gap = Simplify.expand(top); isDivided = true
        }
        if others.count == 1, let other = others.first, isDivided, let form = PolynomialForm(Simplify.expand(gap), in: letters[0]), form.degree == 1 {
            let value = Simplify.cancel(Simplify.expand(-form.coefficient(0)), Simplify.expand(form.coefficient(1)))
            if PolynomialForm(value, in: other) != nil, value.symbols == others {
                let tidied = Self.tidy(value)
                return told("Find \(letters[0])", [MathLine(.symbol(letters[0]), tidied)], live[0].steps + [Step("Multiply out and make \(letters[0]) the subject", "Multiply both sides by the bottoms, then get \(letters[0]) on its own.", [MathLine(.symbol(letters[0]), tidied)])])
            }
        }
        let problem = Problem(kind: .solve([Equation(left: live[0].left, right: live[0].right)], unknowns: letters), text: "", usesDecimals: false)
        guard let solution = Engine.solve(problem, angles: .degrees), solution.answers.count == 1, solution.answers[0].relation == "=", let value = solution.answers[0].parts.last, value.symbols == others else { throw Stuck() }
        return told("Find \(letters[0])", [MathLine(.symbol(letters[0]), value)], live[0].steps + solution.steps.filter { $0.title != "Check" })
    }

    static func written(_ moved: Moved) -> String {
        func text(_ value: Rational) -> String { wordy(.number(.exact(value))) }
        func signed(_ value: Rational) -> String { value.isZero ? "" : value.numerator < 0 ? " − \(text(value.negated))" : " + \(text(value))" }
        let inside = (moved.b == Rational(1) ? "x" : moved.b == Rational(-1) ? "−x" : "\(text(moved.b))x") + signed(moved.c)
        return (moved.a == Rational(1) ? "" : moved.a == Rational(-1) ? "−" : text(moved.a)) + "f(\(inside))" + signed(moved.d)
    }

    // MARK: Yes or no

    private func verdict(_ claim: Claim) throws -> Problem {
        let isShowing = isShown
        func said(_ holds: Bool, _ question: String, _ steps: [Step], _ yes: String, _ no: String, _ decide: (title: String, how: String?)) throws -> Problem {
            // (The card asks for the decision, and doesn't make it.)
            let last = Step(holds ? yes : no).hinted(decide.title, decide.how)
            // "Show that …" is never false: something was misread. ("Explain why it doesn't …" is the same the other way round.)
            guard holds != isDenied || !isShowing else { throw Stuck() }
            if notes.isTrueOrFalse { return told(question, [MathLine(.symbol(holds != isDenied ? "True" : "False"))], steps + [last]) }
            if isDenied { return told(question, [MathLine(.symbol(isShowing ? no : holds ? "No" : "Yes"))], steps + [last]) }
            return told(question, [MathLine(.symbol(isShowing ? yes : holds ? "Yes" : "No"))], steps + [last])
        }
        switch claim {
        case .at(let words, let x, let y):
            let found = try place(words), claimed = Point(x: x, y: y)
            guard [found.x, found.y, x, y].allSatisfy(\.symbols.isEmpty) else { throw Stuck() }
            let holds = put(found.x - x).isZero && put(found.y - y).isZero
            return try said(holds, "Is it \(Self.written(claimed))?", found.steps, "It's \(Self.written(found))", "It's \(Self.written(found)), not \(Self.written(claimed))", ("Compare it with the point in the question", "Both coordinates have to match."))
        case .equal(let one, let other):
            let (a, first) = try amount(one), (b, second) = try amount(other), name = label(one)
            guard a.symbols.isEmpty, b.symbols.isEmpty, notes.places == nil, notes.figures == nil, let x = a.evaluate(), let y = b.evaluate() else { throw Stuck() }
            return try said(abs(x - y) < 1e-9, "Is the \(name) \(Self.wordy(b))?", first + second, "The \(name) is \(Self.wordy(a))", "The \(name) is \(Self.wordy(a)), not \(Self.wordy(b))", ("Compare it with what the question says", "They have to be exactly the same."))
        case .row(let words):
            let places = try words.map { try place($0) }
            var steps: [Step] = [], slopes: [Slope] = []
            for next in places.dropFirst() { let (slope, working) = try risen(places[0], next); slopes.append(slope); steps += working }
            let holds = try slopes.dropFirst().allSatisfy { other in
                switch (slopes[0], other) {
                case (.level(let m), .level(let n)): guard m.symbols.isEmpty, n.symbols.isEmpty else { throw Stuck() }; return put(m - n).isZero
                case (.upright, .upright): return true
                default: return false
                }
            }
            return try said(holds, "Are they on one line?", steps, "The gradients are the same, so they're all on one straight line", "The gradients are different, so they aren't on one straight line", ("Compare the gradients", "On one straight line, the gradient is the same between any two points."))
        case .isosceles(let words):
            let p = try words.map { try place($0) }
            var steps: [Step] = [], squares: [Expr] = []
            for (a, b) in [(0, 1), (1, 2), (2, 0)] {
                let across = put(p[b].x - p[a].x), up = put(p[b].y - p[a].y), square = put(across * across + up * up)
                guard square.symbols.isEmpty else { throw Stuck() }
                squares.append(square)
                steps.append(Step("Find the length from \(Self.written(p[a])) to \(Self.written(p[b]))", "Pythagoras: square how far across and how far up.", [MathLine(.symbol("length²"), .power(across, .two) + .power(up, .two), square)]))
            }
            return try said(Set(squares.map { Format.text($0) }).count < 3, "Is it isosceles?", steps, "Two sides are the same length, so it's isosceles", "No two sides are the same length, so it isn't isosceles", ("Compare the three lengths", "An isosceles triangle has two sides the same."))
        case .rightAngled(let words):
            let p = try words.map { try place($0) }
            var steps: [Step] = [], slopes: [Slope] = []
            for (a, b) in [(0, 1), (1, 2), (2, 0)] { let (slope, working) = try risen(p[a], p[b]); slopes.append(slope); steps += working }
            var pair: MathLine?, holds = false
            for (a, b) in [(0, 1), (1, 2), (2, 0)] {
                switch (slopes[a], slopes[b]) {
                case (.level(let m), .level(let n)):
                    guard m.symbols.isEmpty, n.symbols.isEmpty else { throw Stuck() }
                    if put(m * n + .one).isZero { holds = true; pair = MathLine(.multiply([m, n]), .minusOne) }
                case (.upright, .level(let m)), (.level(let m), .upright): if m.isZero { holds = true }
                default: break
                }
            }
            if let pair { steps.append(Step("Multiply two of them", "Perpendicular gradients multiply to −1.", [pair]).hinted("Multiply the gradients in pairs", "Look for a pair that multiplies to −1.")) }
            return try said(holds, "Is it right-angled?", steps, "Two sides are perpendicular, so it's right-angled", "No two sides are perpendicular, so it isn't right-angled", ("See whether two sides are perpendicular", "Perpendicular gradients multiply to −1. A level side and an upright one are perpendicular too."))
        case .inCircle(let words, let where_, let isAsked):
            guard circles.count == 1, let circle = circles.values.first else { throw Stuck() }
            let point = try place(words), middle = try centre(circle, 0), (square, steps) = try radiusSquared(circle)
            let across = put(point.x - middle.x), up = put(point.y - middle.y), distance = put(across * across + up * up)
            guard let d = distance.evaluate(), let r = square.evaluate(), distance.symbols.isEmpty, square.symbols.isEmpty else { throw Stuck() }
            let isOn = put(distance - square).isZero, side = isOn ? "on" : d < r ? "inside" : "outside"
            let step = Step("Compare its distance from the centre with the radius", "Square how far across and how far up it is, and add. That's its distance squared, to put beside r².", [MathLine(.power(across, .two) + .power(up, .two), distance), MathLine(.power(.symbol("r"), .two), square)])
            let answer = "\(Self.written(point)) is \(side) the circle", decide: (title: String, how: String?) = ("See which is bigger", "Nearer than the radius is inside, and further is outside. The same is on the circle.")
            if isAsked { return told("Where is \(Self.written(point))?", [MathLine(.symbol(side == "on" ? "On the circle" : side == "inside" ? "Inside" : "Outside"))], point.steps + steps + [step, Step(answer).hinted(decide.0, decide.1)]) }
            return try said(side == where_, "Is \(Self.written(point)) \(where_) the circle?", point.steps + steps + [step], answer, answer, decide)
        case .touches(let pair):
            let (value, steps, all) = try meetingCount(pair)
            guard value.symbols.isEmpty, let (a, p, _, _) = Self.completed(all) else { throw Stuck() }
            let square = Expr.power(p.isZero ? .symbol("x") : Simplify.run(.symbol("x") - p), .two)
            let last = value.isZero ? Step("Factorise", "It's a square, so there's only one solution: x = \(Self.coordinate(p)).", [MathLine(a.isOne ? square : .multiply([a, square]), .zero)]).hinted(nil, "If both brackets are the same, there's only one solution.")
                : Step("See how many solutions there are", "b² − 4ac isn't 0, so there isn't exactly one.").hinted(nil, Self.countHow)
            return try said(value.isZero, "Do they meet only once?", (value.isZero ? steps.dropLast() : steps) + [last], "They have exactly one point in common", "They don't have exactly one point in common", ("Say how many points they share", "Each solution is a place where they meet."))
        case .misses(let pair):
            let (value, steps, _) = try meetingCount(pair)
            guard value.symbols.isEmpty, let size = value.evaluate() else { throw Stuck() }
            let last = Step("See how many solutions there are", size < 0 ? "b² − 4ac is less than 0, so there are none: they never meet." : "b² − 4ac isn't less than 0, so there's a solution: they meet.").hinted(nil, Self.countHow)
            let decide: (title: String, how: String?) = ("Say whether they meet", "Each solution is a place where they do.")
            // ("Does the line meet the curve?" is asked the other way round.)
            return showing ? try said(size < 0, "Do they miss each other?", steps + [last], "They never meet", "They meet", decide) : try said(size >= 0, "Do they meet?", steps + [last], "They meet", "They never meet", decide)
        case .meetsTwice(let pair):
            let (value, steps, _) = try meetingCount(pair)
            guard value.symbols.isEmpty, let size = value.evaluate() else { throw Stuck() }
            return try said(size > 0, "Do they meet twice?", steps + [Step("See how many solutions there are", size > 0 ? "b² − 4ac is more than 0, so there are two." : "b² − 4ac isn't more than 0, so there aren't two.").hinted(nil, Self.countHow)], "They meet at two points", "They don't meet at two points", ("Say how many points they share", "Each solution is a place where they meet."))
        case .crosses(let curve):
            let (count, steps) = try number(ofRoots: curve)
            return try said(count > 0, "Does it cross the x-axis?", steps, "It meets the x-axis", "It doesn't meet the x-axis", ("Say whether it reaches the x-axis", nil))
        case .on(let words, let line):
            let point = try place(words)
            guard let facts = facts(of: line) else { throw Stuck() }
            let equation: Equation
            var lead: [Step] = point.steps
            if let given = facts.equation { equation = given } else {
                let found = try straight(line)
                lead += found.steps
                if case .level(let m) = found.slope { equation = Equation(left: .symbol("y"), right: Simplify.run(m * .symbol("x") + found.cut)) } else { equation = Equation(left: .symbol("x"), right: found.cut) }
            }
            return try fits(point, equation, lead, "line", said)
        case .onCurve(let words, let curve):
            let rule = try rule(curve)
            return try fits(try place(words), Equation(left: .symbol("y"), right: rule), [], "curve", said)
        case .meet(let a, let b):
            let one = try straight(a), two = try straight(b)
            guard case .level(let m) = one.slope, case .level(let n) = two.slope, m.symbols.isEmpty, n.symbols.isEmpty, one.cut.symbols.isEmpty, two.cut.symbols.isEmpty else { throw Stuck() }
            let isParallel = put(m - n).isZero
            // (Two ways of writing one line meet all the way along.)
            guard !(isParallel && put(one.cut - two.cut).isZero) else { throw Stuck() }
            return try said(!isParallel, "Do they meet?", one.steps + two.steps + [Step("Compare the gradients", "Lines with the same gradient are parallel, so they never meet. Any other two lines do.", [MathLine(m, n, relation: isParallel ? "=" : "≠")])],
                            "The lines meet", "The lines are parallel, so they never meet", ("Say whether they meet", nil))
        case .parallel(let a, let b), .perpendicular(let a, let b):
            let (one, first) = try direction(a), (two, second) = try direction(b)
            var isParallel = false; if case .parallel = claim { isParallel = true }
            var steps = first + second, holds: Bool
            switch (one, two) {
            case (.level(let m), .level(let n)):
                guard m.symbols.isEmpty, n.symbols.isEmpty else { throw Stuck() }
                holds = isParallel ? put(m - n).isZero : put(m * n + .one).isZero
                steps.append(Step("Compare the gradients", isParallel ? "Parallel lines have the same gradient." : "Perpendicular gradients multiply to −1.", isParallel ? [MathLine(m, n, relation: holds ? "=" : "≠")] : [MathLine(m * n, put(m * n))]))
            case (.upright, .upright): holds = isParallel
            case (.upright, .level(let m)), (.level(let m), .upright): holds = !isParallel && m.isZero
            }
            let word = isParallel ? "parallel" : "perpendicular"
            return try said(holds, "Are they \(word)?", steps, "The lines are \(word)", "The lines aren't \(word)", ("Say whether they're \(word)", nil))
        case .same(let left, let right):
            var trace: [MathLine] = []
            guard let l = value(left, &trace), let r = value(right, &trace) else { throw Stuck() }
            let holds = Simplify.run(Simplify.together(l - r)).isZero || Self.tidy(l - r).isZero
            let text = "\(Self.name(left)) = \(Self.name(right))", raw = left + " = " + right
            return try said(holds, "Is \(text)?", [Step("Work out each side", callHow(raw), wholes([left, right]) ?? trace)], text, "\(Self.name(left)) isn't the same as \(Self.name(right))", ("See whether the two sides are the same", "Multiply out and collect like terms, so they can be compared."))
        }
    }

    private var isShown: Bool { showing }

    private func fits(_ point: Point, _ equation: Equation, _ lead: [Step], _ kind: String, _ said: (Bool, String, [Step], String, String, (title: String, how: String?)) throws -> Problem) throws -> Problem {
        let left = equation.left.substituting("x", with: point.x).substituting("y", with: point.y), right = equation.right.substituting("x", with: point.x).substituting("y", with: point.y)
        guard left.symbols.isEmpty, right.symbols.isEmpty else { throw Stuck() }
        let holds = put(left - right).isZero
        let step = Step("Put the point in the equation", "x = \(Self.coordinate(point.x)) and y = \(Self.coordinate(point.y)). The two sides \(holds ? "come out the same" : "come out different").", [MathLine(put(left), put(right), relation: holds ? "=" : "≠")])
            .hinted(nil, "Put the point's x and y in place of the letters, and work out each side.")
        return try said(holds, "Is \(Self.written(point)) on the \(kind)?", lead + [step], "\(Self.written(point)) is on the \(kind)", "\(Self.written(point)) isn't on the \(kind)", ("See whether the two sides match", "If they do, the point is on the \(kind)."))
    }

    // MARK: One graph made into another

    private func transformation(_ from: CurveWords, _ to: CurveWords) throws -> Problem {
        func translation(_ x: Expr, _ y: Expr, _ steps: [Step]) -> Problem {
            var ways: [String] = []
            if !x.isZero { ways.append("\(Self.size(x)) \(Self.isNegative(x) ? "left" : "right")") }
            if !y.isZero { ways.append("\(Self.size(y)) \(Self.isNegative(y) ? "down" : "up")") }
            return told("The transformation", [MathLine(.symbol("Translation by the vector (\(Self.coordinate(x)), \(Self.coordinate(y)))"))], steps + [Step("Say how it moved", "That's \(ways.joined(separator: " and ")). The vector's top number is \(Self.coordinate(x)) and its bottom number is \(Self.coordinate(y)).").hinted("Write how far it moved as a vector", "How far right goes on top, and how far up underneath. Left and down are minus.")])
        }
        func stretched(_ way: String, _ times: Rational) -> Problem {
            told("The transformation", [MathLine(.symbol("Stretch parallel to the \(way)-axis, scale factor \(Self.wordy(.number(.exact(times))))"))], [Step("See what's changed", "Every \(way)-coordinate is multiplied by \(Self.wordy(.number(.exact(times)))).").hinted(nil, "A number multiplying outside the bracket changes y. Inside, it changes x, and works the opposite way round.")])
        }
        guard let one = known(from), let two = known(to) else { throw Stuck() }
        if let base = one.moved, let new = two.moved {
            guard base == Moved(), new != base else { throw Stuck() }
            let c = Expr.number(.exact(new.c.negated)), d = Expr.number(.exact(new.d)), unit = Rational(1), back = Rational(-1)
            if new.a == unit, new.b == unit { return translation(c, d, [Step("See what's changed", "What's added inside the bracket moves the graph left, and what's added outside moves it up.")]) }
            guard new.c.isZero, new.d.isZero else { throw Stuck() }
            if new.b == unit, new.a.numerator > 0 { return stretched("y", new.a) }
            if new.a == unit, new.b.numerator > 0, let times = unit / new.b { return stretched("x", times) }
            if new.a == back, new.b == unit { return told("The transformation", [MathLine(.symbol("Reflection in the x-axis"))], [Step("See what's changed", "Every y-coordinate changes sign.").hinted(nil, "A minus outside the bracket changes y. A minus inside it changes x.")]) }
            if new.b == back, new.a == unit { return told("The transformation", [MathLine(.symbol("Reflection in the y-axis"))], [Step("See what's changed", "Every x-coordinate changes sign.").hinted(nil, "A minus outside the bracket changes y. A minus inside it changes x.")]) }
            throw Stuck()
        }
        let start = try rule(from), end = try rule(to)
        guard Self.completed(start) != nil, Self.completed(end) != nil else {
            guard !Self.isLinear(start) else { throw Stuck() }
            // Any other curve: moved, turned over in an axis, or stretched, whichever turns the first rule into the second.
            let x = Expr.symbol("x")
            func same(_ a: Expr, _ b: Expr) -> Bool { Self.tidy(a - b).isZero }
            /// What's been added to x, wherever it comes.
            func added(_ expr: Expr) -> [Expr] {
                switch expr {
                case .add(let parts): return parts.flatMap(added) + (parts.contains(x) && !parts.filter({ $0 != x }).contains { $0.contains("x") } ? [.add(parts.filter { $0 != x })] : [])
                case .multiply(let parts): return parts.flatMap(added)
                case .power(let base, let exponent): return added(base) + added(exponent)
                case .function(_, let inside): return added(inside)
                default: return []
                }
            }
            for before in [.zero] + added(start) {
                for after in [.zero] + added(end) {
                    let c = Simplify.run(after - before), up = Self.tidy(end - start.substituting("x", with: Simplify.run(x + c)))
                    guard up.symbols.isEmpty, up.evaluate() != nil, !(c.isZero && up.isZero) else { continue }
                    return translation(Simplify.run(.multiply([.minusOne, c])), up, [Step("See what's changed", "What's added to x moves the graph left, and what's added to the whole moves it up.", [MathLine(.symbol("y"), start), MathLine(.symbol("y"), end)])])
                }
            }
            if same(end, .multiply([.minusOne, start])) { return told("The transformation", [MathLine(.symbol("Reflection in the x-axis"))], [Step("Compare the two", "Every y has changed sign.").hinted(nil, "See which has changed sign, every y or every x.")]) }
            if same(end, start.substituting("x", with: .multiply([.minusOne, x]))) { return told("The transformation", [MathLine(.symbol("Reflection in the y-axis"))], [Step("Compare the two", "Every x has changed sign.").hinted(nil, "See which has changed sign, every y or every x.")]) }
            throw Stuck()
        }
        guard let (a, p, q, _) = Self.completed(start), let (b, r, s, steps) = Self.completed(end), a.symbols.isEmpty, b.symbols.isEmpty, p.symbols.isEmpty, q.symbols.isEmpty, r.symbols.isEmpty, s.symbols.isEmpty else { throw Stuck() }
        let first = Point(x: p, y: q), second = Point(x: r, y: s)
        if put(a - b).isZero {
            guard !(put(r - p).isZero && put(s - q).isZero) else { throw Stuck() }
            return translation(put(r - p), put(s - q), steps + [Step("Compare the turning points", "\(Self.written(first)) has gone to \(Self.written(second)).").hinted(nil, "Find where each graph turns. The whole graph moves the way its turning point does.")])
        }
        guard put(a + b).isZero, put(p - r).isZero, put(q + s).isZero else { throw Stuck() }
        return told("The transformation", [MathLine(.symbol("Reflection in the x-axis"))], [Step("Compare the two", "Every y has changed sign.").hinted(nil, "See which has changed sign, every y or every x.")])
    }
}
