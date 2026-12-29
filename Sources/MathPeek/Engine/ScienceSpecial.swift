import Foundation

/// The physics that has two amounts of one kind to tell apart, by the words that go with each: speeds before and
/// after, useful and total energy, coils, half-lives, echoes, gases, collisions.
extension Science.Question {
    func special() -> Science.Working? {
        for solver in [motion, efficiency, transformer, circuitry, halfLife, gas, echo, collision, waves, magnified, cost, stopping, proportional, scale] {
            if let working = solver() { return working }
        }
        return nil
    }

    private typealias Working = Science.Working
    private func near(_ amount: Amount, _ pattern: String) -> Bool { ScienceReading.has(pattern, amount.before) || ScienceReading.has(pattern, amount.after) }
    private typealias Amount = Science.Amount

    // MARK: Changing speed

    /// Starting and final speed, acceleration, time and distance: any three of them give the others.
    private func motion() -> Working? {
        guard has(#"accelerat|decelerat|\brest\b|\bbrak|\bslows|\bspeeds up|\bstationary\b|\bdropped\b|\bstop"#), !has(#"\bcollid|\bstick|\bhalf[- ]li|\bmass\b|\bforce\b"#),
              isPlain(but: #"\bincreases? its speed\b|\breduces its speed\b"#), !has(#"\bconstant (?:speed|velocity)\b"#),
              amounts.allSatisfy({ ["speed", "time", "length", "acceleration"].contains($0.kind) }) else { return nil }
        guard ["acceleration", "deceleration", "speed", "time", "distance", "height", "stopping distance"].contains(name), !(name == "speed" && ["average", "mean"].contains(which)) else { return nil }
        let speeds = all("speed")
        var start: Double?, end: Double?, changes: [String] = []
        let speedUnit = Science.Question.measure("m/s")!, metre = Measure("m"), second = Measure("s")
        let isFromRest = has(#"\bfrom rest\b|\bfrom (?:a )?stationary\b|\bstarts? (?:at|from) rest\b|\binitially (?:at rest|stationary)\b|\bdropped\b|\bstarting from rest\b|\bstationary\b|\bfrom a standstill\b"#)
        let isToRest = has(#"\bto rest\b|\bto a (?:stop|halt|standstill)\b|\b(?:until|before) it stops\b|\band stops\b|\bstops in\b|\bto stop\b"#)
        guard !(isFromRest && isToRest) else { return nil }
        if isFromRest { start = 0 }
        if isToRest { end = 0 }
        if speeds.count == 2 {
            guard start == nil, end == nil, let (first, last) = fromTo(speeds) else { return nil }
            start = size(first, in: speedUnit, &changes); end = size(last, in: speedUnit, &changes)
        } else if speeds.count == 1 {
            let size = size(speeds[0], in: speedUnit, &changes)
            let isStart = ScienceReading.has(#"\bfrom (?:a (?:speed|velocity) of )?$|\binitial(?:ly)?\b[^.]*$|\b(?:travell?ing|moving|driving|running|cycling) at (?:a (?:constant |steady )?(?:speed|velocity) of )?$"#, speeds[0].before)
            let isEnd = ScienceReading.has(#"\bto (?:a (?:final )?(?:speed|velocity) of )?$|\bfinal\b[^.]*$|\breach(?:es|ing)? (?:a (?:speed|velocity) of )?$"#, speeds[0].before)
            if start != nil, end == nil, !isStart { end = size } else if end != nil, start == nil, !isEnd { start = size }
            else if start == nil, end == nil, isStart != isEnd { if isStart { start = size } else { end = size } } else { return nil }
        } else if !speeds.isEmpty { return nil }
        guard all("time").count <= 1, all("length").count <= 1, all("acceleration").count <= 1 else { return nil }
        let time = one("time").map { size($0, in: second, &changes) }, length = one("length").map { size($0, in: metre, &changes) }
        var acceleration = one("acceleration").map { size($0, in: Science.Question.measure("m/s²")!, &changes) }
        if let told = acceleration, told > 0, has(#"\bdecelerat|\bbrak|\bslows"#) {
            if has(#"\baccelerat"#) { return nil }
            acceleration = -told
        }
        func num(_ value: Double) -> String { Science.typed(value) }
        func done(_ formula: String, _ sum: String, _ unit: String) -> Working? { Working(formula: formula, why: "Use", sum: sum, unit: Science.Question.measure(unit), changes: changes) }
        let knownCount = [start, end, time, length, acceleration].compactMap { $0 }.count
        guard knownCount == 3 else { return nil }
        switch name {
        case "acceleration", "deceleration":
            let isSlowing = name == "deceleration"
            if let u = start, let v = end, let t = time, t > 0 {
                if isSlowing { guard u > v else { return nil }; return done("deceleration = (starting speed − final speed) ÷ time", "(\(num(u))-\(num(v)))/\(num(t))", "m/s²") }
                return done("acceleration = change in velocity ÷ time", "(\(num(v))-\(num(u)))/\(num(t))", "m/s²")
            }
            if let u = start, let v = end, let s = length, s > 0 {
                if isSlowing { guard u > v else { return nil }; return done("deceleration = (starting speed² − final speed²) ÷ (2 × distance), from v² − u² = 2as", "(\(num(u))^2-\(num(v))^2)/(2*\(num(s)))", "m/s²") }
                return done("acceleration = (final speed² − starting speed²) ÷ (2 × distance), from v² − u² = 2as", "(\(num(v))^2-\(num(u))^2)/(2*\(num(s)))", "m/s²")
            }
            if let u = start, let s = length, let t = time, t > 0, !isSlowing { return done("acceleration = 2 × (distance − starting speed × time) ÷ time², from s = ut + ½at²", "2*(\(num(s))-\(num(u))*\(num(t)))/\(num(t))^2", "m/s²") }
        case "speed":
            // (The final one, unless the start is asked for.)
            guard end == nil, let u = start, let a = acceleration, !["initial", "constant"].contains(which) else { return nil }
            if let t = time { guard u + a * t >= 0 else { return nil }; return done("final speed = starting speed + acceleration × time", "\(num(u))+\(num(a))*\(num(t))", "m/s") }
            if let s = length { guard u * u + 2 * a * s >= 0 else { return nil }; return done("final speed = √(starting speed² + 2 × acceleration × distance), from v² − u² = 2as", "√(\(num(u))^2+2*\(num(a))*\(num(s)))", "m/s") }
        case "time":
            if let u = start, let v = end, let a = acceleration, a != 0, (v - u) / a > 0 { return done("time = change in velocity ÷ acceleration", "(\(num(v))-\(num(u)))/\(num(a))", "s") }
            if let u = start, let v = end, let s = length, u + v > 0 { return done("time = 2 × distance ÷ (starting speed + final speed)", "2*\(num(s))/(\(num(u))+\(num(v)))", "s") }
            if start == 0, let s = length, let a = acceleration, s / a > 0 { return done("time = √(2 × distance ÷ acceleration), from s = ½at²", "√(2*\(num(s))/\(num(a)))", "s") }
        default:
            if let u = start, let v = end, let a = acceleration, (v * v - u * u) / a > 0 { return done("distance = (final speed² − starting speed²) ÷ (2 × acceleration), from v² − u² = 2as", "(\(num(v))^2-\(num(u))^2)/(2*\(num(a)))", "m") }
            if let u = start, let v = end, let t = time { return done("distance = average speed × time, with (starting speed + final speed) ÷ 2 as the average", "(\(num(u))+\(num(v)))/2*\(num(t))", "m") }
            if let u = start, let t = time, let a = acceleration, u * t + a * t * t / 2 > 0, a > 0 || u + a * t >= 0 { return done("distance = starting speed × time + ½ × acceleration × time²", "\(num(u))*\(num(t))+0.5*\(num(a))*\(num(t))^2", "m") }
        }
        return nil
    }

    // MARK: Efficiency

    private func efficiency() -> Working? {
        guard has(#"\befficien"#), isPlain(but: #"\befficien\w*|\buseful(?:ly)?\b|\btotal\b|\bpercentage\b|\bper cent\b|\bwaste[sd]?\b"#) else { return nil }
        let useful = #"\buseful|\boutput\b|\bgains?\b|\busefully\b"#, total = #"\btotal\b|\binput\b|\bsupplied\b|\bsupplies\b|\buses\b|\bused\b|\btakes in\b|\bgiven\b|\breceives\b|\bconsumes\b|\bis transferred to (?:the|it)\b"#
        func done(_ formula: String, _ sum: String, _ unit: Measure?, _ also: String? = nil, _ changes: [String]) -> Working { Working(formula: formula, why: "Use", sum: sum, unit: unit, changes: changes, also: also) }
        if name == "efficiency" {
            // The useful work done by something that lifts, and the energy it's given.
            if let way = one("length"), let given = one("energy"), (amounts.count == 3 && one("force") != nil) || (amounts.count == 4 && one("mass") != nil && one("acceleration") != nil), has(#"\blift|\brais"#), !has(#"\bwast|\bweigh\w* less"#), !near(given, #"\buseful|\boutput\b"#) {
                var changes: [String] = []
                let force: Double
                var weigh: [Step] = []
                if let push = one("force") { force = size(push, in: Measure("N"), &changes) }
                else if let heavy = one("mass"), let field = one("acceleration") {
                    let mass = size(heavy, in: Measure("kg"), &changes)
                    force = ScienceReading.tidy(mass * field.value)
                    weigh = [Step("Find the weight lifted", "Use weight = mass × gravitational field strength.", [MathLine(.symbol("\(Science.shown(mass)) × \(field.written)"), Science.plain(force), suffix: "N")])]
                } else { return nil }
                let far = size(way, in: Measure("m"), &changes), all = size(given, in: Measure("J"), &changes)
                let work = ScienceReading.tidy(force * far)
                guard work > 0, work < all else { return nil }
                return Working(formula: "efficiency = useful work done ÷ total energy in", why: "Then use", sum: "\(Science.typed(work))/\(Science.typed(all))", unit: nil, before: Science.unitSteps(changes) + weigh + [Step("Find the useful work done", "Use work done = force × distance.", [MathLine(.symbol("\(Science.shown(force)) × \(Science.shown(far))"), Science.plain(work), suffix: "J")])], also: "As a percentage, \(Science.shown(ScienceReading.tidy((Science.rounded(work / all * 100, 4) ?? 0))))%.")
            }
            guard amounts.count == 2, amounts[0].kind == amounts[1].kind, ["energy", "power"].contains(amounts[0].kind), let unit = amounts[0].measure else { return nil }
            // What's wasted told instead of what's useful.
            let isWasted = amounts.map { ScienceReading.has(#"\bwast\w*[^.,]*$"#, $0.before) || ScienceReading.has(#"^ (?:of (?:energy |heat )?)?(?:is |are )?wasted\b"#, $0.after) }
            if isWasted[0] != isWasted[1] {
                let lost = amounts[isWasted[0] ? 0 : 1], given = amounts[isWasted[0] ? 1 : 0]
                guard near(given, total), !near(given, useful), !has(#"\buseful"#) else { return nil }
                var changes: [String] = []
                let bad = size(lost, in: unit, &changes), all = size(given, in: unit, &changes), good = ScienceReading.tidy(all - bad)
                guard good > 0, bad > 0 else { return nil }
                return Working(formula: "efficiency = useful \(amounts[0].kind) out ÷ total \(amounts[0].kind) in", why: "Then use", sum: "\(Science.typed(good))/\(Science.typed(all))", unit: nil, before: Science.unitSteps(changes) + [Step("Find the useful \(amounts[0].kind)", "Whatever isn't wasted is useful.", [MathLine(.symbol("\(Science.shown(all)) − \(Science.shown(bad))"), Science.plain(good), suffix: unit.name)])], also: "As a percentage, \(Science.shown(ScienceReading.tidy((Science.rounded(good / all * 100, 4) ?? 0))))%.")
            }
            // Which is which, by the words with each: one of them has to say.
            let isUseful = amounts.map { ScienceReading.has(useful, $0.before) || ScienceReading.has(#"^[^.]{0,30}\buseful|^ (?:of )?(?:\w+ )?output"#, $0.after) }
            let isTotal = amounts.map { ScienceReading.has(total, $0.before) || ScienceReading.has(#"^[^.]{0,30}\b(?:total|input|supplied)\b"#, $0.after) }
            var place: Int?
            if isUseful[0] != isUseful[1] { place = isUseful[0] ? 0 : 1 } else if isTotal[0] != isTotal[1] { place = isTotal[0] ? 1 : 0 }
            guard let place else { return nil }
            var changes: [String] = []
            let good = size(amounts[place], in: unit, &changes), all = size(amounts[1 - place], in: unit, &changes)
            guard good < all, good > 0 else { return nil }
            let kind = amounts[0].kind
            if has(#"\bpercentage\b|\bper cent\b|\bas a %"#) {
                return Working(formula: "efficiency = useful \(kind) out ÷ total \(kind) in × 100%", why: "Use", sum: "\(Science.typed(good))/\(Science.typed(all))*100", unit: nil, changes: changes, isSettled: true, sign: "%")
            }
            return done("efficiency = useful \(kind) out ÷ total \(kind) in", "\(Science.typed(good))/\(Science.typed(all))", nil, "As a percentage, \(Science.shown(ScienceReading.tidy((Science.rounded(good / all * 100, 4) ?? 0))))%.", changes)
        }
        // The other two ways round, with the efficiency given as a decimal or a percentage.
        guard amounts.count == 2, let part = amounts.first(where: { $0.kind == "percent" || $0.kind == "number" }), let amount = amounts.first(where: { ["energy", "power"].contains($0.kind) }), let unit = amount.measure,
              amount.kind == name || (name == "work done" && amount.kind == "energy"), ScienceReading.has(#"\befficien"#, part.before) || ScienceReading.has(#"^ efficien"#, part.after) else { return nil }
        let share = part.kind == "percent" ? part.value / 100 : part.value
        guard share > 0, share < 1 else { return nil }
        let first = part.kind == "percent" ? [Step("Write the efficiency as a decimal", "\(part.written)% is \(Science.shown(share)).").hinted(nil, "Divide the percentage by 100.")] : []
        let wantsUseful = ScienceReading.has(#"\buseful|\boutput\b"#, reading.ask), wantsTotal = ScienceReading.has(#"\btotal\b|\binput\b|\bsupplied\b"#, reading.ask)
        guard wantsUseful != wantsTotal, !has(#"\bwast"#) else { return nil }
        let isUseful = near(amount, useful), isTotal = near(amount, total)
        if wantsUseful {
            guard isTotal || !isUseful else { return nil }
            return Working(formula: "useful \(amount.kind) out = efficiency × total \(amount.kind) in", why: "Use", sum: "\(Science.typed(share))*\(Science.typed(amount.value))", unit: unit, before: first)
        }
        guard isUseful, !isTotal else { return nil }
        return Working(formula: "total \(amount.kind) in = useful \(amount.kind) out ÷ efficiency", why: "Use", sum: "\(Science.typed(amount.value))/\(Science.typed(share))", unit: unit, before: first)
    }

    // MARK: Transformers

    private func transformer() -> Working? {
        guard has(#"\btransformer\b|\bcoil\b"#), isPlain(but: #"\befficien\w*"#) else { return nil }
        let first = #"\bprimary\b|\binput\b"#, second = #"\bsecondary\b|\boutput\b"#
        func side(_ amount: Amount) -> String? {
            // "200 turns on the primary coil" has it after, "the primary potential difference is 12 V" before.
            let after = String(amount.after.prefix(45)), before = String(amount.before.suffix(60))
            func find(_ text: String) -> String? {
                let one = ScienceReading.has(first, text), two = ScienceReading.has(second, text)
                return one == two ? nil : one ? "p" : "s"
            }
            if amount.kind == "number", let side = find(after) { return side }
            if let side = find(before) { return side }
            return find(after)
        }
        let turns = amounts.filter { $0.kind == "number" && ScienceReading.has(#"\bturns?\b|\bcoils?\b"#, $0.after + $0.before) }, volts = all("voltage"), currents = all("current")
        if !currents.isEmpty || name == "current" || name == "power" || all("power").count > 0 { return transformed(side) }
        guard turns.count + volts.count == amounts.count, amounts.count == 3, !has(#"\befficien"#) || has(#"\b100 ?% efficien"#) else { return nil }
        var value: [String: Amount] = [:]
        for amount in turns { guard let side = side(amount), value["n" + side] == nil else { return nil }; value["n" + side] = amount }
        for amount in volts { guard let side = side(amount), value["v" + side] == nil else { return nil }; value["v" + side] = amount }
        let askedSide = ScienceReading.has(second, which + " " + reading.ask) ? "s" : ScienceReading.has(first, which + " " + reading.ask) ? "p" : ""
        var changes: [String] = []
        func n(_ key: String) -> String { Science.typed(value[key].map { key.hasPrefix("v") ? size($0, in: Measure("V"), &changes) : $0.value } ?? 1) }
        let missing = ["np", "ns", "vp", "vs"].first { value[$0] == nil }
        guard let missing, askedSide.isEmpty || missing.hasSuffix(askedSide) else { return nil }
        let other = missing.hasSuffix("s") ? "p" : "s", names = ["s": "secondary", "p": "primary"]
        let mine = names[String(missing.last!)]!, theirs = names[other]!
        if missing.hasPrefix("v") {
            guard name == "voltage" else { return nil }
            return Working(formula: "\(mine) p.d. = \(theirs) p.d. × \(mine) turns ÷ \(theirs) turns, from Vₚ/Vₛ = nₚ/nₛ", why: "Use", sum: "\(n("v" + other))*\(n("n" + String(missing.last!)))/\(n("n" + other))", unit: Measure("V"), changes: changes)
        }
        return nil
    }

    /// The power going in and coming out of a transformer that wastes none: V × I is the same on both sides.
    private func transformed(_ side: (Amount) -> String?) -> Working? {
        let told = amounts.filter { !($0.kind == "percent" && $0.value == 100) }
        guard has(#"\b100 ?% efficien|\bideal\b|\bno (?:power|energy) (?:is )?(?:lost|wasted)\b"#) || !has(#"\befficien"#), told.allSatisfy({ ["voltage", "current", "power"].contains($0.kind) }), told.count == 2 || told.count == 3, ["voltage", "current"].contains(name) else { return nil }
        let ask = which + " " + reading.ask, isSecond = ScienceReading.has(#"\bsecondary\b|\boutput\b"#, ask), isFirst = ScienceReading.has(#"\bprimary\b|\binput\b"#, ask)
        guard isSecond != isFirst else { return nil }
        let mine = isSecond ? "s" : "p", names = isSecond ? ("secondary", "primary") : ("primary", "secondary")
        var value: [String: Double] = [:], changes: [String] = []
        for amount in told {
            guard let place = amount.kind == "power" ? (side(amount) ?? "p") : side(amount), let unit = ["voltage": "V", "current": "A", "power": "W"][amount.kind], value[amount.kind + place] == nil else { return nil }
            value[amount.kind + place] = size(amount, in: Measure(unit), &changes)
        }
        let other = isSecond ? "p" : "s", partner = name == "current" ? "voltage" : "current"
        guard let own = value[partner + mine], own > 0 else { return nil }
        let partnerName = partner == "voltage" ? "p.d." : "current", target = name == "voltage" ? "p.d." : "current", unit = Measure(name == "voltage" ? "V" : "A")
        // Its power told, or worked out from the other side.
        if told.count == 2, let power = value["power" + mine] ?? value["power" + other] { return Working(formula: "\(names.0) \(target) = power ÷ \(names.0) \(partnerName)", why: "None of the power is lost, so it's the same on both sides. Use", sum: "\(Science.typed(power))/\(Science.typed(own))", unit: unit, changes: changes) }
        guard told.count == 3, let v = value["voltage" + other], let i = value["current" + other] else { return nil }
        return Working(formula: "\(names.0) \(target) = \(names.1) p.d. × \(names.1) current ÷ \(names.0) \(partnerName), from Vₚ × Iₚ = Vₛ × Iₛ", why: "None of the power is lost, so it's the same on both sides. Use", sum: "\(Science.typed(v))*\(Science.typed(i))/\(Science.typed(own))", unit: unit, changes: changes)
    }

    // MARK: Half-life

    private func halfLife() -> Working? {
        guard has(#"\bhalf[- ]li(?:fe|ves)\b"#), isPlain(but: #"\bremaining\b|\bthen\b|\bpercentage\b"#) else { return nil }
        // (What has decayed, or what it has turned into, is the rest of it: asked for by its own name.)
        let asksGone = ["amount decayed", "fraction decayed"].contains(name)
        guard asksGone || !has(#"\bdecayed\b(?! nuclei)"#) || has(#"\bundecayed\b"#), asksGone || !ScienceReading.has(#"\bformed\b|\bproduced\b|\bmade\b"#, reading.ask) else { return nil }
        let times = all("time")
        func share() -> (value: Double, text: String)? {
            guard let part = amounts.first(where: { $0.kind == "number" && $0.value < 1 && $0.value > 0 && $0.written.contains("/") }) else { return nil }
            return (part.value, part.written)
        }
        let lives = amounts.first { $0.kind == "number" && ScienceReading.has(#"^ half[- ]li"#, $0.after) }
        let others = amounts.filter { a in a.kind != "time" && a.place != lives?.place }
        // How many of them have gone by, from what's left.
        if name == "half-lives" {
            if others.count == 2, times.isEmpty, lives == nil, others[0].kind == others[1].kind, let (first, last) = fromTo(others), let unit = first.measure ?? Optional(Measure.none), first.value > last.value, last.value > 0 {
                let ratio = ScienceReading.tidy(first.value / last.size(in: unit)), count = log2(ratio)
                guard ratio.isFinite, abs(count - count.rounded()) < 1e-9 else { return nil }
                return Working(formula: "each half-life halves it", why: "\(first.shown) ÷ \(last.shown) is \(Science.shown(ratio)), which is 2 multiplied by itself \(Int(count.rounded())) times:", sum: "\(Int(count.rounded()))", unit: nil, isSettled: true, title: "Count the half-lives", how: "Each half-life halves it. Halve \(first.shown) again and again until you reach \(last.shown), and count the halvings.")
            }
            guard others.isEmpty, lives == nil, times.count == 2, let life = times.first(where: { ScienceReading.has(#"\bhalf[- ]life\b[^.]*$"#, $0.before) }), let gone = times.first(where: { $0.place != life.place }), let unit = life.measure else { return nil }
            return Working(formula: "number of half-lives = time ÷ half-life", why: "Use", sum: "\(Science.typed(gone.size(in: unit)))/\(Science.typed(life.value))", unit: nil, isSettled: true)
        }
        // The half-life from how far it falls.
        if name == "half-life" {
            guard times.count == 1, lives == nil, let unit = times[0].measure else { return nil }
            var count: Double?, words = "", how: String?
            if others.count == 2, others[0].kind == others[1].kind, let (first, last) = fromTo(others), first.value > last.value, last.value > 0 {
                count = log2(first.value / last.size(in: first.measure ?? .none)); words = "\(first.written) halves to \(last.written)"; how = "Halve \(first.shown) again and again until you reach \(last.shown), and count the halvings."
            } else if others.count == 1, let part = share(), others[0].place == amounts.first(where: { $0.written == part.text })?.place { count = -log2(part.value); words = "It halves to \(part.text) of what it was"; how = "Start with all of it and keep halving until you reach \(part.text). Count the halvings." }
            guard let count, count >= 0.999, abs(count - count.rounded()) < 1e-9 else { return nil }
            let whole = Int(count.rounded())
            return Working(formula: "half-life = time ÷ number of half-lives", why: "Use", sum: "\(Science.typed(times[0].value))/\(whole)", unit: unit, before: [Step("Count the half-lives", "\(words) in \(whole) half-li\(whole == 1 ? "fe" : "ves"): halve again and again, and count.").hinted(nil, how)])
        }
        // Which time is the half-life, and which has gone by.
        var life: Amount?, gone: Amount?
        for time in times {
            if ScienceReading.has(#"\bhalf[- ]life\b[^.]*$"#, time.before) || ScienceReading.has(#"^ half[- ]life\b"#, time.after), !ScienceReading.has(#"\bafter\b[^.]*$"#, time.before) { guard life == nil else { return nil }; life = time } else { guard gone == nil else { return nil }; gone = time }
        }
        // How long until it's a given part of what it was.
        if name == "time" {
            guard let life, gone == nil, lives == nil, let unit = life.measure else { return nil }
            var count: Double?, how: String?
            if others.count == 1, let part = share() { count = -log2(part.value); how = "Start with all of it and keep halving until you reach \(part.text). Count the halvings." } else if others.count == 2, others[0].kind == others[1].kind, let (first, last) = fromTo(others), first.value > last.value, last.value > 0 { count = log2(first.value / last.value); how = "Halve \(first.shown) again and again until you reach \(last.shown), and count the halvings." }
            guard let count, abs(count - count.rounded()) < 1e-9, count > 0.5 else { return nil }
            return Working(formula: "time = number of half-lives × half-life", why: "Use", sum: "\(Int(count.rounded()))*\(Science.typed(life.value))", unit: unit, before: [Step("Count the half-lives", "Halving \(Int(count.rounded())) times gets there.").hinted(nil, how)])
        }
        var count: Double
        var lead: [Step] = []
        if let lives, times.isEmpty { count = lives.value } else if let life, let gone, lives == nil, let unit = life.measure, let other = gone.measure, unit.isLike(other) {
            let passed = gone.size(in: unit)
            count = passed / life.value
            lead.append(Step("Count the half-lives", "How many half-lives fit in the time.", [MathLine(.symbol("\(Science.shown(passed)) ÷ \(life.written)"), Science.plain(count))]))
        } else { return nil }
        guard count > 0 else { return nil }
        let halvings = abs(count - count.rounded()) < 1e-9 ? String(Int(count.rounded())) : Science.typed(count)
        // A fraction or percentage of what there was.
        if others.isEmpty, name == "fraction decayed", halvings.count <= 2 {
            let whole = "0.5^\(halvings)"
            if has(#"\bpercentage\b"#) { return Working(formula: "part decayed = 100% − (½)ⁿ × 100% after n half-lives", why: "Whatever isn't left has decayed. Use", sum: "100-\(whole)*100", unit: nil, before: lead, isSettled: true, sign: "%") }
            return Working(formula: "part decayed = 1 − (½)ⁿ after n half-lives", why: "Whatever isn't left has decayed. Use", sum: "1-\(whole)", unit: nil, before: lead, also: "As a fraction, \(Int(pow(2, count.rounded())) - 1)/\(Int(pow(2, count.rounded()))).", isSettled: true)
        }
        if others.isEmpty {
            guard name == "fraction left", has(#"\bremain|\bleft\b|\bundecayed\b|\bstill\b"#), halvings.count <= 2 else { return nil }
            if has(#"\bpercentage\b"#) { return Working(formula: "part left = (½)ⁿ × 100% after n half-lives", why: "Use", sum: "0.5^\(halvings)*100", unit: nil, before: lead, isSettled: true, sign: "%") }
            return Working(formula: "part left = (½)ⁿ after n half-lives", why: "Use", sum: "0.5^\(halvings)", unit: nil, before: lead, also: "As a fraction, 1/\(Int(pow(2, count.rounded()))).", isSettled: true)
        }
        guard others.count == 1, ["mass", "frequency", "number"].contains(others[0].kind), ["activity", "mass", "amount left", "amount decayed"].contains(name), others[0].value >= 1 || others[0].kind == "mass" else { return nil }
        if name == "amount decayed" {
            guard let expr = Parser.expression("\(Science.typed(others[0].value))*0.5^\(halvings)"), let left = expr.evaluate() else { return nil }
            lead.append(Step("Find how much is left", "Halve it once for each half-life.", [MathLine(expr, Science.plain(ScienceReading.tidy(left)), suffix: others[0].measure?.name)]))
            return Working(formula: "amount decayed = amount at the start − amount left", why: "Whatever isn't left has decayed. Use", sum: "\(Science.typed(others[0].value))-\(Science.typed(others[0].value))*0.5^\(halvings)", unit: others[0].measure, before: lead)
        }
        return Working(formula: "amount left = amount at the start × (½)ⁿ after n half-lives", why: "Use", sum: "\(Science.typed(others[0].value))*0.5^\(halvings)", unit: others[0].measure, before: lead)
    }

    // MARK: Gases, echoes, collisions, waves

    private func gas() -> Working? {
        let pressures = all("pressure"), volumes = all("volume")
        guard ["pressure", "volume"].contains(name), pressures.count + volumes.count == amounts.count, amounts.count == 3, !pressures.isEmpty, !volumes.isEmpty,
              has(#"\bconstant temperature\b|\btemperature (?:is|stays|remains|does)\b[^.]*\b(?:constant|same|change)\b|\bsame temperature\b"#), isPlain(but: #"\bnot change\b|\bthen\b|\breduced? to\b|\bdecreased? to\b"#) else { return nil }
        let pair = pressures.count == 2 ? pressures : volumes, single = pressures.count == 2 ? volumes[0] : pressures[0]
        guard name == (pressures.count == 2 ? "volume" : "pressure"), let unit = pair[0].measure, let own = single.measure, which == "new" || which == "final" || which == "" else { return nil }
        // The one it ends at: "is compressed to 40 cm³", "until its volume is", "the new pressure is".
        func isLast(_ a: Amount) -> Bool { ScienceReading.has(#"\bto (?:a |an )?(?:\w+ ){0,4}$|\b(?:new|final|until|becomes|now)\b[^.]*$"#, a.before) && !ScienceReading.has(#"\bfrom (?:a )?(?:\w+ ){0,3}$"#, a.before) }
        let last = pair.map(isLast)
        guard last[0] != last[1] else { return nil }
        let after = last[0] ? pair[0] : pair[1], before = last[0] ? pair[1] : pair[0]
        var changes: [String] = []
        let end = size(after, in: unit, &changes), start = size(before, in: unit, &changes)
        guard end > 0 else { return nil }
        let other = pressures.count == 2 ? "pressure" : "volume"
        return Working(formula: "new \(name) = old \(name) × old \(other) ÷ new \(other), from p₁V₁ = p₂V₂", why: "At a constant temperature, use", sum: "\(Science.typed(single.value))*\(Science.typed(start))/\(Science.typed(end))", unit: own, changes: changes)
    }

    /// A sound that goes there and back covers the distance twice.
    private func echo() -> Working? {
        guard has(#"\becho|\breflect|\bsonar\b|\bpulse\b"#), isPlain(but: #"\bback\b|\breturn\w*|\bthen\b"#), !has(#"\bsatellite\b.*\bearth\b.*\bsatellite\b"#), amounts.count == 2 else { return nil }
        var changes: [String] = []
        let metre = Measure("m"), second = Measure("s"), speed = Science.Question.measure("m/s")!
        // The time has to be for there and back.
        guard has(#"\becho|\breturn|\bback\b|\breceiv|\bdetect|\bheard\b"#) else { return nil }
        // All the way there and back is what the sound itself goes.
        if name == "distance", ScienceReading.has(#"\b(?:travell?ed|covered|moved|gone) by (?:the |this )?(?:\w+ )?(?:pulses?|sound|waves?|ultrasound|signal|echo|light|beam)\b|\btotal distance\b|^how far (?:does|did|has|have) the (?:\w+ )?(?:pulse|sound|wave|ultrasound|signal|light|beam)s? (?:travel|go)"#, reading.ask), let v = one("speed"), let t = one("time") {
            return Working(formula: "distance = speed × time", why: "It's the whole way there and back that the sound travels, so nothing's halved. Use", sum: "\(Science.typed(size(v, in: speed, &changes)))*\(Science.typed(size(t, in: second, &changes)))", unit: metre, changes: changes)
        }
        if ["distance", "depth", "height"].contains(name), let v = one("speed"), let t = one("time") {
            return Working(formula: "distance = speed × time ÷ 2", why: "The sound goes there and back, so it's half as far:", sum: "\(Science.typed(size(v, in: speed, &changes)))*\(Science.typed(size(t, in: second, &changes)))/2", unit: metre, changes: changes)
        }
        guard let s = one("length"), has(#"\becho\b"#) else { return nil }
        if name == "speed", let t = one("time") { return Working(formula: "speed = 2 × distance ÷ time", why: "The sound goes there and back, so it's twice as far:", sum: "2*\(Science.typed(size(s, in: metre, &changes)))/\(Science.typed(size(t, in: second, &changes)))", unit: speed, changes: changes) }
        if name == "time", let v = one("speed") { return Working(formula: "time = 2 × distance ÷ speed", why: "The sound goes there and back, so it's twice as far:", sum: "2*\(Science.typed(size(s, in: metre, &changes)))/\(Science.typed(size(v, in: speed, &changes)))", unit: second, changes: changes) }
        return nil
    }

    private func collision() -> Working? {
        guard name == "speed", has(#"\bstick(?:s)? together\b|\bjoin(?:s)? together\b|\bcouple|\block together\b|\bmoves? (?:off |on )?together\b|\bembed"#), isPlain(but: #"\bthen\b|\bcombined\b|\bback\b|\bopposite directions?\b"#) else { return nil }
        let masses = all("mass"), speeds = all("speed")
        // Both moving: each mass with the speed told straight after it.
        if masses.count == 2, speeds.count == 2, amounts.map(\.kind) == ["mass", "speed", "mass", "speed"], !has(#"\bafter(?:wards)?\b[^.]*\bat \d|\bstationary\b|\bat rest\b"#) {
            let isAgainst = has(#"\bopposite directions?\b|\btowards each other\b|\bhead[- ]on\b"#), isBehind = has(#"\bsame direction\b|\bbehind\b|\bcatches up\b"#)
            guard isAgainst != isBehind else { return nil }
            var changes: [String] = []
            let m = masses.map { size($0, in: Measure("kg"), &changes) }, v = speeds.map { size($0, in: Science.Question.measure("m/s")!, &changes) }
            let first = ScienceReading.tidy(m[0] * v[0]), second = ScienceReading.tidy(m[1] * v[1]), total = ScienceReading.tidy(isAgainst ? abs(first - second) : first + second)
            guard total >= 0, let expr = Parser.expression("\(Science.typed(isAgainst ? max(first, second) : first))\(isAgainst ? "-" : "+")\(Science.typed(isAgainst ? min(first, second) : second))") else { return nil }
            return Working(formula: "speed after = total momentum ÷ total mass", why: "Momentum is the same before and after, and now they move as one. Use", sum: "\(Science.typed(total))/(\(Science.typed(m[0]))+\(Science.typed(m[1])))", unit: Science.Question.measure("m/s"),
                           before: Science.unitSteps(changes) + [Step("Find the momentum of each", "Use momentum = mass × velocity: \(Science.shown(m[0])) × \(Science.shown(v[0])) = \(Science.shown(first)) kg m/s and \(Science.shown(m[1])) × \(Science.shown(v[1])) = \(Science.shown(second)) kg m/s.").hinted(nil, "Use momentum = mass × velocity."),
                                                                               Step("Find the total momentum", isAgainst ? "They move in opposite directions, so take one from the other." : "They move the same way, so add them.", [MathLine(expr, Science.plain(total), suffix: "kg m/s")])])
        }
        guard !has(#"\bopposite\b|\btowards each other\b|\bhead[- ]on\b"#) else { return nil }
        guard masses.count == 2, speeds.count == 1, amounts.count == 3 else { return nil }
        // Which one is still: the word stands with its mass, before or after it.
        let still = #"\bstationary\b|\bat rest\b|\bnot moving\b"#
        let isStill = masses.map { mass -> Bool in
            let after = mass.after.components(separatedBy: ",")[0]
            return ScienceReading.has(still, mass.before) || ScienceReading.has(#"^[^,]{0,40}(?:\bis stationary\b|\bat rest\b|\bwhich is stationary\b|\bthat is stationary\b)"#, after)
        }
        guard isStill[0] != isStill[1] else { return nil }
        var changes: [String] = []
        let unit = Measure("kg"), a = size(masses[isStill[0] ? 1 : 0], in: unit, &changes), b = size(masses[isStill[0] ? 0 : 1], in: unit, &changes), v = size(speeds[0], in: Science.Question.measure("m/s")!, &changes)
        return Working(formula: "velocity after = momentum before ÷ total mass", why: "Momentum is the same before and after, and only one is moving at first. Use", sum: "\(Science.typed(a))*\(Science.typed(v))/(\(Science.typed(a))+\(Science.typed(b)))", unit: Science.Question.measure("m/s"), changes: changes)
    }

    /// So many waves in so many seconds.
    private func waves() -> Working? {
        guard name == "frequency" || name == "period", amounts.count == 2, let time = one("time"), let count = one("number"), ScienceReading.has(#"^ (?:complete |full )?(?:waves?|oscillations?|swings?|vibrations?|cycles?|wavelengths?|revolutions?)\b"#, count.after), isPlain() else { return nil }
        var changes: [String] = []
        let t = Science.typed(size(time, in: Measure("s"), &changes)), n = Science.typed(count.value)
        return name == "frequency" ? Working(formula: "frequency = number of waves ÷ time", why: "Use", sum: "\(n)/\(t)", unit: Measure("Hz"), changes: changes) : Working(formula: "time period = time ÷ number of waves", why: "Use", sum: "\(t)/\(n)", unit: Measure("s"), changes: changes)
    }

    private func magnified() -> Working? {
        guard has(#"\bmagnif"#), isPlain(), amounts.count == 2 else { return nil }
        let lengths = all("length"), real = #"\b(?:real|actual|true)\b|\bobject\b|\bspecimen\b"#, image = #"\bimage\b|\bphotograph\b|\bdrawing\b|\bdiagram\b|\bmicrograph\b"#
        func side(_ a: Amount) -> String? {
            // ("36 mm long in an image", as well as "the image is 36 mm long".)
            let after = #"^ (?:long |wide |in length |in width |across )?(?:in|on) (?:an? |the |this )?(?:\w+ )?"#
            let isImage = ScienceReading.has(image, a.before) || ScienceReading.has(after + "(?:image|photograph|drawing|diagram|micrograph)\\b", a.after), isReal = ScienceReading.has(real, a.before) && !isImage
            return isReal == isImage ? nil : isReal ? "real" : "image"
        }
        var changes: [String] = []
        if name == "magnification" {
            guard lengths.count == 2, let first = side(lengths[0]) ?? side(lengths[1]).map({ $0 == "real" ? "image" : "real" }), side(lengths[1]) != first else { return nil }
            let picture = first == "image" ? lengths[0] : lengths[1], thing = first == "image" ? lengths[1] : lengths[0]
            guard let unit = thing.measure else { return nil }
            return Working(formula: "magnification = image size ÷ real size", why: "In the same units, use", sum: "\(Science.typed(size(picture, in: unit, &changes)))/\(Science.typed(size(thing, in: unit, &changes)))", unit: nil, changes: changes, isSettled: true)
        }
        guard lengths.count == 1, let times = one("number"), times.value > 1, let unit = lengths[0].measure, let have = side(lengths[0]) else { return nil }
        if have == "image", ScienceReading.has(real, reading.ask) { return Working(formula: "real size = image size ÷ magnification", why: "Use", sum: "\(Science.typed(lengths[0].value))/\(Science.typed(times.value))", unit: unit) }
        if have == "real", ScienceReading.has(image, reading.ask) { return Working(formula: "image size = real size × magnification", why: "Use", sum: "\(Science.typed(lengths[0].value))*\(Science.typed(times.value))", unit: unit) }
        return nil
    }

    // MARK: Paying for electricity, stopping, and springs in proportion

    private func cost() -> Working? {
        let prices = all("price")
        // Energy in kilowatt-hours, where that's what it's asked in.
        guard name == "cost", prices.count == 1, let price = prices[0].measure, price.parts.contains(where: { $0.symbol == "kWh" }), isPlain() else { return nil }
        var changes: [String] = [], sum: String
        if amounts.count == 2, let energy = one("energy") { sum = Science.typed(size(energy, in: Measure("kWh"), &changes)) }
        else if amounts.count == 3, let power = one("power"), let time = one("time") {
            guard !has(#"\ba day\b|\bper day\b|\bdaily\b|\ba week\b"#) else { return nil }
            sum = Science.typed(size(power, in: Measure("kW"), &changes)) + "*" + Science.typed(size(time, in: Measure("h"), &changes))
        } else { return nil }
        let isPence = price.parts.contains { $0.symbol == "p" }
        sum += "*" + Science.typed(prices[0].value)
        guard let total = Parser.expression(sum)?.evaluate() else { return nil }
        // Above a pound, in pounds.
        if isPence, total >= 100, reading.wanted == nil || reading.wanted == Measure("£") {
            return Working(formula: "cost = energy in kWh × price per kWh, then ÷ 100 for pounds", why: "Use", sum: sum + "/100", unit: Measure("£"), changes: changes, isSettled: true)
        }
        return Working(formula: "cost = energy in kWh × price per kWh", why: "Use", sum: sum, unit: Measure(isPence ? "p" : "£"), changes: changes)
    }

    private func stopping() -> Working? {
        guard name == "stopping distance", all("length").count == 2, amounts.count == 2, isPlain(but: #"\btotal\b"#), let unit = amounts[0].measure else { return nil }
        func part(_ a: Amount) -> String? { ["thinking", "braking", "stopping"].first { ScienceReading.has("\\b\($0) distance\\b[^.]*$", a.before) } }
        guard let first = part(amounts[0]), let second = part(amounts[1]), first != second else { return nil }
        let wanted = ["thinking", "braking", "stopping"].first { reading.ask.contains($0) }
        guard let wanted, wanted != first, wanted != second else { return nil }
        var changes: [String] = []
        let a = size(amounts[0], in: unit, &changes), b = size(amounts[1], in: unit, &changes)
        if wanted == "stopping" { return Working(formula: "stopping distance = thinking distance + braking distance", why: "Use", sum: "\(Science.typed(a))+\(Science.typed(b))", unit: unit, changes: changes) }
        let whole = first == "stopping" ? a : b, other = first == "stopping" ? b : a
        guard whole > other else { return nil }
        return Working(formula: "\(wanted) distance = stopping distance − \(first == "stopping" ? second : first) distance", why: "Use", sum: "\(Science.typed(whole))-\(Science.typed(other))", unit: unit, changes: changes)
    }

    /// "6 N gives an extension of 4 cm. Work out the extension when the force is 15 N."
    private func proportional() -> Working? {
        guard has(#"\bdirectly proportional\b"#), amounts.count == 3, isPlain() else { return nil }
        let kinds = ["force": "force", "weight": "force", "extension": "length", "current": "current", "voltage": "voltage", "distance": "length", "mass": "mass"]
        guard let kind = kinds[name], all(kind).count == 1, let known = all(kind).first, let unit = known.measure else { return nil }
        let others = amounts.filter { $0.kind != kind }
        guard others.count == 2, others[0].kind == others[1].kind, let own = others[0].measure, amounts[2].place != known.place, amounts[2].place == others[1].place else { return nil }
        var changes: [String] = []
        let first = size(others[0], in: own, &changes), second = size(others[1], in: own, &changes)
        guard first > 0 else { return nil }
        return Working(formula: "\(known.shown) × \(Science.shown(second)) ÷ \(Science.shown(first))", why: "In direct proportion, both are multiplied by the same number:", sum: "\(Science.typed(known.value))*\(Science.typed(second))/\(Science.typed(first))", unit: unit, changes: changes)
    }

    /// "The scale is 1 cm to 5 km", and salt in so much water: three amounts, two of a kind.
    private func scale() -> Working? {
        guard amounts.count == 3, isPlain() else { return nil }
        var changes: [String] = []
        if has(#"\bscale\b"#), ["distance", "size"].contains(name) || name == "length", all("length").count == 3, ScienceReading.has(#"^ ?(?:to|represents|is|=|for|on the map (?:represents|is))\b[^.]{0,20}$"#, amounts[1].before),
           let small = amounts[0].measure, let large = amounts[1].measure, let third = amounts[2].measure, small.size < large.size {
            // The third is on the map if it's in the map's units, and the ground's distance is asked for.
            let onMap = third == small && !ScienceReading.has(#"\bon the map\b"#, reading.ask.components(separatedBy: " is ")[0])
            guard onMap || (third == large && ScienceReading.has(#"\bon the map\b"#, reading.ask)) else { return nil }
            let a = size(amounts[0], in: small, &changes), b = size(amounts[1], in: large, &changes), c = amounts[2].value
            guard a > 0, b > 0 else { return nil }
            return onMap ? Working(formula: "real distance = map distance × \(Science.shown(b)) ÷ \(Science.shown(a))", why: "Use", sum: "\(Science.typed(c))*\(Science.typed(b))/\(Science.typed(a))", unit: large)
                : Working(formula: "map distance = real distance × \(Science.shown(a)) ÷ \(Science.shown(b))", why: "Use", sum: "\(Science.typed(c))*\(Science.typed(a))/\(Science.typed(b))", unit: small)
        }
        // "5 g of salt in 200 cm³. How much salt is there in 1000 cm³?"
        guard has(#"\bsolution\b|\bdissolv|\bcontains?\b"#), ["mass", "volume", "amount"].contains(name) || ScienceReading.has(#"^how much \w+ (?:is|would be|will be)(?: there)? in$|^how much \w+ (?:is|would be|will be)\b"#, reading.ask),
              amounts[0].kind == "mass", amounts[1].kind == "volume", amounts[2].kind == "volume", ScienceReading.has(#"\bin (?:every )?$"#, amounts[1].before), reading.ask.contains(amounts[2].before.suffix(8)), let unit = amounts[1].measure, let own = amounts[0].measure else { return nil }
        let first = size(amounts[1], in: unit, &changes), second = size(amounts[2], in: unit, &changes)
        guard first > 0 else { return nil }
        return Working(formula: "mass = \(amounts[0].shown) × \(Science.shown(second)) ÷ \(Science.shown(first))", why: "The same solution has the same mass in every cm³:", sum: "\(Science.typed(amounts[0].value))*\(Science.typed(second))/\(Science.typed(first))", unit: own, changes: changes)
    }
}
