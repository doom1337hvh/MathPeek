import Foundation

/// Sizes told by each other: "The radius of a cylinder is half its height. The volume is 128π cm³. Work out the radius", "A square and
/// an equilateral triangle have the same perimeter…", "The sides of a triangle are in the ratio 3 : 4 : 5…".
enum GeometryLinked {
    private static let verb = GeometryWords.verb, number = GeometryWords.quantity

    static func problem(_ given: GeometryWords) -> Problem? {
        let kinds: [(GeometryWords) -> Problem?] = [linked, sides, ratio, perimeters]
        for kind in kinds { if let problem = kind(given) { return problem } }
        return nil
    }

    private static func line(_ sum: String, _ value: GeometryValue, _ unit: String?) -> MathLine { MathLine(parts: [.symbol(sum), value.isNeat ? value.written : .symbol(GeometryValue.short(value.size))], suffix: unit) }

    private static func finish(_ name: String, _ words: GeometryWords, _ value: GeometryValue, _ unit: GeometryUnit?, _ steps: [Step]) -> Problem? {
        guard let wanted = words.form.unit else { return words.problem(name, value, unit: unit, steps: steps) }
        guard let unit, let new = GeometryUnits.changed(value, from: unit, to: wanted) else { return nil }
        return words.problem(name, new.value, unit: wanted, steps: steps + (new.step.map { [$0] } ?? []))
    }

    // MARK: One size as so many times another

    private static let times: [String: GeometryExact] = ["half": GeometryExact(1) / GeometryExact(2), "a third of": GeometryExact(1) / GeometryExact(3), "a quarter of": GeometryExact(1) / GeometryExact(4), "twice": GeometryExact(2), "double": GeometryExact(2),
                                                         "three times": GeometryExact(3), "four times": GeometryExact(4), "five times": GeometryExact(5), "six times": GeometryExact(6), "ten times": GeometryExact(10), "equal to": GeometryExact(1), "the same as": GeometryExact(1), "the same length as": GeometryExact(1)]

    /// With both sizes written with one letter, what's told is a number of that letter squared or cubed.
    private static func linked(_ start: GeometryWords) -> Problem? {
        let solids = "cylinder|cone", kinds = "radius|diameter|height|slant height"
        guard start.has(#"\b(?:\#(solids))\b"#), start.has(#"\b(?:half|times|twice|double|equal to|same as|third of|quarter of)\b"#), !start.has(#"\b(?:sphere|hemisphere|cube|each|not|water|similar|circle|more|less)\b|£"#) else { return nil }
        var words = start
        GeometryShapes.renamed(&words)
        guard let named = words.groups(#"\b(\#(solids))\b"#) else { return nil }
        let shape = named[1].lowercased(), other = shape == "cone" ? "cylinder" : "cone"
        guard !words.has("\\b\(other)\\b") else { return nil }
        let of = "(?: of (?:the |a |this )?\(shape))?", many = #"(half|a third of|a quarter of|twice|double|(?:three|four|five|six|ten|\d+(?:\.\d+)?) times|equal to|the same as|the same length as)"#
        guard let link = words.take(#"\b(?:the |its |and |with |has |a |that has |which has )*(\#(kinds))\#(of)(?: that| which)?(?: is| of)?(?: exactly)? \#(many) (?:the |its |the length of its |that of its )*(\#(kinds))\#(of)"#) else { return nil }
        let first = link[1].lowercased(), second = link[3].lowercased(), said = link[2].lowercased()
        guard first != second, let share = times[said] ?? said.split(separator: " ").first.flatMap({ GeometryExact.parse(String($0)) }), share.numerator > 0 else { return nil }
        guard let ask = words.take(#"\b\#(verb) (?:the |its )?(?:exact )?(?:length of (?:the |its )?|value of (?:the |its )?)?(\#(kinds)|volume|curved surface area|total surface area|surface area)\#(of)"#),
              let told = words.take(#"\b(?:the |its |has |and |with |a |that has )*(\#(kinds)|volume|curved surface area|total surface area|surface area)\#(of)(?: is| of| =| are)* ?\#(number)"#), let measure = GeometryWords.measure(told[2...5]), !measure.isAngle, measure.value.size > 0,
              words.isUsedUp("\(shape)|solid|closed") else { return nil }
        let given = told[1].lowercased(), wanted = ask[1].lowercased(), powers = ["volume": 3, "curved surface area": 2, "total surface area": 2, "surface area": 2], power = powers[given] ?? 1
        guard given != wanted, measure.unit.map({ $0.power == power }) ?? true, let small = GeometryUnit(measure.unit.map { $0.isCapacity ? "cm" : $0.name } ?? "units"), measure.unit?.isCapacity != true else { return nil }
        let unit = measure.unit == nil ? nil : small
        // The shape with the second size 1 long: what's told of it, by how much bigger the real one is.
        func text(_ value: GeometryExact) -> String { Format.text(value.expr) }
        var steps: [Step] = [], one: GeometryValue
        let letter = ["radius": "r", "diameter": "d", "height": "h", "slant height": "l"][second] ?? "x"
        let firstText = share == GeometryExact(1) ? letter : (share.double < 1 ? "\(letter)/\(text(GeometryExact(1) / share))" : text(share) + letter)
        if given == second { one = measure.value }
        else if given == first {
            guard let value = GeometryValue(Simplify.run(measure.value.exact / share.expr)) else { return nil }
            one = value
            steps.append(Step("Find the \(second)", "The \(first) is \(said) the \(second).", [line(share.double < 1 ? "\(measure.value.inSum) × \(text(GeometryExact(1) / share))" : "\(measure.value.inSum) ÷ \(text(share))", value, unit?.text)]))
        } else {
            guard power > 1 || powers[given] != nil, share.numerator < 1000, let unitOne = GeometryShapes.size("A \(shape) has \(second) 1 cm and \(first) \(text(share)) cm. Work out the \(given)."), let ratio = GeometryValue(Simplify.run(measure.value.exact / unitOne.value.exact)), ratio.size > 0,
                  let value = GeometryValue(.power(ratio.exact, .one / .integer(power))) else { return nil }
            var root = value
            if let near = value.size.rounded(.toNearestOrAwayFromZero) as Double?, abs(near - value.size) < 1e-9 * max(1, near), let whole = GeometryValue(.integer(Int(near))) { root = whole }
            one = root
            let mark = power == 3 ? "³" : "²"
            steps += [Step("Write it all with one letter", "Call the \(second) \(letter). The \(first) is \(said) that, \(firstText). Putting these in the formula gives the \(given).", [MathLine(.symbol(given), .symbol("\(unitOne.value.inSum) × \(letter)\(mark)"))]),
                      Step("Divide to leave \(letter)\(mark)", "", [line("\(letter)\(mark) = \(measure.value.inSum) ÷ (\(unitOne.value.inSum))", ratio, nil)]),
                      Step(power == 3 ? "Take the cube root" : "Take the square root", "", [line("\(letter) = \(power == 3 ? "∛" : "√")\(ratio.isNeat ? ratio.inSum : GeometryValue.short(ratio.size))", root, unit?.text)])]
        }
        if wanted == second { return steps.isEmpty ? nil : finish("\(second) of the \(shape)", words, one, unit, steps) }
        guard let two = GeometryValue(Simplify.run(one.exact * share.expr)) else { return nil }
        if given != first { steps.append(Step("Find the \(first)", "It's \(said) the \(second).", [line(share.double < 1 ? "\(one.inSum) ÷ \(text(GeometryExact(1) / share))" : "\(text(share)) × \(one.inSum)", two, unit?.text)])) }
        if wanted == first { return finish("\(first) of the \(shape)", words, two, unit, steps) }
        // Something else about it: from the two sizes, when they can be written as numbers.
        func plain(_ value: GeometryValue) -> String? { let text = Format.text(value.written); return text.range(of: #"^\d+(?:\.\d+)?$"#, options: .regularExpression) == nil ? nil : text }
        guard let a = plain(one), let b = plain(two), let last = GeometryShapes.size("A \(shape) has \(second) \(a) \(small.text) and \(first) \(b) \(small.text). Work out the \(wanted).") else { return nil }
        return finish("\(wanted) of the \(shape)", words, last.value, unit == nil ? nil : last.unit, steps + last.steps)
    }

    // MARK: Triangles by three sides

    /// "A right-angled triangle has sides 6 cm, 8 cm and 10 cm. Work out the area": the two shorter ones meet at the right angle.
    private static func sides(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\btriangle\b"#), start.has(#"\bright[- ]angled\b"#), !start.has(#"\b(?:prism|hypotenuse|ratio|angle [a-z]\b|not|perpendicular|cost|square|rectangle|circle)\b|(?-i:\b[A-Z]{2,}\b)"#) else { return nil }
        var words = start
        guard let ask = words.take(#"\b\#(verb) (?:the |its )?(area|perimeter)(?: of (?:the |this )?(?:right[- ]angled )?triangle)?"#),
              let found = words.take(#"\b(?:with |has |have |whose |the |its |of |and )*(?:three )?sides?(?: lengths?)?(?: (?:of|are|which|that|measure|have|is|with|lengths?|measuring))* ?\#(number), \#(number),? and \#(number)"#) ?? words.take(#"\b(?:is |are |measures |measuring )?\#(number)(?:,| by|×) ?\#(number)(?:,| by|×)?(?: and)? \#(number)"#),
              let last = GeometryWords.measure(found[9...12]), words.isUsedUp("triangle|right-angled|right|angled|long|sides?") else { return nil }
        var all: [(String, GeometryWords.Measure)] = []
        for (at, name) in [(1, "a"), (5, "b")] { guard var one = GeometryWords.measure(found[at...(at + 3)]) else { return nil }; if one.unit == nil { one.unit = last.unit }; all.append((name, one)) }
        all.append(("c", last))
        guard all.allSatisfy({ !$0.1.isAngle && $0.1.unit?.power ?? 1 == 1 && $0.1.value.size > 0 }), let (known, unit, change) = GeometryUnits.together(all, wanted: nil) else { return nil }
        let sorted = known.values.sorted { $0.size < $1.size }
        // (It has to be right-angled, as it says.)
        guard sorted.count == 3, abs(sorted[0].size * sorted[0].size + sorted[1].size * sorted[1].size - sorted[2].size * sorted[2].size) < 0.01 * sorted[2].size * sorted[2].size else { return nil }
        let steps = change.map { [$0] } ?? [], own = unit.flatMap { GeometryUnit($0) }
        if ask[1].lowercased() == "perimeter" {
            guard let sum = GeometryValue(Simplify.run(.add(sorted.map(\.exact)))) else { return nil }
            return finish("perimeter", words, sum, own, steps + [Step("Add the sides", "", [line(sorted.map(\.inSum).joined(separator: " + "), sum, own?.text)])])
        }
        guard let area = GeometryValue(Simplify.run(.multiply([.half, sorted[0].exact, sorted[1].exact]))) else { return nil }
        return finish("area of the triangle", words, area, own?.raised(2), steps + [Step("Find the two sides at the right angle", "The longest side, \(sorted[2].inSum), is opposite the right angle. The other two are the base and the height.", [line("½ × \(sorted[0].inSum) × \(sorted[1].inSum)", area, own?.raised(2)?.text)])])
    }

    /// "The lengths of the sides of a triangle are in the ratio 3 : 4 : 5. The perimeter is 36 cm. Work out the longest side" (or the area).
    private static func ratio(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\btriangle\b"#), start.has(#"\bratio\b"#), start.has(#"\bperimeter\b"#), !start.has(#"\b(?:angles|similar|isosceles|equilateral|rectangle|not|more|less)\b"#) else { return nil }
        var words = start
        let the = #"(?: of (?:the |a |this )?triangle)?"#
        guard let ask = words.take(#"\b\#(verb) (?:the )?(?:length of (?:the |its )?)?(area|longest side|shortest side|smallest side)\#(the)"#),
              let found = words.take(#"\b(?:the |a |has |with |and )*(?:lengths? of )?(?:the |its )?(?:three )?sides?(?: lengths?)?(?: of)?(?: (?:the|a|this) (?:right[- ]angled )?triangle)?(?: (?:whose lengths )?(?:are|which are|have lengths))? in the ratio (\d+(?:\.\d+)?) ?: ?(\d+(?:\.\d+)?) ?: ?(\d+(?:\.\d+)?)"#),
              let told = words.take(#"\b(?:the |its |has |and |with |a |triangle )*perimeter\#(the)(?: is| of| =)* ?\#(number)"#), let whole = GeometryWords.measure(told[1...4]), !whole.isAngle, whole.unit?.power ?? 1 == 1, whole.value.size > 0, words.isUsedUp("triangle") else { return nil }
        let parts = found[1...3].compactMap(GeometryExact.parse)
        guard parts.count == 3, parts.allSatisfy({ $0.numerator > 0 }) else { return nil }
        let sum = parts.reduce(GeometryExact(0), +), order = parts.sorted { $0.double < $1.double }
        guard order[0].double + order[1].double > order[2].double, let one = GeometryValue(Simplify.run(whole.value.exact / sum.expr)) else { return nil }
        let lengths = order.compactMap { GeometryValue(Simplify.run(one.exact * $0.expr)) }
        guard lengths.count == 3 else { return nil }
        func text(_ value: GeometryExact) -> String { Format.text(value.expr) }
        let unit = whole.unit
        var steps = [Step("Find one part", "There are \(text(sum)) parts in the perimeter.", [line("\(whole.value.inSum) ÷ \(text(sum))", one, unit?.text)])]
        switch ask[1].lowercased() {
        case "longest side": return finish("longest side", words, lengths[2], unit, steps + [Step("Multiply by its share", "", [line("\(one.inSum) × \(text(order[2]))", lengths[2], unit?.text)])])
        case "shortest side", "smallest side": return finish("shortest side", words, lengths[0], unit, steps + [Step("Multiply by its share", "", [line("\(one.inSum) × \(text(order[0]))", lengths[0], unit?.text)])])
        default:
            steps.append(Step("Find the sides", "", zip(order, lengths).map { line("\(one.inSum) × \(text($0))", $1, unit?.text) }))
            let isRight = abs(order[0].double * order[0].double + order[1].double * order[1].double - order[2].double * order[2].double) < 1e-9
            guard isRight else {
                var triangle = GeometryTriangle()
                triangle.labels = ["the shortest side", "the middle side", "the longest side", "the smallest angle", "the middle angle", "the largest angle", "the area", "the perimeter"]
                for at in 0..<3 { triangle.known[at] = lengths[at] }
                guard let found = triangle.find(GeometryTriangle.area) else { return nil }
                return finish("area of the triangle", words, found.value, unit?.raised(2), steps + found.steps)
            }
            guard let area = GeometryValue(Simplify.run(.multiply([.half, lengths[0].exact, lengths[1].exact]))) else { return nil }
            return finish("area of the triangle", words, area, unit?.raised(2), steps + [Step("Find the area", "\(lengths[0].inSum)² + \(lengths[1].inSum)² = \(lengths[2].inSum)², so the triangle is right-angled and the two shorter sides are the base and the height.", [line("½ × \(lengths[0].inSum) × \(lengths[1].inSum)", area, unit?.raised(2)?.text)])])
        }
    }

    // MARK: Shapes with the same perimeter

    private static let even = ["equilateral triangle": 3, "square": 4, "rhombus": 4, "regular pentagon": 5, "regular hexagon": 6, "regular octagon": 8, "regular decagon": 10]

    /// "A square and an equilateral triangle have the same perimeter. The side of the square is 9 cm. Work out the side of the triangle."
    private static func perimeters(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bperimeters?\b"#), start.has(#"\b(?:same|equal)\b"#), !start.has(#"\b(?:twice|half|double|times|not|each|three|area|volume|circle|semicircle)\b"#) else { return nil }
        var words = start
        let every = even.keys.sorted().joined(separator: "|") + "|rectangle"
        guard let pair = words.take(#"\b(?:an? |the )?(\#(every)) and (?:an? |the )?(\#(every)) (?:have|with) (?:the same|equal) perimeters?\b"#)
                ?? words.take(#"\b(?:the )?perimeter of (?:an? |the )?(\#(every)) (?:is|equals) (?:equal to |the same as )?(?:the perimeter of )?(?:an? |the )?(\#(every))\b"#)
                ?? words.take(#"\b(?:an? |the )?(\#(every)) has the same perimeter as (?:an? |the )?(\#(every))\b"#) else { return nil }
        let two = [pair[1].lowercased(), pair[2].lowercased()]
        guard two[0] != two[1] else { return nil }
        func last(_ name: String) -> String { name.split(separator: " ").last.map(String.init) ?? name }
        let short = two.map { "(?:regular |equilateral )?" + last($0) }
        guard let ask = words.take(#"\b\#(verb) (?:the )?(?:length of )?(?:the |each |one |a )?(?:sides?|side length|length of (?:a|each|one) side) of (?:the |this |each side of the )?(\#(short.joined(separator: "|")))\b"#), let to = two.firstIndex(where: { last(ask[1].lowercased()) == last($0) }), let many = even[two[to]] else { return nil }
        let from = 1 - to
        // The other's perimeter: from its side, or a rectangle's two.
        let around: GeometryValue, unit: GeometryUnit?, step: Step
        if two[from] == "rectangle" {
            guard let found = words.take(#"\b(?:the |a |rectangle |is |has |with |of |which |measuring |measures |sides |and |length )*\#(number)(?: long)? (?:by|×|x|and)(?: a)?(?: width)? ?\#(number)(?: wide)?"#), var a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]) else { return nil }
            if a.unit == nil { a.unit = b.unit }
            guard a.unit == b.unit, !a.isAngle, !b.isAngle, a.unit?.power ?? 1 == 1, let sum = GeometryValue(Simplify.run(.two * (a.value.exact + b.value.exact))) else { return nil }
            (around, unit) = (sum, a.unit)
            step = Step("Find the rectangle's perimeter", "", [line("2 × (\(a.value.inSum) + \(b.value.inSum))", sum, unit?.text)])
        } else {
            guard let sides = even[two[from]], let found = words.take(#"\b(?:the |each |a |one |has |with |of |and |is |which )*(?:sides?|side length|length of each side)(?: of (?:the |each side of the )?(?:\#(short[from])))?(?: is| of| =| are| length| has| lengths)* ?\#(number)"#), let side = GeometryWords.measure(found[1...4]), !side.isAngle, side.unit?.power ?? 1 == 1, side.value.size > 0, let sum = GeometryValue(Simplify.run(side.value.exact * .integer(sides))) else { return nil }
            (around, unit) = (sum, side.unit)
            step = Step("Find the \(last(two[from]))'s perimeter", "It has \(sides) equal sides.", [line("\(sides) × \(side.value.inSum)", sum, unit?.text)])
        }
        guard words.isUsedUp(short.joined(separator: "|") + "|perimeter"), let value = GeometryValue(Simplify.run(around.exact / .integer(many))) else { return nil }
        return finish("side of the \(last(two[to]))", words, value, unit, [step, Step("Share it between \(many) equal sides", "The \(last(two[to]))'s perimeter is the same.", [line("\(around.inSum) ÷ \(many)", value, unit?.text)])])
    }
}
