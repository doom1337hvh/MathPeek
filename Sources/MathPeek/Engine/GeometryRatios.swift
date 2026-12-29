import Foundation

/// One of sin, cos and tan from another: "sin A = 3/5. Find cos A". The angle is one in a right-angled triangle, where the
/// words don't say how big it is. (Where they do, `TrigRatios` answers it.)
enum GeometryRatios {
    static func problem(_ input: String) -> Problem? {
        guard input.contains("="), let given = GeometryWords(input) else { return nil }
        if let length = length(given) { return length }
        var words = given
        let angle = #"(?:(?-i:([A-Z]{3}|[A-Zθαβφ]|[a-z]))(?![A-Za-z]))"#, value = #"((?:\d+(?:\.\d+)?|(?:\d+ ?)?√ ?\(?\d+\)?)(?: ?/ ?(?:\d+(?:\.\d+)?|(?:\d+ ?)?√ ?\(?\d+\)?))?)(?!\d|\.\d|[a-z]| ?[-+*×/^²(√])"#
        guard let told = words.take(#"\b(sin|cos|tan) ?\(? ?\#(angle) ?\)? ?= ?\#(value)"#), let ask = words.take(#"\b(?:\#(GeometryWords.verb)|write down|what is)(?:[| ]|\bthe\b|\bexact\b|\bvalue\b|\bof\b)*\b(sin|cos|tan) ?\(? ?\#(angle) ?\)?(?! ?[=²^+*/-])"#),
              told[2] == ask[2], told[1].lowercased() != ask[1].lowercased() else { return nil }
        // (tan θ and an acute angle: a triangle does it without sec θ.)
        let acute = told[1].lowercased() == "tan" ? words.take(#"(?:,? ?\b(?:and|where|when|if) )?\b(?:angle )?(?-i:\#(told[2])) is (?:an )?acute(?: angle)?\b"#) : nil
        guard !(acute == nil ? given : words).has(#"\b(?:acute|obtuse|reflex|possible|values|two|positive|negative|quadrant|between|not)\b|[<>≤≥]"#) else { return nil }
        // (The right angle, where a triangle is named.)
        if let right = words.take(#"\bangle (?-i:([A-Z]{3}|[A-Z])) ?(?:=|is) ?(?:90 ?°|a right angle)"#), right[1] == told[2] { return nil }
        guard words.isUsedUp("given(?: that)?|if|when|where|and|right[- ]angled|triangle|in|(?-i:[A-Z]{3})|angle|is"), words.form.unit == nil else { return nil }
        // The two sides the ratio is made of: o, a and h.
        guard let ratio = Parser.expression(told[3]).map(Simplify.run), let size = ratio.evaluate(), size > 0, told[1].lowercased() == "tan" || size < 1 else { return nil }
        let known = told[1].lowercased(), wanted = ask[1].lowercased(), name = told[2]
        var top: Expr = ratio, bottom: Expr = .one
        let parts = told[3].components(separatedBy: "/")
        if parts.count == 2, let a = Parser.expression(parts[0].trimmingCharacters(in: .whitespaces)), let b = Parser.expression(parts[1].trimmingCharacters(in: .whitespaces)) { (top, bottom) = (Simplify.run(a), Simplify.run(b)) }
        let sides = known == "tan" ? ("opposite", "adjacent", "hypotenuse") : (known == "sin" ? ("opposite", "hypotenuse", "adjacent") : ("adjacent", "hypotenuse", "opposite"))
        let square: Expr = known == "tan" ? .power(top, .two) + .power(bottom, .two) : .power(bottom, .two) - .power(top, .two)
        guard let t = GeometryValue(top), let b = GeometryValue(bottom), let third = GeometryValue(.power(Simplify.run(square), .half)) else { return nil }
        let length = [sides.0: t, sides.1: b, sides.2: third]
        let over = wanted == "sin" ? ("opposite", "hypotenuse") : (wanted == "cos" ? ("adjacent", "hypotenuse") : ("opposite", "adjacent"))
        guard let up = length[over.0], let down = length[over.1], let result = GeometryValue(Simplify.run(up.exact / down.exact)) else { return nil }
        // (Exact, however it's asked for: a surd under a line is moved to the top by the simplifier.)
        let check = known == "sin" ? asin(size) : (known == "cos" ? acos(size) : atan(size)), right = wanted == "sin" ? sin(check) : (wanted == "cos" ? cos(check) : tan(check))
        guard abs(right - result.size) < 1e-9 * max(1, right) else { return nil }
        func side(_ name: String) -> String { name == "hypotenuse" ? name : name + " side" }
        let steps = [Step("Draw a right-angled triangle", "\(known) \(name) is the \(side(sides.0)) over the \(side(sides.1)). So label the \(side(sides.0)) \(Format.text(t.written)) and the \(side(sides.1)) \(Format.text(b.written))."),
                     Step("Find the third side", "Use Pythagoras' theorem.", [MathLine(.symbol(known == "tan" ? "√(\(t.inSum)² + \(b.inSum)²)" : "√(\(b.inSum)² − \(t.inSum)²)"), third.written)]),
                     Step("Write the ratio that's asked for", "\(wanted) \(name) is the \(side(over.0)) over the \(side(over.1)).", [MathLine(.symbol("\(wanted) \(name)"), .symbol("\(up.inSum) ÷ \(down.inSum)"), result.written)])]
        // (A ratio told as a fraction is answered as one.)
        let exact = Simplify.run(up.exact / down.exact), isFraction = parts.count == 2 && !words.form.isRounded && !given.said(#"\bdecimal\b"#)
        guard var problem = isFraction ? Geometry.told("\(wanted) \(name)", [MathLine(.symbol("\(wanted) \(name)"), exact)], approximation: "≈ " + GeometryValue.short(result.size), steps) : words.problem("\(wanted) \(name)", result, unit: nil, name: "\(wanted) \(name)", steps: steps) else { return nil }
        if acute == nil, !given.has(#"\btriangle\b"#) { problem.note = "Taking \(name) to be acute (less than 90°), as in a right-angled triangle." }
        return problem
    }

    /// "In triangle ABC, angle C = 90°, sin A = 0.6 and AB = 20 cm. Work out BC": a side from another and one of the ratios,
    /// with no angle to find on the way.
    private static func length(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\b(?:sin|cos|tan) ?(?-i:[A-Z])"#), start.has(#"\btriangle\b"#) else { return nil }
        var words = start
        let number = GeometryWords.quantity
        guard let name = words.take(#"\b(?:the |a )?(?:right[- ]angled )?triangle (?-i:([A-Z])([A-Z])([A-Z]))(?![A-Za-z])(?: is)?(?: right[- ]angled)?(?: at (?-i:([A-Z]))(?![A-Za-z]))?"#),
              let told = words.take(#"\b(sin|cos|tan) ?(?:angle )?\(? ?(?-i:([A-Z]{3}|[A-Z]))(?![A-Za-z]) ?\)? ?(?:=|is) ?((?:\d+(?:\.\d+)?)(?: ?/ ?\d+(?:\.\d+)?)?)(?!\d|\.\d|[a-z]| ?[-+*×/^²(√])"#),
              let ask = words.take(#"\b\#(GeometryWords.verb) (?:the )?(?:exact )?(?:length (?:of )?|value of )?(?:the )?(?:side )?(?-i:([A-Z])([A-Z]))(?![A-Za-z])"#),
              let given = words.take(#"(?<![A-Za-z])(?-i:([A-Z])([A-Z])) ?(?:=|is) ?\#(number)"#), let measure = GeometryWords.measure(given[3...6]), !measure.isAngle, measure.unit?.power ?? 1 == 1, measure.value.size > 0 else { return nil }
        let corners = Array(name[1...3])
        var right = name[4]
        if right.isEmpty, let found = words.take(#"\bangle (?-i:([A-Z]{3}|[A-Z]))(?![A-Za-z]) ?(?:=|is) ?(?:90 ?°|a right angle)"#) { right = found[1].count == 3 ? String(Array(found[1])[1]) : found[1] }
        let angle = told[2].count == 3 ? String(Array(told[2])[1]) : told[2]
        guard Set(corners).count == 3, corners.contains(right), corners.contains(angle), right != angle, Set([ask[1], ask[2]]).isSubset(of: Set(corners)), Set([given[1], given[2]]).isSubset(of: Set(corners)), ask[1] != ask[2], given[1] != given[2],
              words.isUsedUp("and|in|where|angle|right-angled|with"), let ratio = Parser.expression(told[3]).map(Simplify.run), let size = ratio.evaluate(), size > 0, told[1].lowercased() == "tan" || size < 1 else { return nil }
        // Which side each one is, from the angle.
        func kind(_ a: String, _ b: String) -> String { ![a, b].contains(right) ? "hypotenuse" : ([a, b].contains(angle) ? "adjacent" : "opposite") }
        let known = kind(given[1], given[2]), wanted = kind(ask[1], ask[2]), which = told[1].lowercased()
        guard known != wanted else { return nil }
        let pair = which == "sin" ? ("opposite", "hypotenuse") : (which == "cos" ? ("adjacent", "hypotenuse") : ("opposite", "adjacent"))
        let mine = ask[1] + ask[2], yours = given[1] + given[2], unit = measure.unit
        func line(_ sum: String, _ value: GeometryValue) -> MathLine { MathLine(parts: [.symbol(sum), value.isNeat ? value.written : .number(.real(value.size))], suffix: unit?.text) }
        func side(_ name: String) -> String { name == "hypotenuse" ? name : name + " side" }
        var steps = [Step("Say what the ratio means", "\(which) \(angle) is the \(side(pair.0)) over the \(side(pair.1)). \(yours) is the \(side(known)) and \(mine) is the \(side(wanted)).")]
        var sizes = [known: measure.value]
        // The other side in the ratio, where one of its two is told; then the last by Pythagoras' theorem.
        if known == pair.1 { sizes[pair.0] = GeometryValue(Simplify.run(measure.value.exact * ratio)); if let new = sizes[pair.0] { steps.append(Step("Find the \(side(pair.0))", "\(which) \(angle) is \(pair.0) ÷ \(pair.1), so multiply the \(side(pair.1)) by it.", [line("\(measure.value.inSum) × \(told[3])", new)])) } }
        else if known == pair.0 { sizes[pair.1] = GeometryValue(Simplify.run(measure.value.exact / ratio)); if let new = sizes[pair.1] { steps.append(Step("Find the \(side(pair.1))", "\(which) \(angle) is \(pair.0) ÷ \(pair.1), so divide the \(side(pair.0)) by it.", [line("\(measure.value.inSum) ÷ \(told[3].contains("/") ? "(\(told[3]))" : told[3])", new)])) } }
        else { return nil }
        if sizes[wanted] == nil {
            guard let a = sizes[known], let b = sizes[known == pair.0 ? pair.1 : pair.0] else { return nil }
            let long = known == "hypotenuse" ? a : b, short = known == "hypotenuse" ? b : a, isLong = wanted == "hypotenuse"
            sizes[wanted] = GeometryValue(.power(Simplify.run(isLong ? .power(a.exact, .two) + .power(b.exact, .two) : .power(long.exact, .two) - .power(short.exact, .two)), .half))
            if let new = sizes[wanted] { steps.append(Step("Use Pythagoras' theorem", isLong ? "Square the two shorter sides and add them. Then take the square root." : "Square the hypotenuse and take away the square of the other side. Then take the square root.", [line(isLong ? "√(\(a.inSum)² + \(b.inSum)²)" : "√(\(long.inSum)² − \(short.inSum)²)", new)])) }
        }
        guard let value = sizes[wanted] else { return nil }
        guard let to = words.form.unit else { return words.problem(mine, value, unit: unit, steps: steps) }
        guard let unit, let new = GeometryUnits.changed(value, from: unit, to: to) else { return nil }
        return words.problem(mine, new.value, unit: to, steps: steps + (new.step.map { [$0] } ?? []))
    }
}
