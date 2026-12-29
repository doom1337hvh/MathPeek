import Foundation

/// The angles of polygons: a regular polygon's number of sides, interior angle, exterior angle and angle sum, any
/// one from any other; and an angle left over, or a letter, from a list of angles whose sum is known.
enum GeometryPolygons {
    static func problem(_ given: GeometryWords) -> Problem? {
        guard given.has(#"\bangles?\b|\bsides?\b|\bperimeter\b"#), given.has("\\b(?:polygon|\(sided)|\(names.map(\.0).joined(separator: "|"))|straight line|(?:around|round|at) a point|vertically opposite|alternate|corresponding|co-?interior|allied|parallelogram|rhombus|cyclic|circumference)\\b") else { return nil }
        let kinds: [(GeometryWords) -> Problem?] = [lettered, cornered, inCircle, regular, around, facing, list]
        for kind in kinds { if let problem = kind(given) { return problem } }
        return nil
    }

    private static let names: [(String, Int)] = [("triangle", 3), ("quadrilateral", 4), ("pentagon", 5), ("hexagon", 6), ("heptagon", 7), ("octagon", 8), ("nonagon", 9), ("decagon", 10), ("dodecagon", 12)]
    private static let counts = ["three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20]
    private static let count = #"(\d+|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty)"#
    private static let sided = #"(?:\d+|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty)[- ]?sided"#
    private static let degrees = #"(\d+(?:\.\d+)?) ?°"#
    private static let verb = GeometryWords.verb

    private static func number(_ text: String) -> Int? { Int(text) ?? counts[text.lowercased()] }

    private static func shown(_ value: GeometryExact) -> Expr { GeometryValue(value.expr)?.written ?? value.expr }
    private static func text(_ value: GeometryExact) -> String { Format.text(shown(value)) }

    /// The number of sides, where the words give it: "a regular octagon", "a polygon with 9 sides", "a 15-sided polygon".
    private static func sides(_ words: inout GeometryWords) -> Int?? {
        var found: [Int] = []
        for (name, n) in names { if !words.takeAll("\\b(?:a |the |this |an )?(?:regular |irregular )?\(name)\\b").isEmpty { found.append(n) } }
        while let match = words.take(#"\b(?:a |the |this |an )?(?:regular )?\#(count)[- ]?sided (?:regular )?(?:polygon|shape)\b"#) { guard let n = number(match[1]) else { return .none }; found.append(n) }
        while let match = words.take(#"\b(?:(?:with|has|have|having) )?(?:exactly )?\#(count) (?:equal )?sides\b"#) { guard let n = number(match[1]) else { return .none }; found.append(n) }
        guard Set(found).count <= 1, found.first.map({ $0 >= 3 }) ?? true else { return .none }
        return .some(found.first)
    }

    // MARK: Regular polygons, and angle sums

    private enum Item: String { case sides = "number of sides", interior = "interior angle", exterior = "exterior angle", sum = "sum of the interior angles", outside = "sum of the exterior angles" }

    private static func regular(_ start: GeometryWords) -> Problem? {
        var words = start
        guard !words.has(#"\btimes\b|\bratio\b|\bmore than\b|\bless than\b|\bgreater\b|\bdifference\b"#) else { return nil }
        let isRegular = words.has(#"\bregular\b"#), ofIt = #"(?: (?:of|in|for) (?:any |a |an |the |this )?(?:regular |irregular )?(?=\#(names.map(\.0).joined(separator: "|"))|polygon|\#(sided)|shape))?"#
        let one = #"(?:each |every |one |an |a |the |its |of |all )*"#
        var asked: [Item] = []
        // What's asked for.
        if words.take(#"\bhow many sides (?:does|has|will|would) (?:the |this |it|a )?(?:regular )?(?:polygon|shape)?(?: ?(?:have|got))?"#) != nil || words.take(#"\b\#(verb) (?:the )?(?:value of n|number of (?:its )?sides)(?: (?:of|that|in|on) (?:the |this )?(?:regular )?(?:polygon|shape|it)(?: has)?|(?: it) has)?"#) != nil { asked.append(.sides) }
        if let found = words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the )?(?:sum|total) of (?:all )?(?:the |its )?(interior |exterior )?angles\#(ofIt)"#) { asked.append(found[1].lowercased().hasPrefix("ext") ? .outside : .sum) }
        while let found = words.take(#"\b(?:\#(verb)|and) (?:the )?(?:size of )?\#(one)(interior|exterior) angles?\#(ofIt)(?! (?:is|are)\b| ?=)"#) {
            asked.append(found[1].lowercased() == "interior" ? .interior : .exterior)
        }
        guard asked.count == 1, let target = asked.first else { return nil }
        // What's given.
        var given: [(Item, GeometryExact)] = []
        if let found = words.take(#"\b(?:the )?(?:sum|total) of (?:all )?(?:the |its )?(interior |exterior )?angles\#(ofIt)(?: ?polygon| ?shape)?(?: is| =| of|:)* ?\#(degrees)"#) ?? words.take(#"\b(?:its |the )?(interior )?angles\#(ofIt)(?: ?polygon| ?shape)?(?: which| that)? (?:add up|sum|total|add) (?:up )?(?:to )?\#(degrees)"#) {
            guard !found[1].lowercased().hasPrefix("ext"), let size = GeometryExact.parse(found[2]) else { return nil }
            given.append((.sum, size))
        }
        while let found = words.take(#"\b\#(one)(?:size of )?\#(one)(interior|exterior) angles?\#(ofIt)(?: ?polygon| ?shape)?(?: which| that)?(?: is| are| =| of| measures?| equal to|:)* ?\#(degrees)"#) {
            guard isRegular || found[0].range(of: #"\b(?:each|every|all)\b"#, options: [.regularExpression, .caseInsensitive]) != nil, let size = GeometryExact.parse(found[2]) else { return nil }
            given.append((found[1].lowercased() == "interior" ? .interior : .exterior, size))
        }
        guard let n = sides(&words) else { return nil }
        if let n { given.append((.sides, GeometryExact(n))) }
        _ = words.takeAll(#"\b(?:the |a |this |any )?(?:regular |irregular )?polygon\b"#)
        guard given.count == 1, let (item, size) = given.first, item != target, words.isUsedUp("regular|if|when|each|has|size|all|equal|does|polygon|shape|interior|exterior") else { return nil }
        guard isRegular || ![.interior, .exterior].contains(target) || [.interior, .exterior].contains(item) else { return nil }
        // By way of the number of sides.
        var steps: [Step] = []
        let whole = GeometryExact(360), half = GeometryExact(180)
        func line(_ name: String, _ sum: String, _ value: Expr, _ suffix: String? = "°") -> MathLine { MathLine(parts: name.isEmpty ? [.symbol(sum), value] : [.symbol(name), .symbol(sum), value], suffix: suffix) }
        func answer(_ value: GeometryExact, _ suffix: String?) -> Problem? {
            guard value.double > 0, let value = GeometryValue(value.expr) else { return nil }
            return words.problem(target.rawValue, value, unit: nil, suffix: suffix, steps: steps)
        }
        if target == .outside { return Geometry.told(target.rawValue, [MathLine(.integer(360), suffix: "°")], [Step("Exterior angles always add up to 360°", "Whatever the polygon: walking all the way round it is one full turn.")]) }
        var exterior: GeometryExact?, interior: GeometryExact?, sides: GeometryExact?
        switch item {
        case .sides: sides = size
        case .exterior: exterior = size
        case .interior:
            interior = size
            exterior = half - size
            steps.append(Step("Find the exterior angle", "An interior angle and the exterior angle beside it make a straight line: 180°.", [line("exterior angle", "180 − \(text(size))", shown(half - size))]))
        case .sum:
            let n = size / half + GeometryExact(2)
            guard n.isInteger, n.numerator >= 3 else { return nil }
            sides = n
            steps.append(Step("Find the number of sides", "The interior angles add up to (n − 2) × 180°. So divide by 180, then add 2.", [line("n", "\(text(size)) ÷ 180 + 2", shown(n), nil)]))
        default: return nil
        }
        // An angle of a regular polygon goes into 360° a whole number of times, three or more.
        if let exterior {
            guard exterior.double > 0, (whole / exterior).isInteger, (whole / exterior).numerator >= 3 else { return nil }
        }
        if target == .exterior, let exterior { return answer(exterior, "°") }
        if target == .interior, let exterior, interior == nil {
            steps.append(Step("Take it from 180°", "An interior angle and the exterior angle beside it make a straight line: 180°.", [line("interior angle", "180 − \(text(exterior))", shown(half - exterior))]))
            return answer(half - exterior, "°")
        }
        if sides == nil, let exterior {
            let n = whole / exterior
            sides = n
            steps.append(Step("Find the number of sides", "The exterior angles add up to 360°, and they're all equal.", [line("n", "360 ÷ \(text(exterior))", shown(n), nil)]))
        }
        guard let n = sides else { return nil }
        switch target {
        case .sides: return answer(n, "sides")
        case .sum:
            let sum = (n - GeometryExact(2)) * half
            steps.append(Step("Find the angle sum", "It splits into n − 2 triangles from one corner, and each triangle's angles add up to 180°.", [line("sum", "(\(text(n)) − 2) × 180", shown(sum))]))
            return answer(sum, "°")
        case .exterior:
            steps.append(Step("Share out 360°", "The exterior angles add up to 360°, and in a regular polygon they're all equal.", [line("exterior angle", "360 ÷ \(text(n))", shown(whole / n))]))
            return answer(whole / n, "°")
        case .interior:
            let outside = whole / n
            steps.append(Step("Find the exterior angle", "The exterior angles add up to 360°, and in a regular polygon they're all equal.", [line("exterior angle", "360 ÷ \(text(n))", shown(outside))]))
            steps.append(Step("Take it from 180°", "An interior angle and the exterior angle beside it make a straight line: 180°.", [line("interior angle", "180 − \(text(outside))", shown(half - outside))]))
            return answer(half - outside, "°")
        case .outside: return nil
        }
    }

    /// "One angle of a triangle is 40°. The other two angles are equal. Work out the size of one of them."
    private static func equal(_ start: GeometryWords) -> Problem? {
        var words = start
        let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6], number = "one|two|three|four|five|six"
        // "Two angles of a triangle are equal. The third angle is 40°."
        words.change(#"\b(two|three|four|five) (?:of the )?(?:interior )?angles (?:of|in) (an? |the )(\#(names.map(\.0).joined(separator: "|"))) are (?:equal|the same(?: size)?)"#, to: "$2$3. the other $1 angles are equal")
        guard words.has(#"\bangles are (?:all |both )?(?:equal|the same)\b"#), let n = sides(&words) ?? nil, let same = words.take(#"\b(?:the |its )?(?:other|remaining) (\#(number)) (?:interior )?angles are (?:all |both )?(?:equal(?: in size)?|the same(?: size)?)(?: as each other)?"#), let many = counts[same[1].lowercased()] else { return nil }
        guard words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:each|one)(?: of (?:them|these(?: (?:equal )?angles)?|the (?:other |remaining |equal |two |three )*angles))?"#) != nil else { return nil }
        var given: [GeometryExact] = []
        while let found = words.take(#"(\d+(?:\.\d+)?) ?°"#) { guard let size = GeometryExact.parse(found[1]) else { return nil }; given.append(size) }
        guard !given.isEmpty, given.count + many == n, words.isUsedUp("\(number)|third|fourth|fifth|last|other|remaining|angles|angle|triangle|quadrilateral|pentagon|hexagon|polygon|interior|size|sizes|(?:\(names.map(\.0).joined(separator: "|")))") else { return nil }
        let total = GeometryExact((n - 2) * 180), left = given.reduce(total) { $0 - $1 }, value = left / GeometryExact(many)
        guard left.double > 0, value.double < 180 || n > 3, let answer = GeometryValue(value.expr) else { return nil }
        return words.problem("each of the equal angles", answer, unit: nil, suffix: "°", steps: [
            Step("Take away what's given", n == 3 ? "The angles in a triangle add up to 180°." : "The angles add up to \(n - 2) × 180° = \(text(total))°.", [MathLine(.symbol("\(text(total)) − " + given.map { text($0) }.joined(separator: " − ")), shown(left), suffix: "°")]),
            Step("Share it out", "The other \(same[1].lowercased()) are equal.", [MathLine(.symbol("\(text(left)) ÷ \(many)"), shown(value), suffix: "°")])])
    }

    /// "ABC is a triangle. Angle ABC = 2x, angle BCA = 3x and angle CAB = x + 30. Work out x": every corner's angle told, so it's
    /// the list of them that matters, not their letters.
    private static func lettered(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\d*(?-i:[a-z])\b.*\b(?:work out|find|calculate)|\b(?:work out|find|calculate)\b"#), start.has(#"\b(?:triangle|quadrilateral)\b"#), !start.has(#"\b(?:parallelogram|rhombus|cyclic|kite|trapezium|parallel|right[- ]angled?|isosceles|cm|mm|m)\b"#) else { return nil }
        var words = start
        let item = #"(?:\( ?)?(?:\d+(?:\.\d+)?|\d*(?-i:[a-z]))(?: ?[-+] ?(?:\d+(?:\.\d+)?|\d*(?-i:[a-z])))*(?: ?\))? ?°?"#
        guard let shape = words.take(#"(?<![A-Za-z])(?-i:([A-Z]{3,4})) is an? (triangle|quadrilateral)\b"#) ?? words.take(#"\b(?:in |the |an? )*(triangle|quadrilateral),? (?-i:([A-Z]{3,4}))(?![A-Za-z])"#).map({ [$0[0], $0[2], $0[1]] }) else { return nil }
        let round = shape[1].map(String.init), many = shape[2].lowercased() == "triangle" ? 3 : 4
        guard round.count == many, Set(round).count == many else { return nil }
        var terms: [String: String] = [:]
        while let found = words.take(#"\bangle (?-i:([A-Z])?([A-Z])([A-Z])?)(?![A-Za-z]) ?(?:=|is) ?(\#(item))(?![a-z\d])"#) {
            guard let at = round.firstIndex(of: found[2]), found[1].isEmpty == found[3].isEmpty, found[1].isEmpty || Set([found[1], found[3]]) == Set([round[(at + 1) % many], round[(at + many - 1) % many]]), terms[found[2]] == nil else { return nil }
            terms[found[2]] = found[4]
        }
        let all = round.compactMap { terms[$0] }
        guard all.count == many, all.contains(where: { $0.contains(where: \.isLetter) }) else { return nil }
        // (The rest of the question as it was: what's asked for, and anything else that has to be used.)
        words.change(#"^[ |.,]*(?:(?:and|with)[ |.,]*)*"#, to: "")
        words.change(#"(?:[|.,] ?|\band ?)+(?=\b(?:\#(verb)))"#, to: "")
        return list(words.adding(". the angles of a \(shape[2].lowercased()) are \(all.dropLast().joined(separator: ", ")) and \(all.last ?? "")."))
    }

    /// "ABCD is a parallelogram. Angle ABC = 110°. Work out angle BCD": opposite angles are equal, and ones next to each other
    /// make 180°.
    private static func cornered(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\b(?:parallelogram|rhombus)\b"#), start.has(#"\bangle\b"#) else { return nil }
        var words = start
        guard let named = words.take(#"(?<![A-Za-z])(?-i:([A-Z]{4})) is an? (parallelogram|rhombus)\b"#) ?? words.take(#"\b(?:an? |the |here is an? )?(parallelogram|rhombus),? (?-i:([A-Z]{4}))(?![A-Za-z])"#).map({ [$0[0], $0[2], $0[1]] }) else { return nil }
        let round = Array(named[1]).map(String.init)
        guard Set(round).count == 4 else { return nil }
        /// The corner an angle is at, if it's one of the whole shape's angles.
        func corner(_ name: String) -> Int? {
            let all = Array(name).map(String.init)
            guard all.count != 1 else { return round.firstIndex(of: all[0]) }
            guard all.count == 3, Set(all).count == 3, let at = round.firstIndex(of: all[1]), Set([all[0], all[2]]) == Set([round[(at + 1) % 4], round[(at + 3) % 4]]) else { return nil }
            return at
        }
        let letters = #"(?-i:([A-Z]{3}|[A-Z]))(?![A-Za-z])"#
        guard let ask = words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the )?angle \#(letters)"#), let to = corner(ask[1]),
              let told = words.take(#"\bangle \#(letters) ?(?:=|is) ?(\d+(?:\.\d+)?) ?°"#), let from = corner(told[1]), let size = GeometryExact.parse(told[2]), size.double > 0, size.double < 180, from != to,
              words.isUsedUp("angle|(?-i:[A-Z]{4})") else { return nil }
        let isOpposite = (to - from + 4) % 4 == 2
        guard let value = GeometryValue((isOpposite ? size : GeometryExact(180) - size).expr) else { return nil }
        return words.problem("angle \(ask[1])", value, unit: nil, suffix: "°", steps: [isOpposite ? Step("Use the opposite angles", "Opposite angles of a \(named[2].lowercased()) are equal.", [MathLine(.symbol("angle \(ask[1])"), value.written, suffix: "°")])
            : Step("Use the parallel sides", "Angles next to each other in a \(named[2].lowercased()) add up to 180°, as co-interior angles.", [MathLine(.symbol("180 − \(text(size))"), value.written, suffix: "°")])])
    }

    /// "The angle at the centre of a circle is 84°. Work out the angle at the circumference standing on the same arc", "ABCD is a
    /// cyclic quadrilateral. Angle ABC = 102°. Work out angle ADC."
    private static func inCircle(_ start: GeometryWords) -> Problem? {
        var words = start
        let arc = #"(?:,? ?(?:that is |which is |is )?(?:standing on|subtended by|subtended from|on|from|made by) (?:the |an? )?(?:same )?(?:arc|chord))?"#
        if words.has(#"\bcentre\b"#), words.has(#"\bcircumference\b"#), words.has(#"\bsame (?:arc|chord)\b"#) {
            let centre = #"angle (?:subtended )?(?:at|by an arc at|by a chord at) the centre(?: of (?:a |the )?circle)?"#, edge = #"angle (?:subtended )?at the circumference(?: of (?:a |the )?circle)?"#
            for (from, to, isDown) in [(centre, edge, true), (edge, centre, false)] {
                var trial = words
                guard trial.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the )?"# + to + arc) != nil, let told = trial.take(#"\b(?:the |an )?"# + from + arc + #"(?: is| =| of)* ?(\d+(?:\.\d+)?) ?°"#), let size = GeometryExact.parse(told[1]), size.double > 0, size.double < (isDown ? 360 : 180), trial.isUsedUp("circle|arc|chord|same"),
                      let value = GeometryValue((isDown ? size / GeometryExact(2) : size * GeometryExact(2)).expr) else { continue }
                return trial.problem(isDown ? "angle at the circumference" : "angle at the centre", value, unit: nil, suffix: "°", steps: [Step(isDown ? "Halve the angle at the centre" : "Double the angle at the circumference", "The angle at the centre is twice the angle at the circumference on the same arc.", [MathLine(.symbol(isDown ? "\(text(size)) ÷ 2" : "2 × \(text(size))"), value.written, suffix: "°")])])
            }
            return nil
        }
        guard words.has(#"\bcyclic\b"#), let named = words.take(#"(?<![A-Za-z])(?-i:([A-Z]{4})) is a cyclic quadrilateral"#) ?? words.take(#"\b(?:in )?(?:the |a )?cyclic quadrilateral,? (?-i:([A-Z]{4}))(?![A-Za-z])"#) else { return nil }
        let round = Array(named[1]).map(String.init), letters = #"(?-i:([A-Z])([A-Z])([A-Z]))(?![A-Za-z])"#
        func corner(_ all: [String]) -> Int? {
            guard let at = round.firstIndex(of: all[1]), Set([all[0], all[2]]) == Set([round[(at + 1) % 4], round[(at + 3) % 4]]) else { return nil }
            return at
        }
        guard Set(round).count == 4 else { return nil }
        // (An angle told that isn't the opposite one doesn't help: with two told, the one across from it is used.)
        guard let ask = words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the )?angle \#(letters)"#), let to = corner(Array(ask[1...3])) else { return nil }
        var facts: [[String]] = []
        while let told = words.take(#"\bangle \#(letters) ?(?:=|is) ?(\d+(?:\.\d+)?) ?°"#), facts.count < 4 { facts.append(told) }
        guard let told = facts.first(where: { corner(Array($0[1...3])).map { abs($0 - to) == 2 } ?? false }), facts.count <= 2, facts.allSatisfy({ corner(Array($0[1...3])) != nil && corner(Array($0[1...3])) != to }),
              let size = GeometryExact.parse(told[4]), size.double > 0, size.double < 180, words.isUsedUp("angle"), let value = GeometryValue((GeometryExact(180) - size).expr) else { return nil }
        return words.problem("angle " + ask[1...3].joined(), value, unit: nil, suffix: "°", steps: [Step("Use the opposite angles", "Opposite angles of a cyclic quadrilateral add up to 180°.", [MathLine(.symbol("180 − \(text(size))"), value.written, suffix: "°")])])
    }

    /// "Vertically opposite angles are 3x + 10 and 5x − 30. Find x": two that are equal, or two that make 180°.
    private static func facing(_ start: GeometryWords) -> Problem? {
        var words = start
        let term = #"(?:\( ?)?((?:\d+(?:\.\d+)?|\d*[a-z])(?: ?[-+] ?(?:\d+(?:\.\d+)?|\d*[a-z]))*)(?: ?\))? ?°?"#
        guard let ask = words.take(#"\b\#(verb) (?:the )?(?:value of |size of )?(?:the )?(?:angle )?((?-i:[a-z]))(?![A-Za-z'])"#) else { return nil }
        let kinds = "vertically opposite|alternate|corresponding|co-?interior|allied"
        var kind = "", terms: [String] = []
        if let found = words.take(#"\b(?:two |a pair of |the )*(\#(kinds)) angles?(?: (?:are|have sizes?|measure|is|of)| =|:)* ?\#(term) and \#(term)(?![a-z\d])"#) { (kind, terms) = (found[1].lowercased(), [found[2], found[3]]) }
        else if let found = words.take(#"\b(?:the )?(?:angles )?\#(term) and \#(term) are (?:a pair of )?(\#(kinds))(?: angles)?"#) { (kind, terms) = (found[3].lowercased(), [found[1], found[2]]) }
        // "Angle AOB = 3x and angle BOC = 2x + 20. AOC is a straight line."
        else if let line = words.take(#"(?<![A-Za-z])(?-i:([A-Z])([A-Z])([A-Z])) is a straight line"#), let one = words.take(#"\bangle (?-i:([A-Z])([A-Z])([A-Z])) ?(?:=|is) ?\#(term)(?![a-z\d])"#), let two = words.take(#"\bangle (?-i:([A-Z])([A-Z])([A-Z])) ?(?:=|is) ?\#(term)(?![a-z\d])"#),
                one[2] == line[2], two[2] == line[2], case let ends = [one[1], one[3], two[1], two[3]], Set(ends) == Set([line[1], line[3]]).union(Set([one[1], one[3]]).intersection([two[1], two[3]])), Set(ends).count == 3, ends.contains(line[1]), ends.contains(line[3]) { (kind, terms) = ("line", [one[4], two[4]]) }
        // "ABCD is a cyclic quadrilateral. Angle DAB = 3x and angle BCD = 2x", or a parallelogram: by where the corners are.
        else if let shape = words.take(#"(?<![A-Za-z])(?-i:([A-Z]{4})) is an? (cyclic quadrilateral|parallelogram|rhombus)\b"#), let one = words.take(#"\bangle (?-i:([A-Z])?([A-Z])([A-Z])?)(?![A-Za-z]) ?(?:=|is) ?\#(term)(?![a-z\d])"#), let two = words.take(#"\bangle (?-i:([A-Z])?([A-Z])([A-Z])?)(?![A-Za-z]) ?(?:=|is) ?\#(term)(?![a-z\d])"#) {
            let round = Array(shape[1]).map(String.init)
            func corner(_ found: [String]) -> Int? {
                guard Set(round).count == 4, let at = round.firstIndex(of: found[2]), found[1].isEmpty == found[3].isEmpty, found[1].isEmpty || Set([found[1], found[3]]) == Set([round[(at + 1) % 4], round[(at + 3) % 4]]) else { return nil }
                return at
            }
            guard let from = corner(one), let to = corner(two), from != to else { return nil }
            let isOpposite = abs(from - to) == 2, isCyclic = shape[2].lowercased().hasPrefix("cyclic")
            guard isOpposite || !isCyclic else { return nil }
            (kind, terms) = (isCyclic ? "cyclic" : (isOpposite ? "opposite \(shape[2].lowercased())" : "next \(shape[2].lowercased())"), [one[4], two[4]])
        }
        // "A regular polygon has interior angle 5x and exterior angle x."
        else if words.has(#"\bpolygon\b"#), let one = words.take(#"\binterior angles?(?: is| of| =| are)* ?\#(term)(?![a-z\d])"#), let two = words.take(#"\bexterior angles?(?: is| of| =| are)* ?\#(term)(?![a-z\d])"#), !words.has(#"\bsides\b"#) { (kind, terms) = ("line", [one[1], two[1]]); words.change(#"\b(?:regular |polygon\b|each |has )"#, to: "") }
        guard terms.count == 2, words.isUsedUp("angles|angle|parallel lines|two|lines?|parallel|cut|crossed|by|transversal|straight|another|cross|intersect|meet"), let a = Parser.expression(terms[0]), let b = Parser.expression(terms[1]) else { return nil }
        let name = ask[1], isSum = kind.hasPrefix("co-") || kind.hasPrefix("coi") || kind == "allied" || kind == "line" || kind == "cyclic" || kind.hasPrefix("next ")
        guard a.symbols.union(b.symbols) == [name] else { return nil }
        func parts(_ expr: Expr) -> (GeometryExact, GeometryExact)? {
            guard let zero = Simplify.run(expr.substituting(name, with: .zero)).number?.rational.map(GeometryExact.init), let one = Simplify.run(expr.substituting(name, with: .one)).number?.rational.map(GeometryExact.init) else { return nil }
            return (one - zero, zero)
        }
        guard let p = parts(a), let q = parts(b) else { return nil }
        let many = isSum ? p.0 + q.0 : p.0 - q.0, left = isSum ? GeometryExact(180) - p.1 - q.1 : q.1 - p.1
        guard many.numerator != 0 else { return nil }
        let value = left / many, sizes = [p.0 * value + p.1, q.0 * value + q.1]
        guard sizes.allSatisfy({ $0.numerator > 0 && $0.double < 180 }), let answer = GeometryValue(value.expr) else { return nil }
        let shape = kind.replacingOccurrences(of: "coi", with: "co-i"), usual = (isSum ? "\(shape.prefix(1).uppercased() + shape.dropFirst()) angles between parallel lines add up to 180°." : (kind == "vertically opposite" ? "Vertically opposite angles are equal." : "\(shape.prefix(1).uppercased() + shape.dropFirst()) angles on parallel lines are equal."))
        let why = kind == "line" ? "Angles on a straight line add up to 180°." : (kind == "cyclic" ? "Opposite angles of a cyclic quadrilateral add up to 180°." : (kind.hasPrefix("next ") ? "Angles next to each other in a \(kind.dropFirst(5)) add up to 180°." : (kind.hasPrefix("opposite ") ? "Opposite angles of a \(kind.dropFirst(9)) are equal." : usual)))
        let equation = isSum ? MathLine(a + b, .integer(180)) : MathLine(a, b)
        // The letters on one side, with a number of them above nothing.
        let isTurned = many.double < 0, count = isTurned ? GeometryExact(0) - many : many, number = isTurned ? GeometryExact(0) - left : left
        var steps = [Step("Make an equation", why, [equation]), Step("Collect the \(name)s on one side and the numbers on the other", isSum ? "Add the \(name) terms together, and any numbers together. Then leave only the \(name) terms on one side." : "Do the same to both sides each time: first to be rid of the smaller \(name) term, then of the plain number.", [MathLine(Simplify.run(.multiply([count.expr, .symbol(name)])), shown(number))])]
        if count != GeometryExact(1) { steps.append(Step("Divide both sides by \(text(count))", "", [MathLine(.symbol(name), shown(value))])) }
        return words.problem(name, answer, unit: nil, name: name, steps: steps)
    }

    /// The perimeter, the side or the area of a regular polygon: "A regular hexagon has side 6 cm. Work out its area".
    private static func around(_ start: GeometryWords) -> Problem? {
        var words = start
        guard words.has(#"\bregular\b"#), !words.has(#"\bangles?\b|\bdiagonals?\b|\bcircle\b|\b(?:and a|both|same|prism|pyramid|shaded)\b"#), let n = sides(&words) ?? nil, n > 4 else { return nil }
        let ofIt = #"(?: of (?:the |this |its |a |an )?(?=\|))?(?: ?\|)?"#, edge = #"(?:side lengths?|sides? of length|sides?(?: length)?|(?:length|lengths) of (?:each |one |a |its |all )*sides?|each side|one side)"#
        var target: String?
        if let found = words.take(#"\b\#(GeometryWords.verb) (?:the |its )?(?:exact |total )?(perimeter|area)\#(ofIt)"#) { target = found[1].lowercased() }
        else if words.take(#"\b\#(GeometryWords.verb) (?:the |its )?(?:length of )?(?:the |each |one |its )*\#(edge)\#(ofIt)"#) != nil { target = "side" }
        guard let target else { return nil }
        var given: (name: String, measure: GeometryWords.Measure)?
        if let found = words.take(#"\b(?:the |its |has |with |a |of |and )*(perimeter)\#(ofIt)(?: is| of| =)* ?\#(GeometryWords.quantity)"#), let measure = GeometryWords.measure(found[2...5]) { given = ("perimeter", measure) }
        else if let found = words.take(#"\b(?:the |its |has |have |with |a |an |of |each )*\#(edge)\#(ofIt)(?: is| are| of| =| length)* ?\#(GeometryWords.quantity)"#), let measure = GeometryWords.measure(found[1...4]) { given = ("side", measure) }
        guard let given, given.name != target, !given.measure.isAngle, given.measure.unit?.power ?? 1 == 1, words.isUsedUp("regular|long|each|all") else { return nil }
        let unit = given.measure.unit, count = Expr.integer(n)
        var steps: [Step] = [], side = given.measure.value
        if given.name == "perimeter" {
            guard let one = GeometryValue(side.exact / count) else { return nil }
            steps.append(Step("Share the perimeter between the sides", "All \(n) sides are the same length.", [MathLine(.symbol("\(side.inSum) ÷ \(n)"), one.written, suffix: unit?.text)]))
            side = one
        }
        var value = side, power = 1
        if target == "perimeter" {
            guard let all = GeometryValue(side.exact * count) else { return nil }
            steps.append(Step("Add up the sides", "All \(n) sides are the same length.", [MathLine(.symbol("\(n) × \(side.inSum)"), all.written, suffix: unit?.text)]))
            value = all
        } else if target == "area" {
            power = 2
            // The triangles from its centre: each has 360° ÷ n at the top, so half of that beside its height.
            let half = GeometryExact(180) / GeometryExact(n), ratio: Expr = n == 6 ? .one / .power(.integer(3), .half) : .function(.tan, half.expr)
            guard let one = GeometryValue(Simplify.run(.power(side.exact, .two) / (.integer(4) * ratio))), let all = GeometryValue(one.exact * count) else { return nil }
            func size(_ value: GeometryValue) -> Expr { value.isNeat ? value.written : .symbol(GeometryValue.short(value.size)) }
            let area = unit?.raised(2)?.text
            steps.append(Step("Split it into \(n) triangles from its centre", n == 6 ? "Each one is equilateral, with sides of \(Format.text(side.written))\(unit.map { " " + $0.text } ?? ""), so its area is ½ × side × side × sin 60°." : "Each one's angle at the centre is 360° ÷ \(n) = \(text(GeometryExact(360) / GeometryExact(n)))°. Half its base over the tangent of half that angle is its height.",
                              [MathLine(.symbol(n == 6 ? "½ × \(side.inSum) × \(side.inSum) × sin 60°" : "½ × \(side.inSum) × (\(side.inSum) ÷ 2) ÷ tan \(text(half))°"), size(one), suffix: area)]))
            steps.append(Step("Multiply by \(n)", "", [MathLine(.symbol("\(n) × \(size(one) == one.written ? one.inSum : GeometryValue.short(one.size))"), size(all), suffix: area)]))
            value = all
        }
        var measured = unit?.raised(power)
        if let wanted = words.form.unit {
            guard let from = measured, let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
            if let step = new.step { steps.append(step) }
            (value, measured) = (new.value, wanted)
        }
        return words.problem(target == "side" ? "length of each side" : target, value, unit: measured, steps: steps)
    }

    // MARK: A list of angles

    /// "Four of the angles of a pentagon are 110°, 95°, 120° and 88°. Work out the fifth angle.", "The angles in a triangle
    /// are x, 2x and x + 20. Work out x.", "… are in the ratio 2 : 3 : 5. Work out the smallest angle."
    private static func list(_ start: GeometryWords) -> Problem? {
        var words = start
        let place = "\(names.map(\.0).joined(separator: "|"))"
        guard !words.has(#"\b(?:regular|isosceles|equilateral|right[- ]angled|parallelogram|kite|rhombus|trapezium|parallel|sides?|bisects?)\b"#) || words.has(sided) else { return nil }
        if let equal = equal(start) { return equal }
        // The angles come to 360° for exterior angles and round a point, 180° on a line, and (n − 2) × 180° in a polygon.
        let isOutside = words.has(#"\bexterior\b"#)
        var total = 0, corners: Int?, why = ""
        let item = #"(?:\( ?)?(?:\d+(?:\.\d+)?|\d*[a-z])(?: ?[-+] ?(?:\d+(?:\.\d+)?|\d*[a-z]))*(?: ?\))? ?°?"#
        let entries = #"((?:\#(item))(?: ?(?:, and |,| and ) ?(?:\#(item))){0,9})(?![a-z\d])"#
        words.change(#",? ?\bin degrees,?(?= (?:are|is)\b)"#, to: "")
        words.change(#"\bangle (\#(item)) and angle (\#(item))(?= (?:are|lie|meet|fit|make)\b)"#, to: "angles $1 and $2")
        // "Four angles meet at a point. Three of them are…": all but one.
        var whole: Int?
        if let found = words.groups(#"\b\#(Self.count) angles (?:which |that )?(?:meet|are|lie|fit(?: together)?)? ?((?:on|around|round|at) a (?:straight line|point))[.,;] ?\#(Self.count) of (?:them|the angles|these angles|these) (?:are|measure)"#), let all = Self.number(found[1]), let some = Self.number(found[3]) {
            guard all == some + 1 else { return nil }
            whole = all
            words.change(NSRegularExpression.escapedPattern(for: found[0]), to: "\(found[3]) angles \(found[2]) are")
        }
        // What's asked for.
        var letter: String?, asksOther = false, extreme: Bool?, count = 0
        if let found = words.take(#"\b\#(verb) (?:the )?(?:value of |size of )?(?:the )?(?:angle )?((?-i:[a-z]))(?![A-Za-z'])"#), found[1] != "a" || words.has(#"\d ?a\b"#) { letter = found[1]; count += 1 }
        if words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the |its )?(?:third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|last|remaining|other|missing|final) (?:interior |exterior )?angle(?: (?:of|in) (?:the |this |a )?(?:\#(place)|polygon))?"#) != nil { asksOther = true; count += 1 }
        if let found = words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the |its )?(largest|smallest|biggest|greatest) (?:interior |exterior )?angle(?: (?:of|in) (?:the |this )?(?:\#(place)|polygon))?"#) { extreme = found[1].lowercased() != "smallest"; count += 1 }
        guard count == 1 else { return nil }
        // "Angles x and 3x lie on a straight line": where they are goes first.
        words.change(#"\b(?:the )?(?:angles )?\#(entries)(?: are)?(?: angles)?(?: which| that)?(?: (?:lie|are|meet|fit|go|make up|sit))?(?: together)? ((?:on|around|round|at) (?:a|the) (?:straight line|point))(?=[ .|]|$)"#, to: "angles $2 are $1 ")
        // "Nine of its angles add up to 1300°. Find the tenth": all but one.
        if asksOther, var all = Optional(words), let found = words.take(#"\b(?:the |its )?(?:sum of )?(?:the |its )?(?:other )?\#(Self.count)(?: other)?(?: of)?(?: the| its)?(?: interior)? angles(?: of (?:the |this )?polygon)?(?: which| that)? (?:add up to|sum to|total|have a sum of|add to|have a total of|is|come to) (\d+(?:\.\d+)?) ?°"#),
           let n = sides(&all) ?? nil, Self.number(found[1]) == n - 1, let sum = GeometryExact.parse(found[2]) {
            _ = sides(&words)
            let whole = (n - 2) * 180, left = GeometryExact(whole) - sum
            guard !isOutside, left.numerator > 0, left.double < 360, let value = GeometryValue(left.expr), words.isUsedUp("polygon|interior|angle|angles|has|a|the") else { return nil }
            return words.problem("missing angle", value, unit: nil, suffix: "°", steps: [Step("Find what they all add up to", "It splits into \(n - 2) triangles from one corner.", [MathLine(.symbol("\(n - 2) × 180"), .integer(whole), suffix: "°")]),
                                                                                               Step("Take away the \(n - 1) that are known", "", [MathLine(.symbol("\(whole) − \(text(sum))"), shown(left), suffix: "°")])])
        }
        // The list, or a ratio.
        let intro = #"\b(?:(?:the )?(?:sizes? of )?(?:(two|three|four|five|six|seven|eight|nine|2|3|4|5|6|7|8|9) (?:of )?)?(?:the |its )?(?:other )?(?:interior |exterior )?angles(?: (?:of|in|on|around|round|at) (?:a |the |this )?(?:\#(place)|(?:\#(sided) )?(?:polygon|shape)|straight line|point))?)(?: (?:are|have sizes?|measure|is|of)| =|:)* ?"#
        var ratio: [GeometryExact] = [], terms: [String] = []
        // (The shape, before its name goes with the list.)
        var shape = start
        guard let n = sides(&shape) else { return nil }
        if words.has(#"\bstraight line\b"#) { total = 180; why = "Angles on a straight line add up to 180°." }
        else if words.has(#"\b(?:around|round|at) (?:a |the )?point\b"#) { total = 360; why = "Angles round a point add up to 360°." }
        else if let n {
            corners = n
            total = isOutside ? 360 : (n - 2) * 180
            why = isOutside ? "The exterior angles of any polygon add up to 360°." : (n == 3 ? "The angles in a triangle add up to 180°." : (n == 4 ? "The angles in a quadrilateral add up to 360°." : "It splits into \(n - 2) triangles from one corner, so its angles add up to \(n - 2) × 180° = \(total)°."))
        } else { return nil }
        if let found = words.take(intro + #"in (?:the |a )?ratio ?(\d+(?:\.\d+)?(?: ?: ?\d+(?:\.\d+)?){1,7})(?! ?:|\.\d)"#) {
            ratio = found[2].split(separator: ":").compactMap { GeometryExact.parse($0.trimmingCharacters(in: .whitespaces)) }
            guard corners == nil || corners == ratio.count, letter == nil, !asksOther, ratio.allSatisfy({ $0.numerator > 0 }) else { return nil }
        } else if let found = words.take(intro + entries) {
            terms = found[2].replacingOccurrences(of: " and ", with: ",").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if !found[1].isEmpty { guard number(found[1]) ?? (found[1].lowercased() == "two" ? 2 : nil) == terms.count else { return nil } }
        } else { return nil }
        _ = sides(&words)
        guard words.isUsedUp("straight line|line|point|around|round|at|polygon|interior|exterior|angle|angles|degrees|all|measured|terms|\(letter.map { "(?-i:\($0))" } ?? "all")") else { return nil }

        let sum = Step("Find what they add up to", why, [MathLine(.symbol("total"), .integer(total), suffix: "°")])
            .hinted("Find what the \(isOutside && corners != nil ? "exterior " : "")angles add up to", why.hasPrefix("It splits") ? "\(Self.names.first { $0.1 == corners }.map { "\($0.0 == "octagon" ? "An" : "A") \($0.0)" } ?? "It") splits into triangles from one corner, 2 fewer than its sides. Each triangle's angles add up to 180°." : why)
        if !ratio.isEmpty {
            guard let extreme, let most = extreme ? ratio.max() : ratio.min() else { return nil }
            let parts = ratio.reduce(GeometryExact(0), +), one = GeometryExact(total) / parts
            let steps = [sum, Step("Find one part", "Add up the ratio for the number of parts, and share the total between them.", [MathLine(.symbol("one part"), .symbol("\(total) ÷ \(text(parts))"), shown(one), suffix: "°")]),
                         Step(extreme ? "The largest has the most parts" : "The smallest has the fewest parts", "", [MathLine(.symbol("\(text(most)) × \(text(one))"), shown(most * one), suffix: "°")])
                            .hinted("Find the \(extreme ? "largest" : "smallest") angle", "It has the \(extreme ? "largest" : "smallest") number in the ratio. Multiply one part by that number.")]
            guard let value = GeometryValue((most * one).expr), value.size < (corners == 3 ? 180 : 360) else { return nil }
            return words.problem(extreme ? "largest angle" : "smallest angle", value, unit: nil, suffix: "°", steps: steps)
        }
        // Each angle as so many of the letter and so many degrees.
        var symbols = Set<String>(), many = GeometryExact(0), fixed = GeometryExact(0), each: [(GeometryExact, GeometryExact)] = []
        for term in terms {
            let plain = term.replacingOccurrences(of: "°", with: "")
            guard let expr = Parser.expression(plain) else { return nil }
            symbols.formUnion(expr.symbols)
            guard symbols.count <= 1 else { return nil }
            let name = symbols.first ?? "x"
            guard let zero = Simplify.run(expr.substituting(name, with: .zero)).number?.rational.map(GeometryExact.init), let one = Simplify.run(expr.substituting(name, with: .one)).number?.rational.map(GeometryExact.init) else { return nil }
            each.append((one - zero, zero))
            many = many + one - zero
            fixed = fixed + zero
        }
        let left = GeometryExact(total) - fixed
        if asksOther {
            // One angle isn't in the list.
            guard symbols.isEmpty, (corners ?? whole) == terms.count + 1, left.numerator > 0, let value = GeometryValue(left.expr), left.double < 360, corners != 3 || left.double < 180 else { return nil }
            return words.problem("missing angle", value, unit: nil, suffix: "°", steps: [sum, Step("Take away the angles given", "What's left is the missing one.", [MathLine(.symbol("\(total) − " + each.map { text($0.1) }.joined(separator: " − ")), shown(left), suffix: "°")])])
        }
        guard let name = symbols.first, letter == nil || letter == name, corners == nil || corners == terms.count, many.numerator != 0 else { return nil }
        let value = left / many
        let sizes = each.map { $0.0 * value + $0.1 }
        guard sizes.allSatisfy({ $0.numerator > 0 && $0.double < (corners == 3 || total == 180 ? 180 : 360) }), let answer = GeometryValue(value.expr) else { return nil }
        let together = Simplify.run(.multiply([many.expr, .symbol(name)]) + fixed.expr)
        var steps = [sum, Step("Add the angles up", "Add the \(name) terms together, and any plain numbers together. They come to the total.", [MathLine(together, .integer(total))])]
        if fixed.numerator != 0 { steps.append(Step(fixed.numerator > 0 ? "Take \(text(fixed)) from both sides" : "Add \(text(GeometryExact(0) - fixed)) to both sides", "", [MathLine(Simplify.run(.multiply([many.expr, .symbol(name)])), shown(left))])) }
        if many != GeometryExact(1) { steps.append(Step("Divide both sides by \(text(many))", "", [MathLine(.symbol(name), shown(value))])) }
        if let extreme {
            guard let most = extreme ? sizes.max() : sizes.min(), let size = GeometryValue(most.expr) else { return nil }
            steps.append(Step("Find each angle", "Put \(name) = \(text(value)) into each one.", zip(terms, sizes).map { MathLine(.symbol($0.0.replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "°", with: "")), shown($0.1), suffix: "°") }))
            return words.problem(extreme ? "largest angle" : "smallest angle", size, unit: nil, suffix: "°", steps: steps)
        }
        return words.problem(name, answer, unit: nil, name: name, steps: steps)
    }
}
