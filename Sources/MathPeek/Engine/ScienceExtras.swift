import Foundation

/// Science questions that aren't one named quantity from a table: a formula told in words and used, two journeys or two masses
/// compared, several of a thing, a tank filled at a rate, how much something's changed in per cent, plants counted in quadrats.
enum ScienceExtras {
    private typealias Amount = ScienceReading.Amount
    private typealias Working = Science.Working

    static func problem(_ input: String) -> Problem? {
        guard input.count <= 900 else { return nil }
        let small = input.lowercased()
        if small.contains("quadrat") { return quadrats(input) }
        if small.contains("="), let told = toldFormula(input) { return told }
        guard let reading = ScienceReading.read(input) else { return nil }
        guard let (working, name) = compared(reading) ?? several(reading) ?? filled(reading) ?? changed(reading) ?? restated(reading) else { return nil }
        return Science.finished(working, name: name, form: reading.form, wanted: reading.wanted, small: reading.small)
    }

    private static func num(_ value: Double) -> String { Science.typed(value) }

    // MARK: A formula told in words

    /// "cardiac output = stroke volume × heart rate", with an amount for every name in it but one.
    private static func toldFormula(_ input: String) -> Problem? {
        let words = #"[A-Za-z][A-Za-z ()-]{2,40}?"#
        guard let found = ScienceReading.matches("(?:^|\\n|: ?|\\buse )(?:the )?(\(words)) ?= ?(\(words)) ?([×x*÷/+−–-]) ?(\(words)|\(words) ?[×x] ?100)(?=\\s*(?:\\n|[.]|$))", input).first,
              let reading = ScienceReading.read(input.replacingOccurrences(of: found[0], with: "\n")) else { return nil }
        func plain(_ name: String) -> String { name.lowercased().replacingOccurrences(of: #"\([^)]*\)|\b(?:the|a|an)\b"#, with: "", options: .regularExpression).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
        let isPercent = found[4].contains("100"), names = [plain(found[1]), plain(found[2]), plain(found[4].replacingOccurrences(of: #" ?[×x] ?100$"#, with: "", options: .regularExpression))]
        guard Set(names).count == 3, names.allSatisfy({ $0.count > 2 }), !isPercent, reading.amounts.count == 2 else { return nil }
        // Each amount goes with the name that stands just before it.
        var told: [Int: Amount] = [:]
        for amount in reading.amounts {
            let before = " " + amount.before
            let hits = names.indices.compactMap { index in before.range(of: " " + names[index] + "\\b", options: [.regularExpression, .backwards]).map { (index, $0.lowerBound) } }
            guard let last = hits.max(by: { $0.1 < $1.1 }), told[last.0] == nil else { return nil }
            told[last.0] = amount
        }
        guard let wanted = [0, 1, 2].first(where: { told[$0] == nil }), reading.ask.range(of: "^(?:the |its |his |her |their )?(?:[a-z]+ ){0,2}?" + NSRegularExpression.escapedPattern(for: names[wanted]) + "\\b", options: .regularExpression) != nil else { return nil }
        // "72 beats per minute" is counted by the minute.
        func unit(_ amount: Amount) -> Measure? {
            if let measure = amount.measure { return measure }
            guard let per = ScienceReading.matches(#"^ [a-z]+ (?:per|each|every|a) (second|minute|hour|day)\b"#, amount.after).first?[1], let time = Measure.read(Array(per), at: 0)?.measure else { return ScienceReading.has(#"^ (?:[a-z]+ )?per\b"#, amount.after) ? nil : Measure.none }
            return Measure(time.parts.map { .init(symbol: $0.symbol, power: -$0.power) })
        }
        let isTimes = "×x*".contains(found[3]), isOver = "÷/".contains(found[3]), isPlus = found[3] == "+"
        func value(_ index: Int) -> String { num(told[index]!.value) }
        func joined(_ a: Int, _ b: Int, _ isDivided: Bool) -> Measure? {
            guard let x = unit(told[a]!), let y = unit(told[b]!) else { return nil }
            return Measure(x.parts + y.parts.map { .init(symbol: $0.symbol, power: isDivided ? -$0.power : $0.power) })
        }
        let sum: String, turned: String, result: Measure?
        switch (wanted, isTimes, isOver) {
        case (0, true, _): (sum, turned, result) = ("\(value(1))*\(value(2))", "\(names[0]) = \(names[1]) × \(names[2])", joined(1, 2, false))
        case (0, _, true): (sum, turned, result) = ("\(value(1))/\(value(2))", "\(names[0]) = \(names[1]) ÷ \(names[2])", joined(1, 2, true))
        case (1, true, _): (sum, turned, result) = ("\(value(0))/\(value(2))", "\(names[1]) = \(names[0]) ÷ \(names[2])", joined(0, 2, true))
        case (2, true, _): (sum, turned, result) = ("\(value(0))/\(value(1))", "\(names[2]) = \(names[0]) ÷ \(names[1])", joined(0, 1, true))
        case (1, _, true): (sum, turned, result) = ("\(value(0))*\(value(2))", "\(names[1]) = \(names[0]) × \(names[2])", joined(0, 2, false))
        case (2, _, true): (sum, turned, result) = ("\(value(1))/\(value(0))", "\(names[2]) = \(names[1]) ÷ \(names[0])", joined(1, 0, true))
        default:
            let pair = [0, 1, 2].filter { $0 != wanted }
            guard let a = told[pair[0]]!.measure, let b = told[pair[1]]!.measure, a == b else { return nil }
            result = a
            switch wanted {
            case 0: sum = "\(value(1))\(isPlus ? "+" : "-")\(value(2))"; turned = "\(names[0]) = \(names[1]) \(isPlus ? "+" : "−") \(names[2])"
            case 1: sum = "\(value(0))\(isPlus ? "-" : "+")\(value(2))"; turned = "\(names[1]) = \(names[0]) \(isPlus ? "−" : "+") \(names[2])"
            default: sum = isPlus ? "\(value(0))-\(value(1))" : "\(value(1))-\(value(0))"; turned = isPlus ? "\(names[2]) = \(names[0]) − \(names[1])" : "\(names[2]) = \(names[1]) − \(names[0])"
            }
        }
        // (Units that only cancel when one's changed first, like minutes against seconds, are left alone.)
        guard let result, Dictionary(grouping: result.parts) { Measure($0.symbol).base }.allSatisfy({ $0.value.count == 1 }), !ScienceReading.has(#"\btwice\b|\bhalf\b|\beach\b|\bdoubl"#, reading.small) else { return nil }
        // Someone's own units have names: J/s are watts. Only those told are written, so an answer in a named one is left to the formulas that know it.
        let isPlain = result.parts.count <= 1 || result.parts.contains { $0.symbol == "cm" || $0.symbol == "dm" || $0.symbol == "min" || $0.symbol == "ml" || $0.symbol == "l" }
        guard isPlain || reading.wanted != nil else { return nil }
        return Science.finished(Working(formula: turned, why: "Use", sum: sum, unit: result.parts.isEmpty ? nil : result), name: names[wanted], form: reading.form, wanted: result.parts.isEmpty ? nil : reading.wanted, small: reading.small)
    }

    // MARK: Two of something compared

    private static func compared(_ reading: ScienceReading) -> (Working, String)? {
        guard ScienceReading.has(#"^how much (?:\w+ )?(?:longer|faster|slower|further|farther|heavier|more|less|sooner|earlier)\b|\bdifference (?:in|between)\b"#, reading.ask) else { return nil }
        guard !ScienceReading.has(#"\bthen\b|\bstop|\brest\b|\bback\b|\breturn|\btwice\b|\bhalf\b(?! an hour)|\baccelerat|\blate\b|\bdelay|\bfirst part\b|\btotal\b"#, reading.small) else { return nil }
        return masses(reading) ?? journeys(reading)
    }

    /// "How much longer does Lou take than Jen?", "How much faster is bus A than bus B?"
    private static func journeys(_ reading: ScienceReading) -> (Working, String)? {
        let amounts = reading.amounts
        guard amounts.allSatisfy({ ["length", "speed", "time"].contains($0.kind) && $0.measure != nil && $0.value > 0 }) else { return nil }
        let target: String
        if ScienceReading.has(#"^how much (?:\w+ )?(?:longer|more time|less time|sooner|earlier)\b|\bdifference (?:in|between) (?:the |their )?(?:journey |travel )?times?\b"#, reading.ask) { target = "time" }
        else if ScienceReading.has(#"^how much (?:faster|slower)\b|\bdifference (?:in|between) (?:the |their )?(?:average )?speeds?\b"#, reading.ask) { target = "speed" }
        else if ScienceReading.has(#"^how much (?:further|farther)\b"#, reading.ask) { target = "distance" } else { return nil }
        // Two amounts for each, or one that's the same for both.
        var pairs: [[Amount]]
        if amounts.count == 4, Set(amounts[0...1].map(\.kind)) == Set(amounts[2...3].map(\.kind)), amounts[0].kind != amounts[1].kind { pairs = [Array(amounts[0...1]), Array(amounts[2...3])] }
        else if amounts.count == 3, let shared = ["length", "time", "speed"].compactMap({ kind in amounts.filter { $0.kind == kind }.count == 1 ? amounts.first { $0.kind == kind } : nil }).first, amounts.filter({ $0.kind != shared.kind }).map(\.kind).count == 2, Set(amounts.map(\.kind)).count == 2 {
            // (Told once for both: the distance between two places, or "the same distance".)
            guard shared.kind == "length", shared.place == amounts[0].place || ScienceReading.has(#"\bsame\b|\bboth\b"#, reading.small) else { return nil }
            pairs = amounts.filter { $0.kind != "length" }.map { [shared, $0] }
        } else { return nil }
        guard !pairs[0].contains(where: { $0.kind == target || $0.kind == "length" && target == "distance" }) else { return nil }
        // One unit of distance and one of time throughout.
        let pace = amounts.first { $0.kind == "speed" }?.measure
        var way = pace?.parts.first { $0.power == 1 }.map { Measure($0.symbol) }, clock = pace?.parts.first { $0.power == -1 }.map { Measure($0.symbol) }
        if pace == nil {
            if let wanted = reading.wanted, target == "speed" { way = wanted.parts.first { $0.power == 1 }.map { Measure($0.symbol) }; clock = wanted.parts.first { $0.power == -1 }.map { Measure($0.symbol) } }
            else { way = amounts.first { $0.kind == "length" }?.measure; clock = way == Measure("m") ? Measure("s") : Measure("h") }
        }
        guard let way, let clock else { return nil }
        let speed = way == Measure("miles") && clock == Measure("h") ? Science.Question.measure("mph")! : Measure(way.parts + [.init(symbol: clock.name, power: -1)])
        let units = ["length": way, "time": clock, "speed": speed]
        guard amounts.allSatisfy({ $0.measure!.isLike(units[$0.kind]!) }) else { return nil }
        let unit = units[target == "distance" ? "length" : target]!
        var steps: [Step] = [], sizes: [(sum: String, value: Double)] = []
        for (place, pair) in pairs.enumerated() {
            func value(_ kind: String) -> String { pair.first { $0.kind == kind }.map { num($0.size(in: units[kind]!)) } ?? "" }
            let sum = target == "time" ? "\(value("length"))/\(value("speed"))" : target == "speed" ? "\(value("length"))/\(value("time"))" : "\(value("speed"))*\(value("time"))"
            guard let expr = Parser.expression(sum), let size = expr.evaluate(), size.isFinite else { return nil }
            let changed = pair.compactMap { $0.measure == units[$0.kind] ? nil : "\($0.shown) is \(Science.divided($0.size(in: units[$0.kind]!), $0) ?? Science.shown($0.size(in: units[$0.kind]!))) \(units[$0.kind]!.name). " }.joined()
            let hows = pair.compactMap { one in Science.how(one, into: units[one.kind]!).map { "Put the \(one.kind == "length" ? "distance" : one.kind) in \(Science.unitWord(units[one.kind]!)) first. " + $0 } }, rule = ["time": "time = distance ÷ speed", "speed": "speed = distance ÷ time", "distance": "distance = speed × time"][target]!
            steps.append(Step("Find the \(target) for the \(place == 0 ? "first" : "second")", changed + "Use \(rule).", [MathLine(expr, Science.plain(ScienceReading.tidy(size)), suffix: unit.name)]).hinted(nil, hows.isEmpty ? nil : hows.joined(separator: " ") + " Then use \(rule)."))
            sizes.append((sum, ScienceReading.tidy(size)))
        }
        guard abs(sizes[0].value - sizes[1].value) > 1e-9 else { return nil }
        let big = sizes[0].value > sizes[1].value ? 0 : 1
        return (Working(formula: "difference = bigger \(target) − smaller \(target)", why: "Take one from the other:", sum: "\(sizes[big].sum)-\(sizes[1 - big].sum)", unit: unit, before: steps), target == "time" ? "time" : "difference in \(target)")
    }

    /// "How much heavier is 50 cm³ of the metal than 50 cm³ of water?"
    private static func masses(_ reading: ScienceReading) -> (Working, String)? {
        let densities = reading.amounts.filter { $0.kind == "density" }, volumes = reading.amounts.filter { $0.kind == "volume" }
        guard ScienceReading.has(#"^how much heavier\b|\bdifference (?:in|between) (?:the |their )?mass(?:es)?\b"#, reading.ask), densities.count == 2, (1...2).contains(volumes.count), reading.amounts.count == 2 + volumes.count, let unit = densities[0].measure, unit == densities[1].measure,
              let mass = unit.parts.first(where: { $0.power == 1 }), let room = unit.parts.first(where: { $0.power == -3 }) else { return nil }
        let space = Measure(room.symbol, 3)
        guard volumes.allSatisfy({ $0.measure?.isLike(space) ?? false }) else { return nil }
        // What each density is of, and what each volume's of.
        func name(_ words: String) -> String? { ScienceReading.matches(#"\bdensity of (?:the |a |an |some )?([a-z]+)\b[^.]*$|\b([a-z]+) has a density of $"#, words).last.map { $0[1] + $0[2] } }
        let names = densities.map { name($0.before) }
        guard let first = names[0], let second = names[1], first != second else { return nil }
        func amount(of name: String) -> Double? {
            if volumes.count == 1 { return volumes[0].size(in: space) }
            let own = volumes.filter { ScienceReading.has("^ of (?:the |this )?\(name)\\b", $0.after) }
            return own.count == 1 ? own[0].size(in: space) : nil
        }
        guard let a = amount(of: first), let b = amount(of: second) else { return nil }
        var steps: [Step] = [], sizes: [(String, Double)] = []
        for (name, density, volume) in [(first, densities[0].value, a), (second, densities[1].value, b)] {
            let sum = "\(num(density))*\(num(volume))"
            guard let expr = Parser.expression(sum), let size = expr.evaluate() else { return nil }
            steps.append(Step("Find the mass of the \(name)", "Use mass = density × volume.", [MathLine(expr, Science.plain(ScienceReading.tidy(size)), suffix: mass.symbol)]))
            sizes.append((sum, size))
        }
        // (How much heavier the first named is: the other way round there'd be no such question.)
        let big = sizes[0].1 > sizes[1].1 ? 0 : 1
        guard sizes[0].1 != sizes[1].1 else { return nil }
        return (Working(formula: "difference = bigger mass − smaller mass", why: "Take one from the other:", sum: "\(sizes[big].0)-\(sizes[1 - big].0)", unit: Measure(mass.symbol), before: steps), "difference in mass")
    }

    // MARK: Several of a thing

    /// "Work out the volume of 5 of these gold bars": one of them first, and then as many as there are.
    private static func several(_ reading: ScienceReading) -> (Working, String)? {
        guard let target = reading.target, ["mass", "volume", "weight", "energy", "work done", "force"].contains(target.name), ["", "total"].contains(target.which),
              let count = reading.amounts.last, count.kind == "number", count.value == count.value.rounded(), (2...1_000_000).contains(count.value), reading.amounts.filter({ $0.kind == "number" }).count == 1,
              ScienceReading.has(#"^ (?:of (?:these|them|the|those) |such |identical |of the same )[a-z]"#, count.after), ScienceReading.has(#"\bof $"#, count.before), reading.ask.contains(count.written) else { return nil }
        var one = reading
        one.amounts.removeLast()
        let question = Science.Question(one, target.name, "")
        guard !question.isBeyond, !question.has(#"\btotal\b"#), let working = question.worked(), let expr = Parser.expression(working.sum), let size = expr.evaluate() else { return nil }
        let many = Science.shown(count.value)
        return (Working(formula: "\(target.name) of \(many) = \(many) × \(target.name) of one", why: "Then use", sum: "\(num(count.value))*(\(working.sum))", unit: working.unit,
                        before: working.before + Science.unitSteps(working.changes) + [Step("Find the \(target.name) of one", "Use \(working.formula).", [MathLine(expr, Science.plain(ScienceReading.tidy(size)), suffix: working.unit?.name)])]), target.name)
    }

    // MARK: A tank filled at a steady rate

    private static func filled(_ reading: ScienceReading) -> (Working, String)? {
        let lengths = reading.amounts.filter { $0.kind == "length" }
        guard ScienceReading.has(#"\btank\b|\bpool\b|\bcontainer\b|\btrough\b|\bpond\b|\bbath\b"#, reading.small), lengths.count == 3, reading.amounts.count == 4, let flow = reading.amounts.first(where: { $0.kind != "length" }), let rate = flow.measure, let unit = lengths[0].measure,
              rate.base == ["m": 3, "s": -1], let clock = rate.parts.first(where: { $0.power == -1 }), ScienceReading.has(#"\btime\b|^how long\b|\bminutes\b|\bhours\b|\bseconds\b"#, reading.ask), ScienceReading.has(#"\bfill|\bempt"#, reading.small),
              !ScienceReading.has(#"\bhalf\b|\bquarter\b|\bthird\b|\bfull\b(?! of)|\bdepth of\b|\balready\b|\bleaks?\b|\bcylind|\bprism\b|\bthick|\bfrom the top\b|\bpercent|\blevel\b"#, reading.small) else { return nil }
        let isJoined = lengths.dropFirst().allSatisfy { ScienceReading.has(#"^\s*(?:by|x|×|\*)\s*$"#, $0.before) }
        guard isJoined || ScienceReading.has(#"\blong\b|\blength\b"#, reading.small) && ScienceReading.has(#"\bwide\b|\bwidth\b"#, reading.small) && ScienceReading.has(#"\bhigh\b|\bheight\b|\bdeep\b|\bdepth\b|\btall\b"#, reading.small) else { return nil }
        let sides = lengths.map { num($0.size(in: unit)) }, room = Measure(rate.parts.filter { $0.power > 0 }), cubic = Measure(unit.parts[0].symbol, 3), each = cubic.size / room.size
        guard sides.allSatisfy({ $0 != "nan" }), let expr = Parser.expression(sides.joined(separator: "*")), let much = expr.evaluate() else { return nil }
        let held = ScienceReading.tidy(much * each)
        var before = [Step("Find the volume", "Length × width × height.", [MathLine(expr, Science.plain(ScienceReading.tidy(much)), suffix: cubic.name)])]
        if room != cubic { before.append(Step("Change it to \(room.name)", each < 1 ? "1 \(room.name) is \(Science.shown(ScienceReading.tidy(1 / each))) \(cubic.name), so divide by \(Science.shown(ScienceReading.tidy(1 / each)))." : "1 \(cubic.name) is \(Science.shown(each)) \(room.name), so multiply by \(Science.shown(each)).", [MathLine(Science.plain(held), suffix: room.name)])) }
        return (Working(formula: "time = volume ÷ rate of flow", why: "Then use", sum: "\(num(held))/\(num(flow.value))", unit: Measure(clock.symbol), before: before), "time")
    }

    // MARK: Changes in per cent

    /// "Calculate the percentage change in mass", from the mass before and the mass after.
    private static func changed(_ reading: ScienceReading) -> (Working, String)? {
        guard let asked = ScienceReading.matches(#"^(?:the )?percentage (change|increase|decrease|gain|loss|rise|fall) in (?:the |its )?(?:\w+'s )?(mass|length|volume|weight|temperature|resistance|current|population)\b"#, reading.ask).first else { return nil }
        // (How long it was left makes no difference to it.)
        let pair = reading.amounts.filter { $0.kind == (asked[2] == "weight" ? "force" : asked[2]) }, rest = reading.amounts.filter { $0.kind != (asked[2] == "weight" ? "force" : asked[2]) }
        guard pair.count == 2, rest.allSatisfy({ $0.kind == "time" && ScienceReading.has(#"\bafter (?:about )?$|\bfor (?:about )?$|\bleft\b"#, $0.before) }), let unit = pair[0].measure, pair[1].measure == unit, pair[0].value > 0, asked[2] != "temperature",
              !ScienceReading.has(#"\bmean\b|\btable\b|\beach\b|\bmore\b|\bless\b|\bby $"#, reading.small) else { return nil }
        let late = #"\bafter\b|\bthen\b|\blater\b|\bnew\b|\bfinal\b|\bnow\b|\bend\b|\bto (?:a (?:mass|length|volume) of )?$|\bincreased\b|\bdecreased\b"#, early = #"\binitial|\boriginal|\bstart|\bbefore\b|\bat first\b|\bfrom $"#
        func isLate(_ a: Amount) -> Bool { ScienceReading.has(late, a.before) && !ScienceReading.has(early, a.before) || ScienceReading.has(#"^ (?:after|at the end|when it was removed)\b"#, a.after) }
        func isEarly(_ a: Amount) -> Bool { ScienceReading.has(early, a.before) || ScienceReading.has(#"^ (?:before|at the start|at first)\b"#, a.after) }
        let first: Amount, last: Amount
        // (A time between them, "After 24 hours in salt solution its mass was", says the second is later.)
        let isBetween = rest.contains { $0.place.lowerBound > pair[0].place.upperBound && $0.place.upperBound < pair[1].place.lowerBound }
        if isLate(pair[1]) || isEarly(pair[0]) || isBetween, !isLate(pair[0]), !isEarly(pair[1]) { (first, last) = (pair[0], pair[1]) } else if isLate(pair[0]) || isEarly(pair[1]), !isLate(pair[1]) { (first, last) = (pair[1], pair[0]) } else { return nil }
        let isDown = last.value < first.value, wantsDown = ["decrease", "loss", "fall"].contains(asked[1])
        guard last.value != first.value, asked[1] == "change" || wantsDown == isDown else { return nil }
        let a = num(first.value), b = num(last.value)
        return (Working(formula: wantsDown ? "percentage \(asked[1]) = (original − new) ÷ original × 100%" : "percentage \(asked[1]) = (new − original) ÷ original × 100%", why: "Use", sum: wantsDown ? "(\(a)-\(b))/\(a)*100" : "(\(b)-\(a))/\(a)*100", unit: nil, isSettled: true, sign: "%"), "percentage \(asked[1])")
    }

    // MARK: The same amount in another unit

    /// "A car is travelling at 72 km/h. Work out its speed in m/s."
    private static func restated(_ reading: ScienceReading) -> (Working, String)? {
        guard reading.amounts.count == 1, let only = reading.amounts.first, let have = only.measure, let wanted = reading.wanted, wanted.isLike(have), wanted != have, let target = reading.target, target.which.isEmpty,
              target.name == only.kind || target.name == "size" && only.kind == "length" || target.name == "distance" && only.kind == "length", have.parts.count <= 2, only.kind != "temperature",
              Science.Question(reading, target.name, target.which).isPlain(), ScienceReading.has(#"^(?:the |its |his |her |this |their )?(?:[\w']+ )?[a-z]+(?: of (?:the |this )?[a-z]+)? in \S+(?: per \w+)?$"#, reading.ask) else { return nil }
        let ratio = have.size / wanted.size
        return (Working(formula: ratio >= 1 ? "1 \(have.name) = \(Science.shown(ScienceReading.tidy(ratio))) \(wanted.name)" : "\(Science.shown(ScienceReading.tidy(1 / ratio))) \(have.name) = 1 \(wanted.name)", why: "Use", sum: ratio >= 1 ? "\(num(only.value))*\(num(ScienceReading.tidy(ratio)))" : "\(num(only.value))/\(num(ScienceReading.tidy(1 / ratio)))", unit: wanted, isSettled: true), target.name)
    }

    // MARK: Quadrats

    /// "10 quadrats, each with an area of 0.25 m² … a total of 45 daisies. The field has an area of 800 m²."
    private static func quadrats(_ input: String) -> Problem? {
        var text = " " + input.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: #"(?<=\d)[, ](?=\d{3}(?!\d))"#, with: "", options: .regularExpression).replacingOccurrences(of: #"[\[(] ?\d ?(?:marks?)? ?[\])]"#, with: " ", options: .regularExpression)
        let words: [String: String] = ["two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "eight": "8", "ten": "10", "twelve": "12", "twenty": "20"]
        for (word, digits) in words { text = text.replacingOccurrences(of: "\\b\(word)\\b(?= (?:\\w+ )?quadrats)", with: digits, options: [.regularExpression, .caseInsensitive]) }
        guard ScienceReading.has(#"\bestimate\b[^.]*\bnumber of\b|\bnumber of\b[^.]*\bin the (?:whole |entire )?(?:field|lawn|area|garden|park|meadow|wood|playing field)\b|\bpopulation\b"#, text), !ScienceReading.has(#"\bexplain\b|\btable\b|\bwhy\b|\bper ?cent"#, text) else { return nil }
        let number = #"(\d+(?:\.\d+)?)"#, square = #"(?:m²|m\^2|m2|square met(?:re|er)s?)"#
        func take(_ patterns: [String]) -> [Double]? {
            for pattern in patterns { if let found = ScienceReading.matches(pattern, text).first { text = text.replacingOccurrences(of: found[0], with: " "); return found.dropFirst().compactMap(Double.init) } }
            return nil
        }
        // The size of a quadrat, and of the field.
        var each: Double?
        if let area = take(["\\bquadrats?\\b[^.\\d]*\\barea of \(number) ?\(square)", "\(number) ?\(square) quadrats?\\b", "\\barea of (?:each|the|one) quadrat (?:is|was) \(number) ?\(square)"])?.first { each = area }
        let isPlaced = ScienceReading.has(#"\bquadrat"#, text) || each != nil
        if each == nil, let sides = take(["\\bquadrats?\\b[^.\\d]*\(number) ?m (?:by|×|x) \(number) ?m\\b", "\(number) ?m (?:by|×|x) \(number) ?m quadrats?\\b"]), sides.count == 2 { each = ScienceReading.tidy(sides[0] * sides[1]) }
        if each == nil, ScienceReading.has(#"\bquadrats? (?:with|of) (?:an area of )?1 ?m²"#, text) { each = 1 }
        // (The count of them stands before the word, wherever the area was.)
        let many = take(["\(number) (?:\\w+ )?quadrats?\\b", "\(number) (?=[, ]*(?:each|at random|random))", "\(number) times\\b"])?.first
        let mean = take(["\\b(?:mean|average)(?: number)?(?: of \\w+)?(?: \\w+)? (?:per quadrat |in each quadrat |in a quadrat )?(?:is|was|of|=) \(number)", "\\b(?:mean|average) of \(number)"])?.first
        let total = mean == nil ? take(["\\btotal of \(number)", "\\bcount(?:s|ed)? (?:a total of )?\(number)", "\\bfound \(number)", "\(number) \\w+ (?:in total|altogether)", "\\bthere (?:were|are) \(number)"])?.first : nil
        var field = take(["\\barea of (?:the )?(?:whole )?\\w+ (?:is|was) \(number) ?\(square)", "\\barea (?:of |is |was )?\(number) ?\(square)", "\(number) ?\(square)"])?.first
        if field == nil, let sides = take(["\(number) ?m (?:by|×|x) \(number) ?m\\b", "\(number) ?m long and \(number) ?m wide"]), sides.count == 2 { field = ScienceReading.tidy(sides[0] * sides[1]) }
        guard isPlaced, let each, let field, each > 0, field > each, text.range(of: #"\d"#, options: .regularExpression) == nil else { return nil }
        var steps: [Step] = [], sum: String
        if let mean { guard many == nil || many! > 0 else { return nil }; sum = "\(num(mean))/\(num(each))*\(num(field))"
            steps.append(Step("Find how many there are in each square metre", "Divide the mean by the area of one quadrat.", [MathLine(.symbol("\(Science.shown(mean)) ÷ \(Science.shown(each))"), Science.plain(ScienceReading.tidy(mean / each)), suffix: "per m²")]))
        } else {
            guard let total, let many, many >= 1 else { return nil }
            let looked = ScienceReading.tidy(many * each)
            sum = "\(num(total))/\(num(looked))*\(num(field))"
            steps.append(Step("Find the area looked at", "There are \(Science.shown(many)) quadrats of \(Science.shown(each)) m².", [MathLine(.symbol("\(Science.shown(many)) × \(Science.shown(each))"), Science.plain(looked), suffix: "m²")]))
        }
        return Science.finished(Working(formula: mean == nil ? "number in the field = number counted ÷ area looked at × area of the field" : "number in the field = number in each m² × area of the field", why: "The rest of the field should be like the part looked at. Use", sum: sum, unit: nil, before: steps, isSettled: true), name: "Estimated number", form: input.lowercased(), wanted: nil, small: input.lowercased())
    }
}
