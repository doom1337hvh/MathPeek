import Foundation

/// Similar shapes and scales: a length, area or volume of one from the other's; scale factors and ratios turned from lengths
/// to areas to volumes; enlargements; maps, models and photographs.
enum GeometrySimilar {
    static func problem(_ given: GeometryWords) -> Problem? {
        var given = given
        // Any two circles are similar, and any two squares, spheres or cubes: "Two circles have radii in the ratio 2 : 3".
        given.change(#"\btwo (?:circles|squares|spheres|cubes) have (?:their )?(?:radii|diameters|circumferences|sides|side lengths|edges|perimeters) (?:which are |that are )?in the ratio\b"#, to: "two similar shapes have lengths in the ratio")
        given.change(#"\bthe ratio of the (?:radii|diameters|circumferences|sides|side lengths|edges|perimeters) of two (?:circles|squares|spheres|cubes)\b"#, to: "the ratio of the lengths of two similar shapes")
        guard given.has(#"\b(?:similar|congruent|scale|model|enlarge[ds]?|enlargement|represents?)\b"#) else { return nil }
        let kinds: [(GeometryWords) -> Problem?] = [factors, ratios, pair, enlarged, grown, corners, scale, surveyed, modelled, photo]
        for kind in kinds { if let problem = kind(given) { return problem } }
        return nil
    }

    private static let verb = GeometryWords.verb, number = GeometryWords.quantity, joining = GeometryShapes.joining
    private static let similar = #"(?:mathematically )?similar"#
    /// Things that can be similar, one or more of them.
    private static let thing = #"(?:shapes?|solids?|solid shapes?|figures?|objects?|triangles?|rectangles?|quadrilaterals?|parallelograms?|trapezi(?:a|ums?)|pentagons?|hexagons?|polygons?|cones?|cylinders?|cuboids?|prisms?|pyramids?|bottles?|cups?|mugs?|vases?|jugs?|containers?|tins?|cans?|boxes|box|statues?|candles?|jars?|glasses|glass|bowls?|tanks?|bars?|blocks?|toys?|models?|kites?)"#

    // MARK: From lengths to areas to volumes

    /// 1 for something measured along a line, 2 for an area, 3 for a volume.
    private static func power(_ word: String) -> Int {
        let word = word.lowercased()
        if word.contains("area") || word == "surface" { return 2 }
        return ["volume", "volumes", "capacity", "capacities", "mass", "masses", "weight", "weights"].contains(word) ? 3 : 1
    }

    private static let lengths = #"(?:corresponding |matching |slant |perpendicular |vertical |base )*(?:lengths?|heights?|widths?|sides?|radi(?:us|i)|diameters?|perimeters?|circumferences?|depths?|bases?|edges?)"#
    private static let measured = #"(?:\#(lengths)|(?:total |curved |cross[- ]sectional )*(?:surface )?areas?|volumes?|capacit(?:y|ies)|mass(?:es)?|weights?)"#

    /// The same measurement, however many of it are spoken of: "surface areas" and "surface area".
    private static func name(_ words: String) -> String {
        var word = words.lowercased().replacingOccurrences(of: #"\b(?:corresponding|matching|total) "#, with: "", options: .regularExpression)
        for (many, one) in [("radii", "radius"), ("capacities", "capacity"), ("masses", "mass"), ("bases", "base")] { word = word.replacingOccurrences(of: many, with: one) }
        if word.hasSuffix("s"), !["radius", "mass"].contains(word) { word.removeLast() }
        return word == "edge" ? "side" : word
    }

    private static let powers = ["length", "area", "volume"]
    private static let raised = ["", "²", "³"]

    private static func root(_ value: Expr, _ power: Int) -> Expr { power == 1 ? value : .power(Simplify.run(value), .fraction(1, power)) }

    /// How many times longer, from how many times the area or the volume, as a step.
    private static func lengthStep(_ power: Int, _ factor: GeometryValue, _ from: String) -> Step? {
        guard power > 1, let length = GeometryValue(root(factor.exact, power)) else { return nil }
        return Step("Find the scale factor for length", power == 2 ? "The area scale factor is the length scale factor squared, so take the square root." : "The volume scale factor is the length scale factor cubed, so take the cube root.",
                    [MathLine(.symbol((power == 2 ? "√" : "∛") + factor.inSum), length.isNeat ? length.written : .symbol(GeometryValue.short(length.size)))])
    }

    private static func raiseStep(_ power: Int, _ length: GeometryValue, _ result: GeometryValue) -> Step? {
        guard power > 1 else { return nil }
        return Step("Find the scale factor for \(powers[power - 1])", power == 2 ? "The area scale factor is the length scale factor squared." : "The volume scale factor is the length scale factor cubed.",
                    [MathLine(.symbol(length.inSum + raised[power - 1]), result.isNeat ? result.written : .symbol(GeometryValue.short(result.size)))])
    }

    /// "The area scale factor of two similar shapes is 25. Write down the length scale factor."
    private static func factors(_ start: GeometryWords) -> Problem? {
        var words = start
        let kind = #"(length|linear|area|volume)"#
        guard let asked = words.take(#"\b\#(verb) (?:the )?(?:\#(kind) scale factor|scale factor (?:for|of) (?:the )?(?:their )?(length|area|volume)s?)"#),
              let found = words.take(#"\b(?:the )?(?:\#(kind) scale factor|scale factor (?:for|of) (?:the )?(length|area|volume)s?)(?: (?:of|for|between) (?:the |these )?(?:two )?\#(similar) \#(thing))?(?: is| =| of|:)* ?(\d+(?:\.\d+)?(?: ?/ ?\d+)?)"#),
              let value = Parser.expression(found[3]).flatMap({ GeometryValue($0) }), value.size > 0 else { return nil }
        func size(_ groups: [String]) -> Int { let word = (groups[1] + groups[2]).lowercased(); return word == "area" ? 2 : (word == "volume" ? 3 : 1) }
        let from = size(found), to = size(asked)
        guard from != to, words.isUsedUp("two|similar|mathematically|\(thing)|for|between") else { return nil }
        guard let length = GeometryValue(root(value.exact, from)), let result = GeometryValue(.power(length.exact, .integer(to))) else { return nil }
        let steps = [lengthStep(from, value, ""), raiseStep(to, length, result)].compactMap { $0 }
        return words.problem("\(powers[to - 1]) scale factor", result, unit: nil, steps: steps)
    }

    /// "The surface areas of two similar solids are in the ratio 4 : 9. Write down the ratio of their volumes."
    private static func ratios(_ start: GeometryWords) -> Problem? {
        var words = start
        let them = #"(?:of (?:the |these )?(?:two )?(?:\#(similar) )?\#(thing)|of the two)"#, amount = #"(\d+(?:\.\d+)?) ?: ?(\d+(?:\.\d+)?)"#
        guard words.has(#"\b\#(similar)\b"#),
              let asked = words.take(#"\b\#(verb) (?:the )?ratio (?:of )?(?:their |the )?(\#(measured))(?: \#(them))?"#),
              let found = words.take(#"\b(?:the )?ratio (?:of )?(?:their |the )?(\#(measured))(?: \#(them))?(?: is| =|:)* ?\#(amount)"#) ?? words.take(#"\b(?:the |their )?(\#(measured))(?: \#(them))? (?:are |is )?in the ratio(?: of)? ?\#(amount)"#),
              let a = GeometryExact.parse(found[2]), let b = GeometryExact.parse(found[3]), a.numerator > 0, b.numerator > 0 else { return nil }
        let from = power(found[1].split(separator: " ").last.map(String.init) ?? ""), to = power(asked[1].split(separator: " ").last.map(String.init) ?? "")
        guard from != to, words.isUsedUp("two|similar|mathematically|\(thing)|their") else { return nil }
        // In whole numbers first, so that 8 : 18 is 4 : 9.
        guard let whole = simplest(a, b) else { return nil }
        func exactRoot(_ value: Int) -> Int? {
            let near = Int(pow(Double(value), 1 / Double(from)).rounded())
            return (0..<from).reduce(1) { total, _ in total * near } == value ? near : nil
        }
        var steps: [Step] = []
        guard let x = exactRoot(whole.0), let y = exactRoot(whole.1) else { return nil }
        if from > 1 { steps.append(Step("Find the ratio of lengths", from == 2 ? "Areas are in the ratio of the lengths squared, so take the square root of each part." : "Volumes are in the ratio of the lengths cubed, so take the cube root of each part.", [MathLine(.symbol("\(from == 2 ? "√" : "∛")\(whole.0) : \(from == 2 ? "√" : "∛")\(whole.1)"), .symbol("\(x) : \(y)"))])) }
        func up(_ value: Int) -> Int { (0..<to).reduce(1) { total, _ in total * value } }
        guard x < 10_000, y < 10_000 else { return nil }
        if to > 1 { steps.append(Step(to == 2 ? "Square each part" : "Cube each part", to == 2 ? "Areas are in the ratio of the lengths squared." : "Volumes are in the ratio of the lengths cubed.", [MathLine(.symbol("\(x)\(raised[to - 1]) : \(y)\(raised[to - 1])"), .symbol("\(up(x)) : \(up(y))"))])) }
        return Geometry.told("ratio of the \(powers[to - 1])s", [MathLine(.symbol("\(up(x)) : \(up(y))"))], steps)
    }

    private static func simplest(_ a: GeometryExact, _ b: GeometryExact) -> (Int, Int)? {
        guard let ratio = (a / b).rational else { return nil }
        return (ratio.numerator, ratio.denominator)
    }

    // MARK: Two similar things

    /// "Two similar cylinders have heights 5 cm and 15 cm. The volume of the smaller cylinder is 30 cm³. Find the volume of the larger."
    private static func pair(_ start: GeometryWords) -> Problem? {
        var words = start
        // "Shape A is similar to shape B": the two of them are.
        words.change(#"(?<![A-Za-z])(\#(thing) (?-i:[A-Z])) (?:is|and) (?:mathematically )?similar to (\#(thing) (?-i:[A-Z]))(?![A-Za-z])"#, to: "$1 and $2 are similar")
        guard words.has(#"\b\#(similar)\b"#), !words.has(#"(?-i:\b[A-Z]{3,}\b)"#) else { return nil }
        // (Similar solids of the same material: their masses are in the ratio of their volumes. One unit of mass throughout.)
        var mass: String?
        if words.has(#"\b(?:mass|weigh)"#) {
            while let found = words.groups(#"(\d) ?(kg|g|kilograms?|grams?|tonnes?)(?![A-Za-z/])"#) {
                let unit = ["kilogram": "kg", "kilograms": "kg", "gram": "g", "grams": "g"][found[2].lowercased()] ?? found[2].lowercased()
                guard mass == nil || mass == unit else { return nil }
                mass = unit
                words.change(#"(?<=\d) ?(?:kg|g|kilograms?|grams?|tonnes?)(?![A-Za-z/])"#, to: "")
            }
        }
        // Which of the two is spoken of: the smaller or the larger, or by its letter.
        var letters: [String] = []
        if let found = words.groups(#"(?<![A-Za-z])(?:\#(thing) )?((?-i:[A-Z])) and (?:\#(thing) )?((?-i:[A-Z])) are (?:two )?\#(similar)"#) ?? words.groups(#"\btwo \#(similar) \#(thing),? ((?-i:[A-Z])) and ((?-i:[A-Z]))(?![A-Za-z])"#) {
            letters = [found[1], found[2]]
            _ = words.take(#"(?<![A-Za-z])(?:\#(thing) )?(?-i:[A-Z]) and (?:\#(thing) )?(?-i:[A-Z]) are (?:two )?\#(similar)(?: \#(thing))?"#) ?? words.take(#"\btwo \#(similar) \#(thing),? (?-i:[A-Z]) and (?-i:[A-Z])(?![A-Za-z]),?"#)
        }
        let which = letters.isEmpty ? #"(?:the )?(smaller|larger|small|large|bigger|big)(?: (?:one|\#(thing)))?"# : #"(?:the )?(?:\#(thing) )?((?-i:\#(letters.joined(separator: "|"))))(?![A-Za-z])"#
        func side(_ word: String) -> Int { letters.isEmpty ? (word.lowercased().hasPrefix("s") ? 0 : 1) : (letters.firstIndex(of: word) ?? 0) }
        var facts: [(name: String, power: Int, side: Int, measure: GeometryWords.Measure)] = []
        func kind(_ words: String) -> Int { power(words.split(separator: " ").last.map(String.init) ?? "") }
        func add(_ what: String, _ at: Int, _ measure: GeometryWords.Measure?) -> Bool {
            guard let measure, !measure.isAngle, measure.value.size > 0 else { return false }
            let isMass = what.lowercased().hasPrefix("mass") || what.lowercased().hasPrefix("weight")
            guard isMass ? measure.unit == nil : (measure.unit == nil || measure.unit?.power == kind(what)) else { return false }
            guard !facts.contains(where: { $0.name == name(what) && $0.side == at }) else { return false }
            facts.append((name(what), kind(what), at, measure))
            return true
        }
        // What's asked for.
        var asked: (name: String, power: Int, side: Int)?
        if let found = words.take(#"\b\#(verb) (?:the )?(?:exact )?(\#(measured)) of \#(which)"#) { asked = (name(found[1]), kind(found[1]), side(found[2])) }
        else if let found = words.take(#"\b\#(verb) (?:the )?(\#(measured)) (?:that )?\#(which) (?:holds?|has)"#) { asked = (name(found[1]), kind(found[1]), side(found[2])) }
        else if let found = words.take(#"\bhow (much|many litres|many ml) (?:water |liquid )?(?:does|can|will|would) \#(which) hold"#) { asked = ("capacity", 3, side(found[2])); if words.form.unit == nil, found[1].lowercased() != "much" { words.form.unit = GeometryUnit(String(found[1].dropFirst(5))) } }
        else if let found = words.take(#"\bhow (tall|high|wide|long|deep) is \#(which)"#) { asked = (["tall": "height", "high": "height", "wide": "width", "long": "length", "deep": "depth"][found[1].lowercased()] ?? "", 1, side(found[2])) }
        guard let asked else { return nil }
        // A pair of measurements: named in order for letters, or the smaller one first or last.
        let both = letters.isEmpty ? #"(?: of (?:the |these )?(?:two )?(?:\#(similar) )?(?:\#(thing)))?"# : #"(?: of (?:the )?(?:\#(thing) )?(?-i:\#(letters[0])) and (?:\#(thing) )?(?-i:\#(letters[1])))?"#
        while let found = words.take(#"\b(?:the |their |has |have |with )*(\#(measured))\#(both)(?: are| of| is|:| =)* ?\#(number),? and \#(number)(?: respectively)?"#) {
            guard var a = GeometryWords.measure(found[2...5]), let b = GeometryWords.measure(found[6...9]), a.value.size != b.value.size else { return nil }
            if a.unit == nil { a.unit = b.unit }
            // (500 ml is less than 1.372 litres.)
            guard let (sizes, _, _) = GeometryUnits.together([("a", a), ("b", b)], wanted: nil), let x = sizes["a"]?.size, let y = sizes["b"]?.size, x != y else { return nil }
            let first = letters.isEmpty ? (x < y ? 0 : 1) : 0
            guard add(found[1], first, a), add(found[1], 1 - first, b) else { return nil }
        }
        // "The ratio of the volume of A to the volume of B is 27 : 125."
        if !letters.isEmpty, let found = words.take(#"\b(?:the )?ratio of (?:the )?(\#(measured)) of (?:the )?(?:\#(thing) )?((?-i:[A-Z])) to (?:the )?(?:(\#(measured)) of )?(?:the )?(?:\#(thing) )?((?-i:[A-Z]))(?: is| =|:| are)* ?(\d+(?:\.\d+)?) ?: ?(\d+(?:\.\d+)?)"#) {
            guard found[3].isEmpty || name(found[3]) == name(found[1]), Set([found[2], found[4]]) == Set(letters) else { return nil }
            let (x, y) = found[2] == letters[0] ? (found[5], found[6]) : (found[6], found[5])
            words = words.adding(" the ratio of the \(found[1]) is \(x) : \(y) ")
        }
        // A ratio of two of them.
        var ratio: (name: String, power: Int, small: GeometryExact, large: GeometryExact)?
        if let found = words.take(#"\b(?:the )?ratio (?:of )?(?:their |the )?(\#(measured))\#(both)(?: is| =|:| are)* ?(\d+(?:\.\d+)?) ?: ?(\d+(?:\.\d+)?)"#) ?? words.take(#"\b(?:the |their )?(\#(measured))\#(both) (?:are |is )?in the ratio(?: of)? ?(\d+(?:\.\d+)?) ?: ?(\d+(?:\.\d+)?)"#) {
            guard var a = GeometryExact.parse(found[2]), var b = GeometryExact.parse(found[3]), a.numerator > 0, b.numerator > 0, a != b else { return nil }
            if letters.isEmpty, a > b { (a, b) = (b, a) }
            ratio = (name(found[1]), kind(found[1]), a, b)
        }
        // "… have a length scale factor of 3": the larger is that many times the smaller.
        if ratio == nil, letters.isEmpty, let found = words.take(#"\b(?:have |has |with |the |a |an |and |their )*(?:(length|linear|area|volume) )?scale factor(?: (?:for|of) (?:their )?(length|area|volume)s?)?(?: is| of| =|:)* ?(\d+(?:\.\d+)?)(?! ?[:/])"#), let many = GeometryExact.parse(found[3]), many.double > 1 {
            let word = (found[1] + found[2]).lowercased()
            ratio = ("", word == "area" ? 2 : (word == "volume" ? 3 : 1), GeometryExact(1), many)
        }
        // One at a time: "The volume of cone A is 27 cm³", "The smaller bottle holds 400 ml", "The larger is 15 cm tall".
        while let found = words.take(#"\b(?:the )?(\#(measured)) of \#(which)\#(joining)\#(number)"#) { guard add(found[1], side(found[2]), GeometryWords.measure(found[3...6])) else { return nil } }
        while let found = words.take(#"(?<![A-Za-z])\#(which) (?:has|with) (?:an? )?(\#(measured))\#(joining)\#(number)"#) { guard add(found[2], side(found[1]), GeometryWords.measure(found[3...6])) else { return nil } }
        while let found = words.take(#"(?<![A-Za-z])\#(which) (?:holds|contains|can hold|has a capacity of) \#(number)"#) { guard add("capacity", side(found[1]), GeometryWords.measure(found[2...5])) else { return nil } }
        while let found = words.take(#"(?<![A-Za-z])\#(which) (?:is|has) \#(number) (tall|high|wide|long|deep)\b"#) {
            guard add(["tall": "height", "high": "height", "wide": "width", "long": "length", "deep": "depth"][found[6].lowercased()] ?? "", side(found[1]), GeometryWords.measure(found[2...5])) else { return nil }
        }
        guard words.isUsedUp("two|similar|mathematically|\(thing)|both|full") else { return nil }
        // What the one asked for is worked from: the same measurement of the other thing.
        func alike(_ a: String, _ b: String) -> Bool {
            let holds: Set<String> = ["volume", "capacity"]
            return a == b || (holds.contains(a) && holds.contains(b))
        }
        guard let given = facts.first(where: { alike($0.name, asked.name) && $0.side != asked.side }), !facts.contains(where: { alike($0.name, asked.name) && $0.side == asked.side }) else { return nil }
        // How many times bigger the one asked for is, from a pair of the same thing.
        var steps: [Step] = [], factor: GeometryValue?, from = 1, used = 1
        if let ratio {
            guard facts.count == 1 else { return nil }
            let (a, b) = asked.side == 0 ? (ratio.small, ratio.large) : (ratio.large, ratio.small)
            factor = GeometryValue((a / b).expr)
            from = ratio.power
            steps.append(Step("Find the scale factor for \(powers[from - 1])", "Divide the part of the ratio for the one that's asked about by the other part.", [MathLine(.symbol("\(Format.text(a.expr)) ÷ \(Format.text(b.expr))"), factor?.exact ?? .zero)]))
        } else {
            guard let one = facts.first(where: { fact in !alike(fact.name, asked.name) && fact.side == asked.side }), let other = facts.first(where: { alike($0.name, one.name) && $0.side != asked.side }),
                  let (known, unit, change) = GeometryUnits.together([("one", one.measure), ("other", other.measure)], wanted: nil), let a = known["one"], let b = known["other"] else { return nil }
            _ = unit
            if let change { steps.append(change) }
            factor = GeometryValue(a.exact / b.exact)
            from = one.power
            used = 3
            guard facts.count == used else { return nil }
            steps.append(Step("Find the scale factor for \(powers[from - 1])", "Divide the \(one.name) of the one that's asked about by the \(other.name) of the other.", [MathLine(.symbol("\(a.inSum) ÷ \(b.inSum)"), factor?.isNeat ?? false ? factor?.exact ?? .zero : .number(.real(factor?.size ?? 0)))]))
        }
        guard let factor, let length = GeometryValue(root(factor.exact, from)), let scale = from == asked.power ? factor : GeometryValue(.power(length.exact, .integer(asked.power))) else { return nil }
        if from != asked.power {
            if let step = lengthStep(from, factor, "") { steps.append(step) }
            if let step = raiseStep(asked.power, length, scale) { steps.append(step) }
        }
        guard var value = GeometryValue(given.measure.value.exact * scale.exact) else { return nil }
        steps.append(Step("Multiply the \(given.name) you know by it", "It's the scale factor for \(powers[asked.power - 1]), so it turns one \(given.name) into the other.", [MathLine(parts: [.symbol("\(given.measure.value.inSum) × \(scale.isNeat ? scale.inSum : GeometryValue.short(scale.size))"), value.isNeat ? value.written : .number(.real(value.size))], suffix: given.measure.unit?.text)]))
        var unit = given.measure.unit
        if let wanted = words.form.unit {
            guard let from = unit, let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
            if let step = new.step { steps.append(step) }
            (value, unit) = (new.value, wanted)
        }
        return words.problem("\(asked.name) of the other", value, unit: unit, suffix: asked.name.hasPrefix("mass") || asked.name.hasPrefix("weight") ? mass : nil, steps: steps)
    }

    /// "A model car is 9 cm long. The real car is 4.5 m long and 1.8 m wide. Work out the width of the model": the pair of
    /// lengths told for both gives the scale.
    private static func modelled(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bmodel\b"#), start.has(#"\b(?:real|actual|full[- ]size)\b"#), !start.has(#"\bscale\b|1 ?:|\b(?:area|volume|mass|weight|weighs|not|each|total|times|number|many)\b"#) else { return nil }
        var words = start
        let kinds = ["long": "length", "high": "height", "tall": "height", "wide": "width", "length": "length", "height": "height", "width": "width", "wingspan": "wingspan"]
        let what = "(length|height|width|wingspan)", who = #"(?:the |a |an |scale )*(model|real|actual|full[- ]size)(?: (?:of (?:the |a |an )?)?(?!is\b|has\b)[a-z]+)?"#
        func isModel(_ word: String) -> Bool { word.lowercased() == "model" }
        guard let ask = words.take(#"\b\#(verb) (?:the )?\#(what) of \#(who)"#), let asked = kinds[ask[1].lowercased()] else { return nil }
        // ("…4.5 m long and 1.8 m wide": two of the same one's.)
        words.change("\\b" + who + #" is (\d+(?:\.\d+)?) ?(mm|cm|m|km) (long|high|tall|wide),? and (?:is )?(\d+(?:\.\d+)?) ?(mm|cm|m|km) (long|high|tall|wide)\b"#, to: "the $1 is $2 $3 $4. the $1 is $5 $6 $7")
        var facts: [(isModel: Bool, kind: String, measure: GeometryWords.Measure)] = []
        func add(_ who: String, _ kind: String, _ measure: GeometryWords.Measure?) -> Bool {
            guard let measure, let kind = kinds[kind.lowercased()], !measure.isAngle, measure.unit?.power == 1, measure.value.size > 0, !facts.contains(where: { $0.isModel == isModel(who) && $0.kind == kind }) else { return false }
            facts.append((isModel(who), kind, measure))
            return true
        }
        while let found = words.take("\\b" + who + #" is \#(number) (long|high|tall|wide)\b"#) { guard facts.count < 4, add(found[1], found[6], GeometryWords.measure(found[2...5])) else { return nil } }
        while let found = words.take("\\b" + who + #" has (?:a )?\#(what) (?:of )?\#(number)"#) { guard facts.count < 4, add(found[1], found[2], GeometryWords.measure(found[3...6])) else { return nil } }
        while let found = words.take(#"\b(?:the )?\#(what) of \#(who) is \#(number)"#) { guard facts.count < 4, add(found[2], found[1], GeometryWords.measure(found[3...6])) else { return nil } }
        let toModel = isModel(ask[2])
        guard facts.count == 3, words.isUsedUp(""), !facts.contains(where: { $0.isModel == toModel && $0.kind == asked }), let from = facts.first(where: { $0.isModel != toModel && $0.kind == asked }), let other = facts.first(where: { $0.kind != asked && $0.isModel }), let real = facts.first(where: { $0.kind == other.kind && !$0.isModel }),
              let unit = other.measure.unit, let far = real.measure.unit, let same = GeometryUnits.changed(real.measure.value, from: far, to: unit), let factor = GeometryValue(Simplify.run(same.value.exact / other.measure.value.exact)), factor.size > 1,
              let value = GeometryValue(Simplify.run(toModel ? from.measure.value.exact / factor.exact : from.measure.value.exact * factor.exact)), let own = from.measure.unit else { return nil }
        // (In the unit that size of thing is told in.)
        let wanted = words.form.unit ?? (toModel ? unit : far)
        guard let new = GeometryUnits.changed(value, from: own, to: wanted) else { return nil }
        func shown(_ value: GeometryValue) -> Expr { value.isNeat ? value.written : .number(.real(value.size)) }
        let steps = (same.step.map { [$0] } ?? []) + [Step("Find the scale factor", "The real one's \(other.kind) over the model's.", [MathLine(.symbol("\(same.value.inSum) ÷ \(other.measure.value.inSum)"), shown(factor))]),
                                                      Step(toModel ? "Divide the real \(asked) by it" : "Multiply the model's \(asked) by it", toModel ? "The model is smaller, and every length on it shrinks by the same factor." : "The real one is bigger, and every length on it grows by the same factor.", [MathLine(.symbol("\(from.measure.value.inSum) \(toModel ? "÷" : "×") \(factor.inSum)"), shown(value), suffix: own.text)])] + (new.step.map { [$0] } ?? [])
        return words.problem("\(asked) of the \(toModel ? "model" : "real one")", new.value, unit: wanted, steps: steps)
    }

    // MARK: Areas on a map, and a model's scale

    /// "The scale on a map is 1 : 25 000. A lake has an area of 8 cm² on the map. Work out its real area in km²": the scale
    /// squared. "A model boat is 30 cm long. The real boat is 7.5 m long. Work out the scale": one length over the other.
    private static func surveyed(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bmap\b|\bmodel\b|\bplan\b|\bscale drawing\b"#), start.has(#"\bscale\b"#), !start.has(#"\b(?:volume|mass|not|each|total|times|perimeter)\b"#) else { return nil }
        var words = start
        if words.has(#"\barea\b"#) {
            // ("1 cm to 2 km", "1 cm represents 2 km": both in the same unit.)
            let pair = #"(?<![\d.])(\d+) ?(cm|mm) (?:to|represents|for|is|=|:) (\d+(?:\.\d+)?) ?(m|km)\b(?! ?(?:\^|²|squared))"#
            if let found = words.groups(pair), let small = GeometryExact.parse(found[1]), small.numerator > 0, let big = GeometryExact.parse(found[3]) {
                let factor = big * GeometryExact((found[4].lowercased() == "km" ? 1_000_000 : 1000) / (found[2].lowercased() == "cm" ? 10 : 1)) / small
                guard factor.double.rounded() == factor.double, factor.double < 100_000_000 else { return nil }
                words.change(pair, to: "1 : \(Int(factor.double))")
            }
            guard let told = words.take(#"\b(?:(?:the |a )?(?:map |plan )?(?:is |has |drawn |with |using |on |to )*(?:a |the )?scale(?: (?:on|of) (?:the |a )?(?:map|plan|scale drawing))?(?: (?:is|of))*:? ?)1 ?: ?(\d+)(?![\d.]*\d)"#), let factor = Int(told[1]), factor > 1, factor < 100_000_000,
                  let ask = words.take(#"\b\#(verb) (?:the |its )?(real|actual|true)? ?area(?: of (?:the |this )?(?:(real|actual) )?(?!map\b|plan\b)[a-z]+)?( on the (?:map|plan))?"#), let found = words.take(#"\b(?:the |an? |has |with |its |of )*(real |actual )?area(?: of (?:the |a )?(?!map\b|plan\b)[a-z]+)?( on the (?:map|plan))?(?: is| of| =|,)* ?\#(number)( on the (?:map|plan))?"#), let measure = GeometryWords.measure(found[3...6]), let unit = measure.unit, unit.power == 2, measure.value.size > 0 else { return nil }
            let toReal = ask[3].isEmpty, isReal = !(ask[1] + ask[2]).isEmpty, isSmall = !(found[2] + found[7]).isEmpty || words.take(#"\bon the (?:map|plan),? ?"#) != nil, isBig = !found[1].isEmpty
            guard toReal ? (isSmall && !isBig) : (!isReal && !isSmall), toReal || isBig || start.has(#"\barea (?:of |is )?(?:the |a )?(?!map\b|plan\b)[a-z]+"#), words.isUsedUp("map|plan|scale drawing|(?:a|the) (?:lake|field|park|forest|town|island|garden|wood|farm|reservoir|playground|city|country|room|building|school)|on"),
                  let square = GeometryValue(Simplify.run(.power(.integer(factor), .two))), let answer = GeometryValue(Simplify.run(toReal ? measure.value.exact * square.exact : measure.value.exact / square.exact)) else { return nil }
            var steps = [Step("Square the scale", "Areas change by the scale squared.", [MathLine(.symbol("\(factor)²"), square.written)]),
                         Step(toReal ? "Multiply the area on the map by it" : "Divide the real area by it", toReal ? "The real area is bigger than the one on the map or plan." : "The area on the map or plan is smaller than the real one.", [MathLine(.symbol("\(measure.value.inSum) \(toReal ? "×" : "÷") \(square.inSum)"), answer.isNeat ? answer.written : .number(.real(answer.size)), suffix: unit.text)])]
            guard let wanted = words.form.unit ?? GeometryUnit(toReal ? "m" : "cm", power: 2), wanted.power == 2, let new = GeometryUnits.changed(answer, from: unit, to: wanted) else { return nil }
            if let step = new.step { steps.append(step) }
            return words.problem(toReal ? "real area" : "area on the map", new.value, unit: wanted, steps: steps)
        }
        guard words.take(#"\b(?:\#(verb)|write|give) (?:down )?(?:the )?scale(?: (?:of|used for|on) (?:the |this )?(?:model|map|plan|scale drawing|drawing))?"#) != nil || words.take(#"\bwhat scale (?:is|was|has been) used\b"#) != nil else { return nil }
        _ = words.takeAll(#"\b(?:in the form |as a ratio(?: in the form)? ?|as )?1 ?: ?(?-i:[a-z])\b(?:,? where (?-i:[a-z]) is (?:an integer|a whole number))?|\bas a ratio\b"#)
        let long = "(?:long|high|tall|wide|in length|in height)", what = #"(?:length|height|width|wingspan)"#
        guard let small = words.take(#"\b(?:the |a |an |scale )*(?:(?:\#(what) of (?:the |a )?)?model(?: (?:of (?:the |a |an )?)?[a-z]+)?) (?:is|has a \#(what) of|has \#(what)) \#(number)(?: \#(long))?"#), let big = words.take(#"\b(?:the |a |an )*(?:\#(what) of (?:the |a )?)?(?:real|actual|full[- ]size)(?: [a-z]+)?(?: [a-z]+)? (?:is|has a \#(what) of|has \#(what)) \#(number)(?: \#(long))?"#),
              let a = GeometryWords.measure(small[1...4]), let b = GeometryWords.measure(big[1...4]), let from = b.unit, let to = a.unit, from.power == 1, to.power == 1, words.isUsedUp(""), words.form.unit == nil, !words.form.isRounded,
              let same = GeometryUnits.changed(b.value, from: from, to: to), let ratio = GeometryValue(Simplify.run(same.value.exact / a.value.exact)), let whole = ratio.exact.number?.integer, whole > 1 else { return nil }
        return Geometry.told("scale", [MathLine(.symbol("1 : \(whole)"))], (same.step.map { [$0] } ?? []) + [Step("Divide the real length by the model's", "That's how many times as long the real one is.", [MathLine(.symbol("\(same.value.inSum) ÷ \(a.value.inSum)"), .integer(whole))])])
    }

    // MARK: Enlargements

    /// "A square of side 4 cm is enlarged by scale factor 3. Work out the perimeter of the enlarged square": every length in it
    /// that many times as long, and then a question about a shape like any other.
    private static func grown(_ start: GeometryWords) -> Problem? {
        let shape = "square|rectangle|circle|semicircle|right-angled triangle|equilateral triangle|triangle|cube|cuboid|cylinder|cone|sphere"
        var words = start
        guard !words.has(#"\bcentre\b|\bcoordinates\b|\bnot\b|\bangle\b"#),
              let found = words.take(#"\b(?:(?:and|which|that|it|this (?:\#(shape))|the (?:\#(shape))) )*(?:is |are )?enlarged (?:by|with|using) (?:an? |the )?(?:length |linear )?scale factor (?:of )?-?(\d+(?:\.\d+)?)(?![\d/]| /)(?: to (?:give|make|form) (?:an? |the )?(?:new |larger |bigger )?(?:\#(shape)))?"#),
              let factor = Double(found[1]), factor > 0, factor != 1 else { return nil }
        // (Only what's asked for is of the new one; everything given is of the old.)
        let isNew = #"(?:the )?(?:new|enlarged|image|larger|bigger) (?=(?:\#(shape))\b)"#
        guard words.has(#"\b\#(verb) (?:the )?[a-z ]*? of \#(isNew)"#) else { return nil }
        words.change(#"\bof \#(isNew)"#, to: "of the ")
        guard !words.has(#"\b(?:new|enlarged|image|larger|bigger|original|old|smaller|more|less|twice)\b"#) else { return nil }
        // Every number has to be a length, and one that comes out short enough to write.
        let text = words.rest, whole = NSRange(text.startIndex..., in: text)
        guard let sizes = Patterns.expression(pattern: #"(?<![\d.])(\d+(?:\.\d+)?)( ?)(mm|cm|km|m)?(?![\d^a-zA-Zπ√°%/]|\.\d| ?(?:mm|cm|km|m)\^)"#)?.matches(in: text, range: whole), !sizes.isEmpty,
              Patterns.expression(pattern: #"\d+(?:\.\d+)?"#)?.numberOfMatches(in: text, range: whole) == sizes.count else { return nil }
        var new = text, lines: [MathLine] = []
        for match in sizes.reversed() {
            func part(_ at: Int) -> String { Range(match.range(at: at), in: text).map { String(text[$0]) } ?? "" }
            guard let old = Double(part(1)), let range = Range(match.range, in: text) else { return nil }
            let size = (old * factor * 1e4).rounded() / 1e4
            guard abs(size - old * factor) < 1e-9 else { return nil }
            let said = size == size.rounded() ? String(Int(size)) : String(size)
            // (From the last one back, so the places of the ones before it still hold.)
            let from = text.distance(from: text.startIndex, to: range.lowerBound), length = text.distance(from: range.lowerBound, to: range.upperBound)
            let start = new.index(new.startIndex, offsetBy: from)
            new.replaceSubrange(start..<new.index(start, offsetBy: length), with: said + part(2) + part(3))
            lines.insert(MathLine(parts: [.symbol("\(part(1)) × \(found[1])"), .symbol(said)], suffix: part(3).isEmpty ? nil : part(3)), at: 0)
        }
        words.change("(?s)^.+$", to: NSRegularExpression.escapedTemplate(for: new))
        guard var problem = GeometryShapes.problem(words) else { return nil }
        problem.lead.insert(Step("Find the lengths of the enlarged shape", "Every length is \(found[1]) times as long.", lines), at: 0)
        return problem
    }

    /// "A shape is enlarged by scale factor 3. The area of the original shape is 7 cm². Work out the area of the enlarged shape."
    private static func enlarged(_ start: GeometryWords) -> Problem? {
        var words = start
        // "Shape P is enlarged by scale factor 4 to give shape Q": P is the original, and Q the new one.
        if let found = words.groups(#"(?:\#(thing) )?(?<![A-Za-z])((?-i:[A-Z]{1,4})) is (?:enlarged|mapped)[^.]*? to (?:give|make|form|get|produce) (?:an? |the )?(?:\#(thing) )?((?-i:[A-Z]{1,4}))(?![A-Za-z])"#), found[1] != found[2], found[1] != "A" || words.has(#"\#(thing) A\b"#) {
            words.change(#"(?<=to )(give|make|form|get|produce) (?:an? |the )?(?:\#(thing) )?(?-i:\#(found[2]))(?![A-Za-z])"#, to: "$1 a new shape")
            for (letter, name) in [(found[1], "original"), (found[2], "enlarged")] { words.change(#"(?:\b(?:the )?\#(thing) |(?<![A-Za-z]))(?-i:\#(letter))(?![A-Za-z])"#, to: "the \(name) shape") }
            words.change(#"the original shape(?= is enlarged)"#, to: "a shape")
        }
        guard let found = words.take(#"\b(?:an? |the |this |it )?(?:\#(thing) )?(?:(?-i:[A-Z]{1,4}) )?(?:is |are )?(?:enlarged|enlargement)(?: by| with| using| of)?(?: an?| the)? ?scale factor(?: of)? (-?\d+(?:\.\d+)?(?: ?/ ?\d+)?|½|⅓|¼|⅔|¾)(?: (?:to (?:give|make|form|get)|giving) (?:an? |the )?(?:new |larger |smaller |enlarged |similar )?(?:\#(thing))(?: (?-i:[A-Z]))?)?"#), !words.has(#"\bcentre\b|\bcoordinates\b"#) else { return nil }
        let fractions = ["½": "1/2", "⅓": "1/3", "¼": "1/4", "⅔": "2/3", "¾": "3/4"]
        let text = (fractions[found[1]] ?? found[1]).replacingOccurrences(of: "-", with: "")
        guard let factor = Parser.expression(text).flatMap({ GeometryValue($0) }), factor.size > 0 else { return nil }
        let new = #"(?:the )?(?:new |enlarged |image|enlargement|larger |bigger )(?: ?(?:\#(thing)))?"#, old = #"(?:the )?(?:original |first |smaller |old |object)(?: ?(?:\#(thing)))?"#
        guard let asked = words.take(#"\b\#(verb) (?:the )?(new |original )?(\#(measured))(?: of (?:(\#(new))|(\#(old))))?"#), !(asked[1] + asked[3] + asked[4]).isEmpty else { return nil }
        let wantsNew = asked[1].lowercased().hasPrefix("new") || !asked[3].isEmpty, what = name(asked[2]), power = power(asked[2].split(separator: " ").last.map(String.init) ?? "")
        // The same measurement of the other one; or, for a rectangle, its sides.
        var value: GeometryValue?, unit: GeometryUnit?, steps: [Step] = []
        let given = #"(?:the |its |with |has |have |an |a |of )*(new |original )?(\#(measured))(?: of (?:(\#(new))|(\#(old))|(?:the |this |an? )?(?:\#(thing))|(?-i:[A-Z])))?\#(joining)\#(number)"#
        if let found = words.take(given), let measure = GeometryWords.measure(found[5...8]) {
            let isNew = found[1].lowercased().hasPrefix("new") || !found[3].isEmpty
            guard name(found[2]) == what, isNew != wantsNew, measure.unit == nil || measure.unit?.power == power else { return nil }
            (value, unit) = (measure.value, measure.unit)
        } else if wantsNew, words.has(#"\brectangle\b"#), ["perimeter", "area"].contains(what), let found = words.take(#"(?:which |that )?(?:measures|measuring|is|of|with sides(?: of)?|has sides(?: of)?|has dimensions|with dimensions)?(?: length| sides)? ?\#(number) (?:by|×|x|and) \#(number)"#),
                  var a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]) {
            if a.unit == nil { a.unit = b.unit }
            guard a.unit == b.unit, a.unit?.power ?? 1 == 1 else { return nil }
            value = GeometryValue(what == "area" ? a.value.exact * b.value.exact : .integer(2) * (a.value.exact + b.value.exact))
            unit = a.unit?.raised(power)
            guard let value else { return nil }
            steps.append(Step("Find the \(what) of the original", what == "area" ? "Length × width." : "Add up all four sides.", [MathLine(parts: [.symbol(what == "area" ? "\(a.value.inSum) × \(b.value.inSum)" : "2 × (\(a.value.inSum) + \(b.value.inSum))"), value.written], suffix: unit?.text)]))
        }
        guard let value, words.isUsedUp("\(thing)|shape|new|original|enlarged|image|(?-i:[A-Z])"), let scale = GeometryValue(.power(factor.exact, .integer(power))) else { return nil }
        if let step = raiseStep(power, factor, scale) { steps.append(step) }
        guard var answer = GeometryValue(wantsNew ? value.exact * scale.exact : value.exact / scale.exact) else { return nil }
        steps.append(Step(wantsNew ? "Multiply the original \(what) by \(power == 1 ? "the scale factor" : "it")" : "Divide the new \(what) by \(power == 1 ? "the scale factor" : "it")", !wantsNew ? "The original is before the enlargement, so undo it." : (power == 1 ? "Every length changes by the scale factor, so the \(what) does too." : "It's the scale factor for \(powers[power - 1])."), [MathLine(parts: [.symbol("\(value.inSum) \(wantsNew ? "×" : "÷") \(scale.inSum)"), answer.isNeat ? answer.written : .number(.real(answer.size))], suffix: unit?.text)]))
        if let wanted = words.form.unit {
            guard let from = unit, let new = GeometryUnits.changed(answer, from: from, to: wanted) else { return nil }
            if let step = new.step { steps.append(step) }
            (answer, unit) = (new.value, wanted)
        }
        return words.problem("\(what) of the \(wantsNew ? "enlarged" : "original") shape", answer, unit: unit, steps: steps)
    }

    /// "Triangles ABC and PQR are similar. AB = 4 cm, BC = 6 cm, PQ = 10 cm. Find QR.": the corners are named in matching order.
    private static func corners(_ start: GeometryWords) -> Problem? {
        var words = start
        // Congruent shapes are the same size: a side or an angle is the one it matches.
        if let same = congruent(start) { return same }
        let label = #"((?-i:[A-Z]{3,5}))"#
        guard let found = words.take(#"(?:\#(thing) )?\#(label) and (?:\#(thing) )?\#(label) are \#(similar)(?: \#(thing))?"#) ?? words.take(#"(?:\#(thing) )?\#(label) is \#(similar) to (?:\#(thing) )?\#(label)"#) ?? words.take(#"\bsimilar \#(thing),? \#(label) and \#(label)"#) else { return nil }
        let first = found[1].map(String.init), second = found[2].map(String.init)
        guard first.count == second.count, Set(first).count == first.count, Set(second).count == second.count, Set(first).isDisjoint(with: Set(second)) else { return nil }
        // A side as the places of its two ends.
        func place(_ side: String) -> (at: Int, ends: Set<Int>)? {
            let ends = side.map(String.init)
            for (index, shape) in [first, second].enumerated() {
                let places = ends.compactMap { shape.firstIndex(of: $0) }
                if places.count == 2, places[0] != places[1] { return (index, Set(places)) }
            }
            return nil
        }
        let two = #"((?-i:[A-Z]{2}))(?![A-Za-z])"#
        guard let asked = words.take(#"\b\#(verb) (?:the )?(?:length of )?(?:the )?(?:side )?\#(two)"#), let target = place(asked[1]) else { return nil }
        var sides: [(at: Int, ends: Set<Int>, measure: GeometryWords.Measure)] = []
        while let found = words.take(#"(?<![A-Za-z])(?:the )?(?:length of )?(?:side )?\#(two)\#(joining)\#(number)"#) {
            guard let at = place(found[1]), let measure = GeometryWords.measure(found[2...5]), !measure.isAngle, measure.unit?.power ?? 1 == 1, measure.value.size > 0 else { return nil }
            sides.append((at.at, at.ends, measure))
        }
        guard sides.count == 3, words.isUsedUp("two|similar|mathematically|\(thing)"), let match = sides.first(where: { $0.at != target.at && $0.ends == target.ends }) else { return nil }
        let rest = sides.filter { !($0.at == match.at && $0.ends == match.ends) }
        guard rest.count == 2, rest[0].ends == rest[1].ends, let mine = rest.first(where: { $0.at == target.at }), let other = rest.first(where: { $0.at != target.at }),
              let (known, unit, change) = GeometryUnits.together([("match", match.measure), ("mine", mine.measure), ("other", other.measure)], wanted: nil), let m = known["match"], let a = known["mine"], let b = known["other"],
              let factor = GeometryValue(a.exact / b.exact), var value = GeometryValue(m.exact * a.exact / b.exact) else { return nil }
        func name(_ at: Int, _ ends: Set<Int>) -> String { ends.sorted().map { (at == 0 ? first : second)[$0] }.joined() }
        var steps = change.map { [$0] } ?? []
        steps.append(Step("Find the scale factor", "\(name(mine.at, mine.ends)) matches \(name(other.at, other.ends)): the corners are named in the same order. Divide \(name(mine.at, mine.ends)) by \(name(other.at, other.ends)).", [MathLine(.symbol("\(a.inSum) ÷ \(b.inSum)"), factor.written)]))
        steps.append(Step("Multiply the matching side by it", "\(asked[1]) matches \(name(match.at, match.ends)).", [MathLine(.symbol(asked[1]), .symbol("\(m.inSum) × \(factor.inSum)"), value.isNeat ? value.written : .number(.real(value.size)))]))
        var measured = unit.flatMap { GeometryUnit($0) }
        if let wanted = words.form.unit {
            guard let from = measured, let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
            if let step = new.step { steps.append(step) }
            (value, measured) = (new.value, wanted)
        }
        return words.problem("length of \(asked[1])", value, unit: measured, steps: steps)
    }

    /// "Triangles ABC and DEF are congruent. BC = 8 cm. Write down the length of EF."
    private static func congruent(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bcongruent\b"#) else { return nil }
        var words = start
        let label = #"((?-i:[A-Z]{3,5}))"#
        guard let found = words.take(#"(?:\#(thing) )?\#(label) and (?:\#(thing) )?\#(label) are congruent(?: \#(thing))?"#) ?? words.take(#"(?:\#(thing) )?\#(label) is congruent to (?:\#(thing) )?\#(label)"#), found[1].count == found[2].count, Set(found[1] + found[2]).count == 2 * found[1].count else { return nil }
        let first = Array(found[1]), second = Array(found[2])
        guard let ask = words.take(#"\b(?:\#(verb)|write down|state) (?:the )?(?:length of |size of )?(?:the )?(side |angle )?((?-i:[A-Z]{2,3}|[A-Z]))(?![A-Za-z])"#) else { return nil }
        let isAngle = ask[1].lowercased().hasPrefix("angle") || ask[2].count == 3
        func match(_ name: String) -> String? {
            let from = name.allSatisfy({ first.contains($0) }) ? (first, second) : (name.allSatisfy({ second.contains($0) }) ? (second, first) : ([], []))
            let result = name.compactMap { letter in from.0.firstIndex(of: letter).map { from.1[$0] } }
            return result.count == name.count ? String(result) : nil
        }
        guard isAngle || ask[2].count == 2, let twin = match(ask[2]) else { return nil }
        let why = "The corners are named in the same order, so \(isAngle ? "angle " : "")\(ask[2]) matches \(isAngle ? "angle " : "")\(twin). Congruent shapes are exactly the same size."
        var facts: [(String, GeometryWords.Measure)] = []
        while let one = words.take(#"(?<![A-Za-z])(?:the )?(?:length of |size of )?(?:side |angle )?((?-i:[A-Z]{2,3}|[A-Z]))(?![A-Za-z])\#(joining)\#(number)"#) { guard let measure = GeometryWords.measure(one[2...5]), measure.isAngle == (one[1].count != 2) else { return nil }; facts.append((one[1], measure)) }
        guard words.isUsedUp("two|congruent|\(thing)"), let given = facts.first(where: { $0.0 == twin || $0.0 == String(twin.reversed()) })?.1, given.isAngle == isAngle else { return nil }
        guard words.form.unit == nil || words.form.unit == given.unit else { return nil }
        return words.problem(isAngle ? "angle \(ask[2])" : "length of \(ask[2])", given.value, unit: given.unit, suffix: isAngle ? "°" : nil, steps: [Step("Find the one it matches", why, [MathLine(.symbol(ask[2]), .symbol(twin), given.value.written, suffix: isAngle ? "°" : given.unit?.text)])])
    }

    // MARK: Maps, models and photographs

    /// "A map has a scale of 1 : 25 000. Two towns are 8 cm apart on the map. Work out the real distance in km."
    private static func scale(_ start: GeometryWords) -> Problem? {
        var words = start
        guard words.has(#"\bmap\b|\bmodel\b|\bscale drawing\b|\bplan\b|\bdrawing\b|\bscale\b[^.?]*\b1 ?: ?[a-z]\b"#), !words.has(#"\b(?:area|volume|surface|capacity|bearing|squared?)\b"#) else { return nil }
        // How many times longer the real thing is.
        var factor: GeometryValue?, said = ""
        if let found = words.take(#"\b(?:(?:drawn |made |built |is |has |have |with |uses?|using |on |in |to |the |a |an )*)?(?:scale|ratio)(?: (?:of (?:the |a )?(?:map|model|drawing|plan)|used))?(?: is| of|:| =)* ?1 ?: ?(\d+(?:\.\d+)?)(?![\d.]*\d)"#) ?? words.take(#"(?<!\d)(?<!: )1 ?: ?(\d+(?:\.\d+)?)(?: scale)?(?! ?:)"#) {
            factor = Rational.parse(found[1]).flatMap { GeometryValue(.number(.exact($0))) }
            said = "1 : \(found[1])"
        } else if let found = words.take(#"(?:(?:the |a )?(?:map |model |drawing |plan )?(?:has |with |uses |using |is |on |to |in )*(?:a |the )?scale(?: (?:of|is|where|used))*:? ?)?\#(number) (?:represents|to represent|to|stands for|is equivalent to|equals|=|on the map (?:represents|is)) (?:an? )?(?:actual |real )?(?:distance of |length of )?\#(number)(?: in real life| on the ground| of real distance)?"#) {
            guard let a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]), let from = a.unit, let to = b.unit, from.power == 1, to.power == 1, a.value.size > 0, let change = GeometryUnits.factor(from: to, to: from) else { return nil }
            factor = GeometryValue(b.value.exact * change / a.value.exact)
            said = "\(Format.text(a.value.written)) \(from.text) for \(Format.text(b.value.written)) \(to.text)"
        }
        guard let factor, factor.size > 1 else { return nil }
        // "Write the scale 2 cm to 5 km in the form 1 : n."
        if words.has(#"\b1 ?: ?(?-i:[a-z])\b|\bas a ratio\b"#), !said.hasPrefix("1 :"), words.take(#"\b(?:convert|change|\#(verb)|write|give|express)\b(?: (?:the|this|a|map|scale|of|as|to|it))*"#) != nil || words.has(#"^[ |.]*(?:in|into|as)"#) {
            _ = words.takeAll(#"\b(?:in|into|as|to)? ?(?:the form |a ratio(?: in the form)? ?)?(?:1 ?: ?(?-i:[a-z])\b)?(?:,? where (?-i:[a-z]) is (?:an integer|a whole number))?|\bas a ratio\b"#)
            guard words.isUsedUp("scale|map|ratio|plan|drawing|scale drawing"), words.form.unit == nil, !words.form.isRounded, let whole = factor.exact.number?.integer else { return nil }
            return Geometry.told("scale", [MathLine(.symbol("1 : \(whole)"))], [Step("Put both in the same unit, then divide", "The scale is \(said).", [MathLine(.symbol("1 : \(whole)"))])])
        }
        // "How many km does 7 cm represent?"
        if let found = words.take(#"\b(?:how many (km|m|cm)|what (?:real |actual )?(?:distance|length)|how far) (?:does|do|would|will|is|are) (?:a (?:length|distance|line) of )?\#(number) (?:on the (?:map|plan|drawing|model) )?(?:represent|stand for|show)\b"#) {
            words = words.adding(" \(found[2])\(found[3]) \(found[4])\(found[5]) on the map. work out the real distance")
            if !found[1].isEmpty { guard words.form.unit == nil else { return nil }; words.form.unit = GeometryUnit(found[1]) }
        }
        _ = words.take(#"^on (?:a|the|this|her|his) (?:map|plan|drawing|scale drawing),? ?(?=\|)"#)
        // Which is asked for: the one on the map, or the real one.
        let small = #"(?:on|in|of) (?:the |this |her |his )?(?:map|model|drawing|scale drawing|plan)"#, long = #"(?:distance|length|height|width|wingspan|size)"#
        var wantsSmall: Bool?
        let name = #"(?:the |a |an |real |actual |full[- ]size |two |these )*(?:(?!map|model|drawing|plan)[a-z]+)"#
        for (pattern, isSmall) in [(#"\b\#(verb) (?:the )?\#(long)(?: (?:between|of|that) (?:\#(name))(?: and \#(name))?)? \#(small)(?: \#(name))?"#, true), (#"\b\#(verb) (?:the )?\#(long) (?:should be|would be|will be) \#(small)"#, true),
                                   (#"\bhow (?:far apart|long|high|tall|wide|far) (?:is|are|will|would|should|must) (?:the |this |her |his )?(?:scale )?(?:model|drawing)(?: \#(name))?(?: be)?"#, true),
                                   (#"\bhow (?:far apart|long|high|tall|wide|far) (?:is|are|will|would|should) (?:they|it|this|that|\#(name))(?: and \#(name))?(?: be)? \#(small)"#, true),
                                   (#"\b\#(verb) (?:the )?(?:real|actual|true|full[- ]size)(?: (?:life|world))? \#(long)(?:,? (?:between|of|from) \#(name)(?: (?:and|to) \#(name))?)?"#, false),
                                   (#"\b\#(verb) (?:the )?\#(long) (?:between|of) (?:the )?(?:real|actual|full[- ]size) \#(name)"#, false),
                                   (#"\bhow (?:far apart|long|high|tall|wide|far) (?:is|are) (?:the )?(?:real|actual|full[- ]size) \#(name)"#, false),
                                   (#"\b(?:how far apart are \#(name)|how (?:far|long|high|tall|wide) is (?:it|\#(name))|\#(verb) (?:the )?\#(long) (?:between|of) \#(name)(?: and \#(name))?) (?:in real life|in reality|really|actually)"#, false)] {
            if words.take(pattern) != nil { guard wantsSmall == nil else { return nil }; wantsSmall = isSmall }
        }
        guard let wantsSmall else { return nil }
        // The one given has to be of the other sort.
        guard let found = words.take(number), let measure = GeometryWords.measure(found[1...4]), let unit = measure.unit, unit.power == 1, unit.tens != nil, !words.has(#"\d"#) else { return nil }
        let isOnMap = words.has(#"\b(?:on|in) (?:the |this |her |his |a )?(?:map|model|drawing|scale drawing|plan)\b|\b(?:model|drawing|plan)\b[^.|]* (?:is|has|measures)\b[^.]*\|"#), isReal = words.has(#"\b(?:real|actual|actually|full[- ]size|in real life|ground)\b"#)
        guard wantsSmall ? !isOnMap || isReal : !isReal || isOnMap else { return nil }
        // Every other word is the story's: but none that would change the sum.
        guard !words.has(#"\b(?:not|each|every|times|total|altogether|both|speed|hours?|minutes?|more|less|further|remaining|per|half|twice|double|return|there and back|than)\b"#), words.rest.range(of: #"[=+*/^%£<>√π:]"#, options: .regularExpression) == nil else { return nil }
        guard var value = GeometryValue(wantsSmall ? measure.value.exact / factor.exact : measure.value.exact * factor.exact) else { return nil }
        var steps = [Step(wantsSmall ? "Divide by the scale" : "Multiply by the scale", "The scale is \(said): the real thing is \(Format.text(factor.written)) times as long.", [MathLine(MathLine(.symbol("\(measure.value.inSum) \(wantsSmall ? "÷" : "×") \(factor.inSum)")).asSymbol, value.isNeat ? value.written : .number(.real(value.size)), suffix: unit.text)])]
        // In the unit asked for, or one that suits its size.
        let sensible = wantsSmall ? (unit.name == "km" || unit.name == "m" ? "cm" : unit.name) : (value.size * pow(10, Double(unit.tens ?? 0)) >= 1e6 ? "km" : (value.size * pow(10, Double(unit.tens ?? 0)) >= 1e3 ? "m" : unit.name))
        guard let wanted = words.form.unit ?? GeometryUnit(sensible), let new = GeometryUnits.changed(value, from: unit, to: wanted) else { return nil }
        if let step = new.step { steps.append(step) }
        // (To the map, the unit's changed first: 6 km is 600 000 cm, and dividing that is easy.)
        if wantsSmall, new.step != nil, let first = GeometryUnits.changed(measure.value, from: unit, to: wanted), let change = first.step, first.value.isNeat, new.value.isNeat {
            steps = [change, Step("Divide by the scale", "The scale is \(said): the real thing is \(Format.text(factor.written)) times as long.", [MathLine(MathLine(.symbol("\(first.value.inSum) ÷ \(factor.inSum)")).asSymbol, new.value.written, suffix: wanted.text)])]
        }
        value = new.value
        return words.problem(wantsSmall ? "length on the map or model" : "real length", value, unit: wanted, steps: steps)
    }

    /// "A photo 10 cm wide and 15 cm high is enlarged so that it is 24 cm wide. Work out its new height."
    private static func photo(_ start: GeometryWords) -> Problem? {
        var words = start
        guard words.has(#"\benlarged\b"#), !words.has(#"\bscale factor\b|\barea\b|\bperimeter\b|\btimes\b"#) else { return nil }
        // "10 cm by 15 cm … the longer side is 24 cm": told apart by which is longer.
        if let found = words.groups(#"\#(number) (?:by|×|x) \#(number)"#), let a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]), a.unit == b.unit || a.unit == nil, a.value.size != b.value.size,
           words.has(#"\b(?:longer|longest|shorter|shortest) side\b"#) {
            let unit = b.unit.map { " " + $0.text } ?? ""
            let (short, long) = a.value.size < b.value.size ? (a, b) : (b, a)
            words.change(#"(?:(?:which |that )?(?:measures|measuring|is|of|has dimensions|with dimensions) )?\#(NSRegularExpression.escapedPattern(for: found[0]))"#, to: "\(Format.text(short.value.written))\(unit) wide and \(Format.text(long.value.written))\(unit) long")
            words.change(#"\b(?:length of (?:the |its )?)?(?:longer|longest) side\b"#, to: "length")
            words.change(#"\b(?:length of (?:the |its )?)?(?:shorter|shortest) side\b"#, to: "width")
        }
        let across = ["wide": "width", "width": "width", "long": "length", "length": "length", "high": "height", "tall": "height", "height": "height"]
        guard let asked = words.take(#"\b(?:\#(verb) (?:the |its )?(?:new )?(height|width|length)(?: of (?:the |its )?(?:enlarged |new |larger |enlargement|bigger )?(?:photo(?:graph)?|picture|image|rectangle|poster|logo|print)?)?|how (wide|high|tall|long) is (?:the |its )?(?:enlarged |new |larger )?(?:photo(?:graph)?|picture|image|rectangle|enlargement|poster|logo|print|it))"#),
              let target = across[(asked[1] + asked[2]).lowercased()] else { return nil }
        // Before "enlarged" is the first one, after it the new one.
        guard let split = words.rest.range(of: "enlarged", options: .caseInsensitive) else { return nil }
        let border = words.rest.distance(from: words.rest.startIndex, to: split.lowerBound)
        var sizes: [(name: String, isNew: Bool, measure: GeometryWords.Measure)] = []
        for (pattern, order) in [(#"\#(number) (wide|high|tall|long)\b"#, true), (#"\b(?:a |its |the |with |of )*(?:new )?(width|height|length)(?: is| of| =)* ?\#(number)"#, false)] {
            while let at = words.groups(pattern) {
                guard let place = words.rest.range(of: at[0]), let mark = words.rest.range(of: "enlarged", options: .caseInsensitive), words.take(pattern) != nil else { return nil }
                let isNew = place.lowerBound > mark.lowerBound
                guard let measure = GeometryWords.measure(order ? at[1...4] : at[2...5]), measure.unit?.power ?? 1 == 1, !measure.isAngle, let name = across[(order ? at[5] : at[1]).lowercased()] else { return nil }
                sizes.append((name, isNew, measure))
            }
        }
        _ = border
        guard sizes.count == 3, sizes.filter(\.isNew).count == 1, let new = sizes.first(where: \.isNew), new.name != target, let old = sizes.first(where: { !$0.isNew && $0.name == new.name }), let match = sizes.first(where: { !$0.isNew && $0.name == target }),
              words.isUsedUp("photo|photograph|picture|image|rectangle|poster|logo|print|rectangular|enlarged|so|until|new|side|sides|similar"),
              let (known, unit, change) = GeometryUnits.together([("new", new.measure), ("old", old.measure), ("match", match.measure)], wanted: words.form.unit), let a = known["new"], let b = known["old"], let m = known["match"],
              let factor = GeometryValue(a.exact / b.exact), let value = GeometryValue(m.exact * a.exact / b.exact) else { return nil }
        let steps = (change.map { [$0] } ?? []) + [Step("Find the scale factor", "Divide the new \(new.name) by the old one.", [MathLine(.symbol("\(a.inSum) ÷ \(b.inSum)"), factor.written)]),
                                                  Step("Multiply the \(target) by it", "An enlargement keeps its shape, so both go up by the same factor.", [MathLine(parts: [.symbol("\(m.inSum) × \(factor.inSum)"), value.isNeat ? value.written : .number(.real(value.size))], suffix: unit)])]
        guard words.form.unit == nil || words.form.unit?.name == unit else { return nil }
        return words.problem("new \(target)", value, unit: unit.flatMap { GeometryUnit($0) }, steps: steps)
    }
}
