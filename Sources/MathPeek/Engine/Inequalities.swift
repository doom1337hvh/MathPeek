import Foundation

/// Inequalities in one letter: linear ones, quadratic ones, two at once, and the whole numbers that fit them.
enum Inequalities {
    /// Words that keep only some of the whole numbers: "x is an even number less than 9". What lists them all can't answer a question with one of these in it.
    static let sorts = #"\b(?:even|odd|primes?|square numbers?|cube numbers?|triangular|multiples? of|factors? of|divisible|non[-− ]?zero|positive|negative|not|between|at least|at most|(?:less|greater|more|larger|smaller|bigger|fewer) than|from the (?:set|list))\b|≠|[{}]"#

    /// One end of a range, and whether the value itself is in it.
    struct End { var value: Expr; var size: Double; var isIn: Bool }
    /// Everything between two ends. With no end it goes on for ever.
    struct Stretch { var low: End?; var high: End? }
    struct Found { var letter: String; var stretches: [Stretch]; var steps: [Step] }

    private static let signs = "<>≤≥"
    static func turned(_ sign: String) -> String { ["<": ">", ">": "<", "≤": "≥", "≥": "≤"][sign] ?? sign }

    /// "3x − 7 > 8", "−3 < 2x + 1 ≤ 7", "x² − 3x − 10 > 0".
    static func solve(_ text: String) -> Found? {
        var sides: [Expr] = [], relations: [String] = [], piece = ""
        for character in text + "\u{0}" {
            if signs.contains(character) || character == "\u{0}" {
                guard let side = Parser.expression(piece.trimmingCharacters(in: .whitespaces)) else { return nil }
                sides.append(side)
                if character != "\u{0}" { relations.append(String(character)) }
                piece = ""
            } else { piece.append(character) }
        }
        let letters = sides.reduce(into: Set<String>()) { $0.formUnion($1.symbols) }
        guard letters.count == 1, let x = letters.first, sides.count == relations.count + 1 else { return nil }
        if relations.count == 1 { return single(sides[0], relations[0], sides[1], x) }
        guard relations.count == 2, Set(relations.map { "<≤".contains($0) }).count == 1 else { return nil }
        // Numbers on the outsides: the same done to all three parts.
        if sides[0].symbols.isEmpty, sides[2].symbols.isEmpty, let middle = Polynomial(Simplify.expand(sides[1]), in: x), middle.degree == 1,
           let a = Simplify.run(sides[0]).number?.rational, let b = Simplify.run(sides[2]).number?.rational, let a1 = a - middle.coefficient(0), let b1 = b - middle.coefficient(0),
           let from = a1 / middle.leading, let to = b1 / middle.leading {
            var steps: [Step] = []
            let q = middle.coefficient(0), p = middle.leading
            if !q.isZero {
                steps.append(Step(q.numerator > 0 ? "Take \(shown(q)) from all three parts" : "Add \(shown(q.negated)) to all three parts", "Do the same to each part, to leave the \(x) term on its own in the middle.",
                                  [MathLine(.symbol("\(shown(a1)) \(relations[0]) \(Format.text(Simplify.multiply([exact(p), .symbol(x)]))) \(relations[1]) \(shown(b1))"))]))
            }
            // (Written from small to large: "7 > 2x" and a minus in front of the letter each swap the ends over.)
            let isSwapped = ">≥".contains(relations[0]) != (p.numerator < 0)
            let low = isSwapped ? (to, relations[1]) : (from, relations[0]), high = isSwapped ? (from, relations[0]) : (to, relations[1])
            guard low.0 < high.0 else { return Found(letter: x, stretches: [], steps: steps) }
            let stretch = Stretch(low: End(value: exact(low.0), size: low.0.double, isIn: "≤≥".contains(low.1)), high: End(value: exact(high.0), size: high.0.double, isIn: "≤≥".contains(high.1)))
            if p != Rational(1) {
                steps.append(Step(p.numerator == 1 ? "Multiply all three parts by \(p.denominator)" : "Divide all three parts by \(shown(p))", p.numerator < 0 ? "Dividing by a negative number turns both signs round." : "That leaves \(x) on its own in the middle.", [MathLine(.symbol(written([stretch], x)))]))
            }
            return Found(letter: x, stretches: [stretch], steps: steps)
        }
        guard let first = single(sides[0], relations[0], sides[1], x), let second = single(sides[1], relations[1], sides[2], x) else { return nil }
        return Found(letter: x, stretches: both(first.stretches, second.stretches),
                     steps: [Step("Split it into two inequalities", "Both have to be true.", [MathLine(sides[0], sides[1], relation: relations[0]), MathLine(sides[1], sides[2], relation: relations[1])])] + first.steps + second.steps)
    }

    private static func exact(_ value: Rational) -> Expr { .number(.exact(value)) }
    private static func shown(_ value: Rational) -> String { Format.text(exact(value)) }

    private static func single(_ left: Expr, _ relation: String, _ right: Expr, _ x: String) -> Found? {
        var left = left, right = right, relation = relation, isRound = false
        guard var all = Polynomial(Simplify.expand(left - right), in: x), all.degree == 1 || all.degree == 2 else { return nil }
        // (17 > 3x + 2 is worked as 3x + 2 < 17.)
        if all.degree == 1, left.symbols.isEmpty, let turnedRound = Polynomial(Simplify.expand(right - left), in: x) {
            (all, left, right, relation) = (turnedRound, right, left, turned(relation))
            isRound = true
        }
        let round = isRound ? " Here \(x) is on the right: turn it all round and the sign turns with it." : ""
        let name = Expr.symbol(x)
        var steps: [Step] = []
        if all.degree == 1 {
            var p = all.leading
            guard let cut = all.coefficient(0).negated / p else { return nil }
            let sign = p.numerator < 0 ? turned(relation) : relation
            let hasBrackets = Engine.containsBrackets(left) || Engine.containsBrackets(right)
            // (3x − 2)/4 ≤ 7: the 4 first.
            func bottoms(_ sides: [Expr]) -> Int { sides.compactMap { Polynomial(Simplify.expand($0), in: x) }.flatMap(\.coefficients).reduce(1) { Rational.lcm($0, $1.denominator) ?? $0 } }
            let size = bottoms([left, right])
            if size > 1, hasBrackets || !right.symbols.isEmpty, let whole = Polynomial(Simplify.expand(.integer(size) * (left - right)), in: x) {
                (left, right) = (Simplify.expand(.integer(size) * left), Simplify.expand(.integer(size) * right))
                (all, p) = (whole, whole.leading)
                steps.append(Step("Multiply both sides by \(size)", "This clears the fractions." + (isRound ? round : " It's a positive number, so the sign stays the way it is."), [MathLine(left, right, relation: relation)]))
            } else if hasBrackets {
                (left, right) = (Simplify.expand(left), Simplify.expand(right))
                steps.append(Step("Expand the brackets", "Multiply each term inside by what's outside." + round, [MathLine(left, right, relation: relation)]))
            }
            if left != Simplify.multiply([exact(p), name]) || !right.symbols.isEmpty {
                let added = Polynomial(left, in: x)?.coefficient(0) ?? Rational(0), isPlain = right.symbols.isEmpty && !added.isZero
                steps.append(Step(isPlain ? added.numerator > 0 ? "Subtract \(shown(added)) from both sides" : "Add \(shown(added.negated)) to both sides" : "Get the \(x) terms on one side", isPlain ? isRound && !hasBrackets ? "It works as it does in an equation." + round : "It works as it does in an equation, and the sign stays the way it is." : "The numbers go on the other. Do the same to both sides, as with an equation.", [MathLine(Simplify.multiply([exact(p), name]), exact(all.coefficient(0).negated), relation: relation)]))
            }
            if p.denominator > 1, p.numerator > 0, let up = all.coefficient(0).negated * Rational(p.denominator) {
                steps.append(Step("Multiply both sides by \(p.denominator)", "It's a positive number, so the sign stays the way it is.", [MathLine(Simplify.multiply([.integer(p.numerator), name]), exact(up), relation: relation)]))
                p = Rational(p.numerator)
            }
            if p != Rational(1) {
                steps.append(Step("Divide both sides by \(shown(p))", p.numerator < 0 ? "Dividing by a negative number turns the sign round." : "It's a positive number, so the sign stays the way it is.", [MathLine(name, exact(cut), relation: sign)]))
            }
            let end = End(value: exact(cut), size: cut.double, isIn: "≤≥".contains(sign))
            return Found(letter: x, stretches: [">≥".contains(sign) ? Stretch(low: end) : Stretch(high: end)], steps: steps)
        }
        // A quadratic, with x² positive: where it's nought, and which side of that it has to be.
        let isTurned = all.leading.numerator < 0
        let sign = isTurned ? turned(relation) : relation
        let side = isTurned ? Polynomial(all.coefficients.map(\.negated), variable: x) : all
        if !right.isZero || isTurned || Simplify.run(left) != left {
            steps.append(Step(right.isZero && !isTurned ? "Multiply out and put the terms in order" : "Get everything on one side", isTurned ? "Put it on the side where \(x)² is positive." : right.isZero ? "\(x)² first, then \(x), then the number." : "Do the same to both sides, so that 0 is left on the other one.", [MathLine(side.expr, .zero, relation: sign)]))
        }
        guard let solved = Solver.single(Equation(left: side.expr, right: .zero), x, Problem(kind: .solve([Equation(left: side.expr, right: .zero)], unknowns: [x]), text: "", usesDecimals: false)) else { return nil }
        let roots = solved.answers.compactMap { line -> (Expr, Double)? in
            guard let value = line.parts.last, line.relation == "=", let size = value.evaluate() else { return nil }
            return (value, size)
        }.sorted { $0.1 < $1.1 }
        guard roots.count == solved.answers.count else { return nil }
        let wantsAbove = ">≥".contains(sign), isIn = "≤≥".contains(sign), curve = Format.text(side.expr)
        let working = solved.steps.filter { $0.title != "Check" && !$0.title.hasPrefix("The discriminant is negative") }
        guard !roots.isEmpty else {
            steps.append(Step("It's never 0", "Solve \(curve) = 0. b² − 4ac is negative, so it never is.").hinted("See if it's ever 0", "Work out b² − 4ac: what does its sign tell you?"))
            steps.append(Step("Think of the graph", "y = \(curve) is a U shape that never touches the \(x)-axis, so \(curve) is always more than 0.").hinted(nil, "It's a U shape that never touches the \(x)-axis. So is it above the axis or below it?"))
            return Found(letter: x, stretches: wantsAbove ? [Stretch()] : [], steps: steps)
        }
        steps += working
        func end(_ root: (Expr, Double)) -> End { End(value: root.0, size: root.1, isIn: isIn) }
        if roots.count == 1 {
            steps.append(Step("Think of the graph", "y = \(curve) is a U shape that only touches the \(x)-axis, at \(x) = \(Format.text(roots[0].0)). Everywhere else it's more than 0.").hinted(nil, "It's a U shape that only touches the \(x)-axis. Is it ever below it, and where is it 0?"))
            let found = wantsAbove ? (isIn ? [Stretch()] : [Stretch(high: end(roots[0])), Stretch(low: end(roots[0]))]) : (isIn ? [Stretch(low: end(roots[0]), high: end(roots[0]))] : [])
            return Found(letter: x, stretches: found, steps: steps)
        }
        steps.append(Step("Think of the graph", "y = \(curve) is a U shape, so it's \(wantsAbove ? "above 0 outside those two values" : "below 0 between those two values").").hinted(nil, "It's a U shape that crosses the \(x)-axis at those two values. Which part of it is \(wantsAbove ? "above" : "below") the axis?"))
        return Found(letter: x, stretches: wantsAbove ? [Stretch(high: end(roots[0])), Stretch(low: end(roots[1]))] : [Stretch(low: end(roots[0]), high: end(roots[1]))], steps: steps)
    }

    // MARK: Two at once

    /// What's in both.
    static func both(_ a: [Stretch], _ b: [Stretch]) -> [Stretch] {
        var result: [Stretch] = []
        for one in a {
            for other in b {
                let low = [one.low, other.low].compactMap { $0 }.max { $0.size != $1.size ? $0.size < $1.size : ($0.isIn && !$1.isIn) }
                let high = [one.high, other.high].compactMap { $0 }.min { $0.size != $1.size ? $0.size < $1.size : (!$0.isIn && $1.isIn) }
                result.append(Stretch(low: low, high: high))
            }
        }
        return tidied(result)
    }

    /// Without the ones that have nothing in them.
    private static func tidied(_ stretches: [Stretch]) -> [Stretch] {
        stretches.filter { stretch in
            guard let low = stretch.low, let high = stretch.high else { return true }
            return abs(low.size - high.size) < 1e-12 ? low.isIn && high.isIn : low.size < high.size
        }.sorted { ($0.low?.size ?? -.infinity) < ($1.low?.size ?? -.infinity) }
    }

    // MARK: Written out

    static func written(_ stretches: [Stretch], _ x: String) -> String {
        if stretches.isEmpty { return "No solutions" }
        return stretches.map { stretch in
            switch (stretch.low, stretch.high) {
            case (nil, nil): return "Every value of \(x)"
            case (let low?, nil): return "\(x) \(low.isIn ? "≥" : ">") \(Format.text(low.value))"
            case (nil, let high?): return "\(x) \(high.isIn ? "≤" : "<") \(Format.text(high.value))"
            case (let low?, let high?):
                if abs(low.size - high.size) < 1e-12 { return "\(x) = \(Format.text(low.value))" }
                return "\(Format.text(low.value)) \(low.isIn ? "≤" : "<") \(x) \(high.isIn ? "≤" : "<") \(Format.text(high.value))"
            }
        }.joined(separator: " or ")
    }

    // MARK: Whole numbers

    /// The least whole number in a stretch, and the greatest: nil where it goes on for ever.
    static func first(in stretch: Stretch) -> Int? {
        guard let low = stretch.low, abs(low.size) < 1e9 else { return nil }
        let near = low.size.rounded()
        if abs(low.size - near) < 1e-9 { return Int(near) + (low.isIn ? 0 : 1) }
        return Int(low.size.rounded(.up))
    }
    static func last(in stretch: Stretch) -> Int? {
        guard let high = stretch.high, abs(high.size) < 1e9 else { return nil }
        let near = high.size.rounded()
        if abs(high.size - near) < 1e-9 { return Int(near) - (high.isIn ? 0 : 1) }
        return Int(high.size.rounded(.down))
    }

    /// Every whole number that fits, smallest first. Nil where there's no end to them.
    static func wholeNumbers(_ stretches: [Stretch]) -> [Int]? {
        var all: [Int] = []
        for stretch in stretches {
            guard let from = first(in: stretch), let to = last(in: stretch), to - from < 200 else { return nil }
            if from <= to { all += from...to }
        }
        return Array(Set(all)).sorted()
    }
}
