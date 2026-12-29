import Foundation

/// A triangle described in words: "Triangle ABC is right-angled at B. AB = 8 cm and angle BAC = 40°. Work out the
/// length of BC", "Two sides of a triangle are 10 cm and 13 cm. The angle between them is 44°…". The sides and
/// angles are read off the words, and what's asked for is worked out by angles in a triangle, Pythagoras, the
/// three ratios, and the sine and cosine rules, whichever gets there in the fewest steps.
struct GeometryTriangle {
    /// Sides are 0 to 2, each opposite the corner of the same number; angles 3 to 5; then these two.
    static let area = 6, perimeter = 7

    /// What each side and angle is called in the working.
    var labels: [String] = ["", "", "", "", "", "", "the area", "the perimeter"]
    var known: [Int: GeometryValue] = [:]
    /// The corner with the right angle, if there is one.
    var right: Int?
    /// Corners said to be obtuse (true) or acute (false).
    var obtuse: [Int: Bool] = [:]
    /// The corner between two equal sides.
    var apex: Int?
    private var steps: [Int: Step] = [:]
    /// A step cut into the moves it's made of.
    private var moves: [Int: [Step]] = [:]
    private var needs: [Int: [Int]] = [:]
    private var order: [Int] = []

    init(corners: [String]? = nil) {
        guard let corners else { return }
        for corner in 0..<3 {
            labels[corner] = [0, 1, 2].filter { $0 != corner }.map { corners[$0] }.sorted().joined()
            labels[corner + 3] = "angle \(corners[corner])"
        }
    }

    // MARK: One thing from others

    private struct Way {
        let out: Int
        let needs: [Int]
        let title: String
        let why: String
        let sum: ([String]) -> String
        let make: ([Expr], [Double]) -> Expr?
        /// What to do, for someone still trying it.
        let hint: (title: String?, how: String?)
        /// The moves it's made of, from what it uses, what it comes to and the one step for it all.
        let moves: (([GeometryValue], GeometryValue, Step) -> [Step])?
    }

    private static func sin(_ expr: Expr) -> Expr { .function(.sin, expr) }
    private static func cos(_ expr: Expr) -> Expr { .function(.cos, expr) }
    private static func tan(_ expr: Expr) -> Expr { .function(.tan, expr) }
    private static func square(_ expr: Expr) -> Expr { .power(expr, .two) }
    private static func root(_ expr: Expr) -> Expr { .power(Simplify.run(expr), .half) }

    /// The ways to find one of the eight, the plainest first.
    private func ways(to out: Int) -> [Way] {
        typealias T = GeometryTriangle
        var ways: [Way] = []
        func add(_ needs: [Int], _ title: String, _ why: String, hint: (title: String?, how: String?) = (nil, nil), moves: (([GeometryValue], GeometryValue, Step) -> [Step])? = nil,
                 _ sum: @escaping ([String]) -> String, _ make: @escaping ([Expr], [Double]) -> Expr?) {
            ways.append(Way(out: out, needs: needs, title: title, why: why, sum: sum, make: make, hint: hint, moves: moves))
        }
        let pythagoras = "In a right-angled triangle, the square of the longest side (the hypotenuse, opposite the right angle) is the sum of the squares of the other two."
        func name(_ item: Int) -> String { labels[item] }
        // "sin M", and "the sine of the other angle" where it has no letter.
        func sine(_ item: Int) -> String { labels[item].hasPrefix("angle ") ? "sin \(labels[item].dropFirst(6))" : "the sine of \(labels[item])" }
        func ratio(_ which: String, _ corner: Int) -> String {
            guard right != nil else { return "" }
            let words = ["sin": "sin = opposite ÷ hypotenuse", "cos": "cos = adjacent ÷ hypotenuse", "tan": "tan = opposite ÷ adjacent"][which] ?? ""
            return "The triangle has a right angle, and \(words). \(sides(which, corner))."
        }
        /// "For angle A, BC is opposite and AB is adjacent": and nothing of a side that's called that already.
        func sides(_ which: String, _ corner: Int) -> String {
            guard let right else { return "" }
            let next = 3 - right - corner
            let first = which == "cos" ? (name(next), "adjacent", "adjacent") : (name(corner), "opposite", "opposite"), second = which == "tan" ? (name(next), "adjacent", "adjacent") : (name(right), "the hypotenuse", "hypotenuse")
            switch (first.0.contains(first.2), second.0.contains(second.2)) {
            case (true, true): return "The two sides are the \(first.2) and the \(second.2)"
            case (false, true): return "For \(name(corner + 3)), \(first.0) is \(first.1), and the other side is \(second.1)"
            default: return "For \(name(corner + 3)), \(first.0) is \(first.1) and \(second.0) is \(second.1)"
            }
        }
        /// Which ratio it is comes first, and using it is the next move.
        func choosing(_ which: String, _ corner: Int, _ how: String) -> ([GeometryValue], GeometryValue, Step) -> [Step] {
            let words = ["sin": "sin = opposite ÷ hypotenuse", "cos": "cos = adjacent ÷ hypotenuse", "tan": "tan = opposite ÷ adjacent"][which] ?? ""
            let which = Step("Choose sin, cos or tan", "\(sides(which, corner)). The ratio with those two is \(which).")
                .hinted(nil, "Label the sides from \(name(corner + 3)): opposite, adjacent, hypotenuse. Which ratio has the \(out > 2 ? "two sides you know" : "side you know and \(name(out))")?")
            return { _, _, step in [which, Step(step.title, words + ".", step.lines).hinted(nil, "\(words)\(how)")] }
        }
        /// "BC² = AB² + AC² − 2 × AB × AC × cos A", where the sides and the angle have letters to be called by.
        func cosines(_ corner: Int, _ j: Int, _ k: Int) -> (side: String, angle: String)? {
            guard [corner, j, k].allSatisfy({ (1...2).contains(name($0).count) }), name(corner + 3).hasPrefix("angle ") else { return nil }
            let (a, b, c) = (name(corner), name(j), name(k)), angle = name(corner + 3).dropFirst(6)
            return ("\(a)² = \(b)² + \(c)² − 2 × \(b) × \(c) × cos \(angle)", "cos \(angle) = (\(b)² + \(c)² − \(a)²) ÷ (2 × \(b) × \(c))")
        }
        let byPythagoras = "Use Pythagoras' theorem"
        switch out {
        case 0...2:
            let j = (out + 1) % 3, k = (out + 2) % 3
            if let apex, out != apex { add([3 - apex - out], "Equal sides", "The triangle is isosceles, so these two sides are the same length.", hint: ("Use the equal sides", nil), { $0[0] }) { v, _ in v[0] } }
            if let right {
                if out == right {
                    add([j, k], "Pythagoras' theorem", pythagoras, hint: (byPythagoras, "The longest side is \(name(right)). So square the other two sides, add them, then take the square root."), { "√(\($0[0])² + \($0[1])²)" }) { v, _ in T.root(T.square(v[0]) + T.square(v[1])) }
                    for corner in [j, k] {
                        let next = 3 - right - corner
                        add([corner, corner + 3], "Use sin", ratio("sin", corner), moves: choosing("sin", corner, ", so the hypotenuse is opposite ÷ sin."), { "\($0[0]) ÷ sin \($0[1])°" }) { v, _ in v[0] / T.sin(v[1]) }
                        add([next, corner + 3], "Use cos", ratio("cos", corner), moves: choosing("cos", corner, ", so the hypotenuse is adjacent ÷ cos."), { "\($0[0]) ÷ cos \($0[1])°" }) { v, _ in v[0] / T.cos(v[1]) }
                    }
                } else {
                    let other = 3 - right - out
                    add([right, other], "Pythagoras' theorem", pythagoras, hint: (byPythagoras, "The longest side is \(name(right)). So square it, take away the square of the other side, then take the square root."), { "√(\($0[0])² − \($0[1])²)" }) { v, s in s[0] > s[1] ? T.root(T.square(v[0]) - T.square(v[1])) : nil }
                    add([right, out + 3], "Use sin", ratio("sin", out), moves: choosing("sin", out, ", so the opposite side is the hypotenuse × sin."), { "\($0[0]) × sin \($0[1])°" }) { v, _ in v[0] * T.sin(v[1]) }
                    add([right, other + 3], "Use cos", ratio("cos", other), moves: choosing("cos", other, ", so the adjacent side is the hypotenuse × cos."), { "\($0[0]) × cos \($0[1])°" }) { v, _ in v[0] * T.cos(v[1]) }
                    add([other, out + 3], "Use tan", ratio("tan", out), moves: choosing("tan", out, ", so the opposite side is the adjacent × tan."), { "\($0[0]) × tan \($0[1])°" }) { v, _ in v[0] * T.tan(v[1]) }
                    add([other, other + 3], "Use tan", ratio("tan", other), moves: choosing("tan", other, ", so the adjacent side is opposite ÷ tan."), { "\($0[0]) ÷ tan \($0[1])°" }) { v, _ in v[0] / T.tan(v[1]) }
                    add([T.area, other], "Undo the area", "The area is half of the two sides at the right angle multiplied together.",
                        hint: ("Work back from the area", "The area is half of the two sides at the right angle multiplied together. So double it, then divide by the side you know."), { "2 × \($0[0]) ÷ \($0[1])" }) { v, _ in .integer(2) * v[0] / v[1] }
                }
            } else {
                if let apex, out == apex {
                    // (The base of an isosceles triangle from its perimeter.)
                    add([T.perimeter, j], "Take off the equal sides", "The perimeter is the base and two equal sides.", hint: ("Take the equal sides off the perimeter", nil), { "\($0[0]) − 2 × \($0[1])" }) { v, s in s[0] > 2 * s[1] ? v[0] - .integer(2) * v[1] : nil }
                }
                for (a, b) in [(j, k), (k, j)] {
                    add([a, out + 3, a + 3], "Sine rule", "In any triangle, each side divided by the sine of the angle opposite it comes to the same: \(name(out)) ÷ \(sine(out + 3)) = \(name(a)) ÷ \(sine(a + 3)).",
                        hint: ("Use the sine rule", "Each side over the sine of the angle opposite it comes to the same: \(name(out)) ÷ \(sine(out + 3)) = \(name(a)) ÷ \(sine(a + 3)). Then multiply by \(sine(out + 3))."),
                        { "\($0[0]) × sin \($0[1])° ÷ sin \($0[2])°" }) { v, _ in v[0] * T.sin(v[1]) / T.sin(v[2]) }
                    add([T.area, a, b + 3], "Undo the area", "The area is ½ × one side × another × sin of the angle between them.",
                        hint: ("Work back from the area", "It's ½ × one side × another × sin of the angle between them. So double it, then divide by the side and the sine you know."), { "2 × \($0[0]) ÷ (\($0[1]) × sin \($0[2])°)" }) { v, _ in .integer(2) * v[0] / (v[1] * T.sin(v[2])) }
                }
                add([j, k, out + 3], "Cosine rule", "With two sides and the angle between them: the square of the third side is the sum of their squares, less twice their product times the cosine of the angle.",
                    hint: ("Use the cosine rule", (cosines(out, j, k)?.side ?? "a² = b² + c² − 2bc cos A, where b and c are the sides you know and A is the angle between them") + ". Then take the square root."),
                    { "√(\($0[0])² + \($0[1])² − 2 × \($0[0]) × \($0[1]) × cos \($0[2])°)" }) { v, _ in T.root(.add([T.square(v[0]), T.square(v[1]), .multiply([.integer(-2), v[0], v[1], T.cos(v[2])])])) }
            }
            add([T.perimeter, j, k], "Take off the other sides", "The perimeter is all three sides added.", hint: ("Take the other sides off the perimeter", nil), { "\($0[0]) − \($0[1]) − \($0[2])" }) { v, s in s[0] > s[1] + s[2] ? .add([v[0], .minusOne * v[1], .minusOne * v[2]]) : nil }
        case 3...5:
            let corner = out - 3, j = (corner + 1) % 3, k = (corner + 2) % 3
            add([j + 3, k + 3], "Angles in a triangle", "The angles in a triangle add up to 180°.", hint: ("Use the angles in the triangle", "They add up to 180°, so take the other two away from that."), { "180 − \($0[0]) − \($0[1])" }) { v, s in s[0] + s[1] < 180 ? .add([.integer(180), .minusOne * v[0], .minusOne * v[1]]) : nil }
            if let right, corner != right {
                let next = 3 - right - corner
                add([corner, next], "Use tan", ratio("tan", corner), moves: choosing("tan", corner, ". Divide them, then tan⁻¹ gives the angle."), { "tan⁻¹(\($0[0]) ÷ \($0[1]))" }) { v, _ in .function(.atan, v[0] / v[1]) }
                add([corner, right], "Use sin", ratio("sin", corner), moves: choosing("sin", corner, ". Divide them, then sin⁻¹ gives the angle."), { "sin⁻¹(\($0[0]) ÷ \($0[1]))" }) { v, s in s[0] < s[1] ? .function(.asin, v[0] / v[1]) : nil }
                add([next, right], "Use cos", ratio("cos", corner), moves: choosing("cos", corner, ". Divide them, then cos⁻¹ gives the angle."), { "cos⁻¹(\($0[0]) ÷ \($0[1]))" }) { v, s in s[0] < s[1] ? .function(.acos, v[0] / v[1]) : nil }
            } else if right == nil {
                if let apex, apex != corner { add([apex + 3], "The base angles are equal", "The angles opposite the equal sides are equal, and all three add up to 180°.",
                    hint: ("Use the equal angles", "The two angles opposite the equal sides are equal, and all three add up to 180°. So take the other one off, then halve what's left."), { "(180 − \($0[0])) ÷ 2" }) { v, _ in (.integer(180) - v[0]) / .integer(2) } }
                add([j, k, corner], "Cosine rule", "With all three sides: the cosine of an angle is the sum of the squares of the sides either side of it, less the square of the side opposite, over twice the product of the sides either side.",
                    hint: ("Use the cosine rule", (cosines(corner, j, k)?.angle ?? "cos A = (b² + c² − a²) ÷ 2bc, where a is the side opposite the angle") + ". Then cos⁻¹ gives the angle."),
                    { "cos⁻¹((\($0[0])² + \($0[1])² − \($0[2])²) ÷ (2 × \($0[0]) × \($0[1])))" }) { v, s in
                        guard s[0] + s[1] > s[2], abs(s[0] - s[1]) < s[2] else { return nil }
                        return .function(.acos, Simplify.run(.add([T.square(v[0]), T.square(v[1]), .minusOne * T.square(v[2])]) / .multiply([.integer(2), v[0], v[1]])))
                    }
                for other in [j, k] {
                    let said = obtuse[corner]
                    add([corner, other, other + 3], "Sine rule", "In any triangle, the sine of each angle divided by the side opposite it comes to the same: \(sine(out)) ÷ \(name(corner)) = \(sine(other + 3)) ÷ \(name(other))." + (said == true ? " Two angles have this sine; this one is obtuse, so take the one the calculator gives from 180°." : ""),
                        hint: ("Use the sine rule", "Each sine over the side opposite it comes to the same: \(sine(out)) ÷ \(name(corner)) = \(sine(other + 3)) ÷ \(name(other)). Get \(sine(out)) on its own, then use sin⁻¹." + (said == true ? " The angle is obtuse, so take that from 180°." : "")),
                        { (said == true ? "180 − " : "") + "sin⁻¹(\($0[0]) × sin \($0[2])° ÷ \($0[1]))" }) { v, s in
                            let sine = s[0] * Foundation.sin(s[2] * .pi / 180) / s[1]
                            guard sine > 0, sine < 1 else { return nil }
                            let sharp = asin(sine) * 180 / .pi
                            let canBeSharp = sharp + s[2] < 180 - 1e-9, canBeObtuse = 180 - sharp + s[2] < 180 - 1e-9
                            // (Two triangles fit, and the question doesn't say which: no answer.)
                            if said == nil, canBeSharp, canBeObtuse { return nil }
                            if said == true { return canBeObtuse ? .number(.real(180 - sharp)) : nil }
                            return canBeSharp ? .number(.real(sharp)) : nil
                        }
                }
                let said = obtuse[corner]
                add([T.area, j, k], "Undo the area", "The area is ½ × one side × another × sin of the angle between them." + (said == true ? " The angle is obtuse, so take the one the calculator gives from 180°." : ""),
                    moves: { v, angle, step in
                        guard let ratio = GeometryValue(.integer(2) * v[0].exact / (v[1].exact * v[2].exact)) else { return [step] }
                        let size = ratio.isNeat ? ratio.inSum : GeometryValue.short(ratio.size)
                        return [Step("Put the numbers into the area rule", "The area is ½ × one side × another × sin of the angle between them.", [MathLine(.symbol("½ × \(v[1].inSum) × \(v[2].inSum) × \(sine(out))"), v[0].written)]),
                                Step("Get \(sine(out)) on its own", "Double the area, then divide by the two sides.", [MathLine(.symbol(sine(out)), .symbol("2 × \(v[0].inSum) ÷ (\(v[1].inSum) × \(v[2].inSum))"), ratio.isNeat ? ratio.written : .symbol(size))]),
                                Step("Use sin⁻¹", "It gives the angle with that sine." + (said == true ? " The angle is obtuse, so take the one the calculator gives from 180°." : ""),
                                     [MathLine(parts: [.symbol(name(out)), .symbol((said == true ? "180 − " : "") + "sin⁻¹(\(size))"), angle.isNeat ? angle.written : .symbol(GeometryValue.short(angle.size))], suffix: "°")])]
                    },
                    { (said == true ? "180 − " : "") + "sin⁻¹(2 × \($0[0]) ÷ (\($0[1]) × \($0[2])))" }) { v, s in
                        let sine = 2 * s[0] / (s[1] * s[2])
                        guard sine > 0, sine < 1, let said else { return nil }
                        let sharp = asin(sine) * 180 / .pi
                        return .number(.real(said ? 180 - sharp : sharp))
                    }
            }
        case T.area:
            if let right {
                let j = (right + 1) % 3, k = (right + 2) % 3
                add([j, k], "Area of a triangle", "Half the base times the height: the two sides at the right angle.", hint: ("Find the area", nil), { "½ × \($0[0]) × \($0[1])" }) { v, _ in .multiply([.half, v[0], v[1]]) }
            } else {
                if let apex {
                    let side = (apex + 1) % 3
                    add([side, apex], "Split it down the middle", "The height cuts the base in half and makes two right-angled triangles, so Pythagoras' theorem gives the height: the square root of side² − (half the base)². The area is half the base times the height.",
                        moves: { v, area, step in
                            guard let height = GeometryValue(T.root(T.square(v[0].exact) - T.square(v[1].exact / .integer(2)))) else { return [step] }
                            return [Step("Find the height", "It cuts the base in half and makes two right-angled triangles, so use Pythagoras' theorem with \(name(side)) as the longest side.",
                                         [MathLine(.symbol("the height"), .symbol("√(\(v[0].inSum)² − (\(v[1].inSum) ÷ 2)²)"), height.isNeat ? height.written : .symbol(GeometryValue.short(height.size)))]),
                                    Step("Find the area", "Half the base times the height.", height.isNeat ? [MathLine(.symbol(name(out)), .symbol("½ × \(v[1].inSum) × \(height.inSum)"), area.isNeat ? area.written : .symbol(GeometryValue.short(area.size)))] : step.lines)]
                        },
                        { "½ × \($0[1]) × √(\($0[0])² − (\($0[1]) ÷ 2)²)" }) { v, s in s[0] * 2 > s[1] ? .multiply([.half, v[1], T.root(T.square(v[0]) - T.square(v[1] / .integer(2)))]) : nil }
                }
                for corner in 0..<3 {
                    let j = (corner + 1) % 3, k = (corner + 2) % 3
                    add([j, k, corner + 3], "Area of a triangle", "½ × one side × another × sin of the angle between them.", hint: ("Find the area", nil), { "½ × \($0[0]) × \($0[1]) × sin \($0[2])°" }) { v, _ in .multiply([.half, v[0], v[1], T.sin(v[2])]) }
                }
            }
        default:
            add([0, 1, 2], "Perimeter", "All three sides added.", hint: ("Find the perimeter", "Add up all three sides."), { "\($0[0]) + \($0[1]) + \($0[2])" }) { v, _ in .add(v) }
        }
        return ways
    }

    // MARK: Working out what's asked

    private mutating func use(_ way: Way) -> Bool {
        let values = way.needs.compactMap { known[$0] }
        guard values.count == way.needs.count, let made = way.make(values.map(\.exact), values.map(\.size)), var value = GeometryValue(made), value.size > 0,
              !(3...5).contains(way.out) || value.size < 180 else { return false }
        // Past the neat numbers, a decimal.
        if !value.isNeat { guard let plain = GeometryValue(decimal: value.size) else { return false }; value = plain }
        known[way.out] = value
        needs[way.out] = way.needs
        order.append(way.out)
        let isAngle = (3...5).contains(way.out)
        let step = Step(way.title, way.why, [MathLine(parts: [.symbol(labels[way.out]), .symbol(way.sum(values.map(\.inSum))), value.isNeat ? value.written : .symbol(GeometryValue.short(value.size))], suffix: isAngle ? "°" : nil)]).hinted(way.hint.title, way.hint.how)
        steps[way.out] = step
        moves[way.out] = way.moves?(values, value, step) ?? [step]
        return true
    }

    private mutating func reach(_ target: Int, _ depth: Int, _ trying: Set<Int> = []) -> Bool {
        if known[target] != nil { return true }
        guard depth > 0 else { return false }
        let all = ways(to: target)
        for way in all where way.needs.allSatisfy({ known[$0] != nil }) { if use(way) { return true } }
        guard depth > 1 else { return false }
        for way in all where !way.needs.contains(where: { trying.contains($0) }) {
            let before = self
            if way.needs.allSatisfy({ reach($0, depth - 1, trying.union([target])) }), use(way) { return true }
            self = before
        }
        return false
    }

    /// The size of what's asked for, with the working. Nil if it can't be found, or if something given
    /// isn't needed for it and doesn't agree with it either.
    mutating func find(_ target: Int) -> (value: GeometryValue, steps: [Step])? {
        let given = known
        if let right { known[right + 3] = GeometryValue(.integer(90)) }
        guard known[target] == nil, isPossible else { return nil }
        let start = self
        for depth in 1...4 {
            self = start
            guard reach(target, depth), let value = known[target] else { continue }
            var used = Set<Int>()
            func collect(_ item: Int) { if used.insert(item).inserted { needs[item]?.forEach(collect) } }
            collect(target)
            for item in given.keys where !used.contains(item) && item != right.map({ $0 + 3 }) {
                // Left out of the working: worked out from the rest, it has to come to what's given.
                var check = start
                check.known[item] = nil
                check.known[target] = value
                guard check.reach(item, 4), let found = check.known[item]?.size, let said = given[item]?.size, abs(found - said) < 0.006 * said else { return nil }
            }
            guard isPossible else { return nil }
            return (value, order.filter(used.contains).flatMap { moves[$0] ?? [] })
        }
        return nil
    }

    /// One thing straight from what's known, with what it came from: a figure of several triangles goes from one to the next.
    mutating func next(_ target: Int) -> (value: GeometryValue, step: Step, needs: [Int])? {
        guard known[target] == nil else { return nil }
        for way in ways(to: target) where way.needs.allSatisfy({ known[$0] != nil }) {
            if use(way), let value = known[target], let step = steps[target] { return (value, step, way.needs) }
        }
        return nil
    }

    /// Whether the sides and angles known could be a triangle's.
    var isPossible: Bool {
        let angles = (3...5).compactMap { known[$0]?.size }, sides = (0...2).compactMap { known[$0]?.size }
        guard angles.allSatisfy({ $0 > 0 && $0 < 180 }), angles.reduce(0, +) < (angles.count == 3 ? 180.6 : 180), angles.count < 3 || angles.reduce(0, +) > 179.4 else { return false }
        if let right { for corner in 0..<3 where corner != right { if let side = known[corner]?.size, let long = known[right]?.size, side >= long { return false } } }
        if sides.count == 3, let longest = sides.max(), sides.reduce(0, +) <= 2 * longest { return false }
        for corner in 0..<3 { if let isObtuse = obtuse[corner], let angle = known[corner + 3]?.size, isObtuse != (angle > 90) { return false } }
        // The larger angle is opposite the longer side.
        for a in 0..<3 { for b in 0..<3 { if let x = known[a]?.size, let y = known[b]?.size, let p = known[a + 3]?.size, let q = known[b + 3]?.size, x > y * 1.02, p < q - 1 { return false } } }
        return true
    }
}
