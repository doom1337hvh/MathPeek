import Foundation

/// Where the graphs of sines, cosines and tangents meet: "the curve y = 2 cos x − 1 crosses the x-axis", "the curves
/// y = sin x and y = cos 2x intersect". The two are put equal and solved in the range that's given. The answer is the
/// x-coordinates or the points themselves, whichever is asked for.
enum TrigCurves {
    private static let meeting = #"\b(?:intersects?|intersections?|meets?|cross(?:es)?|cuts?)\b"#
    private static let words: Set<String> = [
        "curve", "curves", "graph", "graphs", "line", "lines", "point", "points", "x-axis", "x-coordinate", "x-coordinates", "coordinate", "coordinates", "co-ordinates", "intersect", "intersects",
        "intersection", "intersections", "meet", "meets", "cross", "crosses", "cut", "cuts", "at", "their", "there", "two", "three", "four", "five",
    ]
    private static let counts = ["two": 2, "three": 3, "four": 4, "five": 5]

    static func read(_ text: String) -> WordedTrig.Reading? {
        if let reading = yAxis(text) { return reading }
        guard WordedTrig.has(meeting, text) else { return nil }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        let (words, maths) = WordedTrig.split(question.text)
        // The graphs, each "y = …" in x alone (or a level line, y = 0.5).
        var graphs: [Expr] = [], letters = Set<String>()
        for item in maths where item.count > 1 {
            guard let parts = WordedTrig.groups(#"^(?-i:y|[fgh]\s?\(\s?([a-zθ])\s?\))\s?=\s?([^=]+)$"#, in: item)?.parts, let expr = Parser.expression(parts[2]) else { return nil }
            graphs.append(expr)
            letters.formUnion(expr.symbols)
        }
        guard graphs.contains(where: \.containsTrig), letters.count == 1, let x = letters.first else { return nil }
        let isAxis = words.contains("x-axis")
        guard graphs.count == (isAxis ? 1 : 2), !question.isBroken, let range = question.range, question.kind == nil, question.rangeOf == nil || question.rangeOf == x, let unit = question.unit,
              words.allSatisfy({ WordedTrig.plain.contains($0) || self.words.contains($0) }), maths.allSatisfy({ $0.count > 1 || $0 == x }) else { return .refused }
        let equation = Equation(left: graphs[0], right: isAxis ? .zero : graphs[1])
        guard TrigEquations.hasAngle(equation.left - equation.right, x) else { return .refused }
        let wantsPoints = words.contains { ["coordinates", "co-ordinates", "coordinate"].contains($0) } || !words.contains { $0.hasPrefix("x-coordinate") || $0.hasPrefix("value") }
        var problem = Problem(kind: .solve([equation], unknowns: [x]), text: text, usesDecimals: text.contains("."), angles: unit)
        problem.trig = TrigAsk(range: range, rounding: wantsPoints || question.wantsPi ? nil : question.rounding)
        guard let solution = Engine.solve(problem, angles: unit) else { return .refused }
        let places = solution.answers.compactMap { $0.parts.last }
        // ("At two points": as many as it says.)
        let told = words.compactMap { counts[$0] }
        guard !places.isEmpty, places.count == solution.answers.count, told.allSatisfy({ $0 == places.count }) else { return .refused }
        guard wantsPoints else { return .answer(problem) }
        return MathSettings.$angles.withValue(unit) { points(places, on: graphs.last ?? equation.left, isAxis: isAxis, x, unit, question.rounding, solution) }
    }

    /// "The curve y = 3 cos x − 1 crosses the y-axis at A. Find the coordinates of A": where x is 0.
    private static func yAxis(_ input: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\b(?:cross|cut|meet|intersect|intercept)\w*\b[^.;?]*\by-axis\b|\by-intercept\b"#, input), !WordedTrig.has(#"\bx-axis\b|\bx-intercept"#, input) else { return nil }
        var text = input
        if let (range, parts) = WordedTrig.groups(#"\bat (?:the )?(?:a )?(?:point )?(?-i:([A-Z]))\b"#, in: text) {
            text.replaceSubrange(range, with: " ")
            text = text.replacingOccurrences(of: #"\bof (?:the )?(?:point )?\#(parts[1])\b"#, with: " ", options: .regularExpression)
        }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        let (words, maths) = WordedTrig.split(question.text)
        let known: Set<String> = ["curve", "graph", "crosses", "cross", "cuts", "cut", "meets", "meet", "intersects", "intersect", "intercept", "y-intercept", "y-axis", "point", "coordinates", "co-ordinates", "coordinate", "y-coordinate", "at"]
        let items = maths.filter { $0.count > 1 }
        guard items.count == 1, let parts = WordedTrig.groups(#"^(?-i:y|[fgh]\s?\(\s?([a-zθ])\s?\))\s?=\s?([^=]+)$"#, in: items[0])?.parts, let expr = Parser.expression(parts[2]), expr.containsTrig, expr.symbols.count == 1, let x = expr.symbols.first else { return nil }
        guard !question.isBroken, question.kind == nil, maths.allSatisfy({ $0.count > 1 || $0 == x || $0 == "y" || $0 == "," }), words.allSatisfy({ WordedTrig.plain.contains($0) || known.contains($0) }) else { return .refused }
        return MathSettings.$angles.withValue(question.unit ?? .degrees) {
            let put = expr.substituting(x, with: .zero)
            guard let double = put.evaluate(), double.isFinite else { return .refused }
            let exact = TrigValues.exact(put, true) ?? .number(.real(double)), isPoint = words.contains { ["coordinates", "co-ordinates", "point"].contains($0) } && !words.contains("y-coordinate")
            let shown: Expr = if let rounding = question.rounding, exact.number?.rational?.isInteger != true { .symbol(rounding.text(double)) } else { exact }
            let step = Step("Put \(x) = 0 in", "Every point of the y-axis has \(x) = 0.", [MathLine(.symbol("y"), put, exact)])
            return WordedTrig.told([isPoint ? MathLine(.symbol("(0, \(Format.text(shown)))")) : MathLine(.symbol("y"), shown)], [step])
        }
    }

    /// The points, with y worked out from the simpler of the two graphs.
    private static func points(_ places: [Expr], on graph: Expr, isAxis: Bool, _ x: String, _ unit: AngleUnit, _ rounding: AnswerRounding?, _ solution: Solution) -> WordedTrig.Reading {
        let mark = unit == .degrees ? "°" : ""
        var found: [String] = [], working: [MathLine] = []
        for place in places {
            guard let across = place.evaluate(), let up = isAxis ? 0 : graph.substituting(x, with: place).evaluate(), across.isFinite, up.isFinite else { return .refused }
            let angle = TrigEquations.angle(across), isNice = unit == .degrees ? abs(across - across.rounded()) < 1e-9 : across == 0 || Format.text(angle).contains("π")
            let isWhole = abs(up - up.rounded()) < 1e-9
            // (Checked: the height as it's written comes to the height itself.)
            let height = isWhole ? Expr.integer(Int(up.rounded())) : TrigValues.exact(graph.substituting(x, with: place), true).flatMap { abs(($0.evaluate() ?? .nan) - up) < 1e-9 ? $0 : nil }
            let isExact = height != nil
            // (Not exact, and not said how to round: a point can't show that it's rounded.)
            guard isNice && isExact || rounding != nil else { return .refused }
            let left = isNice ? Format.text(angle) : rounding!.text(across)
            let right = height.map { Format.text($0) } ?? rounding!.text(up)
            found.append("(\(left)\(mark), \(right))")
            working.append(MathLine(.symbol("\(x) = \(left)\(mark), y = \(right)")))
        }
        var problem = Problem(kind: .worded(question: "", answers: found.map { MathLine(.symbol($0)) }), text: "", usesDecimals: false, angles: unit)
        problem.isTogether = found.count > 1
        problem.lead = [Step(isAxis ? "Put y = 0" : "Put the two equal", isAxis ? "On the x-axis y is 0." : "Where the graphs meet they have the same y.", [])] + solution.steps
            + (isAxis ? [] : [Step("Find y for each one", "Put each \(x) into one of the equations.", working)])
        return .answer(problem)
    }
}
