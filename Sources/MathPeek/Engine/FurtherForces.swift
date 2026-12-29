import Foundation

/// Rockets lifting off, things falling at a steady speed, and a box held on a slope by a push that's horizontal.
extension Forces.Parts {
    private func seen(_ value: Expr) -> Expr { Engine.presentNumber(Paper.worked(value), decimals: true).0 }

    /// Straight up under a thrust, or straight up or down with nothing changing its speed.
    func risingOrSteady() -> Problem? {
        guard !question.has(#"\b(?:horizontal\w*|plane|slope|inclined|pulley|lift(?! off)|elevator|cable|rope|string|chain|two|both|attached|carrying|basket|upthrust|coefficient|rough|power|work|energy|then|until|breaks?|cut)\b|°"#) else { return nil }
        let isSteady = question.has(#"\b(?:at|with|reaches|reached) (?:a |its |the )?(?:constant|steady|terminal) (?:speed|velocity)\b|\bterminal (?:speed|velocity)\b"#)
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        let kilograms = Self.masses(&all)
        guard kilograms.count == 1, let m = kilograms.first else { return nil }
        let weight = Paper.worked(m * g)
        // "A parachutist falls at a constant speed": the air holds up all of the weight.
        if goal == "resistance", isSteady, question.has(#"\bfall(?:s|ing)?\b|\bdescend(?:s|ing)?\b"#) {
            all.drop(#"\bparachutists?\b|\b(?:falls?|falling|descends?|descending)\b|\bvertical(?:ly)?\b|\bdownwards?\b|\b(?:at|with|reaches|reached|has) (?:a |its |the )?(?:constant|steady|terminal) (?:speed|velocity)(?: of \#(Self.N) mps)?\b|\bterminal (?:speed|velocity)\b|\bthrough the air\b|\bacting on (?:him|her|it|them|the \w+)\b|\b(?:open )?parachute\b"#)
            guard Self.isDone(all) else { return nil }
            return told("resistance", weight, "N", [Step("Balance the forces", "Its speed doesn't change, so the resistance upwards equals the weight. " + gravity, [MathLine(.symbol("R"), .multiply([n(m), n(g)])), result("R", weight)])])
        }
        // A rocket or a helicopter going up.
        guard question.has(#"\b(?:rocket|helicopter|drone|spacecraft|space shuttle|firework)\b"#), !question.has(#"\b(?:downwards?|descend\w*|land(?:s|ing)|hover\w*|falls?|falling)\b"#), ["acceleration", "driving", "force"].contains(goal) else { return nil }
        var T: Expr?, R = Expr.zero, a: Expr?
        if let f = all.take(#"\b(?:(?:an?|the|its|total|upward|vertical|constant|lift(?:ing)?|engine'?s?|engines|rocket|provides?|produces?|exerts?|gives?|with|has|of|and) )*(?:thrust|force)(?: (?:of|is|from|its|the|engines?|a|magnitude|=))* ?\#(Self.N) N\b"#) { T = PaperText.value(f[1]) }
        if let f = all.take(#"\b(?:(?:an?|the|total|constant|and|with|against|there is) )*(?:air )?resist(?:ance|ive force)(?: (?:of|is|to|its|the|motion|=|magnitude))* ?\#(Self.N) N\b"#) { guard let said = PaperText.value(f[1]) else { return nil }; R = said }
        if let f = all.take(#"\b(?:(?:an?|the|with|has|its|initial|upward|vertical|constant) )*accelerat(?:ion|es|ing)(?: (?:of|is|at|upwards?|vertically))* ?\#(Self.N) mpss\b(?: (?:vertically )?upwards?)?"#) { a = PaperText.value(f[1]) }
        if isSteady { all.drop(#"\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: of \#(Self.N) mps)?\b"#) }
        all.drop(#"\bvertical(?:ly)?\b|\bupwards?\b|\b(?:takes?|taking|lifts?|lifting|blasts?) off\b|\b(?:its|the|by) engines?\b|\bengines?\b|\b(?:rises|rising|launched|climbs|climbing)\b|\bfrom rest\b|\binitially\b|\bthrust\b(?= ¦)"#)
        guard Self.isDone(all) else { return nil }
        func equation(_ T: Expr, _ a: Expr) -> MathLine { MathLine(.add([T, minus(.multiply([n(m), n(g)]))] + (R == .zero ? [] : [minus(n(R))])), .multiply([n(m), a])) }
        let why = "The thrust acts up; the weight" + (R == .zero ? " acts" : " and the resistance act") + " down. " + gravity
        if goal == "acceleration" {
            guard let T, a == nil else { return nil }
            let value = Paper.worked((T - weight - R) / m)
            guard Paper.size(value) > 0 else { return nil }
            return told("acceleration", value, "m/s²", [Step("Use F = ma upwards", why, [equation(n(T), .symbol("a")), result("a", value)])])
        }
        guard T == nil, let up = a ?? (isSteady ? .zero : nil) else { return nil }
        let value = Paper.worked(m * up + weight + R)
        return told(goal == "driving" ? "thrust" : "force", value, "N", [Step("Use F = ma upwards", why, [equation(.symbol("T"), n(up)), result("T", value)])])
    }

    /// A push that's horizontal, holding something still on a slope: part of it goes up the slope and part goes into it.
    func pushedAcross() -> Problem? {
        guard question.has(#"\bhorizontal force\b|\bforce[^.]{0,30}\bacting horizontally\b"#), question.has(#"\b(?:plane|slope|ramp|incline)\b"#), question.has(#"\b(?:held|equilibrium|at rest|rests|stationary|about to|point of|prevent)\b"#), ["reaction", "force", "least", "friction"].contains(goal),
              !question.has(#"\b(?:pulley|string|rope|accelerat\w*|released|slides|moves|parallel|two|both|then|removed|projected|speed|away from the plane)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        guard let slope = Self.angle(&all) else { return nil }
        let kilograms = Self.masses(&all), μ = Self.coefficient(&all)
        var W: Expr?
        if let m = all.take(#"\bweight (?:of |is )?\#(Self.N) N\b"#) { W = PaperText.value(m[1]) }
        guard (kilograms.count == 1) != (W != nil), kilograms.count <= 1 else { return nil }
        let isRough = all.take(#"\brough\b"#) != nil || μ != nil, isSmooth = all.take(#"\bsmooth\b"#) != nil
        guard isRough != isSmooth else { return nil }
        var P: Expr?
        if let f = all.take(#"\b(?:a |an |the )?(?:constant )?horizontal force(?: of| is)?(?: magnitude)?(?: (?-i:[A-Z]) ?=)? ?\#(Self.N) N\b"#) ?? all.take(#"\b(?:a |the )?force(?: of)?(?: magnitude)? \#(Self.N) N,? acting horizontally\b"#) { P = PaperText.value(f[1]) }
        // Which way it's about to go: the least push only just stops it sliding down, the greatest only just doesn't move it up.
        let about = all.take(#"\b(?:is |just )*(?:on the point of|about to|on the verge of)(?: (?:sliding|slide|slip|slipping|moving|move))? (up|down)(?: the (?:plane|slope|ramp))?\b"#)
        var isUp: Bool? = about.map { $0[1].lowercased() == "up" }
        if goal == "least" { isUp = question.has(#"\b(?:greatest|maximum|largest)\b"#) }
        let isLimiting = all.take(#"\bin limiting equilibrium\b"#) != nil || isUp != nil
        all.drop(#"\b(?:(?:on|to|between|with|by|into|the|a|an|this|which|that|is|it|kept|remains?|placed|lies|resting|held|at|in|for|so|and|just|acting|acts|applied|prevents?|preventing|needed|required|hold|holds|keep|stop|from|of) )*(?:rest|equilibrium|still|place|stationary|plane|slope|ramp|incline|inclined|horizontal(?:ly)?|force|box|block|particle|sliding down|sliding|slipping|slipping down)\b|\b(?:rests?|held|weight)\b"#)
        guard Self.isDone(all), !all.isLeft(#"\bforce\b"#) else { return nil }
        let weight = W ?? Paper.worked(kilograms[0] * g), written = W.map { [n($0)] } ?? [n(kilograms[0]), n(g)], why = W == nil ? " " + gravity : ""
        let sine = Expr.symbol("sin " + slope.text), cosine = Expr.symbol("cos " + slope.text)
        let across = MathLine(.symbol("R"), .add([.multiply(written + [cosine]), .multiply([P.map(n) ?? .symbol("P"), sine])]))
        switch goal {
        case "reaction":
            if let P {
                let R = Paper.worked(weight * slope.cosine + P * slope.sine)
                return told("normal reaction", R, "N", [Step("Resolve at right angles to the slope", "The weight and the push both have a part into the slope." + why, [across, result("R", R)])])
            }
            guard isSmooth else { return nil }
            let R = Paper.worked(weight / slope.cosine)
            return told("normal reaction", R, "N", [Step("Balance the forces up and down", "The push is level, so only the upward part of R holds up the weight." + why, [MathLine(.multiply([.symbol("R"), cosine]), written.count == 1 ? written[0] : .multiply(written)), result("R", R)])])
        case "friction":
            guard isRough, let P, μ == nil, !isLimiting else { return nil }
            let down = Paper.worked(weight * slope.sine), up = Paper.worked(P * slope.cosine), F = Paper.worked(down - up), isDownhill = Paper.size(F) < 0
            return told("friction", isDownhill ? Paper.worked(-F) : F, "N", [Step("Balance the forces along the slope", "The weight has a part down the slope and the push has a part up it. Friction makes up the difference." + why, [MathLine(.symbol("F"), .add(isDownhill ? [.multiply([n(P), cosine]), minus(.multiply(written + [sine]))] : [.multiply(written + [sine]), minus(.multiply([n(P), cosine]))])), result("F", isDownhill ? Paper.worked(-F) : F)])], note: "It acts \(isDownhill ? "down" : "up") the slope.")
        default:
            guard P == nil else { return nil }
            if isSmooth {
                guard goal == "force" else { return nil }
                let value = Paper.worked(weight * slope.sine / slope.cosine)
                return told("force", value, "N", [Step("Balance the forces along the slope", "The part of the push up the slope holds back the part of the weight down it." + why, [MathLine(.multiply([.symbol("P"), cosine]), .multiply(written + [sine])), result("P", value)])])
            }
            guard let μ, let isUp else { return nil }
            let top = Paper.worked(slope.sine + (isUp ? μ : Paper.worked(-μ)) * slope.cosine), under = Paper.worked(slope.cosine - (isUp ? μ : Paper.worked(-μ)) * slope.sine)
            guard Paper.size(top) > 0, Paper.size(under) > 0 else { return nil }
            let value = Paper.worked(weight * top / under), friction = Expr.multiply([n(μ), .symbol("R")])
            return told(goal == "least" ? "\(isUp ? "greatest" : "least") force" : "force", value, "N", [
                Step("Resolve at right angles to the slope", "The weight and the push both have a part into the slope.", [across]),
                Step("Balance the forces along the slope", "It's about to slide \(isUp ? "up" : "down"), so friction is μR, \(isUp ? "down" : "up") the slope.", [MathLine(isUp ? .multiply([.symbol("P"), cosine]) : .add([.multiply([.symbol("P"), cosine]), friction]), isUp ? .add([.multiply(written + [sine]), friction]) : .multiply(written + [sine]))]),
                Step("Put R in and solve for P", gravity, [result("P", value)])])
        }
    }
}

extension Forces.Parts {
    /// Pulled along rough level ground by a rope that slopes up, just about to move or at a steady speed: the pull holds up some of the weight, so R isn't mg.
    func pulledOnRough() -> Problem? {
        guard goal == "tension" || goal == "coefficient" || goal == "force" || goal == "least" || goal == "reaction", question.has(#"°|\b(?:sin|cos|tan) ?[αθβ]"#), question.has(#"\b(?:rough|friction)\b"#), question.has(#"\b(?:rope|string|cable|chain|pull\w*|drag\w*|tow\w*|above the horizontal|upwards)\b"#),
              question.has(#"\b(?:constant|steady) (?:speed|velocity)\b|\blimiting equilibrium\b|\b(?:on the )?point of (?:moving|slipping|sliding)\b|\b(?:about|just begins|begins) to (?:move|slip|slide)\b"#),
              !question.has(#"\b(?:slope|inclined plane|hill|ramp|plane inclined|push\w*|below|downwards?|two|both|trailer|accelerat\w*|decelerat\w*|smooth|pulley|horizontal (?:force|rope|string|pull)|wall|lift|(?:up|down) (?:a|the))\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        let N = Self.N
        let μ = Self.coefficient(&all), kilograms = Self.masses(&all)
        guard kilograms.count == 1, Paper.size(kilograms[0]) > 0 else { return nil }
        all.drop(#"\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: of \#(N) mps)?\b"#)
        var pull: Expr?
        if let m = all.take(#"\b(?:(?:with|has|the|a|by|force|tension|pull|in|rope|string|cable|chain|of|is|magnitude|constant) )*(?:force|tension|pull)(?: in the (?:rope|string|cable|chain))?(?: (?:of|is))?(?: magnitude)? ?\#(N) N\b"#) { pull = PaperText.value(m[1]) }
        guard let slope = Self.angle(&all) else { return nil }
        guard (pull != nil) != (goal == "tension" || goal == "force" || goal == "least"), goal == "reaction" || (μ != nil) != (goal == "coefficient") else { return nil }
        if goal == "least" { guard question.has(#"\b(?:least|minimum|smallest)\b"#) else { return nil } }
        all.drop(#"\b(?:in )?limiting equilibrium\b|\b(?:on )?(?:the )?point of (?:moving|slipping|sliding)\b|\b(?:just )?(?:about|begins) to (?:move|slip|slide)\b|\b(?:above|to|with) the (?:horizontal|ground|floor|rod|table|surface)\b|\b(?:being |is )?(?:pulled|dragged|towed) (?:upwards|up)\b|\bupwards\b"#)
        all.drop(#"\b(?:along|across|over|on|threaded on) (?:a |the )?(?:fixed |rough |level |straight )*(?:horizontal )?(?:rough )?(?:ground|floor|surface|road|field|table|plane|rod|track)\b|\b(?:between|and) (?:the )?\w+ and the (?:ground|floor|surface|table|rod|plane|road)\b"#)
        all.drop(#"\b(?:rough|horizontal|level|inclined|rope|string|cable|chain|attached|using|light|inextensible|makes?|making|an angle|coefficient of friction|friction|rests?|resting|equilibrium)\b"#)
        guard Self.isDone(all) else { return nil }
        let mass = kilograms[0], weight = Paper.worked(mass * g), sine = Expr.symbol("sin " + slope.text), cosine = Expr.symbol("cos " + slope.text), T = question.has(#"\btension\b"#) ? "T" : "P"
        let up = Step("Balance the forces up and down", "The pull holds up part of the weight, so R is less than mg. " + gravity, [MathLine(.symbol("R"), .add([.multiply([n(mass), n(g)]), minus(.multiply([pull.map(n) ?? .symbol(T), sine]))]))])
        if let pull {
            let R = Paper.worked(weight - pull * slope.sine), F = Paper.worked(pull * slope.cosine)
            guard Paper.size(R) > 0 else { return nil }
            var first = up
            first.lines.append(result("R", R))
            if goal == "reaction" { return told("normal reaction", R, "N", [first]) }
            return told("coefficient of friction", Paper.worked(F / R), nil, [first, Step("Balance the forces along the ground", "Friction equals the part of the pull along the ground.", [MathLine(.symbol("F"), .multiply([n(pull), cosine])), result("F", F)]),
                Step("Use F = μR", "Friction is as big as it can be. Divide F by R.", [MathLine(.symbol("μ"), .multiply([Engine.presentNumber(F, decimals: true).0, .power(Engine.presentNumber(R, decimals: true).0, .minusOne)])), result("μ", Paper.worked(F / R))])])
        }
        guard let μ, goal != "reaction" else { return nil }
        let value = Paper.worked(μ * weight / (slope.cosine + μ * slope.sine))
        return told(goal == "tension" ? "tension" : (goal == "least" ? "least force" : "force"), value, "N", [up,
            Step("Balance the forces along the ground", "Friction is μR, and the part of the pull along the ground equals it.", [MathLine(.multiply([.symbol(T), cosine]), .multiply([n(μ), .symbol("R")]))]),
            Step("Put R in and solve for \(T)", "Collect the \(T) terms on one side, then divide by what's in front of it.", [MathLine(.multiply([.symbol(T), .add([cosine, .multiply([n(μ), sine])])]), .multiply([n(μ), n(mass), n(g)])), result(T, value)])])
    }
}
