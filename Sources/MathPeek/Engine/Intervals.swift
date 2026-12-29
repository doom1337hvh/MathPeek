import Foundation

/// Constant acceleration over two stretches of time told one after the other: "10 m in the first 2 s and 22 m in the next 2 s", "24 m in the first
/// 4 s from rest. How far in the next 4 s?", "from 30 m/s to 10 m/s over 400 m. How much further before it stops?", and a fall in its third second.
enum Intervals {
    private static let N = PaperText.number

    static func problem(_ input: String) -> Problem? {
        guard input.count <= 500 else { return nil }
        let question = PaperText(input)
        guard question.has(#"\b(?:next|further|farther|second|seconds|s)\b"#), !question.has(PaperText.argued), !question.has(#"\b(?:kg|mass|forces?|resist\w*|kmph|then travels|constant speed|steady speed|after that)\b"#) else { return nil }
        return twoStretches(question, input) ?? stopping(question, input) ?? fallingSecond(question, input)
    }

    private static func n(_ value: Expr) -> Expr { Paper.shown(value) }
    private static func parts(_ question: PaperText) -> (story: PaperText, ask: PaperText)? {
        guard let start = question.rest.range(of: #"(?:^|(?<=[.?!¦] ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let ask = String(question.rest[start.lowerBound...])
        guard ask.range(of: #"[.?!] *[A-Za-z]"#, options: .regularExpression) == nil, ask.range(of: #"\band (?:hence )?"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        return (PaperText.piece(String(question.rest[..<start.lowerBound])), PaperText.piece(ask))
    }
    private static let plain = #"\b(?:the|a|an|it|its|is|in|on|at|of|for|and|with|along|moves?|moving|travels?|travelling|starts?|starting|from|to|car|train|particle|cyclist|bus|van|lorry|motorbike|motorcycle|runner|sprinter|sledge|(?-i:[A-Z])|straight|line|road|track|horizontal|level|constant|uniform|uniformly|constantly|acceleration|accelerates|accelerating|does|do|find|calculate|work out|determine|what|this|that|he|she|same|continues|if|given)\b"#

    private static func twoStretches(_ question: PaperText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:constant|uniform) acceleration\b|\baccelerat\w* (?:uniformly|constantly|at a constant rate)\b|\buniformly accelerat\w*\b"#), !question.has(#"\bdecelerat|\bretard"#), var (story, ask) = parts(question) else { return nil }
        let fromRest = story.take(#"\bfrom rest\b|\binitially at rest\b"#) != nil
        // How far in the first stretch.
        guard let first = story.take(#"\bin (?:the |its )?first \#(N) s,? (?:of (?:its |the )?motion,? )?(?:it |the \w+ |he |she |(?-i:[A-Z]) )?(?:travels|moves|covers|goes)(?: a distance)?(?: of)? \#(N) m\b"#).map({ ($0[1], $0[2]) }) ?? story.take(#"\b(?:it |the \w+ |he |she |(?-i:[A-Z]) )?(?:travels|moves|covers|goes)(?: a distance)?(?: of)? \#(N) m in (?:the |its )?first \#(N) s\b(?: of (?:its |the )?motion)?"#).map({ ($0[2], $0[1]) }),
              let t = PaperText.value(first.0), let s = PaperText.value(first.1), Paper.size(t) > 0, Paper.size(s) > 0 else { return nil }
        func line(_ s: Expr, _ t: Expr, _ hasU: Bool) -> MathLine { MathLine(n(s), hasU ? .add([.multiply([n(t), .symbol("u")]), .multiply([.half, .symbol("a"), .power(n(t), .two)])]) : .multiply([.half, .symbol("a"), .power(n(t), .two)])) }
        if fromRest {
            guard let m = ask.take(#"\b(?:how far|(?:the )?(?:further )?distance)\b[^.]*?\bin the next \#(N) s\b"#), let more = PaperText.value(m[1]), Paper.size(more) > 0 else { return nil }
            story.drop(plain); ask.drop(plain)
            guard !story.isLeft(#"[A-Za-z0-9]"#), !ask.isLeft(#"[A-Za-z0-9]"#) else { return nil }
            let a = Paper.worked(.two * s / (t * t)), whole = Paper.worked(t + more), far = Paper.worked(.half * a * whole * whole), value = Paper.worked(far - s)
            return Paper.told("distance", value, unit: "m", decimals: true, [
                Step("Find the acceleration", "It starts from rest, so use s = ½at².", [line(s, t, false), MathLine(.symbol("a"), n(a))]),
                Step("How far in the first \(Paper.text(whole)) seconds", "", [MathLine(.symbol("s"), .multiply([.half, n(a), .power(n(whole), .two)]), n(far))]),
                Step("Take off the first \(Paper.text(t)) seconds", "", [MathLine(.add([n(far), .multiply([.minusOne, n(s)])]), n(value))])], text: input)
        }
        guard let second = story.take(#"\b(?:a )?(?:further )?\#(N) m in the (?:next|following) \#(N) s\b"#).map({ ($0[2], $0[1]) }) ?? story.take(#"\bin the (?:next|following) \#(N) s,? (?:it |the \w+ )?(?:travels|moves|covers|goes)?(?: a)?(?: further)?(?: distance of)? ?\#(N) m\b"#).map({ ($0[1], $0[2]) }), let t2 = PaperText.value(second.0), let s2 = PaperText.value(second.1), Paper.size(t2) > 0 else { return nil }
        let wantsStart = ask.take(#"\b(?:the |its )?(?:initial |starting )(?:speed|velocity)\b|\b(?:the )?value of (?-i:u)\b"#) != nil
        guard wantsStart || ask.take(#"\b(?:the |its )?acceleration\b(?: of (?:the \w+|(?-i:[A-Z])))?|\b(?:the )?value of (?-i:a)\b"#) != nil else { return nil }
        story.drop(plain); ask.drop(plain)
        guard !story.isLeft(#"[A-Za-z0-9]"#), !ask.isLeft(#"[A-Za-z0-9]"#) else { return nil }
        // The speed half-way through each stretch of time is its average speed.
        let whole = Paper.worked(t + t2), all = Paper.worked(s + s2)
        let a = Paper.worked(.two * (all / whole - s / t) / t2), u = Paper.worked(s / t - .half * a * t)
        guard Paper.size(a) != 0, Paper.size(u) >= 0 else { return nil }
        var steps = [Step("Use s = ut + ½at² twice", "Once for the first \(Paper.text(t)) seconds, and once for all \(Paper.text(whole)).", [line(s, t, true), line(all, whole, true)]), Step("Solve them together", "", [MathLine(.symbol("a"), n(a)), MathLine(.symbol("u"), n(u))])]
        if steps.isEmpty { steps = [] }
        return wantsStart ? Paper.told("initial speed", u, unit: "m/s", decimals: true, steps, text: input) : Paper.told("acceleration", a, unit: "m/s²", decimals: true, steps, text: input)
    }

    /// Slowing from one speed to another over a distance, and how much further it goes before it stops.
    private static func stopping(_ question: PaperText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:decelerat\w*|slows|retard\w*|brakes)\b"#), question.has(#"\b(?:uniform\w*|constant)\b"#), var (story, ask) = parts(question) else { return nil }
        guard ask.take(#"\b(?:how (?:much|many) (?:further|farther|more metres)|(?:the )?further distance|how much more distance)\b[^.?]*\b(?:before (?:it (?:stops|comes to rest)|stopping|coming to (?:rest|a stop)|the \w+ (?:stops|comes to rest))|to (?:stop|come to rest)|until it (?:stops|comes to rest))\b"#) != nil,
              let m = story.take(#"\bfrom (?:a speed of )?\#(N)(?: mps)? to (?:a speed of )?\#(N) mps\b"#), let u = PaperText.value(m[1]), let v = PaperText.value(m[2]), Paper.size(v) > 0, Paper.size(u) > Paper.size(v),
              let d = story.take(#"\b(?:while |whilst |when |as )?(?:in|over|covering|travelling|it (?:covers|travels))(?: a)?(?: distance)?(?: of)? \#(N) m\b"#), let s = PaperText.value(d[1]), Paper.size(s) > 0 else { return nil }
        story.drop(plain); story.drop(#"\b(?:decelerat\w*|slows|down|brakes|retard\w*|deceleration|rate)\b"#); ask.drop(plain)
        guard !story.isLeft(#"[A-Za-z0-9]"#), !ask.isLeft(#"[A-Za-z0-9]"#) else { return nil }
        let a = Paper.worked((v * v - u * u) / (.two * s)), far = Paper.worked(.zero - v * v / (.two * a))
        return Paper.told("distance", far, unit: "m", decimals: true, [
            Step("Find the acceleration", "Use v² = u² + 2as.", [MathLine(.power(n(v), .two), .add([.power(n(u), .two), .multiply([.two, .symbol("a"), n(s)])])), MathLine(.symbol("a"), n(a))]),
            Step("Then until it stops", "It starts this part at \(Paper.text(v)) m/s, and ends at 0.", [MathLine(.zero, .add([.power(n(v), .two), .multiply([.two, n(a), .symbol("s")])])), MathLine(.symbol("s"), n(far))])], text: input)
    }

    /// How far something dropped falls in its nth second.
    private static func fallingSecond(_ question: PaperText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:falls from rest|dropped|released from rest|falls freely from rest)\b"#), !question.has(#"\b(?:thrown|projected|height|tower|cliff|slope|plane|bounc\w*|speed|velocity)\b"#), var (story, ask) = parts(question) else { return nil }
        var g = Expr.number(.exact(Rational.make(49, 5)!)), isUsual = true
        for part in 0..<2 {
            var one = part == 0 ? story : ask
            if let m = one.take(#"[(\[]?(?:\b(?:take|taking|use|using) )?(?-i:\bg) ?= ?\#(N)(?: ?mpss)?[)\]]?"#), let said = PaperText.value(m[1]), (1...30).contains(Paper.size(said)) { g = said; isUsual = false }
            if part == 0 { story = one } else { ask = one }
        }
        guard let m = ask.take(#"\b(?:how far|(?:the )?distance)\b[^.?]*\bin (?:the|its) (first|second|third|fourth|fifth|sixth|seventh|eighth) second\b(?: of (?:its |the )?(?:fall|motion))?"#), let place = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth"].firstIndex(of: m[1].lowercased()),
              !story.hasNumbersLeft, !ask.hasNumbersLeft, !story.isLeft(#"\b(?:until|after|then|before|second|half)\b"#) else { return nil }
        let end = Expr.integer(place + 1), before = Expr.integer(place)
        func far(_ t: Expr) -> Expr { Paper.worked(.half * g * t * t) }
        let value = Paper.worked(far(end) - far(before))
        func row(_ t: Expr) -> MathLine { MathLine(.symbol("s"), .multiply([.half, n(g), .power(n(t), .two)]), n(far(t))) }
        return Paper.told("distance", value, unit: "m", decimals: true, [Step("How far after \(Paper.text(end)) seconds, and after \(Paper.text(before))", "It starts from rest, so s = ½gt². " + (isUsual ? "Using g = 9.8 m/s²." : "Using g = \(Paper.text(g)) m/s²."), [row(end), row(before)]), Step("Take one from the other", "", [MathLine(.add([n(far(end)), .multiply([.minusOne, n(far(before))])]), n(value))])], text: input)
    }
}
