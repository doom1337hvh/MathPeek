import Foundation

/// A figure of several triangles, by its letters: "ABC and ACD are right-angled triangles. AB = 8 cm…", "ABCD is a quadrilateral…",
/// "D is the point on BC such that…", "ABC is a straight line on horizontal ground and CD is a vertical tower…". Everything told is
/// a side or an angle, and each triangle (or straight line) gives another one until what's asked for is reached. Every word has
/// to be understood, and everything told has to fit together, or there's no answer.
enum GeometryFigure {
    private static let verb = GeometryWords.verb, number = GeometryWords.quantity
    private static let upright = "tower|building|tree|church|cliff|mast|flag ?pole|pole|lamp ?post|post|statue|monument|lighthouse|wall|house|chimney|skyscraper|castle|pylon|column|pillar"

    static func problem(_ given: GeometryWords) -> Problem? {
        guard given.has(#"(?-i:\b[A-Z]{3,8}\b)"#), !given.has(#"\b(?:circle|radius|diameter|vector|similar|congruent|bearing|cuboid|cube|pyramid|prism|depression|arc|sector|not|bisects?|equilateral|coordinates)\b|(?-i:\b[A-Z]\()"#) else { return nil }
        var figure = Figure()
        return figure.read(given)
    }

    // MARK: What is known of a figure

    private struct Fact {
        let value: GeometryValue
        var step: Step?
        var needs: [String] = []
    }

    /// Parts that make a whole: lengths along a line, angles side by side, angles that make 180° or 360°.
    private struct Whole {
        let parts: [String]
        /// The one they make, or how many degrees.
        var whole: String?
        var total = 0
        let why: String
    }

    /// Lines cut by parallel ones: each pair is in the same ratio.
    private struct Scale {
        let pairs: [(String, String)]
        let why: String
    }

    private struct Figure {
        var scales: [Scale] = []
        /// Two lengths in a ratio told.
        var shares: [(a: String, b: String, one: GeometryValue, two: GeometryValue, why: String)] = []
        var points: [String] = []
        /// Points in order along a straight line.
        var lines: [[String]] = []
        /// Corners in order round a four-sided shape.
        var ring: [String] = []
        var same: [String: String] = [:]
        var facts: [String: Fact] = [:]
        var told: [String] = []
        var names: [String: String] = [:]
        var wholes: [Whole] = []

        // MARK: Names

        func root(_ key: String) -> String { var key = key; while let next = same[key] { key = next }; return key }
        mutating func join(_ a: String, _ b: String) { let (a, b) = (root(a), root(b)); if a != b { same[b] = a } }

        mutating func side(_ p: String, _ q: String) -> String {
            let key = "s" + [p, q].sorted().joined()
            if names[key] == nil { names[key] = p + q }
            return root(key)
        }

        /// The way a point is from another: along a line, every point on that side is the same way.
        func way(_ from: String, _ to: String) -> String {
            for line in lines {
                guard let a = line.firstIndex(of: from), let b = line.firstIndex(of: to) else { continue }
                return (b > a ? Array(line[(a + 1)...]) : Array(line[..<a])).min() ?? to
            }
            return to
        }

        func isStraight(_ a: String, _ b: String, _ c: String) -> Bool { lines.contains { Set([a, b, c]).isSubset(of: Set($0)) } }

        mutating func angle(_ p: String, _ v: String, _ q: String) -> String {
            let key = "a\(v)" + [way(v, p), way(v, q)].sorted().joined()
            if names[key] == nil { names[key] = "angle \(p)\(v)\(q)" }
            return root(key)
        }

        mutating func tell(_ key: String, _ value: GeometryValue, isTold: Bool = true) -> Bool {
            if let known = facts[key] { return abs(known.value.size - value.size) < 1e-9 * max(1, value.size) }
            facts[key] = Fact(value: value)
            if isTold { told.append(key) }
            return true
        }

        // MARK: Reading

        mutating func add(_ letters: String) { for letter in letters.map(String.init) where !points.contains(letter) { points.append(letter) } }

        mutating func read(_ given: GeometryWords) -> Problem? {
            var words = given
            words.change(#"\b(?:the )?(?:diagram|figure|picture|sketch) (?:below )?shows (?:the |a |an |two )?"#, to: "")
            words.change(#"\b(?:is |are )?not (?:drawn )?(?:accurately drawn|to scale|accurate)\b"#, to: "")
            words.change(#"\bright[- ]angled?\b"#, to: "right-angled")
            var triangles: [String] = [], rightAngled: [String] = [], isRing = false, isTrapezium = false, tower: (top: String, foot: String)?, equal: [(String, String)] = [], parallel: [(String, String)] = []
            // "A, B and C are three towns": points, whatever they are.
            words.change(#"(?<![A-Za-z])(?-i:([A-Z]))(?:, ?(?-i:([A-Z])))?,? and (?-i:([A-Z])) are (?:the positions of )?(?:three |two |the )*(?:towns|villages|ships|places|points|trees|buoys|cities|boats|islands)\b(?! on\b)"#, to: "")
            // "The perpendicular from C to AB meets AB at D."
            words.change(#"\b(?:the )?perpendicular (?:line )?from (?-i:([A-Z])) (?:to|on) (?-i:([A-Z]{2})) (?:meets|cuts|hits) (?-i:\2) at (?-i:([A-Z]))(?![A-Za-z])"#, to: "$3 is on $2 . $1$3 is perpendicular to $2")
            // A regular polygon: every side the same, every corner the same angle.
            var regular: (name: String, all: [String])?
            if let found = words.take(#"(?<![A-Za-z])(?-i:([A-Z]{5,8})) is a regular (pentagon|hexagon|heptagon|octagon)\b"#) ?? words.take(#"\b(?:the |a |in |in the )*regular (pentagon|hexagon|heptagon|octagon),? (?-i:([A-Z]{5,8}))(?![A-Za-z])"#).map({ [$0[0], $0[2], $0[1]] }) {
                let all = found[1].map(String.init), many = ["pentagon": 5, "hexagon": 6, "heptagon": 7, "octagon": 8][found[2].lowercased()]
                guard all.count == many, Set(all).count == many else { return nil }
                add(found[1])
                ring = all
                regular = (found[2].lowercased(), all)
                for at in 1..<all.count { equal.append((all[0] + all[1], all[at] + all[(at + 1) % all.count])) }
                words.change(#"^([ |.,]*)(?:(?:with|of|has|and|its|each) )*(?:sides?|side lengths?)(?: of)?(?: length)? (?=\d)"#, to: "$1 \(all[0])\(all[1]) = ")
            }
            // The shapes named.
            if let found = words.take(#"(?<![A-Za-z])(?-i:([A-Z]{4})) is an? (?:convex |isosceles )?(quadrilateral|kite|trapezium|parallelogram|rectangle|square|rhombus|field)\b"#) ?? words.take(#"\b(?:an? |the |in |in the )*(quadrilateral|kite|trapezium|parallelogram|rectangle|square|rhombus),? (?-i:([A-Z]{4}))(?![A-Za-z])"#).map({ [$0[0], $0[2], $0[1]] }) {
                let all = found[1].map(String.init), kind = found[2].lowercased()
                guard Set(all).count == 4 else { return nil }
                add(found[1])
                ring = all
                isRing = true
                if ["parallelogram", "rectangle", "square", "rhombus"].contains(kind) {
                    parallel += [(all[0] + all[1], all[3] + all[2]), (all[1] + all[2], all[0] + all[3])]
                    equal += [(all[0] + all[1], all[3] + all[2]), (all[1] + all[2], all[0] + all[3])]
                }
                if kind == "square" || kind == "rhombus" { equal.append((all[0] + all[1], all[1] + all[2])) }
                isTrapezium = kind == "trapezium"
                if kind == "rectangle" || kind == "square" { rightAngled.append("ring") }
                if kind == "square" || kind == "rhombus" { words.change(#"^([ |.,]*)(?:(?:with|of|has|and|its) )*(?:sides?|side lengths?)(?: of)?(?: length)? (?=\d)"#, to: "$1 \(all[0])\(all[1]) = ") }
            }
            // (Which two sides are equal has to be told.)
            if words.has(#"\bisosceles\b"#) { guard words.has(#"(?<![A-Za-z])(?-i:[A-Z]{2}) ?= ?(?-i:[A-Z]{2})(?![A-Za-z])"#) else { return nil }; words.change(#"\b(?:an )?isosceles\b ?"#, to: "a ") ; words.change(#"\ba a\b"#, to: "a") }
            let three = #"(?-i:([A-Z]{3}))(?![A-Za-z])"#
            for pattern in [#"(?<![A-Za-z])"# + three + " and " + three + #" are (?:both |two )*(right-angled )?triangles\b"#, #"\b(?:two |the )*(?:(right-angled) )?triangles,? "# + three + " and " + three, #"(?<![A-Za-z])(?:triangle )?"# + three + " and (?:triangle )?" + three + " are both (right-angled)"] {
                guard let found = words.take(pattern) else { continue }
                let names = found.dropFirst().filter { $0.count == 3 && $0 == $0.uppercased() }, isRight = found.dropFirst().contains { $0.lowercased().hasPrefix("right-angled") }
                names.forEach { add($0) }
                triangles += names
                if isRight { rightAngled += names }
            }
            while let found = words.take(#"(?<![A-Za-z])"# + three + #" is an? (right-angled )?triangle\b"#) ?? words.take(#"(?<!and )(?<!of )(?<!of the )\b(?:in |the |an? )*(right-angled )?triangle,? "# + three).map({ [$0[0], $0[2], $0[1]] }) {
                add(found[1])
                triangles.append(found[1])
                if !found[2].isEmpty { rightAngled.append(found[1]) }
                guard points.count <= 7 else { return nil }
            }
            // (Every letter in a name is a point.)
            if let names = Patterns.expression(pattern: #"(?-i:\b[A-Z]{2,5}\b)"#) {
                let text = words.rest
                for match in names.matches(in: text, range: NSRange(text.startIndex..., in: text)) { if let range = Range(match.range, in: text) { add(String(text[range])) } }
                guard points.count <= 8 else { return nil }
            }
            words.change(#"(?<![A-Za-z])((?-i:[A-Z]{3})) and ((?-i:[A-Z]{3})) are (?:two |both )?straight lines\b"#, to: "$1 is a straight line . $2 is a straight line")
            words.change(#"(?<![A-Za-z])((?-i:[A-Z]{3}))(?: is)? (?:with )?a right[- ]angled? at ((?-i:[A-Z]))(?![A-Za-z])"#, to: "$1 with a right-angled at $2")
            // "…with a right angle at B": of the one triangle named before it.
            if let found = words.take(#"\b(?:with |has |and )*(?:a )?right-angled at (?-i:([A-Z]))(?![A-Za-z])"#) {
                guard let three = triangles.last, triangles.count == 1 || found[0].isEmpty == false, let v = three.map(String.init).firstIndex(of: found[1]) else { return nil }
                let all = three.map(String.init)
                words = words.adding(" . angle \(all[(v + 1) % 3])\(all[v])\(all[(v + 2) % 3]) = 90° .")
            }
            // Points on lines.
            while let found = words.take(#"(?<![A-Za-z])(?-i:([A-Z]{3,5})) is a straight line\b"#) { lines.append(found[1].map(String.init)); add(found[1]) }
            if let found = words.take(#"(?<![A-Za-z])(?-i:([A-Z])), ?(?-i:([A-Z])),? and (?-i:([A-Z])) (?:are|lie|are points) (?:on|in) (?:a|the same) straight line\b"#) { lines.append(Array(found[1...3])); add(found[1...3].joined()) }
            let on = #"(?<![A-Za-z])(?:point )?(?-i:([A-Z])) (?:is|lies) (?:(the )?(mid-?point) of|(?:the |a )?(?:point )?on)(?: the)?(?: straight)?(?: line| side)? (?-i:([A-Z])([A-Z]))(?![A-Za-z])(?:,? (?:such that|so that|where|with))?"#
            while let found = words.take(on) {
                guard found[1] != found[4], found[1] != found[5], found[4] != found[5] else { return nil }
                lines.append([found[4], found[1], found[5]])
                add(found[4] + found[1] + found[5])
                if !found[3].isEmpty { equal.append((found[4] + found[1], found[1] + found[5])) }
            }
            if let found = words.take(#"(?<![A-Za-z])(?:the points )?(?-i:([A-Z]))(?:, ?(?-i:([A-Z])))? and (?-i:([A-Z])) are (?:three |two )?(?:points )?on (?=horizontal|level|the (?:horizontal|level))"#) { add(found[1...3].joined()) }
            // "…where AD : DB = 1 : 3": shares of the whole line.
            while let found = words.take(#"\b(?:and |where |such that |so that )?(?-i:([A-Z])([A-Z])) ?: ?(?-i:([A-Z])([A-Z])) ?(?:=|is) ?(\d+) ?: ?(\d+)"#) {
                guard let a = GeometryExact.parse(found[5]), let b = GeometryExact.parse(found[6]), a.numerator > 0, b.numerator > 0, scales.count < 3, let middle = [found[1], found[2]].first(where: { [found[3], found[4]].contains($0) }), let p = [found[1], found[2]].first(where: { $0 != middle }), let q = [found[3], found[4]].first(where: { $0 != middle }), p != q else { return nil }
                let isWhole = isStraight(p, q, middle)
                guard isWhole, let one = GeometryValue(a.expr), let two = GeometryValue(b.expr) else { return nil }
                shares.append((side(found[1], found[2]), side(found[3], found[4]), one, two, "\(found[1])\(found[2]) : \(found[3])\(found[4]) = \(found[5]) : \(found[6])"))
            }
            // A tower on level ground, and the angles its top is seen at.
            if let found = words.take(#"\b(?:an? |the )?vertical (?:\#(upright)),? (?-i:([A-Z])([A-Z]))(?![A-Za-z]),?(?: (?:stands |standing |is )?on)?"#) ?? words.take(#"(?<![A-Za-z])(?-i:([A-Z])([A-Z])) is an? vertical (?:\#(upright))\b(?: (?:standing |which stands )?on(?= ))?"#) {
                add(found[1] + found[2])
                words.change(#"\b(?:(?:with|of|which is|which has|that is|that has|has|is|and|a) )*(?:height(?: of)? \#(number)|\#(number) (?:high|tall)\b)"#, to: ". \(found[1])\(found[2]) = $1$5$2$6 $3$7$4$8 .")
                var ground: [String] = []
                if let said = words.take(#"\b(?:(?:on|the) )*(?:horizontal|level) ground,? (?-i:([A-Z]{3,4}))(?![A-Za-z])"#) { ground = said[1].map(String.init); add(said[1]) }
                var seen: [(String, String, GeometryValue)] = []
                while let said = words.take(#"\b(?:and )?(?:the )?angles? of elevation of (?:the top of the (?:\#(upright)),? |the top,? |the point )?(?-i:([A-Z]))?(?![A-Za-z]) ?from (?:the )?(?:point )?(?-i:([A-Z]))(?![A-Za-z]) (?:is|=) \#(number)"#) {
                    guard let measure = GeometryWords.measure(said[3...6]), measure.isAngle, measure.value.size > 0, measure.value.size < 90, seen.count < 3 else { return nil }
                    seen.append((said[1], said[2], measure.value))
                }
                guard !seen.isEmpty else { return nil }
                let tops = Set(seen.map(\.0).filter { !$0.isEmpty })
                guard tops.count <= 1, let top = tops.first ?? (ground.contains(found[2]) ? found[1] : (ground.contains(found[1]) ? found[2] : nil)), [found[1], found[2]].contains(top) else { return nil }
                let foot = top == found[1] ? found[2] : found[1]
                tower = (top, foot)
                for (_, eye, size) in seen {
                    add(eye)
                    guard eye != top, eye != foot, tell(angle(top, eye, foot), size) else { return nil }
                }
            }
            guard points.count >= 3, points.count <= 8, lines.count <= 4 else { return nil }
            // (Two lines of the same three points in another order, or a line folded back on itself, is a misreading.)
            for line in lines where Set(line).count != line.count { return nil }
            for (at, line) in lines.enumerated() { for other in lines[(at + 1)...] where Set(line).intersection(other).count > 1 { return nil } }
            if let tower { for point in points where point != tower.top && point != tower.foot { guard let right = GeometryValue(.integer(90)), tell(angle(tower.top, tower.foot, point), right, isTold: false) else { return nil } } }

            // What's asked for.
            enum Ask { case side(String, String), angle(String, String, String), area([String]), perimeter([String]) }
            let ask: Ask, name: String
            if let found = words.take(#"\b\#(verb) (?:the )?(?:size of |value of )?(?:the )?(?:acute |obtuse )?angle (?-i:([A-Z])([A-Z])([A-Z]))(?![A-Za-z])"#) { (ask, name) = (.angle(found[1], found[2], found[3]), "angle " + found[1...3].joined()) }
            else if let found = words.take(#"\b\#(verb) (?:the )?(?:total )?(area|perimeter) of (?:the )?(?:triangle |quadrilateral |trapezium |parallelogram |shape |field |figure )?(?-i:([A-Z]{3,4}))(?![A-Za-z])"#) {
                let all = found[2].map(String.init)
                guard all.count == 3 || all == ring || (ring.isEmpty && isAround(all)) else { return nil }
                (ask, name) = (found[1].lowercased() == "area" ? .area(all) : .perimeter(all), "\(found[1].lowercased()) of \(found[2])")
                if all.count == 4, ring.isEmpty { ring = all }
            } else if ring.count == 4, let found = words.take(#"\b\#(verb) (?:the )?(?:total )?(area|perimeter) of (?:the |this )?(?:quadrilateral|trapezium|parallelogram|rhombus|shape|field|figure)\b"#) { (ask, name) = (found[1].lowercased() == "area" ? .area(ring) : .perimeter(ring), found[1].lowercased()) }
            else if let tower, words.take(#"\b\#(verb) (?:the )?height of (?:the |this )?(?:vertical )?(?:\#(upright))(?:,? (?-i:\#(tower.top)\#(tower.foot)|\#(tower.foot)\#(tower.top))(?![A-Za-z]))?"#) != nil { (ask, name) = (.side(tower.top, tower.foot), "height") }
            else if let found = words.take(#"\b\#(verb) (?:the )?(?:length (?:of )?|(?:shortest |direct )?distance (?:from |between )?)?(?:the )?(?:line |side |straight line |diagonal )?(?-i:([A-Z])(?: to | and )?([A-Z]))(?![A-Za-z])"#) { (ask, name) = (.side(found[1], found[2]), found[1] + found[2]) }
            else { return nil }
            // Right angles told by lines that meet.
            while let found = words.take(#"(?<![A-Za-z])(?-i:([A-Z])([A-Z])) (?:is|are) (?:perpendicular|at right angles) to (?-i:([A-Z])([A-Z]))(?![A-Za-z])"#) {
                let (a, b) = ([found[1], found[2]], [found[3], found[4]])
                guard let right = GeometryValue(.integer(90)) else { return nil }
                // The corner they share, or the end of one that's on the other.
                if let v = a.first(where: { b.contains($0) }), let p = a.first(where: { $0 != v }), let q = b.first(where: { $0 != v }) { guard tell(angle(p, v, q), right) else { return nil } }
                else if let v = a.first(where: { isStraight($0, b[0], b[1]) }) ?? b.first(where: { isStraight($0, a[0], a[1]) }) {
                    let (whole, other) = a.contains(v) ? (b, a) : (a, b)
                    guard let p = other.first(where: { $0 != v }), tell(angle(p, v, whole[0]), right) else { return nil }
                } else { return nil }
            }
            while let found = words.take(#"(?<![A-Za-z])(?:side )?(?-i:([A-Z][A-Z])) (?:is |and )?(?:parallel to )(?-i:([A-Z][A-Z]))(?![A-Za-z])"#) { parallel.append((found[1], found[2])); guard parallel.count < 4 else { return nil } }
            // Angles: "angle ABC = angle ACD = 90°", "angle ABC is a right angle".
            words.change(#"\b(?:is|=) a right angle\b"#, to: "= 90°")
            let one = #"angle (?-i:([A-Z])([A-Z])([A-Z]))(?![A-Za-z])"#
            words.change(#"\bangles (?-i:([A-Z]{3})) and (?-i:([A-Z]{3})) are (?:both |each )?(?:right angles|90 ?°)"#, to: "angle $1 = 90° . angle $2 = 90° .")
            words.change(#"\bangle (?-i:([A-Z]{3})) (?:=|and) angle (?-i:([A-Z]{3})) ?(?:=|are both|are) ?(\d+(?:\.\d+)?) ?°"#, to: "angle $1 = $3° . angle $2 = $3° .")
            var many = 0
            while let found = words.take(#"\b"# + one + #" ?(?:=|is|of) ?\#(number)"#) {
                many += 1
                guard many < 8, let measure = GeometryWords.measure(found[4...7]), measure.isAngle, measure.value.size > 0, measure.value.size < 180, Set(found[1...3]).count == 3, found[1...3].allSatisfy(points.contains), !isStraight(found[1], found[2], found[3]), tell(angle(found[1], found[2], found[3]), measure.value) else { return nil }
            }
            while let found = words.take(#"\b"# + one + #" ?(?:=|is equal to) ?"# + one) {
                many += 1
                guard many < 8, found[1...6].allSatisfy(points.contains) else { return nil }
                join(angle(found[1], found[2], found[3]), angle(found[4], found[5], found[6]))
            }
            // Lengths.
            var sizes: [(String, GeometryWords.Measure)] = []
            let line = #"(?-i:([A-Z])([A-Z]))(?![A-Za-z])"#
            while let found = words.take(#"(?<![A-Za-z])(?:the length of |the distance |side )?"# + line + #"(?: ?= ?"# + line + #")? ?(?:=|is|of length|has length)(?: of)? ?\#(number)(?: long| in length)?"#) {
                guard sizes.count < 8, let measure = GeometryWords.measure(found[5...8]), !measure.isAngle, measure.unit?.power ?? 1 == 1, measure.value.size > 0, found[1] != found[2], [found[1], found[2]].allSatisfy(points.contains) else { return nil }
                sizes.append((side(found[1], found[2]), measure))
                if !found[3].isEmpty { guard [found[3], found[4]].allSatisfy(points.contains) else { return nil }; equal.append((found[1] + found[2], found[3] + found[4])) }
            }
            while let found = words.take(#"(?<![A-Za-z])"# + line + #" ?(?:=|is equal to|is the same length as) ?"# + line) { guard equal.count < 8, found[1...4].allSatisfy(points.contains) else { return nil }; equal.append((found[1] + found[2], found[3] + found[4])) }
            guard words.isUsedUp("triangles?|quadrilateral|two|three|right-angled|made (?:up )?(?:of|from)|joined|together|along|share|sharing|sides?|common|both|each|shape|figure|where|such|horizontal|level|ground|vertical|points?|stands?|on|straight|line|are|plane|same|field|towns|villages|ships|(?-i:[A-Z]{3,4})|(?-i:[A-Z]{2}) is a (?:diagonal|common side)|diagonal|(?-i:[A-Z]{2})") else { return nil }
            // (From angles alone, only another angle.)
            var known: [String: GeometryValue] = [:], unit: String?, change: Step?
            if sizes.isEmpty { guard case .angle = ask, many > 0 || regular != nil else { return nil } }
            else { guard let (all, one, step) = GeometryUnits.together(sizes.enumerated().map { ("\($0.offset)", $0.element.1) }, wanted: nil) else { return nil }; (known, unit, change) = (all, one, step) }
            for (a, b) in equal { let (a, b) = (a.map(String.init), b.map(String.init)); join(side(a[0], a[1]), side(b[0], b[1])) }
            // (Under their names now that equal sides are the same one.)
            for (key, fact) in facts where root(key) != key { facts[key] = nil; told = told.map { $0 == key ? root(key) : $0 }; if let other = facts[root(key)] { guard abs(other.value.size - fact.value.size) < 1e-9 else { return nil } } else { facts[root(key)] = fact } }
            for (at, size) in sizes.enumerated() { guard let value = known["\(at)"], tell(root(size.0), value) else { return nil } }
            if let regular {
                let many = regular.all.count, inside = GeometryExact((many - 2) * 180) / GeometryExact(many)
                guard let value = GeometryValue(inside.expr) else { return nil }
                for at in 0..<many {
                    let key = angle(regular.all[(at + many - 1) % many], regular.all[at], regular.all[(at + 1) % many])
                    guard facts[key] == nil else { return nil }
                    facts[key] = Fact(value: value, step: Step("Find an interior angle of the \(regular.name)", "The angles of a \(regular.name) add up to \(many - 2) × 180°, and all \(many) are equal.", [MathLine(.symbol("\(many - 2) × 180 ÷ \(many)"), value.written, suffix: "°")]))
                }
            }
            guard relate(isRing: isRing || regular != nil, isTrapezium: isTrapezium, parallel: parallel, isSquare: rightAngled.contains("ring")) else { return nil }
            // (Said to have a right angle: it has to be told which corner.)
            for triangle in rightAngled where triangle != "ring" {
                let all = triangle.map(String.init)
                var more = self
                _ = more.spread(areas: [])
                guard (0..<3).contains(where: { more.facts[more.angle(all[($0 + 1) % 3], all[$0], all[($0 + 2) % 3])]?.value.size == 90 }) else { return nil }
            }
            return answer(words, unit: unit, change: change) { figure in
                switch ask {
                case .side(let a, let b): return ([figure.side(a, b)], name, nil, nil)
                case .angle(let a, let b, let c): return ([figure.angle(a, b, c)], name, "°", nil)
                case .area(let all): return (all.count == 3 ? ["t" + all.sorted().joined()] : ["t" + [all[0], all[1], all[2]].sorted().joined(), "t" + [all[0], all[2], all[3]].sorted().joined()], name, nil, 2)
                case .perimeter(let all): return (all.indices.map { figure.side(all[$0], all[($0 + 1) % all.count]) }, name, nil, 1)
                }
            }
        }

        /// Whether four letters go round two triangles that share a side.
        func isAround(_ all: [String]) -> Bool { all.count == 4 && Set(all).count == 4 && Set(all).isSubset(of: Set(points)) && lines.isEmpty }

        // MARK: Working it out

        /// What lines, a four-sided shape, equal sides and parallel ones say about the angles and lengths.
        mutating func relate(isRing: Bool, isTrapezium: Bool, parallel: [(String, String)], isSquare: Bool) -> Bool {
            for line in lines {
                for i in line.indices { for j in line.indices where j > i { for k in line.indices where k > j {
                    wholes.append(Whole(parts: [side(line[i], line[j]), side(line[j], line[k])], whole: side(line[i], line[k]), why: "\(line[j]) is on the line \(line[i])\(line[k])."))
                    for point in points where !line.contains(point) && !isStraight(point, line[i], line[j]) {
                        wholes.append(Whole(parts: [angle(line[i], line[j], point), angle(point, line[j], line[k])], total: 180, why: "Angles on a straight line add up to 180°."))
                        wholes.append(Whole(parts: [angle(line[i], point, line[j]), angle(line[j], point, line[k])], whole: angle(line[i], point, line[k]), why: "The two angles at \(point) make the whole one."))
                    }
                } } }
            }
            if isRing {
                let all = ring, many = all.count
                for at in 0..<many {
                    // The other corners as they're seen from this one, in turn: angles side by side.
                    let v = all[at], others = (1..<many).map { all[(at + $0) % many] }
                    for i in others.indices { for j in others.indices where j > i { for k in others.indices where k > j {
                        wholes.append(Whole(parts: [angle(others[i], v, others[j]), angle(others[j], v, others[k])], whole: angle(others[i], v, others[k]), why: "The two angles at \(v) make the whole one."))
                    } } }
                }
                if many == 4 { wholes.append(Whole(parts: (0..<4).map { angle(all[($0 + 3) % 4], all[$0], all[($0 + 1) % 4]) }, total: 360, why: "The angles in a quadrilateral add up to 360°.")) }
                if isSquare { for at in 0..<4 { guard let right = GeometryValue(.integer(90)), tell(angle(all[(at + 3) % 4], all[at], all[(at + 1) % 4]), right, isTold: false) else { return false } } }
                for (one, two) in parallel {
                    // Two opposite sides of the shape: angles across from each other on a diagonal are equal, and the two at each end make 180°.
                    guard let at = (0..<4).first(where: { Set([all[$0], all[($0 + 1) % 4]]) == Set(one.map(String.init)) }) else { return false }
                    let (a, b, c, d) = (all[at], all[(at + 1) % 4], all[(at + 2) % 4], all[(at + 3) % 4])
                    guard Set(two.map(String.init)) == [c, d] else { return false }
                    wholes.append(Whole(parts: [angle(b, a, c)], whole: angle(d, c, a), why: "\(a)\(b) and \(d)\(c) are parallel, so alternate angles are equal."))
                    wholes.append(Whole(parts: [angle(a, b, d)], whole: angle(c, d, b), why: "\(a)\(b) and \(d)\(c) are parallel, so alternate angles are equal."))
                    // (The sloping sides the same length: an isosceles trapezium.)
                    if isTrapezium, parallel.count == 1, side(a, d) == side(b, c), side(a, b) != side(c, d) {
                        wholes.append(Whole(parts: [angle(d, a, b)], whole: angle(a, b, c), why: "\(a)\(d) and \(b)\(c) are equal, so the trapezium is symmetrical and these angles are equal."))
                        wholes.append(Whole(parts: [angle(a, d, c)], whole: angle(d, c, b), why: "\(a)\(d) and \(b)\(c) are equal, so the trapezium is symmetrical and these angles are equal."))
                    }
                    wholes.append(Whole(parts: [angle(d, a, b), angle(a, d, c)], total: 180, why: "\(a)\(b) and \(d)\(c) are parallel, so co-interior angles add up to 180°."))
                    wholes.append(Whole(parts: [angle(a, b, c), angle(b, c, d)], total: 180, why: "\(a)\(b) and \(d)\(c) are parallel, so co-interior angles add up to 180°."))
                }
            }
            for (one, two) in parallel where !(isRing && Set((one + two).map(String.init)) == Set(ring)) {
                // "PQ is parallel to BC", with P on AB and Q on AC, or two lines that cross: the triangles are similar.
                let (a, b) = (one.map(String.init), two.map(String.init))
                var isRead = false
                for ends in [[b[0], b[1]], [b[1], b[0]]] {
                    guard let from = points.first(where: { !(a + b).contains($0) && isStraight($0, a[0], ends[0]) && isStraight($0, a[1], ends[1]) }) else { continue }
                    let why = "\(one) and \(two) are parallel, so triangles \(from)\(one) and \(from)\(ends.joined()) are similar."
                    scales.append(Scale(pairs: [(side(from, a[0]), side(from, ends[0])), (side(from, a[1]), side(from, ends[1])), (side(a[0], a[1]), side(b[0], b[1]))], why: why))
                    for at in 0..<2 { wholes.append(Whole(parts: [angle(from, a[at], a[1 - at])], whole: angle(from, ends[at], ends[1 - at]), why: "\(one) and \(two) are parallel, so these angles are equal.")) }
                    isRead = true
                }
                guard isRead else { return false }
            }
            // A line from the corner between two equal sides to the middle of the third meets it at right angles.
            for line in lines where line.count == 3 && side(line[0], line[1]) == side(line[1], line[2]) {
                for point in points where !line.contains(point) && side(point, line[0]) == side(point, line[2]) { guard let right = GeometryValue(.integer(90)), tell(angle(point, line[1], line[0]), right, isTold: false) else { return false } }
            }
            // Equal sides from a corner: the other two angles are equal.
            for three in triples where side(three[0], three[1]) == side(three[0], three[2]) || side(three[1], three[0]) == side(three[1], three[2]) || side(three[2], three[0]) == side(three[2], three[1]) {
                for at in 0..<3 {
                    let (v, p, q) = (three[at], three[(at + 1) % 3], three[(at + 2) % 3])
                    guard side(v, p) == side(v, q) else { continue }
                    wholes.append(Whole(parts: [angle(v, p, q)], whole: angle(v, q, p), why: "\(v)\(p) and \(v)\(q) are equal, so the angles opposite them are too."))
                }
            }
            return true
        }

        var triples: [[String]] {
            var all: [[String]] = []
            for i in points.indices { for j in points.indices where j > i { for k in points.indices where k > j && !isStraight(points[i], points[j], points[k]) { all.append([points[i], points[j], points[k]]) } } }
            return all
        }

        mutating func triangle(_ three: [String]) -> (GeometryTriangle, [String]) {
            var made = GeometryTriangle(corners: three)
            var keys: [String] = []
            for at in 0..<3 { keys.append(side(three[(at + 1) % 3], three[(at + 2) % 3])) }
            for at in 0..<3 { keys.append(angle(three[(at + 1) % 3], three[at], three[(at + 2) % 3])); made.labels[at + 3] = "angle \(three[(at + 1) % 3])\(three[at])\(three[(at + 2) % 3])" }
            keys.append("t" + three.sorted().joined())
            for (at, key) in keys.enumerated() { made.known[at] = facts[key]?.value }
            made.right = (0..<3).first { made.known[$0 + 3]?.size == 90 }
            if made.right == nil { made.apex = (0..<3).first { keys[($0 + 1) % 3] == keys[($0 + 2) % 3] } }
            return (made, keys)
        }

        mutating func spread(areas: Set<String>) -> Bool {
            var found: [(String, Fact)] = []
            func has(_ key: String) -> Bool { facts[key] != nil || found.contains { $0.0 == key && $0.1.value.isNeat } }
            func shown(_ value: GeometryValue) -> Expr { value.isNeat ? value.written : .symbol(GeometryValue.short(value.size)) }
            for rule in wholes {
                let every = rule.parts + (rule.whole.map { [$0] } ?? [])
                let missing = every.filter { facts[$0] == nil }
                guard let key = missing.first, missing.allSatisfy({ $0 == key }), !has(key), rule.whole != key || !rule.parts.contains(key) else { continue }
                let isWhole = key == rule.whole, others = rule.parts.filter { $0 != key }, values = others.compactMap { facts[$0]?.value }
                guard values.count == others.count else { continue }
                let made: Expr, sum: String
                if isWhole { (made, sum) = (.add(values.map(\.exact)), values.map(\.inSum).joined(separator: " + ")) }
                else {
                    guard let whole = rule.whole.map({ facts[$0]?.value }) ?? GeometryValue(.integer(rule.total)) else { continue }
                    (made, sum) = (.add([whole.exact] + values.map { .minusOne * $0.exact }), ([whole.inSum] + values.map(\.inSum)).joined(separator: " − "))
                }
                // (Cut in half by its middle: two parts the same.)
                guard var value = GeometryValue(Simplify.run(missing.count > 1 ? made / .integer(missing.count) : made)), value.size > 1e-9 else { continue }
                if !value.isNeat { guard let plain = GeometryValue(decimal: value.size) else { continue }; value = plain }
                let isAngle = key.hasPrefix("a"), label = names[key] ?? ""
                if isAngle, value.size >= 180 { continue }
                let line = MathLine(parts: [.symbol(label), .symbol(missing.count > 1 ? (others.isEmpty ? "\(sum) ÷ \(missing.count)" : "(\(sum)) ÷ \(missing.count)") : sum), shown(value)], suffix: isAngle ? "°" : nil)
                found.append((key, Fact(value: value, step: Step(isAngle ? "Find \(label)" : "Find \(label)", rule.why, [line]), needs: every.filter { $0 != key })))
            }
            for share in shares {
                // One from the other, or both from the line they make.
                for (key, other, top, bottom) in [(share.a, share.b, share.one, share.two), (share.b, share.a, share.two, share.one)] where facts[key] == nil && !has(key) {
                    let line = wholes.first { $0.whole != nil && Set($0.parts) == Set([key, other]) && $0.parts.count == 2 && $0.whole?.hasPrefix("s") == true }?.whole
                    let from: (key: String, value: GeometryValue, under: Expr, text: String)
                    if let known = facts[other]?.value { from = (other, known, bottom.exact, bottom.inSum) }
                    else if let line, let known = facts[line]?.value, let sum = GeometryValue(Simplify.run(top.exact + bottom.exact)) { from = (line, known, sum.exact, sum.inSum) }
                    else { continue }
                    guard var value = GeometryValue(Simplify.run(from.value.exact * top.exact / from.under)) else { continue }
                    if !value.isNeat { guard let plain = GeometryValue(decimal: value.size) else { continue }; value = plain }
                    let label = names[key] ?? ""
                    found.append((key, Fact(value: value, step: Step("Find \(label)", "\(share.why).", [MathLine(parts: [.symbol(label), .symbol("\(from.value.inSum) × \(top.inSum) ÷ \(from.text)"), shown(value)])]), needs: [from.key])))
                }
            }
            for rule in scales {
                guard let whole = rule.pairs.first(where: { facts[$0.0] != nil && facts[$0.1] != nil && $0.0 != $0.1 }), let a = facts[whole.0]?.value, let b = facts[whole.1]?.value else { continue }
                for pair in rule.pairs where (facts[pair.0] == nil) != (facts[pair.1] == nil) {
                    let isSmall = facts[pair.0] == nil, key = isSmall ? pair.0 : pair.1, other = isSmall ? pair.1 : pair.0
                    guard !has(key), let known = facts[other]?.value, let made = GeometryValue(Simplify.run(isSmall ? known.exact * a.exact / b.exact : known.exact * b.exact / a.exact)) else { continue }
                    var value = made
                    if !value.isNeat { guard let plain = GeometryValue(decimal: value.size) else { continue }; value = plain }
                    let label = names[key] ?? "", sum = isSmall ? "\(known.inSum) × \(a.inSum) ÷ \(b.inSum)" : "\(known.inSum) × \(b.inSum) ÷ \(a.inSum)"
                    found.append((key, Fact(value: value, step: Step("Find \(label)", rule.why + " Their sides are all in the same ratio.", [MathLine(parts: [.symbol(label), .symbol(sum), shown(value)])]), needs: [whole.0, whole.1, other])))
                }
            }
            for three in triples {
                let (made, keys) = triangle(three)
                for at in 0...6 where facts[keys[at]] == nil && !has(keys[at]) && (at < 6 || areas.contains(keys[at])) {
                    var trial = made
                    guard let next = trial.next(at) else { continue }
                    var needs = next.needs.map { keys[$0] }
                    if let right = made.right, next.step.title != "Angles in a triangle", next.step.title != "Perimeter" { needs.append(keys[right + 3]) }
                    let old = next.step
                    let title = old.title.hasPrefix("Area") ? "Area of triangle \(three.joined())" : (old.title.hasPrefix("Angles") ? "Angles in triangle \(three.joined())" : "\(old.title) in triangle \(three.joined())")
                    found.append((keys[at], Fact(value: next.value, step: Step(title, old.explanation, old.lines).hinted(old.hint?.title.map { old.title.hasPrefix("Area") ? "Find the area of triangle \(three.joined())" : (old.title.hasPrefix("Angles") ? "Use the angles in triangle \(three.joined())" : "\($0) in triangle \(three.joined())") }, old.hint?.how), needs: needs)))
                }
            }
            // (Of two ways to the same one, the exact.)
            for (key, fact) in found where facts[key].map({ !$0.value.isNeat && fact.value.isNeat }) ?? true { facts[key] = fact }
            return !found.isEmpty
        }

        mutating func answer(_ words: GeometryWords, unit: String?, change: Step?, _ asked: (inout Figure) -> (keys: [String], name: String, suffix: String?, power: Int?)) -> Problem? {
            let want = asked(&self), areas = Set(want.keys.filter { $0.hasPrefix("t") })
            // (Told already: nothing to work out.)
            guard want.keys.count > 1 || facts[want.keys[0]] == nil else { return nil }
            var rounds = 0
            while !want.keys.allSatisfy({ facts[$0] != nil }) { rounds += 1; guard rounds <= 7, spread(areas: areas) else { return nil } }
            for three in triples { guard triangle(three).0.isPossible else { return nil } }
            // Only what it came from, in order; everything told has to be among it.
            var used: [String] = []
            func collect(_ key: String) { guard !used.contains(key) else { return }; facts[key]?.needs.forEach(collect); used.append(key) }
            want.keys.forEach(collect)
            // Something told that isn't needed is still true of the figure: worked on from there, everything has to agree.
            if !told.allSatisfy(used.contains) {
                // (In one triangle there's nothing it could be for: something has been misread.)
                guard points.count > 3 else { return nil }
                var more = self
                for _ in 0..<2 where more.spread(areas: []) {}
                for three in more.triples { guard more.triangle(three).0.isPossible else { return nil } }
                for rule in more.wholes {
                    let parts = rule.parts.compactMap { more.facts[$0]?.value.size }
                    guard parts.count == rule.parts.count, let whole = rule.whole.map({ more.facts[$0]?.value.size }) ?? Double(rule.total) else { continue }
                    guard abs(parts.reduce(0, +) - whole) < 0.006 * whole else { return nil }
                }
            }
            var steps = (change.map { [$0] } ?? []) + used.compactMap { facts[$0]?.step }
            let values = want.keys.compactMap { facts[$0]?.value }
            guard var value = values.first else { return nil }
            let power = want.power ?? 1, own = unit.flatMap { GeometryUnit($0, power: power) }
            if values.count > 1 {
                guard let sum = GeometryValue(Simplify.run(.add(values.map(\.exact)))) else { return nil }
                value = sum
                steps.append(Step("Add them", "", [MathLine(parts: [.symbol(values.map { $0.isNeat ? $0.inSum : GeometryValue.short($0.size) }.joined(separator: " + ")), sum.isNeat ? sum.written : .symbol(GeometryValue.short(sum.size))], suffix: own?.text)]))
            }
            if want.suffix != nil { guard words.form.unit == nil else { return nil }; return words.problem(want.name, value, unit: nil, suffix: "°", steps: steps) }
            guard let wanted = words.form.unit else { return words.problem(want.name, value, unit: own, steps: steps) }
            guard let own, let new = GeometryUnits.changed(value, from: own, to: wanted) else { return nil }
            return words.problem(want.name, new.value, unit: wanted, steps: steps + (new.step.map { [$0] } ?? []))
        }
    }
}
