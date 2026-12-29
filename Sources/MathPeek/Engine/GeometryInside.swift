import Foundation

/// Shapes that decide one another's size: a circle just inside a square, a square just inside a circle, a sector rolled
/// up into a cone; and the surface of a triangular prism, from the sides of its end.
enum GeometryInside {
    static func problem(_ given: GeometryWords) -> Problem? {
        let kinds: [(GeometryWords) -> Problem?] = [squareAndCircle, rolled, prism, halfSquare, cornered, border, rightInCircle, roundSquare]
        for kind in kinds { if let problem = kind(given) { return problem } }
        return nil
    }

    private static let verb = GeometryWords.verb, number = GeometryWords.quantity, joining = GeometryShapes.joining

    private static func finish(_ question: String, _ words: GeometryWords, _ value: GeometryValue, _ unit: GeometryUnit?, _ steps: [Step]) -> Problem? {
        guard let wanted = words.form.unit else { return words.problem(question, value, unit: unit, steps: steps) }
        guard let from = unit, let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
        return words.problem(question, new.value, unit: wanted, steps: steps + (new.step.map { [$0] } ?? []))
    }

    private static func line(_ sum: String, _ value: GeometryValue, _ unit: String?) -> MathLine {
        MathLine(parts: [.symbol(sum), value.isNeat ? value.written : .number(.real(value.size))], suffix: unit)
    }

    // MARK: Right angles that a circle makes

    /// "AB is a diameter of a circle. C is a point on the circumference": the angle at C is 90°. "PT is a tangent to a circle,
    /// centre O, at T": the angle between it and the radius OT is.
    private static func rightInCircle(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bcircle\b"#), start.has(#"\bdiameter\b|\btangent\b"#), !start.has(#"\b(?:tangents|chord|sector|segment|arc|parallel|bisect[a-z]*|midpoint|cyclic|two circles)\b"#) else { return nil }
        var words = start
        let two = "((?-i:[A-Z]))((?-i:[A-Z]))(?![A-Za-z])", one = "((?-i:[A-Z]))(?![A-Za-z])"
        var why: Step, corner = "", ends: [String] = [], centre = "O"
        // "A circle with centre O and radius 5 cm at T": where it touches goes with the tangent, not with the radius.
        words.change(#"(\bcircle(?:,? (?:with )?centre [A-Z])?),? (?:and |with |of )+radius (?:of )?\#(number),? (at (?:the point |point )?[A-Z])(?![A-Za-z])"#, to: "$1 $6. radius $2$3 $4$5")
        if start.has(#"\btangent\b"#) {
            guard let found = words.take(#"(?:\b(?:the )?tangent |(?<![A-Za-z]))\#(two)(?: is)?(?: a| the)?(?: tangent)?(?: touches| to| meets)* (?:the |a )?circle(?:,? (?:with )?centre \#(one))?,?(?: at (?:the point |point )?\#(one))?"#), found[0].range(of: "tangent", options: .caseInsensitive) != nil else { return nil }
            if !found[3].isEmpty { centre = found[3] } else if let named = words.take(#"\b(?:the )?(?:circle has )?centre(?: of the circle)?(?: is)? \#(one)|(?<![A-Za-z])\#(one) is the centre(?: of the circle)?"#) { centre = named[1] + named[2] } else if !words.has(#"(?-i:\bO[A-Z]\b|\b[A-Z]O\b)"#) { return nil }
            // (Where it touches: said, or the end of it that a radius goes to.)
            corner = found[4]
            if corner.isEmpty, let radius = words.groups(#"\bradius (?-i:\#(centre)([A-Z]))\b"#), [found[1], found[2]].contains(radius[1]) { corner = radius[1] }
            guard [found[1], found[2]].contains(corner) else { return nil }
            ends = [centre, found[1] == corner ? found[2] : found[1]]
            words.change(#"\b(?:the )?(?:circle has )?(?:a )?radius(?: of the circle)?(?: is| of| =)* ?(?=\d)"#, to: "\(centre)\(corner) = ")
            words.change(#"\b\#(verb) (?:the )?(?:length of )?(?:the )?radius(?: of (?:the |this )?circle)?"#, to: "work out the length of \(centre)\(corner)")
            why = Step("Find the right angle", "A tangent is at 90° to the radius where it touches the circle, so angle \(centre)\(corner)\(ends[1]) = 90°.")
        } else {
            guard let found = words.take(#"(?<![A-Za-z])\#(two) is (?:a |the )?diameter of (?:the |a )?circle(?:,? (?:with )?centre (?-i:O))?"#) ?? words.take(#"\b(?:a |the )?circle (?:has|with) (?:a )?diameter \#(two)"#),
                  let point = words.take(#"(?<![A-Za-z])\#(one) is (?:a |another |any )?(?:point )?on (?:the )?(?:circumference|circle)(?: of (?:the |this )?circle)?"#), point[1] != found[1], point[1] != found[2] else { return nil }
            (corner, ends) = (point[1], [found[1], found[2]])
            words.change(#"\b\#(verb) (?:the )?(?:length of )?(?:the )?diameter(?: of (?:the |this )?circle)?"#, to: "work out the length of \(ends[0])\(ends[1])")
            why = Step("Find the right angle", "The angle in a semicircle is 90°, so angle \(ends[0])\(corner)\(ends[1]) = 90°.")
        }
        // The circle's radius from the triangle's two short sides.
        let wantsRadius = words.take(#"\b\#(verb) (?:the )?(?:length of )?(?:the )?radius(?: of (?:the |this )?circle)?"#) != nil
        if wantsRadius {
            let sides = ends.compactMap { end -> GeometryWords.Measure? in words.take(#"(?<![A-Za-z])(?-i:\#(end)\#(corner)|\#(corner)\#(end)) ?(?:=|is) ?\#(number)"#).flatMap { GeometryWords.measure($0[1...4]) } }
            guard sides.count == 2, words.isUsedUp("circle|point"), let (known, unit, change) = GeometryUnits.together([("a", sides[0]), ("b", sides[1])], wanted: nil), let a = known["a"], let b = known["b"],
                  let long = GeometryValue(.power(Simplify.run(.power(a.exact, .two) + .power(b.exact, .two)), .half)), let half = GeometryValue(Simplify.run(long.exact / .two)) else { return nil }
            return finish("radius of the circle", words, half, unit.flatMap { GeometryUnit($0) }, [why] + (change.map { [$0] } ?? []) + [Step("Use Pythagoras' theorem", "The diameter is the hypotenuse.", [line("√(\(a.inSum)² + \(b.inSum)²)", long, unit)]), Step("Halve the diameter", "", [line("\(long.isNeat ? long.inSum : GeometryValue.short(long.size)) ÷ 2", half, unit)])])
        }
        words.change(#"\|"#, to: " ")
        words.change(#"^[ .,]*(?:and |where )?"#, to: "")
        let name = "\(ends[0])\(corner)\(ends[1])"
        words.change("(?s)^(.*)$", to: "triangle \(name) is right-angled at \(corner). $1")
        guard !words.has(#"\b(?:circle|diameter|radius|tangent|circumference)\b"#), var problem = GeometryTriangles.problem(words) else { return nil }
        problem.lead.insert(why, at: 0)
        return problem
    }

    /// "A circle passes through all four vertices of a square of side 6 cm": the square's diagonal is the circle's diameter.
    private static func roundSquare(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bcircle\b"#), start.has(#"\bsquare\b"#), !start.has(#"\b(?:between|shaded|outside|touch(?:es)?|not|semicircle|cut)\b"#) else { return nil }
        var words = start
        guard let ask = words.take(#"\b\#(verb) (?:the )?(?:length of the )?(?:exact )?(radius|diameter|area|circumference) of the circle"#),
              let found = words.take(#"\bcircle (?:that |which )?(?:passes|is drawn|goes|drawn|passing) through (?:all )?(?:of )?(?:the )?(?:four )?(?:corners|vertices) of (?:a|the) square (?:with |of |has )*(?:a )?(?:side|sides|side length)(?: of)?(?: length)? ?\#(number)"#),
              let side = GeometryWords.measure(found[1...4]), !side.isAngle, side.unit?.power ?? 1 == 1, side.value.size > 0, words.isUsedUp("circle|square"),
              let across = GeometryValue(.power(Simplify.run(.two * .power(side.value.exact, .two)), .half)), let r = GeometryValue(Simplify.run(across.exact / .two)) else { return nil }
        let unit = side.unit, steps = [Step("Find the square's diagonal", "It goes through the centre, so it's the circle's diameter. Use Pythagoras' theorem.", [line("√(\(side.value.inSum)² + \(side.value.inSum)²)", across, unit?.text)])]
        let half = Step("Halve it for the radius", "", [line("\(across.inSum) ÷ 2", r, unit?.text)])
        switch ask[1].lowercased() {
        case "diameter": return finish("diameter of the circle", words, across, unit, steps)
        case "radius": return finish("radius of the circle", words, r, unit, steps + [half])
        case "area":
            guard let area = GeometryValue(Simplify.run(.pi * .power(r.exact, .two))) else { return nil }
            return finish("area of the circle", words, area, unit?.raised(2), steps + [half, Step("Find the area", "π × radius².", [line("π × (\(r.inSum))²", area, unit?.raised(2)?.text)])])
        default:
            guard let round = GeometryValue(Simplify.run(.pi * across.exact)) else { return nil }
            return finish("circumference of the circle", words, round, unit, steps + [Step("Find the circumference", "π × diameter.", [line("π × \(across.inSum)", round, unit?.text)])])
        }
    }

    // MARK: A path round something

    /// "A circular pond has radius 4 m. A path 1 m wide goes round the pond. Work out the area of the path": the shape made
    /// wider on every side, less the shape.
    private static func border(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\b(?:path|border|frame|edging|strip|track|walkway)\b"#), !start.has(#"\b(?:inside|within|including|includes|along|half|two|three|costs?|£|ends?|corners?|gravel depth)\b"#) else { return nil }
        var words = start
        let way = "(?:path|border|frame|edging|strip|track|walkway)"
        guard words.take(#"\b\#(verb) (?:the )?(?:total |exact )?area (?:covered by|of) (?:the |this )?\#(way)"#) != nil else { return nil }
        let round = #"(?:is |goes |runs |that goes |which goes |that runs |which runs |built |laid |placed |made |put )*(?:all the way |completely |right |all )?(?:round|around|surrounds|surrounding)(?: the)?(?: outside(?: edge)?)?(?: of)?(?: (?:it|the [a-z]+|a [a-z]+)\b(?! ?\d| (?:of|with|that|which|measuring|whose|is|has)\b))?"#
        // How wide it is, all the way round.
        let found = words.take(#"\b(?:there is |with |has |and |it has )*(?:a )?\#(way)(?: (?:that|which))?(?: is| of width| with (?:a )?width| of)*(?: a)?(?: (?:constant|uniform))?(?: width(?: of)?)? \#(number)(?: wide| in width)? \#(round)"#)
            ?? words.take(#"(?:,? ?\b(?:and |which |that |it |the [a-z]+ )*(?:is )?surrounded (?:on all sides )?by|\b(?:it|the [a-z]+) has) (?:a |an )?\#(way) (?:of (?:constant |uniform )?width |that is |which is )?\#(number)(?: wide| in width)?(?: \#(round))?"#)
            ?? words.take(#"\b(?:there is |with |has |and )*(?:a )?\#(way) \#(round)(?:,|\.| (?:is|it|the \#(way)|and|of|width|with|a|uniform|constant|which|that))* ?\#(number)(?: wide| in width)?"#)
        guard let found, let wide = GeometryWords.measure(found[1...4]), !wide.isAngle, wide.unit?.power ?? 1 == 1, wide.value.size > 0 else { return nil }
        words.change(#"\|"#, to: " ")
        GeometryShapes.renamed(&words)
        // The shape on its own: a circle by its radius, or a rectangle or a square by its sides.
        var sizes: [(String, GeometryWords.Measure)] = [("w", wide)], isCircle = false, isAcross = false
        if let found = words.take(#"\bcircle\b(?: (?:has|with|of|is|a|the))* ?(radius|diameter)(?: of| is)* ?\#(number)"#), let size = GeometryWords.measure(found[2...5]) { (isCircle, isAcross) = (true, found[1].lowercased() == "diameter"); sizes.append(("a", size)) }
        else if let found = words.take(#"\brectangle\b(?:,| (?:has|with|of|is|a|the|measures|measuring|which|that|dimensions|length|size))* ?\#(number)(?: long| in length)?(?: by| ×| x|,? and)(?: (?:a|has|is|width|of))* \#(number)(?: wide| in width)?"#), var a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]) {
            if a.unit == nil { a.unit = b.unit }
            sizes += [("a", a), ("b", b)]
        } else if let found = words.take(#"\bsquare\b(?:,| (?:has|with|of|is|a|the|side|sides|length|lengths))* ?\#(number)"#), let a = GeometryWords.measure(found[1...4]) { sizes += [("a", a), ("b", a)] }
        guard sizes.count > 1, sizes.allSatisfy({ !$0.1.isAngle && $0.1.unit?.power ?? 1 == 1 && $0.1.value.size > 0 }), words.isUsedUp("circle|rectangle|square"), let (known, unit, change) = GeometryUnits.together(sizes, wanted: nil), let w = known["w"], var a = known["a"] else { return nil }
        let area = unit.flatMap { GeometryUnit($0, power: 2) }
        var steps = change.map { [$0] } ?? []
        if isCircle {
            if isAcross { guard let half = GeometryValue(a.exact / .two) else { return nil }; steps.append(Step("Halve the diameter for the radius", "", [line("\(a.inSum) ÷ 2", half, unit)])); a = half }
            guard let out = GeometryValue(a.exact + w.exact), let big = GeometryValue(.pi * .power(out.exact, .two)), let small = GeometryValue(.pi * .power(a.exact, .two)), let value = GeometryValue(big.exact - small.exact) else { return nil }
            steps += [Step("Find the radius with the path", "", [line("\(a.inSum) + \(w.inSum)", out, unit)]),
                      Step("Find the area of each circle", "The area of a circle is π × radius².", [line("π × \(out.inSum)²", big, area?.text), line("π × \(a.inSum)²", small, area?.text)]),
                      Step("Take one from the other", "", [line("\(big.inSum) − \(small.inSum)", value, area?.text)])]
            return finish("area of the path", words, value, area, steps)
        }
        guard let b = known["b"], let c = GeometryValue(a.exact + .two * w.exact), let d = GeometryValue(b.exact + .two * w.exact), let big = GeometryValue(c.exact * d.exact), let small = GeometryValue(a.exact * b.exact), let value = GeometryValue(big.exact - small.exact) else { return nil }
        steps += [Step("Find the size with the path", "It's as wide again on both sides, so add it twice.", [line("\(a.inSum) + 2 × \(w.inSum)", c, unit)] + (a.size == b.size ? [] : [line("\(b.inSum) + 2 × \(w.inSum)", d, unit)])),
                  Step("Find the area with the path and without it", "", [line("\(c.inSum) × \(d.inSum)", big, area?.text), line("\(a.inSum) × \(b.inSum)", small, area?.text)]),
                  Step("Take one from the other", "", [line("\(big.inSum) − \(small.inSum)", value, area?.text)])]
        return finish("area of the path", words, value, area, steps)
    }

    // MARK: Triangles in squares and rectangles

    /// "The hypotenuse of a right-angled isosceles triangle is 10 cm. Work out the length of the other sides": half a square.
    private static func halfSquare(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bisosceles\b"#), start.has(#"\bright[- ]?angled\b"#), !start.has(#"(?-i:\b[A-Z]{2,3}\b)"#) else { return nil }
        var words = start
        let triangle = #"(?:right[- ]?angled isosceles|isosceles,? right[- ]?angled) triangle"#, ofIt = #"(?: (?:of|in) (?:a |an |the |this )?(?:\#(triangle)|triangle))?"#
        let short = #"(?:(?:one |each |either |both |all )?(?:of )?(?:the |its |two )*(?:other|equal|shorter|short) (?:two |equal )?sides?)"#
        var target = ""
        if words.take(#"\b\#(verb) (?:the )?(?:length of )?(?:the |its )?(?:hypotenuse|longest side)\#(ofIt)"#) != nil { target = "long" }
        else if words.take(#"\b\#(verb) (?:the )?(?:length of |lengths of )?\#(short)\#(ofIt)"#) != nil { target = "short" }
        else if let found = words.take(#"\b\#(verb) (?:the |its )?(?:exact )?(area|perimeter)\#(ofIt)"#) { target = found[1].lowercased() }
        guard !target.isEmpty else { return nil }
        var side: GeometryWords.Measure?, long: GeometryWords.Measure?
        if let found = words.take(#"\b(?:the |its |a |with |has |and )*(?:hypotenuse|longest side)\#(ofIt)\#(joining)\#(number)"#) { long = GeometryWords.measure(found[1...4]) }
        if let found = words.take(#"\b(?:the |its |with |has |and |two )*\#(short)\#(ofIt)\#(joining)(?:each )?\#(number)(?: each| long)*"#) { side = GeometryWords.measure(found[1...4]) }
        guard (side == nil) != (long == nil), let given = side ?? long, !given.isAngle, given.unit?.power ?? 1 == 1, given.value.size > 0, words.isUsedUp("\(triangle)|triangle") else { return nil }
        let unit = given.unit, why = "The two short sides are equal, so by Pythagoras' theorem hypotenuse² = 2 × side²."
        var steps: [Step] = [], s = given.value, h = given.value
        if side == nil {
            guard let value = GeometryValue(.power(Simplify.run(.power(h.exact, .two) / .two), .half)) else { return nil }
            s = value
            steps.append(Step("Find the equal sides", why, [line("√(\(h.inSum)² ÷ 2)", s, unit?.text)]))
        } else if target != "area" {
            guard let value = GeometryValue(.power(Simplify.run(.two * .power(s.exact, .two)), .half)) else { return nil }
            h = value
            steps.append(Step("Find the hypotenuse", why, [line("√(2 × \(s.inSum)²)", h, unit?.text)]))
        }
        switch target {
        case "long": return side == nil ? nil : finish("length of the hypotenuse", words, h, unit, steps)
        case "short": return long == nil ? nil : finish("length of each of the equal sides", words, s, unit, steps)
        case "area":
            guard let area = GeometryValue(Simplify.run(.half * .power(s.exact, .two))) else { return nil }
            return finish("area of the triangle", words, area, unit?.raised(2), steps + [Step("Find the area", "The equal sides are at the right angle: half of one times the other.", [line("½ × \(s.inSum) × \(s.inSum)", area, unit?.raised(2)?.text)])])
        default:
            guard let round = GeometryValue(Simplify.run(.two * s.exact + h.exact)) else { return nil }
            return finish("perimeter of the triangle", words, round, unit, steps + [Step("Add up the sides", "", [line("\(s.inSum) + \(s.inSum) + \(h.inSum)", round, unit?.text)])])
        }
    }

    /// "ABCD is a rectangle with AB = 10 cm and BC = 5 cm. Work out the size of angle CAB": a right-angled triangle made by
    /// three of its corners, with a side of the rectangle for one that's opposite it.
    private static func cornered(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\b(?:rectangle|square)\b"#), let named = start.groups(#"(?<![A-Za-z])(?-i:([A-Z]{4})) is an? (rectangle|square)\b"#) ?? start.groups(#"\b(rectangle|square) (?-i:([A-Z]{4}))(?![A-Za-z])"#).map({ [$0[0], $0[2], $0[1]] }),
              let angle = start.groups(#"\b\#(verb) (?:the )?(?:size of )?(?:the )?angle (?-i:([A-Z])([A-Z])([A-Z]))(?![A-Za-z])"#), named[2].lowercased() == "rectangle" else { return nil }
        let round = Array(named[1]).map(String.init), three = Array(angle[1...3])
        guard Set(round).count == 4, Set(three).count == 3, three.allSatisfy({ round.contains($0) }), let left = round.firstIndex(where: { !three.contains($0) }) else { return nil }
        // The corner across from the one that's left out is the triangle's right angle.
        let right = round[(left + 2) % 4], missing = round[left]
        guard three[1] != right else { return nil }
        var words = start
        words.change(NSRegularExpression.escapedPattern(for: named[0]), to: "triangle \(three.joined()) is right-angled at \(right).")
        words.change(#"(?<=right-angled at [A-Z]\.) ?(?:with|where|and|in which)\b"#, to: "")
        // A side with the corner that's left out is the same length as the one opposite it.
        for at in 0..<4 {
            let a = round[at], b = round[(at + 1) % 4], c = round[(at + 2) % 4], d = round[(at + 3) % 4]
            if [a, b].contains(missing), ![c, d].contains(missing) { words.change("(?<![A-Za-z])(?-i:\(a)\(b)|\(b)\(a))(?![A-Za-z])", to: "\(d)\(c)") }
        }
        guard !words.has("(?-i:\\b[A-Z]*\(missing)[A-Z]*\\b)"), var problem = GeometryTriangles.problem(words) else { return nil }
        problem.lead.insert(Step("Use the rectangle's right angle", "The corner \(right) is 90°, and opposite sides of a rectangle are equal."), at: 0)
        return problem
    }

    // MARK: A circle and a square

    /// "A circle is drawn inside a square of side 10 cm so that it touches all four sides. Work out the area between them."
    private static func squareAndCircle(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bsquare\b"#), start.has(#"\bcircle\b"#), !start.has(#"\b(?:semi-?circles?|quarter|four circles|two|circles|squares|sector|rectangle|triangle|cut)\b"#) else { return nil }
        var words = start
        let touches = #"\b(?:(?:so )?that |which |and |just |exactly |it |the circle |the square )*(?:touches|touching|touch) (?:all )?(?:the |of |its |4 |four )*(?:sides|edges)(?: of the square)?"#
        let corners = #"\b(?:(?:so )?that |which |and |with |its |the |all |each |of |four |4 )*(?:corners?|vertex|vertices)(?: of (?:the |a )?square)? (?:lies? |is |are |touch(?:es)? |touching |all )*(?:on )?(?:the |a )?(?:circumference(?: of (?:the |a )?circle)?|circle)"#
        // Which is inside, and how it fits.
        let isCircleInside: Bool
        if words.take(touches) != nil { isCircleInside = true } else if words.take(corners) != nil { isCircleInside = false } else { return nil }
        // What's asked: the area between them, which the words have to say.
        let inner = isCircleInside ? "circle" : "square", outer = isCircleInside ? "square" : "circle"
        let between = #"(?:between (?:them|the (?:square and (?:the )?circle|circle and (?:the )?square))|(?:that is |which is |that's )?(?:inside|in|within) the \#(outer) (?:but|and|that is|which is) (?:not (?:inside|in|within|covered by)|outside) the \#(inner)|(?:of the \#(outer) )?(?:that is |which is |that's )?(?:not (?:covered by|inside|in)|outside) the \#(inner))"#
        var target = ""
        if words.take(#"\b\#(verb) (?:the )?(?:exact |total )?(?:shaded )?(?:area|region)(?: of the)?(?: shaded)?(?: region| part| area)? \#(between)"#) != nil { target = "between" }
        else if words.take(#"\b(?:the )?(?:region|area|part) \#(between) is shaded"#) != nil, words.take(#"\b\#(verb) (?:the )?(?:exact |total )?(?:shaded area|area of the shaded (?:region|part|area)|area (?:that is )?shaded)"#) != nil { target = "between" }
        else if let found = words.take(#"\b\#(verb) (?:the )?(?:exact )?area of the (square|circle)"#), found[1].lowercased() == inner { target = "inner" }
        else if !isCircleInside, words.take(#"\b\#(verb) (?:the )?(?:exact )?(?:side(?: length)?|length of (?:a |each |one |the )?side) of the square"#) != nil { target = "side" }
        guard !target.isEmpty else { return nil }
        // The outside one's size.
        let name = isCircleInside ? #"(?:sides?(?: lengths?)?|(?:side )?lengths?)"# : "(radius|diameter)"
        guard let found = words.take(#"\b(?:the |a |an |of |with |has |have |its )*\#(name)(?: of (?:the |a )?\#(outer))?(?: is| of| =|:| length)* ?\#(number)"#) else { return nil }
        let size = isCircleInside ? found[1...4] : found[2...5]
        guard let measure = GeometryWords.measure(size), !measure.isAngle, measure.unit?.power ?? 1 == 1, measure.value.size > 0,
              words.isUsedUp("a|circle|square|(?:is )?(?:drawn|fits?|fitted|inscribed|placed)|inside|within|in|exactly|just|just fits|diagram shows|shows|is|(?-i:[A-Z]{4})|centre") else { return nil }
        let unit = measure.unit, area = unit?.raised(2), given = measure.value
        var steps: [Step] = []
        func made(_ title: String, _ why: String, _ sum: String, _ expr: Expr, _ unit: GeometryUnit?) -> GeometryValue? {
            guard let value = GeometryValue(expr) else { return nil }
            steps.append(Step(title, why, [line(sum, value, unit?.text)]))
            return value
        }
        guard let radius = isCircleInside ? made("Find the radius", "The circle is as wide as the square, so its diameter is the side of the square.", "\(given.inSum) ÷ 2", given.exact / .two, unit)
                : (found[1].lowercased() == "diameter" ? made("Find the radius", "It's half the diameter.", "\(given.inSum) ÷ 2", given.exact / .two, unit) : given) else { return nil }
        if isCircleInside {
            guard let round = made("Find the area of the circle", "π × radius².", "π × \(radius.inSum)²", .pi * .power(radius.exact, .two), area) else { return nil }
            if target == "inner" { return finish("area of the circle", words, round, area, steps) }
            guard let whole = made("Find the area of the square", "Side × side.", "\(given.inSum) × \(given.inSum)", .power(given.exact, .two), area),
                  let left = made("Take one from the other", "", "\(Format.text(whole.written)) − \(Format.text(round.written))", whole.exact - round.exact, area) else { return nil }
            return finish("area between the square and the circle", words, left, area, steps)
        }
        // (The square's diagonal is the circle's diameter: two triangles, each of base 2r and height r.)
        guard let square = made("Find the area of the square", "Its diagonal is a diameter of the circle, which cuts it into two triangles. Each one's base is 2 × radius and its height is the radius.", "2 × ½ × (2 × \(radius.inSum)) × \(radius.inSum)", .two * .power(radius.exact, .two), area) else { return nil }
        if target == "inner" { return finish("area of the square", words, square, area, steps) }
        if target == "side" {
            guard let side = made("Take the square root", "The area is side × side.", "√\(square.inSum)", .power(square.exact, .half), unit) else { return nil }
            return finish("side of the square", words, side, unit, steps)
        }
        guard let round = made("Find the area of the circle", "π × radius².", "π × \(radius.inSum)²", .pi * .power(radius.exact, .two), area),
              let left = made("Take one from the other", "", "\(Format.text(round.written)) − \(Format.text(square.written))", round.exact - square.exact, area) else { return nil }
        return finish("area between the circle and the square", words, left, area, steps)
    }

    // MARK: A sector made into a cone

    /// "A sector of radius 12 cm and angle 120° is folded to make a cone. Work out the radius of the base of the cone."
    private static func rolled(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bsector\b"#), start.has(#"\bcone\b"#), !start.has(#"\b(?:remov|cut|remaining|removed|cylinder)\w*"#) else { return nil }
        var words = start
        guard words.take(#"\b(?:(?:is|are|and) )*(?:folded|rolled|bent|joined|made|formed|used|curved|turned)(?: up| round| together)*(?: (?:to|into|in to))?(?: (?:make|form|create))?(?: (?:the curved surface of|the shape of))? a (?:hollow |right )?cone\b"#) != nil,
              let ask = words.take(#"\b\#(verb) (?:the )?(?:exact )?(?:(?:base )?(radius|height|volume|slant height|curved surface area|vertical height|perpendicular height))(?: of the)?(?: circular)?(?: base)?(?: of (?:the |this )?cone| of it)?"#) else { return nil }
        guard let found = words.take(#"\b(?:the |a |of |with |has |and )*radius(?: of the (?:sector|circle))?\#(joining)\#(number)"#) ?? words.take(#"\b(?:a |an |with )*\#(number) radius\b"#), let measure = GeometryWords.measure(found[1...4]), !measure.isAngle, measure.unit?.power ?? 1 == 1, measure.value.size > 0,
              let turn = words.take(#"\b(?:the |a |an |of |with |has |and )*(?:centre |central |sector )?angle(?: at the centre)?(?: of the sector)?\#(joining)(\d+(?:\.\d+)?) ?°"#) ?? words.take(#"(\d+(?:\.\d+)?) ?° (?=sector|\|)"#), let angle = GeometryExact.parse(turn[1]), angle.double > 0, angle.double < 360,
              words.isUsedUp("sector|circle|cone|centre|(?-i:[A-Z]{3})|straight edges|its|two|together|piece|paper|card") else { return nil }
        let slant = measure.value, unit = measure.unit, degrees = Format.text(GeometryValue(angle.expr)?.written ?? angle.expr), what = ask[1].lowercased()
        guard let r = GeometryValue(.multiply([slant.exact, (angle / GeometryExact(360)).expr])) else { return nil }
        var steps = [Step("See what becomes what", "The arc of the sector goes round the cone's base, and the sector's radius is the cone's slant height."),
                     Step("Find the radius of the base", "The arc is \(degrees)∕360 of 2 × π × \(slant.inSum), and it's 2 × π × the base's radius. So the radius is \(degrees)∕360 of \(slant.inSum).", [line("\(degrees)∕360 × \(slant.inSum)", r, unit?.text)])]
        if what == "radius" { return finish("radius of the base", words, r, unit, steps) }
        if what == "slant height" { return finish("slant height", words, slant, unit, [steps[0]]) }
        if what == "curved surface area" {
            guard let curved = GeometryValue(.multiply([.pi, r.exact, slant.exact])) else { return nil }
            return finish("curved surface area", words, curved, unit?.raised(2), steps + [Step("Find the curved surface", "It's the area of the sector: π × radius × slant height.", [line("π × \(r.inSum) × \(slant.inSum)", curved, unit?.raised(2)?.text)])])
        }
        guard let height = GeometryValue(.power(Simplify.run(.power(slant.exact, .two) - .power(r.exact, .two)), .half)) else { return nil }
        steps.append(Step("Find the height", "The height, the base's radius and the slant height make a right-angled triangle, so use Pythagoras' theorem.", [line("√(\(slant.inSum)² − \(r.inSum)²)", height, unit?.text)]))
        if what.hasSuffix("height") { return finish("height of the cone", words, height, unit, steps) }
        guard let volume = GeometryValue(.multiply([.fraction(1, 3), .pi, .power(r.exact, .two), height.exact])) else { return nil }
        steps.append(Step("Find the volume", "A third of π × radius² × height.", [line("1∕3 × π × \(r.inSum)² × \(height.isNeat ? height.inSum : GeometryValue.short(height.size))", volume, unit?.raised(3)?.text)]))
        return finish("volume of the cone", words, volume, unit?.raised(3), steps)
    }

    // MARK: A triangular prism's surface

    /// "The cross-section of a prism is a right-angled triangle with sides 3 cm, 4 cm and 5 cm. The prism is 10 cm long. Work
    /// out its total surface area": two triangles and three rectangles.
    private static func prism(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bprism\b"#), start.has(#"\btriang"#), !start.has(#"\b(?:hexagon|trapezium|square|open|each|two|isosceles|equilateral)\b"#) else { return nil }
        var words = start
        guard let ask = words.take(#"\b\#(verb) (?:the |its )?(?:exact )?(total surface area|surface area|volume)(?: of (?:the |this |a )?(?:solid )?(?:right[- ]angled )?(?:triangular )?prism)?"#) else { return nil }
        let isRight = words.has(#"\bright[- ]?angled\b|\bright triangle\b"#)
        // The three sides of its end, or the two at the right angle.
        var sides: [GeometryWords.Measure] = []
        if let found = words.take(#"\b(?:with |has |have |of |whose |the |its |three )*sides?(?: lengths?)?\#(joining)\#(number),? \#(number),? and \#(number)"#) {
            guard var a = GeometryWords.measure(found[1...4]), var b = GeometryWords.measure(found[5...8]), let c = GeometryWords.measure(found[9...12]) else { return nil }
            if a.unit == nil, b.unit == nil { a.unit = c.unit; b.unit = c.unit }
            sides = [a, b, c]
        } else if isRight, let base = words.take(#"\b(?:with |has |of |the |its |a |and )*base\#(joining)\#(number)"#), let up = words.take(#"\b(?:with |has |of |the |its |a |and |perpendicular |vertical )*height\#(joining)\#(number)"#), let b = GeometryWords.measure(base[1...4]), let h = GeometryWords.measure(up[1...4]) { sides = [b, h] }
        else { return nil }
        guard let long = words.take(#"\b(?:the |its |with |has |and |a |of )*(?:length|depth)(?: of (?:the |this )?prism)?\#(joining)\#(number)"#) ?? words.take(#"\b(?:the |this )?(?:prism )?(?:is |and )*\#(number) long\b"#), let length = GeometryWords.measure(long[1...4]),
              words.isUsedUp("prism|triangular|triangle|right[- ]?angled|cross[- ]?section|cross|section|end|base|solid|constant|uniform|face|whose|is|(?-i:[A-Z]{3})"),
              (sides + [length]).allSatisfy({ !$0.isAngle && $0.unit?.power ?? 1 == 1 && $0.value.size > 0 }),
              let (known, unit, change) = GeometryUnits.together(sides.enumerated().map { ("s\($0.offset)", $0.element) } + [("l", length)], wanted: nil), let l = known["l"] else { return nil }
        var s = sides.indices.compactMap { known["s\($0)"] }
        guard s.count == sides.count else { return nil }
        s.sort { $0.size < $1.size }
        var steps = change.map { [$0] } ?? []
        let base = unit.flatMap { GeometryUnit($0) }, square = base?.raised(2)
        // The end's area: half of the two sides at the right angle. (Three sides that make one, whether it's said or not.)
        if s.count == 3 {
            guard abs(s[0].size * s[0].size + s[1].size * s[1].size - s[2].size * s[2].size) < 1e-9 * s[2].size * s[2].size else { return nil }
        }
        guard let end = GeometryValue(.multiply([.half, s[0].exact, s[1].exact])) else { return nil }
        steps.append(Step("Find the area of the triangle", "Half its base times its height. Those are the two sides at the right angle, the shorter ones.", [line("½ × \(s[0].inSum) × \(s[1].inSum)", end, square?.text)]))
        if ask[1].lowercased() == "volume" {
            guard let volume = GeometryValue(end.exact * l.exact) else { return nil }
            return finish("volume of the prism", words, volume, base?.raised(3), steps + [Step("Multiply by the length", "The volume of a prism is the area of its end times its length.", [line("\(end.inSum) × \(l.inSum)", volume, base?.raised(3)?.text)])])
        }
        if s.count == 2 {
            guard let third = GeometryValue(.power(Simplify.run(.power(s[0].exact, .two) + .power(s[1].exact, .two)), .half)) else { return nil }
            steps.append(Step("Find the third side of the triangle", "Use Pythagoras' theorem.", [line("√(\(s[0].inSum)² + \(s[1].inSum)²)", third, unit)]))
            s.append(third)
        }
        guard let round = GeometryValue(Simplify.run((s[0].exact + s[1].exact + s[2].exact) * l.exact)), let all = GeometryValue(Simplify.run(.two * end.exact + round.exact)) else { return nil }
        func short(_ value: GeometryValue) -> String { value.isNeat ? value.inSum : GeometryValue.short(value.size) }
        steps.append(Step("Find the area of the three rectangles", "Each side of the triangle has a rectangle on it, as long as the prism.", [line(s.map { "\(short($0)) × \(l.inSum)" }.joined(separator: " + "), round, square?.text)]))
        steps.append(Step("Add the two triangles", "", [line("\(short(round)) + 2 × \(short(end))", all, square?.text)]))
        return finish("total surface area of the prism", words, all, square, steps)
    }
}
