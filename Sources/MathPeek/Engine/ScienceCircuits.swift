import Foundation

/// A circuit with more than one thing in it: what's in it and how many of each, whether they're one after another or side by side,
/// and then the current, the potential differences and the resistances that follow. "Three identical 1.5 V cells", "a 15 Ω resistor and
/// an identical resistor", "a lamp and a 4 Ω resistor in series".
extension Science.Question {
    private static let part = #"(?:lamps?|bulbs?|resistors?|thermistors?|ldrs?|motors?|heaters?|buzzers?|diodes?|leds?|components?)"#

    /// The things with a resistance named in the words: "lamp", "resistor".
    private var parts: Set<String> {
        Set(ScienceReading.matches("\\b(\(Self.part))\\b", small).map { found in
            let word = found[1].hasSuffix("s") ? String(found[1].dropLast()) : found[1]
            return word == "bulb" ? "lamp" : word
        })
    }

    /// Whether there's more than one thing in the circuit, so that a number told may not be about the one that's asked about.
    var isCircuit: Bool {
        guard has("\\b\(Self.part)\\b") else { return false }
        return parts.count >= 2 || all("resistance").count >= 2 || has("\\b(?:lamps|bulbs|resistors|thermistors|motors|heaters|buzzers|diodes|components)\\b|\\b(?:identical|another|second|other|each|both) (?:\\w+ )?\(Self.part)\\b")
    }

    func circuitry() -> Science.Working? {
        let whole = reading.amounts
        guard isCircuit || has(#"\bcells\b"#), whole.contains(where: { ["resistance", "voltage", "current"].contains($0.kind) }), ["resistance", "current", "voltage", "power"].contains(name),
              whole.allSatisfy({ ["resistance", "voltage", "current", "number"].contains($0.kind) }), all("voltage").count <= 1, all("current").count <= 1 else { return nil }
        guard isPlain(but: #"\bparallel\b|\btotal\b|\bcombined\b|\beach\b|\bidentical\b|\banother\b|\bboth\b|\bmore\b(?= )"#), !has(#"\bmore than\b|\bnew\b|\breplaced\b|\bremoved\b|\badded\b|\bswitch|\bshort[- ]circuit|\binternal\b|\bbrighter\b|\bthen\b|\bsecond circuit\b|\bvariable\b|\bmaximum\b|\bminimum\b|\bwhich\b"#) else { return nil }
        let isSeries = has(#"\bseries\b"#), isParallel = has(#"\bparallel\b"#)
        guard !(isSeries && isParallel) else { return nil }
        var changes: [String] = [], used: Set<Int> = [], lead: [Step] = []
        let ohm = Measure("Ω"), volt = Measure("V"), ampere = Measure("A")

        // The total told: it isn't one of those to add.
        func isTotal(_ a: Science.Amount) -> Bool { ScienceReading.has(#"\b(?:total|combined|overall|altogether|whole circuit|together)\b[^,;]*$"#, a.before) || ScienceReading.has(#"^ (?:in total|altogether|together|combined)\b"#, a.after) }
        let resistances = all("resistance"), totals = resistances.filter(isTotal), told = resistances.filter { !isTotal($0) }
        guard totals.count <= 1 else { return nil }
        /// How many there are of something: the number before it, or the one that counts what it belongs to.
        func count(_ amount: Science.Amount, _ nouns: String) -> Int? {
            guard let place = whole.firstIndex(where: { $0.place == amount.place }) else { return nil }
            for (index, number) in whole.enumerated() where number.kind == "number" && !used.contains(index) && number.value == number.value.rounded() && (2...12).contains(number.value) {
                let isBefore = index == place - 1 && ScienceReading.has("^ (?:identical |equal |similar |new )?$", number.after) && ScienceReading.has("^ (?:\\w+ )?\(nouns)\\b", amount.after)
                let isNamed = ScienceReading.has("^ (?:\\w+ ){0,2}\(nouns)\\b", number.after)
                if isBefore || isNamed { used.insert(index); return Int(number.value) }
            }
            return nil
        }
        // Cells one after another add up.
        var supply: Double?
        if let voltage = all("voltage").first {
            var size = size(voltage, in: volt, &changes)
            if has(#"\bcells\b|\bbatteries\b"#) {
                guard let many = count(voltage, "(?:cells|batteries)"), !isParallel || has(#"\bcells\b[^.]*\bin series\b"#) else { return nil }
                if !ScienceReading.has(#"\b(?:total|altogether|together|combined|battery)\b[^.]*$"#, voltage.before) {
                    let each = size
                    size = ScienceReading.tidy(size * Double(many))
                    lead.append(Step("Add up the cells", "In series, their potential differences add up.", [MathLine(.symbol("\(many) × \(Science.shown(each))"), Science.plain(size), suffix: "V")]))
                }
            }
            supply = size
        }
        // What there is with a resistance that's told, and how many of each.
        var sizes: [Double] = []
        if told.count == 1, let one = told.first {
            let size = size(one, in: ohm, &changes)
            var many = count(one, Self.part) ?? 1
            if many == 1, has("\\b(?:an|another) identical (?:\\w+ )?\(Self.part)|\\ban? (?:second )?\(Self.part) (?:identical to it|with the same resistance|of the same resistance)|\\banother \(one.written) ?(?:Ω|ohms?)\\b".lowercased()) { many = 2 }
            sizes = Array(repeating: size, count: many)
        } else if told.count > 1 {
            sizes = told.map { size($0, in: ohm, &changes) }
            // ("Three resistors of 2 Ω, 5 Ω and 8 Ω": as many as there are.)
            if let index = whole.firstIndex(where: { $0.kind == "number" && ScienceReading.has("^ (?:\\w+ )?\(Self.part)\\b", $0.after) }) { guard Int(whole[index].value) == sizes.count else { return nil }; used.insert(index) }
        }
        guard whole.indices.allSatisfy({ whole[$0].kind != "number" || used.contains($0) }) else { return nil }
        guard sizes.count >= 2 || has(#"\bcells\b"#) && sizes.count <= 1 || !isParallel else { return nil }
        // Something in it whose resistance isn't told. (A lamp and a resistor, with one resistance: which is it?)
        let isPlural = has(#"\b(?:lamps|bulbs|resistors|thermistors|motors|heaters|buzzers|diodes|components)\b"#) || has("\\b(?:identical|another|second|other) (?:\\w+ )?\(Self.part)\\b")
        let known = sizes.count, there = max(parts.subtracting(["component"]).count, isPlural ? 2 : 1), isAll = known > 0 && known >= there
        guard sizes.count <= 1 || isSeries || isParallel else { return nil }
        let ask = which + " " + reading.ask, theirs = #"\b(?:lamp|bulb|resistor|thermistor|ldr|motor|heater|buzzer|diode|led|component)\b"#
        let asksWhole = ScienceReading.has(#"\btotal\b|\bcombined\b|\boverall\b|\bcircuit\b|\bbattery\b|\bsupply\b|\bcells?\b|\bpower pack\b|\bsource\b|\bmains\b|\bdrawn\b|\btogether\b"#, ask), asksOther = ScienceReading.has(#"\b(?:other|second|unknown|missing|remaining|third|x|r)\b"#, reading.ask)
        let current = one("current").map { size($0, in: ampere, &changes) }

        // The one asked about, where its size is in the question or all are the same.
        func asked() -> Double? {
            if let own = told.first(where: { reading.ask.contains($0.shown.lowercased()) || reading.ask.contains($0.written + "ω") || reading.ask.contains($0.written + " ohm") }) { return size(own, in: ohm, &changes) }
            return Set(sizes).count == 1 && isAll ? sizes.first : nil
        }
        func total() -> Double? {
            if let whole = totals.first { return size(whole, in: ohm, &changes) }
            guard isAll, let first = sizes.first else { return nil }
            if sizes.count == 1 { return first }
            let sum = isSeries ? sizes.map(Science.typed).joined(separator: "+") : "1/(" + sizes.map { "1/" + Science.typed($0) }.joined(separator: "+") + ")"
            guard let expr = Parser.expression(sum), let value = expr.evaluate() else { return nil }
            lead.append(Step("Find the total resistance", isSeries ? "In series, the resistances add up." : "In parallel, 1 ÷ total = 1 ÷ each resistance, added together.", [MathLine(expr, Science.plain(ScienceReading.tidy(value)), suffix: "Ω")]))
            return ScienceReading.tidy(value)
        }
        func done(_ formula: String, _ why: String, _ sum: String, _ unit: Measure) -> Science.Working {
            .init(formula: formula, why: why, sum: sum, unit: unit, before: Science.unitSteps(changes) + lead)
        }
        let t = Science.typed
        switch name {
        case "resistance":
            // The one left, from the total.
            if asksOther || (!asksWhole && ScienceReading.has(theirs, ask) && known >= 1 && there > known) {
                guard isSeries, known == 1, there == 2 || totals.count == 1, let own = sizes.first, !has(#"\bthree\b|\bthird\b|\bfour\b"#) else { return nil }
                var whole = totals.first.map { size($0, in: ohm, &changes) }
                if whole == nil, let supply, let current, current > 0, let expr = Parser.expression("\(t(supply))/\(t(current))"), let value = expr.evaluate() {
                    whole = ScienceReading.tidy(value)
                    lead.append(Step("Find the total resistance", "Use resistance = potential difference ÷ current, for the whole circuit.", [MathLine(expr, Science.plain(value), suffix: "Ω")]))
                }
                guard let whole, whole > own, supply == nil || current != nil else { return nil }
                return done("other resistance = total resistance − the one that's known", "In series the resistances add up to the total. Use", "\(t(whole))-\(t(own))", ohm)
            }
            guard totals.isEmpty else { return nil }
            if sizes.isEmpty, let supply, let current, current > 0, asksWhole { return done("resistance = potential difference ÷ current", "For the whole circuit, use", "\(t(supply))/\(t(current))", ohm) }
            guard asksWhole || which == "total", supply == nil, current == nil, isAll, sizes.count >= 2 else { return nil }
            if isSeries { return done("total resistance = the resistances added together", "In series, use", sizes.map(t).joined(separator: "+"), ohm) }
            return done("1 ÷ total = 1 ÷ each resistance, added together", "In parallel, use", "1/(" + sizes.map { "1/" + t($0) }.joined(separator: "+") + ")", ohm)
        case "current":
            guard current == nil, let supply else { return nil }
            // Side by side, each has the whole potential difference to itself.
            if isParallel, !asksWhole {
                guard let own = asked() else { return nil }
                return done("current = potential difference ÷ resistance", "In parallel, each one has the whole potential difference across it. Use", "\(t(supply))/\(t(own))", ampere)
            }
            guard let all = total(), all > 0 else { return nil }
            return done("current = potential difference ÷ total resistance", lead.isEmpty ? "Use" : "Then use", "\(t(supply))/\(t(all))", ampere)
        case "voltage":
            // Across the whole of it.
            if let current, supply == nil, asksWhole, !ScienceReading.has(theirs, ask) {
                guard let all = total() else { return nil }
                return done("potential difference = current × total resistance", lead.isEmpty ? "Use" : "Then use", "\(t(current))*\(t(all))", volt)
            }
            guard isSeries, ScienceReading.has(theirs, ask) else { return nil }
            // Across one: from the current through it, or its share of the supply.
            if let current {
                if let supply, known == 1, let own = sizes.first, there == 2, asked() == nil || !isAll, !reading.ask.contains(told.first!.written) {
                    guard supply > current * own else { return nil }
                    return done("potential difference = supply − current × the other resistance", "In series they share the supply's potential difference. Use", "\(t(supply))-\(t(current))*\(t(own))", volt)
                }
                guard supply == nil, let own = asked() else { return nil }
                return done("potential difference = current × resistance", "In series the current is the same all the way round. Use", "\(t(current))*\(t(own))", volt)
            }
            guard let supply, isAll, sizes.count >= 2, let own = asked(), let all = total() else { return nil }
            guard let expr = Parser.expression("\(t(supply))/\(t(all))"), let flow = expr.evaluate() else { return nil }
            lead.append(Step("Find the current", "Use current = potential difference ÷ total resistance.", [MathLine(expr, Science.plain(ScienceReading.tidy(flow)), suffix: "A")]))
            return done("potential difference = current × resistance", "The same current goes through each. Use", "\(t(supply))/\(t(all))*\(t(own))", volt)
        default:
            // The power of the whole circuit.
            guard asksWhole, !ScienceReading.has(theirs, ask) else { return nil }
            if let supply, let current, sizes.isEmpty { return done("power = potential difference × current", "For the whole circuit, use", "\(t(supply))*\(t(current))", Measure("W")) }
            guard let supply, current == nil, let all = total() else { return nil }
            return done("power = potential difference² ÷ total resistance", lead.isEmpty ? "Use" : "Then use", "\(t(supply))^2/\(t(all))", Measure("W"))
        }
    }
}
