import Foundation

/// What it costs to cover an area or go round an edge, and how many tins, bags or boxes it takes: "Turf costs £3.50 per square
/// metre", "One tin of paint covers 6 m²". The shape itself is given to `GeometryShapes`.
enum GeometryCosts {
    private static let verb = GeometryWords.verb
    private static let pack = "tin|can|tub|pot|bag|sack|box|packet|pack|roll|bottle|carton|tube"
    private static let stuff = #"(?: of (?:the |this |her |his )?(?:[a-z]+ )?[a-z]+)?"#

    /// "Tiles are 20 cm by 20 cm. A wall is 3 m by 2 m. How many tiles are needed?": as many as go along each way, where
    /// they fit exactly; then the boxes they come in, and what those cost.
    private static func tiles(_ start: GeometryWords) -> Problem? {
        let tile = #"(?:(?:square|rectangular|identical|paving|carpet|ceramic|wall|floor) )*(tile|slab|stone)"#, number = GeometryWords.quantity, money = #"£ ?(\d+(?:\.\d+)?)|(\d+) ?p\b"#
        guard start.has(#"\b(?:tile|slab|stone)s?\b"#) else { return nil }
        var words = start
        var wantsCost = false, asked = "", sizes: [(String, GeometryWords.Measure)] = []
        let rest = #"(?: (?!\d)[a-z]+){0,10}(?= ?[.?,|]|$)"#
        if words.take(#"\b(?:\#(verb) (?:the )?(?:total |overall )?cost|how much (?:will|does|would|did) (?:it|the tiles|the slabs|he|she|they) (?:cost|pay|spend|have to pay))\#(rest)"#) != nil { wantsCost = true }
        else if let found = words.take(#"\b(?:how many|\#(verb) (?:the )?(?:minimum |least |smallest |total )?number of) (?:of these )?(?:\#(tile)s|(box|pack|packet)(?:es|s)(?: of (?:tiles|slabs))?)\#(rest)"#) { asked = (found[1] + found[2]).lowercased() }
        else { return nil }
        // What each one is like, and what there is to cover.
        func two(_ found: [String], _ names: (String, String)) -> Bool {
            guard var a = GeometryWords.measure(found[found.count - 8..<found.count - 4]), let b = GeometryWords.measure(found[(found.count - 4)...]) else { return false }
            if a.unit == nil { a.unit = b.unit }
            sizes += [(names.0, a), (names.1, b)]
            return true
        }
        let by = #" ?(?:\bby\b|×|x) ?"#, joined = #"(?:,|(?: (?:that|which|each|are|is|measure|measures|measuring|with|of|has|have|a|size|dimensions|in the shape of)))*"#
        if let found = words.take(#"\b(?:each |the |a |uses? |he |she |they |using |with )*\#(tile)s?\#(joined) ?\#(number)\#(by)\#(number)"#) { guard two(found, ("a", "b")) else { return nil } }
        else if let found = words.take(#"\b(?:each |the |a |uses? |he |she |they |using |with )*square (?:[a-z]+ )?(?:tile|slab|stone)s?(?:,|(?: (?:that|which|each|are|is|with|of|has|have|a|an|side|sides|length|lengths)))* ?\#(number)"#), let side = GeometryWords.measure(found[1...4]) { sizes += [("a", side), ("b", side)] }
        else { return nil }
        let place = #"(?:floor|wall|patio|room|kitchen|bathroom|yard|courtyard|terrace|path|area|rectangle|playground|hall)"#
        guard let big = words.take(#"\b(?:the |a |an |his |her )?(?:rectangular )?(?:(?:kitchen|bathroom|garden|shower|shop) )?\#(place)(?:,|(?: (?:that|which|is|measures|measuring|with|of|has|a|in the shape of|rectangle|length|long)))* ?\#(number)(?: long)?(?:\#(by)| and )\#(number)(?: wide| high)?"#), two(big, ("l", "w")) else { return nil }
        // How they're sold.
        var per: Int?, price: (pounds: Double, isBox: Bool)?
        if let found = words.take(#"\b(?:the )?(?:tiles|slabs|stones|they)(?: (?:are|come|only|sold|bought|can|be))* in (?:boxes|packs|packets) of (\d+)"#) ?? words.take(#"\b(?:there are |a box of |each box (?:has|contains|holds) |a box (?:has|contains|holds) )(\d+) (?:tiles|slabs)(?: in (?:each|a|every) (?:box|pack|packet))?"#) { per = Int(found[1]) }
        if let found = words.take(#"\b(?:each|a|one|every|the)? ?(box|pack|packet|tile|slab|stone)s?(?: of (?:tiles|slabs))? costs? (?:\#(money))(?: each| (?:a|per|for each) (box|pack|packet|tile|slab))?"#), let size = Double(found[2].isEmpty ? found[3] : found[2]) {
            price = (found[2].isEmpty ? size / 100 : size, (found[4].isEmpty ? found[1] : found[4]).lowercased().hasPrefix("box") || found[1].lowercased().hasPrefix("pack"))
        } else if per == nil, let found = words.take(#"\b(?:and |which |that |they )*(?:costs?|are) (?:\#(money)) each\b"#), let size = Double(found[1].isEmpty ? found[2] : found[1]) { price = (found[1].isEmpty ? size / 100 : size, false) }
        _ = words.takeAll(#"(?:(?<=[.|?,] )|^)(?:and |so )?(?:(?-i:[A-Z][a-z]+)|he|she|they|i|a tiler|a builder) (?:wants|want|needs|need|plans|has|is going|are going) to (?:tile|cover|pave|lay|buy)(?: (?!\d)[a-z]+){0,8}(?= ?[.|])"#)
        let boxes = ["box", "pack", "packet"].contains(asked)
        guard words.isUsedUp("tiles|slabs|stones|used|cover|be|they"), wantsCost == (price != nil), !boxes || per != nil, price?.isBox != true || per != nil, price?.isBox != false || per == nil, wantsCost || boxes || per == nil, !words.form.isRounded, words.form.unit == nil,
              let (known, unit, change) = GeometryUnits.together(sizes, wanted: nil), let a = known["a"]?.size, let b = known["b"]?.size, let l = known["l"]?.size, let w = known["w"]?.size, a > 0, b > 0 else { return nil }
        // Whichever way round fits both ways exactly; nothing said about cutting them.
        func fits(_ x: Double, _ y: Double) -> (Int, Int)? {
            let across = l / x, down = w / y
            guard abs(across - across.rounded()) < 1e-9, abs(down - down.rounded()) < 1e-9, across < 1e5, down < 1e5 else { return nil }
            return (Int(across.rounded()), Int(down.rounded()))
        }
        let isTurned = fits(a, b) == nil
        guard let (across, down) = fits(a, b) ?? fits(b, a), across > 0, down > 0 else { return nil }
        func plain(_ value: Double) -> String { GeometryValue.short(value) }
        let one = isTurned ? b : a, other = isTurned ? a : b, total = across * down
        _ = unit
        var steps = (change.map { [$0] } ?? []) + [Step("How many go along each way", "", [MathLine(.symbol("\(plain(l)) ÷ \(plain(one))"), .integer(across)), MathLine(.symbol("\(plain(w)) ÷ \(plain(other))"), .integer(down))]),
                                                   Step("Multiply them", "", [MathLine(.symbol("\(across) × \(down)"), .integer(total))])]
        let what = start.has(#"\bslabs?\b"#) ? "slabs" : (start.has(#"\btiles?\b"#) ? "tiles" : "stones")
        var count = total
        if let per {
            guard per > 0 else { return nil }
            count = (total + per - 1) / per
            steps.append(Step("How many boxes", total % per == 0 ? "" : "Only whole boxes can be bought, so round up.", [MathLine(.symbol("\(total) ÷ \(per)"), .symbol(total % per == 0 ? "\(count)" : "\(plain(Double(total) / Double(per))), so \(count)"))]))
        }
        guard let price else { return Geometry.told("\(per == nil ? what : "boxes") needed", [MathLine(.integer(count))], steps) }
        let cost = NumberWords.pounds(price.pounds * Double(count))
        steps.append(Step("Multiply by the price of one", "", [MathLine(.symbol("\(count) × \(NumberWords.pounds(price.pounds))"), .symbol(cost))]))
        return Geometry.told("total cost", [MathLine(.symbol(cost))], steps)
    }

    static func problem(_ given: GeometryWords) -> Problem? {
        // (Anything that changes the price or the area is another question.)
        guard given.has(#"£|\bcovers?\b|\d ?p\b|\b(?:tile|slab)s?\b"#), given.has(#"\b(?:per|each|every|covers?|for|costs?|needed|need|many)\b"#),
              !given.has(#"%|\b(?:except|half|not|only|discount|vat|sale|off|hours?|minutes?|labour|doors?|windows?|left|already|least|cheapest|better|offer|free|days?|people|saves?|more|less|than|enough money|budget|profit|sells?|sold for|both sides|four walls|walls|change|deposit|increase[sd]?|remaining|rest|afford|spends?|has £|volume|deep|depth|litres? per)\b"#) else { return nil }
        if let tiles = tiles(given) { return tiles }
        var words = given
        words.change(#"\bmetre\b"#, to: "m")
        // What's asked for: the cost, or how many.
        var wantsCost = false, asked = ""
        if words.take(#"\b(?:\#(verb) (?:the )?(?:total |overall )?(?:cost|price)|how much (?:will|does|would|did) (?:it|this|the [a-z]+) cost(?: in total| altogether)?|how much (?:will|does|would) (?:[a-z]+|(?:the|his|her) [a-z]+) (?:have to )?(?:pay|spend))(?: (?:of|to|for|in total|altogether|him|her|them)(?: (?!\d)[a-z]+){0,7})?(?= ?[.?,|]|$)"#) != nil { wantsCost = true }
        else if let found = words.take(#"\b(?:how many|\#(verb) (?:the )?(?:minimum |least |smallest |total )?number of) (?:full |whole |complete )?(?:(\#(pack))s|(litres))\#(stuff)(?: (?!\d)[a-z]+){0,10}(?= ?[.?,|]|$)"#) { asked = (found[1] + found[2]).lowercased() }
        else { return nil }
        // The price of each square metre, or each metre round the edge.
        let money = #"£ ?(\d+(?:\.\d+)?)|(\d+) ?p\b"#, per = #"(?:per|for (?:each|every|one|1|a)|(?:for )?each|every|a) (?:1 )?"#
        let to = #"(?: (?:to|for) (?!\d)[a-z]+(?: (?:the|a|an|it|his|her) ?(?:[a-z]+)?)?)?"#
        var rate: (pounds: Double, unit: GeometryUnit, said: String)?
        if let found = words.take(#"\b(?:(?:and|the|it|this|at|cost|price|a|an|new|of|is|are|will|would|can|be|bought|sold) )*(?:(?!\d)[a-z]+ ){0,3}?(?:costs?|is|are|at|of|for|price|priced at) (?:\#(money)) \#(per)(mm|cm|m|km)(\^2)?(?![\w^])\#(to)"#) {
            guard let size = Double(found[1].isEmpty ? found[2] : found[1]), let unit = GeometryUnit(found[3], power: found[4].isEmpty ? 1 : 2) else { return nil }
            rate = (found[1].isEmpty ? size / 100 : size, unit, NumberWords.pounds(found[1].isEmpty ? size / 100 : size))
        }
        // What one of them covers, and what one costs.
        var cover: (name: String, area: Double, unit: GeometryUnit, said: String)?, price: Double?, holds: Double?
        let one = #"(?:(?:and|the|if|a|an|one|1|each|every) )*(\#(pack)|litre)s?\#(stuff)"#
        if let found = words.take(#"\b\#(one) (?:covers|will cover|can cover|cover|is enough (?:for|to cover))(?: (?:an|area|of|about|up to|the))* ?(\d+(?:\.\d+)?) ?(mm|cm|m|km)\^2"#), let size = Double(found[2]), let unit = GeometryUnit(found[3], power: 2), size > 0 { cover = (found[1].lowercased(), size, unit, found[2]) }
        // "Paint is sold in tins that hold 5 litres."
        if cover?.name == "litre", let found = words.take(#"\b(?:(?:the )?(?:[a-z]+ )?(?:is|are|comes?|sold|bought|only|can|be|in) )*(\d+(?:\.\d+)?)[- ]litres? (\#(pack))s"#) ?? words.take(#"\b(?:(?:the )?(?:[a-z]+ )?(?:is|are|comes?|sold|bought|only|can|be|in) )*(\#(pack))s (?:of|that hold|containing|holding|which hold|that contain|each containing|each holding) (\d+(?:\.\d+)?) litres(?: each)?"#).map({ [$0[0], $0[2], $0[1]] }) {
            holds = Double(found[1])
            guard let holds, holds > 0, asked.isEmpty || asked == found[2].lowercased() else { return nil }
        }
        if let found = words.take(#"\b\#(one) costs? (?:\#(money))(?: each)?"#) {
            guard cover != nil, found[1].lowercased() == cover?.name || (holds != nil && found[1].lowercased() != "litre"), let size = Double(found[2].isEmpty ? found[3] : found[2]) else { return nil }
            price = found[2].isEmpty ? size / 100 : size
        }
        guard (rate != nil) != (cover != nil), rate == nil || wantsCost, cover == nil || (wantsCost ? price != nil : price == nil) else { return nil }
        if cover != nil, !wantsCost { guard asked == "litres" ? cover?.name == "litre" && holds == nil : (cover?.name == asked || holds != nil) else { return nil } }
        var coats = 1
        if let found = words.take(#",? ?\b(?:(?:and|she|he|they|it|the|wants?|needs?|will|give|gives|to|with|using|needs|put|on|have|be) )*(two|three|2|3) coats(?: of (?:the )?[a-z]+)?(?: on (?:it|the [a-z]+))?"#) { coats = ["two", "2"].contains(found[1].lowercased()) ? 2 : 3 }
        // Who wants to do it, and with what, says nothing more.
        _ = words.takeAll(#"(?:(?<=[.|?,] )|^)(?:and |so )?(?:(?-i:[A-Z][a-z]+)|he|she|they|i|a [a-z]+(?:er|or)) (?:wants|want|needs|need|plans|decides|has|have|is going|are going|would like) to (?:paint|tile|carpet|turf|cover|seed|varnish|fence|grass|buy|lay|put)(?: (?!\d)[a-z]+){0,8}(?= ?[.|])"#)
        words.change(#"(?:(?<=[.|?] )|^)(?:(?-i:[A-Z][a-z]+)|he|she|an? [a-z]+) (?:has|owns) (?=an? )|(?:(?<=[.|?] )|^)here is (?=an? )"#, to: "")
        guard rate == nil || rate?.unit.power != 1 || !words.has(#"\bside\b(?! of)|\balong\b|\bedge\b"#) else { return nil }
        let shape = words.rest.replacingOccurrences(of: "|", with: " ").replacingOccurrences(of: #"\s+([.,?])"#, with: "$1", options: .regularExpression).replacingOccurrences(of: #"(?:[.,?] ?){2,}"#, with: ". ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .,?|"))
        guard shape.contains(where: \.isNumber), !shape.contains("£") else { return nil }
        let isEdge = rate?.unit.power == 1, what = isEdge ? "perimeter" : "area"
        guard let size = GeometryShapes.size(shape + ". Work out the \(what)."), let from = size.unit, let unit = rate?.unit ?? cover?.unit, let changed = GeometryUnits.changed(size.value, from: from, to: unit) else { return nil }
        var steps = size.steps + (changed.step.map { [$0] } ?? [])
        let area = changed.value.size, shown = changed.value.isNeat ? changed.value.inSum : GeometryValue.short(area)
        func plain(_ value: Double) -> String { GeometryValue.short(value) }
        if let rate {
            guard coats == 1 else { return nil }
            let cost = rate.pounds * area, pence = cost * 100
            guard !words.form.isRounded || abs(pence - pence.rounded()) < 1e-6 && words.form.nearestTens == nil, words.form.unit == nil else { return nil }
            steps.append(Step(isEdge ? "Multiply the length by the price of each \(rate.unit.text)" : "Multiply the area by the price of each \(rate.unit.text)", abs(pence - pence.rounded()) < 1e-6 ? "" : "Round to the nearest penny.", [MathLine(.symbol("\(shown) × \(rate.said)"), .symbol(NumberWords.pounds(cost)))]))
            return Geometry.told("total cost", [MathLine(.symbol(NumberWords.pounds(cost)))], steps)
        }
        guard let cover, words.form.unit == nil else { return nil }
        var needed = area
        if coats > 1 { needed *= Double(coats); steps.append(Step("Allow for every coat", "", [MathLine(.symbol("\(shown) × \(coats)"), .symbol(plain(needed)), suffix: unit.text)])) }
        let ratio = needed / cover.area
        if asked == "litres" {
            guard let value = GeometryValue(Simplify.run(changed.value.exact * .integer(coats) / (Rational.parse(cover.said).map { .number(.exact($0)) } ?? .one))) else { return nil }
            steps.append(Step("Divide by what one litre covers", "", [MathLine(.symbol("\(coats > 1 ? plain(needed) : shown) ÷ \(cover.said)"), value.isNeat ? value.written : .symbol(plain(ratio)), suffix: "litres")]))
            return words.problem("litres needed", value, unit: GeometryUnit("litres"), steps: steps)
        }
        guard !words.form.isRounded else { return nil }
        let name = holds == nil ? cover.name : (asked.isEmpty ? "tin" : asked)
        var many = ratio
        steps.append(Step("Divide by what one \(cover.name) covers", "", [MathLine(.symbol("\(coats > 1 ? plain(needed) : shown) ÷ \(cover.said)"), .symbol(plain(ratio)))]))
        if let holds { many = ratio / holds; steps.append(Step("Divide by the litres in one \(name)", "", [MathLine(.symbol("\(plain(ratio)) ÷ \(plain(holds))"), .symbol(plain(many)))])) }
        let whole = Int((many - 1e-9).rounded(.up))
        guard whole >= 1, whole < 1_000_000 else { return nil }
        if abs(many - many.rounded()) > 1e-9 { steps.append(Step("Round up", "Only whole ones can be bought, and one fewer isn't enough.", [MathLine(.symbol("\(name == "box" ? "boxes" : name + "s") needed"), .integer(whole))])) }
        guard wantsCost else { return Geometry.told("\(name == "box" ? "boxes" : name + "s") needed", [MathLine(.integer(whole))], steps) }
        guard let price else { return nil }
        steps.append(Step("Multiply by the price of one", "", [MathLine(.symbol("\(whole) × \(NumberWords.pounds(price))"), .symbol(NumberWords.pounds(price * Double(whole))))]))
        return Geometry.told("total cost", [MathLine(.symbol(NumberWords.pounds(price * Double(whole))))], steps)
    }
}
