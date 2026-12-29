import Foundation

/// Bearings and journeys: the bearing back, how far north or east one leg goes, and after two legs how far away the
/// start is and on what bearing. Told as a journey ("sails 12 km on a bearing of 060°, then…") or by places ("B is
/// 8 km from A on a bearing of 050°").
enum GeometryBearings {
    static func problem(_ given: GeometryWords) -> Problem? {
        guard given.has(#"\bbearing\b|\b(?:north|south|east|west)"#) else { return nil }
        var given = given
        // "The bearing of a boat from a lighthouse is 100°. The boat is 6 km from the lighthouse": as if it had sailed there.
        if let place = given.groups(#"\b(?:the )?bearing of (?:the |an? )?([a-z]+) from (?:the |an? )?([a-z]+)(?: is| =)+ ?(\d{1,3}(?:\.\d+)?) ?°(?: and|[.,])* ?(?:the \1|it) is \#(number)(?: away)? from (?:the \2|it)\b"#), place[1].lowercased() != place[2].lowercased() {
            var moved = given
            moved.change(NSRegularExpression.escapedPattern(for: place[0]), to: "a \(place[1]) sails \(place[4])\(place[5]) \(place[6])\(place[7]) on a bearing of \(place[3])°")
            moved.change("\\b(?:the )?\(place[2])\\b", to: "the start")
            given = moved
        }
        // "From a ship, the bearing of a lighthouse is 290°": of one from the other.
        given.change(#"(?:(?<=[.|] )|^)from ((?:a |the |an )?[a-z]+(?: (?-i:[A-Z]))?),? (the bearing of (?:a |the |an )?[a-z]+(?: (?-i:[A-Z]))?) is (?=\d)"#, to: "$2 from $1 is ")
        // "Point P is 5 km from Q on a bearing of 120°. How far south of Q is P?": as if it had gone there.
        if let ask = given.groups(#"\bhow far (?:due )?(north|south|east|west) of ((?:the |port |point |town |ship |boat |buoy |village |yacht |lighthouse )*(?-i:[A-Z])|(?:the )?[a-z]+) is ((?:the |port |point |town |ship |boat |buoy |village |yacht )*(?-i:[A-Z])|(?:the )?[a-z]+)(?![A-Za-z])"#), let told = given.groups(#"(?:(?<=[.|] )|^)((?:the |port |point |town |ship |boat |buoy |village |yacht |an? )*(?-i:[A-Z])|(?:an? |the )?[a-z]+) is \#(number) from ((?:the |port |point |town |ship |boat |buoy |village |yacht |lighthouse |an? )*(?-i:[A-Z])|(?:an? |the )?[a-z]+) on a bearing of (\d{1,3}(?:\.\d+)?) ?°"#),
           case let short = { (name: String) in name.split(separator: " ").last.map { $0.lowercased() } ?? "" }, short(ask[2]) == short(told[6]), short(ask[3]) == short(told[1]) {
            given.change(NSRegularExpression.escapedPattern(for: told[0]), to: "a boat sails \(told[2])\(told[3]) \(told[4])\(told[5]) on a bearing of \(told[7])°")
            given.change(NSRegularExpression.escapedPattern(for: ask[0]), to: "how far \(ask[1]) of the start is the boat")
        }
        // "A plane flies from A to B on a bearing of 230°. What bearing should it take to return to A?"
        if let way = given.groups(#"\b(?:an? |the )?(?:\#(who)) (?:\#(moves)) (?:straight |directly )?from (?-i:([A-Z])) to (?-i:([A-Z]))(?![A-Za-z])(?: on|,)* (?:on )?a bearing of (\d{1,3}(?:\.\d+)?) ?°"#),
           let ask = given.groups(#"\b(?:\#(GeometryWords.verb) (?:the )?|on what |what (?:is the )?)bearing (?:(?:that|which|on which|should|must|does|will|would|of) )*(?:(?:the |it|he|she)(?:\#(who))? ?)?(?:(?:should|must|needs? to|has to|will|would) )*(?:(?:take|fly|sail|follow|be) )?(?:on )?(?:to |for )?(?:the )?(?:return|get back|go back|fly back|sail back)(?: journey| flight)?(?: directly| straight)?(?: to (?-i:\#(way[1])))?(?: from (?-i:\#(way[2])))?(?![A-Za-z])"#) {
            given.change(NSRegularExpression.escapedPattern(for: way[0]), to: "the bearing of \(way[2]) from \(way[1]) is \(way[3])°")
            given.change(NSRegularExpression.escapedPattern(for: ask[0]), to: "work out the bearing of \(way[1]) from \(way[2])")
        }
        return back(given) ?? apart(given) ?? route(given) ?? places(given)
    }

    private static let verb = GeometryWords.verb, number = GeometryWords.quantity
    private static let compass = #"(north[- ]?east|north[- ]?west|south[- ]?east|south[- ]?west|north|south|east|west)(?:wards?)?"#
    private static let start = #"(?:the |its |his |her |their )?(?:starting (?:point|position|place)|start|(?:port|harbour|airport|base|camp|point|home|town|village)(?: (?-i:[A-Z])(?![A-Za-z]))?|where (?:it|he|she|they) started|(?-i:[A-Z])(?![A-Za-z]))"#

    /// One leg: how far, and which way, in degrees clockwise from north.
    private struct Leg { var length: GeometryValue; var bearing: GeometryExact }

    private static func turned(_ word: String) -> GeometryExact? {
        ["north": 0, "northeast": 45, "east": 90, "southeast": 135, "south": 180, "southwest": 225, "west": 270, "northwest": 315][word.lowercased().filter(\.isLetter)].map { GeometryExact($0) }
    }

    private static func whole(_ bearing: GeometryExact) -> GeometryExact {
        var bearing = bearing
        while bearing.double >= 360 { bearing = bearing - GeometryExact(360) }
        while bearing.double < 0 { bearing = bearing + GeometryExact(360) }
        return bearing
    }

    /// Three figures in front of the point: 070°, 008.5°.
    private static func text(_ size: String) -> String {
        let front = size.prefix { $0.isNumber }
        return String(repeating: "0", count: max(0, 3 - front.count)) + size + "°"
    }
    private static func text(_ bearing: GeometryExact) -> String { text(Format.text(GeometryValue(bearing.expr)?.written ?? bearing.expr)) }
    private static func plain(_ size: GeometryExact) -> String { Format.text(GeometryValue(size.expr)?.written ?? size.expr) }

    // MARK: The bearing back

    /// "The bearing of a ship from a lighthouse is 235°. Work out the bearing of the lighthouse from the ship."
    private static func back(_ start: GeometryWords) -> Problem? {
        var words = start
        let place = #"(?:the |an? )?((?:town |village |port |point |ship |boat |city )?(?!is\b|from\b|the\b)[A-Za-z]+)"#, size = #"(\d{1,3}(?:\.\d+)?) ?°"#
        guard let asked = words.take(#"\b(?:\#(verb)|write down) (?:the )?(?:three[- ]figure )?bearing of "# + place + " from " + place + "(?![A-Za-z])"), let given = words.take(#"\b(?:the )?bearing of "# + place + " from " + place + #"(?: is| =|:)+ ?"# + size),
              asked[1].lowercased() == given[2].lowercased(), asked[2].lowercased() == given[1].lowercased(), asked[1].lowercased() != asked[2].lowercased(),
              let there = GeometryExact.parse(given[3]), there.double < 360, words.isUsedUp("if|when|three|figure|bearing|as") else { return nil }
        let back = whole(there + GeometryExact(180)), isLess = there.double < 180
        return Geometry.told("bearing of \(asked[1]) from \(asked[2])", [MathLine(.symbol(text(back)))], [Step("Turn right round", "Going back the other way is a half turn: \(isLess ? "add" : "take away") 180°.", [MathLine(.symbol("\(plain(there)) \(isLess ? "+" : "−") 180"), .symbol(text(back)))])])
    }

    // MARK: Two that part

    /// "Two ships leave a harbour. One sails 8 km due north and the other 15 km due east. How far apart are they?"
    private static func apart(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bapart\b|\bdistance between\b"#), start.has(#"\b(?:two|both|another|other|second)\b"#), !start.has(#"\b(?:then|km/h|mph|hours?|minutes?|per|speed|turns?)\b"#) else { return nil }
        var words = start
        let way = #"(?:(?:due |directly |straight |to the |in a )*\#(compass)(?: direction)?|on (?:a |the )?bearing (?:of )?(\d{1,3}(?:\.\d+)?) ?°)"#
        guard words.take(#"\b(?:how far apart (?:are|will|is) (?:the |they\b|these )?(?:two )?(?:(?:\#(who))s?\b)?(?: be)?(?: now| then)?|\#(verb) (?:the )?(?:shortest |direct )?distance between (?:them|the (?:two )?(?:\#(who))s?))"#) != nil else { return nil }
        var legs: [(measure: GeometryWords.Measure, bearing: GeometryExact)] = []
        while legs.count < 3 {
            let far = words.take(number + ",? " + way), leg = far ?? words.take(way + #",?(?: for| a distance of)* "# + number)
            guard let leg else { break }
            guard let measure = GeometryWords.measure(far != nil ? leg[1...4] : leg[3...6]), !measure.isAngle, measure.value.size > 0, measure.unit?.power ?? 1 == 1 else { return nil }
            let word = far != nil ? leg[5] : leg[1], turn = far != nil ? leg[6] : leg[2]
            guard let bearing = word.isEmpty ? GeometryExact.parse(turn) : turned(word), bearing.double < 360 else { return nil }
            legs.append((measure, bearing))
        }
        let place = "harbour|hut|lighthouse|school|shop|farm|cafe|station|island|beach|crossroads|junction|car park|port|airport|point|town|village|camp|same|place|time|start|base|house|(?-i:[A-Z])"
        guard legs.count == 2, words.isUsedUp("\(moves)|(?:\(who))s?|men|women|people|two|both|one|another|other|second|first|the|a|and|while|leaves?|leaving|left|starts?|from|at|\(place)"),
              let (known, unit, change) = GeometryUnits.together([("a", legs[0].measure), ("b", legs[1].measure)], wanted: nil), let a = known["a"], let b = known["b"] else { return nil }
        var between = whole(legs[1].bearing - legs[0].bearing)
        if between.double > 180 { between = GeometryExact(360) - between }
        guard between.double > 0, between.double < 180 else { return nil }
        let isRight = between == GeometryExact(90)
        let square: Expr = isRight ? .power(a.exact, .two) + .power(b.exact, .two) : .power(a.exact, .two) + .power(b.exact, .two) - .multiply([.two, a.exact, b.exact, .function(.cos, between.expr)])
        guard let far = GeometryValue(.power(Simplify.run(square), .half)), far.size > 1e-9 else { return nil }
        let shown: Expr = far.isNeat ? far.written : .symbol(GeometryValue.short(far.size))
        let steps = (change.map { [$0] } ?? []) + [Step("Find the angle between their paths", "Take one direction from the other: \(text(legs[0].bearing)) and \(text(legs[1].bearing)).", [MathLine(.symbol("angle"), .symbol("\(plain(between))°"))]),
            isRight ? Step("Use Pythagoras' theorem", "The two paths are at right angles, so the distance between the ends is the hypotenuse.", [MathLine(.symbol("√(\(a.inSum)² + \(b.inSum)²)"), shown)])
                    : Step("Use the cosine rule", "Two sides and the angle between them are known.", [MathLine(.symbol("√(\(a.inSum)² + \(b.inSum)² − 2 × \(a.inSum) × \(b.inSum) × cos \(plain(between))°)"), shown)])]
        return finish("distance between them", words, far, unit.flatMap { GeometryUnit($0) }, steps)
    }

    // MARK: A journey

    private static let moves = "(?:sails?|sailed|sailing|travels?|travelled|travelling|walks?|walked|walking|fly|flies|flew|flying|runs?|ran|drives?|drove|cycles?|cycled|goes|went|moves?|moved|swims?|rides?|heads?|headed|hikes?|returned)\\b"
    private static let who = "ship|boat|yacht|plane|aeroplane|aircraft|helicopter|drone|walker|hiker|runner|man|woman|boy|girl|person|car|she|he|they|submarine|ferry|bird|explorer|cyclist"

    private static func route(_ given: GeometryWords) -> Problem? {
        var words = given
        let way = #"(?:(?:due |directly |straight |to the |in a )*\#(compass)(?: direction)?|on (?:a |the )?bearing (?:of )?(\d{1,3}(?:\.\d+)?) ?°)(?: from (?-i:[A-Z])(?![A-Za-z]))?"#
        let farFirst = number + ",? " + way, wayFirst = way + #",?(?: for| over| a| further| distance| of)* "# + number
        var found: [(measure: GeometryWords.Measure, bearing: GeometryExact)] = []
        while found.count < 3 {
            let one = words.groups(farFirst), two = words.groups(wayFirst)
            guard one != nil || two != nil else { break }
            func place(_ text: [String]?) -> String.Index { text.flatMap { words.rest.range(of: $0[0])?.lowerBound } ?? words.rest.endIndex }
            let isFar = place(one) <= place(two)
            guard let leg = words.take(isFar ? farFirst : wayFirst) else { return nil }
            let size = isFar ? leg[1...4] : leg[3...6], word = isFar ? leg[5] : leg[1], turn = isFar ? leg[6] : leg[2]
            guard let measure = GeometryWords.measure(size), measure.value.size > 0, !measure.isAngle, measure.unit?.power ?? 1 == 1, let bearing = word.isEmpty ? GeometryExact.parse(turn) : turned(word), bearing.double < 360 else { return nil }
            found.append((measure, bearing))
        }
        guard (1...2).contains(found.count) else { return nil }
        let it = #"(?:the |it\b|he\b|she\b|they\b)?(?: ?(?:\#(who))\b)?"#
        let allowed = "\(moves)|\(who)|\(self.start)|from|leaves|leaving|starts|starting|before|until|reaches|reaching|now|position|onto|on|continues|changes|change|direction|course|turns|turning|point|due|bearing|another|further|stops|(?-i:[A-Z])|after|when|distance|final"
        if found.count == 1 {
            // How far north, south, east or west it has gone.
            let asks = #"\b(?:how far|\#(verb) (?:the )?(?:distance|how far)) (?:(?:due |to the )?(north|south|east|west)|\#(it) (?:has |have |did |does |is )?(?:now )?(?:\#(moves))? ?(?:due |to the )?(north|south|east|west))(?: (?:has|have|did|does|is|are|of|from)\b)*(?: \#(self.start))*(?: \#(it))?(?: ?(?:now|has|is|\#(moves)|then))*(?: (?:from|of) \#(self.start))?"#
            guard let ask = words.take(asks), words.isUsedUp(allowed) else { return nil }
            let wanted = (ask[1] + ask[2]).lowercased(), leg = found[0]
            guard let axis = turned(wanted) else { return nil }
            // The angle between where it's heading and the way that's asked about.
            var between = whole(leg.bearing - axis)
            if between.double > 180 { between = GeometryExact(360) - between }
            guard between.double > 0, between.double < 90, let far = GeometryValue(leg.measure.value.exact * .function(.cos, between.expr)) else { return nil }
            let steps = [Step("Find the angle from \(wanted)", "A bearing is measured clockwise from north. The direction \(text(leg.bearing)) is \(plain(between))° away from \(wanted)."),
                         Step("Use the cosine", "In the right-angled triangle, the distance \(wanted) is next to that angle, and the journey is the hypotenuse.", [MathLine(.symbol("\(leg.measure.value.inSum) × cos \(plain(between))°"), far.isNeat ? far.written : .symbol(GeometryValue.short(far.size)))])]
            return finish("distance \(wanted)", words, far, leg.measure.unit, steps)
        }
        // Named stops: "From P, a boat sails … to Q, then … to R".
        let home = given.groups(#"\b(?:leaves|leaving|starts (?:at|from)|starting (?:at|from)|from) (?:the )?(?:port|point|town|village|harbour|airport|base|camp)? ?((?-i:[A-Z]))(?![A-Za-z])[^.]*\d"#)?[1]
        var last: String?
        for _ in 0..<3 { if let found = words.take(#"\bto (?:the )?(?:port|point|town|village|harbour|airport|base|camp|island)? ?((?-i:[A-Z]))(?![A-Za-z])"#) { last = found[1] } }
        // How far from the start, or a bearing between the two ends.
        let end = #"(?:the |its |his |her |their )?(?:finishing (?:point|position)|final (?:point|position)|end(?:ing)? (?:point|position)|\#(who)|(?-i:[A-Z])(?![A-Za-z])|new position|position)"#
        var ask: Ask?
        if words.take(#"\b(?:\#(verb) (?:the )?|on what |what )?(?:three[- ]figure )?bearing (?:that |on which |of |which )*(?:(?:must|should|does|will|would) )?(?:\#(it) )?(?:(?:must|should|needs? to|has to|have to|would have to|will|would|now) )*(?:(?:take|\#(moves)|follow|be) )?(?:on )?(?:in order )?(?:to )?(?:return|get back|go back|sail back|travel back|fly back|walk back|head back|take back)(?: (?:straight|directly))?(?: (?:to|back to))?(?: \#(self.start))?"#) != nil { ask = .bearingOfStart }
        else if let found = words.take(#"\b\#(verb) (?:the )?(?:three[- ]figure )?bearing of (\#(end)|\#(self.start)) from (\#(self.start)|\#(end))"#) {
            let isStart = #"^(?:the |its |his |her |their )?(?:start|port|home|harbour|airport|base|camp|where)"#
            // (A letter is the start's where the journey is said to leave it.)
            func leaves(_ name: String) -> Bool { name.range(of: isStart, options: [.regularExpression, .caseInsensitive]) != nil || (home != nil && name == home) }
            let first = leaves(found[1]), second = leaves(found[2])
            guard first != second else { return nil }
            ask = first ? .bearingOfStart : .bearingOfEnd
        } else if let home, let last, home != last, let found = words.take(#"\b(?:\#(verb) (?:the )?(?:direct |shortest )?(?:distance|length)(?: of| from)?|how far is(?: it from)?) ((?-i:[A-Z]))(?: to )?((?-i:[A-Z]))(?![A-Za-z])"#) {
            guard Set([found[1], found[2]]) == Set([home, last]) else { return nil }
            ask = .distance
        } else if words.take(#"\b(?:how far (?:away )?(?:is|are) \#(it)(?: now| then)?(?: away)? from \#(self.start)|how far (?:is|are) \#(self.start) from \#(it)|\#(verb) (?:the )?(?:shortest |direct |straight[- ]line )*distance (?:of |from |between )?(?:the |its |his |her )?(?:(?:\#(who)) )?(?:is |now )*(?:from |back to |to |and )?\#(self.start)(?: (?:to|and|from) \#(end))?|(?:\#(verb) )?how far (?:away )?(?:the |it\b|he\b|she\b|they\b)?(?: ?(?:\#(who)))? (?:is|are)(?: now)?(?: away)? from \#(self.start))"#) != nil { ask = .distance }
        guard let ask, words.isUsedUp(allowed), let (known, unit, change) = GeometryUnits.together([("a", found[0].measure), ("b", found[1].measure)], wanted: nil), let a = known["a"], let b = known["b"] else { return nil }
        return twoLegs(words, ["the start", "the turn", "the end"], Leg(length: a, bearing: found[0].bearing), Leg(length: b, bearing: found[1].bearing), ask, unit, change.map { [$0] } ?? [])
    }

    private enum Ask { case distance, bearingOfEnd, bearingOfStart }

    private static func finish(_ question: String, _ words: GeometryWords, _ value: GeometryValue, _ unit: GeometryUnit?, _ steps: [Step]) -> Problem? {
        guard let wanted = words.form.unit else { return words.problem(question, value, unit: unit, steps: steps) }
        guard let from = unit, let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
        return words.problem(question, new.value, unit: wanted, steps: steps + (new.step.map { [$0] } ?? []))
    }

    // MARK: Two legs

    /// The third side of the triangle two legs make, or the bearing along it.
    private static func twoLegs(_ words: GeometryWords, _ names: [String], _ one: Leg, _ two: Leg, _ ask: Ask, _ unit: String?, _ before: [Step]) -> Problem? {
        let home = whole(one.bearing + GeometryExact(180))
        var between = whole(two.bearing - home)
        if between.double > 180 { between = GeometryExact(360) - between }
        // (Straight on, or straight back, makes no triangle.)
        guard between.double > 0, between.double < 180 else { return nil }
        let isRight = between == GeometryExact(90), p = one.length, q = two.length
        let square: Expr = isRight ? .power(p.exact, .two) + .power(q.exact, .two) : .power(p.exact, .two) + .power(q.exact, .two) - .multiply([.two, p.exact, q.exact, .function(.cos, between.expr)])
        guard let far = GeometryValue(.power(Simplify.run(square), .half)), far.size > 1e-9 else { return nil }
        var steps = before
        steps.append(Step("Find the angle between the two legs", "At \(names[1]), the bearing back to \(names[0]) is \(text(home)), and the bearing on to \(names[2]) is \(text(two.bearing)).", [MathLine(.symbol("angle"), .symbol("\(plain(between))°"))]))
        let shown: Expr = far.isNeat ? far.written : .symbol(GeometryValue.short(far.size))
        steps.append(isRight ? Step("Use Pythagoras' theorem", "The two legs are at right angles, so the direct distance is the hypotenuse.", [MathLine(.symbol("√(\(p.inSum)² + \(q.inSum)²)"), shown)])
                     : Step("Use the cosine rule", "Two sides and the angle between them are known.", [MathLine(.symbol("√(\(p.inSum)² + \(q.inSum)² − 2 × \(p.inSum) × \(q.inSum) × cos \(plain(between))°)"), shown)]))
        if ask == .distance { return finish("distance from \(names[0]) to \(names[2])", words, far, unit.flatMap { GeometryUnit($0) }, steps) }
        guard words.form.unit == nil else { return nil }
        // Where the end is, across and up, for the bearing itself; the angle at the start for the working.
        func parts(_ leg: Leg) -> (x: Double, y: Double) { (leg.length.size * sin(leg.bearing.double * .pi / 180), leg.length.size * cos(leg.bearing.double * .pi / 180)) }
        let a = parts(one), b = parts(two)
        var bearing = atan2(a.x + b.x, a.y + b.y) * 180 / .pi
        if bearing < 0 { bearing += 360 }
        let ratio = (p.size * p.size + far.size * far.size - q.size * q.size) / (2 * p.size * far.size)
        guard abs(ratio) < 1 else { return nil }
        let corner = acos(ratio) * 180 / .pi, isMore = abs((one.bearing.double + corner - bearing).remainder(dividingBy: 360)) < 1e-6
        let angle = GeometryValue.short(corner)
        steps.append(isRight ? Step("Find the angle at \(names[0])", "The leg opposite it over the leg next to it is its tangent.", [MathLine(.symbol("tan⁻¹(\(q.inSum) ÷ \(p.inSum))"), .symbol(angle + "°"))])
                     : Step("Find the angle at \(names[0])", "Use the cosine rule again, for an angle.", [MathLine(.symbol("cos⁻¹((\(p.inSum)² + \(far.isNeat ? far.inSum : GeometryValue.short(far.size))² − \(q.inSum)²) ÷ (2 × \(p.inSum) × \(far.isNeat ? far.inSum : GeometryValue.short(far.size))))"), .symbol(angle + "°"))]))
        steps.append(Step(isMore ? "Add it to the first bearing" : "Take it from the first bearing", "\(names[2].prefix(1).uppercased() + names[2].dropFirst()) is \(isMore ? "clockwise" : "anticlockwise") of the first leg.", [MathLine(.symbol("\(plain(one.bearing)) \(isMore ? "+" : "−") \(angle)\(!isMore && one.bearing.double < corner ? " + 360" : "")"), .symbol(text(GeometryValue.short(bearing))))]))
        if ask == .bearingOfStart {
            let new = bearing < 180 ? bearing + 180 : bearing - 180
            steps.append(Step("Turn right round", "Going back the other way is a half turn.", [MathLine(.symbol("\(GeometryValue.short(bearing)) \(bearing < 180 ? "+" : "−") 180"), .symbol(text(GeometryValue.short(new))))]))
            bearing = new
        }
        guard let value = GeometryValue(decimal: bearing), words.offered.isEmpty, let written = words.form.write(value, unit: nil, suffix: "°") else { return nil }
        if let step = written.step { steps.append(step) }
        let size = written.line.parts[0]
        return Geometry.told(ask == .bearingOfEnd ? "bearing of \(names[2]) from \(names[0])" : "bearing of \(names[0]) from \(names[2])", [MathLine(.symbol(text(Format.text(size))))], steps)
    }

    // MARK: Places

    /// "B is 8 km from A on a bearing of 050°. C is 10 km from B on a bearing of 140°. Work out the distance AC."
    private static func places(_ given: GeometryWords) -> Problem? {
        var words = given
        let kind = #"(?:(?:the |an? )?(?:town|ship|village|point|port|boat|place|city|lighthouse|harbour|buoy|island|tree|house|yacht)s? )?"#
        let place = kind + #"(?-i:(?!The\b|Work\b|Find\b|Calculate\b|Give\b)([A-Z][a-z]*))(?![A-Za-z])"#, size = #"(\d{1,3}(?:\.\d+)?) ?°"#
        let mine = kind + #"(?-i:[A-Z][a-z]*)(?![A-Za-z])"#
        var ask: (kind: Ask, from: String, to: String)?
        if let found = words.take(#"\b(?:\#(verb) (?:the )?(?:three[- ]figure )?bearing of )"# + place + " from " + place) { ask = (.bearingOfEnd, found[2], found[1]) }
        else if let found = words.take(#"\b\#(verb) (?:the )?(?:direct |shortest )?(?:distance|length) (?:of )?((?-i:[A-Z]))((?-i:[A-Z]))(?![A-Za-z])"#) { ask = (.distance, found[1], found[2]) }
        else if let found = words.take(#"\b\#(verb) (?:the )?(?:direct |shortest )?distance (?:between|from|of) "# + place + " (?:and|to|from) " + place) { ask = (.distance, found[1], found[2]) }
        else if let found = words.take(#"\bhow far (?:away )?is "# + place + "(?: away)? from " + place) { ask = (.distance, found[2], found[1]) }
        // "The distance between the ships": the two that aren't where both are measured from.
        if ask == nil, words.take(#"\b(?:\#(verb) (?:the )?(?:shortest |direct )?distance between (?:the )?(?:two )?(?:towns|ships|villages|points|boats|places|yachts|planes|islands|buoys)|how far apart are (?:the )?(?:two )?(?:towns|ships|villages|points|boats|places|yachts|planes|islands|buoys))"#) != nil {
            let named = given.groups(place + #" is (?:[^.]*?) (?:of|from) "# + place + #"[., ]+(?:and )?"# + place + #" is (?:[^.]*?) (?:of|from) "# + place + #"(?=[. ])"#)
            guard let named, named[2] == named[4], Set([named[1], named[2], named[3]]).count == 3 else { return nil }
            ask = (.distance, named[1], named[3])
        }
        guard let ask, ask.from != ask.to else { return nil }
        var ways: [String: GeometryExact] = [:], sizes: [String: GeometryWords.Measure] = [:]
        // (Kept by the pair's names in order; the bearing the other way round is half a turn on.)
        func add(_ to: String, _ from: String, bearing: GeometryExact) -> Bool {
            guard to != from, bearing.double < 360, ways["\(from)>\(to)"] == nil else { return false }
            ways["\(from)>\(to)"] = bearing
            ways["\(to)>\(from)"] = whole(bearing + GeometryExact(180))
            return true
        }
        func add(_ to: String, _ from: String, size: GeometryWords.Measure?) -> Bool {
            guard let size, to != from, !size.isAngle, size.unit?.power ?? 1 == 1, size.value.size > 0, sizes["\(from)>\(to)"] == nil else { return false }
            sizes["\(from)>\(to)"] = size
            sizes["\(to)>\(from)"] = size
            return true
        }
        let along = #"(?:due |directly )?\#(compass)"#
        // "B is 12 km east and 5 km north of A": by way of a corner.
        if ask.kind == .bearingOfEnd || ask.kind == .distance, let found = words.take(place + " is " + number + " (?:due )?(north|south|east|west)(?: of (?-i:[A-Z][a-z]*))?,? and " + number + " (?:due )?(north|south|east|west) (?:of|from) " + place) {
            guard let one = turned(found[6]), let two = turned(found[11]), abs((one - two).double).truncatingRemainder(dividingBy: 180) == 90,
                  add("the corner", found[12], size: GeometryWords.measure(found[2...5])), add("the corner", found[12], bearing: one),
                  add(found[1], "the corner", size: GeometryWords.measure(found[7...10])), add(found[1], "the corner", bearing: two) else { return nil }
        }
        for _ in 0..<8 {
            if let found = words.take(place + #" is (?:at a distance of )?"# + number + "(?: away)? from " + place + #",? (?:and )?(?:is )?on a bearing of "# + size + "(?: from \(mine))?") {
                guard add(found[1], found[6], size: GeometryWords.measure(found[2...5])), let turn = GeometryExact.parse(found[7]), add(found[1], found[6], bearing: turn) else { return nil }
            } else if let found = words.take(place + " is " + number + ",? (?:away )?(?:and )?on a bearing of " + size + " from " + place) {
                guard add(found[1], found[7], size: GeometryWords.measure(found[2...5])), let turn = GeometryExact.parse(found[6]), add(found[1], found[7], bearing: turn) else { return nil }
            } else if let found = words.take(place + " is " + number + " " + along + " of " + place) {
                guard add(found[1], found[7], size: GeometryWords.measure(found[2...5])), let turn = turned(found[6]), add(found[1], found[7], bearing: turn) else { return nil }
            } else if let found = words.take(place + " is (?:on a )?bearing of " + size + " from " + place) ?? words.take(place + " is on a bearing of " + size + " from " + place) {
                guard let turn = GeometryExact.parse(found[2]), add(found[1], found[3], bearing: turn) else { return nil }
            } else if let found = words.take(place + " is " + along + " of " + place) {
                guard let turn = turned(found[2]), add(found[1], found[3], bearing: turn) else { return nil }
            } else if let found = words.take(#"\b(?:the )?bearing of "# + place + " from " + place + "(?: is| =)+ ?" + size) {
                guard let turn = GeometryExact.parse(found[3]), add(found[1], found[2], bearing: turn) else { return nil }
            } else if let found = words.take(place + " is " + number + "(?: away)? from " + place) {
                guard add(found[1], found[6], size: GeometryWords.measure(found[2...5])) else { return nil }
            } else if let found = words.take(#"(?:\b(?:the )?(?:distance |length )?)(?<![A-Za-z])((?-i:[A-Z]))((?-i:[A-Z]))(?![A-Za-z])(?: is| =)+ ?"# + number) ?? words.take(#"\b(?:the )?distance (?:from|between) "# + place + " (?:to|and) " + place + "(?: is| =)+ ?" + number) {
                guard add(found[1], found[2], size: GeometryWords.measure(found[3...6])) else { return nil }
            } else { break }
        }
        let all = Set(ways.keys.flatMap { $0.split(separator: ">").map(String.init) }).union(sizes.keys.flatMap { $0.split(separator: ">").map(String.init) })
        guard all.count == 3, all.contains(ask.from), all.contains(ask.to), let middle = all.first(where: { $0 != ask.from && $0 != ask.to }), ways.count == 4, sizes.count == 4,
              words.isUsedUp("three|two|towns|ships|villages|points|places|ports|boats|and|(?-i:[A-Z])|are|there"),
              let one = ways["\(ask.from)>\(middle)"], let two = ways["\(middle)>\(ask.to)"], let first = sizes["\(ask.from)>\(middle)"], let second = sizes["\(middle)>\(ask.to)"],
              let (known, unit, change) = GeometryUnits.together([("a", first), ("b", second)], wanted: nil), let a = known["a"], let b = known["b"] else { return nil }
        return twoLegs(words, [ask.from, middle, ask.to], Leg(length: a, bearing: one), Leg(length: b, bearing: two), ask.kind, unit, change.map { [$0] } ?? [])
    }
}
