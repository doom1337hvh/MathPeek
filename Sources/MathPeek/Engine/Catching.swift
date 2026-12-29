import Foundation

/// Two things moving along one line: a car at a steady speed and one that sets off after it from rest, two balls that meet. And the speed half-way between
/// two points. Each of the two has to be told whole (where, when and how it starts), or nothing's shown.
enum Catching {
    private static let N = PaperText.number

    static func problem(_ input: String) -> Problem? {
        guard input.count <= 700 else { return nil }
        let question = PaperText(input)
        guard !question.has(PaperText.argued) else { return nil }
        return catching(question, input) ?? midway(question, input) ?? meeting(question, input)
    }

    private static func n(_ value: Expr) -> Expr { Paper.shown(value) }
    private static func seen(_ value: Expr) -> Expr { Engine.presentNumber(Paper.worked(value), decimals: true).0 }

    /// The story, and what's asked for.
    private static func parts(_ question: PaperText) -> (story: PaperText, ask: PaperText)? {
        guard let start = question.rest.range(of: #"(?:^|(?<=[.?!¦] ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let ask = String(question.rest[start.lowerBound...])
        // (One question only.)
        guard ask.matches(PaperText.asking).count == 1 || ask.range(of: #"[.?!] *\S"#, options: .regularExpression) == nil else { return nil }
        return (PaperText.piece(String(question.rest[..<start.lowerBound])), PaperText.piece(ask))
    }

    // MARK: Catching up

    private static func catching(_ question: PaperText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:catch\w*|overtak\w*|draws? level|level with|passes)\b"#), question.has(#"\b(?:catch\w*|caught|overtak\w*|draws? level|level with)\b"#), question.has(#"\bmpss\b"#), !question.has(#"\b(?:ahead|behind|in front|maximum|top speed|until|decelerat\w*|brak\w*|vertical\w*|kmph|three|both accelerat\w*|then travels|opposite)\b"#), var (story, ask) = parts(question) else { return nil }
        // Which of the two is steady, and which speeds up from rest: one speed and one acceleration are said, no more.
        guard let steady = story.take(#"\b(?:constant |steady |uniform )*(?:speed |velocity )?(?:of )?\#(N) mps\b"#), let V = PaperText.value(steady[1]), Paper.size(V) > 0,
              let faster = story.take(#"\b(?:with |at )?(?:a |an )?(?:constant |uniform |steady )*(?:acceleration |rate )?(?:of )?\#(N) mpss\b"#), let a = PaperText.value(faster[1]), Paper.size(a) > 0 else { return nil }
        guard story.take(#"\b(?:is |was )?(?:initially )?(?:at rest|stationary|from rest|parked)\b|\bfrom a standing start\b"#) != nil else { return nil }
        story.drop(#"\b(?:at rest|stationary|from rest|parked)\b"#)
        // It sets off at once, or a while after.
        var late: Expr?
        if let m = story.take(#"\b(?:after (?:a (?:delay|time) of )?|after waiting )?\#(N) s(?: later| after(?: (?:the \w+ passes|this|that))?)?\b"#) { guard m[0].lowercased().contains("later") || m[0].lowercased().contains("after") else { return nil }; late = PaperText.value(m[1]) }
        // (They have to be together to begin with.)
        guard question.has(#"\b(?:passes|pass(?:es|ing|ed)? (?:it|a|the)|same (?:point|place|instant|moment|time|position)|side by side|level)\b"#) else { return nil }
        story.drop(#"\b(?:constant|steady|uniform|speed|velocity|accelerat\w*|acceleration|immediately|instantly|at (?:the|that) (?:same )?(?:instant|moment|time)|the same (?:point|place|instant|moment|time|position)|straight|horizontal|level|road|in pursuit|chase\w*|pass\w*|sets? off|starts?|travels?|travelling|moves?|moving|along|just|as|traffic lights?|lights?|two|cars?|same direction)\b"#)
        guard !story.hasNumbersLeft, !story.isLeft(#"\b(?:mass|force|decelerat\w*|then|until|half|twice|third|away|apart|further|distance|before|after|later|each|other)\b|[=<>]"#) else { return nil }

        let first = ask.text.range(of: #"\b(?:distance|how far)\b"#, options: [.regularExpression, .caseInsensitive]) != nil ? "distance" : (ask.text.range(of: #"\b(?:speed|velocity|how fast)\b"#, options: [.regularExpression, .caseInsensitive]) != nil ? "speed" : (ask.text.range(of: #"\b(?:time|how long|when|how many s)\b"#, options: [.regularExpression, .caseInsensitive]) != nil ? "time" : ""))
        guard !first.isEmpty, !ask.hasNumbersLeft, !ask.isLeft(#"\b(?:greatest|maximum|largest|between|apart|half|twice|same speed|equal)\b"#), ask.text.matches(#"\b(?:distance|how far|speed|velocity|time|how long)\b"#).count == 1 || first == "time" && ask.text.matches(#"\b(?:distance|how far|speed|velocity)\b"#).isEmpty else { return nil }
        // Whose speed: the steady one's hasn't changed, so it's the other's that's meant only where it's said to be the one that catches up.
        if first == "speed", !ask.has(#"\bcatch\w*|\bovertak\w*|\blevel\b"#) { return nil }

        let wait = late ?? .zero, t = Expr.symbol("t")
        // ½at² = V(t + wait)
        let root = Paper.worked((V * V + .two * a * V * wait).squareRoot()), T = Paper.worked((V + root) / a), far = Paper.worked(.half * a * T * T)
        guard Paper.size(T).isFinite else { return nil }
        let itsWay: Expr = late == nil ? .multiply([n(V), t]) : .multiply([n(V), .add([t, n(wait)])])
        var steps = [Step("How far each has gone after t seconds", "One goes at a steady speed: s = ut. The other starts from rest: s = ½at²." + (late == nil ? "" : " The first has had \(Paper.text(wait)) seconds more."), [MathLine(.symbol("s"), itsWay), MathLine(.symbol("s"), .multiply([.half, n(a), .power(t, .two)]))]),
                     Step("It catches up when they've gone equally far", late == nil ? "t = 0 is where they start, so divide by t." : "Solve the quadratic. The time has to be positive.", [MathLine(.multiply([.half, n(a), .power(t, .two)]), itsWay), MathLine(t, seen(T), relation: T.number?.rational == nil ? "≈" : "=")])]
        switch first {
        case "time":
            // (After it set off, or after they passed: with a wait the two differ, so it has to be said.)
            if late != nil { guard ask.has(#"\bafter (?:setting off|it (?:sets off|starts|set off|started)|starting)\b|\bfrom when it (?:sets off|starts)\b|\btake\b[^.]*\bto (?:catch|overtake)"#) else { return nil } }
            return Paper.told("time", T, unit: "seconds", decimals: true, steps, text: input)
        case "distance":
            steps.append(Step("Put t back in", "Use s = ½at² for the one that starts from rest.", [MathLine(.symbol("s"), .multiply([.half, n(a), .power(seen(T), .two)]), seen(far))]))
            return Paper.told("distance", far, unit: "m", decimals: true, steps, text: input)
        default:
            let v = Paper.worked(a * T)
            steps.append(Step("Use v = u + at", "It started from rest.", [MathLine(.symbol("v"), .multiply([n(a), seen(T)]), seen(v))]))
            return Paper.told("speed", v, unit: "m/s", decimals: true, steps, text: input)
        }
    }

    // MARK: Half-way

    /// The speed at the midpoint of AB, from the speeds at A and at B: v² goes up evenly with the distance.
    private static func midway(_ question: PaperText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:mid-?point|half-?way)\b"#), question.has(#"\b(?:constant|uniform)(?:ly)? (?:acceleration|accelerat\w*|deceleration)\b|\baccelerat\w* uniformly\b|\buniformly accelerat\w*\b"#), !question.has(#"\b(?:mpss|halfway (?:through|in) (?:the )?(?:time|journey time))\b"#), var (story, ask) = parts(question) else { return nil }
        guard let m = story.take(#"\b(?:pass(?:es|ed|ing)?|leaves|through|at) (?:through )?(?:the )?(?:points? )?(?-i:([A-Z])),? (?:with|at)(?: a)? (?:speed|velocity)?(?: of)? ?\#(N) mps(?: and| ?,)(?: then)?(?: it)?(?: \w+)?(?: through| at)?(?: the)?(?: point)? (?-i:([A-Z])),? (?:with|at)(?: a)? (?:speed|velocity)?(?: of)? ?\#(N) mps\b"#)
                ?? story.take(#"\b(?:its |the )?(?:speed|velocity) at (?:the )?(?:point )?(?-i:([A-Z])) (?:is|was) \#(N) mps,? and(?: (?:its |the )?(?:speed|velocity))? at (?:the )?(?:point )?(?-i:([A-Z]))(?: (?:is|was|it is))? \#(N) mps\b"#), let u = PaperText.value(m[2]), let w = PaperText.value(m[4]), m[1] != m[3] else { return nil }
        guard ask.take(#"\b(?:the |its )?(?:speed|velocity)(?: of (?:the \w+|(?-i:[A-Z])))?(?: when it is| as it passes(?: through)?| when it (?:passes(?: through)?|is|reaches))?(?: at)? (?:the )?(?:mid-?point(?: (?:of|between) (?:(?-i:[A-Z]{2})|(?-i:[A-Z]) and (?-i:[A-Z])))?|half-?way (?:between|from) (?-i:[A-Z]) (?:and|to) (?-i:[A-Z]))\b"#) != nil else { return nil }
        // (How long AB is, or how long it takes, makes no difference.)
        story.drop(#"\bfrom (?-i:[A-Z]) to (?-i:[A-Z]) in \#(N) s\b"#)
        story.drop(#"\b(?-i:[A-Z]{2}) (?:is|=) ?\#(N) m\b|\bthe distance (?-i:[A-Z]{2}) (?:is|=) ?\#(N) m\b|(?-i:\b[A-Z]) and (?-i:[A-Z]) are \#(N) m apart\b"#)
        ask.drop(PaperText.asking); ask.drop(#"\b(?:the|of|at|a|an|is|it|when|particle|car)\b"#)
        guard !story.hasNumbersLeft, !ask.isLeft(#"[a-z0-9]"#), !story.isLeft(#"\b(?:mass|force|then|rest|twice)\b|[=<>]"#) else { return nil }
        let squared = Paper.worked((u * u + w * w) * .half), v = squared.squareRoot()
        return Paper.told("speed at the midpoint", v, unit: "m/s", decimals: false, [
            Step("Use v² = u² + 2as over all of AB", "Leave 2as as one lump: that's all that's needed.", [MathLine(.power(n(w), .two), .add([.power(n(u), .two), .multiply([.two, .symbol("a"), .symbol("s")])])), MathLine(.multiply([.two, .symbol("a"), .symbol("s")]), n(Paper.worked(w * w - u * u)))]),
            Step("Use half of 2as for half the distance", "a is the same all the way, so half of s makes half of 2as.", [MathLine(.power(.symbol("v"), .two), .add([.power(n(u), .two), .multiply([.half, n(Paper.worked(w * w - u * u))])]), n(squared))])], text: input)
    }

    // MARK: Meeting in the air

    /// One dropped from a height as another's thrown straight up from below it: gravity's the same for both, so the gap closes at the thrown one's speed.
    private static func meeting(_ question: PaperText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:collide|meet|hit each other|same height)\b"#), question.has(#"\b(?:dropped|released from rest|falls from rest)\b"#), question.has(#"\bvertically upwards?\b"#), question.has(#"\b(?:same (?:instant|moment|time)|simultaneously)\b"#), var (story, ask) = parts(question) else { return nil }
        guard let h = story.take(#"\b(?:height|tower|cliff|point|building|window)(?: of)?(?: is| which is| that is)?(?: at)?(?: a height of)? ?\#(N) m(?: (?:high|tall|above (?:the )?(?:ground|it)|vertically above \w+))?\b|\b\#(N) m (?:high|above the ground)\b"#), let H = PaperText.value(h[1].isEmpty ? h[2] : h[1]),
              let m = story.take(#"\b(?:with|at)(?: an?)?(?: initial)?(?: (?:speed|velocity))?(?: of)? ?\#(N) mps\b"#), let U = PaperText.value(m[1]), Paper.size(U) > 0,
              story.has(#"\bfrom (?:the )?(?:ground(?: level)?|foot|bottom|base)\b|\bvertically below\b"#), !story.hasNumbersLeft, !story.isLeft(#"\b(?:later|after|before|mass|horizontal\w*|downwards?|bounc\w*|resist\w*)\b"#) else { return nil }
        ask.drop(#"\((?:take|use)[^)]*\)|\b(?:take|use|using) g ?= ?\#(N)(?: mpss)?\b"#)
        guard ask.take(#"\b(?:the )?time (?:(?:taken )?(?:until|before|for|at which|when|that)|it takes)\b|\bwhen\b|\bhow long\b|\bafter how (?:long|many s)\b"#) != nil, !ask.hasNumbersLeft, !ask.isLeft(#"\b(?:height|speed|distance|velocity|far|high)\b"#) else { return nil }
        let t = Paper.worked(H / U)
        // (It has to be before the falling one lands.)
        guard Paper.size(t) * Paper.size(t) * 4.9 < Paper.size(H) + 1e-9 else { return nil }
        return Paper.told("time", t, unit: "seconds", decimals: true, [
            Step("How far each has gone after t seconds", "Down for the one that's dropped, up for the one that's thrown.", [MathLine(.symbol("s₁"), .multiply([.half, .symbol("g"), .power(.symbol("t"), .two)])), MathLine(.symbol("s₂"), .add([.multiply([n(U), .symbol("t")]), .multiply([.minusOne, .half, .symbol("g"), .power(.symbol("t"), .two)])]))]),
            Step("They meet when these add up to \(Paper.text(H)) m", "The ½gt² parts cancel.", [MathLine(.multiply([n(U), .symbol("t")]), n(H)), MathLine(.symbol("t"), seen(t), relation: t.number?.rational == nil ? "≈" : "=")])], text: input)
    }
}
