import Foundation

/// Something slowed to a stop on level ground by one force: a braking force that's told, or friction. How far it goes, or how long it takes.
extension Forces.Parts {
    func stopping() -> Problem? {
        guard goal == "distance" || goal == "time", question.has(#"\bslow(?:s|ed|ing)?(?: (?:it|the \w+))?(?: down)? to \d|\bto rest\b|\bstops?\b|\bstopping\b|\bto a (?:stop|halt)\b"#),
              // (Another force, a slope, or a driver who takes time to react isn't this.)
              !question.has(#"\b(?:slope|inclined|incline|plane inclined|ramp|hill|pulley|tow\w*|trailer|caravan|engine|driving force|thrust|then|reacts?|reaction time|thinking|braking distance|stopping distance|hits?|strikes?|wall|collid\w*|rebounds?|until|half|twice|two|both|another|vertical\w*|falls?|falling|dropped|sinks?|bullet|penetrat\w*|average|work|energy|power|string|rope|pushed|pulled|after \d|from rest|bearing)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest), lead: [Step] = []
        let N = Self.N
        if question.has(#"\d ?kmph\b"#) { guard let step = StraightLine.inMetres(&all) else { return nil }; lead = [step] }
        let μ = Self.coefficient(&all), kilograms = Self.masses(&all)
        guard kilograms.count <= 1, let start = all.take(#"\b(?:(?:is |was |are )?(?:initially )?(?:travell?ing|moving|sliding|slides|projected|driven|pushed off|set (?:off|moving))|has|with)?(?: (?:along|across|over|on)(?: a| the)?(?: (?:rough|straight|horizontal|level|smooth))*,? ?(?:road|track|surface|line|table|plane|floor|ground|ice|ice rink|rink))?(?: (?:at|with))?(?: (?:a|an))?(?: (?:constant|steady|initial))?(?: (?:speed|velocity))?(?: of)? ?\#(N) mps\b"#),
              let u = PaperText.value(start[1]), Paper.size(u) > 0 else { return nil }
        // Slowed to another speed, or to a stop.
        var v = Expr.zero
        if let m = all.take(#"\b(?:and )?(?:it |is |the \w+ )*(?:slow(?:s|ed|ing)?|reduc(?:es|ed|ing))(?: (?:its |the )?speed)?(?: (?:it|the \w+))?(?: down)? to(?: a speed of)? \#(N) mps\b"#) {
            guard let said = PaperText.value(m[1]), Paper.size(said) < Paper.size(u), !question.has(#"\bto rest\b|\bstops?\b"#) else { return nil }
            v = said
        }
        let isStop = v == .zero, why = (isStop ? "It stops, so v = 0. " : "") + "The acceleration is negative, as it's slowing down."
        // The force that slows it.
        var F: Expr?
        if μ == nil {
            guard let m = all.take(#"\b(?:a |an |the |its )?(?:total |constant |uniform |steady |horizontal |single )*(?:braking|resistive|resisting|retarding|frictional|resistance|friction|stopping|resistances?|force|frictional resistance)(?: forces?)?(?: (?:to|opposing) (?:its |the )?motion)?(?: (?:of|is|=|magnitude|totalling))* ?\#(N) N\b"#), let said = PaperText.value(m[1]), Paper.size(said) > 0, kilograms.count == 1 else { return nil }
            // (Just "a force" could push it on: it has to be said to stop it.)
            guard m[0].range(of: #"brak|resist|retard|frict|stopping"#, options: [.regularExpression, .caseInsensitive]) != nil || question.has(#"\b(?:brought|brings?|bringing) (?:it |the \w+ )?to rest by (?:a|the)\b"#) else { return nil }
            F = said
        } else { guard question.has(#"\brough\b|\bfriction\b"#), !question.has(#"\d ?N\b|\bresist\w*|\bbrak\w*"#) else { return nil } }
        all.drop(#"\b(?:(?:(?:when|until|before|as|for|and|to|in|for|which|that|it|the \w+|(?-i:[A-Z])|is|are|was|finally|uniformly|slowly) )*(?:brought|brings?|bringing|comes?|coming|came|slows?|slowed)(?: (?:it|the \w+|(?-i:[A-Z])))?(?: down)? to (?:rest|a (?:stop|halt)|a standstill))\b|\b(?:(?:before|until|for|to|when|as|and|in|it|the \w+|(?-i:[A-Z])) )*(?:stops?|stopping)\b"#)
        all.drop(#"\b(?:(?:the |its )?brakes (?:(?:are|were) applied|produce|exert|provide|give|cause)|(?:the driver |it )?applies (?:the|its) brakes|the driver brakes|(?:provides?|providing|produces?|producing|exerts?|exerting|causes?|causing|gives?|giving|experiences?|experiencing|acts? on (?:it|the \w+)))\b|\b(?:along|across|over|on)(?: a| the)? (?:(?:rough|straight|horizontal|level|smooth),? )*(?:road|track|surface|line|table|plane|floor|ground|ice|ice rink|rink)\b|\bconstant\b|\bhorizontal(?:ly)?\b|\bpoint (?-i:[A-Z])\b|\btakes?\b|\bbetween (?:it|the \w+) and the \w+\b|\brough\b|\bby (?:it|the (?:car|van|lorry|train|puck|block|box|particle|sledge|stone|bus|truck|cyclist|motorcycle))\b(?= (?:in|before|as|while)\b| ?¦| ?[.,‖]|$)|\bby (?:a |the )?friction\b(?= ?(?:¦|[.,‖]|$))"#)
        guard Self.isDone(all), !all.isLeft(#"\bforce\b|\bfriction\b"#) else { return nil }

        func seen(_ e: Expr) -> Expr { Engine.presentNumber(Paper.worked(e), decimals: true).0 }
        let a: Expr
        if let F, let m = kilograms.first {
            a = Paper.worked(F / m)
            lead.append(Step("How fast does it slow down?", "The only force along the ground is the one stopping it, so use F = ma.", [MathLine(n(F), .multiply([n(m), .symbol("a")])), result("a", a)]))
        } else if let μ, Paper.size(μ) > 0 {
            a = Paper.worked(μ * g)
            // (The mass, told or not, is on both sides.)
            lead.append(Step("How fast does it slow down?", "Friction is μR, and on level ground R = mg. The mass is on both sides, so it cancels. " + gravity, [MathLine(.multiply([n(μ), .symbol("m"), .symbol("g")]), .multiply([.symbol("m"), .symbol("a")])), MathLine(.symbol("a"), .multiply([n(μ), n(g)])), result("a", a)]))
        } else { return nil }
        if goal == "distance" {
            let s = Paper.worked((u * u - v * v) / (.two * a))
            return told("distance", s, "m", lead + [Step("Use v² = u² + 2as", why, [MathLine(isStop ? .zero : .power(n(v), .two), .add([.power(n(u), .two), .multiply([.minusOne, .two, seen(a), .symbol("s")])])), result("s", s)])])
        }
        let t = Paper.worked((u - v) / a)
        return told("time", t, "seconds", lead + [Step("Use v = u + at", why, [MathLine(n(v), .add([n(u), .multiply([.minusOne, seen(a), .symbol("t")])])), result("t", t)])])
    }
}
