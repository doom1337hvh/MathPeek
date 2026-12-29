import Foundation

/// Something hanging still from two strings: both at the same angle, or each with its own. The strings' angles are from the vertical or from the
/// horizontal, whichever's said, and it's in equilibrium.
extension Forces.Parts {
    func betweenStrings() -> Problem? {
        guard goal == "tension", question.has(#"\btwo (?:(?:light|inextensible|identical|vertical|equal|thin|separate)(?: and|,)? )*(?:strings|ropes|cables|wires|chains)\b"#), question.has("°"), question.has(#"\b(?:hangs?|hanging|hung|suspended|supported|held|equilibrium)\b"#),
              !question.has(#"\b(?:pulley|ring|bead|beam|rod|plank|ladder|horizontal (?:force|string|rope|cable|wire)|plane|slope|accelerat\w*|lift|third|three|elastic|friction|rough|point (?-i:[A-Z]) (?:is )?above|smooth)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        // What hangs.
        let kilograms = Self.masses(&all)
        var W: Expr?, mass: Expr?
        if kilograms.count == 1 { mass = kilograms[0]; W = Paper.worked(kilograms[0] * g) }
        else if kilograms.isEmpty, let m = all.take(#"\b(?:of |has |with |a )*(?:weight|weighing) (?:of |is )?\#(Self.N) N\b"#) { W = PaperText.value(m[1]) }
        guard let W, Paper.size(W) > 0 else { return nil }
        // The angles: one for both, or two.
        let from = #"(?:to|with|from) the (?:downward |upward )?(vertical|horizontal)"#
        var angles: [Expr] = [], isUpright = false
        if let m = all.take(#"\b(?:angles of |at )?\#(Self.N)° and (?:at )?(?:an angle of )?\#(Self.N)° "# + from + #"\b"#) ?? all.take(#"\b(?:make|makes|making|at|inclined at) (?:angles (?:of )?)?\#(Self.N)° and \#(Self.N)° "# + from + #"\b"#), let a = PaperText.value(m[1]), let b = PaperText.value(m[2]) { angles = [a, b]; isUpright = m[3].lowercased() == "vertical" }
        else if question.has(#"\b(?:each|both)\b"#), let m = all.take(#"\b(?:(?:each|both)(?: (?:string|strings|of the strings|of them|rope|ropes|cable|cables|wire|wires|of which))? )?(?:(?:is|are|makes?|making|inclined|which|at|an|angles?|of|the same) )*\#(Self.N)° "# + from + #"\b"#), let a = PaperText.value(m[1]) { angles = [a]; isUpright = m[2].lowercased() == "vertical" }
        guard !angles.isEmpty, !all.isLeft("°"), angles.allSatisfy({ Paper.size($0) > 0 && Paper.size($0) < 90 }) else { return nil }
        all.drop(#"\b(?:hangs?|hanging|hung|suspended|supported|held|inclined|is|are|in|by|from|at rest|equilibrium|each|both|two|light|inextensible|identical|equal|strings?|ropes?|cables?|wires?|chains?|the|a|of|tensions?|attached|to|ceiling|which|fixed points?|on the same (?:horizontal )?level|same horizontal level)\b"#)
        guard Self.isDone(all) else { return nil }
        let weight: Expr = mass.map { .multiply([n($0), n(g)]) } ?? n(W), T = Expr.symbol("T")
        func name(_ angle: Expr, _ f: String) -> Expr { .symbol(f + " " + Paper.text(angle) + "°") }
        let up = isUpright ? "cos" : "sin", across = isUpright ? "sin" : "cos"
        func size(_ f: String, _ angle: Expr) -> Expr { f == "sin" ? .function(.sin, angle) : .function(.cos, angle) }

        if angles.count == 1 || angles[0] == angles[1] {
            let value = Paper.worked(W / (.two * size(up, angles[0])))
            return told("tension", value, "N", [Step("Balance the forces up and down", "The two strings are alike, so they have the same tension, and each holds up half the weight. " + (mass != nil ? gravity : ""), [MathLine(.multiply([.two, T, name(angles[0], up)]), weight), result("T", value)])])
        }
        // T₁ and T₂: across they balance each other, and up they balance the weight.
        let a = angles[0], b = angles[1]
        let bottom = Paper.worked(size(up, a) * size(across, b) + size(up, b) * size(across, a))
        let first = Paper.worked(W * size(across, b) / bottom), second = Paper.worked(W * size(across, a) / bottom)
        guard Paper.size(first) > 0, Paper.size(second) > 0 else { return nil }
        let T1 = Expr.symbol("T₁"), T2 = Expr.symbol("T₂")
        let steps = [Step("Balance the forces across", "T₁ is in the string at \(Paper.text(a))° and T₂ in the one at \(Paper.text(b))°.", [MathLine(.multiply([T1, name(a, across)]), .multiply([T2, name(b, across)]))]),
                     Step("Balance the forces up and down", "Together they hold up the weight. " + (mass != nil ? gravity : ""), [MathLine(.add([.multiply([T1, name(a, up)]), .multiply([T2, name(b, up)])]), weight)]),
                     Step("Solve the two together", "", [result("T₁", first), result("T₂", second)])]
        // (One of them, where it's said which.)
        guard question.has(#"\btensions?\b[^.]*\b(?:each|both|two|the (?:strings|ropes|cables|wires|chains))\b"#) else { return nil }
        return Paper.told("tension in each string", [result("T₁", first), result("T₂", second)].map { var line = $0; line.suffix = "N"; return line }, steps, text: input)
    }

    /// Two forces on one thing, at right angles, opposite ways or with an angle between them, and the acceleration they give it: the resultant first.
    func pushedTwoWays() -> Problem? {
        guard goal == "acceleration", question.has(#"\bforces\b"#), question.has(#"\b(?:right angles|perpendicular|opposite directions?|angle)\b"#),
              !question.has(#"\b(?:rough|friction|resist\w*|plane|slope|inclined|horizontal\w*|vertical\w*|string|pulley|weight|three|third|direction of|and (?:the |its )?direction|bearing|north|south|east|west|rest|speed|velocity|lift\w*|falls?)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        let kilograms = Self.masses(&all)
        guard kilograms.count == 1, let m = kilograms.first, Paper.size(m) > 0,
              let pair = all.take(#"\b(?:two )?(?:constant |horizontal )?forces (?:of |with )?(?:magnitudes? )?\#(Self.N) N and \#(Self.N) N\b"#), let P = PaperText.value(pair[1]), let Q = PaperText.value(pair[2]), Paper.size(P) > 0, Paper.size(Q) > 0 else { return nil }
        let R: Expr, step: Step
        if all.take(#"\b(?:at right angles|perpendicular)(?: to (?:each other|one another))?\b"#) != nil {
            R = Paper.worked((P * P + Q * Q).squareRoot())
            step = Step("Find the resultant force", "The two are at right angles, so use Pythagoras.", [MathLine(.power(.symbol("R"), .two), .add([.power(n(P), .two), .power(n(Q), .two)])), result("R", R)])
        } else if all.take(#"\bin opposite directions?\b"#) != nil {
            R = Paper.worked(Paper.size(P) >= Paper.size(Q) ? P - Q : Q - P)
            guard Paper.size(R) > 0 else { return nil }
            step = Step("Find the resultant force", "They pull against each other, so take one from the other.", [MathLine(.symbol("R"), .add([n(Paper.size(P) >= Paper.size(Q) ? P : Q), minus(n(Paper.size(P) >= Paper.size(Q) ? Q : P))]), n(R))])
        } else if let a = all.take(#"\b(?:at |with )?(?:an? )?angle (?:of )?\#(Self.N)° (?:to (?:each other|one another)|between them|apart)\b"#), let angle = PaperText.value(a[1]), Paper.size(angle) > 0, Paper.size(angle) < 180 {
            R = Paper.worked((P * P + Q * Q + .two * P * Q * .function(.cos, angle)).squareRoot())
            step = Step("Find the resultant force", "Put end to end, the forces make a triangle: use the cosine rule.", [MathLine(.power(.symbol("R"), .two), .add([.power(n(P), .two), .power(n(Q), .two), .multiply([.two, n(P), n(Q), .symbol("cos " + Paper.text(angle) + "°")])])), result("R", R)])
        } else { return nil }
        all.drop(#"\b(?:act(?:s|ing)?|on|each other|one another|only|constant|magnitude|size|resulting|the|of|a|its|particle|body|object)\b"#)
        guard Self.isDone(all) else { return nil }
        return told("acceleration", R / m, "m/s²", [step, Step("Use F = ma", "", [MathLine(Engine.presentNumber(R, decimals: true).0, .multiply([n(m), .symbol("a")])), result("a", R / m)])])
    }

    /// Pulled along the level at a steady speed by a rope at an angle: the part of the pull that's along the ground equals what holds it back.
    func pulledSteadily() -> Problem? {
        guard goal == "resistance" || goal == "friction", question.has(#"\b(?:constant|steady) (?:speed|velocity)\b"#), question.has("°"), question.has(#"\b(?:rope|string|cable|chain|tension|pulled|dragged|towed)\b"#),
              !question.has(#"\b(?:slope|plane|hill|ramp|up|down|below|push\w*|coefficient|two|both|trailer|caravan|accelerat\w*|decelerat\w*|smooth|vertical\w*)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        _ = Self.masses(&all)
        guard all.take(#"\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: of \#(Self.N) mps)?\b"#) != nil,
              let pull = all.take(#"\b(?:with |has |the |a )*(?:tension|force)(?: in the (?:rope|string|cable|chain))?(?: of| is)?(?: magnitude)? ?\#(Self.N) N\b"#), let T = PaperText.value(pull[1]), Paper.size(T) > 0, let slope = Self.angle(&all) else { return nil }
        all.drop(#"\b(?:to|above|with) the horizontal\b|\bto the ground\b|\b(?:rough|level|straight)\b|\b(?:along|across|over|on) (?:a |the )?horizontal (?:ground|floor|surface|road|field|table)\b|\b(?:is |being )?inclined\b|\bby (?:a|means of a)(?: light| inextensible)*\b|\b(?:rope|string|cable|chain|attached|horizontal|total|constant|motion|resistance|friction|frictional|force|makes?|making|an angle)\b"#)
        guard Self.isDone(all) else { return nil }
        let value = Paper.worked(T * slope.cosine)
        return told(goal == "friction" ? "friction" : "resistance", value, "N", [Step("Balance the forces along the ground", "Its speed doesn't change, so the part of the pull along the ground equals what holds it back.", [MathLine(.symbol("F"), .multiply([n(T), .symbol("cos " + slope.text)])), result("F", value)])])
    }
}
