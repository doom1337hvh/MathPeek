import Foundation

/// "When t = 0 the velocity of P is (2i − 5j) m/s and when t = 5 it is (7i + 10j) m/s": two velocities, each at its own time, under a steady acceleration.
/// That gives the acceleration, then the force from the mass, or the velocity at another time.
enum VectorMotion {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 600, input.range(of: #"\d ?j|[-+−] ?j"#, options: .regularExpression) != nil, input.range(of: "velocit", options: .caseInsensitive) != nil else { return nil }
        var question = PaperText(input.replacingOccurrences(of: #",? ?(?:giving your answer )?\b(?:in terms of|in the form [a-z]?i ?\+ ?[a-z]?j,? (?:where|in terms of)) i and j\b"#, with: "", options: .regularExpression))
        question.drop(PaperText.forms)
        guard !question.has(PaperText.argued), question.has(#"\b(?:constant|uniform) (?:acceleration|force)\b|\baccelerat\w+ (?:uniformly|is (?:constant|uniform))\b|\bforce is constant\b|\bsingle (?:constant )?force\b"#), !question.has(#"\bposition\b|\bdisplacement\b|\btwo (?:particles|ships)\b|\bparallel\b|\bangle\b|\bdirection\b|\bdistance\b"#) else { return nil }
        let N = PaperText.number, sum = #"\(? ?(-?(?:\d+(?:\.\d+)?)? ?(?-i:[ij])(?: ?[-+] ?(?:\d+(?:\.\d+)?)? ?(?-i:j))?) ?\)?(?: ?mps)?(?![A-Za-z])"#, time = #"(?:when |at )?(?:time )?t ?= ?\#(N)(?: s)?(?![\w.]\d)"#
        // The question first, so that its own time isn't one of the two.
        guard let start = question.rest.range(of: #"(?:^|(?<=[.?!,;:¦] )|(?<=\band ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        var ask = PaperText.piece(String(question.rest[start.upperBound...])), story = PaperText.piece(String(question.rest[..<start.lowerBound]))
        guard !ask.isLeft(PaperText.asking) else { return nil }
        // "At t = 0 … (2i − 5j)", or "(2i − 5j) at t = 0": the same way round both times.
        let words = #"[^.¦()=]{0,60}?"#
        let isTimeFirst: Bool, m: [String]
        if let found = story.take(#"\b\#(time)\#(words)\bvelocity\b\#(words)\#(sum)[^¦()=]{0,20}?\b\#(time)\#(words)\#(sum)"#) { m = found; isTimeFirst = true }
        else if let found = story.take(#"\bvelocity\b\#(words)\#(sum),? \#(time),?(?: and| to)\b\#(words)\#(sum),? \#(time)"#) { m = found; isTimeFirst = false }
        else { return nil }
        let times = isTimeFirst ? [m[1], m[3]] : [m[2], m[4]], written = isTimeFirst ? [m[2], m[4]] : [m[1], m[3]]
        guard let t1 = PaperText.value(times[0]), let t2 = PaperText.value(times[1]), Paper.size(t1) >= 0, Paper.size(t2) > Paper.size(t1), let v1 = PlaneVectors.Vector(written[0]), let v2 = PlaneVectors.Vector(written[1]), v1.letters.isEmpty, v2.letters.isEmpty else { return nil }
        var mass: Expr?
        if let m = story.take(#"\b(?:of |has |with )*mass (?:of |is )?\#(N) kg\b"#) ?? ask.take(#"\b(?:of |has |with )*mass (?:of |is )?\#(N) kg\b"#) { mass = PaperText.value(m[1]) }
        guard !story.hasNumbersLeft, !story.isLeft(#"[=<>°]|(?<![A-Za-z])[ij](?![A-Za-z])|\b(?:then|before|after|half|twice|forces|resistance|weight|rest)\b"#) else { return nil }
        let change = v2 - v1, gone = Paper.worked(t2 - t1), a = change.times(Paper.worked(.one / gone))
        func n(_ e: Expr) -> Expr { Paper.shown(e) }
        func vector(_ v: PlaneVectors.Vector, _ unit: String) -> MathLine { MathLine(.symbol("(" + Format.text(v.expr) + ")"), suffix: unit) }
        var steps = [Step("Change in velocity ÷ time", "The new velocity less the old one, part by part, over \(Paper.text(gone)) s.", [MathLine(.symbol("a"), .multiply([.power(n(gone), .minusOne), .add([change.expr])]), a.expr)])]
        func size(_ name: String, _ v: PlaneVectors.Vector) -> Step { Step("Use Pythagoras for the size", "Square the amounts in front of i and j, add, and take the square root.", [MathLine(.symbol("|\(name)|"), Expr.add(v.all.map { .power(n($0), .two) }).squareRoot(), Paper.answer(v.size, decimals: false).value)]) }
        let isSize = ask.take(#"\b(?:the )?(?:magnitude|size) of\b"#) != nil
        let of = #"(?: (?:vector )?of (?:the \w+|it|(?-i:[A-Z])))?"#
        func isDone() -> Bool { var left = ask; left.drop(#"\b(?:the|its|a|constant|resultant|single|acting|acts|on|which|that|particle|(?-i:[A-Z])|is|in|form|vector)\b"#); return !left.isLeft(#"[A-Za-z0-9=]"#) }
        if ask.take(#"\bacceleration\b\#(of)"#) != nil || ask.take(#"(?<![A-Za-z])(?-i:a)(?![A-Za-z])(?= ?[.?]? ?$)"#) != nil {
            guard isDone() else { return nil }
            if isSize { return Paper.told("magnitude of the acceleration", a.size, unit: "m/s²", decimals: false, steps + [size("a", a)], text: input) }
            return Paper.told("acceleration", [vector(a, "m/s²")], steps, text: input)
        }
        if ask.take(#"\bforces?\b(?: (?-i:F))?|(?<![A-Za-z])(?-i:F)(?![A-Za-z])"#) != nil {
            guard let mass, Paper.size(mass) > 0, isDone() else { return nil }
            let F = a.times(mass)
            steps.append(Step("Use F = ma", "Multiply the acceleration by the mass, part by part.", [MathLine(.symbol("F"), .multiply([n(mass), .add([a.expr])]), F.expr)]))
            if isSize { return Paper.told("magnitude of the force", F.size, unit: "N", decimals: false, steps + [size("F", F)], text: input) }
            return Paper.told("force", [vector(F, "N")], steps, text: input)
        }
        guard let m = ask.take(#"\b\#(time)"#), let t = PaperText.value(m[1]), Paper.size(t) >= 0 else { return nil }
        let isSpeed = ask.take(#"\bspeed\b\#(of)"#) != nil
        guard isSpeed || ask.take(#"\bvelocity\b\#(of)"#) != nil, isDone() else { return nil }
        let later = Paper.worked(t - t1), v = v1 + a.times(later)
        steps.append(Step("Use v = u + at", t1 == .zero ? "" : "From t = \(Paper.text(t1)), it's \(Paper.text(later)) s.", [MathLine(.symbol("v"), .add([.add([v1.expr]), .multiply([n(later), .add([a.expr])])]), v.expr)]))
        if isSpeed || isSize { return Paper.told("speed", v.size, unit: "m/s", decimals: false, steps + [size("v", v)], text: input) }
        return Paper.told("velocity", [vector(v, "m/s")], steps, text: input)
    }
}
