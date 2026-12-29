import Foundation

/// Cuboids and pyramids with their corners lettered ("ABCDEFGH is a cuboid with AB = 6 cm, BC = 8 cm and CG = 10 cm"): the length
/// of a line between two corners, its angle with the base, or an angle at a corner. Every corner has a place, as so much of the
/// solid's length, width and height, so any line across it comes from Pythagoras' theorem.
enum GeometryBoxes {
    private static let verb = GeometryWords.verb, number = GeometryWords.quantity
    /// How far along the length, the width and the height a point is.
    private typealias Place = [GeometryExact]
    private static let zero = GeometryExact(0), one = GeometryExact(1)

    static func problem(_ given: GeometryWords) -> Problem? {
        guard given.has(#"\bcuboid\b|\bcube\b|\bpyramid\b"#), given.has(#"(?-i:\b[A-Z]{4,8}\b)"#), !given.has(#"\b(?:volume|surface area|perimeter|tetrahedron|triangular|truncated|not)\b"#) else { return nil }
        var words = given
        let half = one / GeometryExact(2)
        var places: [String: Place] = [:], sizes: [(points: (String, String), measure: GeometryWords.Measure)] = [], isEven = false, isPyramid = false
        let base = [[zero, zero, zero], [one, zero, zero], [one, one, zero], [zero, one, zero]]
        if let found = words.take(#"\b(?:the diagram shows |here is )?(?:a |the )?(cuboid|cube) (?-i:([A-Z]{8}))(?![A-Za-z])"#) ?? words.take(#"(?<![A-Za-z])(?-i:([A-Z]{8})) is a (cuboid|cube)\b"#).map({ [$0[0], $0[2], $0[1]] }) {
            let letters = Array(found[2]).map(String.init)
            guard Set(letters).count == 8 else { return nil }
            for (at, letter) in letters.enumerated() { places[letter] = at < 4 ? base[at] : [base[at - 4][0], base[at - 4][1], one] }
            isEven = found[1].lowercased() == "cube"
        } else if let found = words.take(#"\b(?:the diagram shows |here is )?(?:a |the )?(?:right )?(?:(square|rectangular)[- ]based )?pyramid,? (?-i:([A-Z]{5}))(?![A-Za-z])"#) ?? words.take(#"(?<![A-Za-z])(?-i:([A-Z]{5})) is an? (?:right )?(?:(square|rectangular)[- ]based )?pyramid\b"#).map({ [$0[0], $0[2], $0[1]] }) {
            isPyramid = true
            let all = found[2]
            var floor = "", isSquare = found[1].lowercased() == "square"
            if let said = words.take(#"\b(?:with |has |its |the |a |and |on )*(?:horizontal )?(?:(square|rectangular) )?base,? (?-i:([A-Z]{4}))(?![A-Za-z])(?: is (?:a )?(?:horizontal )?(square|rectangle|rectangular))?"#) { floor = said[2]; if (said[1] + said[3]).lowercased() == "square" { isSquare = true } }
            else if let said = words.take(#"(?<![A-Za-z])(?-i:([A-Z]{4})) is (?:a |the )?(?:horizontal )?(square|rectangle|rectangular)(?: base)?"#) { floor = said[1]; if said[2].lowercased() == "square" { isSquare = true } }
            else if let run = ["ABCD", "PQRS", "BCDE", "WXYZ"].first(where: { all.contains($0) }) { floor = run }
            guard floor.count == 4, Set(all).count == 5, Set(floor).isSubset(of: Set(all)), let top = all.first(where: { !floor.contains($0) }).map(String.init) else { return nil }
            for (at, letter) in floor.enumerated() { places[String(letter)] = base[at] }
            isEven = isSquare
            // The top's place: over the centre, where that's said or the four sloping edges are the same.
            var foot: Place?
            let centre = [half, half, zero]
            if let said = words.take(#"\b(?:the )?(?:centre|middle) of (?:the )?(?:square |rectangular |horizontal )*(?:base|(?-i:\#(floor)))(?: is| at)? (?:the point )?(?-i:([A-Z]))(?![A-Za-z])|(?<![A-Za-z])(?-i:([A-Z])) is (?:at )?the (?:centre|middle) of (?:the )?(?:square |rectangular |horizontal )*(?:base|(?-i:\#(floor)))(?: (?-i:\#(floor)))?|(?:the )?(?:diagonals? )(?-i:[A-Z]{2}) and (?-i:[A-Z]{2}) (?:meet|cross|intersect) at (?-i:([A-Z]))(?![A-Za-z])"#) {
                let name = said[1] + said[2] + said[3]
                guard places[name] == nil, name != top else { return nil }
                places[name] = centre
            }
            if let said = words.take(#"\b(?:the )?(?:vertex |point |apex |top )?(?-i:\#(top)) is (?:\#(number) )?(?:vertically |directly )?above (?:the )?(?:(?:centre|middle|point|midpoint)(?: of (?:the )?(?:square |rectangular )?(?:base|(?-i:\#(floor))))?(?:,? (?-i:([A-Z]))(?![A-Za-z]))?|(?-i:([A-Z]))(?![A-Za-z]))(?: of the base)?"#) {
                let name = said[5] + said[6], isMiddle = said[0].range(of: #"\b(?:centre|middle)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
                if isMiddle, !name.isEmpty, places[name] == nil { places[name] = centre }
                foot = name.isEmpty ? (isMiddle ? centre : nil) : places[name]
                guard let foot else { return nil }
                if !said[1].isEmpty { guard let measure = GeometryWords.measure(said[1...4]) else { return nil }; places["foot"] = foot; sizes.append(((top, "foot"), measure)) }
            }
            let edges = floor.map { "(?-i:\(top)\($0)|\($0)\(top))" }.joined(separator: "|")
            if let said = words.take("(?<![A-Za-z])(\(edges)) = (?:\(edges)) = (?:\(edges)) = (?:\(edges)) = " + number) ?? words.take(#"\b(?:each|the length of each|all|the length) of the (?:four )?(?:sloping|slant|slanted) edges (?:is|are|has length|=)() \#(number)"#) {
                guard let measure = GeometryWords.measure(said[2...5]), foot == nil || foot == centre else { return nil }
                foot = centre
                sizes.append(((top, String(floor.first!)), measure))
            }
            guard let foot else { return nil }
            places[top] = [foot[0], foot[1], one]
            places["foot"] = foot
            if let said = words.take(#"\b(?:the |a |its |with |has |and )*(?:vertical |perpendicular )?height(?: of the pyramid)?(?: is| of| =)* ?\#(number)"#) { guard let measure = GeometryWords.measure(said[1...4]) else { return nil }; sizes.append(((top, "foot"), measure)) }
            words.change(#"\b(\#(verb)) (?:the )?(?:exact )?(?:vertical |perpendicular )?height(?: of (?:the )?pyramid| of (?-i:[A-Z]) above the base)?"#, to: "$1 the length of height")
        } else { return nil }
        // Points half-way along a line.
        while let found = words.take(#"(?<![A-Za-z])(?-i:([A-Z])) is the mid-?point of (?-i:([A-Z])([A-Z]))(?![A-Za-z])"#) {
            guard places[found[1]] == nil, let a = places[found[2]], let b = places[found[3]] else { return nil }
            places[found[1]] = zip(a, b).map { ($0 + $1) * half }
        }
        // An angle told between a line and the base: how high it goes, once its length along the base is known.
        var turn: (a: String, b: String, plane: String, size: GeometryValue)?
        if let found = words.take(#"\b(?:the )?(?:size of )?(?:the )?angle (?:that )?(?:between )?(?:the )?(?:line |diagonal |edge )?(?-i:([A-Z])([A-Z]))(?![A-Za-z]) (?:and|makes with|forms with) (?:the )?(?:horizontal )?(?:(?:plane|base)\b ?)*(?-i:([A-Z]{4}))?(?![A-Za-z])(?: of the (?:cuboid|cube|pyramid))? ?(?:is|=) ?\#(number)"#) {
            guard let measure = GeometryWords.measure(found[4...7]), measure.isAngle, measure.value.size > 0, measure.value.size < 90, found[3].isEmpty ? found[0].range(of: #"\bbase\b"#, options: [.regularExpression, .caseInsensitive]) != nil : found[3].allSatisfy({ places[String($0)]?[2] == zero }) else { return nil }
            turn = (found[1], found[2], found[3], measure.value)
        }
        // What's asked for.
        var ends: (String, String)?, plane: String?, corner: [String] = []
        if let found = words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the )?angle (?:that )?(?:between |which )?(?:the )?(?:line |diagonal |edge )?(?-i:([A-Z])([A-Z]))(?![A-Za-z]) (?:and|makes with|forms with) (?:the )?(?:horizontal )?(?:(?:plane|base|face)\b ?)*(?-i:([A-Z]{4}))?(?![A-Za-z])(?: of the (?:cuboid|cube|pyramid))?"#) {
            guard !found[3].isEmpty || found[0].range(of: #"\bbase\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
            (ends, plane) = ((found[1], found[2]), found[3].isEmpty ? "base" : found[3])
        } else if let found = words.take(#"\b\#(verb) (?:the )?(?:size of )?angle (?-i:([A-Z])([A-Z])([A-Z]))(?![A-Za-z])"#) { corner = Array(found[1...3]) }
        else if words.take(#"\b\#(verb) the length of height"#) != nil, let top = places.first(where: { $0.key != "foot" && $0.value[2] == one })?.key, isPyramid { ends = (top, "foot") }
        else if let found = words.take(#"\b\#(verb) (?:the )?(?:exact )?(?:(?:length|height) (?:of )?)?(?:the )?(?:line |diagonal |edge |side )?(?-i:([A-Z])([A-Z]))(?![A-Za-z])"#) { ends = (found[1], found[2]) }
        else { return nil }
        // The lengths given.
        if isEven, let found = words.take(#"\b(?:the |of |with |has |have |and |each |a |its |is |square |base )*(?:sides?|edges?)(?: lengths?)?(?: of (?:the )?(?:base|cube|square))?(?: is| are| =| of| length)* ?\#(number)"#), let measure = GeometryWords.measure(found[1...4]) {
            guard let a = places.first(where: { $0.value == [zero, zero, zero] })?.key, let b = places.first(where: { $0.value == [one, zero, zero] })?.key else { return nil }
            sizes.append(((a, b), measure))
        }
        while let found = words.take(#"(?<![A-Za-z])(?:the length of )?(?-i:([A-Z])([A-Z]))(?: ?= ?(?-i:([A-Z])([A-Z])))?(?: ?=| is) ?\#(number)"#) {
            guard sizes.count < 6, let measure = GeometryWords.measure(found[5...8]) else { return nil }
            sizes.append(((found[1], found[2]), measure))
            if !found[3].isEmpty { sizes.append(((found[3], found[4]), measure)) }
        }
        guard words.isUsedUp("cuboid|cube|pyramid|horizontal|rectangular|square|based|base|plane|solid|centre|vertex|apex|(?-i:[A-Z]{4})|right"), !sizes.isEmpty,
              sizes.allSatisfy({ !$0.measure.isAngle && $0.measure.unit?.power ?? 1 == 1 && $0.measure.value.size > 0 }),
              let (known, unit, change) = GeometryUnits.together(sizes.enumerated().map { ("\($0.offset)", $0.element.measure) }, wanted: nil) else { return nil }
        // The solid's length, width and height, each from a line that has only it to find.
        func across(_ a: String, _ b: String) -> [GeometryExact]? {
            guard let p = places[a], let q = places[b], a != b else { return nil }
            return zip(p, q).map { let gap = $1 - $0; return gap.double < 0 ? zero - gap : gap }
        }
        var size: [Expr?] = [nil, nil, nil]
        func group(_ axis: Int) -> Int { isEven && (axis == 1 || (axis == 2 && !isPyramid)) ? 0 : axis }
        var steps = change.map { [$0] } ?? [], left = Array(sizes.indices)
        func square(_ gap: [GeometryExact]) -> Expr? {
            var parts: [Expr] = []
            for axis in 0..<3 where gap[axis].numerator != 0 { guard let whole = size[group(axis)] else { return nil }; parts.append(.power(Simplify.run(gap[axis].expr * whole), .two)) }
            return Simplify.run(parts.reduce(Expr.zero, +))
        }
        for _ in 0..<sizes.count {
            guard let at = left.first(where: { at in guard let gap = across(sizes[at].points.0, sizes[at].points.1) else { return false }; return Set((0..<3).filter { gap[$0].numerator != 0 && size[group($0)] == nil }.map(group)).count <= 1 }) else { return nil }
            left.removeAll { $0 == at }
            guard let gap = across(sizes[at].points.0, sizes[at].points.1), let far = known["\(at)"] else { return nil }
            let free = (0..<3).filter { gap[$0].numerator != 0 && size[group($0)] == nil }
            if free.isEmpty {
                // (Told twice: the same both times.)
                guard let same = square(gap)?.evaluate(), abs(same - far.size * far.size) < 1e-6 * same else { return nil }
                continue
            }
            let share = free.reduce(zero) { $0 + gap[$1] * gap[$1] }
            var rest: Expr = .power(far.exact, .two)
            for axis in 0..<3 where gap[axis].numerator != 0 && !free.contains(axis) { guard let whole = size[group(axis)] else { return nil }; rest = rest - .power(Simplify.run(gap[axis].expr * whole), .two) }
            let value = Simplify.run(.power(Simplify.run(Simplify.run(rest) / share.expr), .half))
            guard let number = value.evaluate(), number > 1e-9 else { return nil }
            size[group(free[0])] = value
        }
        if let turn {
            guard size[group(2)] == nil, size[0] != nil, let gap = across(turn.a, turn.b), gap[2].numerator != 0, [turn.a, turn.b].contains(where: { places[$0]?[2] == zero }) else { return nil }
            let flat = [gap[0], gap[1], zero]
            guard flat.contains(where: { $0.numerator != 0 }), let along = square(flat).flatMap({ GeometryValue(.power($0, .half)) }), let up = GeometryValue(Simplify.run(along.exact * .function(.tan, turn.size.exact))), up.size > 0, let whole = GeometryValue(Simplify.run(up.exact / gap[2].expr)) else { return nil }
            func roots(_ gap: [GeometryExact]) -> String { "√(" + (0..<3).filter { gap[$0].numerator != 0 }.compactMap { axis in size[group(axis)].flatMap { GeometryValue(Simplify.run(gap[axis].expr * $0)) }.map { $0.inSum + "²" } }.joined(separator: " + ") + ")" }
            func shown(_ value: GeometryValue) -> Expr { value.isNeat ? value.written : .number(.real(value.size)) }
            if flat.filter({ $0.numerator != 0 }).count > 1 { steps.append(Step("Find the length along the base", "Pythagoras' theorem, under the line.", [MathLine(.symbol(roots(flat)), shown(along), suffix: unit)])) }
            steps.append(Step("Find the height", "It's opposite the angle, and the length along the base is next to it, so use the tangent.", [MathLine(.symbol("\(along.isNeat ? along.inSum : GeometryValue.short(along.size)) × tan \(turn.size.inSum)°"), shown(up), suffix: unit)]))
            size[group(2)] = whole.exact
            // (The height itself, when that's what is asked for.)
            if let asked = ends, let other = across(asked.0, asked.1), other[0].numerator == 0, other[1].numerator == 0, other[2] == gap[2], words.form.unit == nil { return words.problem(asked.1 == "foot" ? "height of the pyramid" : asked.0 + asked.1, up, unit: unit.flatMap { GeometryUnit($0) }, steps: steps) }
        }
        func far(_ a: String, _ b: String) -> GeometryValue? { across(a, b).flatMap(square).flatMap { GeometryValue(.power($0, .half)) } }
        func text(_ value: GeometryValue) -> String { value.inSum }
        func line(_ sum: String, _ value: GeometryValue, _ mark: String?) -> MathLine { MathLine(parts: [.symbol(sum), value.isNeat ? value.written : .number(.real(value.size))], suffix: mark) }
        /// "√(6² + 8²)": the sides a line across is made of.
        func sum(_ gap: [GeometryExact]) -> String {
            "√(" + (0..<3).filter { gap[$0].numerator != 0 }.compactMap { axis in size[group(axis)].flatMap { GeometryValue(Simplify.run(gap[axis].expr * $0)) }.map { text($0) + "²" } }.joined(separator: " + ") + ")"
        }
        if let plane, let ends {
            // The angle between a line and the plane it stands on: the triangle under it has a right angle.
            let floor: [Place]? = plane == "base" ? [[zero, zero, zero], [one, zero, zero], [one, one, zero]] : { let all = plane.map { places[String($0)] }; return all.contains { $0 == nil } ? nil : all.compactMap { $0 } }()
            guard let floor, let axis = (0..<3).first(where: { axis in Set(floor.map { $0[axis].double }).count == 1 }), (0..<3).filter({ axis in Set(floor.map { $0[axis].double }).count == 1 }).count == 1,
                  let gap = across(ends.0, ends.1), gap[axis].numerator != 0, [ends.0, ends.1].contains(where: { places[$0]?[axis] == floor[0][axis] }) else { return nil }
            var flat = gap
            flat[axis] = zero
            guard flat.contains(where: { $0.numerator != 0 }), let along = square(flat).flatMap({ GeometryValue(.power($0, .half)) }), let whole = size[group(axis)], let up = GeometryValue(Simplify.run(gap[axis].expr * whole)),
                  let value = GeometryValue(.function(.atan, Simplify.run(up.exact / along.exact))), words.form.unit == nil else { return nil }
            if flat.filter({ $0.numerator != 0 }).count > 1 { steps.append(Step("Find the length along the \(plane == "base" || axis == 2 ? "base" : "plane")", "Pythagoras' theorem, from where the line meets it to under its other end.", [line(sum(flat), along, unit)])) }
            if isPyramid, !sizes.contains(where: { Set([$0.points.0, $0.points.1]).contains("foot") }) { steps.append(Step("Find the height", "The line, its length along the base and the height make a right-angled triangle.", [line("height", up, unit)])) }
            steps.append(Step("Use the tangent", "In the right-angled triangle under the line, the height is opposite the angle.", [line("tan⁻¹(\(text(up)) ÷ \(along.isNeat ? text(along) : GeometryValue.short(along.size)))", value, "°")]))
            return words.problem("angle between \(ends.0)\(ends.1) and the \(plane == "base" ? "base" : "plane \(plane)")", value, unit: nil, suffix: "°", steps: steps)
        }
        if corner.count == 3 {
            guard Set(corner).count == 3, let a = far(corner[1], corner[0]), let b = far(corner[1], corner[2]), let c = far(corner[0], corner[2]), words.form.unit == nil,
                  let value = GeometryValue(.function(.acos, Simplify.run((.power(a.exact, .two) + .power(b.exact, .two) - .power(c.exact, .two)) / (.two * a.exact * b.exact)))) else { return nil }
            func name(_ i: Int, _ j: Int) -> String { corner[i] + corner[j] }
            steps.append(Step("Find the sides of triangle \(corner.joined())", "Use Pythagoras' theorem for any that aren't an edge.", [MathLine(.symbol(name(1, 0)), a.written, suffix: unit), MathLine(.symbol(name(1, 2)), b.written, suffix: unit), MathLine(.symbol(name(0, 2)), c.written, suffix: unit)]))
            let isRight = abs(a.size * a.size + c.size * c.size - b.size * b.size) < 1e-6 || abs(b.size * b.size + c.size * c.size - a.size * a.size) < 1e-6
            let (short, long) = a.size < b.size ? (a, b) : (b, a)
            steps.append(isRight ? Step("Use the cosine", "The triangle has a right angle.", [line("cos⁻¹(\(text(short)) ÷ \(text(long)))", value, "°")])
                                 : Step("Use the cosine rule", "", [line("cos⁻¹((\(text(a))² + \(text(b))² − \(text(c))²) ÷ (2 × \(text(a)) × \(text(b))))", value, "°")]))
            return words.problem("angle \(corner.joined())", value, unit: nil, suffix: "°", steps: steps)
        }
        guard let ends, let gap = across(ends.0, ends.1), let value = far(ends.0, ends.1) else { return nil }
        let isHeight = ends.1 == "foot"
        if isHeight, isPyramid, let edge = sizes.first(where: { !Set([$0.points.0, $0.points.1]).contains("foot") && places[$0.points.0]?[2] != places[$0.points.1]?[2] }), let slope = across(edge.points.0, edge.points.1), let long = far(edge.points.0, edge.points.1) {
            var flat = slope
            flat[2] = zero
            guard let along = square(flat).flatMap({ GeometryValue(.power($0, .half)) }) else { return nil }
            steps.append(Step("Find the length along the base", "Pythagoras' theorem, from the corner to under the top.", [line(sum(flat), along, unit)]))
            steps.append(Step("Use Pythagoras' theorem again", "The sloping edge is the hypotenuse.", [line("√(\(text(long))² − \(along.isNeat ? text(along) : GeometryValue.short(along.size))²)", value, unit)]))
        } else if gap.filter({ $0.numerator != 0 }).count > 1 {
            steps.append(Step("Use Pythagoras' theorem", gap.contains { $0.numerator == 0 } ? "The line is the hypotenuse of a right-angled triangle." : "In three directions: the squares of the three lengths, added, then the square root.", [line(sum(gap), value, unit)]))
        } else { steps.append(Step("Find the length", "", [line("length", value, unit)])) }
        let name = isHeight ? "height of the pyramid" : ends.0 + ends.1
        guard let wanted = words.form.unit else { return words.problem(name, value, unit: unit.flatMap { GeometryUnit($0) }, steps: steps) }
        guard let from = unit.flatMap({ GeometryUnit($0) }), let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
        return words.problem(name, new.value, unit: wanted, steps: steps + (new.step.map { [$0] } ?? []))
    }
}
