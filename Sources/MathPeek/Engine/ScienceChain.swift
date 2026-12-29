import Foundation

/// Science questions that take more than one step. What's told is laid out by name (the mass, the speed before, the time), with the
/// formulas that hold in that situation, and each formula whose amounts are known gives the next one, until what's asked for is found.
/// An answer counts only if every amount told went into it, and if every way of reaching it agrees.
struct ScienceChain {
    typealias Amount = ScienceReading.Amount

    struct Rule {
        var gives: String
        /// "{m}*{a}", with the names of what goes in.
        var sum: String
        var unit: String
        /// "force = mass × acceleration"
        var formula: String
        /// What the step is called when it comes on the way to the answer.
        var title: String
        /// A sentence before the formula, where the reason isn't plain.
        var why: String
        var needs: [String]
    }

    struct Fact {
        var value: Double
        /// Which of the amounts told it rests on.
        var used: Set<Int>
        var steps: [Step] = []
        var how: (rule: Rule, sum: String)?
    }

    private(set) var facts: [String: [Fact]] = [:]
    private var rules: [Rule] = []
    private var told: Set<Int> = []
    var changes: [String] = []
    /// Steps that come before any formula, by the amount they made.
    private var isBroken = false

    /// An amount told in the question. The same name twice is two things confused.
    mutating func tell(_ name: String, _ value: Double, _ place: Int? = nil, steps: [Step] = []) {
        if facts[name] != nil { isBroken = true }
        if let place { told.insert(place) }
        facts[name] = [Fact(value: value, used: place.map { [$0] } ?? [], steps: steps)]
    }

    mutating func rule(_ gives: String, _ sum: String, _ unit: String, _ formula: String, title: String, why: String = "") {
        let needs = ScienceReading.matches(#"\{(\w+)\}"#, sum).map { $0[1] }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        rules.append(Rule(gives: gives, sum: sum, unit: unit, formula: formula, title: title, why: why, needs: needs))
    }

    /// The working for one of the names, or nil where it can't be found from everything that's told.
    mutating func solve(_ target: String, isSigned: Bool = false) -> Science.Working? {
        guard !isBroken, facts[target] == nil else { return nil }
        let given = Set(facts.keys)
        for _ in 0..<5 {
            var isNew = false
            for rule in rules where !rule.needs.contains(target) {
                guard rule.needs.allSatisfy({ facts[$0] != nil }) else { continue }
                for inputs in choices(rule.needs) {
                    let used = inputs.values.reduce(into: Set<Int>()) { $0.formUnion($1.used) }
                    var sum = rule.sum
                    for (name, fact) in inputs { sum = sum.replacingOccurrences(of: "{\(name)}", with: Science.typed(fact.value)) }
                    guard let expr = Parser.expression(sum), let raw = expr.evaluate(), raw.isFinite else { continue }
                    let value = ScienceReading.tidy(raw)
                    // What's told and what follows from the rest have to be the same: otherwise something was taken for what it isn't.
                    if let known = facts[rule.gives]?.first, given.contains(rule.gives) {
                        if known.used.isDisjoint(with: used) || !used.isSubset(of: known.used), abs(known.value - value) > 5e-3 * max(abs(known.value), abs(value)) { return nil }
                        continue
                    }
                    if !isSigned, value < 0 { continue }
                    if let same = facts[rule.gives]?.first(where: { $0.used == used }) {
                        if abs(same.value - value) > 1e-6 * max(abs(same.value), abs(value)) { return nil }
                        continue
                    }
                    guard (facts[rule.gives]?.count ?? 0) < 4 else { continue }
                    var steps: [Step] = []
                    for name in rule.needs { for step in inputs[name]!.steps where !steps.contains(where: { $0.id == step.id }) { steps.append(step) } }
                    let unit = rule.unit.isEmpty ? nil : Science.Question.measure(rule.unit)
                    let own = Step(rule.title, (rule.why.isEmpty ? "" : rule.why + " ") + "Use \(rule.formula).", [MathLine(expr, Science.plain(value), suffix: unit?.name)])
                    facts[rule.gives, default: []].append(Fact(value: value, used: used, steps: steps + (rule.gives == target ? [] : [own]), how: (rule, sum)))
                    isNew = true
                }
            }
            if !isNew { break }
        }
        let full = (facts[target] ?? []).filter { $0.used == told && $0.how != nil }
        guard let best = full.min(by: { $0.steps.count < $1.steps.count }), let how = best.how,
              full.allSatisfy({ abs($0.value - best.value) <= 5e-3 * max(abs($0.value), abs(best.value)) }) else { return nil }
        let first = changes.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return .init(formula: how.rule.formula, why: (how.rule.why.isEmpty ? "" : how.rule.why + " ") + (best.steps.isEmpty ? "Use" : "Then use"), sum: how.sum, unit: how.rule.unit.isEmpty ? nil : Science.Question.measure(how.rule.unit),
                     before: Science.unitSteps(first) + best.steps)
    }

    /// Every way of taking one fact for each name.
    private func choices(_ names: [String]) -> [[String: Fact]] {
        var all: [[String: Fact]] = [[:]]
        for name in names {
            all = all.flatMap { chosen in (facts[name] ?? []).map { fact in chosen.merging([name: fact]) { $1 } } }
            if all.count > 24 { return Array(all.prefix(24)) }
        }
        return all
    }
}

// MARK: - What each situation tells

extension Science.Question {
    private typealias Chain = ScienceChain

    /// Whether the change in something is asked for, and not how much there is of it.
    var asksChange: Bool { ScienceReading.has(#"\b(?:change|gain|increase|decrease|loss|reduction|rise|drop) (?:in|of)\b"#, which + " " + reading.ask) || ScienceReading.has(#"\b(?:lost|gained)\b"#, reading.ask) }

    /// The numbers that only count what's been told already: "the two trucks", "both cars".
    func counting(_ amount: Science.Amount) -> Bool { amount.kind == "number" && amount.measure == nil && ScienceReading.has(#"\b(?:the|these|those|its|his|her|their) $"#, amount.before) && amount.value <= 4 && ScienceReading.has(#"^ (?:\w+ )?[a-z]+s\b"#, amount.after) }

    static let fromRest = #"\bfrom rest\b|\bfrom (?:a )?stationary\b|\bstart(?:s|ed|ing)? (?:at|from) rest\b|\binitially (?:at rest|stationary)\b|\bfrom a standstill\b|\bfrom a standing start\b"#
    static let toRest = #"\bto rest\b|\bto a (?:complete )?(?:stop|halt|standstill)\b|\bstops\b|\bstopped\b|\bto stop\b|\bstopping\b(?! distance)"#
    static let comesBack = #"\brebound|\bbounc|\bopposite direction\b|\brevers(?:e|es|ed|ing)\b|\bback (?:at|with|along|in|towards|the way)\b|\bback\b"#
    static let sameSpeed = #"\b(?:the )?same speed\b|\bspeed (?:stays|remains|is) (?:the same|unchanged|constant)\b|\bspeed does(?:n't| not) change\b|\bwithout (?:any )?(?:loss|change) (?:of|in) (?:its )?(?:speed|kinetic energy)\b|\bequal speed\b"#

    func chained() -> Science.Working? {
        for net in [moving, falling2, electrical, heating, springs, rippling, standing] { if let working = net() { return working } }
        return nil
    }

    private func put(_ amount: Science.Amount, _ unit: String, _ chain: inout Chain) -> Double { size(amount, in: Science.Question.measure(unit)!, &chain.changes) }
    private func index(_ amount: Science.Amount) -> Int { amounts.firstIndex { $0.place == amount.place } ?? -1 }

    // MARK: Something speeding up, slowing down or coming back

    private func moving() -> Science.Working? {
        let kinds: Set<String> = ["mass", "speed", "time", "length", "acceleration", "force", "energy", "momentum"]
        guard amounts.allSatisfy({ kinds.contains($0.kind) }), all("speed").count <= 2, ["mass", "time", "length", "acceleration", "energy", "momentum"].allSatisfy({ all($0).count <= 1 }), all("force").count <= 2,
              ["acceleration", "deceleration", "speed", "time", "distance", "stopping distance", "force", "kinetic energy", "energy", "work done", "momentum", "mass", "power"].contains(name) else { return nil }
        guard !has(#"\bfall|\bfell\b|\bdrop|\blift|\brais|\bvertical|\bupwards?\b|\bdownwards?\b|\bgravit|\bg ?=|\bweigh|\brocket|\bparachut|\bthrown up|\bclimb|\bcollid|\bcollision\b|\bstick|\btogether\b|\bexplo|\brecoil|\bheight\b|\bpotential energy\b|\bfree fall\b|\bcircular\b|\bconstant (?:speed|velocity)\b|\bsteady speed\b|\bthinking\b|\breaction time\b|\breact|\baverage (?:speed|velocity)\b|\bspring\b|\bcharge\b|\bbullet leaves|\btrailer\b|\btow"#) else { return nil }
        let back = has(Self.comesBack), forces = all("force")
        let isForward = forces.map { ScienceReading.has(#"\b(?:driving|forward|thrust|engine|motor|push(?:es|ed|ing)?|pull(?:s|ed|ing)?|applied)\b"#, $0.before) || ScienceReading.has(#"^ (?:driving |forward |forwards )?(?:force )?(?:from the engine|forwards?|to the right)\b"#, $0.after) }
        let against = #"\bfriction\w*|\bresisti(?:ve|ng)(?: forces?)?|\bresistances?\b|\bair resistance\b|\bdrag\b|\bbackwards?\b"#
        let isAgainst = forces.map { ScienceReading.has(against, $0.before) || ScienceReading.has(#"^ (?:of )?(?:friction\w*|drag|(?:air )?resistance|resistive force|resisting force|frictional force)\b"#, $0.after) }
        guard isPlain(but: Self.comesBack + #"|\blost\b|\bloses?\b|\btotal\b|\bincreased? by\b|\breduced? (?:by|to)\b|\bdecreased? by\b|\bdoubles from\b|\bopposite direction"# + (forces.count == 2 ? "|" + against : "")) else { return nil }
        var chain = Chain()
        for (kind, letter, unit) in [("mass", "m", "kg"), ("time", "t", "s"), ("length", "s", "m")] { if let one = one(kind) { chain.tell(letter, put(one, unit, &chain), index(one)) } }
        // The speeds before and after.
        let isFromRest = has(Self.fromRest) || has(#"\bstationary\b(?! (?:car|object|target|truck|trolley|ball|wall))"#) && !has(Self.toRest), isToRest = has(Self.toRest)
        guard !(isFromRest && isToRest) else { return nil }
        let speeds = all("speed")
        var u: Double?, v: Double?
        if speeds.count == 2 {
            guard !isFromRest, !isToRest else { return nil }
            var pair = fromTo(speeds)
            if pair == nil, back, ScienceReading.has(Self.comesBack, speeds[1].before + " " + speeds[1].after) { pair = (speeds[0], speeds[1]) }
            guard let pair else { return nil }
            u = put(pair.0, "m/s", &chain); v = put(pair.1, "m/s", &chain)
            chain.tell("u", u!, index(pair.0)); chain.tell("v", v!, index(pair.1))
        } else {
            if isFromRest { u = 0; chain.tell("u", 0) }
            if isToRest { v = 0; chain.tell("v", 0) }
            if let only = speeds.first {
                let size = put(only, "m/s", &chain)
                if ScienceReading.has(#"\bby (?:about )?$"#, only.before) { chain.tell("dv", size, index(only)) }
                else if back {
                    guard has(Self.sameSpeed), !isFromRest, !isToRest else { return nil }
                    u = size; v = size; chain.tell("u", size, index(only)); chain.tell("v", size)
                } else if isFromRest { v = size; chain.tell("v", size, index(only)) } else if isToRest { u = size; chain.tell("u", size, index(only)) }
                else {
                    let isStart = ScienceReading.has(#"\bfrom (?:a (?:speed|velocity) of )?$|\binitial(?:ly)?\b[^.]*$|\b(?:travell?ing|moving|driving|running|cycling) at (?:a (?:speed|velocity) of )?$"#, only.before), isEnd = ScienceReading.has(#"\bto (?:a (?:final )?(?:speed|velocity) of )?$|\bfinal\b[^.]*$|\breach(?:es|ing)? (?:a (?:speed|velocity) of )?$"#, only.before)
                    guard isStart != isEnd else { return nil }
                    if isStart { u = size; chain.tell("u", size, index(only)) } else { v = size; chain.tell("v", size, index(only)) }
                }
            }
        }
        // Nothing about its speed changing: that's another kind of question.
        guard isFromRest || isToRest || speeds.count == 2 || back && speeds.count == 1 || has(#"accelerat|decelerat|\bbrak|\bslows|\bspeeds up|\bspeed (?:increases|decreases)|\bchange in (?:speed|velocity|momentum)|\bresultant\b"#) || forces.count == 2 else { return nil }
        let slowing = has(#"\bdecelerat|\bbrak|\bslows|\bslowed\b|\bslowing\b"#) || isToRest || (u != nil && v != nil && v! < u!)
        if slowing, has(#"\baccelerat"#), !has(#"\bdecelerat"#), !isToRest { return nil }
        if let rate = one("acceleration") {
            guard !back else { return nil }
            chain.tell("a", abs(put(rate, "m/s²", &chain)), index(rate))
        }
        if let energy = one("energy") {
            guard ScienceReading.has(#"\bkinetic\b"#, energy.before + energy.after), isToRest || isFromRest || has(#"\bbrak"#) else { return nil }
            chain.tell("E", put(energy, "J", &chain), index(energy))
        }
        if let amount = one("momentum") {
            guard ScienceReading.has(#"\bchang|\bby $|\bgains?\b|\bloses?\b"#, amount.before) || isToRest else { return nil }
            chain.tell("dp", put(amount, "kg m/s", &chain), index(amount))
        }
        // One force is the resultant; one each way leaves what's left of the bigger.
        if forces.count == 2 {
            guard let front = isForward.firstIndex(of: true) ?? isAgainst.firstIndex(of: false), let behind = isAgainst.firstIndex(of: true), front != behind, isAgainst.filter({ $0 }).count == 1, !slowing else { return nil }
            chain.tell("D", put(forces[front], "N", &chain), index(forces[front])); chain.tell("R", put(forces[behind], "N", &chain), index(forces[behind]))
            chain.rule("F", "{D}-{R}", "N", "resultant force = driving force − resistive force", title: "Find the resultant force")
        } else if let force = forces.first {
            guard !isAgainst[0] || isToRest else { return nil }
            chain.tell("F", put(force, "N", &chain), index(force))
        }
        let less = slowing ? ("{u}-{v}", "speed before − speed after") : ("{v}-{u}", "speed after − speed before")
        if back {
            // Coming back, the change is both speeds together.
            chain.rule("dv", "{u}+{v}", "m/s", "change in velocity = speed before + speed after", title: "Find the change in velocity", why: "It goes back the other way, so the velocity changes sign and the two speeds add up.")
        } else {
            chain.rule("dv", less.0, "m/s", "change in speed = \(less.1)", title: "Find the change in speed")
            chain.rule("v", slowing ? "{u}-{a}*{t}" : "{u}+{a}*{t}", "m/s", "final speed = starting speed \(slowing ? "−" : "+") acceleration × time", title: "Find the final speed")
            chain.rule("u", slowing ? "{v}+{a}*{t}" : "{v}-{a}*{t}", "m/s", "starting speed = final speed \(slowing ? "+" : "−") acceleration × time", title: "Find the starting speed")
            chain.rule("v", slowing ? "√({u}^2-2*{a}*{s})" : "√({u}^2+2*{a}*{s})", "m/s", "final speed = √(starting speed² \(slowing ? "−" : "+") 2 × acceleration × distance), from v² − u² = 2as", title: "Find the final speed")
            chain.rule("u", slowing ? "√({v}^2+2*{a}*{s})" : "√({v}^2-2*{a}*{s})", "m/s", "starting speed = √(final speed² \(slowing ? "+" : "−") 2 × acceleration × distance), from v² − u² = 2as", title: "Find the starting speed")
            let squares = slowing ? "({u}^2-{v}^2)" : "({v}^2-{u}^2)", words = slowing ? "(starting speed² − final speed²)" : "(final speed² − starting speed²)"
            chain.rule("a", "\(squares)/(2*{s})", "m/s²", "acceleration = \(words) ÷ (2 × distance), from v² − u² = 2as", title: "Find the acceleration")
            chain.rule("s", "\(squares)/(2*{a})", "m", "distance = \(words) ÷ (2 × acceleration), from v² − u² = 2as", title: "Find the distance")
            chain.rule("s", "({u}+{v})/2*{t}", "m", "distance = average speed × time, with (starting speed + final speed) ÷ 2 as the average", title: "Find the distance")
            chain.rule("t", "2*{s}/({u}+{v})", "s", "time = 2 × distance ÷ (starting speed + final speed)", title: "Find the time")
            chain.rule("s", slowing ? "{u}*{t}-0.5*{a}*{t}^2" : "{u}*{t}+0.5*{a}*{t}^2", "m", "distance = starting speed × time \(slowing ? "−" : "+") ½ × acceleration × time²", title: "Find the distance")
            chain.rule("E", "0.5*{m}*\(squares)", "J", "change in kinetic energy = ½ × mass × \(words)", title: "Find the change in kinetic energy")
            chain.rule("E", "{F}*{s}", "J", "work done = force × distance", title: "Find the work done")
            chain.rule("F", "{E}/{s}", "N", "force = work done ÷ distance", title: "Find the force", why: slowing ? "The work done by the brakes takes away the kinetic energy." : "")
            chain.rule("s", "{E}/{F}", "m", "distance = work done ÷ force", title: "Find the distance", why: slowing ? "The work done in stopping it is the kinetic energy it had." : "")
            if isToRest || isFromRest {
                let speed = isToRest ? "u" : "v"
                chain.rule(speed, "√(2*{E}/{m})", "m/s", "speed = √(2 × kinetic energy ÷ mass)", title: "Find the speed")
                chain.rule("m", "2*{E}/{\(speed)}^2", "kg", "mass = 2 × kinetic energy ÷ speed²", title: "Find the mass")
            }
            chain.rule("P", "{E}/{t}", "W", "power = energy transferred ÷ time", title: "Find the power")
        }
        chain.rule("a", "{dv}/{t}", "m/s²", "acceleration = change in velocity ÷ time", title: "Find the acceleration")
        chain.rule("t", "{dv}/{a}", "s", "time = change in velocity ÷ acceleration", title: "Find the time")
        chain.rule("dv", "{a}*{t}", "m/s", "change in velocity = acceleration × time", title: "Find the change in velocity")
        chain.rule("F", "{m}*{a}", "N", "force = mass × acceleration", title: "Find the force")
        chain.rule("a", "{F}/{m}", "m/s²", "acceleration = resultant force ÷ mass", title: "Find the acceleration")
        chain.rule("m", "{F}/{a}", "kg", "mass = force ÷ acceleration", title: "Find the mass")
        chain.rule("dp", "{m}*{dv}", "kg m/s", "change in momentum = mass × change in velocity", title: "Find the change in momentum")
        chain.rule("dp", "{F}*{t}", "kg m/s", "change in momentum = force × time", title: "Find the change in momentum")
        chain.rule("F", "{dp}/{t}", "N", "force = change in momentum ÷ time", title: "Find the force")
        chain.rule("t", "{dp}/{F}", "s", "time = change in momentum ÷ force", title: "Find the time")
        chain.rule("dv", "{dp}/{m}", "m/s", "change in velocity = change in momentum ÷ mass", title: "Find the change in velocity")
        chain.rule("m", "{dp}/{dv}", "kg", "mass = change in momentum ÷ change in velocity", title: "Find the mass")
        if forces.count == 2, name == "force" { guard ScienceReading.has(#"\bresultant\b|\bnet\b|\boverall\b"#, which + " " + reading.ask) else { return nil } }
        let plain = ["", "average", "mean", "constant", "resultant", "size of the", "magnitude of the", "value of the", "uniform", "final", "total"].contains(which)
        switch name {
        case "acceleration", "deceleration":
            guard plain, name == "acceleration" || slowing else { return nil }
            // (A car that slows has a negative acceleration: how that's to be written isn't told.)
            if name == "acceleration", slowing, !back {
                guard let working = chain.solve("a") else { return nil }
                var turned = working
                turned.sum = "-(\(working.sum))"; turned.why = "It's slowing down, so the acceleration is negative. " + working.why
                return turned
            }
            return chain.solve("a")
        case "speed":
            guard !["average", "mean"].contains(which), !asksChange else { return asksChange && plain == false ? chain.solve("dv") : nil }
            if ScienceReading.has(#"\binitial|\boriginal|\bstarting\b|\bbefore\b"#, which + " " + reading.ask) { return chain.solve("u") }
            return u != nil && v == nil ? chain.solve("v") : isToRest && speeds.isEmpty ? chain.solve("u") : nil
        case "time": return chain.solve("t")
        case "distance": return chain.solve("s")
        case "stopping distance": return ScienceReading.has(#"\bbraking distance\b|\bstopping distance\b"#, reading.ask) && !has(#"\bthinking\b|\breact"#) ? chain.solve("s") : nil
        case "force": return chain.solve("F")
        case "mass": return chain.solve("m")
        case "work done": return back ? nil : chain.solve("E")
        case "power": return back ? nil : chain.solve("P")
        case "momentum": return asksChange ? chain.solve("dp") : nil
        case "kinetic energy", "energy":
            guard !back, asksChange || isToRest || isFromRest, name == "kinetic energy" || has(#"\bkinetic\b"#) else { return nil }
            return chain.solve("E")
        default: return nil
        }
    }

    // MARK: Up and down

    /// Something that falls, or is thrown or lifted up: its potential energy and its kinetic energy.
    private func falling2() -> Science.Working? {
        let kinds: Set<String> = ["mass", "speed", "time", "length", "acceleration", "energy", "power", "percent", "force"]
        guard amounts.allSatisfy({ kinds.contains($0.kind) }), Set(amounts.map(\.kind)).count == amounts.count, ["kinetic energy", "speed", "height", "distance", "gravitational potential energy", "energy", "work done", "power", "time", "mass", "efficiency"].contains(name) else { return nil }
        let falls = has(#"\bfalls?\b|\bfalling\b|\bfell\b|\bdropped\b|\bdrops\b|\bdives?\b|\bslides? down\b|\brolls? down\b|\bdescends?\b"#), rises = has(#"\bthrown\b[^.]*\bup|\bprojected\b[^.]*\bup|\bfired\b[^.]*\bup|\bkicked\b[^.]*\bup|\bthrown (?:vertically )?upwards?\b"#), lifts = has(#"\blift|\brais|\bclimb|\bhoist|\bruns? up\b|\bwalks? up\b"#)
        guard [falls, rises, lifts].filter({ $0 }).count == 1, !has(#"\brebound|\bbounc|\bterminal\b|\bparachut|\bwater\b[^.]*\bper\b|\bangle\b|\bspring\b"#) else { return nil }
        let lost = #"\blost\b|\bloses?\b|\bsurroundings\b|\bresisti(?:ve|on)|\bair resistance\b|\bfriction\w*|\bwast\w*"#
        guard isPlain(but: #"\bpercentage\b|\befficien\w*|\buseful\b|\btotal\b"# + (one("percent") == nil ? "" : "|" + lost) + #"|\blost\b|\bloses?\b"#) else { return nil }
        var chain = Chain()
        if let mass = one("mass") { chain.tell("m", put(mass, "kg", &chain), index(mass)) }
        if let field = one("acceleration") {
            guard field.measure?.parts.contains(where: { $0.symbol == "N" }) == true || ScienceReading.has(#"\bg ?=|\bg (?:as|is)\b|gravit|free fall"#, field.before + field.after) else { return nil }
            chain.tell("g", field.value, index(field))
        }
        if let force = one("force") { guard ScienceReading.has(#"\bweigh"#, force.before + force.after) else { return nil }; chain.tell("W", put(force, "N", &chain), index(force)) }
        if let way = one("length") { guard isHeight(way) else { return nil }; chain.tell("h", put(way, "m", &chain), index(way)) }
        if let time = one("time") { guard lifts else { return nil }; chain.tell("t", put(time, "s", &chain), index(time)) }
        if let pace = one("speed") {
            // (Where it's thrown from, or what it lands with.)
            guard falls || rises, !(falls && has(#"\bthrown\b|\binitial"#)) else { return nil }
            chain.tell("v", put(pace, "m/s", &chain), index(pace))
        }
        if let power = one("power") { guard lifts else { return nil }; chain.tell("P", put(power, "W", &chain), index(power)) }
        if let energy = one("energy") {
            if lifts { guard ScienceReading.has(#"\bpotential\b|\bsupplied\b|\binput\b|\buses\b|\btransfers\b|\bwork\b"#, energy.before + energy.after) else { return nil } }
            let isPotential = ScienceReading.has(#"\bpotential\b"#, energy.before + energy.after), isKinetic = ScienceReading.has(#"\bkinetic\b"#, energy.before + energy.after)
            guard isPotential != isKinetic || lifts else { return nil }
            chain.tell(lifts && !isPotential ? "T" : isKinetic ? "K" : "E", put(energy, "J", &chain), index(energy))
        }
        // How much of it gets through.
        var keeps = "", isShared = false
        if let part = one("percent"), part.value > 0, part.value < 100 {
            let place = index(part), near = part.before + " " + part.after
            if ScienceReading.has(#"\befficien"#, near) { chain.tell("f", part.value / 100, place) }
            else if ScienceReading.has(#"\blost\b|\bloses?\b|\bsurroundings\b|\bwasted\b|\bair resistance\b|\bfriction|\bthermal\b"#, near), falls || rises {
                let left = ScienceReading.tidy(1 - part.value / 100)
                chain.tell("f", left, place, steps: [Step("Find the part that's kept", "\(part.written)% is lost, so \(Science.shown(100 - part.value))% is kept, which is \(Science.shown(left)).").hinted(nil, "Take \(part.written)% from 100%, and write it as a decimal.")])
            } else if ScienceReading.has(#"\binto (?:its )?kinetic\b|\bto (?:its )?kinetic\b|\bbecomes kinetic\b"#, near), falls { chain.tell("f", part.value / 100, place) } else { return nil }
            keeps = "{f}"; isShared = true
        } else if amounts.contains(where: { $0.kind == "percent" }) { return nil }
        chain.rule("W", "{m}*{g}", "N", "weight = mass × gravitational field strength", title: "Find the weight")
        chain.rule("E", "{m}*{g}*{h}", "J", "gravitational potential energy = mass × gravitational field strength × height", title: "Find the potential energy")
        chain.rule("E", "{W}*{h}", "J", "gravitational potential energy = weight × height", title: "Find the potential energy")
        chain.rule("h", "{E}/({m}*{g})", "m", "height = potential energy ÷ (mass × gravitational field strength)", title: "Find the height")
        chain.rule("h", "{E}/{W}", "m", "height = potential energy ÷ weight", title: "Find the height")
        chain.rule("m", "{E}/({g}*{h})", "kg", "mass = potential energy ÷ (gravitational field strength × height)", title: "Find the mass")
        if falls || rises {
            chain.rule("K", "0.5*{m}*{v}^2", "J", "kinetic energy = ½ × mass × speed²", title: "Find the kinetic energy")
            chain.rule("v", "√(2*{K}/{m})", "m/s", "speed = √(2 × kinetic energy ÷ mass)", title: "Find the speed")
            if falls {
                chain.rule("K", isShared ? "{E}*{f}" : "{E}", "J", isShared ? "kinetic energy gained = part kept × potential energy lost" : "kinetic energy gained = potential energy lost", title: "Find the kinetic energy", why: isShared ? "" : "All the potential energy becomes kinetic energy.")
                chain.rule("E", isShared ? "{K}/{f}" : "{K}", "J", isShared ? "potential energy lost = kinetic energy gained ÷ part kept" : "potential energy lost = kinetic energy gained", title: "Find the potential energy")
                if !isShared { chain.rule("v", "√(2*{g}*{h})", "m/s", "speed = √(2 × gravitational field strength × height), from mgh = ½mv²", title: "Find the speed", why: "All the potential energy becomes kinetic energy, and the mass cancels."); chain.rule("h", "{v}^2/(2*{g})", "m", "height = speed² ÷ (2 × gravitational field strength), from ½mv² = mgh", title: "Find the height") }
            } else {
                chain.rule("E", isShared ? "{K}*{f}" : "{K}", "J", isShared ? "potential energy gained = part kept × kinetic energy lost" : "potential energy gained = kinetic energy lost", title: "Find the potential energy", why: isShared ? "" : "At the top all the kinetic energy has become potential energy.")
                if !isShared { chain.rule("K", "{E}", "J", "kinetic energy at the start = potential energy at the top", title: "Find the kinetic energy"); chain.rule("h", "{v}^2/(2*{g})", "m", "height = speed² ÷ (2 × gravitational field strength), from ½mv² = mgh", title: "Find the height"); chain.rule("v", "√(2*{g}*{h})", "m/s", "speed = √(2 × gravitational field strength × height), from ½mv² = mgh", title: "Find the speed") }
            }
        } else {
            // The motor's energy in, and what of it is useful.
            chain.rule("T", isShared ? "{E}/{f}" : "{E}", "J", isShared ? "energy supplied = useful energy ÷ efficiency" : "work done = potential energy gained", title: isShared ? "Find the energy supplied" : "Find the work done")
            chain.rule("E", isShared ? "{T}*{f}" : "{T}", "J", isShared ? "useful energy = efficiency × energy supplied" : "potential energy gained = work done", title: "Find the useful energy")
            chain.rule("P", "{T}/{t}", "W", "power = energy transferred ÷ time", title: "Find the power")
            chain.rule("T", "{P}*{t}", "J", "energy transferred = power × time", title: "Find the energy transferred")
            chain.rule("t", "{T}/{P}", "s", "time = energy transferred ÷ power", title: "Find the time")
            chain.rule("e", "{E}/{T}", "", "efficiency = useful energy ÷ total energy in", title: "Find the efficiency")
        }
        _ = keeps
        switch name {
        case "kinetic energy": return falls || rises ? chain.solve("K") : nil
        case "speed": return falls && ScienceReading.has(#"\bhits?\b|\breach|\bstrikes?\b|\blands?\b|\bjust before\b|\bat the bottom\b|\bafter\b|\bimpact\b|\bfinal\b|\bmaximum\b"#, small) || rises ? chain.solve("v") : nil
        case "height", "distance": return chain.solve("h")
        case "gravitational potential energy": return chain.solve("E")
        case "energy", "work done": return lifts ? chain.solve(ScienceReading.has(#"\buseful\b"#, which + reading.ask) ? "E" : "T") : nil
        case "power": return lifts && !ScienceReading.has(#"\buseful|\boutput\b"#, which + " " + reading.ask) ? chain.solve("P") : nil
        case "time": return lifts ? chain.solve("t") : nil
        case "mass": return chain.solve("m")
        case "efficiency":
            return lifts && !isShared ? chain.solve("e") : nil
        default: return nil
        }
    }

    // MARK: One thing on a supply

    private func electrical() -> Science.Working? {
        let names = ["voltage": ("V", "V"), "current": ("I", "A"), "resistance": ("R", "Ω"), "power": ("P", "W"), "energy": ("E", "J"), "charge": ("Q", "C"), "time": ("t", "s")]
        guard amounts.count >= 2, amounts.allSatisfy({ names[$0.kind] != nil }), Set(amounts.map(\.kind)).count == amounts.count, let target = names[name == "work done" ? "energy" : name], isPlain(),
              amounts.contains(where: { ["voltage", "current", "resistance", "charge"].contains($0.kind) }), !has(Self.severalParts), !has(#"\btransformer\b|\bper (?:day|week|month|year)\b|\bdaily\b|\ba (?:day|week)\b|\bcharges? up\b"#),
              ["", "total", "average", "mean", "electrical", "amount of", "size of the", "value of the"].contains(which) else { return nil }
        var chain = Chain()
        for amount in amounts { let (letter, unit) = names[amount.kind]!; chain.tell(letter, put(amount, unit, &chain), index(amount)) }
        Self.electricity(&chain)
        return chain.solve(target.0)
    }

    static let severalParts = #"\bseries\b|\bparallel\b|\bidentical\b|\bbranch|\b(?:two|three|four|both|each|second|another) (?:\w+ )?(?:lamps?|bulbs?|resistors?|cells?|batteries|heaters?|components?)\b"#

    static func electricity(_ chain: inout ScienceChain, _ end: String = "", of thing: String = "") {
        func n(_ letters: String) -> String { letters.replacingOccurrences(of: #"\{([VRPE])\}"#, with: "{$1\(end)}", options: .regularExpression) }
        let of = thing.isEmpty ? "" : " of \(thing)", across = thing.isEmpty ? "" : " across \(thing)"
        chain.rule("I", n("{V}/{R}"), "A", "current = potential difference ÷ resistance", title: "Find the current")
        chain.rule("V" + end, n("{I}*{R}"), "V", "potential difference = current × resistance", title: "Find the potential difference\(across)")
        chain.rule("R" + end, n("{V}/{I}"), "Ω", "resistance = potential difference ÷ current", title: "Find the resistance\(of)")
        chain.rule("P" + end, n("{V}*{I}"), "W", "power = potential difference × current", title: "Find the power\(of)")
        chain.rule("I", n("{P}/{V}"), "A", "current = power ÷ potential difference", title: "Find the current")
        chain.rule("V" + end, n("{P}/{I}"), "V", "potential difference = power ÷ current", title: "Find the potential difference\(across)")
        chain.rule("I", n("√({P}/{R})"), "A", "current = √(power ÷ resistance)", title: "Find the current")
        chain.rule("Q", "{I}*{t}", "C", "charge = current × time", title: "Find the charge")
        chain.rule("I", "{Q}/{t}", "A", "current = charge ÷ time", title: "Find the current")
        chain.rule("t", "{Q}/{I}", "s", "time = charge ÷ current", title: "Find the time")
        chain.rule("E" + end, n("{P}*{t}"), "J", "energy transferred = power × time", title: "Find the energy transferred")
        chain.rule("P" + end, n("{E}/{t}"), "W", "power = energy transferred ÷ time", title: "Find the power\(of)")
        chain.rule("t", n("{E}/{P}"), "s", "time = energy transferred ÷ power", title: "Find the time")
        chain.rule("E" + end, n("{Q}*{V}"), "J", "energy transferred = charge × potential difference", title: "Find the energy transferred")
        chain.rule("V" + end, n("{E}/{Q}"), "V", "potential difference = energy transferred ÷ charge", title: "Find the potential difference\(across)")
        chain.rule("Q", n("{E}/{V}"), "C", "charge = energy transferred ÷ potential difference", title: "Find the charge")
    }

    // MARK: Heating, melting and boiling

    private func heating() -> Science.Working? {
        let kinds: Set<String> = ["mass", "temperature", "heat capacity", "latent heat", "energy", "power", "time", "percent", "voltage", "current"]
        guard amounts.allSatisfy({ kinds.contains($0.kind) }), one("heat capacity") != nil || one("latent heat") != nil || ["specific heat capacity", "specific latent heat"].contains(name), all("heat capacity").count + all("latent heat").count <= 1,
              ["mass", "energy", "power", "time", "percent", "voltage", "current"].allSatisfy({ all($0).count <= 1 }), all("temperature").count <= 2 else { return nil }
        guard isPlain(but: (one("percent") == nil ? "" : #"\befficien\w*|\buseful\b|"#) + #"\btotal\b"#), !has(#"\bcalorimeter\b|\bmixed\b|\bmixture\b|\bplaced in\b|\badded to\b"#) else { return nil }
        var chain = Chain()
        let melts = one("latent heat") != nil || name == "specific latent heat"
        for (kind, letter, unit) in [("mass", "m", "kg"), ("heat capacity", "c", "J/kg °C"), ("latent heat", "L", "J/kg"), ("energy", "E", "J"), ("power", "P", "W"), ("time", "t", "s"), ("voltage", "V", "V"), ("current", "I", "A")] {
            if let one = one(kind) { chain.tell(letter, put(one, unit, &chain), index(one)) }
        }
        if let part = one("percent") { guard ScienceReading.has(#"\befficien"#, part.before + part.after), part.value > 0, part.value < 100 else { return nil }; chain.tell("f", part.value / 100, index(part)) }
        // Which temperature is which: where it starts, where it ends, or how much it changes by.
        let isCooling = has(#"\bcools?\b|\bcooled\b|\bcooling\b|\btemperature (?:falls|drops|decreases|fell|dropped|decreased)\b"#)
        for degree in all("temperature") {
            if melts {
                // (Ice melts at 0 °C and water boils at 100 °C: that it's there already is all it says.)
                guard degree.value == 0 && has(#"\bmelt|\bice\b|\bfreez|\bfrozen\b"#) || degree.value == 100 && has(#"\bboil|\bsteam\b|\bvapo|\bevaporat|\bcondens"#) || ScienceReading.has(#"\b(?:melting|boiling|freezing) point\b[^.]*$|\bat its\b[^.]*$"#, degree.before), all("temperature").count == 1 else { return nil }
                chain.tell("point", degree.value, index(degree)); chain.rule("m2", "{point}", "", "", title: "")
                continue
            }
            let isChange = ScienceReading.has(#"\bby (?:about )?$|\b(?:rise|change|increase|drop|fall|decrease|difference)\b(?! from\b)[^.]*\b(?:of|is|was|=) $|\b(?:δt|δθ|Δt|Δθ) ?= ?$"#, degree.before) || ScienceReading.has(#"^ (?:rise|increase|change|drop|fall)\b"#, degree.after)
            let isStart = ScienceReading.has(#"\b(?:from|initial(?:ly)?|starting|start|at)\b(?: a)?(?: temperature)?(?: of| is| was)? $|\binitial temperature\b[^.]*$"#, degree.before) || ScienceReading.has(#"^ (?:initially|at first|at the start)\b"#, degree.after)
            let isEnd = ScienceReading.has(#"\bto (?:a (?:final )?temperature of )?$|\bfinal temperature\b[^.]*$|\breaches (?:a temperature of )?$|\buntil (?:it|the \w+|its temperature) (?:is|reaches) $"#, degree.before)
            guard [isChange, isStart, isEnd].filter({ $0 }).count == 1 else { return nil }
            let name = isChange ? "d" : isStart ? "from" : "to"
            chain.tell(name, degree.value, index(degree))
        }
        chain.rule("d", isCooling ? "{from}-{to}" : "{to}-{from}", "°C", isCooling ? "temperature change = starting temperature − final temperature" : "temperature change = final temperature − starting temperature", title: "Find the temperature change")
        chain.rule("to", isCooling ? "{from}-{d}" : "{from}+{d}", "°C", "final temperature = starting temperature \(isCooling ? "−" : "+") temperature change", title: "Find the final temperature")
        chain.rule("from", isCooling ? "{to}+{d}" : "{to}-{d}", "°C", "starting temperature = final temperature \(isCooling ? "+" : "−") temperature change", title: "Find the starting temperature")
        // What the heater gives, and what of it goes in.
        let hasLoss = one("percent") != nil, supply = hasLoss ? "T" : "E"
        if hasLoss, one("energy") != nil { return nil }
        if hasLoss { chain.rule("E", "{T}*{f}", "J", "useful energy = efficiency × energy supplied", title: "Find the useful energy"); chain.rule("T", "{E}/{f}", "J", "energy supplied = useful energy ÷ efficiency", title: "Find the energy supplied") }
        chain.rule(supply, "{P}*{t}", "J", "energy = power × time", title: "Find the energy supplied")
        chain.rule("P", "{\(supply)}/{t}", "W", "power = energy ÷ time", title: "Find the power")
        chain.rule("t", "{\(supply)}/{P}", "s", "time = energy ÷ power", title: "Find the time")
        chain.rule("P", "{V}*{I}", "W", "power = potential difference × current", title: "Find the power")
        if melts {
            chain.rule("E", "{m}*{L}", "J", "energy = mass × specific latent heat", title: "Find the energy")
            chain.rule("m", "{E}/{L}", "kg", "mass = energy ÷ specific latent heat", title: "Find the mass")
            chain.rule("L", "{E}/{m}", "J/kg", "specific latent heat = energy ÷ mass", title: "Find the specific latent heat")
        } else {
            chain.rule("E", "{m}*{c}*{d}", "J", "energy = mass × specific heat capacity × temperature change", title: "Find the energy")
            chain.rule("m", "{E}/({c}*{d})", "kg", "mass = energy ÷ (specific heat capacity × temperature change)", title: "Find the mass")
            chain.rule("c", "{E}/({m}*{d})", "J/kg °C", "specific heat capacity = energy ÷ (mass × temperature change)", title: "Find the specific heat capacity")
            chain.rule("d", "{E}/({m}*{c})", "°C", "temperature change = energy ÷ (mass × specific heat capacity)", title: "Find the temperature change")
        }
        let isMelting = melts && all("temperature").count == 1
        func solve(_ letter: String, isSigned: Bool = false) -> Science.Working? { isMelting ? chain.solveIgnoring("point", letter) : chain.solve(letter, isSigned: isSigned) }
        switch name {
        case "energy": return ScienceReading.has(#"\buseful\b"#, which) ? nil : solve(hasLoss && ScienceReading.has(#"\bsuppl|\binput\b|\bneeded\b|\brequired\b"#, reading.ask) ? "T" : hasLoss ? "none" : "E")
        case "mass": return solve("m")
        case "specific heat capacity": return solve("c")
        case "specific latent heat": return solve("L")
        case "temperature change": return solve("d")
        case "temperature": return ScienceReading.has(#"\binitial\b|\bstarting\b|\boriginal\b"#, which + " " + reading.ask) ? solve("from", isSigned: true) : ScienceReading.has(#"\bfinal\b|\bnew\b|\bafter\b|\breach|\bend\b|\bhighest\b|\bmaximum\b"#, which + " " + reading.ask) ? solve("to", isSigned: true) : nil
        case "power": return solve("P")
        case "time": return solve("t")
        default: return nil
        }
    }

    // MARK: Springs

    private func springs() -> Science.Working? {
        guard has(#"\bspring|\belastic\b|\bbungee\b|\brubber band\b"#), amounts.allSatisfy({ ["length", "force", "stiffness", "energy", "mass", "acceleration"].contains($0.kind) }), all("length").count <= 2, ["force", "stiffness", "energy", "mass", "acceleration"].allSatisfy({ all($0).count <= 1 }),
              !has(#"\bcompress|\btwo springs\b|\bsprings\b|\bsquash"#), isPlain(but: #"\btotal length\b"#) else { return nil }
        var chain = Chain()
        for (kind, letter, unit) in [("force", "F", "N"), ("stiffness", "k", "N/m"), ("energy", "E", "J"), ("mass", "m", "kg"), ("acceleration", "g", "N/kg")] { if let one = one(kind) { chain.tell(letter, put(one, unit, &chain), index(one)) } }
        for way in all("length") {
            let isFirst = ScienceReading.has(#"\b(?:original|unstretched|natural|initial|normal|unloaded)\b[^.]*$"#, way.before) || ScienceReading.has(#"^ long(?: when (?:unstretched|unloaded))?\b(?![^.]*\bwhen (?:a|it is|the)\b)"#, way.after) && !ScienceReading.has(#"\b(?:now|becomes|is then|stretched)\b[^.]*$"#, way.before)
            let isExtension = isStretch(way)
            let isLast = ScienceReading.has(#"\bto (?:a (?:new |total )?length of )?$|\b(?:new|stretched|total|final) length\b[^.]*$|\b(?:length is now|is now|becomes|is then) $"#, way.before)
            guard [isFirst, isExtension, isLast].filter({ $0 }).count == 1 else { return nil }
            chain.tell(isFirst ? "from" : isLast ? "to" : "x", put(way, "m", &chain), index(way))
        }
        chain.rule("x", "{to}-{from}", "m", "extension = stretched length − original length", title: "Find the extension")
        chain.rule("to", "{from}+{x}", "m", "stretched length = original length + extension", title: "Find the new length")
        chain.rule("from", "{to}-{x}", "m", "original length = stretched length − extension", title: "Find the original length")
        chain.rule("F", "{m}*{g}", "N", "weight = mass × gravitational field strength", title: "Find the force", why: "The force is the weight of what hangs on it.")
        chain.rule("F", "{k}*{x}", "N", "force = spring constant × extension", title: "Find the force")
        chain.rule("x", "{F}/{k}", "m", "extension = force ÷ spring constant", title: "Find the extension")
        chain.rule("k", "{F}/{x}", "N/m", "spring constant = force ÷ extension", title: "Find the spring constant")
        chain.rule("E", "0.5*{k}*{x}^2", "J", "elastic potential energy = ½ × spring constant × extension²", title: "Find the energy")
        chain.rule("x", "√(2*{E}/{k})", "m", "extension = √(2 × elastic potential energy ÷ spring constant)", title: "Find the extension")
        chain.rule("k", "2*{E}/{x}^2", "N/m", "spring constant = 2 × elastic potential energy ÷ extension²", title: "Find the spring constant")
        chain.rule("m", "{F}/{g}", "kg", "mass = weight ÷ gravitational field strength", title: "Find the mass")
        // In centimetres, where that's how the spring's length is told.
        func inOwn(_ working: Science.Working?) -> Science.Working? {
            guard var working, reading.wanted == nil, let unit = all("length").first?.measure, unit != Measure("m") else { return working }
            let ways = all("length")
            if let whole = ways.first(where: { !isStretch($0) }), ways.allSatisfy({ $0.measure == unit }), ways.count <= 2, let size = Parser.expression(working.sum)?.evaluate() {
                // Only the extension comes out in metres, so that's all there is to change.
                let told = whole.size(in: Measure("m")), more = ScienceReading.tidy(abs(size - told)), own = ScienceReading.tidy(more / unit.size), isLonger = size > told
                let unused = ways.map { "\($0.joined ?? $0.shown) is " }, kept = chain.changes.filter { line in !unused.contains(where: line.hasPrefix) }
                working.before = Science.unitSteps(kept) + (chain.changes.isEmpty ? working.before : Array(working.before.dropFirst()))
                if ways.count == 1 { working.before.append(Step("Give the extension in \(unit.name)", "\(Science.shown(more)) m is \(Science.shown(own)) \(unit.name).").hinted(nil, Science.turning(Measure("m"), into: unit))) }
                working.sum = "\(Science.typed(whole.value))\(isLonger ? "+" : "-")\(Science.typed(own))"; working.unit = unit
                return working
            }
            working.sum = "(\(working.sum))*\(Science.typed(1 / unit.size))"; working.unit = unit
            working.why = "In \(unit.name), use"
            return working
        }
        switch name {
        case "extension": return chain.solve("x")
        case "spring constant": return chain.solve("k")
        case "force", "weight": return chain.solve("F")
        case "mass": return chain.solve("m")
        case "elastic potential energy", "energy", "work done": return chain.solve("E")
        case "size":
            guard ScienceReading.has(#"\blength\b"#, reading.ask) else { return nil }
            return inOwn(chain.solve(ScienceReading.has(#"\b(?:original|unstretched|natural|initial)\b"#, which + " " + reading.ask) ? "from" : "to"))
        default: return nil
        }
    }

    // MARK: Waves

    private func rippling() -> Science.Working? {
        guard has(#"\bwaves?\b|\bwavelength\b|\bripples?\b|\bsound\b|\bvibrat|\boscillat"#), !has(#"\becho|\breflect|\bsonar\b|\bpulse\b"#), amounts.allSatisfy({ ["length", "time", "speed", "frequency", "number"].contains($0.kind) }), all("length").count <= 2, ["time", "speed", "frequency", "number"].allSatisfy({ all($0).count <= 1 }), amounts.count >= 2, isPlain(but: #"\beach second\b|\bevery second\b"#) else { return nil }
        var chain = Chain()
        if let pace = one("speed") { chain.tell("v", put(pace, "m/s", &chain), index(pace)) }
        if let often = one("frequency") { chain.tell("f", put(often, "Hz", &chain), index(often)) }
        if let count = one("number") {
            guard ScienceReading.has(#"^ (?:complete |full |water |sound )?(?:waves?|ripples?|vibrations?|oscillations?|cycles|crests|wavefronts)\b"#, count.after) else { return nil }
            if ScienceReading.has(#"^[^.\d]*\b(?:each|every|per|a|in one) second\b"#, count.after) { chain.tell("f", count.value, index(count)) } else { chain.tell("n", count.value, index(count)) }
        }
        if let time = one("time") { chain.tell(ScienceReading.has(#"\bperiod\b[^.]*$"#, time.before) ? "T" : "t", put(time, "s", &chain), index(time)) }
        for way in all("length") {
            if let factor = wavelengths(way) { chain.tell("w", ScienceReading.tidy(put(way, "m", &chain) * factor), index(way), steps: factor == 1 ? [] : [Step("Find the wavelength", "From a crest to the next trough is half a wavelength, so double it.", [MathLine(.symbol("2 × \(Science.shown(way.size(in: Measure("m"))))"), Science.plain(ScienceReading.tidy(way.size(in: Measure("m")) * factor)), suffix: "m")])]) }
            else if ScienceReading.has(#"\btravels?\b|\bmoves?\b|\bdistance of $|\bspreads?\b|\baway\b"#, way.before + way.after), !ScienceReading.has(#"\bamplitude\b|\bheight\b"#, way.before) { chain.tell("s", put(way, "m", &chain), index(way)) } else { return nil }
        }
        chain.rule("v", "{f}*{w}", "m/s", "wave speed = frequency × wavelength", title: "Find the wave speed")
        chain.rule("f", "{v}/{w}", "Hz", "frequency = wave speed ÷ wavelength", title: "Find the frequency")
        chain.rule("w", "{v}/{f}", "m", "wavelength = wave speed ÷ frequency", title: "Find the wavelength")
        chain.rule("f", "1/{T}", "Hz", "frequency = 1 ÷ period", title: "Find the frequency")
        chain.rule("T", "1/{f}", "s", "period = 1 ÷ frequency", title: "Find the period")
        chain.rule("f", "{n}/{t}", "Hz", "frequency = number of waves ÷ time", title: "Find the frequency")
        chain.rule("n", "{f}*{t}", "", "number of waves = frequency × time", title: "Find the number of waves")
        chain.rule("v", "{s}/{t}", "m/s", "speed = distance ÷ time", title: "Find the wave speed")
        chain.rule("s", "{v}*{t}", "m", "distance = speed × time", title: "Find the distance")
        chain.rule("t", "{s}/{v}", "s", "time = distance ÷ speed", title: "Find the time")
        switch name {
        case "speed": return chain.solve("v")
        case "frequency": return chain.solve("f")
        case "wavelength": return chain.solve("w")
        case "period": return chain.solve("T")
        case "distance": return chain.solve("s")
        case "time": return chain.solve("t")
        default: return nil
        }
    }

    // MARK: Pressure of something standing, and mass and density with a shape or a weight

    private func standing() -> Science.Working? {
        guard ["pressure", "force", "weight", "area", "mass", "density", "volume"].contains(name), !has(#"\bliquid\b[^.]*\bdepth\b|\bdeep\b|\bdepth\b|\bcolumn\b|\bgas\b|\bpistons?\b|\bhydraulic|\bhollow\b"#) else { return nil }
        // "Four legs … each leg has an area of", "on both feet. Each foot has".
        let feet = #"(?:legs?|feet|foot|wheels?|tyres?|heels?|hooves|hoof|paws?|shoes?|skis?|skates?|blades?|tracks?|castors?|supports?|pillars?|blocks?)"#
        let counts = all("number"), areas = all("area")
        var times = 1.0, counted: Science.Amount?
        if areas.count == 1, let area = areas.first, ScienceReading.has(#"\beach\b[^.]*$|\bone (?:foot|leg|wheel|tyre)\b[^.]*$"#, area.before) || ScienceReading.has(#"^ each\b|^ (?:of contact )?(?:for|per|with) each\b"#, area.after) {
            if let number = counts.first, counts.count == 1, ScienceReading.has("^ (?:\\w+ ){0,2}\(feet)\\b", number.after), number.value >= 2 { times = number.value; counted = number }
            else if counts.isEmpty, ScienceReading.has("\\bboth (?:\\w+ )?\(feet)\\b", small) { times = 2 }
            else if counts.isEmpty, ScienceReading.has(#"\b(?:car|van|lorry|bus)\b"#, small), false { times = 4 }
            else { return nil }
        } else if !counts.isEmpty { return nil }
        guard isPlain(but: times == 1 ? #"\btotal (?:mass|weight|area|volume)\b|\bcombined (?:mass|weight)\b"# : #"\beach\b|\bboth\b|\btotal (?:mass|weight|area)\b"#), times > 1 || amounts.count >= 3 else { return nil }
        guard amounts.allSatisfy({ ["mass", "force", "acceleration", "area", "pressure", "volume", "density", "length", "number"].contains($0.kind) }), ["mass", "force", "acceleration", "area", "pressure", "volume", "density"].allSatisfy({ all($0).count <= 1 }) else { return nil }
        // With no weight or pressure in it, the units go as they're told: grams and centimetres.
        let isSmall = one("acceleration") == nil && one("pressure") == nil && one("force") == nil && !["pressure", "force", "weight"].contains(name) && (all("length") + all("volume") + all("area")).allSatisfy { $0.measure?.parts.first?.symbol == "cm" }
        let centimetres = !isSmall && one("acceleration") == nil && one("area")?.measure == Measure("cm", 2) && (reading.wanted?.parts.contains { $0.symbol == "cm" } == true)
        let kg = isSmall ? "g" : "kg", m = isSmall || centimetres ? "cm" : "m"
        var chain = Chain()
        for (kind, letter, unit) in [("mass", "m", kg), ("force", "F", "N"), ("pressure", "p", centimetres ? "N/cm²" : "Pa"), ("volume", "V", m + "³"), ("density", "D", kg + "/" + m + "³")] { if let one = one(kind) { chain.tell(letter, put(one, unit, &chain), index(one)) } }
        if let field = one("acceleration") {
            guard field.measure?.parts.contains(where: { $0.symbol == "N" }) == true || ScienceReading.has(#"\bg ?=|\bg (?:as|is)\b|gravit|free fall"#, field.before + field.after) else { return nil }
            chain.tell("g", field.value, index(field))
        }
        if let area = areas.first {
            let one = put(area, m + "²", &chain)
            if times > 1 {
                chain.tell("one", one, index(area)); chain.tell("n", times, counted.map(index))
                chain.rule("A", "{n}*{one}", m + "²", "total area = \(Science.shown(times)) × area of each", title: "Find the total area")
                chain.rule("one", "{A}/{n}", m + "²", "area of each = total area ÷ \(Science.shown(times))", title: "Find the area of each")
            } else { chain.tell("A", one, index(area)) }
        }
        // A box's edges make its volume or the area it stands on.
        let lengths = all("length")
        if !lengths.isEmpty {
            guard let unit = Science.Question.measure(m) else { return nil }
            let sides = lengths.map { size($0, in: unit, &chain.changes) }
            let isJoined = lengths.dropFirst().allSatisfy { ScienceReading.has(#"^\s*(?:by|x|×|\*)\s*$"#, $0.before) }, isCube = has(#"\bcub(?:e|ic)\b"#) && !has(#"\bcuboid\b"#)
            let named = has(#"\blong\b|\blength\b"#) && has(#"\bwide\b|\bwidth\b"#)
            let letters = ["l", "w", "h"]
            for (place, way) in lengths.enumerated() { guard place < 3 else { return nil }; chain.tell(letters[place], sides[place], index(way)) }
            guard !has(#"\btriang|\bcylind|\bcirc|\bprism\b(?!.*\brectang)|\bpyramid|\bcone\b|\bspher"#) else { return nil }
            if lengths.count == 3, isJoined || (named && has(#"\bhigh\b|\bheight\b|\bdeep\b|\bdepth\b|\btall\b|\bthick"#)) {
                chain.rule("V", "{l}*{w}*{h}", m + "³", "volume = length × width × height", title: "Find the volume")
            } else if lengths.count == 1, isCube, has(#"\b(?:sides?|edges?|lengths?)\b"#) {
                chain.rule("V", "{l}^3", m + "³", "volume of a cube = side³", title: "Find the volume")
                if ["pressure", "force", "weight", "density"].contains(name) { chain.rule("A", "{l}^2", m + "²", "area of a square face = side²", title: "Find the area it stands on") }
            } else if lengths.count == 2, isJoined || named { chain.rule("A", "{l}*{w}", m + "²", "area = length × width", title: "Find the area")
            } else if lengths.count == 1, has(#"\bsquare\b(?! ?(?:cm|m\b|met|cent))"#), has(#"\bsides?\b"#) { chain.rule("A", "{l}^2", m + "²", "area of a square = side²", title: "Find the area") } else { return nil }
        }
        chain.rule("F", "{m}*{g}", "N", "weight = mass × gravitational field strength", title: "Find the weight")
        chain.rule("m", "{F}/{g}", "kg", "mass = weight ÷ gravitational field strength", title: "Find the mass")
        chain.rule("p", "{F}/{A}", centimetres ? "N/cm²" : "Pa", "pressure = force ÷ area", title: "Find the pressure")
        chain.rule("F", "{p}*{A}", "N", "force = pressure × area", title: "Find the force")
        chain.rule("A", "{F}/{p}", m + "²", "area = force ÷ pressure", title: "Find the area")
        chain.rule("m", "{D}*{V}", kg, "mass = density × volume", title: "Find the mass")
        chain.rule("V", "{m}/{D}", m + "³", "volume = mass ÷ density", title: "Find the volume")
        chain.rule("D", "{m}/{V}", "\(kg)/\(m)³", "density = mass ÷ volume", title: "Find the density")
        switch name {
        case "pressure": return chain.solve("p")
        case "force", "weight": return chain.solve("F")
        case "area": return chain.solve(times > 1 ? "one" : "A")
        case "mass": return chain.solve("m")
        case "density": return chain.solve("D")
        case "volume": return chain.solve("V")
        default: return nil
        }
    }
}

extension ScienceChain {
    /// The same without the one amount that only says something is at its melting or boiling point.
    mutating func solveIgnoring(_ name: String, _ target: String) -> Science.Working? {
        guard let place = facts[name]?.first?.used else { return nil }
        told.subtract(place); facts[name] = nil
        return solve(target)
    }

}
