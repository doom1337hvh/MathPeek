import Foundation

/// Reads a triangle out of a question's words, for `GeometryTriangle` to work out: one named by its corners, one
/// said to be right-angled, isosceles or equilateral, two sides and the angle between them, or one in a story
/// (a ladder against a wall, an angle of elevation, a journey north then east).
enum GeometryTriangles {
    static func problem(_ words: GeometryWords) -> Problem? {
        var words = words
        // The method named in passing: "Use the cosine rule to find…".
        words.change(#"\b(?:by )?(?:use|using) (?:the )?(?:sine rule|cosine rule|pythagoras(?:'s?)?(?: theorem)?|trigonometry|sohcahtoa)(?: to|,)? "#, to: "")
        // "The angle at A is 40°": the triangle's, when it's the only one.
        if words.has(#"\btriangle (?-i:[A-Z]{3})(?![A-Za-z])"#), !words.has(#"\bangle (?-i:[A-Z]{3})(?![A-Za-z])"#) { words.change(#"\bangle at (?:the )?(?:point |corner |vertex )?(?-i:([A-Z]))(?![A-Za-z])"#, to: "angle $1") }
        // The rule itself written out, with its letters' values after it: it only says that it's any triangle ABC.
        if !words.has(#"\btriangle\b"#) {
            for rule in [#"(?-i:a ?/ ?sin ?\(?A\)? ?= ?b ?/ ?sin ?\(?B\)?(?: ?= ?c ?/ ?sin ?\(?C\)?)?)"#, #"(?-i:sin ?\(?A\)? ?/ ?a ?= ?sin ?\(?B\)? ?/ ?b(?: ?= ?sin ?\(?C\)? ?/ ?c)?)"#,
                         #"(?-i:a ?\^2 ?= ?b ?\^2 ?\+ ?c ?\^2 ?- ?2 ?b ?c ?cos ?\(?A\)?)"#, #"(?-i:cos ?\(?A\)? ?= ?\(?b ?\^2 ?\+ ?c ?\^2 ?- ?a ?\^2\)? ?/ ?\(?2 ?b ?c\)?)"#] where words.has(rule) {
                words.change("(?:\\b(?:use|using|given|with|in|if) )?(?:the formula )?" + rule, to: "triangle ABC")
                break
            }
        }
        return pythagoras(words) ?? labelled(words) ?? unnamed(words) ?? story(words) ?? journey(words) ?? points(words)
    }

    private static let number = GeometryWords.quantity
    private static let verb = GeometryWords.verb
    private static let joining = GeometryShapes.joining
    private static let degrees = #"(\d+(?:\.\d+)?) ?°"#

    /// What has been read so far.
    private struct Reading {
        var triangle = GeometryTriangle()
        var sizes: [(key: String, measure: GeometryWords.Measure)] = []

        /// A side, an area or a perimeter, given once.
        mutating func add(_ item: Int, _ measure: GeometryWords.Measure?) -> Bool {
            guard let measure, !measure.isAngle, measure.value.size > 0, measure.unit == nil || measure.unit?.power == (item == GeometryTriangle.area ? 2 : 1) else { return false }
            if let old = sizes.first(where: { $0.key == "\(item)" }) { return old.measure.value.size == measure.value.size && old.measure.unit == measure.unit }
            sizes.append(("\(item)", measure))
            return true
        }

        mutating func add(angle corner: Int, _ text: String) -> Bool {
            guard let size = Rational.parse(text), size.double > 0, size.double < 180, let value = GeometryValue(.number(.exact(size))) else { return false }
            if let old = triangle.known[corner + 3] { return old.size == value.size }
            triangle.known[corner + 3] = value
            return true
        }

        /// The answer, in the unit and the form asked for.
        func answer(_ target: Int, _ words: GeometryWords, _ question: String, after steps: [Step] = [], times: Expr = .one, last: Step? = nil) -> Problem? {
            var triangle = triangle
            let isAngle = (3...5).contains(target), power = target == GeometryTriangle.area ? 2 : 1
            guard !isAngle || words.form.unit == nil, let (known, base, change) = GeometryUnits.together(sizes, wanted: words.form.unit) else { return nil }
            for (key, value) in known { if let item = Int(key) { triangle.known[item] = value } }
            guard var (value, working) = triangle.find(target) else { return nil }
            working = steps + (change.map { [$0] } ?? []) + working
            if times != .one { guard let more = GeometryValue(value.exact * times) else { return nil }; value = more; if let last { working.append(last) } }
            var unit = isAngle ? nil : base.flatMap { GeometryUnit($0, power: power) }
            if let wanted = words.form.unit {
                guard let from = unit, let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
                if let step = new.step { working.append(step) }
                (value, unit) = (new.value, wanted)
            }
            return words.problem(question, value, unit: unit, suffix: isAngle ? "°" : nil, steps: working)
        }
    }

    /// "Pythagoras: a = 9, b = 12, find c", "Use a² + b² = c² to find b when a = 20 and c = 29": c is the hypotenuse.
    private static func pythagoras(_ start: GeometryWords) -> Problem? {
        var words = start, reading = Reading()
        guard words.take(#"(?:\b(?:use|using|with|by|in) )?(?-i:\ba ?\^2 ?\+ ?b ?\^2 ?= ?c ?\^2)(?:,? (?:to|and))?"#) != nil || words.take(#"^(?:pythagoras(?:'s?)?(?: theorem)?) ?[:,.]?"#) != nil else { return nil }
        let order = ["a", "b", "c"]
        reading.triangle.right = 2
        reading.triangle.labels = ["a", "b", "c", "", "", "", "", ""]
        guard let asked = words.take(#"\b\#(verb) (?:the )?(?:value of |length of )?(?:side )?((?-i:[abc]))(?![A-Za-z])"#) ?? words.take(#"(?<![A-Za-z])((?-i:[abc])) ?= ?\?"#), let target = order.firstIndex(of: asked[1]) else { return nil }
        while let found = words.take(#"(?<![A-Za-z])((?-i:[abc])) ?(?:=|is) ?\#(number)"#) {
            guard let side = order.firstIndex(of: found[1]), reading.add(side, GeometryWords.measure(found[2...5])) else { return nil }
        }
        guard reading.sizes.count == 2, words.isUsedUp("when|if|pythagoras|theorem|right-angled|triangle|using") else { return nil }
        return reading.answer(target, words, "the side \(asked[1])")
    }

    // MARK: Named by its corners

    private static func labelled(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\btriangle\b"#) || start.said(#"\b(?:sine|cosine) rule\b"#) else { return nil }
        var words = start
        // Its corners: named together, or else the letters its sides and angles have between them.
        let names = every(#"(?<![A-Za-z])[A-Z]{1,3}(?![A-Za-z])"#, words.rest).filter { $0 != "A" && $0 != "I" }
        var corners: [String]
        if let whole = names.first(where: { $0.count == 3 }) {
            corners = whole.map(String.init)
        } else if names.contains(where: { $0.count == 2 }) {
            corners = Array(Set(names.joined())).sorted().map(String.init)
        } else {
            // "Find b when A = 40°, B = 60° and a = 10 cm": the side a is opposite the corner A.
            let used = Set(names.joined()).union(every(#"(?<![A-Za-z])[A-Za-z](?= ?=)"#, words.rest).map { Character($0.uppercased()) })
            guard let family = ["ABC", "PQR", "XYZ", "DEF"].first(where: { used.isSubset(of: Set($0)) }), used.count >= 2 else { return nil }
            corners = family.map(String.init)
        }
        guard corners.count == 3, Set(corners).count == 3, names.allSatisfy({ Set($0.map(String.init)).isSubset(of: corners) && Set($0).count == $0.count }) else { return nil }
        let any = "(?-i:[\(corners.joined())])"
        func corner(_ name: String) -> Int? {
            let letters = name.map(String.init)
            return letters.count == 3 ? corners.firstIndex(of: letters[1]) : (letters.count == 1 ? corners.firstIndex(of: letters[0].uppercased()) : nil)
        }
        func side(_ name: String) -> Int? {
            if name.count == 1 { return corners.firstIndex(of: name.uppercased()) }
            return corners.firstIndex { !name.contains($0) }
        }
        let three = "(\(any){3}|\(any))(?![A-Za-z])", two = "(\(any){2})(?![A-Za-z])", small = "((?-i:[\(corners.joined().lowercased())]))(?![A-Za-z])"
        var reading = Reading()
        reading.triangle = GeometryTriangle(corners: corners)
        words.change("\\btriangle \(any){3}(?![A-Za-z])", to: "triangle")
        words.change("(?<![A-Za-z])(?<!angle )\(any){3}(?![A-Za-z]) (?=is an? )", to: "it ")

        // What's asked for.
        var targets: [(item: Int, name: String)] = []
        if let found = words.take(#"\b\#(verb) (?:the |an? )?(?:size of |value of |magnitude of )*(?:the )?(?:(acute|obtuse) )?angle \#(three)"#), let at = corner(found[2]) {
            targets.append((at + 3, "angle \(found[2])"))
            if !found[1].isEmpty { reading.triangle.obtuse[at] = found[1].lowercased() == "obtuse" }
        }
        if let found = words.take(#"\b(?:\#(verb) (?:the )?(?:exact )?(?:length (?:of )?|value of |size of |distance (?:from )?)*(?:the )?(?:side )?|how long is (?:the )?(?:side )?)\#(two)"#), let at = side(found[1]) { targets.append((at, "length of \(found[1])")) }
        if let found = words.take(#"\b\#(verb) (?:the )?(?:exact |total )?(area|perimeter)(?: of (?:the |this )?triangle)?"#) { targets.append((found[1].lowercased() == "area" ? 6 : 7, "\(found[1].lowercased()) of the triangle")) }
        if targets.isEmpty, let found = words.take(#"\b\#(verb) (?:the )?(?:length of |value of |size of )*(?:the )?(?:side )?\#(small)"#), let at = side(found[1]) { targets.append((at, "side \(found[1])")) }
        if targets.isEmpty, let found = words.take(#"\b\#(verb) (?:the )?(?:value of |size of )*\#(any.replacingOccurrences(of: "(?-i:", with: "((?-i:") + ")")(?![A-Za-z])"#), let at = corner(found[1]) { targets.append((at + 3, "angle \(found[1])")) }
        let extremes = targets.isEmpty ? words.take(#"\b\#(verb) (?:the )?(?:size of |length of )*(?:the )?(largest|smallest|biggest|greatest|longest|shortest) (angle|side)(?: (?:of|in) (?:the |this )?triangle)?"#) : nil
        let wantsLong = targets.isEmpty && extremes == nil ? words.take(#"\b\#(verb) (?:the )?(?:length of )?(?:the )?hypotenuse"#) != nil : false
        guard targets.count + (extremes == nil ? 0 : 1) + (wantsLong ? 1 : 0) == 1 else { return nil }

        // Where the right angle is.
        for pattern in [#"\b(?:with )?(?:an? |the )?right[- ]angled?(?: triangle)?,? (?:is )?(?:(?:with (?:the |a |its )?right[- ]angle )?at) (?:the point |point )?\#(three)"#,
                        #"\bangle \#(three) is (?:a|the) right[- ]angle"#, #"\bangle \#(three) ?(?:=|is|of)? ?90 ?°?(?!\d|\.\d)"#, #"(?<![A-Za-z])\#(three) ?= ?90 ?°"#] {
            while let found = words.take(pattern) {
                guard let at = corner(found[1]), reading.triangle.right == nil || reading.triangle.right == at else { return nil }
                reading.triangle.right = at
            }
        }
        let isRight = words.take(#"\b(?:it )?(?:is )?(?:an? )?right[- ]angled(?: triangle)?"#) != nil
        guard !isRight || reading.triangle.right != nil else { return nil }
        if wantsLong { guard let right = reading.triangle.right else { return nil }; targets.append((right, "length of the hypotenuse")) }

        // The sizes of its angles, and which are said to be acute or obtuse.
        while let found = words.take(#"\b(?:the )?(?:size of )?angle \#(three) is (?:an )?(acute|obtuse)(?: angle)?"#) {
            guard let at = corner(found[1]) else { return nil }
            reading.triangle.obtuse[at] = found[2].lowercased() == "obtuse"
        }
        if let found = words.take(#"\bangles \#(three) and \#(three)(?: are| =|:)? \#(degrees) and \#(degrees)(?: respectively)?"#) {
            guard let a = corner(found[1]), let b = corner(found[2]), reading.add(angle: a, found[3]), reading.add(angle: b, found[4]) else { return nil }
        }
        while let found = words.take(#"\b(?:the )?(?:size of )?angle \#(three)\#(joining)(\d+(?:\.\d+)?)(?: ?°|(?! ?(?:cm|mm|m|km)\b))(?![\d.]*\d)"#) {
            guard let at = corner(found[1]), reading.add(angle: at, found[2]) else { return nil }
        }
        while let found = words.take(#"(?<![A-Za-z])\#(three) ?(?:=|is) ?\#(degrees)"#) { guard let at = corner(found[1]), reading.add(angle: at, found[2]) else { return nil } }

        // Its sides; two said to be equal make it isosceles.
        var pairs: [(Int, Int)] = []
        while let found = words.take(#"(?<![A-Za-z])\#(two) ?= ?\#(two)(?: ?= ?\#(number))?"#) {
            guard let a = side(found[1]), let b = side(found[2]), a != b else { return nil }
            pairs.append((a, b))
            if !found[3].isEmpty { guard reading.add(a, GeometryWords.measure(found[3...6])) else { return nil } }
        }
        while let found = words.take(#"\b(?:the )?(?:length of |side )*(?<![A-Za-z])\#(two)\#(joining)\#(number)(?: long)?"#) {
            guard let at = side(found[1]), reading.add(at, GeometryWords.measure(found[2...5])) else { return nil }
        }
        var isSmall = targets.contains { $0.name.hasPrefix("side ") }
        while let found = words.take(#"(?<![A-Za-z])\#(small) ?(?:=|is) ?\#(number)"#) { guard let at = side(found[1]), reading.add(at, GeometryWords.measure(found[2...5])) else { return nil }; isSmall = true }
        // (A side the question calls a is called a in the working, unless it calls another one AB.)
        if isSmall, !names.contains(where: { $0.count == 2 }) { for at in 0..<3 { reading.triangle.labels[at] = corners[at].lowercased() } }
        if let found = words.take(#"\b(?:the |an? )?(area|perimeter)(?: of (?:the |this )?triangle)?\#(joining)\#(number)"#) {
            guard reading.add(found[1].lowercased() == "area" ? 6 : 7, GeometryWords.measure(found[2...5])) else { return nil }
        }
        if words.take(#"\b(?:it )?(?:is )?(?:an? )?equilateral(?: triangle)?"#) != nil {
            guard pairs.isEmpty, reading.triangle.right == nil else { return nil }
            pairs = [(0, 1), (1, 2)]
        }
        let saysIsosceles = words.take(#"\b(?:it )?(?:is )?(?:an? )?isosceles(?: triangle)?"#) != nil
        guard !saysIsosceles || pairs.count == 1 else { return nil }
        guard words.isUsedUp("triangle|when|if") else { return nil }
        guard alike(&reading, pairs) else { return nil }

        if let extremes {
            // The largest angle is opposite the longest side, the smallest opposite the shortest.
            guard extremes[2].lowercased() == "angle", let at = extreme(reading, largest: !["smallest", "shortest"].contains(extremes[1].lowercased())) else { return nil }
            targets.append((at + 3, "\(extremes[1].lowercased()) angle"))
        }
        if targets[0].item < 6, targets[0].name.hasPrefix("angle ") || targets[0].name.hasPrefix("length of ") {
            let name = String(targets[0].name.dropFirst(targets[0].item < 3 ? 10 : 0))
            if targets[0].item > 2 || name.count == 2 { reading.triangle.labels[targets[0].item] = name }
        }
        return reading.answer(targets[0].item, words, targets[0].name)
    }

    /// Sides said to be equal: the same length, and the angles opposite them equal.
    private static func alike(_ reading: inout Reading, _ pairs: [(Int, Int)]) -> Bool {
        if pairs.isEmpty { return true }
        guard pairs.count <= 2 else { return false }
        if pairs.count == 2 {
            for corner in 0..<3 { guard reading.add(angle: corner, "60") else { return false } }
            if let one = reading.sizes.first(where: { ["0", "1", "2"].contains($0.key) })?.measure { for side in 0..<3 { guard reading.add(side, one) else { return false } } }
            return true
        }
        let (a, b) = pairs[0], apex = 3 - a - b
        if reading.triangle.right == nil { reading.triangle.apex = apex }
        for (one, other) in [(a, b), (b, a)] {
            if let size = reading.sizes.first(where: { $0.key == "\(one)" })?.measure { guard reading.add(other, size) else { return false } }
            if let angle = reading.triangle.known[one + 3], reading.triangle.known[other + 3] == nil { reading.triangle.known[other + 3] = angle }
        }
        if let right = reading.triangle.right {
            // (Right-angled and isosceles: the other two are 45°.)
            guard right == apex else { return false }
            for corner in [a, b] where !reading.sizes.contains(where: { $0.key == "\(corner)" }) || true { guard reading.add(angle: corner, "45") else { return false } }
        }
        return true
    }

    /// The corner opposite the longest or the shortest of three sides given.
    private static func extreme(_ reading: Reading, largest: Bool) -> Int? {
        guard let (known, _, _) = GeometryUnits.together(reading.sizes, wanted: nil) else { return nil }
        let sides = (0..<3).compactMap { side in known["\(side)"].map { (side, $0.size) } }
        guard sides.count == 3 else { return nil }
        let sorted = sides.sorted { largest ? $0.1 > $1.1 : $0.1 < $1.1 }
        return sorted[0].1 == sorted[1].1 ? nil : sorted[0].0
    }

    private static func every(_ pattern: String, _ text: String) -> [String] {
        guard let regex = Patterns.expression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    // MARK: Not named

    private static func unnamed(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\btriangle\b"#), every(#"(?<![A-Za-z])[A-Z]{2,}(?![A-Za-z])"#, start.rest).isEmpty else { return nil }
        if start.has(#"\bequilateral\b"#) { return equilateral(start) }
        if start.has(#"\bisosceles\b"#), !start.has(#"\bright[- ]angled\b"#) { return isosceles(start) }
        if let answer = isRightAngled(start) { return answer }
        return start.has(#"\bright[- ]angled?\b"#) ? rightAngled(start) : general(start)
    }

    private static let rest = "triangle|right-angled"

    /// "A right-angled triangle has shorter sides of 5 cm and 9 cm. Work out the length of the hypotenuse."
    /// Corner 0 is the angle that's talked about: side 0 is opposite it, side 1 next to it, and side 2 the hypotenuse.
    private static func rightAngled(_ start: GeometryWords) -> Problem? {
        var words = start, reading = Reading()
        // "A right-angled triangle whose other sides are 20 cm and 21 cm", where the hypotenuse is asked for.
        if words.has(#"\b\#(verb) (?:the )?(?:length of )?(?:the |its )?hypotenuse\b"#) { words.change(#"\b(?:has|with) (?:two )?sides(?: of)?(?: lengths?)?(?= ?\d[^,.]*? and \d)"#, to: "with shorter sides") }
        if words.has(#"\bhypotenuse\b"#) { words.change(#"\b(?:whose|and its|and the|its|the) (?:other |two )+sides (?=are \d|measure \d)"#, to: "with shorter sides ") }
        reading.triangle.right = 2
        reading.triangle.labels = ["the opposite side", "the adjacent side", "the hypotenuse", "the angle", "the other angle", "the right angle", "the area", "the perimeter"]
        let the = #"\b(?:\#(verb)|how long is) (?:the )?(?:size of |length of |value of )*(?:the |its )?"#
        // What's asked for.
        enum Asked { case item(Int, String), side, between, smaller(Bool) }
        var asked: [Asked] = []
        if words.take(the + #"(?:hypotenuse|longest side)"#) != nil { asked.append(.item(2, "length of the hypotenuse")) }
        for (item, name) in [(0, "opposite"), (1, "adjacent")] {
            if let found = words.take(the + #"side (?:that is |which is )?(?:\#(name)|next)(?: to)? (?:the |this |that )?(?:(?:angle of )?\#(degrees)(?: angle)?|angle)"#) {
                guard found[1].isEmpty || reading.add(angle: 0, found[1]) else { return nil }
                asked.append(.item(item, "length of the \(name) side"))
            }
        }
        if words.take(the + #"(?:third|other|remaining|missing|unknown|last|final|second)(?: shorter| short)? side"#) != nil { asked.append(.side) }
        if let found = words.take(#"\b\#(verb) (?:the |its )?(?:exact )?(area|perimeter)(?: of (?:the |this |a )?(?:right[- ]angled )?triangle)?"#) { asked.append(.item(found[1].lowercased() == "area" ? 6 : 7, "\(found[1].lowercased()) of the triangle")) }
        if words.take(the + #"angle between (?:them|these (?:two )?sides|the hypotenuse and (?:the |this )(?:other |adjacent |shorter |given )*side)"#) != nil { asked.append(.between) }
        if let found = words.take(the + #"(smallest|smaller|largest acute|larger acute|other acute|other|third|remaining) angle"#) {
            asked.append(found[1].lowercased().hasPrefix("small") ? .smaller(true) : (found[1].lowercased().hasPrefix("larg") ? .smaller(false) : .item(4, "the other angle")))
        }
        guard asked.count == 1 else { return nil }
        // What's given.
        if let found = words.take(#"\b(?:hypotenuse|longest side)(?: of (?:a |the |this )?(?:right[- ]angled )?triangle)?\#(joining)\#(number)"#) ?? words.take(number + " hypotenuse") { guard reading.add(2, GeometryWords.measure(found[1...4])) else { return nil } }
        let pair = #"(?:the |its |two |other |both )*(?:(?:shorter|shortest|short|smaller|perpendicular) sides|legs|sides (?:(?:containing|enclosing|forming|around|next to|adjacent to|either side of)|(?:that|which) (?:form|make|contain|enclose|meet at)) the right[- ]angle)(?: of (?:a |the |this )?(?:right[- ]angled )?triangle)?"#
        if let found = words.take(pair + joining + number + " and " + number) {
            guard var a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]) else { return nil }
            if a.unit == nil { a.unit = b.unit }
            guard reading.add(0, a), reading.add(1, b) else { return nil }
            reading.triangle.labels[0] = "one short side"; reading.triangle.labels[1] = "the other short side"
        }
        if let found = words.take(#"\bbase(?: length)?\#(joining)\#(number)"#) { guard reading.add(1, GeometryWords.measure(found[1...4])) else { return nil } }
        if let found = words.take(#"\b(?:perpendicular |vertical )?height\#(joining)\#(number)"#) { guard reading.add(0, GeometryWords.measure(found[1...4])) else { return nil } }
        // Sides by where they are from an angle, which may be named there, then the angle on its own.
        let from = #"(?: (?:to )?(?:this |the |that |an? )?(?:angle of )?(?:\#(degrees))?(?: angle)?)?"#
        for (side, name) in [(0, "opposite"), (1, "adjacent")] {
            if let found = words.take(#"\b(?:the |an? )?(?:side (?:that is |which is )?\#(name)\#(from)|\#(name)(?: side)?)\#(joining)\#(number)"#) {
                guard found[1].isEmpty || reading.add(angle: 0, found[1]), reading.add(side, GeometryWords.measure(found[2...5])) else { return nil }
            }
        }
        if let found = words.take(#"\b(?:one|an|another|the)?(?: other)?(?: acute)?(?: of (?:its|the)(?: other| acute)?)? ?angles?\#(joining)\#(degrees)"#) ?? words.take(#"\ban? \#(degrees) angle"#) { guard reading.add(angle: 0, found[1]) else { return nil } }
        // Any other side named is one of the short ones, once the hypotenuse is known apart from it.
        let knowsLong = reading.sizes.contains { $0.key == "2" } || { if case .item(2, _) = asked[0] { return true } else { return false } }()
        let single = #"\b(?:the length of )?(?:one|another|the|a|its)(?: (?:of )?(?:the|its))?(?: (?:other|second))?(?: (?:two|2))?(?: (shorter|short|shortest))?(?: other)? sides?(?: lengths?)?\#(joining)\#(number)"#
        while let found = words.take(single) {
            guard reading.triangle.known[3] == nil, knowsLong || !found[1].isEmpty else { return nil }
            let free = reading.sizes.contains { $0.key == "1" } ? 0 : 1
            guard reading.add(free, GeometryWords.measure(found[2...5])) else { return nil }
            reading.triangle.labels[free] = free == 1 ? "the short side given" : "the other short side"
            reading.triangle.labels[1 - free] = "the other short side"
        }
        guard words.isUsedUp(rest) else { return nil }
        let given = Set(reading.sizes.map(\.key))
        switch asked[0] {
        case .item(let item, let name):
            return reading.answer(item, words, name)
        case .side:
            guard reading.triangle.known[3] == nil else { return nil }
            let missing = [0, 1, 2].filter { !given.contains("\($0)") }
            guard missing.count == 1 else { return nil }
            return reading.answer(missing[0], words, "length of the third side")
        case .between:
            // (Between the hypotenuse and the side given: that side is next to the angle.)
            guard given == ["1", "2"] else { return nil }
            return reading.answer(3, words, "angle between the two sides")
        case .smaller(let small):
            guard let (known, _, _) = GeometryUnits.together(reading.sizes, wanted: nil), known.count == 2 else { return nil }
            var trial = reading.triangle
            for (key, value) in known { if let item = Int(key) { trial.known[item] = value } }
            guard let angle = trial.find(3)?.value.size else { return nil }
            return reading.answer((angle < 45) == small ? 3 : 4, words, small ? "smallest angle" : "larger acute angle")
        }
    }

    /// "Is a triangle with sides 9 cm, 12 cm and 15 cm right-angled?"
    private static func isRightAngled(_ start: GeometryWords) -> Problem? {
        var words = start
        guard words.take(#"\b(?:(?:determine|decide|work out|find out|state) (?:whether|if) (?:or not )?|is )(?=(?:a|the|this|it)\b)(?=.*\bright[- ]angled)"#) != nil,
              let found = words.take(#"(?:\b(?:the )?(?:three |3 )?(?:lengths of the )?(?:three |3 )?)?\bsides?(?: of)?(?: (?:the|a|this) triangle)?\#(joining)\#(number),? \#(number),? (?:and )?\#(number)"#),
              let a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]), let c = GeometryWords.measure(found[9...12]),
              words.take(#"\b(?:an? )?right[- ]angled(?: triangle)?"#) != nil, words.isUsedUp("triangle|or not|or") else { return nil }
        guard a.unit == b.unit || a.unit == nil, b.unit == c.unit || b.unit == nil else { return nil }
        let sides = [a, b, c].map(\.value).sorted { $0.size < $1.size }
        guard sides[0].size + sides[1].size > sides[2].size, let left = GeometryValue(.power(sides[0].exact, .two) + .power(sides[1].exact, .two)), let right = GeometryValue(.power(sides[2].exact, .two)) else { return nil }
        let isRight = abs(left.size - right.size) < 1e-9 * right.size
        let steps = [Step("Pythagoras' theorem works only in a right-angled triangle", "So see whether the squares of the two shorter sides add up to the square of the longest.",
                          [MathLine(.symbol("\(sides[0].inSum)² + \(sides[1].inSum)²"), left.written), MathLine(.symbol("\(sides[2].inSum)²"), right.written)])
                        .hinted("Square the sides to test Pythagoras' theorem", "Add the squares of the two shorter sides. Then square the longest side on its own."),
                     Step(isRight ? "They're equal" : "They aren't equal", isRight ? "So the triangle has a right angle, opposite the longest side." : "So the triangle has no right angle.")
                        .hinted("Compare the two totals", "If they're equal, there's a right angle opposite the longest side. If they're not, there isn't one.")]
        return Geometry.told("whether the triangle is right-angled", [MathLine(.symbol(isRight ? "Yes, it is right-angled" : "No, it is not right-angled"))], steps)
    }

    /// Two sides and the angle between them, or three sides, of any triangle.
    private static func general(_ start: GeometryWords) -> Problem? {
        var words = start, reading = Reading()
        reading.triangle.labels = ["one side", "another side", "the third side", "one angle", "another angle", "the angle between them", "the area", "the perimeter"]
        let the = #"\b(?:\#(verb)|how long is) (?:the )?(?:size of |length of |value of )*(?:the |its )?"#, ofIt = #"(?: (?:of|in) (?:the |this |a )?triangle)?"#
        var target: (Int, String)?, extremes: Bool?
        var count = 0
        if words.take(the + #"(?:third|other|remaining|missing|unknown|last) side\#(ofIt)"#) != nil { target = (2, "length of the third side"); count += 1 }
        if let found = words.take(#"\b\#(verb) (?:the |its )?(?:exact )?(area|perimeter)\#(ofIt)"#) { target = (found[1].lowercased() == "area" ? 6 : 7, "\(found[1].lowercased()) of the triangle"); count += 1 }
        if words.take(the + #"angle between (?:them|(?:these|the) (?:two )?sides)"#) != nil { target = (5, "angle between the two sides"); count += 1 }
        if let found = words.take(the + #"(largest|smallest|biggest|greatest) angle\#(ofIt)"#) { extremes = found[1].lowercased() != "smallest"; count += 1 }
        guard count == 1 else { return nil }
        // "Two sides of 9 cm": both of them.
        words.change(#"\b(?:an )?isosceles triangle (?:with|that has|which has|has) two (?:equal )?sides(?: of)?(?: length)? \#(number) (?=and an angle)"#, to: "a triangle with sides $1$2 $3$4 and $1$2 $3$4 ")
        // "Sides 7 cm, 8 cm and an included angle of 30°"
        words.change(#"(sides?[a-z ]*?) \#(number), \#(number),? (?=and (?:an? |the )?(?:included )?angle)"#, to: "$1 $2$3 $4$5 and $6$7 $8$9 ")
        let sides = #"\b(?:the |its |two |three |other )*(?:of )?(?:the |its )?sides\#(ofIt)\#(joining)"#
        if let found = words.take(sides + number + ",? " + number + ",? and " + number) {
            guard var a = GeometryWords.measure(found[1...4]), var b = GeometryWords.measure(found[5...8]), let c = GeometryWords.measure(found[9...12]) else { return nil }
            if a.unit == nil, b.unit == nil { a.unit = c.unit; b.unit = c.unit }
            guard reading.add(0, a), reading.add(1, b), reading.add(2, c) else { return nil }
        } else if let found = words.take(sides + number + " and " + number) {
            guard var a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]) else { return nil }
            if a.unit == nil { a.unit = b.unit }
            guard reading.add(0, a), reading.add(1, b) else { return nil }
        } else { return nil }
        let between = #"between (?:them|(?:these|those|the) (?:two )?sides)"#
        if let found = words.take(#"\b(?:the |an |included )*(?:angle|included angle) \#(between)\#(joining)\#(degrees)"#) ?? words.take(#"\b(?:the |an )?included angle\#(joining)\#(degrees)"#) ?? words.take(#"\b(?:an? )?(?:angle of )?\#(degrees)(?: angle)? \#(between)"#) {
            guard reading.add(angle: 2, found[1]) else { return nil }
        }
        if let found = words.take(#"\b(?:the |an? )?(area|perimeter)\#(ofIt)\#(joining)\#(number)"#) { guard reading.add(found[1].lowercased() == "area" ? 6 : 7, GeometryWords.measure(found[2...5])) else { return nil } }
        if let found = words.take(#"\b(?:the )?angle(?: \#(between))? is (?:an )?(acute|obtuse)"#) { reading.triangle.obtuse[2] = found[1].lowercased() == "obtuse" }
        guard words.isUsedUp("triangle") else { return nil }
        if let extremes {
            guard let at = extreme(reading, largest: extremes) else { return nil }
            reading.triangle.labels = ["one side", "another side", "the third side", "one angle", "another angle", "the third angle", "the area", "the perimeter"]
            reading.triangle.labels[at + 3] = extremes ? "the largest angle" : "the smallest angle"
            let why = Step(extremes ? "It's opposite the longest side" : "It's opposite the shortest side", "The larger an angle in a triangle, the longer the side opposite it.")
                .hinted("Decide which angle it is", "The larger an angle in a triangle, the longer the side opposite it.")
            return reading.answer(at + 3, words, extremes ? "largest angle" : "smallest angle", after: [why])
        }
        guard let target else { return nil }
        return reading.answer(target.0, words, target.1)
    }

    private static func equilateral(_ start: GeometryWords) -> Problem? {
        var words = start, reading = Reading()
        reading.triangle.labels = ["one side", "another side", "the third side", "one angle", "another angle", "the angle between them", "the area", "the perimeter"]
        let ofIt = #"(?: (?:of|in) (?:the |this |an? )?(?:equilateral )?triangle)?"#
        guard let asked = words.take(#"\b\#(verb) (?:the |its )?(?:length of )?(?:the |its )?(?:exact |perpendicular |vertical )*(area|perimeter|height|side lengths?|length of (?:each|one|a) side)\#(ofIt)"#)?[1].lowercased() else { return nil }
        var lead: [Step] = []
        if let found = words.take(#"\b(?:(?:the |its |each |all |three |length of |of )*sides?(?: lengths?)?\#(ofIt)\#(joining)\#(number)(?: long)?)"#) {
            guard let side = GeometryWords.measure(found[1...4]) else { return nil }
            for item in 0..<3 { guard reading.add(item, side) else { return nil } }
        } else if let found = words.take(#"\bperimeter\#(ofIt)\#(joining)\#(number)"#), let whole = GeometryWords.measure(found[1...4]), let third = GeometryValue(whole.value.exact / .integer(3)), whole.unit?.power ?? 1 == 1 {
            for item in 0..<3 { guard reading.add(item, .init(value: third, unit: whole.unit, isAngle: false)) else { return nil } }
            lead = [Step("Find one side", "All three sides are equal, so divide the perimeter by 3.", [MathLine(.symbol("\(whole.value.inSum) ÷ 3"), third.written, suffix: whole.unit?.text)])]
            if asked.contains("side") {
                guard words.take(#"\bequilateral triangle\b"#) != nil, words.isUsedUp(rest), words.form.unit == nil else { return nil }
                return words.problem("side of the equilateral triangle", third, unit: whole.unit, steps: lead)
            }
        } else { return nil }
        guard !asked.contains("side"), words.takeAll(#"\bequilateral(?: triangle)?"#).count > 0 || true, words.isUsedUp("triangle|all|equal") else { return nil }
        lead.insert(Step("Each angle is 60°", "All three sides are equal, so all three angles are too, and they add up to 180°.")
            .hinted("Find the size of each angle", "All three sides are equal, so all three angles are too, and they add up to 180°."), at: 0)
        if asked == "height" {
            // Half of it is right-angled, with a side for its hypotenuse.
            var half = Reading()
            half.triangle.right = 2
            half.triangle.labels = ["the height", "half the base", "the side", "the angle at the base", "the angle at the top", "the right angle", "the area", "the perimeter"]
            guard let side = reading.sizes.first?.measure, half.add(2, side), half.add(angle: 0, "60") else { return nil }
            return half.answer(0, words, "height of the equilateral triangle", after: lead)
        }
        if asked == "perimeter" { return reading.answer(7, words, "perimeter of the equilateral triangle") }
        guard reading.add(angle: 2, "60") else { return nil }
        return reading.answer(6, words, "area of the equilateral triangle", after: lead)
    }

    /// Two equal sides (0 and 1), the base (2), and the angle between the equal sides at corner 2.
    private static func isosceles(_ start: GeometryWords) -> Problem? {
        var words = start, reading = Reading()
        reading.triangle.apex = 2
        // "Sides 13 cm, 13 cm and 10 cm": the two that are the same, and the base.
        if let found = words.groups(#"\bisosceles triangle(?: that| which)? (?:with|has) (?:side lengths|sides(?: lengths?| of lengths?| of)?) \#(number),? \#(number),? and \#(number)"#),
           let a = GeometryWords.measure(found[1...4]), let b = GeometryWords.measure(found[5...8]), let c = GeometryWords.measure(found[9...12]) {
            let sizes = [a, b, c].map(\.value.size)
            guard let odd = (0..<3).first(where: { at in Set(sizes.indices.filter { $0 != at }.map { sizes[$0] }).count == 1 && sizes.filter { $0 == sizes[at] }.count == 1 }), Set([a, b, c].compactMap { $0.unit?.text }).count <= 1 else { return nil }
            func number(_ at: Int) -> String { let four = Array(found[(1 + 4 * at)...(4 + 4 * at)]); return four[0] + four[1] + " " + (four[2] + four[3]).trimmingCharacters(in: .whitespaces) }
            words.change(NSRegularExpression.escapedPattern(for: found[0]), to: "isosceles triangle has equal sides \(number(odd == 0 ? 1 : 0)) and base \(number(odd))")
        }
        reading.triangle.labels = ["one equal side", "the other equal side", "the base", "a base angle", "the other base angle", "the angle between the equal sides", "the area", "the perimeter"]
        let ofIt = #"(?: (?:of|in) (?:the |this |an? )?(?:isosceles )?triangle)?"#
        let the = #"\b\#(verb) (?:the )?(?:size of |length of |value of )*(?:the |its |each |both |one of the )*"#
        // "One of the equal angles is 65°. Work out the third angle": the one between the equal sides.
        words.change(#"\b(?:one|each) of (?:the|its) (?:two )?(?:equal|base) angles\b"#, to: "each base angle")
        words.change(#"\beach base angle\#(ofIt)(?=\#(joining)\d)"#, to: "each base angle")
        words.change(#"\b(?:one|each) of (?:the|its) (?:two )?equal sides\b"#, to: "the equal sides")
        if words.has(#"\beach base angle\#(joining)\d"#) { words.change(the + #"(?:third|other|remaining|unequal) angle\b"#, to: "work out the angle between the equal sides") }
        var target: (Int, String)?, wantsHeight = false, wantsOthers = false, count = 0
        if let found = words.take(#"\b\#(verb) (?:the |its )?(?:exact )?(area|perimeter)\#(ofIt)"#) { target = (found[1].lowercased() == "area" ? 6 : 7, "\(found[1].lowercased()) of the triangle"); count += 1 }
        if words.take(the + #"(?:perpendicular |vertical )?height\#(ofIt)"#) != nil { wantsHeight = true; count += 1 }
        if words.take(the + #"(?:equal|base) angles?\#(ofIt)"#) != nil { target = (3, "base angle"); count += 1 }
        if words.take(the + #"(?:angle between the (?:two )?equal sides|(?:angle at the top|top angle|apex angle|vertical angle))\#(ofIt)"#) != nil { target = (5, "angle between the equal sides"); count += 1 }
        if words.take(the + #"(?:other|remaining|two other|other two) (?:two )?angles?\#(ofIt)"#) != nil { wantsOthers = true; count += 1 }
        if words.take(the + #"base\#(ofIt)"#) != nil { target = (2, "base of the triangle"); count += 1 }
        if words.take(the + #"(?:two )?equal sides?\#(ofIt)"#) != nil { target = (0, "length of each equal side"); count += 1 }
        guard count == 1 else { return nil }
        if let found = words.take(#"\b(?:the |its |each of the |two |both )*(?:equal |two equal )?sides(?: (?:that are )?(?:of )?equal)?(?: each)?\#(joining)(?:each )?\#(number)(?: each| long)*(?! ?(?:,|and) \d)"#) {
            guard let side = GeometryWords.measure(found[1...4]), reading.add(0, side), reading.add(1, side) else { return nil }
        }
        if let found = words.take(#"\b(?:the |its |an? )*(?:(?:each )?(?:of (?:the |its ))?(?:equal|base) angles?|base angles?)\#(joining)\#(degrees)"#) { guard reading.add(angle: 0, found[1]), reading.add(angle: 1, found[1]) else { return nil } }
        if let found = words.take(#"\b(?:the |an )?angle between (?:the |its )?(?:two )?equal sides\#(joining)\#(degrees)"#) ?? words.take(#"\b(?:and |with )*(?:the |an )?angle(?: of)? \#(degrees) between (?:them|(?:these|the|its) (?:two )?(?:equal )?sides)"#) { guard reading.add(angle: 2, found[1]) else { return nil } }
        if let found = words.take(#"\b(?:the |its |third |unequal |other )*(?:base|(?:third|unequal) side)(?: length)?\#(joining)\#(number)"#) ?? words.take(#"\b\#(number) base\b"#) { guard reading.add(2, GeometryWords.measure(found[1...4])) else { return nil } }
        if let found = words.take(#"\bperimeter\#(ofIt)\#(joining)\#(number)"#) { guard reading.add(7, GeometryWords.measure(found[1...4])) else { return nil } }
        if wantsOthers, let found = words.take(#"\b(?:one |an |the |of (?:its |the ))*angles?\#(joining)\#(degrees)"#), let size = Double(found[1]) {
            // An angle of 90° or more can only be the one between the equal sides; a smaller one could be any of them.
            guard size >= 90, reading.add(angle: 2, found[1]) else { return nil }
            reading.triangle.labels[3] = "each of the others"
            target = (3, "each of the other angles")
        } else if wantsOthers { return nil }
        guard words.takeAll(#"\bisosceles(?: triangle)?"#).count > 0 || true, words.isUsedUp("triangle") else { return nil }
        // The equal sides from the perimeter and the base, or the base from the perimeter and them.
        if let target, target.0 == 0 || target.0 == 2, let round = reading.sizes.first(where: { $0.key == "7" })?.measure, Set(reading.sizes.map(\.key)) == (target.0 == 0 ? ["7", "2"] : ["7", "0", "1"]), reading.triangle.known[3] == nil, reading.triangle.known[5] == nil,
           let other = reading.sizes.first(where: { $0.key == (target.0 == 0 ? "2" : "0") })?.measure, let (known, unit, change) = GeometryUnits.together([("P", round), ("s", other)], wanted: words.form.unit), let p = known["P"], let s = known["s"], words.form.unit == nil || words.form.unit?.name == unit {
            guard let left = GeometryValue(p.exact - (target.0 == 0 ? s.exact : .two * s.exact)), left.size > 0, let half = GeometryValue(Simplify.run(left.exact / .two)), target.0 == 0 ? half.size * 2 > s.size : left.size < 2 * s.size else { return nil }
            var steps = (change.map { [$0] } ?? []) + [Step(target.0 == 0 ? "Take the base from the perimeter" : "Take both equal sides from the perimeter", target.0 == 0 ? "What's left is the two equal sides together." : "What's left is the base.", [MathLine(.symbol(target.0 == 0 ? "\(p.inSum) − \(s.inSum)" : "\(p.inSum) − 2 × \(s.inSum)"), left.written, suffix: unit)])]
            if target.0 == 0 { steps.append(Step("Share it between the two equal sides", "", [MathLine(.symbol("\(left.inSum) ÷ 2"), half.written, suffix: unit)])) }
            return words.problem(target.1, target.0 == 0 ? half : left, unit: unit.flatMap { GeometryUnit($0) }, steps: steps)
        }
        if wantsHeight {
            guard let side = reading.sizes.first(where: { $0.key == "0" })?.measure, let base = reading.sizes.first(where: { $0.key == "2" })?.measure, let half = GeometryValue(base.value.exact / .integer(2)) else { return nil }
            var part = Reading()
            part.triangle.right = 2
            part.triangle.labels = ["the height", "half the base", "the side", "the angle at the base", "the angle at the top", "the right angle", "the area", "the perimeter"]
            guard part.add(2, side), part.add(1, .init(value: half, unit: base.unit, isAngle: false)) else { return nil }
            return part.answer(0, words, "height of the triangle", after: [Step("Split it down the middle", "The height cuts the base in half and makes two right-angled triangles.", [MathLine(.symbol("half the base"), half.written, suffix: base.unit?.text)])
                .hinted(nil, "The height cuts the base in half and makes two right-angled triangles. Start by halving the base.")])
        }
        guard let target else { return nil }
        return reading.answer(target.0, words, target.1)
    }

    // MARK: In a story

    /// Things that stand upright, and things that slope.
    private static let upright = "tower|building|tree|church|cliff|mast|flag ?pole|pole|lamp ?post|post|statue|monument|lighthouse|wall|house|chimney|skyscraper|castle|spire|structure|block of flats|telegraph pole|pillar|column|hill|mountain|pylon|crane"
    private static let sloping = "ladder|ramp|slide|plank|wire|string|rope|cable|kite string|zip ?wire|escalator|slope|beam|pole"

    /// A ladder against a wall, a ramp, a kite, an angle of elevation or depression: a right-angled triangle with its
    /// height for side 0, its distance along the ground for side 1, and the sloping side for its hypotenuse. Corner 0
    /// is on the ground.
    private static func story(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\b(?:ladder|ramp|slide|plank|kite|elevation|depression|escalator|wire|cable|rope|slope|beam|climbs|climbing|hill|shadow)\b"#), !start.has(#"\b(?:bearing|triangle|metres away|closer|further)\b"#) else { return nil }
        // "A vertical flagpole AB … the angle of elevation of A from C is 24°. Work out BC": a triangle with its corners named.
        var start = start
        // ("…of the top B of a vertical tower AB is 28°": the tower's own letters, and which is its top.)
        if let found = start.groups(#"\bangle of elevation of (?:the top,? (?:of the \#(upright),? )?)?(?-i:([A-Z])),? of (?:a |the )?(?:vertical )?(\#(upright)),? (?-i:([A-Z]{2}))(?![A-Za-z])"#) {
            start.change(NSRegularExpression.escapedPattern(for: found[0]), to: "angle of elevation of \(found[1])")
            start = start.adding(". the vertical \(found[2]) \(found[3]).")
            start.change(#"\b(\#(verb)) (?:the )?height of (?:the |this )?(?:\#(upright))"#, to: "$1 the length of \(found[3])")
        }
        if start.has(#"\bangle of elevation of (?:the top,? )?(?-i:[A-Z])(?![A-Za-z])"#) {
            var named = start
            guard let pole = named.take(#"\b(?:an? |the )?(?:vertical )?(?:\#(upright)),? (?-i:([A-Z])([A-Z]))(?![A-Za-z]),?"#), let seen = named.take(#"\b(?:the )?angle of elevation of (?:the top,? )?(?-i:([A-Z]))(?![A-Za-z])(?: from (?:the )?(?:point )?(?-i:([A-Z]))(?![A-Za-z]))?(?: is| =)* ?\#(degrees)"#), [pole[1], pole[2]].contains(seen[1]) else { return nil }
            let foot = pole[1] == seen[1] ? pole[2] : pole[1]
            var eye = seen[2]
            if let found = named.take(#"\b(?:from )?(?:a |the )?point,? (?-i:([A-Z]))(?![A-Za-z])(?: is)?(?: on)?(?: (?:the )?(?:same )?(?:level |horizontal )?ground)?"#) { guard eye.isEmpty || eye == found[1] else { return nil }; eye = found[1] }
            guard !eye.isEmpty, Set([seen[1], foot, eye]).count == 3 else { return nil }
            named.change(#"(?:\b(?:is|of height|which is|that is|has height|with height|stands) ?)+\#(number)(?: high| tall)?"#, to: ". \(seen[1])\(foot) = $1$2 $3$4.")
            named.change(#"\b(?:stands |standing )?on (?:level |horizontal |flat )*ground\b"#, to: "")
            named.change(#"\|"#, to: " ")
            named.change("(?s)^(.*)$", to: "triangle \(seen[1])\(foot)\(eye) is right-angled at \(foot). angle \(seen[1])\(eye)\(foot) = \(seen[3])°. $1")
            guard !named.has(#"\b(?:elevation|\#(upright))\b"#), var problem = GeometryTriangles.problem(named) else { return nil }
            problem.lead.insert(Step("Draw the triangle", "\(foot) is a right angle, as it stands straight up from the ground. The angle of elevation is at \(eye)."), at: 0)
            return problem
        }
        var words = start, reading = Reading()
        reading.triangle.right = 2
        reading.triangle.labels = ["the height", "the distance along the ground", "the sloping length", "the angle with the ground", "the angle with the vertical", "the right angle", "the area", "the perimeter"]
        let foot = #"(?:foot|base|bottom|end)"#, ground = #"(?:horizontal |level )?(?:horizontal|ground|floor)"#, wall = #"(?:vertical )?(?:wall|vertical|house|building|tree)"#
        let isSeen = words.has(#"\bangle of (?:elevation|depression)\b"#)
        // What's asked for.
        var targets: [(Int, String)] = []
        let it = #"(?:the |an? )?(?:\#(sloping)|it\b|kite|plane|top|boat|ship|car|point|object|buoy|man|woman|person|he\b|she\b)"#
        if words.take(#"\bhow (?:far|high) up the \#(wall) (?:(?:does|will|can|is|could) )?(?:the top of )?\#(it)(?: (?:will|can|does|could))?(?: reach(?:es)?| go| touch| rest)?(?: up the \#(wall))?"#) != nil { targets.append((0, "height reached")) }
        if words.take(#"\bhow (?:high|tall) (?:is|does) (?:the top of )?(?:the |an? )?(?:\#(upright)|kite|ladder|ramp|it\b|top of the (?:ladder|ramp|slide))(?: reach)?(?: (?:above|off|from) the ground| up the wall)?"#) != nil { targets.append((0, "height")) }
        if words.take(#"\b\#(verb) (?:the )?(?:vertical )?height (?:of|that|above|reached|up|to)(?: (?:the|a|by|it|which|top|end|of|is|ground|above|up|wall|reaches|reached|ladder|ramp|kite|slide|escalator|\#(upright))\b)*"#) != nil { targets.append((0, "height")) }
        if words.take(#"\bhow far (?:away )?(?:is |are )?(?:the |an? )?(?:\#(foot) of the (?:\#(sloping))|boat|ship|car|point|buoy|person|man|woman|he\b|she\b)(?: away)? (?:from |is it from )(?:the )?(?:\#(foot) of )?(?:the )?(?:\#(upright))"#) != nil { targets.append((1, "distance from the foot")) }
        if words.take(#"\bhow far (?:away )?from the (?:\#(foot) of the )?(?:\#(wall)|\#(upright)) (?:should|must|is|can|will|does) (?:the |it )?(?:\#(foot) of (?:the )?(?:\#(sloping)))? ?(?:be|stand|go)?(?: placed| put)?"#) != nil { targets.append((1, "distance from the foot")) }
        if words.take(#"\b\#(verb) (?:the )?(?:horizontal )?distance (?:of |from |between )(?:the )?(?:\#(foot) of the (?:\#(sloping)|\#(upright))|boat|ship|car|point|buoy)(?: (?:from|to|and) (?:the )?(?:(?:\#(foot) of )?(?:the )?(?:\#(upright))|boat|ship|car|point|buoy))"#) != nil { targets.append((1, "distance along the ground")) }
        if words.take(#"\b(?:\#(verb) (?:the )?length of|how long is) (?:the |this )?(?:\#(sloping))"#) != nil { targets.append((2, "sloping length")) }
        if let found = words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the )?(?:acute )?angle (?:that |which |between )?\#(it)(?: makes| forms| and)?(?: with)? (?:the )?(\#(ground)|\#(wall))"#) {
            targets.append(found[1].range(of: #"ground|floor|horizontal"#, options: [.regularExpression, .caseInsensitive]) != nil ? (3, "angle with the ground") : (4, "angle with the wall"))
        }
        if words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the )?angle of (?:elevation|depression)"#) != nil { targets.append((3, "angle of elevation")) }
        guard targets.count == 1 else { return nil }
        // Seen from someone's eyes, not from the ground: that much more on the height.
        var eyes: GeometryWords.Measure?
        if isSeen, targets[0].0 == 0, !words.has(#"\bdepression\b"#), let found = words.take(#"(?:\b(?:[a-z]+'s|his|her|the|whose|and|with|if|their) )*\b(?:eyes?|eye level|eye height)(?: level| height)? (?:is|are) \#(number) (?:above|from|off) (?:the )?(?:level |horizontal )?(?:ground|floor)"#) { eyes = GeometryWords.measure(found[1...4]); guard eyes != nil else { return nil }; words.change(#"(?-i:\b[A-Z][a-z]+\b)(?= is standing| stands)"#, to: "he") }
        // The angle: one only, with the ground, the wall, or a line of sight.
        if isSeen {
            if targets[0].0 != 3 {
                guard words.take(#"\bangle of (?:elevation|depression)"#) != nil, let found = words.take(degrees), reading.add(angle: 0, found[1]) else { return nil }
            }
        } else if let found = words.take(#"\b(?:an? )?(?:angle\#(joining))?\#(degrees)(?: angle)?(?: (?:with|to|from|between it and))? (?:the )?(\#(ground)|\#(wall))"#) ?? words.take(#"\bangle between \#(it) and the (\#(ground)|\#(wall))\#(joining)\#(degrees)"#).map({ [$0[0], $0[2], $0[1]] }) {
            guard reading.add(angle: found[2].range(of: #"ground|floor|horizontal"#, options: [.regularExpression, .caseInsensitive]) != nil ? 0 : 1, found[1]) else { return nil }
        }
        // ("The angle the ladder makes with the ground must be 75°.")
        if !isSeen, reading.triangle.known.isEmpty, let found = words.take(#"\bangle (?:that |which )?\#(it) (?:makes|forms) with (?:the )?(\#(ground)|\#(wall))(?: (?:must|should|has to|needs to))?(?: be| is| of| =)* ?\#(degrees)"#) {
            guard reading.add(angle: found[1].range(of: #"ground|floor|horizontal"#, options: [.regularExpression, .caseInsensitive]) != nil ? 0 : 1, found[2]) else { return nil }
        }
        // The end of a shadow is where the sun's rays come down past the top.
        if isSeen, let found = words.take(#"\b(?:casts?|has|have|makes?|throws?|with)? ?(?:an? |the |its )?(?:length of (?:the |its )?)?shadow(?:,|(?: (?:that|which|is|of|on|the|horizontal|ground|length)))* ?\#(number)(?: long| in length)?(?: on (?:the )?(?:horizontal |level |flat )*ground)?"#) {
            guard reading.add(1, GeometryWords.measure(found[1...4])) else { return nil }
        }
        // How far up the slope it goes, or how far it has flown.
        if !isSeen, let found = words.take(#"\b(?:after |when |and |then |he |she |it |the plane |the aeroplane |the car |has |have |had )*(?:flown|flies|flying|walked|walks|walking|cycled|cycles|driven|drives|travelled|travels|travelling)(?: for| a distance of)? \#(number)(?: up| along| through the air)?(?: (?:the|this) (?:hill|slope|road|path|ramp))?"#) {
            guard reading.add(2, GeometryWords.measure(found[1...4])) else { return nil }
        }
        // Along the ground: how far from the foot of the wall or the tower.
        if let found = words.take(#"\b(?:is |at |are |stands |standing |placed |being |a (?:horizontal )?distance of )*\#(number) (?:away |horizontally |metres )?(?:away )?from (?:the |its |a )?(?:\#(foot)(?: of (?:the |a )?(?:vertical )?(?:\#(upright)))?|\#(wall)|(?:vertical )?(?:\#(upright)))"#) ?? words.take(#"\b(?:a |the )?(?:horizontal distance|horizontal length)\#(joining)\#(number)"#)
            ?? (isSeen ? words.take(#"\bfrom (?:a|the) point (?:which is |that is |on the ground |on level ground )*\#(number) away(?: from (?:it|the \#(upright)))?"#) : nil) {
            guard reading.add(1, GeometryWords.measure(found[1...4])) else { return nil }
        }
        // Up: how high it reaches, or how tall the thing is.
        if let found = words.take(#"\b(?:reach(?:es)?|touch(?:es)?|rests against|meets|rises|is|to|at)(?: (?:the wall|by|through|up|to|at|a|vertical|height|of|point|distance))* \#(number) (?:up|above|high up)(?: (?:the )?(?:vertical )?(?:wall|ground|house|building|floor))?"#)
            ?? words.take(#"\brises(?: by| through| up| to)?(?: a)?(?: vertical)?(?: height| distance)?(?: of)? \#(number)(?: vertically)?"#) ?? words.take(#"\b(?:is |which is |that is |of height |has (?:a )?height (?:of )?|a |(?:vertical )?height(?: of| is|:)* ?)*\#(number) (?:high|tall)\b"#)
            ?? words.take(#"\b(?:of |has |with |and |is |the |a |to )*(?:vertical )?height(?: of (?:the |a )?(?:\#(upright)))?(?: of| is| =|:)* ?\#(number)"#) ?? words.take(#"\b\#(number)[- ](?:high |tall )?(?:vertical )?(?:tower|building|tree|cliff|mast|flag ?pole|lighthouse)\b"#) {
            guard reading.add(0, GeometryWords.measure(found[1...4])) else { return nil }
        }
        if let found = words.take(#"\b(?:\#(sloping))\b(?:,|(?: (?:is|of|has|that|which|with|a|length)))* ?\#(number)(?: long| in length)?"#) ?? words.take(#"\b\#(number)(?: long)? (?:\#(sloping))\b"#) {
            guard reading.add(2, GeometryWords.measure(found[1...4])) else { return nil }
        }
        // (Everything else it says is where things stand.)
        guard words.isUsedUp("\(upright)|\(sloping)|kite|vertical|horizontal|ground|floor|level|leans|leaning|lean|leant|rests|resting|rest|placed|stands|standing|stand|against|foot|base|bottom|top|from|boat|ship|car|buoy|point|person|man|woman|he|she|angle|makes|making|make|straight|flat|reaches|up|flying|flies|taut|attached|fixed|sea|out at sea|observer|looks|sees|looking|safely|safety|safe|must|should|inclined|due|his|her|end|surface|over|plane|aeroplane|takes off|climbs|climbing|sun|when|casts|road|hill|slopes|walking|cyclist|walker|straight up") else { return nil }
        if isSeen { reading.triangle.labels[3] = words.said(#"\bdepression\b"#) ? "the angle of depression" : "the angle of elevation" }
        var lead: [Step] = []
        if words.said(#"\bangle of depression\b"#) { lead = [Step("Move the angle to the ground", "The angle of depression is measured down from the horizontal. It's equal to the angle at the bottom of the triangle: they're alternate angles.")] }
        if let eyes {
            guard let far = reading.sizes.first(where: { $0.key == "1" })?.measure, reading.sizes.count == 1, let turn = reading.triangle.known[3], let (known, unit, change) = GeometryUnits.together([("d", far), ("e", eyes)], wanted: words.form.unit), words.form.unit == nil || words.form.unit?.name == unit,
                  let d = known["d"], let e = known["e"], let up = GeometryValue(d.exact * .function(.tan, turn.exact)), let whole = GeometryValue(Simplify.run(up.exact + e.exact)) else { return nil }
            func line(_ sum: String, _ value: GeometryValue) -> MathLine { MathLine(parts: [.symbol(sum), value.isNeat ? value.written : .number(.real(value.size))], suffix: unit) }
            return words.problem("height", whole, unit: unit.flatMap { GeometryUnit($0) }, steps: (change.map { [$0] } ?? []) + [Step("Find the height above eye level", "The distance along the ground is next to the angle, and this height is opposite it, so use the tangent.", [line("\(d.inSum) × tan \(turn.inSum)°", up)]),
                                                                                                                 Step("Add the height of the eyes", "", [line("\(up.isNeat ? up.inSum : GeometryValue.short(up.size)) + \(e.inSum)", whole)])])
        }
        return reading.answer(targets[0].0, words, targets[0].1, after: lead)
    }

    /// "A ship sails 24 km due north and then 10 km due east. How far is the ship from its starting point?"
    private static func journey(_ start: GeometryWords) -> Problem? {
        var words = start, reading = Reading()
        let compass = "(north|south|east|west)", moves = "sails|travels|walks|flies|runs|drives|cycles|goes|moves|swims|rides"
        guard words.has(#"\b\#(compass)\b"#), let found = words.take(#"\b(?:\#(moves))(?: for)? \#(number)(?: (?:due|directly|to the))? \#(compass),?(?: and)?(?: (?:then|turns))?(?: (?:and|then))*(?: (?:\#(moves)))?(?: (?:for|a further|another))? \#(number)(?: (?:due|directly|to the))? \#(compass)\b"#),
              let first = GeometryWords.measure(found[1...4]), let second = GeometryWords.measure(found[6...9]) else { return nil }
        let upDown = ["north", "south"]
        guard upDown.contains(found[5].lowercased()) != upDown.contains(found[10].lowercased()) else { return nil }
        guard words.take(#"\b(?:how far (?:away )?(?:is|are) (?:the |they|he|she|it)?(?: ?(?!from)[a-z]+)?(?: now| then)?(?: away)? from (?:the |its |his |her |their )?(?:starting (?:point|position|place)|start|port|home|harbour|where (?:it|he|she|they) started)|\#(verb) (?:the )?(?:shortest |direct |straight[- ]line )*distance (?:of |from |between )?(?:the |its |his |her )?(?:(?!from\b|starting\b)[a-z]+ )?(?:is )?(?:from |back to |to |and )?(?:the |its |his |her |their )?(?:starting (?:point|position|place)|start|port|home|harbour)(?: (?:to|and) (?:the |its |his |her )?(?:finishing|end) (?:point|position))?)"#) != nil else { return nil }
        reading.triangle.right = 2
        reading.triangle.labels = ["the distance \(found[5].lowercased())", "the distance \(found[10].lowercased())", "the distance from the start", "", "", "", "", ""]
        // (Who is travelling: "A ship", "Sam", "in a boat".)
        _ = words.take(#"(?:^|(?<=[.|] ))(?:an? |the )?(?:[a-z]+ ){0,2}(?=\|)"#)
        guard reading.add(0, first), reading.add(1, second), words.isUsedUp("from|port|harbour|starts|starting|leaves") else { return nil }
        return reading.answer(2, words, "distance from the starting point", after: [Step("The two legs are at right angles", "\(found[5].capitalized) and \(found[10].lowercased()) are at right angles, so the journey makes a right-angled triangle, with the distance from the start for its hypotenuse.")
            .hinted("Sketch the journey", "\(found[5].capitalized) and \(found[10].lowercased()) are at right angles, so it makes a right-angled triangle. The distance from the start is its longest side.")])
    }

    // MARK: Between two points

    /// "Find the distance between the points (2, 3) and (8, 11)."
    private static func points(_ start: GeometryWords) -> Problem? {
        var words = start
        let place = #"(?:the )?(?:points? )?(?:(?-i:[A-Z]) ?)?(?:is |is the point |= ?|at )?\( ?(-?\d+(?:\.\d+)?) ?[,;] ?(-?\d+(?:\.\d+)?) ?\)"#
        guard words.has(#"\bdistance\b|\blength of\b"#), let first = words.take(place), let second = words.take(place), !words.has(#"\d"#) else { return nil }
        guard words.take(#"\b\#(verb) (?:the )?(?:exact |shortest |direct )?(?:distance|length)(?: of)?(?: the)?(?: straight)?(?: line)?(?: segment)?(?: (?:joining|between|from|connecting))?(?: (?-i:[A-Z]{2}|[A-Z] (?:to|and) [A-Z]))?(?![A-Za-z])"#) != nil,
              words.isUsedUp("points|point|between|from|joining|line|segment|(?-i:[A-Z])|coordinates|joins") else { return nil }
        let numbers = [first[1], first[2], second[1], second[2]].compactMap { text -> Expr? in Rational.parse(text.replacingOccurrences(of: "-", with: "")).map { .number(.exact(text.hasPrefix("-") ? $0.negated : $0)) } }
        guard numbers.count == 4, let across = GeometryValue(numbers[2] - numbers[0]), let up = GeometryValue(numbers[3] - numbers[1]),
              let length = GeometryValue(.power(Simplify.run(.power(across.exact, .two) + .power(up.exact, .two)), .half)), length.size > 0 else { return nil }
        func bracket(_ expr: Expr) -> String { let text = Format.text(expr); return text.hasPrefix("−") ? "(\(text))" : text }
        let wide = GeometryValue(.number(.real(abs(across.size)))) ?? across, tall = GeometryValue(.number(.real(abs(up.size)))) ?? up
        let steps = [Step("How far across, and how far up", "Take one x-coordinate from the other, and one y-coordinate from the other.",
                          [MathLine(.symbol("across: \(Format.text(GeometryValue(numbers[2])?.written ?? numbers[2])) − \(bracket(GeometryValue(numbers[0])?.written ?? numbers[0]))"), across.written), MathLine(.symbol("up: \(Format.text(GeometryValue(numbers[3])?.written ?? numbers[3])) − \(bracket(GeometryValue(numbers[1])?.written ?? numbers[1]))"), up.written)]).hinted("Find how far across and how far up"),
                     Step("Pythagoras' theorem", "Those are the short sides of a right-angled triangle, and the distance is its hypotenuse.", [MathLine(.symbol("distance"), .symbol("√(\(wide.inSum)² + \(tall.inSum)²)"), length.isNeat ? length.written : .symbol(GeometryValue.short(length.size)))])
                        .hinted("Use Pythagoras' theorem", "Those are the short sides of a right-angled triangle, and the distance is the longest. Square them, add, then square root.")]
        return words.problem("distance between the points", length, unit: words.form.unit, steps: steps)
    }
}
