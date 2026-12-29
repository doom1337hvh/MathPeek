import Foundation

/// Where forces give an acceleration and the question goes one step on: how fast it's going after 2 s, how far it moves in the first 3 s, how long it
/// takes to go 5 m. The acceleration's found by the rule for it, which has to account for everything said, and then it's constant acceleration.
extension Forces.Parts {
    func afterwards() -> Problem? {
        guard ["speed", "time", "distance"].contains(goal), question.has(#"\bkg\b"#),
              // (Anything that changes the forces on the way, or a place that has to be got to, isn't this.)
              !question.has(#"\b(?:breaks?|cut|slack|removed|switched off|stops?|stopped|to rest|hits?|strikes?|then|rebounds?|bounc\w*|until|collid\w*|instantaneous\w*|relative|average|further|projected|thrown|bottom|top|foot)\b"#) else { return nil }
        var other = self
        // How it starts.
        var u = Expr.zero, isFromRest = false
        if question.has(#"\b(?:from rest|at rest|stationary|starts? to move|released|begins? to move)\b"#) { isFromRest = true }
        else if let m = other.story.take(#"\b(?:is )?(?:initially |already )?(?:travell?ing|moving)(?: along (?:a )?(?:straight |horizontal |level |smooth )*(?:road|track|surface|line|table))?(?: (?:at|with))(?: an?)?(?: (?:speed|velocity) of)? ?\#(Self.N) mps\b"#) ?? other.story.take(#"\b(?:has |with )(?:an )?initial (?:speed|velocity) (?:of )?\#(Self.N) mps\b"#), let said = PaperText.value(m[1]), Paper.size(said) >= 0 { u = said }
        else { return nil }
        guard !(isFromRest && question.has(#"\d ?mps\b"#)) else { return nil }

        // How long, or how far.
        var ask = other.ask, t: Expr?, s: Expr?
        if let m = ask.take(#"\b(?:after|in|during|at|when t ?=|at t ?=|for)(?: the)?(?: first)? ?\#(Self.N) s\b(?: later| after (?:(?:it|they|the \w+|being|is|are) )*(?:released|release|starting|the start)| of (?:its|the|their) motion)?"#) ?? ask.take(#"\b\#(Self.N) s (?:later|after (?:(?:it|they|the \w+|being|is|are|its) )*(?:released?|starting|the start|starts? moving|motion begins))\b"#) { t = PaperText.value(m[1]) }
        if t == nil, let m = ask.take(#"\b(?:(?:when|after|for|to|taken|it takes|as) )*(?:(?:it|they|the \w+|(?-i:[A-Z])|each(?: particle| mass)?) )?(?:has |have |to )?(?:each |both )?(?:moved?|travell?(?:ed)?|gone|go|descend(?:ed)?|risen|rise|fallen|fall|slid|slide|cover(?:ed)?)(?: through| down| up)?(?: a)?(?: distance)?(?: of)? ?\#(Self.N) m\b"#) { s = PaperText.value(m[1]) }
        guard (t == nil) != (s == nil), goal != "time" || s != nil, goal != "distance" || t != nil, Paper.size(t ?? s ?? .zero) > 0 else { return nil }
        ask.drop(#"\b(?:of|by|for|that)? ?(?:the (?:system|particles|masses|blocks?|box|car|van|lorry|truck|particle|mass|train|crate|sledge|heavier \w+|lighter \w+|two \w+|\#(Self.N) kg \w+)|each(?: particle| mass| block)?|either \w+|both \w+|(?-i:[A-Z])|it|its|they)\b|\b(?:is|are|moving|travelling|taken|moved|travelled|has|have|assuming|does|not|do|reach|the pulley|will|be)\b"#)
        guard Self.isDone(ask), !ask.isLeft(#"\b[a-z]{3,}\b"#) else { return nil }
        other.goal = "acceleration"
        other.ask = PaperText.piece("")
        var found: Problem?
        // ("Tows a trailer from rest": how it starts is done with.)
        var towed = other
        towed.story.drop(#"\b(?:starts? |moves? |moving |starting )?from rest\b"#)
        for kind in [towed.towing, other.overTheEdge, other.pulley, other.onAPlane, other.heldOnAPlane, other.friction, other.pushedDown, other.pulledOnSmooth, other.newton] {
            if let problem = kind() { found = problem; break }
        }
        guard let found, case .worded(let name, let answers) = found.kind, name == "acceleration", answers.count == 1, let a = answers.first?.parts.last, Paper.size(a) > 0 else { return nil }
        func seen(_ e: Expr) -> Expr { Engine.presentNumber(Paper.worked(e), decimals: true).0 }
        let start = isFromRest ? "It starts from rest." : "It starts at \(Paper.text(u)) m/s.", hasStart = Paper.size(u) > 0
        switch goal {
        case "speed":
            if let t {
                let v = Paper.worked(u + a * t), rise = Expr.multiply([seen(a), n(t)])
                return told("speed", v, "m/s", found.lead + [Step("Use v = u + at", start, [MathLine(.symbol("v"), hasStart ? .add([n(u), rise]) : rise), result("v", v)])])
            }
            guard let s else { return nil }
            let v = Paper.worked((u * u + .two * a * s).squareRoot()), rise = Expr.multiply([.two, seen(a), n(s)])
            return told("speed", v, "m/s", found.lead + [Step("Use v² = u² + 2as", start, [MathLine(.power(.symbol("v"), .two), hasStart ? .add([.power(n(u), .two), rise]) : rise), result("v", v)])])
        case "distance":
            guard let t else { return nil }
            let s = Paper.worked(u * t + .half * a * t * t), rise = Expr.multiply([.half, seen(a), .power(n(t), .two)])
            return told("distance", s, "m", found.lead + [Step("Use s = ut + ½at²", start, [MathLine(.symbol("s"), hasStart ? .add([.multiply([n(u), n(t)]), rise]) : rise), result("s", s)])])
        default:
            guard let s else { return nil }
            let t = Paper.worked(((u * u + .two * a * s).squareRoot() - u) / a), rise = Expr.multiply([.half, seen(a), .power(.symbol("t"), .two)])
            return told("time", t, "seconds", found.lead + [Step("Use s = ut + ½at²", start, [MathLine(n(s), hasStart ? .add([.multiply([n(u), .symbol("t")]), rise]) : rise), result("t", t)])])
        }
    }
}
