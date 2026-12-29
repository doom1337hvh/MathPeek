import Foundation

extension Forces.Parts {
    /// How rough a slope is, from the acceleration of something sliding down it: the acceleration itself, or a distance, speeds or a time that give it.
    func roughnessFromMotion() -> Problem? {
        guard goal == "coefficient", question.has(#"\b(?:plane|slope|ramp|incline)\b"#), question.has(#"\brough\b"#), question.has(#"\binclined\b|\bangle\b|\d ?°"#), question.has(#"\b(?:slides?|slid|sliding|moves?|moving|accelerates|travels|released)\b"#),
              !question.has(#"\b(?:pulley|string|rope|cable|tow\w*|projected|thrown|fired|up|upwards?|pushed|pulled|dragged|held by|forces?|resist\w*|smooth|two|then|least|greatest|constant speed|steady speed|constant velocity|point of|about to|just|limiting|engine|breaks?|horizontal (?:plane|surface|ground|floor|section))\b"#) else { return nil }
        var all = PaperText.piece((PointWords.plainly(story.rest) ?? story.rest) + " ‖ " + ask.rest)
        guard let slope = Self.angle(&all) else { return nil }
        guard Self.masses(&all).count <= 1 else { return nil }
        all.drop(#"\b(?:of |has |with |have )*mass (?-i:[mM])(?: kg)?\b"#)
        var stage = StraightLine.Stage(), steps: [Step] = []
        // "Down the plane with acceleration 0.5 mpss": where it slides goes, and what's left is how it moves.
        all.drop(#"\b(?:down|on|along|to|of) (?:a |the )?(?:line of greatest slope(?: of)? ?)?(?:a |the )?(?:rough )?(?:fixed )?(?:plane|slope|ramp|incline)(?: surface)?\b|\bdown (?:a|the) line of greatest slope\b|\b(?:which |that )?(?:is )?inclined\b|\bto the horizontal\b|\bbetween (?:the \w+|(?-i:[A-Z])) and the ¦|\brough\b"#)
        if let m = all.take(#"\b(?:slides?|moves?|travels|sliding|moving|accelerates)(?: from rest)?(?: a distance)?(?: of)? \#(Self.N) m\b"#) { guard let d = PaperText.value(m[1]), stage.set("s", d) else { return nil } }
        guard StraightLine.read(&all, &stage) else { return nil }
        all.drop(#"\b(?:slides?|sliding|moves?|moving|accelerates|travels|released|from rest|is placed|placed|directly|freely|down)\b|\b(?:a |the )?(?:plane|slope|ramp|incline)\b|\bconstant acceleration\b|\bconstant\b"#)
        guard Self.isDone(all) else { return nil }
        if stage.a == nil {
            guard stage.known == 3, let found = stage.finding("a") else { return nil }
            stage.a = found.value
            steps = [stage.written("a")] + found.steps
        } else { guard stage.known == 1 || stage.known == 2 && stage.u != nil else { return nil } }
        guard let a = stage.a, Paper.size(a) > 0 else { return nil }
        // (It can't go faster than it would with no friction.)
        let value = Paper.worked((g * slope.sine - a) / (g * slope.cosine))
        guard Paper.size(value) > 0 else { return nil }
        let sine = Expr.symbol("sin " + slope.text), cosine = Expr.symbol("cos " + slope.text)
        steps.append(Step("Find the friction", "At right angles to the slope, R = mg cos θ. It's sliding, so F = μR, up the slope.", [MathLine(.symbol("F"), .multiply([.symbol("μ"), .symbol("m"), .symbol("g"), cosine]))]))
        steps.append(Step("Use F = ma down the slope", "m cancels. " + gravity, [MathLine(.add([.multiply([n(g), sine]), minus(.multiply([.symbol("μ"), n(g), cosine]))]), Engine.presentNumber(a, decimals: true).0)]))
        steps.append(Step("Make μ the subject", "Take a from g sin θ, then divide by g cos θ.", [MathLine(.symbol("μ"), .multiply([.add([.multiply([n(g), sine]), minus(Engine.presentNumber(a, decimals: true).0)]), .power(.multiply([n(g), cosine]), .minusOne)])), result("μ", value)]))
        return told("coefficient of friction", value, nil, steps)
    }
}

extension Forces {
    /// "Resistances of 800 N and R N": the one that isn't known, from the acceleration of a car and what it tows.
    static func towedResistance(_ question: PaperText, _ input: String) -> Problem? {
        guard question.has(#"\btow(?:s|ing|bar|-bar| bar)?\b|\bpull(?:s|ing)\b"#), question.has(#"\bresistances?\b"#), !question.has(#"\b(?:hill|slope|inclined|angle|decelerat\w*|brak\w*|breaks|thrust|friction|smooth|rough|three|total|towed by|pulled by)\b"#) else { return nil }
        let N = PaperText.number
        var text = question
        text.rest = text.rest.replacingOccurrences(of: PaperText.forms, with: " ", options: [.regularExpression, .caseInsensitive])
        guard let start = text.rest.range(of: #"(?:^|(?<=[.?!,;:¦] )|(?<=\band ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        var ask = PaperText.piece(String(text.rest[start.upperBound...])), story = PaperText.piece(String(text.rest[..<start.lowerBound]))
        guard ask.take(#"^[ ¦]*(?:the )?(?:value of )?(?-i:([A-Z]))[ .?]*$"#)?[1] == "R", !ask.isLeft(#"[A-Za-z0-9]"#) else { return nil }
        let kilograms = Parts.masses(&story)
        guard kilograms.count == 2 else { return nil }
        let towed = #"(?:trailer|caravan|truck|carriage|boat|sledge|van)"#, tower = #"(?:car|van|truck|lorry|tractor|locomotive|engine)"#, letter = #"(?-i:R)(?: N| newtons?)?"#
        // Which one's known: the first of "800 N and R N respectively", or each said with what it acts on.
        var known: Expr?, isTowed = true
        if let m = story.take(#"\bresistances?\b(?: (?:forces?|to|the|motion|of|on|acting|are|is|modelled|as|having|have|constant|magnitudes?|car|van|truck|lorry|tractor|trailer|caravan|carriage|and|respectively))* (?:\#(N) N and \#(letter)|\#(letter) and \#(N) N)(?: respectively)?(?![A-Za-z])"#) {
            isTowed = !m[1].isEmpty
            known = PaperText.value(isTowed ? m[1] : m[2])
        } else if let one = story.take(#"\b(?:the )?resistance (?:to (?:the )?motion )?(?:of|on|acting on) the (\w+) (?:is|of|has magnitude) \#(N) N\b"#), let two = story.take(#"\b(?:the )?resistance (?:to (?:the )?motion )?(?:of|on|acting on) the (\w+) (?:is|of|has magnitude) \#(letter)(?![A-Za-z])"#), one[1].lowercased() != two[1].lowercased() {
            known = PaperText.value(one[2])
            isTowed = two[1].range(of: "^" + towed + "$", options: [.regularExpression, .caseInsensitive]) != nil && one[1].range(of: "^" + tower + "$", options: [.regularExpression, .caseInsensitive]) != nil
        }
        guard let known, let drive = story.take(#"\b(?:the |a |its )?(?:engine (?:of the \w+ )?(?:exerts|produces|provides|gives) (?:a |an )?(?:constant )?(?:driving |forward |tractive )?force of|(?:constant )?(?:driving|tractive|forward) force (?:of (?:the|its) (?:car|engine|van|truck|tractor) )?(?:is|of|= ?)) \#(N) N\b"#), let D = PaperText.value(drive[1]),
              let speeding = story.take(#"\baccelerat(?:es|ing|ion)(?: (?:of|the|car|van|truck|tractor|and|caravan|trailer|system|two|vehicles))* (?:at |of |is )(?:a rate of )?\#(N) mpss\b"#), let a = PaperText.value(speeding[1]) else { return nil }
        story.drop(#"\b(?:given that|respectively|modelled as (?:a )?light (?:rod|string)|parallel to the (?:direction of motion of the \w+(?: and the \w+)?|road)|(?:is )?(?:connected|attached|joined)(?: to)?|tow(?:s|ing|ed)?|pull(?:s|ing)|light|rigid|inextensible|horizontal|straight|engine)\b|\b(?:a |the )?(?:tow[- ]?bar|tow[- ]?rope|rope|cable|bar|coupling)\b|\b\#(towed)\b"#)
        guard Parts.isDone(story), !story.isLeft(#"(?<![A-Za-z])(?-i:R)(?![A-Za-z])"#) else { return nil }
        let both = Paper.worked(kilograms[0] + kilograms[1]), value = Paper.worked(D - known - both * a)
        guard Paper.size(value) >= 0 else { return nil }
        func n(_ e: Expr) -> Expr { Paper.shown(e) }
        func less(_ e: Expr) -> Expr { .multiply([.minusOne, e]) }
        let terms = isTowed ? [n(D), less(n(known)), less(.symbol("R"))] : [n(D), less(.symbol("R")), less(n(known))]
        return Paper.told("R", value, unit: "N", decimals: true, [
            Step("Use F = ma for both together", "The tow-bar pulls one forward as hard as it pulls the other back, so it doesn't count. The resistances act against the motion.", [MathLine(.add(terms), .multiply([n(both), n(a)]))]),
            Step("Work out each side", "Then solve for R.", [MathLine(.add([n(Paper.worked(D - known)), less(.symbol("R"))]), n(Paper.worked(both * a))), MathLine(.symbol("R"), n(value))])], text: input)
    }
}
