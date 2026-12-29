import Foundation

/// The speed something was projected with, from its angle and how it went over level ground: its range, its time in the air or its greatest height.
extension Projected {
    static func speedNeeded(_ question: PaperText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:projected|kicked|hit|fired|launched|struck|thrown|shot)\b"#), !question.has(#"\d ?mps\b|\d ?i ?[-+]|\b(?:kg|mass|cliff|tower|building|height above|vertically|wall|fence|net|clears?|just|bounc\w*|rebound\w*|slope|inclined plane|another|two|wind|target|below|horizontally|table|window|above the ground)\b"#) else { return nil }
        let N = PaperText.number
        var text = question
        text.drop(PaperText.forms)
        var g = Expr.number(.exact(Rational.make(49, 5)!)), isUsual = true
        if let m = text.take(#"[(\[]?(?:,? ?\b(?:take|taking|use|using|assume|where|with|let|and) )?(?:the )?(?:acceleration due to gravity|gravity|(?-i:\bg)) ?(?:=|to be|as|is|of) ?(\d+(?:\.\d+)?) ?(?:mpss|N/kg)?(?! ?s\b)[)\]]?"#) {
            guard let said = PaperText.value(m[1]), (1...30).contains(Paper.size(said)) else { return nil }
            g = said; isUsual = false
        }
        let gravity = isUsual ? "Using g = 9.8 m/s²." : "Using g = \(Paper.text(g)) m/s²."
        guard text.take(#"\b(?:find|calculate|work out|determine|what is|what was) (?:the )?(?:value of )?(?:initial (?:speed|velocity)|speed of projection|(?:speed|velocity) (?:with|at) which (?:it|the \w+(?: ball)?) (?:is|was) (?:projected|kicked|hit|fired|launched|struck|thrown|shot))(?: of the \w+(?: ball)?)?(?= ?[.?]? ?$)"#) != nil,
              let turn = text.take(#"\b(?:at |inclined |of )*(?:an angle )?(?:of )?\#(N)°(?: (?:to|above|with) (?:the )?horizontal)"#), let θ = PaperText.value(turn[1]), Paper.size(θ) > 0, Paper.size(θ) < 90 else { return nil }
        // What's known of how it went: one of the three.
        var range: Expr?, time: Expr?, top: Expr?
        if let m = text.take(#"\b(?:greatest|maximum) height(?: (?:reached|of|is|it reaches|above the ground))* ?\#(N) m\b"#) { top = PaperText.value(m[1]) }
        if let m = text.take(#"\b(?:(?:its|the) )?(?:horizontal )?range(?: (?:of the \w+|is|of|on))* ?\#(N) m\b"#)
            ?? text.take(#"\b(?:hits|lands on|strikes|returns to|reaches|lands)(?: (?:the|horizontal|level|ground|again|first|at|a|point|(?-i:[A-Z])))*,? (?:which is |at a distance of |a distance of |at a (?:horizontal )?distance (?:of )?|a horizontal distance (?:of )?)?\#(N) m (?:away|from|horizontally from)(?: (?:from|the|its|where|it|was|point|of|projection|starting|projected|kicked|hit|(?-i:[A-Z])))*"#) { range = PaperText.value(m[1]) }
        if let m = text.take(#"\b(?:its |the )?(?:total )?time of flight(?: (?:is|of|of the \w+))* ?\#(N) s\b"#) ?? text.take(#"\b(?:is )?in the air for \#(N) s\b"#) ?? text.take(#"\b(?:hits|lands on|strikes|returns to|reaches) (?:the )?(?:horizontal |level )?(?:ground|plane)(?: again)? (?:after )?\#(N) s(?: later)?\b"#) { time = PaperText.value(m[1]) }
        guard [range, time, top].compactMap({ $0 }).count == 1, !text.hasNumbersLeft, !text.isLeft(#"\b(?:direction|angle|then|before|half|twice|passes|below|displacement|speed (?!¦)|velocity|while|when|same|time|height|range)\b|[=<>°]"#) else { return nil }
        let written = Paper.text(θ) + "°", sine = Expr.symbol("sin " + written), cosine = Expr.symbol("cos " + written), U = Expr.symbol("U")
        func n(_ e: Expr) -> Expr { Paper.shown(e) }
        func result(_ name: String, _ value: Expr) -> MathLine {
            let value = Paper.worked(value)
            return MathLine(.symbol(name), Engine.presentNumber(value, decimals: true).0, relation: value.number?.rational == nil ? "≈" : "=")
        }
        var steps = [Step("Split the speed into its two parts", "Along the ground uses cos, and up uses sin.", [MathLine(.symbol("across"), .multiply([U, cosine])), MathLine(.symbol("up"), .multiply([U, sine]))])]
        let up = Expr.function(.sin, θ), along = Expr.function(.cos, θ), value: Expr
        if let time {
            value = Paper.worked(g * time / (.two * up))
            steps.append(Step("Its height is 0 again at the end", "Use s = ut + ½at² upwards, and divide by t. " + gravity, [MathLine(.zero, .add([.multiply([U, sine, n(time)]), .multiply([.minusOne, .half, n(g), .power(n(time), .two)])])), result("U", value)]))
        } else if let top {
            value = Paper.worked((.two * g * top).squareRoot() / up)
            steps.append(Step("At the top it stops going up", "Use v² = u² + 2as upwards, with v = 0. " + gravity, [MathLine(.zero, .add([.power(.multiply([U, sine]), .two), .multiply([.minusOne, .two, n(g), n(top)])])), result("U", value)]))
        } else {
            guard let range else { return nil }
            value = Paper.worked((range * g / (.two * up * along)).squareRoot())
            steps.append(Step("When is it back on the ground?", "Use s = ut + ½at² upwards. Its height is 0 again. " + gravity, [MathLine(.zero, .add([.multiply([U, sine, .symbol("t")]), .multiply([.minusOne, .half, n(g), .power(.symbol("t"), .two)])])), MathLine(.symbol("t"), .multiply([.two, U, sine, .power(n(g), .minusOne)]))]))
            steps.append(Step("Along the ground it goes at a steady speed", "Distance = speed × time.", [MathLine(n(range), .multiply([U, cosine, .multiply([.two, U, sine, .power(n(g), .minusOne)])])), MathLine(.power(U, .two), .multiply([.multiply([n(range), n(g)]), .power(.multiply([.two, sine, cosine]), .minusOne)])), result("U", value)]))
        }
        guard Paper.size(value).isFinite, Paper.size(value) > 0 else { return nil }
        return Paper.told("speed of projection", value, unit: "m/s", decimals: true, steps, text: input)
    }
}
