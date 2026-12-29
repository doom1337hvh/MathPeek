import Foundation

/// Questions that use a shape's size for something more: what's left when one shape is cut out of another, a solid melted
/// down into another, a tank filled at a rate, a mass from a density, how many times a wheel turns, a pizza cut into slices.
/// The shape's part of the question is handed to `GeometryShapes`, which refuses it if anything in it isn't understood.
enum GeometryMixed {
    static func problem(_ given: GeometryWords) -> Problem? {
        let kinds: [(GeometryWords) -> Problem?] = [corners, partFull, same, ring, packed, cutOut, melted, filled, weighed, turns, hand, slices, chord]
        for kind in kinds { if let problem = kind(given) { return problem } }
        return nil
    }

    private static let verb = GeometryWords.verb, number = GeometryWords.quantity
    private static let flat = "square|rectangle|circle|semicircle|triangle|parallelogram|trapezium|rhombus|kite"
    private static let solid = "cube|cuboid|cylinder|cone|sphere|hemisphere|prism|triangular prism|pyramid|square[- ]based pyramid"

    /// A shape's size as a question on its own, with the working.
    private static func size(_ what: String, of phrase: String) -> GeometryShapes.Size? {
        GeometryShapes.size("Work out the \(what) of \(phrase.trimmingCharacters(in: CharacterSet(charactersIn: " ,.|"))).")
    }

    /// The answer in the unit asked for.
    private static func finish(_ question: String, _ words: GeometryWords, _ value: GeometryValue, _ unit: GeometryUnit?, _ steps: [Step]) -> Problem? {
        guard let wanted = words.form.unit else { return words.problem(question, value, unit: unit, steps: steps) }
        guard let from = unit, let new = GeometryUnits.changed(value, from: from, to: wanted) else { return nil }
        return words.problem(question, new.value, unit: wanted, steps: steps + (new.step.map { [$0] } ?? []))
    }

    private static func line(_ sum: String, _ value: GeometryValue, _ unit: String?) -> MathLine {
        MathLine(parts: [.symbol(sum), value.isNeat ? value.written : .number(.real(value.size))], suffix: unit)
    }

    /// Two sizes of the same kind in one unit.
    private static func alike(_ a: GeometryShapes.Size, _ b: GeometryShapes.Size) -> (GeometryValue, GeometryValue, GeometryUnit?, Step?)? {
        guard let from = b.unit, let to = a.unit else { return a.unit == nil && b.unit == nil ? (a.value, b.value, nil, nil) : nil }
        guard let new = GeometryUnits.changed(b.value, from: from, to: to) else { return nil }
        return (a.value, new.value, to, new.step)
    }

    /// "A square of side 10 cm has a circle of radius 5 cm cut out of it. Work out the area that is left."
    private static func cutOut(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\b(?:cut|removed|taken)\b"#), !start.has(#"\b(?:each|two|three|four|identical|pieces|corners?|equal)\b"#) else { return nil }
        var words = start
        GeometryShapes.renamed(&words)
        let ask = #"\b\#(verb) (?:the )?(?:total )?(?:area (?:of (?:the )?)?(?:(?:shape|card|metal|paper|square|rectangle|circle|triangle|part|piece|region) )?(?:(?:that|which) (?:is|was) )?(?:left|remaining|remains|left over|shaded)(?: (?:shape|part|region|area|card|metal|piece|paper|square|rectangle|circle))?(?: over)?|(?:remaining|shaded|leftover) (?:area|part|region))"#
        guard words.take(ask) != nil else { return nil }
        _ = words.takeAll(#"\b(?:give|write|leave) (?:your )?answers?\b(?: correct| as)?"#)
        let whole = words.rest.replacingOccurrences(of: "|", with: " ").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).replacingOccurrences(of: #"[ .,]+$"#, with: "", options: .regularExpression)
        var rest = words
        rest.change(#".+"#, to: whole)
        let cut = #"(?:cut|removed|taken|cut out|cut away)(?: out| away)?"#, phrase = #"(?:an? |the )?(?:\#(flat))\b[^.?]*?"#
        let outer: String, inner: String
        if let found = rest.groups(#"^ ?(?:\#(verb) (?:the )?area of )?(\#(phrase)) (?:has|with) (an? (?:\#(flat))\b[^.?]*?\d[^.?]*?) \#(cut)(?: (?:of|from) (?:it|the (?:middle|centre|corner)(?: of it)?|the (?:\#(flat))))?[ .]*$"#) { (outer, inner) = (found[1], found[2]) }
        else if let found = rest.groups(#"^ ?(an? (?:\#(flat))\b[^.?]*?\d[^.?]*?) (?:is|was) \#(cut) (?:of|from) (an? (?:\#(flat))\b[^.?]*?\d[^.?]*?)[ .]*$"#) { (inner, outer) = (found[1], found[2]) }
        else if let found = rest.groups(#"^ ?(?:\#(verb) (?:the )?area of )?(an? (\#(flat))\b[^.?]*\d[^.?]*?)[.] ?(?:the|this) (\#(flat)) (?:is|was) \#(cut) (?:of|from) (an? (?:\#(flat))\b[^.?]*?\d[^.?]*?)[ .]*$"#), found[2].lowercased() == found[3].lowercased() { (inner, outer) = (found[1], found[4]) }
        else if let found = rest.groups(#"^ ?(an? (?:\#(flat))\b[^.?]*\d[^.?]*?)[.] ?(an? (?:\#(flat))\b[^.?]*?\d[^.?]*?) (?:is|was) \#(cut) (?:of|from) (?:it|the (?:\#(flat)))[ .]*$"#) { (outer, inner) = (found[1], found[2]) }
        else { return nil }
        guard let big = size("area", of: outer), let small = size("area", of: inner), let (a, b, unit, change) = alike(big, small), a.size > b.size, let value = GeometryValue(a.exact - b.exact) else { return nil }
        return finish("area that is left", words, value, unit, big.steps + small.steps + (change.map { [$0] } ?? []) + [Step("Take one from the other", "What's left is the whole shape less the piece cut out.", [line("\(a.inSum) − \(b.inSum)", value, unit?.text)])])
    }

    /// "A solid metal sphere of radius 3 cm is melted down and made into a cylinder of radius 2 cm. Work out the height of the cylinder."
    private static func melted(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\b(?:melted|recast|re-?shaped|remoulded|poured)\b"#), !start.has(#"\b(?:wasted?|lost|%|percent|left over|two|three|four)\b"#) else { return nil }
        var words = start
        GeometryShapes.renamed(&words)
        // Water poured from one full thing into another takes that one's shape, as high as it comes.
        let isWater = words.has(#"\bpoured\b"#)
        if isWater {
            guard let found = words.groups(#"(?:all (?:of )?the |the |some )?(?:water|liquid|oil|sand) is (?:all )?poured from an? (?:full |completely full )?((?:\#(solid))\b[^.?]*?\d[^.?]*?) into an? (?:empty |larger |smaller |second |different )*(\#(solid))\b"#), found[0].range(of: #"\bfull\b"#, options: .regularExpression) != nil || words.has(#"\bfull\b"#), !words.has(#"\bto a (?:depth|height)|\bhalf\b"#) else { return nil }
            words.change(NSRegularExpression.escapedPattern(for: found[0]), to: "a \(found[1]) is melted into a \(found[2])")
            words.change(#"\bhow (?:deep|high) is the (?:water|liquid|oil|sand)(?: level)? in the (?:second |larger |smaller |other )?(\#(solid))\b|\b\#(verb) (?:the )?(?:depth|height) of (?:the )?(?:water|liquid|oil|sand) in the (?:second |larger |smaller |other )?(\#(solid))\b"#, to: "work out the height of the \(found[2])")
        }
        words.change(#"\b(?:solid|metal|new) (?=(?:solid |metal )?(?:\#(solid)))"#, to: "")
        let made = #"(?:is|are) (?:melted(?: down)?|recast|re-?shaped|remoulded)(?:,? (?:and|then|to))*(?: (?:is |used |re)?(?:made|make|cast|formed|form|shaped|turned|moulded))*(?: in| into| to make| to form| as)*"#
        // Into one solid, with something about it to find.
        if let ask = words.groups(#"\b\#(verb) (?:the )?((?:slant |perpendicular |base )?(?:height|radius|length|diameter|width|side length)) of (?:the |this )?(?:new )?(\#(solid))"#),
           let found = words.groups(#"^ ?(an? (?:\#(solid))\b[^.?]*?\d[^.?]*?) \#(made) (?:an? |the )?((?:\#(solid))\b[^.?|]*?)[ .]*(?=\b\#(verb)\b)"#),
           words.rest.replacingOccurrences(of: found[0], with: "").replacingOccurrences(of: ask[0], with: "").range(of: #"[A-Za-z0-9]"#, options: .regularExpression) == nil,
           let first = size("volume", of: found[1]), let unit = first.unit, first.value.isNeat || first.value.exact.number != nil {
            let amount = Format.text(first.value.exact).replacingOccurrences(of: "−", with: "-")
            guard first.value.exact.number?.rational != nil || amount.range(of: #"^\d+(?:\.\d+)?π$"#, options: .regularExpression) != nil else { return nil }
            guard let second = GeometryShapes.size("A \(found[2]) has volume \(amount) \(unit.text). Work out the \(ask[1]) of the \(ask[2]).") else { return nil }
            return finish("\(ask[1]) of the \(ask[2])", words, second.value, second.unit, first.steps + [Step("The volume stays the same", isWater ? "It's the same water in another shape, as wide as the \(ask[2]) it's in." : "It's the same metal in another shape.", [MathLine(.symbol("volume of the \(ask[2])"), first.value.written, suffix: unit.text)]).hinted("Use the same volume for the \(ask[2])")] + second.steps)
        }
        // Into as many small ones as it makes.
        guard let ask = words.take(#"\b(?:how many|\#(verb) (?:the )?(?:greatest |maximum |largest )?number of) (?:of these |such |small |smaller |complete |whole )*(?:\#(solid))s (?:can|could|will|are|that can|that could) ?(?:be )?(?:made|cast|formed|make)?"#), !ask.isEmpty,
              let found = words.groups(#"^ ?(an? (?:\#(solid))\b[^.?]*?\d[^.?]*?) \#(made) (?:identical |small |smaller )*(\#(solid))s\b([^.?|]*?)[ .|?]*$"#),
              let first = size("volume", of: found[1]), let second = size("volume", of: "a \(found[2]) \(found[3].replacingOccurrences(of: #"\beach\b"#, with: "", options: .regularExpression))"),
              let (a, b, _, change) = alike(first, second), let ratio = GeometryValue(a.exact / b.exact), ratio.size >= 1, words.form.unit == nil, !words.form.isRounded else { return nil }
        let whole = Int((ratio.size + 1e-9).rounded(.down))
        var steps = first.steps + second.steps + (change.map { [$0] } ?? [])
        steps.append(Step("Divide one volume by the other", ratio.ends && abs(ratio.size - Double(whole)) < 1e-9 ? "" : "Only whole ones count, so round down.", [line("\(a.inSum) ÷ \(b.inSum)", ratio, nil)]))
        return Geometry.told("how many can be made", [MathLine(.integer(whole))], steps)
    }

    /// "A square has the same area as a rectangle 9 cm by 4 cm. Work out the side length of the square."
    private static func same(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bsame (?:area|perimeter|volume|surface area)\b|\bequal (?:areas|perimeters|volumes)\b"#), !start.has(#"\b(?:twice|half|double|times|not|different|each)\b"#) else { return nil }
        var words = start
        GeometryShapes.renamed(&words)
        let any = "\(flat)|\(solid)"
        guard let ask = words.take(#"\b\#(verb) (?:the )?((?:exact )?(?:(?:slant |perpendicular |base |side )?(?:height|radius|length|diameter|width|side)|area|perimeter|circumference|volume|surface area|length of (?:each|one) side|side length)) of (?:the |this |each side of the )?(\#(any))"#) else { return nil }
        _ = words.takeAll(#"\b(?:give|write|leave) (?:your )?answers?\b(?: correct| as)?"#)
        let whole = words.rest.replacingOccurrences(of: "|", with: " ").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).replacingOccurrences(of: #"[ .,]+$"#, with: "", options: .regularExpression)
        var rest = words
        rest.change(#".+"#, to: whole)
        let part = #"((?:an? |the )?(?:\#(any))\b[^.?]*?)"#, kind = "(area|perimeter|volume|surface area)"
        var pieces: [String] = [], what = "", more = ""
        // "A cone has the same volume as the cylinder. The radius of the cone is 6 cm": one more thing said of the one asked about.
        if let found = rest.groups(#"^(.*\b(?:has|have) the same .*?[.]) ?((?:the|its) (?:[^.?]|[.](?=\d))*?\d(?:[^.?]|[.](?=\d))*)$"#), found[2].range(of: #"\b(?:its|\#(NSRegularExpression.escapedPattern(for: ask[2])))\b"#, options: [.regularExpression, .caseInsensitive]) != nil, found[1].range(of: #"\d"#, options: .regularExpression) != nil {
            more = " " + found[2] + "."
            rest.change(#".+"#, to: NSRegularExpression.escapedTemplate(for: found[1]))
        }
        if let found = rest.groups("^ ?" + part + ",? (?:has|have) the same " + kind + " as " + part + "[ .]*$") { (pieces, what) = ([found[1], found[3]], found[2]) }
        // "A sphere has radius 5 cm. A cube has the same surface area as the sphere."
        else if let found = rest.groups(#"^ ?((?:an? |the )?(\#(any))\b[^.?]*\d[^.?]*?)[.] ?((?:an? |the )(?:\#(any)))\b,? (?:has|with) the same \#(kind) as (?:the|this) (\#(any))[ .]*$"#), found[2].lowercased() == found[5].lowercased() { (pieces, what) = ([found[1], found[3]], found[4]) }
        else if let found = rest.groups("^ ?" + part + " and " + part + " have (?:the same |equal )" + kind + #"s?[ .]+(?:the )?(\#(any))\b([^.?]*?\d[^.?]*?)[ .]*$"#) {
            // "A square and a rectangle have the same perimeter. The rectangle is 7 cm by 5 cm."
            func bare(_ text: String) -> String { text.lowercased().replacingOccurrences(of: #"^(?:an?|the) "#, with: "", options: .regularExpression) }
            guard let at = [found[1], found[2]].firstIndex(where: { bare($0) == found[4].lowercased() }) else { return nil }
            pieces = [found[1], found[2]]
            pieces[at] = "a " + found[4] + found[5]
            what = found[3]
        } else { return nil }
        // The one asked about, and the one that's known all about.
        func isAsked(_ text: String) -> Bool { text.range(of: #"^(?:an? |the )?\#(NSRegularExpression.escapedPattern(for: ask[2]))\b"#, options: [.regularExpression, .caseInsensitive]) != nil }
        guard isAsked(pieces[0]) != isAsked(pieces[1]), let known = pieces.first(where: { !isAsked($0) }), let other = pieces.first(where: { isAsked($0) }), let first = size(what, of: known) else { return nil }
        let amount = Format.text(first.value.written).replacingOccurrences(of: "−", with: "-")
        guard amount.range(of: #"^\d+(?:\.\d+)?π?$"#, options: .regularExpression) != nil,
              let second = GeometryShapes.size("\(other)\(other.range(of: #"\d"#, options: .regularExpression) == nil ? " has" : " and") \(what) \(amount)\(first.unit.map { " " + $0.text } ?? "").\(more) Work out the \(ask[1]) of the \(ask[2]).") else { return nil }
        return finish("\(ask[1]) of the \(ask[2])", words, second.value, second.unit, first.steps + [Step("The \(what) is the same", "", [MathLine(.symbol("\(what) of the \(ask[2])"), first.value.written, suffix: first.unit?.text)]).hinted("Use the same \(what) for the \(ask[2])")] + second.steps)
    }

    /// The part between two circles with one centre.
    private static func ring(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bconcentric\b|\bsame centre\b|\bring\b|\bannulus\b"#) else { return nil }
        var words = start
        guard words.take(#"\b\#(verb) (?:the )?(?:exact )?area (?:of (?:the )?)?(?:(?:shaded )?(?:ring|annulus|region|part|area|space|shaded))?(?: (?:ring|region|part|area))?(?: (?:between|inside|outside|in)(?: (?:them|the|two|circles|larger|smaller|but|outside|circle|one|big|small|bigger|of))*)?"#) != nil else { return nil }
        var sizes: [GeometryWords.Measure] = [], isAcross: Bool?
        if let found = words.take(#"\b(?:have |has |with |of |are |is |the |their |its |inner |outer |and )*(radii|radius|diameters?)(?: of| are| is|:)* ?\#(number) and (?:(?:an? )?(?:the |its )?(?:inner |outer )?(?:radius|diameter)(?: of| is)* )?\#(number)(?: respectively)?"#), var a = GeometryWords.measure(found[2...5]), let b = GeometryWords.measure(found[6...9]) {
            if a.unit == nil { a.unit = b.unit }
            (sizes, isAcross) = ([a, b], found[1].lowercased().hasPrefix("d"))
        }
        guard let isAcross, sizes.allSatisfy({ !$0.isAngle && $0.unit?.power ?? 1 == 1 && $0.value.size > 0 }), let (known, unit, change) = GeometryUnits.together([("a", sizes[0]), ("b", sizes[1])], wanted: nil), var x = known["a"], var y = known["b"], x.size != y.size,
              words.isUsedUp("two|concentric|circles|circle|same|centre|ring|annulus|made|formed|by|between|circular|from") else { return nil }
        if x.size < y.size { (x, y) = (y, x) }
        var steps = change.map { [$0] } ?? []
        if isAcross {
            guard let a = GeometryValue(x.exact / .two), let b = GeometryValue(y.exact / .two) else { return nil }
            steps.append(Step("Find each radius", "Halve the diameters.", [line("\(x.inSum) ÷ 2", a, unit), line("\(y.inSum) ÷ 2", b, unit)]))
            (x, y) = (a, b)
        }
        guard let big = GeometryValue(.pi * .power(x.exact, .two)), let small = GeometryValue(.pi * .power(y.exact, .two)), let value = GeometryValue(big.exact - small.exact) else { return nil }
        let area = unit.flatMap { GeometryUnit($0, power: 2) }
        steps.append(Step("Find the area of each circle", "The area of a circle is π × radius².", [line("π × \(x.inSum)²", big, area?.text), line("π × \(y.inSum)²", small, area?.text)]))
        steps.append(Step("Take one from the other", "The ring is the big circle with the small one taken out.", [line("\(big.inSum) − \(small.inSum)", value, area?.text)]))
        return finish("area of the ring", words, value, area, steps)
    }

    /// "How many cubes of side 5 cm fit in a box 30 cm by 20 cm by 10 cm?"
    private static func packed(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bhow many\b|\bnumber of\b"#), start.has(#"\b(?:cubes?|boxes|cuboids|tins|packets|bricks|blocks|cartons)\b"#), start.has(#"\b(?:fit|fits|packed|pack|fill|placed|needed|put)\b"#), !start.has(#"\b(?:melted|half|layer|litres|per|costs?|rate)\b"#) else { return nil }
        var words = start
        let small = #"(?:cubes|boxes|cuboids|packets|bricks|blocks|cartons)"#, side = #"(?:(?:each |all )?(?:with |of |has |have |having )*(?:an? )?(?:side|edge)s?(?: lengths?)?(?: of)?(?: lengths?)? ?|(?:each |all )?(?:of |with )?length )"#, by = #" ?(?:\bby\b|×|x) ?"#
        let ask = #"\b(?:how many|\#(verb) (?:the )?(?:greatest |maximum |largest |total )?number of)(?: (?:of (?:these|the)|such|small|smaller|these|identical|whole|complete|centimetre))* \#(small)"#
        let triple = number + by + number + by + number
        // The small ones' size: right after them, or in a sentence of its own.
        var little: [GeometryWords.Measure] = []
        func measures(_ found: [String], _ from: Int, _ count: Int) -> [GeometryWords.Measure] {
            var all = (0..<count).compactMap { GeometryWords.measure(found[(from + 4 * $0)...(from + 4 * $0 + 3)]) }
            if let last = all.last?.unit { for index in all.indices where all[index].unit == nil { all[index].unit = last } }
            return all
        }
        // (One of them on its own is only the small one where it's what's counted: "into a box that measures…" isn't.)
        let counted = words.groups(ask.replacingOccurrences(of: small, with: "(cubes|boxes|cuboids|packets|bricks|blocks|cartons)"))?.last?.lowercased() ?? "cubes"
        let single = counted == "boxes" ? "box" : String(counted.dropLast())
        if let found = words.take(#"\b(?:small |identical |centimetre )*(?:\#(counted)|(?:each|a|the) (?:small )?\#(single))(?:,? (?:that |which )?(?:each )?(?:measures?|measuring|are|is|has|have|with|of|dimensions|size|by))* "# + triple) { little = measures(found, 1, 3) }
        else if let found = words.take(#"(?<=cubes)(?:,|(?: (?:each|that|which|are|have|has)))* ?\#(side)\#(number)"#) ?? words.take(#"\b(?:each|a|the) (?:small )?cube has (?:an? )?(?:side|edge)s?(?: lengths?)?(?: of)?(?: length)? \#(number)"#) ?? words.take(#"\b\#(number) (?=cubes\b)"#) { little = measures(found, 1, 1) }
        guard !little.isEmpty, let big = words.take(#"(?:(?:measures?|measuring|with|has|is|of|dimensions|size|internal|a|that|which|cuboid|in the shape of)\b ?)*"# + triple) else { return nil }
        if little.count == 1 { little = [little[0], little[0], little[0]] }
        let large = measures(big, 1, 3)
        guard large.count == 3, words.take(ask) != nil || words.take(ask.replacingOccurrences(of: " \(small)", with: "")) != nil,
              words.isUsedUp("\(small)|cube|box|cuboid|carton|container|crate|fit|fits|packed|pack|packs|fill|filled|placed|needed|put|can|will|could|into|inside|completely|exactly|be|that|he|she|small|closed|case|full|tightly|each"),
              let (known, unit, change) = GeometryUnits.together(large.enumerated().map { ("l\($0.offset)", $0.element) } + little.enumerated().map { ("s\($0.offset)", $0.element) }, wanted: nil) else { return nil }
        let l = (0..<3).compactMap { known["l\($0)"] }, s = (0..<3).compactMap { known["s\($0)"] }
        guard l.count == 3, s.count == 3 else { return nil }
        // How many along each edge; the small ones turned whichever way fills it, if one does.
        var along: [Int]?, turned = s
        for order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
            let ratios = (0..<3).map { l[$0].size / s[order[$0]].size }
            if ratios.allSatisfy({ abs($0 - $0.rounded()) < 1e-9 && $0 >= 1 }) { along = ratios.map { Int($0.rounded()) }; turned = order.map { s[$0] }; break }
        }
        if along == nil, Set(s.map(\.size)).count == 1 { along = (0..<3).map { Int((l[$0].size / s[$0].size + 1e-9).rounded(.down)) } }
        guard let along, along.allSatisfy({ (1..<100_000).contains($0) }) else { return nil }
        let total = along.reduce(1, *)
        _ = unit
        let isWhole = (0..<3).allSatisfy { abs(l[$0].size - Double(along[$0]) * turned[$0].size) < 1e-9 }
        return Geometry.told("how many fit", [MathLine(.integer(total))], (change.map { [$0] } ?? []) + [
            Step("How many fit along each edge", isWhole ? "Divide each edge of the big box by the edge that lies along it." : "Divide each edge of the big box by the edge that lies along it. Only whole ones fit, so round down.", (0..<3).map { MathLine(.symbol("\(l[$0].inSum) ÷ \(turned[$0].inSum)"), abs(l[$0].size / turned[$0].size - Double(along[$0])) < 1e-9 ? .integer(along[$0]) : .symbol("\(GeometryValue.short(l[$0].size / turned[$0].size)), so \(along[$0])")) }),
            Step("Multiply them", "How many along, times how many across, times how many up.", [MathLine(.symbol(along.map(String.init).joined(separator: " × ")), .integer(total))])])
    }

    private static let clocks = ["s": 1.0, "sec": 1, "second": 1, "min": 60, "minute": 60, "hour": 3600, "h": 3600]

    /// "Water flows into the tank at a rate of 300 cm³ per second. How long does it take to fill?"
    private static func filled(_ start: GeometryWords) -> Problem? {
        // (How deep the pool itself is, told with its length and width: not how deep the water in it is.)
        var start = start
        start.change(#"(\d ?(?:mm|cm|m) long,? (?:and )?\d+(?:\.\d+)? ?(?:mm|cm|m) wide,? and \d+(?:\.\d+)? ?(?:mm|cm|m)) deep\b"#, to: "$1 high")
        guard start.has(#"\b(?:fill|filled|full)\b"#), !start.has(#"\b(?:leaks?|leaking|out of|half|quarter|third|already|%|deep|depth|level|empties|drains?)\b|\d+/\d+"#) else { return nil }
        var words = start
        // "A tap fills a tank … at a rate of 6 litres per minute": the tank, and the rate.
        words.change(#"\b(?:an? |the )?(?:tap|pump|hose|pipe) (?:fills|is used to fill|is filling) (an? [^.?]*?) at (?=an? )"#, to: "$1 is filled at ")
        guard let ask = words.take(#"\b(?:how (long|many (?:seconds|minutes|hours)) (?:does|will|would|did) it take(?: for)?(?: the (?:water|tap|pump|hose))?|\#(verb) (?:the )?(?:time|(?:number of) (seconds|minutes|hours))(?: (?:taken|it takes|it will take|it would take|needed))?)(?: to| for)?(?: completely)? ?(?:fill|(?:the |this )?[a-z]+ to (?:be (?:completely )?(?:filled|full)|fill))(?: up)?(?: (?:the|this) (?:empty )?[a-z]+)?(?: tank)?(?: completely| up| from empty)*"#) else { return nil }
        let flow = #"(?:(?<=[.|?] )|^|,? ?(?:and|which|that) | (?=(?:is|are|being) (?:being )?filled ))(?:the |it |an? |water |oil |sand |liquid |petrol |milk |juice |empty |(?:\#(solid)) |tank |container |pool |is |are |being |poured |pumped |flows |flowing |runs |filled |with |into |from |tap |hose |pipe |pours )*"#
        guard let rate = words.take(flow + #"(?:at )?(?:a |the )?(?:constant |steady |uniform )?(?:rate (?:of |is )?)?"# + number + #" ?(?:per|/|every|each|a) ?(second|minute|hour|min|sec|s|h)s?\b"#), let speed = GeometryWords.measure(rate[1...4]), let per = speed.unit, per.power == 3, let clock = clocks[rate[5].lowercased()] else { return nil }
        var said: String?
        if let found = words.take(#",? ?\b(?:give your answer )?in (seconds|minutes|hours)\b"#) { said = found[1].lowercased() }
        words.change(#"\b(?:the |this )?(?:\#(solid)|tank|container|pool|it) (?:is|was) (?:initially |completely )?empty\b\.?|\bempty\b"#, to: "")
        guard let volume = GeometryShapes.size(asking("volume", words)), let from = volume.unit, let same = GeometryUnits.changed(volume.value, from: from, to: per), let time = GeometryValue(same.value.exact / speed.value.exact), words.form.unit == nil else { return nil }
        var steps = volume.steps + (same.step.map { [$0] } ?? [])
        let name = clock == 1 ? "second" : (clock == 60 ? "minute" : "hour")
        steps.append(Step("Divide the volume by the rate", "It fills by \(Format.text(speed.value.written)) \(per.text) every \(name).", [line("\(same.value.inSum) ÷ \(speed.value.inSum)", time, name + "s")]))
        var value = time, unit = name + "s"
        var wanted = (ask[1].lowercased().replacingOccurrences(of: "many ", with: "") + ask[2].lowercased()).replacingOccurrences(of: "long", with: "")
        guard said == nil || wanted.isEmpty || said == wanted else { return nil }
        if wanted.isEmpty, let said { wanted = said }
        if !wanted.isEmpty, wanted != unit, let to = clocks[String(wanted.dropLast())] {
            let factor: Expr = clock > to ? .integer(Int(clock / to)) : .one / .integer(Int(to / clock))
            guard let new = GeometryValue(time.exact * factor) else { return nil }
            steps.append(Step("Change \(unit) to \(wanted)", "", [line("\(time.inSum) \(clock > to ? "×" : "÷") \(Int(max(clock / to, to / clock)))", new, wanted)]))
            (value, unit) = (new, wanted)
        }
        return words.problem("time to fill it", value, unit: nil, suffix: unit, steps: steps)
    }

    /// The rest of a question with the shape's volume asked for: there already, or put at the end.
    private static func asking(_ what: String, _ words: GeometryWords) -> String {
        let materials = #"\b(?:solid|metal|wooden|wood|steel|iron|gold|silver|plastic|glass|lead|copper|aluminium|concrete|brass|stone|ice|wax|clay) (?=(?:solid |metal )?(?:\#(solid))\b)"#
        let rest = words.rest.replacingOccurrences(of: materials, with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: "|", with: " ").replacingOccurrences(of: #"\s+([.,?])"#, with: "$1", options: .regularExpression).replacingOccurrences(of: #"[.,?](?: ?[.,?])+"#, with: ".", options: .regularExpression)
        return words.has(#"\b\#(verb) (?:the |its )?\#(what)\b"#) ? rest : rest + " Work out its \(what)."
    }

    /// "The density of the metal is 8 g/cm³. Work out the mass of the cube."
    private static func weighed(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bdensity\b"#), !start.has(#"\b(?:each|two|three|hole|hollow|joined|melted|per cent|cost|price|carry|float|sink)\b|[£$%]"#) else { return nil }
        var words = start
        let thing = #"(?:the |this |its |it|a )?(?:[a-z]+ ){0,1}?(?:[a-z]+)?"#
        // The unit the mass is wanted in.
        var wanted: String?
        if let found = words.take(#",? ?\b(?:give your answer )?in (kilograms|kg|grams|g)\b(?!/)"#) { wanted = found[1].lowercased().hasPrefix("k") ? "kg" : "g" }
        guard let ask = words.take(#"\b\#(verb) (?:the |its )?(?:total )?(mass|weight|density)(?: of (?:the |this )(?:[a-z]+ ){0,2}?(?:\#(solid)|solid|block|bar|ball|rod|metal|statue|shape|object|brick|candle|it))?"#) else { return nil }
        let grams = #"(\d+(?:\.\d+)?) ?(kg|g|kilograms?|grams?)"#
        guard ask[1].lowercased() != "density" else { return nil }
        guard let found = words.take(#"(?:,? ?\b(?:and|which|that|it) )?(?:(?:is )?made (?:from|of|out of) (?:an? )?(?:[a-z]+ )?(?:(?:with|which has|that has|of) )?)?\b(?:(?:iron|steel|gold|silver|lead|copper|aluminium|brass|wood|ice|glass|concrete|plastic|oak|pine) (?=has))?(?:the |its |has |have |with |of |an? )*density(?: of (?:\#(thing)))?(?: is| of| =|:)* ?\#(grams) ?(?:/|per) ?(cm|m)\^3(?!\d|\.\d)"#), let density = Rational.parse(found[1]).flatMap({ GeometryValue(.number(.exact($0))) }) else { return nil }
        let heavy = found[2].lowercased().hasPrefix("k") ? "kg" : "g"
        guard let volume = GeometryShapes.size(asking("volume", words)), let from = volume.unit, let per = GeometryUnit(found[3], power: 3), let same = GeometryUnits.changed(volume.value, from: from, to: per), let mass = GeometryValue(same.value.exact * density.exact), words.form.unit == nil else { return nil }
        var steps = volume.steps + (same.step.map { [$0] } ?? [])
        steps.append(Step("Multiply by the density", "Every \(per.text) has a mass of \(Format.text(density.written)) \(heavy): mass = density × volume.", [line("\(density.inSum) × \(same.value.inSum)", mass, heavy)]))
        guard let wanted, wanted != heavy else { return words.problem("mass", mass, unit: nil, suffix: heavy, steps: steps) }
        guard let new = GeometryValue(wanted == "kg" ? mass.exact / .integer(1000) : mass.exact * .integer(1000)) else { return nil }
        steps.append(Step("Change \(heavy) to \(wanted)", "There are 1000 g in 1 kg.", [line("\(mass.inSum) \(wanted == "kg" ? "÷" : "×") 1000", new, wanted)]))
        return words.problem("mass", new, unit: nil, suffix: wanted, steps: steps)
    }

    /// "A square of side 4 cm is cut from each corner of a card 20 cm by 15 cm": what's left, or the open box it folds into.
    private static func corners(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bcorners?\b"#), start.has(#"\bsquares?\b"#), start.has(#"\b(?:cut|removed)\b"#) else { return nil }
        var words = start
        // (From a square sheet: as long as it's wide.)
        words.change(#"\bsquare (?:sheet|piece) of (?:metal|card|cardboard|paper|wood|plastic)(?: (?:of|with|has|is|a))* (?:sides?|side lengths?)(?: of)?(?: length)? (\d+(?:\.\d+)?) ?(mm|cm|m)\b"#, to: "rectangle $1 $2 by $1 $2")
        GeometryShapes.renamed(&words)
        words.change(#"\brectangle (?:sheet|piece) of (?:metal|card|cardboard|paper|wood)\b|\brectangle (?:of|made of|made from) (?:metal|card|cardboard|paper|wood|plastic)\b"#, to: "rectangle")
        guard let cut = words.take(#"\b(?:(?:(?:a|identical|four|4|the) )*squares? (?:of|with) (?:sides?|side lengths?)(?: of)?(?: length)? \#(number)(?: each)? (?:is|are) (?:cut|removed)(?: out| off| away)?|(?:cut|removed) (?!.))(?: from| at)? (each|every|all four|the four|one|a|the)(?: of (?:the|its))?(?: four)? corners?(?: of (?:it|the [a-z]+))?"#), let small = GeometryWords.measure(cut[1...4]),
              let big = words.take(#"\b(?:the |a )?(?:rectangle|sheet|card|piece of card|piece of metal|sheet of metal|sheet of card)\b(?:,| (?:is|has|with|of|measures|measuring|that|which|card|metal|paper|sides))* ?\#(number)(?: long)? (?:by|×|x|and) \#(number)(?: wide)?"#), var l = GeometryWords.measure(big[1...4]), let w = GeometryWords.measure(big[5...8]) else { return nil }
        if l.unit == nil { l.unit = w.unit }
        let many = ["one", "a", "the"].contains(cut[5].lowercased()) ? 1 : 4
        guard many == 4 || cut[0].range(of: #"\bcorner$|\bcorner of\b"#, options: [.regularExpression, .caseInsensitive]) != nil, [small, l, w].allSatisfy({ !$0.isAngle && $0.unit?.power ?? 1 == 1 && $0.value.size > 0 }), let (known, unit, change) = GeometryUnits.together([("l", l), ("w", w), ("s", small)], wanted: nil), let l = known["l"], let w = known["w"], let s = known["s"], 2 * s.size < min(l.size, w.size) else { return nil }
        var steps = change.map { [$0] } ?? []
        let rest = "rectangle|card|sheet|metal|paper|cardboard|piece|shape|then|sides?|folded|up|box|open|top|without|lid|into|make|form|made|an open|used|flaps|remaining|rest"
        if many == 4, words.has(#"\bfolded\b|\bbox\b"#) {
            guard words.take(#"\b\#(verb) (?:the )?(?:volume|capacity) of (?:the |this )?(?:open )?(?:box|cuboid|tray)"#) != nil, words.isUsedUp(rest), let a = GeometryValue(Simplify.run(l.exact - .two * s.exact)), let b = GeometryValue(Simplify.run(w.exact - .two * s.exact)), let value = GeometryValue(Simplify.run(.multiply([a.exact, b.exact, s.exact]))) else { return nil }
            steps += [Step("Find the base of the box", "A square's side comes off both ends.", [line("\(l.inSum) − 2 × \(s.inSum)", a, unit), line("\(w.inSum) − 2 × \(s.inSum)", b, unit)]),
                      Step("Find the volume", "The box is as high as the squares' side.", [line("\(a.inSum) × \(b.inSum) × \(s.inSum)", value, unit.map { $0 + "³" })])]
            return finish("volume of the box", words, value, unit.flatMap { GeometryUnit($0, power: 3) }, steps)
        }
        guard words.take(#"\b\#(verb) (?:the )?(?:total )?(?:remaining area|area (?:of (?:the )?)?(?:(?:remaining|shape|card|metal|paper|rectangle|sheet|piece|part) ?)*(?:(?:that|which) (?:is|was) )?(?:left|remaining|remains|left over)?(?: over)?)"#) != nil, words.isUsedUp(rest),
              let whole = GeometryValue(Simplify.run(l.exact * w.exact)), let off = GeometryValue(Simplify.run(.integer(many) * .power(s.exact, .two))), let value = GeometryValue(Simplify.run(whole.exact - off.exact)) else { return nil }
        let area = unit.flatMap { GeometryUnit($0, power: 2) }
        steps += [Step("Find the area of the whole rectangle", "Length × width.", [line("\(l.inSum) × \(w.inSum)", whole, area?.text)]), Step(many == 4 ? "Find the area of the four squares" : "Find the area of the square", "Side × side\(many == 4 ? " for one of them, then four of those" : "").", [line((many == 4 ? "4 × " : "") + "\(s.inSum)²", off, area?.text)]),
                  Step("Take it away", "", [line("\(whole.inSum) − \(off.inSum)", value, area?.text)])]
        return finish("area that is left", words, value, area, steps)
    }

    /// "A tank 80 cm by 50 cm by 40 cm is half full of water. How many litres are in it?": part of what it holds.
    private static func partFull(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bfull\b"#), !start.has(#"\b(?:poured|added|rate|per|minutes?|seconds?|depth|deep|empty|more|fill|remaining)\b"#) else { return nil }
        var words = start
        let parts: [String: GeometryExact] = ["half": GeometryExact(1) / GeometryExact(2), "a third": GeometryExact(1) / GeometryExact(3), "one third": GeometryExact(1) / GeometryExact(3), "two thirds": GeometryExact(2) / GeometryExact(3), "a quarter": GeometryExact(1) / GeometryExact(4), "one quarter": GeometryExact(1) / GeometryExact(4), "three quarters": GeometryExact(3) / GeometryExact(4)]
        guard let found = words.take(#"(?:,? ?\b(?:and |which |that |it |the [a-z]+ )*is )(?:(half|a third|one[- ]third|two[- ]thirds|a quarter|one[- ]quarter|three[- ]quarters)|(\d+) ?/ ?(\d+)|(\d+(?:\.\d+)?) ?%) full(?: of (?:water|oil|liquid|sand|petrol))?"#) else { return nil }
        let part: GeometryExact? = !found[1].isEmpty ? parts[found[1].lowercased().replacingOccurrences(of: "-", with: " ")] : (!found[2].isEmpty ? GeometryExact.parse(found[2]).flatMap { top in GeometryExact.parse(found[3]).flatMap { $0.numerator == 0 ? nil : top / $0 } } : GeometryExact.parse(found[4]).map { $0 / GeometryExact(100) })
        guard let part, part.double > 0, part.double < 1 else { return nil }
        if let ask = words.take(#"\bhow (many (litres|ml)|much) (?:of )?(?:water|oil|liquid|sand|petrol)? ?(?:is|are) (?:there )?(?:in|inside) (?:it|the [a-z]+)"#) { if !ask[2].isEmpty { guard words.form.unit == nil else { return nil }; words.form.unit = GeometryUnit(ask[2]) } }
        else if words.take(#"\b\#(verb) (?:the )?volume of (?:the )?(?:water|oil|liquid|sand|petrol)(?: (?:in|inside) (?:it|the [a-z]+))?"#) == nil { return nil }
        let shape = words.rest.replacingOccurrences(of: "|", with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .,?"))
        guard shape.contains(where: \.isNumber), let whole = GeometryShapes.size(shape + ". Work out the volume."), let value = GeometryValue(Simplify.run(whole.value.exact * part.expr)) else { return nil }
        return finish("volume of the water", words, value, whole.unit, whole.steps + [Step("Take the part that's full", "", [line("\(Format.text(part.expr)) × \(whole.value.inSum)", value, whole.unit?.text)])])
    }

    /// "A clock has a minute hand 10 cm long. How far does the tip travel in 15 minutes?": part of a circle.
    private static func hand(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\b(?:minute|hour) hand\b"#), start.has(#"\b(?:tip|end|point)\b"#), !(start.has(#"\bminute hand\b"#) && start.has(#"\bhour hand\b"#)), !start.has(#"\b(?:angle|from|area|speed|half|quarter)\b"#) else { return nil }
        var words = start
        let isMinute = words.has(#"\bminute hand\b"#), hand = #"(?:minute|hour) hand(?: (?:of|on) (?:the |a |this )?clock)?"#
        guard let ask = words.take(#"\b(?:how far (?:does|will|has|did)|\#(verb) (?:the )?(?:total )?distance) (?:the )?(?:tip|end|point) (?:of the \#(hand) )?(?:has |will |does )?(?:travels?|moves?|moved|travelled|goes|go)(?: by)?(?: the (?:tip|end|point) of the \#(hand))?"#) ?? words.take(#"\b\#(verb) (?:the )?(?:total )?distance (?:moved|travelled) by (?:the )?(?:tip|end|point) of (?:the |its )?(?:\#(hand)|hand)"#),
              !ask.isEmpty, let time = words.take(#"\b(?:in|during|over|after|every) (?:(\d+(?:\.\d+)?|one|an) )?(minute|hour)s?\b"#),
              let found = words.take(#"\b(?:the |a |has |with |clock |and )*\#(hand)(?: (?:is|of|has|length|a|which|that))* ?\#(number)(?: long| in length)?"#), let measure = GeometryWords.measure(found[1...4]), !measure.isAngle, measure.unit?.power ?? 1 == 1, measure.value.size > 0,
              words.isUsedUp("clock"), let many = ["one", "an", ""].contains(time[1].lowercased()) ? GeometryExact(1) : GeometryExact.parse(time[1]) else { return nil }
        // How much of the way round it goes: once an hour, or once in twelve.
        let part = many / GeometryExact((time[2].lowercased() == "hour" ? 1 : 60) * (isMinute ? 1 : 12)), unit = measure.unit
        guard part.numerator > 0, let round = GeometryValue(Simplify.run(.multiply([.two, .pi, measure.value.exact]))), let value = GeometryValue(Simplify.run(round.exact * part.expr)) else { return nil }
        let shown = Format.text(part.expr)
        return finish("distance the tip travels", words, value, unit, [Step("Find how much of a turn it makes", isMinute ? "The minute hand goes round once in 60 minutes." : "The hour hand goes round once in 12 hours.", [MathLine(.symbol("part of a turn"), part.expr)]),
                                                                   Step("Find the distance once round", "2 × π × radius: the hand is the radius.", [line("2 × π × \(measure.value.inSum)", round, unit?.text)]), Step("Take that part of it", "", [line("\(round.inSum) × \(shown)", value, unit?.text)])])
    }

    /// "A wheel has diameter 70 cm. How many complete revolutions does it make travelling 1 km?"
    private static func turns(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bwheels?\b|\broller\b|\btyre\b|\bhoop\b"#), start.has(#"\b(?:revolutions?|turns?|rotations?|rotates?|times)\b"#), !start.has(#"\b(?:both|two|front|back|per|speed|seconds?|minutes?|hours?|each)\b"#) else { return nil }
        var words = start
        let circle = #"(?:wheel|roller|tyre|hoop)"#
        // The wheel's own size, from how far it goes in so many turns.
        if let ask = words.take(#"\b\#(verb) (?:the )?(?:length of )?(?:the |its )?(radius|diameter|circumference)(?: of (?:the |this )?\#(circle))?"#) {
            guard let count = words.take(#"\b(?:turns|makes|rotates|completes|does|made|turned|rotated|completed|in|after|exactly|for|with)(?: exactly| through)? (\d+) ?(?:(?:complete|full|whole) )?(?:revolutions?|turns?|rotations?|times)"#), let many = Int(count[1]), many > 0,
                  let far = words.take(#"(?:\b(?:to travel|to go|to roll|to cover|to move|in travelling|travel|roll|travels|travelled|rolls|rolled|goes|moves|moved|covers|covered|travelling|rolling|when it|and|a|distance|of)\b ?)+\#(number)"#), let distance = GeometryWords.measure(far[1...4]), let unit = distance.unit, unit.power == 1, distance.value.size > 0,
                  words.isUsedUp("\(circle)|bicycle|bike|car|cart|travels|rolls|along|straight|road|ground|goes|moves|when|after|if|he|she|circular"), let around = GeometryValue(Simplify.run(distance.value.exact / .integer(many))) else { return nil }
            var steps = [Step("Find how far it goes in one turn", "That's the circumference.", [line("\(distance.value.inSum) ÷ \(many)", around, unit.text)])]
            let what = ask[1].lowercased()
            if what == "circumference" { return finish("circumference of the wheel", words, around, unit, steps) }
            guard let value = GeometryValue(Simplify.run(around.exact / (what == "radius" ? .two * .pi : .pi))) else { return nil }
            steps.append(Step("Find the \(what)", what == "radius" ? "The circumference is 2 × π × radius." : "The circumference is π × diameter.", [line("\(around.inSum) ÷ \(what == "radius" ? "(2 × π)" : "π")", value, unit.text)]))
            return finish("\(what) of the wheel", words, value, unit, steps)
        }
        guard let found = words.take(#"\b(?:an? |the |his |her |my )?(?:(?:bicycle|bike|car|cart|trundle|circular) )?(?:\#(circle))(?:s)?(?: of (?:an? |the |his |her )?(?:bicycle|bike|car|cart|trolley))?(?: has| have| with| of| is)*(?: an?| the)? (radius|diameter|circumference)(?: of| is| =)* ?\#(number)"#) ?? words.take(#"\b(?:the )?(radius|diameter|circumference) of (?:an? |the |his |her |my |each )?(?:(?:bicycle|bike|car|cart|trundle|circular) )?(?:\#(circle))(?: of (?:an? |the |his |her )?(?:bicycle|bike|car|cart|trolley))?(?: is| =)+ ?\#(number)"#), let across = GeometryWords.measure(found[2...5]), across.unit?.power == 1 else { return nil }
        let full = #"((?:complete|full|whole) )?(?:revolutions?|turns?|rotations?|times)"#, travel = #"(?:to )?(?:travels?|travelling|travelled|rolls?|rolling|goes|going|moves?|moving|cycles?|cycling|covers?|covering|in|over|when|if|for|it|the|bicycle|bike|car|cart|wheel|and|is|has|a|distance|of|along|straight|road|ground|while|on)"#
        var steps: [Step] = [], value: GeometryValue?
        let isAround = found[1].lowercased() == "circumference"
        guard let around = isAround ? across.value : GeometryValue((found[1].lowercased() == "radius" ? .multiply([.integer(2), .pi]) : .pi) * across.value.exact), let unit = across.unit else { return nil }
        if !isAround { steps.append(Step("Find the circumference", "The wheel rolls its own circumference in one turn: \(found[1].lowercased() == "radius" ? "2 × π × radius" : "π × diameter").", [line(found[1].lowercased() == "radius" ? "2 × π × \(across.value.inSum)" : "π × \(across.value.inSum)", around, unit.text)])) }
        if let ask = words.take(#"\b(?:how many|\#(verb) (?:the )?number of) "# + full + #"(?: (?:does|will|would|did|that))?(?: (?:the|it|each))?(?: \#(circle))?(?: will| would)?(?: (?:makes?|turns?|rotates?|completes?|do)\b)?(?: round)?"#) {
            guard let far = words.take("(?:\(travel) )*" + number), let distance = GeometryWords.measure(far[1...4]), let from = distance.unit, from.power == 1, let same = GeometryUnits.changed(distance.value, from: from, to: unit), let times = GeometryValue(same.value.exact / around.exact),
                  words.takeAll("\\b\(travel)\\b").count >= 0, words.isUsedUp("wheel|roller|s"), words.form.unit == nil else { return nil }
            if let step = same.step { steps.append(step) }
            steps.append(Step("Divide the distance by the circumference", "Each turn covers one circumference.", [line("\(same.value.inSum) ÷ \(around.inSum)", times, nil)]))
            value = times
            if !ask[1].isEmpty {
                let whole = Int((times.size + 1e-9).rounded(.down))
                steps.append(Step("Only complete ones count", "So round down.", [MathLine(.integer(whole))]).hinted("Round down to a whole number", "Only complete turns count."))
                return Geometry.told("complete revolutions", [MathLine(.integer(whole))], steps)
            }
            guard let value else { return nil }
            return words.problem("number of revolutions", value, unit: nil, steps: steps)
        }
        guard words.take(#"\b(?:how far (?:does |will |would |did |has )?(?:the |it)?(?: ?(?:\#(circle)|bicycle|bike|car|cart))?(?: (?:travel|roll|go|move))?(?:led|ed|s|es)?|\#(verb) (?:the )?(?:total )?distance (?:travelled|the (?:\#(circle)|bicycle|bike|car|cart) travels|it travels|rolled|covered)(?: by the (?:\#(circle)|bicycle|bike|car|cart))?)"#) != nil,
              let ask = words.take(#"(?:\b\#(travel) |\b(?:makes?|turns?|rotates?|completes?|does|after|exactly) )*(\d+) (?:(?:complete|full|whole) )?(?:revolutions?|turns?|rotations?|times)"#), let count = Int(ask[1]), count > 0,
              let far = GeometryValue(around.exact * .integer(count)), words.takeAll("\\b\(travel)\\b").count >= 0, words.isUsedUp("wheel|roller") else { return nil }
        steps.append(Step("Multiply by the number of turns", "Each turn covers one circumference.", [line("\(count) × \(around.inSum)", far, unit.text)]))
        return finish("distance travelled", words, far, unit, steps)
    }

    /// "O is the centre of a circle of radius 10 cm. A chord is 12 cm long. How far is it from the centre?": two radii and the
    /// chord make an isosceles triangle.
    private static func chord(_ start: GeometryWords) -> Problem? {
        guard start.has(#"\bchord\b"#), start.has(#"\bcircle\b"#), !start.has(#"\b(?:tangent|two chords|parallel|circumference|segment|sector|arc)\b"#) else { return nil }
        var words = start
        let name = #"(?: (?-i:[A-Z]{2})(?![A-Za-z]))?"#, centre = #"(?:the )?(?:centre(?: of the circle)?(?:,? (?-i:O)(?![A-Za-z]),?)?|(?-i:O)(?![A-Za-z]))"#, chord = #"(?:the |this |a |its )?chord\#(name)"#
        // "AB is a chord of a circle, centre O. AB = 24 cm": the chord by its letters.
        if let found = words.groups(#"(?<![A-Za-z])(?:the line )?((?-i:[A-Z]{2})) is a chord (?:of|in) (?=(?:a|the) circle)"#) {
            words.change(NSRegularExpression.escapedPattern(for: found[0]), to: "in ")
            words.change(#"\b(?:the )?(?:chord |length (?:of )?)?(?-i:\#(found[1]))(?![A-Za-z])"#, to: "the chord")
            words.change(#"\b\#(verb) the chord\b"#, to: "work out the length of the chord")
            // "OP = 9 cm and angle POQ = 80°": its ends are on the circle.
            let ends = Array(found[1]).map(String.init)
            if words.has(#"(?-i:\bO\b)"#), ends.count == 2, !ends.contains("O") {
                words.change(#"\b(?:radius )?(?-i:O[\#(found[1])]|[\#(found[1])]O)(?= ?(?:=|is))"#, to: "radius")
                words.change(#"\bangle (?-i:\#(ends[0])O\#(ends[1])|\#(ends[1])O\#(ends[0]))(?: is| =)* ?(\d+(?:\.\d+)?) ?°"#, to: "the chord subtends an angle of $1° at the centre")
            }
        }
        var target = ""
        if words.take(#"\b\#(verb) (?:the )?(?:exact )?length of \#(chord)|\bhow long is \#(chord)"#) != nil { target = "chord" }
        else if words.take(#"\b(?:\#(verb) (?:the )?(?:shortest |perpendicular )*distance (?:of |from |between )(?:\#(chord) (?:from|to|and) \#(centre)|\#(centre) (?:to|from|and) \#(chord))|how far (?:is )?(?:\#(chord)|it) (?:is )?from \#(centre))"#) != nil { target = "distance" }
        else if words.take(#"\b\#(verb) (?:the )?(?:size of )?(?:the )?angle (?:that )?(?:\#(chord)|it) subtends at \#(centre)|\b\#(verb) (?:the )?(?:size of )?(?:the )?angle subtended (?:at \#(centre) by \#(chord)|by \#(chord) at \#(centre))"#) != nil { target = "angle" }
        else if let found = words.take(#"\b\#(verb) (?:the )?(?:length of )?(?:the )?(radius|diameter)(?: of (?:the |this )?circle)?"#) { target = found[1].lowercased() }
        let wantsRound = target == "radius" || target == "diameter"
        let round = wantsRound ? nil : words.take(#"\b(?:the |a |its |has |with |of |and )*(radius|diameter)(?: of the circle)?(?: is| of| =)* ?\#(number)"#)
        guard !target.isEmpty, let across = wantsRound ? .some(nil) : round.flatMap({ GeometryWords.measure($0[2...5]) }).map({ $0 }) else { return nil }
        var long: GeometryWords.Measure?, angle: GeometryExact?, far: GeometryWords.Measure?
        // (How far away it is first: "from O to the chord is 5 cm" isn't its length.)
        if let found = words.take(#"\b(?:the )?(?:shortest |perpendicular )*distance (?:of |from )?\#(chord) (?:from|to) \#(centre) (?:is|=) \#(number)"#) ?? words.take(#"\b(?:the )?(?:shortest |perpendicular )*distance from \#(centre) to \#(chord) (?:is|=) \#(number)"#) { far = GeometryWords.measure(found[1...4]) }
        if let found = words.take(#"(?:\b(?:the )?length of )?\b\#(chord)(?:,| ?=|(?: (?:of|is|has|length|in|the|circle|with|that|which|a)))* ?\#(number)(?! (?:away )?from)(?: long| in length)?"#) { long = GeometryWords.measure(found[1...4]) }
        if let found = words.take(#"\b(?:\#(chord) (?:which |that )?subtends (?:an )?angle(?: of)? |(?:an )?angle subtended (?:by \#(chord) )?at \#(centre)(?: by \#(chord))? is )(\d+(?:\.\d+)?) ?°(?: at \#(centre))?"#) { angle = GeometryExact.parse(found[1]) }
        if let found = words.take(#"(?:\b(?:(?:and|which|that|it|the) )*(?:(?:shortest |perpendicular )*distance (?:of |from )?\#(chord) (?:from|to) \#(centre) is|(?:\#(chord) )?(?:is|lies)) (?:at a distance of )?)?(?:\b\#(chord) )?\#(number)(?: away)? from \#(centre)"#) { guard far == nil else { return nil }; far = GeometryWords.measure(found[1...4]) }
        _ = words.takeAll(#",? ?(?:with )?\#(centre)(?: is the centre of)?(?: a| the)?(?= circle| ?[.,|]|$)|(?-i:\bO\b) is the centre of"#)
        // The circle's own size from the chord's half and its distance from the centre.
        if wantsRound {
            guard let long, let far, angle == nil, words.isUsedUp("circle|chord|drawn|inside|(?-i:[A-Z]{2})"), let (known, unit, change) = GeometryUnits.together([("c", long), ("d", far)], wanted: words.form.unit), let c = known["c"], let d = known["d"],
                  words.form.unit == nil || words.form.unit?.name == unit, let half = GeometryValue(c.exact / .two), let r = GeometryValue(.power(Simplify.run(.power(half.exact, .two) + .power(d.exact, .two)), .half)) else { return nil }
            var steps = (change.map { [$0] } ?? []) + [Step("Halve the chord", "The line from the centre at right angles to a chord cuts it in half. With a radius it makes a right-angled triangle.", [line("\(c.inSum) ÷ 2", half, unit)]),
                                                       Step("Use Pythagoras' theorem", "The radius is the hypotenuse.", [line("√(\(half.inSum)² + \(d.inSum)²)", r, unit)])]
            guard target == "diameter" else { return words.problem("radius of the circle", r, unit: unit.flatMap { GeometryUnit($0) }, steps: steps) }
            guard let whole = GeometryValue(Simplify.run(.two * r.exact)) else { return nil }
            steps.append(Step("Double it for the diameter", "", [line("2 × \(r.isNeat ? r.inSum : GeometryValue.short(r.size))", whole, unit)]))
            return words.problem("diameter of the circle", whole, unit: unit.flatMap { GeometryUnit($0) }, steps: steps)
        }
        guard let across, let round else { return nil }
        guard [long != nil, angle != nil, far != nil].filter({ $0 }).count == 1, words.isUsedUp("circle|chord|drawn|inside|(?-i:[A-Z]{2})"),
              let (known, unit, change) = GeometryUnits.together([("r", across)] + (long.map { [("c", $0)] } ?? []) + (far.map { [("d", $0)] } ?? []), wanted: words.form.unit), var r = known["r"] else { return nil }
        var steps = change.map { [$0] } ?? []
        if round[1].lowercased() == "diameter" { guard let half = GeometryValue(r.exact / .two) else { return nil }; steps.append(Step("Halve the diameter for the radius", "", [line("\(r.inSum) ÷ 2", half, unit)])); r = half }
        let why = "The line from the centre at right angles to a chord cuts it in half. With a radius it makes a right-angled triangle."
        func root(_ expr: Expr) -> GeometryValue? { GeometryValue(.power(Simplify.run(expr), .half)) }
        var value: GeometryValue?
        if let c = known["c"], let half = GeometryValue(c.exact / .two), half.size < r.size {
            steps.append(Step("Halve the chord", why, [line("\(c.inSum) ÷ 2", half, unit)]))
            if target == "distance" { value = root(.power(r.exact, .two) - .power(half.exact, .two)); if let value { steps.append(Step("Use Pythagoras' theorem", "The radius is the hypotenuse.", [line("√(\(r.inSum)² − \(half.inSum)²)", value, unit)])) } }
            if target == "angle" { value = GeometryValue(.two * .function(.asin, half.exact / r.exact)); if let value { steps.append(Step("Find half the angle, then double it", "The sine of half the angle is half the chord over the radius.", [line("2 × sin⁻¹(\(half.inSum) ÷ \(r.inSum))", value, "°")])) } }
        } else if let d = known["d"], d.size < r.size, target != "distance" {
            guard let half = root(.power(r.exact, .two) - .power(d.exact, .two)) else { return nil }
            if target == "chord" {
                steps.append(Step("Use Pythagoras' theorem for half the chord", why, [line("√(\(r.inSum)² − \(d.inSum)²)", half, unit)]))
                value = GeometryValue(.two * half.exact)
                if let value { steps.append(Step("Double it", "That was only half of the chord.", [line("2 × \(half.isNeat ? half.inSum : GeometryValue.short(half.size))", value, unit)])) }
            } else { value = GeometryValue(.two * .function(.acos, d.exact / r.exact)); if let value { steps.append(Step("Find half the angle, then double it", why, [line("2 × cos⁻¹(\(d.inSum) ÷ \(r.inSum))", value, "°")])) } }
        } else if let angle, angle.double > 0, angle.double < 180, target != "angle" {
            let half = angle / GeometryExact(2), text = Format.text(GeometryValue(half.expr)?.written ?? half.expr)
            value = target == "chord" ? GeometryValue(.multiply([.two, r.exact, .function(.sin, half.expr)])) : GeometryValue(r.exact * .function(.cos, half.expr))
            if let value { steps.append(Step("Split the triangle in half", why + " Its angle at the centre is \(text)°.", [line(target == "chord" ? "2 × \(r.inSum) × sin \(text)°" : "\(r.inSum) × cos \(text)°", value, unit)])) }
        }
        guard let value else { return nil }
        guard target != "angle" || words.form.unit == nil, words.form.unit == nil || words.form.unit?.name == unit else { return nil }
        return words.problem(["chord": "length of the chord", "distance": "distance from the centre to the chord", "angle": "angle at the centre"][target] ?? "", value, unit: target == "angle" ? nil : unit.flatMap { GeometryUnit($0) }, suffix: target == "angle" ? "°" : nil, steps: steps)
    }

    /// "A pizza of diameter 30 cm is cut into 8 equal slices. Work out the area of one slice."
    private static func slices(_ start: GeometryWords) -> Problem? {
        var words = start
        guard let ask = words.take(#"\b\#(verb) (?:the )?area of (?:the top of )?(?:one|each|a|1|a single) (slice|piece|sector|part)(?: of (?:the )?(?:pizza|cake|pie|circle))?"#),
              let found = words.take(#"(?:,? ?(?:and|which|it|the (?:pizza|cake|pie|circle)))?(?: (?:is|are|has been|was))? ?\b(?:cut|divided|split|sliced) into (\d+|two|three|four|five|six|eight|ten|twelve) (?:equal(?:[- ]sized)?|identical|congruent) (?:slices|pieces|sectors|parts)"#) else { return nil }
        let names = ["two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "eight": 8, "ten": 10, "twelve": 12]
        guard let count = Int(found[1]) ?? names[found[1].lowercased()], count > 1 else { return nil }
        words.change(#"\b(?:pizza|cake|pie)\b"#, to: "circle")
        words.change(#"\bcircular circle\b"#, to: "circle")
        guard words.has(#"\bcircle\b"#), let whole = GeometryShapes.size(asking("area", words)), let value = GeometryValue(whole.value.exact / .integer(count)) else { return nil }
        return finish("area of one \(ask[1].lowercased())", words, value, whole.unit, whole.steps + [Step("Share it between \(count)", "The \(count) are all the same size.", [line("\(whole.value.inSum) ÷ \(count)", value, whole.unit?.text)])])
    }
}
