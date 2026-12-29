import Foundation

/// The longer force questions: up and down a rough slope with a string or a push, a block on a table (or a slope) joined over a pulley to one
/// that hangs, a push downwards at an angle. What moves which way has to be said, and every number has to be used.
extension Forces.Parts {
    /// μ, wherever it's given.
    static func coefficient(_ all: inout PaperText) -> Expr? {
        let m = all.take(#"\b(?:the )?coefficient of friction(?: between [^.¦]{3,60}?)? (?:is |of |= ?)\#(N)(?![\w.]\d)"#) ?? all.take(#"\bμ ?= ?\#(N)(?![\w.]\d)"#)
        return m.flatMap { PaperText.value($0[1]) }.flatMap { Paper.size($0) > 0 && Paper.size($0) < 2 ? $0 : nil }
    }

    private func seen(_ value: Expr) -> Expr { Engine.presentNumber(Paper.worked(value), decimals: true).0 }

    // MARK: Along a slope

    /// Pulled or thrown up a slope, sliding down it with a speed or a distance to find, or resting where friction may or may not hold it.
    func alongASlope() -> Problem? {
        guard question.has(#"\b(?:plane|slope|ramp|hill|incline)\b"#), question.has(#"\binclined\b|\bangle\b|\d ?°"#), !question.has(#"\b(?:pulley|horizontal (?:force|string|rope)|trailer|caravan|tow\w*|two|breaks?|cut|removed|air resistance|engine|power|work)\b"#),
              ["acceleration", "deceleration", "tension", "force", "least", "friction", "distance", "speed", "time"].contains(goal) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        guard let slope = Self.angle(&all) else { return nil }
        let kilograms = Self.masses(&all)
        guard kilograms.count <= 1 else { return nil }
        let m = kilograms.first
        let μ = Self.coefficient(&all)
        let isRough = all.take(#"\brough\b"#) != nil || μ != nil, isSmooth = all.take(#"\bsmooth\b"#) != nil
        guard isRough != isSmooth, !isRough || μ != nil else { return nil }

        // A string or a push along the slope, with or without its size.
        let along = #"(?:parallel to|along|up)(?: a| the| its)?(?: line of greatest slope(?: of)?)?(?: the| this)? (?:plane|slope|ramp|hill|incline)"#
        var P: Expr?
        if let f = all.take(#"\b(?:a |an |the )?(?:constant |pulling |pushing |single )*(?:force|push|pull|tension)(?: in the (?:string|rope))?(?: of| is|,)?(?: magnitude)? ?\#(Self.N) N\b"#) { P = PaperText.value(f[1]) }
        // (The frictional force isn't a pull.)
        let isPulled = question.has(#"\b(?:pulled|pushed|dragged|hauled|towed|held|string|rope|tension)\b|(?<!frictional )(?<!friction )(?<!contact )\bforce\b(?! of friction)"#)
        if isPulled { guard question.has(#"\b"# + along + #"\b"#) else { return nil } }
        let isThrown = all.take(#"\b(?:is |was )?(?:projected|given an initial (?:speed|velocity)|fired|kicked|pushed off)(?: directly)?(?=[^.]*\bup)"#) != nil
        let isDown = question.has(#"\b(?:slides?|sliding|moves?|moving|accelerates|travels) (?:from rest )?(?:freely )?(?:directly )?(?:from rest )?down\b|\breleased\b|\bprojected (?:directly )?down\b|\bdown the (?:plane|slope|ramp|hill)\b"#)
        let isUp = isThrown || question.has(#"\b(?:up|upwards?)\b"#)
        guard isUp != isDown || question.has(#"\brests?\b|\bat rest\b|\bequilibrium\b"#) || !isPulled && goal == "distance" else { return nil }
        let isSteady = all.take(#"\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: of \#(Self.N) mps)?\b"#) != nil
        let isLimiting = all.take(#"\b(?:is |just )*(?:on the point of|about to|in limiting equilibrium|on the verge of)(?: (?:sliding|slide|slip|slipping|moving|move))?(?: (?:up|down)(?: the (?:plane|slope|ramp))?)?\b"#)
        var stage = StraightLine.Stage()
        if isThrown || question.has(#"\bfrom rest\b|\breleased\b"#) == false, all.take(#"\b(?:for (?:it|the \w+|(?-i:[A-Z])) )?(?:to )?(?:first )?come to (?:instantaneous )?rest\b"#) != nil { guard isThrown, stage.set("v", .zero) else { return nil } }
        // "After it has moved 4 m down the plane"
        if let m = all.take(#"\b(?:after|when|once|by the time) (?:it|the \w+|(?-i:[A-Z])) (?:has |have )?(?:moved|slid|travelled|slides|travels|moves)(?: a distance)?(?: of)? \#(Self.N) m\b|\b(?:slides|moves|travels|slid|moved)(?: a distance)?(?: of)? \#(Self.N) m\b"#) { guard let d = PaperText.value(m[1].isEmpty ? m[2] : m[1]), stage.set("s", d) else { return nil } }
        else if let m = all.take(#"\bafter (?:travelling |sliding |moving )?\#(Self.N) m\b"#) { guard let d = PaperText.value(m[1]), stage.set("s", d) else { return nil } }
        // The slope's own length is how far it goes, from the top to the bottom.
        if !isThrown, let m = all.take(#"\b(?:the |this |a )?(?:plane|slope|ramp|hill|incline) (?:is |has |of )(?:a )?(?:length (?:of )?)?\#(Self.N) m(?: long| in length)?\b"#) ?? all.take(#"\b(?:the )?length of (?:the )?(?:plane|slope|ramp|hill|incline) is \#(Self.N) m\b"#) {
            guard question.has(#"\b(?:to|at|reaches|reach) the (?:bottom|foot)\b"#), question.has(#"\bfrom rest\b|\breleased\b"#), !question.has(#"\b(?:half ?way|from a point|part of the way|up the)\b"#), let d = PaperText.value(m[1]), stage.set("s", d) else { return nil }
        }
        all.drop(#"\b(?:when (?:it|the \w+) )?(?:at|to|reach(?:es)?|as it reaches|when it reaches) the (?:very )?(?:bottom|foot|top)(?: of(?: the)?(?: (?:plane|slope|ramp|hill|incline))?)?\b|\bfrom the top(?: of(?: the)?(?: (?:plane|slope|ramp|hill|incline))?)?\b"#)
        guard StraightLine.read(&all, &stage) else { return nil }
        all.drop(#"\b"# + along + #"\b"#)
        all.drop(#"\bby (?:a |the )?force(?: of)?(?: magnitude)? (?-i:[PFXT]) N\b"#)
        all.drop(#"\b(?:on|down|along|to|of|up)? ?(?:a|the|its) (?:line of greatest slope of the )?(?:fixed )?(?:plane|slope|ramp|hill|incline)(?: surface)?\b|\b(?:which |that )?(?:is )?inclined\b|\bto the horizontal\b|\b(?:plane|slope|ramp|hill|incline)\b|\bbetween the \w+ and the ¦|\bacting (?:on (?:it|the \w+))?\b|\b(?:up|down)(?:wards?)?\b|\b(?:light |inextensible )*(?:string|rope|cable)\b|\b(?:is |being )?(?:pulled|pushed|dragged|hauled|slides?|sliding|moves?|moving|accelerates|travels|released|attached|held|placed|rests?|at rest|in equilibrium|stationary|remains)\b|\bparallel\b|\bforces?\b|\binitial(?:ly)?\b|\binstantaneous(?:ly)?\b|\bfrom rest\b|\bacceleration\b(?= ¦)|\bof the motion\b"#)
        guard Self.isDone(all) else { return nil }

        let sine = Expr.symbol("sin " + slope.text), cosine = Expr.symbol("cos " + slope.text), M: Expr = m.map(n) ?? .symbol("m"), mass = m ?? .one
        let pullDown = Paper.worked(mass * g * slope.sine), R = Paper.worked(mass * g * slope.cosine), most = Paper.worked((μ ?? .zero) * R)
        var steps: [Step] = []
        func frictionStep(_ why: String) {
            guard let μ else { return }
            steps.append(m == nil ? Step("Find the friction", "At right angles to the slope, R = mg cos θ. \(why)", [MathLine(.symbol("F"), .multiply([n(μ), .symbol("m"), .symbol("g"), cosine]))])
                : Step("Find the friction", "At right angles to the slope, R = mg cos θ. \(why) " + gravity, [MathLine(.symbol("R"), .multiply([M, n(g), cosine]), seen(R), relation: "="), MathLine(.symbol("F"), .multiply([n(μ), seen(R)])), result("F", most)]))
        }
        /// The forces up the slope: the pull (or its letter), less the weight's part, less friction or plus it.
        func upwards(_ pull: Expr?, frictionUp: Bool) -> Expr {
            var terms: [Expr] = pull.map { [$0] } ?? []
            terms.append(minus(.multiply([M, m == nil ? .symbol("g") : n(g), sine])))
            if let μ { terms.append(m == nil ? (frictionUp ? .multiply([n(μ), .symbol("m"), .symbol("g"), cosine]) : minus(.multiply([n(μ), .symbol("m"), .symbol("g"), cosine]))) : (frictionUp ? seen(most) : minus(seen(most)))) }
            return terms.count == 1 ? terms[0] : .add(terms)
        }

        // Resting there: is there enough friction?
        if goal == "friction" {
            guard let μ, m != nil, P == nil, !isPulled, !isThrown, stage.known == 0 || stage.u == .zero && stage.known == 1, question.has(#"\brests?\b|\bat rest\b|\bequilibrium\b"#), isLimiting == nil, !isDown else { return nil }
            _ = μ
            guard Paper.size(pullDown) <= Paper.size(most) else { return nil }
            frictionStep("Friction can be anything up to μR.")
            steps.append(Step("Balance the forces along the slope", "Holding it still only needs the part of the weight down the slope, which is less than that.", [MathLine(.symbol("F"), .multiply([M, n(g), sine])), result("F", pullDown)]))
            return told("friction", pullDown, "N", steps)
        }

        // The size of a pull that isn't known.
        if ["tension", "force", "least"].contains(goal) {
            guard P == nil, let m, isPulled else { return nil }
            var a = stage.a
            if isSteady || isLimiting != nil { guard a == nil, stage.known == 0 else { return nil }; a = .zero }
            if a == nil, stage.known == 3, let found = stage.finding("a") { a = found.value; steps += [stage.written("a")] + found.steps }
            let downhill = isLimiting?[0].lowercased().contains("down") == true
            // (Which way it's about to go has to be said: friction points the other way.)
            guard let a, isLimiting == nil || downhill || isLimiting![0].lowercased().contains("up"), goal != "least" || isLimiting != nil, isUp || downhill, !(isDown && !downhill) else { return nil }
            frictionStep(downhill ? "It's about to slide down, so friction is μR, up the slope." : "It's moving up, so friction is μR, down the slope.")
            let value = Paper.worked(m * a + pullDown + (downhill ? minus(most) : most))
            guard Paper.size(value) > 0 else { return nil }
            let letter = goal == "tension" ? "T" : "P"
            steps.append(Step(a == .zero ? "Balance the forces along the slope" : "Use F = ma up the slope", μ == nil ? gravity : "", [MathLine(upwards(.symbol(letter), frictionUp: downhill), a == .zero ? .zero : .multiply([M, n(a)])), result(letter, value)]))
            return told(goal == "tension" ? "tension" : "force", value, "N", steps)
        }

        // How it speeds up or slows down.
        guard isLimiting == nil, !isSteady, stage.a == nil, !isPulled || P != nil && m != nil else { return nil }
        let isClimbing = isThrown || isPulled
        guard isClimbing ? isUp : isDown else { return nil }
        let a: Expr
        if isClimbing {
            a = Paper.worked(((P ?? .zero) - pullDown - most) / mass)
            // (A pull too small to move it up is another question.)
            guard isThrown || Paper.size(a) > 0 else { return nil }
            frictionStep("It's moving up, so friction is μR, down the slope.")
            steps.append(Step("Use F = ma up the slope", isThrown ? "Nothing pushes it up any more, so it slows down. " + (m == nil ? "m cancels. " + gravity : "") : (μ == nil ? gravity : ""), [MathLine(upwards(P.map(n), frictionUp: false), .multiply([M, .symbol("a")])), result("a", a)]))
        } else {
            a = Paper.worked((pullDown - most) / mass)
            guard Paper.size(a) > 0 else { return nil }
            frictionStep("It's sliding down, so friction is μR, up the slope.")
            steps.append(Step("Use F = ma down the slope", m == nil ? "m cancels. " + gravity : (μ == nil ? gravity : ""), [MathLine(.add([.multiply([M, m == nil ? .symbol("g") : n(g), sine])] + (μ == nil ? [] : [m == nil ? minus(.multiply([n(μ!), .symbol("m"), .symbol("g"), cosine])) : minus(seen(most))])), .multiply([M, .symbol("a")])), result("a", a)]))
        }
        if goal == "acceleration" || goal == "deceleration" {
            guard stage.known == 0 || stage.known == 1 && stage.u != nil else { return nil }
            let isSlowing = Paper.size(a) < 0
            guard isSlowing || goal == "acceleration" else { return nil }
            return told(goal, isSlowing ? Paper.worked(-a) : a, "m/s²", steps, note: isSlowing && goal == "acceleration" ? "It's down the slope: it's slowing down." : nil)
        }
        // Then how far, how fast or how long, with that acceleration.
        let letter = ["distance": "s", "speed": "v", "time": "t"][goal]!
        // (Going up, it's as far as it goes: to where it stops.)
        if isThrown, letter == "s", stage.v == nil { guard question.has(#"\bcom\w* to (?:instantaneous )?rest\b|\bgreatest\b|\bfurthest\b|\bbefore (?:it|the \w+) (?:stops|first comes)"#) else { return nil }; stage.v = .zero }
        guard stage[letter] == nil, stage.known == 2 else { return nil }
        stage.a = a
        guard let found = stage.finding(letter), Paper.size(found.value) > 0 else { return nil }
        // (Thrown up, it's only the way up that has this acceleration.)
        if isThrown, let u = stage.u, letter != "s", Paper.size(u) + Paper.size(a) * Paper.size(stage.t ?? found.value) < -1e-9 { return nil }
        steps += found.steps
        return told(goal, found.value, ["s": "m", "v": "m/s", "t": "seconds"][letter]!, steps)
    }

    /// A car going up (or down) a hill against a resistance: the driving force has the weight's part to hold up too.
    func drivenOnAHill() -> Problem? {
        guard goal == "driving" || goal == "acceleration", question.has(#"\b(?:hill|slope|road|incline|gradient)\b"#), question.has(#"\binclined\b|\bangle\b"#), question.has(#"\bresist\w*|\bfrictional force\b"#), question.has(#"\b(?:car|van|lorry|truck|bus|train|cyclist|motorbike|motorcycle|vehicle)\b"#),
              !question.has(#"\b(?:trailer|caravan|tow\w*|power|work|coefficient|rough|brak\w*|decelerat\w*|rolls?|pulley|string|rope|maximum|two)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        guard let slope = Self.angle(&all) else { return nil }
        let kilograms = Self.masses(&all)
        guard kilograms.count == 1, let m = kilograms.first else { return nil }
        let isDown = question.has(#"\bdown (?:a |the )?(?:straight |hill|slope|road|incline)"#), isUp = question.has(#"\bup (?:a |the )?(?:straight |hill|slope|road|incline)"#)
        guard isDown != isUp else { return nil }
        guard let back = all.take(#"\b(?:a |the |total |constant )*(?:resistances?|resistive forces?|resisting forces?|frictional force)(?: forces?)?(?: (?:to (?:its |the )?motion|of|is|are|=|total|acting|on the \w+))* ?\#(Self.N) N\b"#), let R = PaperText.value(back[1]) else { return nil }
        all.drop(#"\b(?:up|down) (?:a |the )?(?:straight )?(?:hill|slope|road|incline)\b(?: ?¦)*(?: (?:which is |that is )?(?:inclined )?(?:at )?(?:to the horizontal)?)?"#)
        all.rest = all.rest.replacingOccurrences(of: #"(?: |¦)+"#, with: " ", options: .regularExpression)
        var D: Expr?
        if let f = all.take(#"\b(?:a |an |the |its )?(?:constant )?(?:driving|tractive|forward|engine'?s?) (?:force|thrust)(?: (?:of|is|=))* ?\#(Self.N) N\b"#) { D = PaperText.value(f[1]) }
        let isSteady = all.take(#"\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: (?:of )?\#(Self.N) mps)?\b"#) != nil
        // (How fast it's going at that moment makes no difference to the forces.)
        if !isSteady { all.drop(#"\b(?:at|when (?:its|the) speed is|when it is (?:moving|travelling) at)(?: a)?(?: speed of)? \#(Self.N) mps\b"#) }
        var a: Expr? = isSteady ? .zero : nil
        if !isSteady, let f = all.take(#"\b(?:accelerat\w*|acceleration)(?: (?:uniformly|at|of|with|is|a|to the horizontal))* ?\#(Self.N) mpss\b"#) { a = PaperText.value(f[1]) }
        all.drop(#"\b(?:up|down) (?:a |the )?(?:straight )?(?:hill|slope|road|incline)\b|\b(?:which is |that is )?inclined\b|\bto the horizontal\b|\bmotion\b|\bagainst\b|\b(?:car|van)'s\b|\b(?:drives|driven|climbs?|climbing)\b"#)
        guard Self.isDone(all) else { return nil }
        let part = Paper.worked(m * g * slope.sine), held: Expr = .multiply([n(m), n(g), .symbol("sin " + slope.text)])
        let why = "The weight has a part mg sin θ down the slope, which \(isUp ? "holds it back" : "helps it"). " + gravity
        if goal == "driving" {
            guard D == nil, let a else { return nil }
            let value = Paper.worked(m * a + R + (isUp ? part : minus(part)))
            guard Paper.size(value) > 0 else { return nil }
            return told("driving force", value, "N", [Step(a == .zero ? "Balance the forces along the slope" : "Use F = ma along the slope", why, [MathLine(.add([.symbol("D"), minus(n(R)), isUp ? minus(held) : held]), a == .zero ? .zero : .multiply([n(m), n(a)])), result("D", value)])])
        }
        guard let D, a == nil else { return nil }
        let value = Paper.worked((D - R - (isUp ? part : minus(part))) / m)
        guard Paper.size(value) > 0 else { return nil }
        return told("acceleration", value, "m/s²", [Step("Use F = ma along the slope", why, [MathLine(.add([n(D), minus(n(R)), isUp ? minus(held) : held]), .multiply([n(m), .symbol("a")])), result("a", value)])])
    }

    // MARK: Over a pulley

    /// One block on a table or a slope, the other hanging: the hanging one pulls it to the edge.
    func overTheEdge() -> Problem? {
        guard question.has(#"\bpulley\b"#), question.has(#"\bhang\w*\b|\bsuspended\b|\bvertically below\b"#), question.has(#"\btable\b|\bplane\b|\bslope\b|\bbench\b|\bhorizontal surface\b"#), ["acceleration", "tension", "onPulley"].contains(goal),
              !question.has(#"\b(?:resist\w*|breaks?|cut|three|third|removed|both (?:planes|slopes)|two (?:planes|slopes))\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        // Which one hangs: its letter where they have them, or the mass said nearest before "hanging".
        let text = question.text
        var order: [(name: String, mass: Expr)] = []
        if let m = all.take(#"\b(?-i:([A-Z])) and (?-i:([A-Z])),? (?:of|have|has|with) mass(?:es)? \#(Self.N) kg and \#(Self.N) kg(?: respectively)?\b"#), let one = PaperText.value(m[3]), let two = PaperText.value(m[4]) {
            order = [(m[1], one), (m[2], two)]
        } else {
            while order.count < 3, let m = all.take(#"\b(?:(?:particle|block|box|mass|ball|object|weight|body|sphere|bucket) )?(?-i:([A-Z]))?,? ?(?:of |has |with |which has |and )*(?:a )?mass (?:of |is )?\#(Self.N) kg\b|(?<!\d)\#(Self.N) kg (?:particle|block|box|mass|ball|object|weight|body)\b"#) {
                guard let mass = PaperText.value(m[2].isEmpty ? m[3] : m[2]) else { return nil }
                order.append((m[1], mass))
            }
        }
        guard order.count == 2 else { return nil }
        var hanging: Int?, resting: Int?
        let named = !order[0].name.isEmpty && !order[1].name.isEmpty && order[0].name != order[1].name
        /// The mass said nearest before a place in the question, or the first after it.
        func nearest(before place: String.Index) -> Int { String(text[..<place]).matches(#"\d(?= kg\b)"#).count - 1 }
        let thing = #"(?:particle|block|box|mass|ball|object|weight|body|sphere|bucket|load)"#
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        // "a hanging mass of 2 kg", "a freely hanging particle Q": what's said straight after the word is what hangs.
        let after = text.range(of: #"\b(?:hanging|suspended) (?:freely |vertically )?\#(thing)\b"#, options: options)
        let on = text.range(of: #"\b(?:on|along|across) (?:a |the |an )?(?:rough |smooth |horizontal |fixed |level |inclined )*(?:table|plane|surface|slope|bench)\b"#, options: options)
        if named {
            func letter(_ part: Substring, last: Bool) -> Int? {
                let found = String(part).matches(#"(?<![A-Za-z])[A-Z](?![A-Za-z])"#).filter { name in order.contains { $0.name == name } }
                return (last ? found.last : found.first).flatMap { name in order.firstIndex { $0.name == name } }
            }
            // "P rests on the table and Q hangs", "B hangs freely".
            if let after { hanging = letter(text[after.upperBound...], last: false) } else if let word = text.range(of: #"\b(?:hangs?|hanging|suspended)\b"#, options: options) { hanging = letter(text[..<word.lowerBound], last: true) }
            if let on { resting = letter(text[..<on.lowerBound], last: true) }
        } else if let after { hanging = nearest(before: after.upperBound) + 1 } else if let word = text.range(of: #"\b(?:hangs?|hanging|suspended)\b"#, options: options) { hanging = nearest(before: word.lowerBound) }
        if !named, let on, nearest(before: on.lowerBound) >= 0 { resting = nearest(before: on.lowerBound) }
        // (The one that's on the table can't be the one that hangs: then it hasn't been understood.)
        if let resting, resting == hanging { return nil }
        guard let hanging, order.indices.contains(hanging), let onTop = order.indices.first(where: { $0 != hanging }) else { return nil }
        let B = order[hanging].mass, A = order[onTop].mass
        let μ = Self.coefficient(&all)
        var slope: Forces.Parts.Angle?
        if question.has(#"\b(?:plane|slope)\b"#), question.has(#"\binclined\b|°|\bangle\b"#) { guard let found = Self.angle(&all) else { return nil }; slope = found }
        else { guard question.has(#"\bhorizontal\b|\btable\b|\bbench\b"#) else { return nil } }
        // (The pulley's smooth too: it's the table that says whether there's friction.)
        let top = #"(?:horizontal |fixed |level |inclined )*(?:table|plane|surface|slope|bench)"#
        let isRough = question.has(#"\brough "# + top), isSmooth = question.has(#"\bsmooth "# + top)
        guard isRough != isSmooth || μ != nil, isRough || !isSmooth ? μ != nil : μ == nil else { return nil }
        var stage = StraightLine.Stage()
        guard StraightLine.read(&all, &stage), stage.known == 0 || stage.known == 1 && stage.u == .zero else { return nil }
        all.drop(#"\b(?:rough|smooth|light|inextensible|taut|fixed|small|frictionless|horizontal|level|inclined|vertical(?:ly)?|freely|straight|strings?|ropes?|pulley|table|plane|slope|bench|surface|edge|end|ends|top|connected|attached|joined|tied|hangs?|hanging|suspended|below|above|two|both|other|another|each|respectively|system|released|from rest|at rest|held|rests?|initially|mass(?:es)?|equilibrium|between|to the horizontal|parallel to the|line of greatest slope|part|over|passes|passing|up|down)\b"#)
        guard Self.isDone(all) else { return nil }
        let sine = slope?.sine ?? .zero, cosine = slope?.cosine ?? .one
        let own = Paper.worked(A * g * sine), R = Paper.worked(A * g * cosine), F = Paper.worked((μ ?? .zero) * R), drive = Paper.worked(B * g)
        let net = Paper.worked(drive - own - F)
        // (Held by friction, or going the other way: not this one.)
        guard Paper.size(net) > 1e-9 else { return nil }
        let a = Paper.worked(net / (A + B)), T = Paper.worked(B * (g - a))
        var steps: [Step] = []
        if let μ { steps.append(Step("Find the friction", "It's sliding, so F = μR. " + gravity, [MathLine(.symbol("R"), .multiply([n(A), n(g)] + (slope.map { [.symbol("cos " + $0.text)] } ?? [])), seen(R), relation: "="), MathLine(.symbol("F"), .multiply([n(μ), seen(R)])), result("F", F)])) }
        var along: [Expr] = [.symbol("T")]
        if let slope { along.append(minus(.multiply([n(A), n(g), .symbol("sin " + slope.text)]))) }
        if μ != nil { along.append(minus(seen(F))) }
        steps.append(Step("Use F = ma for each one", "They have the same acceleration, and the tension is the same all along the string." + (μ == nil ? " " + gravity : ""), [
            MathLine(.add([.multiply([n(B), n(g)]), minus(.symbol("T"))]), .multiply([n(B), .symbol("a")])),
            MathLine(along.count == 1 ? along[0] : .add(along), .multiply([n(A), .symbol("a")]))]))
        steps.append(Step("Add the two equations", "T is taken away in one and added in the other, so it goes. Then solve for a.", [MathLine(seen(net), .multiply([n(Paper.worked(A + B)), .symbol("a")])), result("a", a)]))
        if goal == "acceleration" { return told("acceleration", a, "m/s²", steps) }
        steps.append(Step("Put a back in", "Use one of the two equations, now that a is known.", [MathLine(.symbol("T"), .multiply([n(B), .add([n(g), minus(seen(a))])])), result("T", T)]))
        if goal == "tension" { return told("tension", T, "N", steps) }
        // Two pulls of T at right angles, along the table and down.
        guard slope == nil else { return nil }
        let force = Paper.worked(T * Expr.two.squareRoot())
        steps.append(Step("Add the two pulls on the pulley", "One goes along the table and one goes down, at right angles.", [MathLine(.symbol("force"), Expr.add([.power(seen(T), .two), .power(seen(T), .two)]).squareRoot()), result("force", force)]))
        return told("force on the pulley", force, "N", steps)
    }

    /// Two hanging masses: the pulley carries both sides of the string.
    func onThePulley() -> Problem? {
        guard goal == "onPulley", !question.has(#"\b(?:plane|slope|inclined|wedge|table|rough|coefficient|resist)"#) else { return nil }
        var other = self
        other.goal = "tension"
        other.ask = PaperText.piece("")
        guard let problem = other.pulley(), case .worded(_, let answers) = problem.kind, let T = answers.first?.parts.last, answers.count == 1 else { return nil }
        let force = Paper.worked(.two * T)
        return told("force on the pulley", force, "N", problem.lead + [Step("Add the two pulls on the pulley", "The string pulls down on both sides.", [MathLine(.symbol("force"), .multiply([.two, T])), result("force", force)])])
    }

    /// The heavier of two hanging masses reaches the ground: how fast, from how far it had to go.
    func pulleyLanding() -> Problem? {
        guard goal == "speed" || goal == "time", question.has(#"\bpulley\b"#), question.has(#"\b(?:hits|reaches|strikes)(?: the)? (?:ground|floor)\b"#), !question.has(#"\b(?:plane|slope|inclined|wedge|table|rough|coefficient|resist\w*|rebound|bounc\w*|breaks?|afterwards|then(?! released))\b"#) else { return nil }
        var other = self
        // "Both are held 1 m above the ground": it's the heavier one that goes down that far.
        var names = other.story
        if let m = names.take(#"\b(?-i:([A-Z])) and (?-i:([A-Z])),? (?:of|have|has|with) mass(?:es)? \#(Self.N) kg and \#(Self.N) kg\b"#), let one = PaperText.value(m[3]), let two = PaperText.value(m[4]) {
            other.story.rest = other.story.rest.replacingOccurrences(of: #"\b(?:both |the |these |two )*(?:particles|they|masses) (?:are )?(?:initially )?held(?:,? (?:at rest|with the string taut)\b,?)* (?:at )?(?:a )?(?:height )?(?:of )?(?=\d+(?:\.\d+)? m above )"#, with: "\(Paper.size(one) > Paper.size(two) ? m[1] : m[2]) is ", options: [.regularExpression, .caseInsensitive])
        }
        // The two by their masses, where they've no letters.
        if !question.has(#"\b(?-i:[A-Z]) and (?-i:[A-Z])\b"#), let m = other.story.take(#"\b(?:two )?(?:particles|masses|blocks|objects|bodies) (?:of |with )?(?:mass(?:es)? )?\#(Self.N) kg and \#(Self.N) kg\b"#), let a = PaperText.value(m[1]), let b = PaperText.value(m[2]), Paper.size(a) != Paper.size(b) {
            let big = Paper.size(a) > Paper.size(b) ? a : b, text = Paper.text(big).replacingOccurrences(of: ".", with: #"\."#)
            other.story.rest = "P and Q have masses \(Paper.text(a)) kg and \(Paper.text(b)) kg. " + other.story.rest.replacingOccurrences(of: #"\bboth (?:particles |masses |of them )?(?:are |at )*(?:a height of )?(?=\d)"#, with: "\(big == a ? "P" : "Q") ", options: [.regularExpression, .caseInsensitive])
            other.ask.rest = other.ask.rest.replacingOccurrences(of: #"\bthe (?:\#(text) kg|heavier) (?:particle|mass|block|one|object|body)\b"#, with: big == a ? "P" : "Q", options: [.regularExpression, .caseInsensitive])
            return other.landing()
        }
        return other.landing()
    }

    private func landing() -> Problem? {
        var other = self
        guard let named = other.story.take(#"\b(?-i:([A-Z])) and (?-i:([A-Z])),? (?:of|have|has|with) mass(?:es)? \#(Self.N) kg and \#(Self.N) kg(?: respectively)?\b"#), let one = PaperText.value(named[3]), let two = PaperText.value(named[4]), Paper.size(one) != Paper.size(two) else { return nil }
        let heavy = Paper.size(one) > Paper.size(two) ? named[1] : named[2]
        // (Only the heavier one goes down.)
        guard let drop = other.story.take(#"\b(?:with |and |when )?(?-i:\#(heavy)) (?:is )?(?:at a height (?:of )?)?\#(Self.N) m above (?:the )?(?:horizontal )?(?:ground|floor)\b"#), let h = PaperText.value(drop[1]), Paper.size(h) > 0,
              other.ask.take(#"\b(?:(?:with|at) which |of (?-i:[A-Z]) |when |as |just before |for |taken |it takes )*(?-i:\#(heavy)|it)? ?(?:when it |to |just before it )?(?:hits?|reach(?:es)?|strikes?)(?: the)? (?:ground|floor)\b"#) != nil else { return nil }
        other.story.rest += " Two particles of mass \(Paper.text(one)) kg and \(Paper.text(two)) kg."
        other.goal = "acceleration"
        guard let problem = other.pulley(), case .worded(_, let answers) = problem.kind, answers.count == 1 else { return nil }
        let big = Paper.size(one) > Paper.size(two) ? one : two, small = Paper.size(one) > Paper.size(two) ? two : one, a = Paper.worked((big - small) * g / (big + small))
        if goal == "speed" {
            let v = Paper.worked((.two * a * h).squareRoot())
            return told("speed", v, "m/s", problem.lead + [Step("Use v² = u² + 2as", "\(heavy) starts from rest and goes down \(Paper.text(h)) m.", [MathLine(.power(.symbol("v"), .two), .multiply([.two, seen(a), n(h)])), result("v", v)])])
        }
        let t = Paper.worked((.two * h / a).squareRoot())
        return told("time", t, "seconds", problem.lead + [Step("Use s = ut + ½at²", "\(heavy) starts from rest and goes down \(Paper.text(h)) m.", [MathLine(n(h), .multiply([.half, seen(a), .power(.symbol("t"), .two)])), result("t", t)])])
    }

    /// A pull at an angle on a smooth level surface: its part along the ground speeds it up, its upward part takes some of the weight.
    func pulledOnSmooth() -> Problem? {
        let isSmooth = question.has(#"\bsmooth (?:horizontal |level )*(?:surface|table|plane|floor|ground)\b"#)
        guard isSmooth || question.has(#"\bresist"#) && question.has(#"\b(?:horizontal|level) (?:road|track|surface|table|plane|floor|ground|path)\b"#), goal == "acceleration" || goal == "reaction", !question.has(#"\b(?:rough|coefficient|frict\w*|pulley|inclined plane|plane inclined|slope|below|downwards?|wall|two|vertical)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        // What holds it back, all told.
        var D = Expr.zero
        if question.has(#"\bresist"#) {
            guard let m = all.take(#"\b(?:and )?(?:(?:there is|it (?:has|experiences|meets)|experiences|against) )?(?:a |the |its )?(?:total |constant |horizontal )*(?:resistances?|resistive force|resisting force)(?: (?:to|opposing) (?:its |the )?motion)?(?: (?:of|the \w+))*(?: (?:is|are|totals?|has|a|constant|magnitude|and|of|equal to))* ?\#(Self.N) N\b"#), let said = PaperText.value(m[1]) else { return nil }
            D = said
        }
        guard let rise = Self.angle(&all) else { return nil }
        let kilograms = Self.masses(&all)
        guard kilograms.count == 1, let m = kilograms.first, let f = all.take(#"\b(?:a |an |the )?(?:constant |pulling |single )*(?:force|pull|tension)(?: in the (?:string|rope))?(?: of| is)?(?: magnitude)? ?\#(Self.N) N\b"#), let P = PaperText.value(f[1]) else { return nil }
        all.drop(#"\b(?:to|above|with) the horizontal\b|\b(?:on|along|over|across) (?:a |the )?(?:smooth )?(?:horizontal |level )*(?:surface|table|plane|floor|ground|road|track|path)\b|\b(?:acting|acts|acted on|pulled|inclined|makes|by a (?:light )?(?:string|rope)|at rest|rests?|normal|initially)\b"#)
        guard Self.isDone(all) else { return nil }
        let up = Paper.worked(P * rise.sine), R = Paper.worked(m * g - up)
        // (More than its weight, and it leaves the ground.)
        guard Paper.size(R) > 0 else { return nil }
        if goal == "reaction" { return told("normal reaction", R, "N", [Step("Balance the forces up and down", "The pull holds up part of the weight. " + gravity, [MathLine(.add([.symbol("R"), .multiply([n(P), .symbol("sin " + rise.text)])]), .multiply([n(m), n(g)])), result("R", R)])]) }
        if Paper.size(D) > 0 {
            let across = Paper.worked(P * rise.cosine), a = Paper.worked((across - D) / m)
            guard Paper.size(a) > 0 else { return nil }
            return told("acceleration", a, "m/s²", [Step("Use F = ma along the ground", "Only the part of the pull along the ground counts, less the resistance.", [MathLine(.add([.multiply([n(P), .symbol("cos " + rise.text)]), .multiply([.minusOne, n(D)])]), .multiply([n(m), .symbol("a")])), result("a", a)])])
        }
        let a = Paper.worked(P * rise.cosine / m)
        return told("acceleration", a, "m/s²", [Step("Use F = ma along the ground", "Only the part of the pull along the ground counts, and there's no friction.", [MathLine(.multiply([n(P), .symbol("cos " + rise.text)]), .multiply([n(m), .symbol("a")])), result("a", a)])])
    }

    // MARK: A push downwards

    /// Pushed along rough level ground from above: the push adds to the reaction.
    func pushedDown() -> Problem? {
        guard question.has(#"\bpush\w*\b|\bthrust\b|\bforce\b"#), question.has(#"\bbelow the horizontal\b|\bdownwards? at\b|\bdownwards\b"#), question.has(#"\brough\b"#), ["acceleration", "reaction", "mostFriction", "friction", "coefficient"].contains(goal), !question.has(#"\b(?:plane inclined|slope|ramp|hill|pulley|tow\w*|wall|resist\w*)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        guard let dip = Self.angle(&all) else { return nil }
        let kilograms = Self.masses(&all), μ = Self.coefficient(&all)
        guard kilograms.count == 1, let m = kilograms.first, let f = all.take(#"\b(?:a |an |the )?(?:constant )?(?:force|push|thrust)(?: of| is)?(?: magnitude)? ?\#(Self.N) N\b"#), let P = PaperText.value(f[1]) else { return nil }
        let isLimiting = all.take(#"\b(?:is |just )*(?:on the point of|about to|in limiting equilibrium|on the verge of)(?: (?:sliding|slide|slip|slipping|moving|move))?\b|\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)\b"#) != nil
        all.drop(#"\b(?:rough|below|downwards?|horizontal(?:ly)?|table|plane|surface|acting|acts|pushed|inclined|an angle|direction|initially at rest|at rest|rests?|from rest)\b"#)
        guard Self.isDone(all) else { return nil }
        let across = Paper.worked(P * dip.cosine), R = Paper.worked(m * g + P * dip.sine)
        var steps = [Step("Balance the forces up and down", "The push goes downwards too, so the reaction is more than the weight. " + gravity, [MathLine(.symbol("R"), .add([.multiply([n(m), n(g)]), .multiply([n(P), .symbol("sin " + dip.text)])])), result("R", R)])]
        if goal == "reaction" { return told("normal reaction", R, "N", steps) }
        if goal == "coefficient" {
            guard isLimiting, μ == nil else { return nil }
            steps.append(Step("Use friction = μR", "It balances the part of the push along the ground.", [MathLine(.multiply([.symbol("μ"), seen(R)]), .multiply([n(P), .symbol("cos " + dip.text)])), result("μ", across / R)]))
            return told("coefficient of friction", across / R, nil, steps)
        }
        guard let μ else { return nil }
        let most = Paper.worked(μ * R)
        steps.append(Step("Multiply the reaction by μ", "Friction is at most μR.", [MathLine(.symbol("F"), .multiply([n(μ), seen(R)])), result("F", most)]))
        if goal != "acceleration" { return goal == "mostFriction" ? told("maximum friction", most, "N", steps) : nil }
        guard !isLimiting, Paper.size(across) > Paper.size(most) else { return nil }
        let a = Paper.worked((across - most) / m)
        steps.append(Step("Use F = ma along the ground", "The resultant force is the part of the push along the ground, less the friction.", [MathLine(.add([.multiply([n(P), .symbol("cos " + dip.text)]), minus(seen(most))]), .multiply([n(m), .symbol("a")])), result("a", a)]))
        return told("acceleration", a, "m/s²", steps)
    }
}
