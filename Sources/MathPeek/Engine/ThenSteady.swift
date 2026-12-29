import Foundation

/// "Starts from rest and accelerates at 3 m/s² for 4 s, then runs at constant speed. Find the time she takes to run 100 m": one stage told in full, then a steady speed for as long as it
/// takes. The whole time gives the whole distance, or the other way round.
enum ThenSteady {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 500, input.range(of: #"\b(?:constant|steady|same|this) (?:speed|velocity)\b"#, options: [.regularExpression, .caseInsensitive]) != nil, input.range(of: "accelerat", options: .caseInsensitive) != nil else { return nil }
        var question = PaperText(input)
        question.drop(PaperText.forms)
        guard !question.has(PaperText.argued), !question.has(#"\b(?:kg|force|decelerat\w*|brak\w*|slows?|retard\w*|to rest|stops?|two (?:cars|cyclists|runners|trains)|another|second (?:car|runner|cyclist|train)|overtak\w*|catch\w*|passes|graph|slope|average|remaining|last|kmph|vertical\w*|half|twice|total)\b"#),
              let start = question.rest.range(of: #"(?:^|(?<=[.?!,;:¦] )|(?<=\band ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let N = PaperText.number
        var story = PaperText.piece(String(question.rest[..<start.lowerBound])), ask = PaperText.piece(String(question.rest[start.lowerBound...]))
        guard let steady = story.rest.range(of: #"[.,;]? ?(?:\b(?:and|he|she|it|the \w+) )*(?:then|after (?:this|that)|afterwards)? ?(?:\b(?:and|he|she|it|the \w+) )*(?:then )?(?:runs|travels|moves|continues|cycles|drives|maintains|keeps|goes)(?: on| moving| to (?:move|travel|run))?(?: at| with| to)? ?(?:a |this |the same |that )*(?:constant |steady )?(?:speed|velocity) ?\.? ?$"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        story = PaperText.piece(String(story.rest[..<steady.lowerBound]) + ".")
        // The first stage: from rest or from a speed, everything about it known.
        var stage = StraightLine.Stage()
        guard StraightLine.read(&story, &stage) else { return nil }
        story.drop(#"\b(?:starts?|starting|from rest|accelerates?|uniformly|constant|acceleration|speeding up|reaches|until)\b"#)
        guard !story.hasNumbersLeft, !story.isLeft(#"\b(?:then|after|before|again|distance|time|speed)\b|=|°"#), stage.known == 3 else { return nil }
        var steps: [Step] = []
        for letter in ["v", "t", "s"] where stage[letter] == nil {
            guard let found = stage.finding(letter), Paper.size(found.value) > 0 else { return nil }
            stage[letter] = found.value
            steps += found.steps
        }
        guard let v = stage.v, let t1 = stage.t, let s1 = stage.s, let u = stage.u, Paper.size(u) >= 0, Paper.size(v) > Paper.size(u), Paper.size(t1) > 0, Paper.size(s1) > 0 else { return nil }
        func n(_ e: Expr) -> Expr { Paper.shown(e) }
        func seen(_ e: Expr) -> Expr { Engine.presentNumber(Paper.worked(e), decimals: true).0 }
        func isDone(_ left: PaperText) -> Bool {
            var left = left
            left.drop(PaperText.asking)
            left.drop(#"\b(?:the|it|its|he|she|they|him|her|a|to|of|in|for|from|that|this|car|train|runner|sprinter|athlete|cyclist|particle|lorry|bus|van|motorcycle|motorcyclist|object|far|does|will|do|takes?|taken|first|travels?|travelled|runs?|run|moves?|covers?|covered|travel|move|cover|started|starts?|starting|point|after|race|length|long|how|time|distance)\b"#)
            return !left.isLeft(#"[a-z0-9=]"#)
        }
        // How long for a distance.
        if let m = ask.take(#"\b(?:time|how long)\b[^.?]*?\b(?:run|travel|cover|complete|go|move|cycle|drive)(?: a| the)?(?: distance of| first)? ?\#(N) m\b(?: race)?"#), let D = PaperText.value(m[1]) {
            guard isDone(ask), Paper.size(D) > Paper.size(s1) else { return nil }
            let rest = Paper.worked(D - s1), more = Paper.worked(rest / v), whole = Paper.worked(t1 + more)
            steps.append(Step("How long the rest takes", "There are \(Paper.text(seen(rest))) m left, at \(Paper.text(seen(v))) m/s.", [MathLine(.add([n(D), .multiply([.minusOne, seen(s1)])]), seen(rest)), MathLine(.multiply([seen(rest), .power(seen(v), .minusOne)]), seen(more), relation: more.number?.rational.map(PaperText.stops) == true ? "=" : "≈")]))
            steps.append(Step("Add the two times", "", [MathLine(.add([seen(t1), seen(more)]), seen(whole), relation: whole.number?.rational.map(PaperText.stops) == true ? "=" : "≈")]))
            return Paper.told("time", whole, unit: "seconds", decimals: true, steps, text: input)
        }
        // How far in a time.
        if let m = ask.take(#"\b(?:distance|how far)\b(?=[^.?]*?\b(?:in|after|start(?:s|ed|ing)?|first)\b)[^.?\d]*?(?<![\d.])\#(N) s\b"#), let T = PaperText.value(m[1]) {
            // ("Its distance from the car park": somewhere else.)
            guard isDone(ask), !m[0].contains(" from ") || m[0].range(of: #"from (?:its |the )?(?:start(?:ing point)?\b|where it started)"#, options: [.regularExpression, .caseInsensitive]) != nil, Paper.size(T) > Paper.size(t1) else { return nil }
            let rest = Paper.worked(T - t1), more = Paper.worked(v * rest), whole = Paper.worked(s1 + more)
            steps.append(Step("How far in the rest of the time", "There are \(Paper.text(seen(rest))) s left, at \(Paper.text(seen(v))) m/s.", [MathLine(.multiply([seen(v), seen(rest)]), seen(more))]))
            steps.append(Step("Add the two distances", "", [MathLine(.add([seen(s1), seen(more)]), seen(whole))]))
            return Paper.told("distance", whole, unit: "m", decimals: true, steps, text: input)
        }
        return nil
    }
}

/// "Find its height when its speed is 10 m/s": thrown straight up or dropped, its height for a speed, as v² = u² − 2gh doesn't need the time.
enum HeightAtSpeed {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 400, input.range(of: #"\bheight\b"#, options: [.regularExpression, .caseInsensitive]) != nil, input.range(of: #"\bvertically\b|\bstraight up\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        var question = PaperText(input)
        question.drop(PaperText.forms)
        guard !question.has(PaperText.argued), !question.has(#"\b(?:kg|force|resistance (?:of|is)|bounc\w*|rebound\w*|two|another|second (?:ball|stone)|slope|string|angle|horizontal(?:ly)? (?:with|at|speed)|half|twice|greatest|maximum|below|downwards from|dropped)\b|°"#) else { return nil }
        var g = Expr.number(.exact(Rational.make(49, 5)!)), isUsual = true
        if let m = question.take(#"[(\[]?(?:,? ?\b(?:take|taking|use|using|assume|where|with|let) )?(?:the )?(?:acceleration due to gravity|gravity|(?-i:\bg))(?:,? ?(?-i:g),?)? ?(?:=|to be|as|is|of) ?(\d+(?:\.\d+)?) ?(?:mpss)?(?! ?s\b)[)\]]?"#) {
            guard let said = PaperText.value(m[1]), (1...30).contains(Paper.size(said)) else { return nil }
            g = said; isUsual = false
        }
        let N = PaperText.number
        guard let up = question.take(#"\b(?:is |was )?(?:thrown|projected|fired|launched|hit|kicked|tossed|shot) (?:vertically upwards?|straight up(?:wards)?|upwards vertically)\b"#), !up.isEmpty,
              let ask = question.take(#"\b(?:find|calculate|work out|determine|what is) (?:the |its )?height(?: of the \w+)?(?: above (?:the )?(ground|sea|water|point of projection|starting point|its starting point))? (?:when|at which|where) (?:its |the )?(?:speed|velocity)(?: of the \w+)? (?:is|has (?:fallen|dropped|decreased) to|becomes) \#(N) mps\b"#), let w = PaperText.value(ask[2]),
              let first = question.take(#"\b(?:with|at) (?:an? )?(?:initial )?(?:speed |velocity )?(?:of )?\#(N) mps\b"#), let u = PaperText.value(first[1]), Paper.size(u) > Paper.size(w), Paper.size(w) >= 0 else { return nil }
        var from: Expr?
        if let m = question.take(#"\b(?:from )?(?:a point |the top of a (?:cliff|tower|building) |a (?:cliff|tower|building|bridge) |a height of |a window )(?:which is |that is )?\#(N) m(?: high| tall)?(?: above(?: the)?(?: horizontal| level)? (?:ground|sea|water))?\b"#) { from = PaperText.value(m[1]) }
        question.drop(#"\bfrom (?:the )?(?:horizontal |level )?ground(?: level)?\b|\b(?:a|an|the) (?:small )?(?:ball|stone|particle|object|coin|rock)(?: (?-i:[A-Z]))?\b"#)
        guard !question.hasNumbersLeft, !question.isLeft(#"[a-z=]{2,}"#) else { return nil }
        // (From a cliff, above what has to be said.)
        let above = ask[1].lowercased(), isAboveGround = ["ground", "sea", "water"].contains(above)
        guard from == nil || !above.isEmpty else { return nil }
        let rise = Paper.worked((u * u - w * w) / (.two * g))
        func n(_ e: Expr) -> Expr { Paper.shown(e) }
        func seen(_ e: Expr) -> Expr { Engine.presentNumber(Paper.worked(e), decimals: true).0 }
        var steps = [Step("Use v² = u² + 2as", "Up is positive, so a = −\(Paper.text(g)). " + (isUsual ? "Using g = 9.8 m/s². " : "") + "It's the same going up or coming down.", [
            MathLine(.power(n(w), .two), .add([.power(n(u), .two), .multiply([.minusOne, .two, n(g), .symbol("h")])])), MathLine(.symbol("h"), seen(rise), relation: rise.number?.rational.map(PaperText.stops) == true ? "=" : "≈")])]
        var value = rise
        if let from, isAboveGround { value = Paper.worked(rise + from); steps.append(Step("Add the height it started from", "", [MathLine(.add([seen(rise), n(from)]), seen(value))])) }
        return Paper.told("height", value, unit: "m", decimals: true, steps, text: input)
    }
}
