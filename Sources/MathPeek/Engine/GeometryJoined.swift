import Foundation

/// Two solids joined into one ("a cone on top of a hemisphere, both with radius 3 cm"): each one's volume or the faces that
/// still show, added up. Each solid's own measurements are given to `GeometryShapes`, and anything left over means no answer.
enum GeometryJoined {
    private static let verb = GeometryWords.verb, number = GeometryWords.quantity
    private static let solid = "cone|cylinder|hemisphere|cube|cuboid"

    /// "A window is a rectangle 80 cm wide and 1.2 m high with a semicircle on top": a rectangle or a square with a half circle
    /// (or one at each end), its area or the distance round it.
    private static func flat(_ given: GeometryWords) -> Problem? {
        guard given.has(#"\bsemi-?circ"#), given.has(#"\b(?:rectang|square\b|straight\b)"#), !given.has(#"\b(?:cut|removed|inside|taken|shaded|unshaded|costs?|per|quarter|triangle|circle|not|speed|laps|times|cube|cylinder|cuboid|ratio)\b|£"#) else { return nil }
        var words = given
        words.change(#"\bsemi-?circular (?:end|top|part|section|piece)s?\b"#, to: words.has(#"\bsemi-?circular (?:end|section)s\b"#) ? "semicircles" : "semicircle")
        words.change(#"\bsemi-circle"#, to: "semicircle")
        let thing = #"(?: of (?:the |this )?(?:whole |complete |entire )?(?:shape|window|figure|track|running track|field|garden|door|design|logo|table|sign|lawn|pond|stage|pool|swimming pool))?"#
        guard let ask = words.take(#"\b\#(verb) (?:the )?(?:total |exact )*(area|perimeter|length|distance (?:round|around)(?: the)?(?: outside)?(?: of)?(?: the)?(?: [a-z]+)?)\#(thing)"#) ?? words.take(#"\b(how (?:long|far) is) (?:it around )?(?:the |one lap of the )(?:track|running track)"#) else { return nil }
        let isArea = ask[1].lowercased() == "area"
        // (On every side of a square there are four of them, and "each side" of a rectangle doesn't say which sides.)
        guard !words.has(#"\b(?:each|every|all)(?: of)?(?: (?:its|the|four|three|4|3))* sides?\b|\b(?:three|four|3|4) (?:identical |equal )?semicircles\b"#) else { return nil }
        // One half circle, or two that make a whole one.
        var many = 1
        if words.take(#"\b(?:and |with |has )*(?:a |identical |two |2 )*semicircles? (?:is |are |attached |joined |added |drawn )*(?:at|on|to) (?:each|both|either|opposite)(?: of (?:its|the))?(?: (?:shorter|short|opposite))? (?:ends?|sides?)(?: of (?:the |it\b)(?:rectangle|square)?)?"#) != nil { many = 2; words = words.adding(" semicircle") }
        else if words.has(#"\bsemicircles\b"#) { guard words.has(#"\btwo (?:identical )?semicircles\b"#) else { return nil }; many = 2; words.change(#"\btwo (?:identical )?semicircles\b"#, to: "semicircle") }
        // ("…of diameter 10 m at each end": two of them, wherever it's said.)
        if words.take(#"\b(?:at|on|to) (?:each|both|either|opposite)(?: of (?:its|the))?(?: (?:shorter|short|opposite))? (?:ends?|sides?)(?: of (?:the |it\b)(?:rectangle|square)?)?"#) != nil { many = 2 }
        guard words.takeAll(#"\bsemicircle\b(?=.*\bsemicircle\b.*\bsemicircle\b)"#).isEmpty else { return nil }
        // The straight part's two sizes, and which of them the half circle sits on.
        var wide: GeometryWords.Measure?, long: GeometryWords.Measure?, across: GeometryWords.Measure?, isSquare = false
        if let found = words.take(#"\b(?:the )?semicircles?\b(?: (?:has|with|have|of|each|a|is|are))* ?(radius|diameter)(?: of| is| =)* ?\#(number)"#), let measure = GeometryWords.measure(found[2...5]) {
            guard !measure.isAngle, let size = found[1].lowercased() == "radius" ? GeometryValue(Simplify.run(.two * measure.value.exact)) : measure.value else { return nil }
            across = .init(value: size, unit: measure.unit, isAngle: false)
        } else if let found = words.take(#"\b(?:the )?(radius|diameter) of (?:the|each) semicircles?(?: is| =)* ?\#(number)"#), let measure = GeometryWords.measure(found[2...5]), let size = found[1].lowercased() == "radius" ? GeometryValue(Simplify.run(.two * measure.value.exact)) : measure.value { across = .init(value: size, unit: measure.unit, isAngle: false) }
        if let found = words.take(#"\bsquare\b(?:,| (?:of|with|has|a|each|is|side|sides|length|lengths))* ?\#(number)"#) { wide = GeometryWords.measure(found[1...4]); long = wide; isSquare = true }
        else if many == 2, let found = words.take(#"\b(?:has |with |have |of |the |and )*(?:two )?straight (?:sections|sides|parts|lengths|pieces|edges)(?:,| (?:are|is|each|of|which|both|length|a|that|with|have))* ?\#(number)(?: long| each| in length)*"#) { long = GeometryWords.measure(found[1...4]) }
        else {
            let front = #"\brectangle\b(?:,| (?:of|with|has|which|that|is|a|measures|measuring|by|dimensions))*"#
            if let found = words.take(front + #" ?(?:width (?:of )?\#(number)|\#(number) wide),? and (?:a |is )*(?:(?:height|length) (?:of )?\#(number)|\#(number) (?:high|long|tall))"#) {
                wide = GeometryWords.measure(found[1].isEmpty ? found[5...8] : found[1...4]); long = GeometryWords.measure(found[9].isEmpty ? found[13...16] : found[9...12])
            } else if let found = words.take(front + #" ?(?:(?:height|length) (?:of )?\#(number)|\#(number) (?:high|long|tall)),? and (?:a |is )*(?:width (?:of )?\#(number)|\#(number) wide)"#) {
                long = GeometryWords.measure(found[1].isEmpty ? found[5...8] : found[1...4]); wide = GeometryWords.measure(found[9].isEmpty ? found[13...16] : found[9...12])
            } else if across != nil, let found = words.take(front + #" ?(?:length )?\#(number) (?:by|×|x|and(?: width)?) \#(number)"#) { long = GeometryWords.measure(found[1...4]); wide = GeometryWords.measure(found[5...8]) }
            else { return nil }
            // (Only on top is it known to be as wide as the rectangle, unless its own size is told.)
            guard across != nil || (many == 1 && words.has(#"\b(?:on (?:the )?top|above|at the top)\b"#)) else { return nil }
        }
        var all: [(String, GeometryWords.Measure)] = []
        for (name, measure) in [("w", wide), ("l", long), ("d", across)] { if let measure { guard !measure.isAngle, measure.unit?.power ?? 1 == 1, measure.value.size > 0 else { return nil }; all.append((name, measure)) } }
        guard words.isUsedUp("rectangle|square|semicircle|semicircles|shape|window|figure|track|running track|field|garden|door|design|logo|table|sign|lawn|pond|stage|pool|swimming|made|up|from|on|top|above|attached|joined|added|one|side|sides|end|ends|its|consists|two|by|drawn|together|the top|at|formed|composed|running"),
              let (known, unit, change) = GeometryUnits.together(all, wanted: words.form.unit.flatMap { $0.power == 1 ? $0 : GeometryUnit($0.name) }), var l = known["l"] else { return nil }
        var steps = change.map { [$0] } ?? []
        guard var w = known["w"] ?? known["d"] else { return nil }
        if let d = known["d"], known["w"] != nil, d.size != w.size {
            // (The side it's on: the one as long as its diameter.)
            guard abs(d.size - l.size) < 1e-9, !words.has(#"\btop\b"#) else { return nil }
            swap(&l, &w)
        }
        _ = isSquare
        func line(_ sum: String, _ value: GeometryValue, _ mark: String?) -> MathLine { MathLine(parts: [.symbol(sum), value.isNeat ? value.written : .number(.real(value.size))], suffix: mark) }
        let area = unit.flatMap { GeometryUnit($0, power: 2) }, halves = many == 2 ? "The two half circles make one whole circle." : ""
        let total: GeometryValue, size: GeometryUnit?
        if isArea {
            guard let r = GeometryValue(Simplify.run(w.exact / .two)), let box = GeometryValue(Simplify.run(w.exact * l.exact)), let round = GeometryValue(Simplify.run((many == 2 ? .one : .half) * .pi * .power(r.exact, .two))), let sum = GeometryValue(Simplify.run(box.exact + round.exact)) else { return nil }
            steps += [Step("Find the area of the rectangle", "", [line("\(l.inSum) × \(w.inSum)", box, area?.text)]),
                      Step(many == 2 ? "Find the area of the half circles" : "Find the area of the half circle", halves.isEmpty ? "Its radius is half of \(w.inSum)." : halves + " Its radius is half of \(w.inSum).", [line((many == 2 ? "" : "½ × ") + "π × \(r.inSum)²", round, area?.text)]),
                      Step("Add them", "", [line("\(box.inSum) + \(round.inSum)", sum, area?.text)])]
            (total, size) = (sum, area)
        } else {
            guard let round = GeometryValue(Simplify.run((many == 2 ? .one : .half) * .pi * w.exact)), let straight = GeometryValue(Simplify.run(.two * l.exact + (many == 2 ? .zero : w.exact))), let sum = GeometryValue(Simplify.run(round.exact + straight.exact)) else { return nil }
            steps += [Step("Find the curved part", halves.isEmpty ? "Half of π × diameter." : halves, [line((many == 2 ? "" : "½ × ") + "π × \(w.inSum)", round, unit)]),
                      Step("Add the straight sides", "The line where they join isn't on the outside.", [line(many == 2 ? "\(round.inSum) + 2 × \(l.inSum)" : "\(round.inSum) + 2 × \(l.inSum) + \(w.inSum)", sum, unit)])]
            _ = straight
            (total, size) = (sum, unit.flatMap { GeometryUnit($0) })
        }
        guard let wanted = words.form.unit else { return words.problem(isArea ? "total area" : "perimeter", total, unit: size, steps: steps) }
        guard let from = size, let new = GeometryUnits.changed(total, from: from, to: wanted) else { return nil }
        return words.problem(isArea ? "total area" : "perimeter", new.value, unit: wanted, steps: steps + (new.step.map { [$0] } ?? []))
    }

    static func problem(_ given: GeometryWords) -> Problem? {
        if let flat = flat(given) { return flat }
        guard given.has(#"\b(?:hemispher|cylind|con(?:e|ical)\b|cuboid)"#), given.has(#"\b(?:top|joined|joining|attached|fixed|stuck|mounted|made|placed|sits|consists|combin(?:ed|ing)|formed|composed|ends?)\b"#),
              !given.has(#"\b(?:removed|cut|hollow|drilled|taken|scooped|inside|melted|water|filled|similar|sphere|prism|pyramid|frustum|mass|density|weighs?|costs?|not|ratio|half|twice|times)\b"#) else { return nil }
        var words = given
        // "An ice cream is a cone with a hemisphere on top": what the thing is matters no more than its name.
        words.change(#"(?:(?<=[.|] )|^)(?:an?|the|this) (?:(?!(?:\#(solid)|solid|shape|height|radius|diameter|volume)\b)[a-z]+ ){1,3}(?:is|consists of|is made (?:up )?(?:from|of)) (?=an? (?:solid )?(?:\#(solid))\b)"#, to: "")
        words.change(#"\bhemispherical\b (?:end|top|cap|lid|dome|roof|part|section)s?\b"#, to: "hemisphere")
        words.change(#"\b(?:cylindrical|conical) (?:part|section|body)\b"#, to: "")
        // How many of each: two different ones, or a cylinder with one at each end.
        var isBoth = false
        if words.take(#"\b(?:and |with )*(?:an? |identical |two )*hemispheres? (?:is |are |attached |fixed |joined |stuck |placed )*(?:at|on|to) (?:each|both|either)(?: of its| of the| flat| circular| its)* ends?(?: of (?:it|the cylinder))?"#) != nil || words.take(#"\b(?:and |with )*two (?:identical )?hemispheres,? (?:is |are |attached |fixed |joined |stuck |placed )*(?:one )?(?:at|on|to) (?:each|both|either)(?: of its| of the| flat| circular| its)* ends?(?: of (?:it|the cylinder))?"#) != nil { isBoth = true; words = words.adding(" hemisphere") }
        if !isBoth, words.take(#"\b(?:at|on|to) (?:each|both|either)(?: of its| of the| flat| circular| its)* ends?(?: of (?:it|the cylinder))?"#) != nil { isBoth = true }
        guard !words.has(#"\b(?:two|three|four|each end|both ends)\b(?! solids| shapes)|\b(?:\#(solid))s\b"#) else { return nil }
        let kinds = solid.split(separator: "|").map(String.init).filter { words.has("\\b\($0)\\b") }
        guard kinds.count == 2, !isBoth || kinds == ["cylinder", "hemisphere"] else { return nil }
        // What's asked for.
        let whole = #"(?: of (?:the |this )?(?:whole |solid |complete |combined |entire )?(?:solid|shape|object|toy|figure|model|composite solid|composite shape|container|rocket|silo|capsule|tablet|building|structure))?"#
        guard let ask = words.take(#"\b\#(verb) (?:the |its )?(?:total |exact )*(volume|surface area)\#(whole)"#) else { return nil }
        let isVolume = ask[1].lowercased() == "volume"
        // Measurements they share, then each one's own.
        var sizes: [String: [String: GeometryWords.Measure]] = [:]
        func add(_ kind: String, _ name: String, _ measure: GeometryWords.Measure?) -> Bool {
            guard let measure, !measure.isAngle, measure.unit?.power ?? 1 == 1, measure.value.size > 0, sizes[kind]?[name] == nil else { return false }
            let allowed = ["cone": ["radius", "diameter", "height", "slant height"], "cylinder": ["radius", "diameter", "height"], "hemisphere": ["radius", "diameter"], "cube": ["side"], "cuboid": []][kind] ?? []
            guard allowed.contains(name) else { return false }
            sizes[kind, default: [:]][name] = measure
            return true
        }
        let isRound = kinds.allSatisfy { ["cone", "cylinder", "hemisphere"].contains($0) }
        let pair = #"(?:both(?: solids| shapes| parts| of them)?|each(?: solid| shape| part| of them| one)?|the two (?:solids|shapes)|they(?: both| each)?|the (?:\#(solid)) and (?:the )?(?:\#(solid))(?: both| each)?)"#
        var isSame = false
        if let found = words.take(#",? ?\b(?:and |with |which |that )*\#(pair) (?:with |have |has |of |a |an |the |same |common |base )*(radius|diameter)(?: of| is| =)* ?\#(number)"#)
            ?? words.take(#"\b(?:the )?(?:common |base )*(radius|diameter) (?:of|for) \#(pair)(?: is| =)* ?\#(number)"#)
            ?? words.take(#",? ?\b(?:and |with |both |each |have |has )*(?:the |a )(?:same|common) (?:base )?(radius|diameter)(?: of| is|,)* ?\#(number)"#) {
            guard isRound, kinds.allSatisfy({ add($0, found[1].lowercased(), GeometryWords.measure(found[2...5])) }) else { return nil }
        } else if words.take(#",? ?\b(?:and |with |both |each |have |has |of )*(?:the )?same (?:base )?(?:radius|diameter)(?: as (?:the |its )?(?:base of the )?(?:\#(solid)))?"#) != nil || words.take(#"\b(?:the )?(?:radius|diameter) of the (?:\#(solid)) (?:is (?:equal to|the same as)|equals) (?:the )?(?:radius|diameter) of the (?:\#(solid))"#) != nil { isSame = true }
        var total: GeometryWords.Measure?
        if let found = words.take(#"\b(?:the |a |its |with |has |and )*(?:total|overall|whole) height(?: of (?:the |this )?(?:solid|shape|object|toy|figure|model|whole solid|whole shape|rocket|silo))?(?: of| is| =)* ?\#(number)"#) { total = GeometryWords.measure(found[1...4]); guard total != nil else { return nil } }
        var box: [GeometryWords.Measure] = []
        for kind in kinds {
            // "The height of the cone is 7 cm", "a cone of radius 3 cm and height 7 cm".
            let name = #"(?:(?:base|perpendicular|vertical) )*(slant height|height|radius|diameter|length)"#
            for _ in 0..<3 {
                guard let found = words.take(#"\b(?:the )?\#(name) of (?:the )?(?:base of the |curved surface of the )?\#(kind)(?: is| =| of)* ?\#(number)"#) else { break }
                let what = found[1].lowercased()
                guard add(kind, what == "length" && kind == "cylinder" ? "height" : what, GeometryWords.measure(found[2...5])) else { return nil }
            }
            if kind == "cuboid" {
                if let found = words.take(#"\bcuboid(?:,|(?: (?:is|has|with|of|which|that|measures|measuring|dimensions)))* ?\#(number) (?:by|×|x) \#(number) (?:by|×|x) \#(number)"#) {
                    box = [1, 5, 9].compactMap { GeometryWords.measure(found[$0...($0 + 3)]) }
                    if let last = box.last?.unit { for at in box.indices where box[at].unit == nil { box[at].unit = last } }
                }
                guard box.count == 3, box.allSatisfy({ !$0.isAngle && $0.unit?.power ?? 1 == 1 && $0.value.size > 0 }) else { return nil }
            }
            if kind == "cube", let found = words.take(#"\bcube(?:,|(?: (?:is|has|with|of|which|that|a|an|each|side|sides|edge|edges|length|lengths)))* ?\#(number)"#) { guard add(kind, "side", GeometryWords.measure(found[1...4])) else { return nil } }
            // (One after another, each put back as the solid's name so that the next still follows it.)
            for _ in 0..<3 {
                let pattern = #"\b\#(kind)(?:,|(?: (?:is|has|with|of|which|that|whose|a|an|and|the|its)\b))* ?\#(name)(?: of| is| =)* ?\#(number)"#
                guard let found = words.groups(pattern) else { break }
                guard add(kind, found[1].lowercased() == "length" ? "height" : found[1].lowercased(), GeometryWords.measure(found[2...5])) else { return nil }
                words.change(NSRegularExpression.escapedPattern(for: found[0]), to: kind)
            }
        }
        guard words.isUsedUp("\(solid)|solids?|shapes?|object|toy|made|by|joining|joined|from|up|to|on|top|fixed|attached|placed|mounted|stuck|one|end|together|consists|sits|formed|combining|combined|composed|wooden|metal|plastic|model|rocket|silo|capsule|tablet|figure|container|building|structure|base|flat|face|circular|faces|put|directly|exactly|two|composite|whole|into|whose|radius|same|form") else { return nil }
        // The flat faces are put together, so one that's told no width is as wide as the other.
        if isRound {
            for (one, other) in [(kinds[0], kinds[1]), (kinds[1], kinds[0])] where sizes[one]?["radius"] == nil && sizes[one]?["diameter"] == nil {
                for name in ["radius", "diameter"] { if let measure = sizes[other]?[name] { sizes[one, default: [:]][name] = measure } }
            }
        } else if isSame { return nil }
        // All in one unit.
        var all: [(String, GeometryWords.Measure)] = kinds.flatMap { kind in (sizes[kind] ?? [:]).sorted { $0.key < $1.key }.map { ("\(kind).\($0.key)", $0.value) } } + box.enumerated().map { ("box.\($0.offset)", $0.element) }
        if let total { all.append(("total", total)) }
        guard let (known, unit, change) = GeometryUnits.together(all, wanted: nil) else { return nil }
        var steps = change.map { [$0] } ?? []
        func radius(_ kind: String) -> GeometryExact? {
            if let value = known["\(kind).radius"]?.exact.number?.rational { return GeometryExact(value) }
            return (known["\(kind).diameter"]?.exact.number?.rational).map { GeometryExact($0) / GeometryExact(2) }
        }
        var heights: [String: GeometryExact] = [:]
        for kind in kinds { if let height = known["\(kind).height"]?.exact.number?.rational { heights[kind] = GeometryExact(height) } }
        func text(_ value: GeometryExact) -> String { Format.text(GeometryValue(value.expr)?.written ?? value.expr) }
        if isRound {
            guard let a = radius(kinds[0]), let b = radius(kinds[1]) else { return nil }
            guard a == b || (!isSame && isVolume && kinds != ["cylinder", "hemisphere"]) else { return nil }
            // The whole height takes in the hemisphere, which is as high as its radius.
            if total != nil {
                guard let whole = known["total"]?.exact.number?.rational.map({ GeometryExact($0) }), kinds.contains("hemisphere"), let other = kinds.first(where: { $0 != "hemisphere" }), heights[other] == nil, sizes[other]?["slant height"] == nil else { return nil }
                let left = whole - a * GeometryExact(isBoth ? 2 : 1)
                guard left.double > 0 else { return nil }
                heights[other] = left
                steps.append(Step("Find the height of the \(other)", isBoth ? "Each hemisphere is as high as its radius." : "The hemisphere is as high as its radius.", [MathLine(.symbol("\(text(whole)) − " + (isBoth ? "2 × \(text(a))" : text(a))), GeometryValue(left.expr)?.written ?? left.expr, suffix: unit)]))
            }
        } else if total != nil || !isVolume { return nil }
        // Each part as a question of its own.
        let mark = unit.map { " " + $0 } ?? ""
        func part(_ what: String, _ kind: String) -> GeometryShapes.Size? {
            var said: [String] = []
            if kind == "cuboid" { return GeometryShapes.size("A cuboid is " + (0..<3).compactMap { known["box.\($0)"].map { Format.text($0.written) + mark } }.joined(separator: " by ") + ". Work out the \(what).") }
            if kind == "cube" { guard let side = known["cube.side"] else { return nil }; said = ["side \(Format.text(side.written))\(mark)"] }
            else {
                guard let r = radius(kind) else { return nil }
                said = ["radius \(text(r))\(mark)"]
                if let height = heights[kind] { said.append("height \(text(height))\(mark)") }
                if let slant = known["\(kind).slant height"] { said.append("slant height \(Format.text(slant.written))\(mark)") }
            }
            return GeometryShapes.size("A \(kind) has \(said.joined(separator: " and ")). Work out the \(what).")
        }
        var parts: [(name: String, size: GeometryShapes.Size, times: Int)] = []
        for kind in kinds {
            guard let size = part(isVolume ? "volume" : "curved surface area", kind) else { return nil }
            parts.append((kind, size, isBoth && kind == "hemisphere" ? 2 : 1))
        }
        // A cylinder with something on one end still shows the other.
        if !isVolume, kinds.contains("cylinder"), !isBoth {
            guard let r = radius("cylinder"), let size = GeometryShapes.size("A circle has radius \(text(r))\(mark). Work out the area.") else { return nil }
            parts.append(("circle at the end", size, 1))
        }
        guard let value = GeometryValue(Simplify.run(parts.reduce(Expr.zero) { $0 + .integer($1.times) * $1.size.value.exact })) else { return nil }
        for part in parts { steps += part.size.steps.map { Step("The \(part.name): \($0.title.prefix(1).lowercased() + $0.title.dropFirst())", $0.explanation, $0.lines) } }
        let size = unit.flatMap { GeometryUnit($0, power: isVolume ? 3 : 2) }
        let sum = parts.map { ($0.times > 1 ? "\($0.times) × " : "") + $0.size.value.inSum }.joined(separator: " + ")
        steps.append(Step("Add the parts", isVolume ? (isBoth ? "There are two hemispheres." : "") : "The faces that are joined together don't show, so they aren't part of the surface.", [MathLine(parts: [.symbol(sum), value.isNeat ? value.written : .number(.real(value.size))], suffix: size?.text)]))
        let name = isVolume ? "volume of the whole solid" : "total surface area"
        guard let wanted = words.form.unit else { return words.problem(name, value, unit: size, steps: steps) }
        guard let from = size, let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
        return words.problem(name, new.value, unit: wanted, steps: steps + (new.step.map { [$0] } ?? []))
    }
}
