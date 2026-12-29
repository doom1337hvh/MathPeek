import Foundation

/// Where a line meets a curve or a circle, or two curves meet: the two places by name ("at the points A and B"), their x-coordinates, how far
/// apart they are; a line that only touches ("y = 3x + k is a tangent to the curve"); and the line to draw on a graph to solve an equation.
extension GraphReader {
    indirect enum ShapeWords { case line(LineWords), curve(CurveWords), circle(String) }
    struct ShapePair { var first: ShapeWords; var second: ShapeWords }

    // MARK: Reading

    /// "the line y = x + 3", "the curve C", "the circle x² + y² = 25".
    private func shape() -> ShapeWords? {
        attempt { () -> ShapeWords? in
            if self.see("x-axis", "y-axis") { return nil }
            if let name = self.nameHere, name.count <= 2 {
                if self.circles[name] != nil { self.i += 1; return .circle(name) }
                if self.curves[name] != nil { self.i += 1; return .curve(.named(name)) }
            }
            if self.see("circle") || (self.mathsHere.map { $0.contains("y") && GraphWords.has(#"y ?(?:²|\^ ?\(?2)"#, $0) } ?? false) { return self.circle().map { .circle($0) } }
            if let curve = self.attempt({ self.curve() }) {
                if case .current = curve, self.currentCurve == nil { return nil }
                return .curve(curve)
            }
            return self.line(nested: true).map { .line($0) }
        }
    }

    /// Two of them, at least one not a straight line: "the line y = x + 3 meets the curve y = x² + 1", "the graphs of … and … meet".
    func meetingPair(_ verb: String = "meets") -> ShapePair? {
        attempt { () -> ShapePair? in
            if self.eat("graphs", "curves") { self.eat("with"); self.eat("equations", "equation"); self.eat("of") }
            guard let first = self.shape() else { return nil }
            var second: ShapeWords?
            if self.eat("and") { second = self.shape(); guard self.eat(verb) else { return nil }; if self.eat("each") { self.eat("other") } }
            else { guard self.eat(verb) else { return nil }; second = self.shape() }
            guard let second else { return nil }
            if case .line = first, case .line = second { return nil }
            return ShapePair(first: first, second: second)
        }
    }

    /// "… and …" after "the points of intersection of".
    private func joinedPair() -> ShapePair? {
        attempt { () -> ShapePair? in
            if self.eat("graphs", "curves") { self.eat("with"); self.eat("equations", "equation"); self.eat("of") }
            guard let first = self.shape(), self.eat("and", "with"), let second = self.shape() else { return nil }
            if case .line = first, case .line = second { return nil }
            return ShapePair(first: first, second: second)
        }
    }

    /// "The line y = x + 3 meets the curve y = x² + 1 at the points A and B", "The line y = 3x + k is a tangent to the curve y = x² + 5x + 7."
    func meetingFact() -> Bool? {
        guard t.contains(.word("meets")) || t.contains(.word("meetsonce")) else { return nil }
        if let pair = meetingPair("meetsonce") {
            guard isDone else { return nil }
            tangents.append(pair)
            return true
        }
        guard let pair = meetingPair() else { return nil }
        currentPair = pair
        if isDone { return true }
        guard eat("at") else { return nil }
        // "… crosses the curve at exactly one point": it only touches it.
        if see("exactly", "only"), see(at: 1, "one"), see(at: 2, "point"), i + 3 == t.count { i += 3; tangents.append(pair); return true }
        eat("two", "exactly"); eat("distinct", "different"); eat("points", "point"); eat("coordinates", "with")
        // Where it's told: both of them go through it.
        if let raw = mathsHere, Self.point(raw) != nil {
            var places: [PointWords] = []
            while let place = attempt({ () -> PointWords? in self.eat("and"); return self.point() }) { places.append(place) }
            guard isDone, !places.isEmpty else { return nil }
            for one in [pair.first, pair.second] {
                switch one {
                case .line(let line): let key = commit(line); lines[key]?.points += places
                case .curve(let curve): guard let key = commit(curve) else { return nil }; curves[key]?.points += places
                case .circle(let key): onCircles += places.map { ($0, key) }
                }
            }
            return true
        }
        var names: [String] = []
        while let name = nameHere, name.count == 1 { names.append(name); i += 1; guard eat("and") else { break } }
        guard names.count == 2, names[0] != names[1], isDone else { return isDone && names.isEmpty ? true : nil }
        points[names[0]] = .common(pair, 0); points[names[1]] = .common(pair, 1)
        eitherWay = Set(names)
        return true
    }

    /// The two ends of "the line joining the points where … meets …", "the distance between the points of intersection of … and …".
    func meetingEnds() -> Ends? {
        attempt { () -> Ends? in
            self.eat("two"); self.eat("points", "point")
            if self.eat("pointwhere") {
                if let pair = self.meetingPair() { return .two(.common(pair, 0), .common(pair, 1)) }
                guard let pair = self.currentPair, self.eat("it", "they", "lines", "curve", "graphs"), self.eat("meets") else { return nil }
                return .two(.common(pair, 0), .common(pair, 1))
            }
            guard self.eat("intersection") else { return nil }
            if self.eat("of"), let pair = self.joinedPair() { return .two(.common(pair, 0), .common(pair, 1)) }
            return self.isDone ? self.currentPair.map { .two(.common($0, 0), .common($0, 1)) } : nil
        }
    }

    /// "the x-coordinates of A and B", "the x-coordinates of the points where … meets …".
    func meetingCoordinates() -> Wanted? {
        attempt { () -> Wanted? in
            guard self.see("x-coordinate", "y-coordinate") else { return nil }
            let axis = self.see("x-coordinate") ? "x" : "y"
            self.i += 1
            guard self.eat("of") || self.see("pointwhere") else { return nil }
            let start = self.i
            if let ends = self.meetingEnds(), self.isDone { return .coordinates(axis, ends) }
            self.i = start
            self.eat("two"); self.eat("points", "point")
            guard let a = self.nameHere, a.count == 1 else { return nil }
            self.i += 1
            guard self.eat("and"), let b = self.nameHere, b.count == 1, self.eitherWay == [a, b] else { return nil }
            self.i += 1
            return self.isDone ? .coordinates(axis, .two(.name(a), .name(b))) : nil
        }
    }

    // MARK: Working out

    /// The equation left in x once y is gone, and how it came about.
    private func together(_ pair: ShapePair) throws -> (all: Expr, y: Expr, steps: [Step]) {
        let x = Expr.symbol("x")
        /// y = …, for a line or a curve.
        func height(_ shape: ShapeWords) throws -> (Expr, [Step])? {
            switch shape {
            case .line(let line):
                let straight = try straight(line)
                guard case .level(let m) = straight.slope else { throw Stuck() }
                return (put(m * x + straight.cut), straight.steps)
            case .curve(let curve): return (try rule(curve), [])
            case .circle: return nil
            }
        }
        let one = try height(pair.first), two = try height(pair.second)
        if let one, let two {
            // The simpler of the two gives y.
            let all = Self.tidy(two.0 - one.0), isFirst = Self.isLinear(one.0) || !Self.isLinear(two.0)
            let sides = isFirst ? (two.0, one.0) : (one.0, two.0)
            return (isFirst ? all : Self.tidy(one.0 - two.0), isFirst ? one.0 : two.0,
                    one.1 + two.1 + [Step("Make the two equal", "Where they meet they have the same y.", [MathLine(sides.0, sides.1), MathLine(isFirst ? all : Self.tidy(one.0 - two.0), .zero)])])
        }
        guard let line = one ?? two, Self.isLinear(line.0), case .circle(let key) = one == nil ? pair.first : pair.second, let circle = circles[key] else { throw Stuck() }
        let equation: Equation
        if let given = circle.equation { equation = given } else {
            let middle = try centre(circle, 0), (square, _) = try radiusSquared(circle)
            equation = Equation(left: .add([.power(Simplify.run(x - middle.x), .two), .power(Simplify.run(.symbol("y") - middle.y), .two)]), right: square)
        }
        let left = equation.left.substituting("y", with: line.0), right = equation.right.substituting("y", with: line.0), all = Self.tidy(left - right)
        return (all, line.0, line.1 + [Step("Put the line into the circle", "Write \(Self.wordy(line.0)) in place of y.", [MathLine(left, right), MathLine(all, .zero)])])
    }

    /// Everywhere they meet, from left to right.
    func meetings(_ pair: ShapePair) throws -> (points: [Point], steps: [Step]) {
        let (all, y, steps) = try together(pair), x = Expr.symbol("x")
        guard all.symbols == ["x"] else { throw Stuck() }
        let problem = Problem(kind: .solve([Equation(left: all, right: .zero)], unknowns: ["x"]), text: "", usesDecimals: false)
        guard let solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty, solution.answers.allSatisfy({ $0.relation == "=" }) else { throw Stuck() }
        let across = solution.answers.compactMap { $0.parts.last }.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
        let places = across.map { Point(x: $0, y: put(y.substituting("x", with: $0))) }
        guard places.allSatisfy({ $0.x.evaluate() != nil && $0.y.evaluate() != nil }) else { throw Stuck() }
        return (places, steps + solution.steps.filter { $0.title != "Check" } + [Step("Find each y", "Put each x into y = \(Self.wordy(y)).", places.map { MathLine(parts: [.symbol("y"), y.substituting("x", with: $0.x), $0.y]) })])
    }

    /// One of the two places they meet, the lowest x first.
    func common(_ pair: ShapePair, _ index: Int) throws -> Point {
        let (points, steps) = try meetings(pair)
        guard points.count == 2 else { throw Stuck() }
        return Point(x: points[index].x, y: points[index].y, steps: steps)
    }

    /// b² − 4ac of the equation where they meet, with the steps to it.
    func meetingCount(_ pair: ShapePair) throws -> (value: Expr, steps: [Step], all: Expr) {
        let (all, _, steps) = try together(pair)
        guard let form = PolynomialForm(all, in: "x"), form.degree == 2 else { throw Stuck() }
        let a = form.coefficient(2), b = form.coefficient(1), c = form.coefficient(0)
        guard !a.contains("x"), !b.contains("x"), !c.contains("x") else { throw Stuck() }
        let written = Expr.add([.power(b, .two), .multiply([.integer(-4), a, c])]), value = put(written)
        return (value, steps + [Step("Work out b² − 4ac", "a = \(Self.wordy(a)), b = \(Self.wordy(b)) and c = \(Self.wordy(c)).", [MathLine(written, value)])], all)
    }

    // MARK: The line to draw

    /// "The graph of y = x² − 3x + 1 is drawn. By drawing a suitable straight line, find estimates for the solutions of x² − 5x + 4 = 0",
    /// "What line should be drawn on it to solve …?": what's left when the equation is taken from the curve.
    static func lineToDraw(_ text: String) -> Problem? {
        guard text.contains("="), GraphWords.has(#"\bline\b"#, text), GraphWords.has(#"\b(?:solve|solutions?|roots?)\b"#, text), GraphWords.has(#"\bdraw(?:n|ing)?\b|\badd(?:ed|ing)?\b|\bneed(?:ed)?\b"#, text) else { return nil }
        let square = #"[^=,;:?\n]*?x ?(?:²|\^ ?\(?2\)?|³|\^ ?\(?3\)?)[^=,;:?\n]*?"#
        guard let curve = GraphWords.groups("\\by ?= ?(" + square + #")(?=[,;:?\n]|\.(?:\s|$)| (?:is|has|was|for|on|and|from|below|shown|drawn)\b|$)"#, in: text), let rule = expression(curve[1]), rule.symbols == ["x"] else { return nil }
        let rest = text.replacingOccurrences(of: curve[0], with: " ")
        guard let given = GraphWords.groups(#"\b(?:solve|solutions?(?: of| to)?|roots? of)(?: the)?(?: equation)? ("# + square + #") ?= ?([^=,;:?\n]+?)(?=[,;:?\n]|\.(?:\s|$)| (?:by|using|for|from|to|correct|in|on|give|giving)\b|$)"#, in: rest),
              let left = expression(given[1]), let right = expression(given[2]), left.symbols.union(right.symbols) == ["x"],
              !rest.replacingOccurrences(of: given[0], with: " ").contains("=") else { return nil }
        let equation = tidy(left - right), line = tidy(rule - equation)
        guard let form = PolynomialForm(line, in: "x"), form.degree <= 1, let whole = PolynomialForm(equation, in: "x"), whole.degree >= 2 else { return nil }
        let reader = GraphReader(notes: GraphWords.Notes(), functions: []), y = Expr.symbol("y")
        let steps = [Step("Make one side the curve", "Add \(wordy(line)) to both sides of \(wordy(equation)) = 0.", [MathLine(equation, .zero), MathLine(rule, line)]),
                     Step("Read off the other side", "The solutions are where the curve crosses this line.", [MathLine(y, line)])]
        let isOnlyLine = GraphWords.has(#"\b(?:what|which) (?:straight )?line\b|\b(?:find|work out|write down|state|give|determine|what is) (?:the )?(?:equation of )?(?:the |a )?(?:suitable |straight )*line\b"#, text)
        if isOnlyLine { return reader.told("Line to draw", [MathLine(y, line)], steps) }
        // Read off a graph, so to one decimal place.
        guard GraphWords.has(#"\b(?:estimates?|approximate|draw)"#, text), let solution = Engine.solve(Problem(kind: .solve([Equation(left: equation, right: .zero)], unknowns: ["x"]), text: "", usesDecimals: false), angles: .degrees),
              solution.answers.allSatisfy({ $0.relation == "=" }) else { return nil }
        let values = solution.answers.compactMap { $0.parts.last?.evaluate() }.sorted()
        guard !values.isEmpty, values.count == solution.answers.count else { return nil }
        let isExact = values.allSatisfy { abs($0 * 10 - ($0 * 10).rounded()) < 1e-9 }
        return reader.told("Solutions of \(wordy(equation)) = 0", values.map { MathLine(.symbol("x"), .number(.real(($0 * 10).rounded() / 10)), relation: isExact ? "=" : "≈") },
                           steps + [Step("Read off x where they cross", "", values.map { MathLine(.symbol("x"), .number(.real(($0 * 10).rounded() / 10)), relation: isExact ? "=" : "≈") })])
    }
}
