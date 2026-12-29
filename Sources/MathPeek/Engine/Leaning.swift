import Foundation

/// Moments with an angle in them: a uniform ladder against a smooth wall, and a rod hinged to a wall and held level by a slanting string.
/// Each needs all of its shape said (which surface is smooth, what the angle's with), and every mass has to have its place.
extension Forces.Parts {
    /// The angle, and whether it's with the level or with the upright: "at 60° to the ground", "20° with the wall".
    private static func lean(_ all: inout PaperText) -> (angle: Angle, isUpright: Bool)? {
        let reference = #"(?:to|with|above) (?:the )?(?:rough |smooth |level )*(?:horizontal(?: ground| floor)?|vertical(?: wall)?|ground|floor|wall|rod|beam|pole|bar|(?-i:[A-Z]{2}))"#
        // ("An angle α with the ground, where tan α = 2": the same order for both ways of saying it.)
        all.rest = all.rest.replacingOccurrences(of: #"([αθβ]) ("# + reference + #")(,? (?:where|and|such that) (?:sin|cos|tan) ?\1 ?= ?\d+(?:/\d+)?)(?!\d|\.\d)"#, with: "$1$3 $2", options: [.regularExpression, .caseInsensitive])
        guard let found = angle(&all) else { return nil }
        guard let m = all.take(#"\b"# + reference + #"(?![A-Za-z])"#) else { return nil }
        return (found, m[0].range(of: #"\b(?:vertical|wall)\b"#, options: [.regularExpression, .caseInsensitive]) != nil)
    }

    private func seen(_ value: Expr) -> Expr { Engine.presentNumber(Paper.worked(value), decimals: true).0 }

    // MARK: A ladder

    func leaning() -> Problem? {
        guard question.has(#"\bladder\b|\b(?:rod|pole|beam|plank)\b[^.]*\bagainst\b"#), question.has(#"\bsmooth,? (?:vertical )?wall\b|\bwall is smooth\b"#), question.has(#"\buniform\b"#), ["reaction", "friction", "coefficient"].contains(goal),
              !question.has(#"\b(?:non-? ?uniform|strings?|ropes?|rough,? (?:vertical )?wall|smooth,? (?:horizontal |level )*(?:ground|floor|surface)|peg|rail|horizontal force|pushed|pulled|half-?way|quarters?|third)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        guard let (tilt, isUpright) = Self.lean(&all) else { return nil }
        // Its height and its reach, for a length of 1.
        let up = isUpright ? tilt.cosine : tilt.sine, across = isUpright ? tilt.sine : tilt.cosine
        let upName = Expr.symbol((isUpright ? "cos " : "sin ") + tilt.text), acrossName = Expr.symbol((isUpright ? "sin " : "cos ") + tilt.text)
        // Someone on it.
        var load: Expr?, far: Expr?, isAtTop = false
        if let m = all.take(#"\b(?:man|woman|person|painter|builder|boy|girl|decorator|window cleaner|load|child|student|firefighter|block)(?: (?:of|has|with))?(?: a)? mass (?:of |is )?\#(Self.N) kg\b"#) {
            load = PaperText.value(m[1])
            if all.take(#"\b(?:at|to) the top(?: of (?:the |it)?(?:ladder)?)?(?![a-z])"#) != nil { isAtTop = true }
            else if let place = all.take(#"\b\#(Self.N) m (?:up(?: the ladder)?|(?:along the ladder )?from (?:the )?(?:foot|bottom|base|lower end)(?: of the ladder)?)(?![a-z])"#) { far = PaperText.value(place[1]) } else { return nil }
        }
        var L: Expr?
        if let m = all.take(#"\b(?:of |has |with |and )*(?:a )?length (?:of |is )?\#(Self.N) m\b"#) ?? all.take(#"\b\#(Self.N) m long\b"#) ?? all.take(#"\b\#(Self.N) m (?=ladder|rod|pole|beam)"#) { L = PaperText.value(m[1]) }
        var W: Expr?, written: [Expr] = []
        let kilograms = Self.masses(&all)
        guard kilograms.count <= 1 else { return nil }
        if let M = kilograms.first { W = Paper.worked(M * g); written = [n(M), n(g)] }
        else if let m = all.take(#"\bweight (?:of |is )?\#(Self.N) N\b"#), let size = PaperText.value(m[1]) { W = size; written = [n(size)] }
        let isLimiting = all.take(#"\b(?:is |just )*(?:on the point of|about to|in limiting equilibrium|on the verge of)(?: (?:sliding|slide|slip|slipping|moving|move))?\b"#) != nil || goal == "coefficient" && question.has(#"\b(?:least|smallest|minimum)(?: possible)? (?:value|coefficient)\b"#)
        let whole = ask.rest + " " + String(question.text[(question.text.range(of: PaperText.asking, options: [.regularExpression, .caseInsensitive])?.lowerBound ?? question.text.startIndex)...])
        let isAtWall = whole.range(of: #"\bwall\b"#, options: [.regularExpression, .caseInsensitive]) != nil, isAtGround = whole.range(of: #"\b(?:ground|floor)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        all.drop(#"\b(?:ladder|uniform|smooth|rough|vertical|horizontal|level|ground|floor|wall|rests?|resting|leans?|leaning|against|foot|base|bottom|top|end|ends|upper|lower|equilibrium|stands?|standing|climbs|reaction|normal|force|exerted|friction(?:al)?|between|placed|makes|making|angle|inclined|least|smallest|minimum|coefficient|weight|its|other|rod|pole|beam|plank|remains|at rest|mass(?:es)?)\b"#)
        guard Self.isDone(all), !(load != nil && L == nil && !isAtTop), !(far != nil && L != nil && Paper.size(far!) > Paper.size(L!)) else { return nil }

        // About the foot: the wall's push × how high, against the weights × how far along.
        if goal == "coefficient", isLimiting, load == nil {
            let value = Paper.worked(across / (.two * up))
            return told("coefficient of friction", value, nil, [
                Step("Balance the forces", "The wall is smooth, so only friction pushes back against it: F = S. The ground holds up all the weight: R = W.", [MathLine(.symbol("F"), .symbol("S")), MathLine(.symbol("R"), .symbol("W"))]),
                Step("Take moments about the foot", "The weight of a uniform ladder acts at its middle. Its length cancels.", [MathLine(.multiply([.symbol("S"), upName]), .multiply([.symbol("W"), .half, acrossName])), MathLine(.symbol("S"), .multiply([Chances.rough(Paper.size(value)), .symbol("W")]), relation: "≈")]),
                Step("On the point of slipping, F = μR", "", [MathLine(.symbol("μ"), .multiply([.symbol("S"), .power(.symbol("W"), .minusOne)])), result("μ", value)])])
        }
        guard let W else { return nil }
        let w = load.map { Paper.worked($0 * g) }, down = Paper.worked(W + (w ?? .zero))
        if goal == "reaction", isAtGround, !isAtWall || whole.range(of: #"\b(?:ground|floor)\b[^.]*\bwall\b"#, options: [.regularExpression, .caseInsensitive]) == nil && !isAtWall {
            return told("reaction at the ground", down, "N", [Step("Balance the forces up and down", "The smooth wall only pushes sideways, so the ground holds up all the weight." + (written.count == 2 || load != nil ? " " + gravity : ""), [MathLine(.symbol("R"), .add([.multiply(written)] + (load.map { [.multiply([n($0), n(g)])] } ?? []))), result("R", down)])])
        }
        guard goal != "reaction" || isAtWall && !isAtGround else { return nil }
        let share: Expr = isAtTop ? .one : (far.flatMap { d in L.map { Paper.worked(d / $0) } } ?? .zero)
        let S = Paper.worked((W * .half + (w ?? .zero) * share) * across / up)
        let length: Expr = L.map(n) ?? .symbol("L"), middle: Expr = L.map { n(Paper.worked($0 * .half)) } ?? .multiply([.half, .symbol("L")])
        var right: [Expr] = [.multiply(written + [middle, acrossName])]
        if let load { right.append(.multiply([n(load), n(g), far.map(n) ?? length, acrossName])) }
        var steps = [Step("Take moments about the foot", "The forces there have no moment. The weight of a uniform ladder acts at its middle, and the wall is smooth, so its push S is level. " + (written.count == 2 || load != nil ? gravity : ""), [MathLine(.multiply([.symbol("S"), length, upName]), right.count == 1 ? right[0] : .add(right)), result("S", S)])]
        if goal == "reaction" { return told("reaction at the wall", S, "N", steps) }
        steps.append(Step("Balance the forces along the ground", "Friction is all that holds the foot in.", [MathLine(.symbol("F"), .symbol("S")), result("F", S)]))
        if goal == "friction" { return told("friction", S, "N", steps) }
        guard isLimiting else { return nil }
        steps.append(Step("Balance the forces up and down", "", [MathLine(.symbol("R"), seen(down))]))
        steps.append(Step("On the point of slipping, F = μR", "", [MathLine(.symbol("μ"), .multiply([seen(S), .power(seen(down), .minusOne)])), result("μ", S / down)]))
        return told("coefficient of friction", S / down, nil, steps)
    }

    // MARK: A rod held level by a string

    func heldLevel() -> Problem? {
        guard goal == "tension", question.has(#"\b(?:hinged|hinge|pivoted|freely jointed)\b"#), question.has(#"\bhorizontal\b"#), question.has(#"\buniform\b|\blight (?:rod|beam|bar)\b"#), question.has("°") || question.has(#"\b(?:sin|cos|tan) ?[αθβ]"#),
              !question.has(#"\b(?:non-? ?uniform|two (?:strings|ropes|cables)|horizontal (?:string|rope|cable|force)|vertical (?:string|rope|cable)|perpendicular|inclined|rough|friction)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        let letters = question.text.matches(#"(?<=\b(?:beam|rod|pole|bar) )[A-Z]{2}\b"#).first.map { $0.map(String.init) } ?? ["A", "B"]
        // "The angle ABC is 30°", with C up the wall: the angle at the end B, between the string and the rod.
        all.rest = all.rest.replacingOccurrences(of: #"\b(?:the )?angle (?-i:\#(letters[0])\#(letters[1])[A-Z]|[A-Z]\#(letters[1])\#(letters[0])) (?:is|=) ?(\d+(?:\.\d+)?)°"#, with: "an angle of $1° with the rod", options: [.regularExpression, .caseInsensitive])
        guard let (tilt, isUpright) = Self.lean(&all) else { return nil }
        let ratio = isUpright ? tilt.cosine : tilt.sine, ratioName = Expr.symbol((isUpright ? "cos " : "sin ") + tilt.text)
        guard let hinge = all.take(#"\b(?:is )?(?:freely |smoothly )*(?:hinged|pivoted|jointed)(?: (?:at|to|a|the|its|one|vertical|wall|smooth|fixed|point|hinge|on))* (?-i:(\#(letters[0])|\#(letters[1])))\b(?: to a (?:fixed point on a )?(?:smooth |rough )?(?:vertical )?wall)?"#) ?? all.take(#"\b(?:is )?(?:freely |smoothly )*(?:hinged|pivoted|jointed) (?:at one end )?to a (?:vertical )?wall(?: at one end)?()"#) else { return nil }
        let start = hinge[1].isEmpty ? letters[0] : hinge[1], end = start == letters[0] ? letters[1] : letters[0]
        var L: Expr?
        if let m = all.take(#"\b(?:of |has |with |and )*(?:a )?length (?:of |is )?\#(Self.N) m\b"#) ?? all.take(#"\b\#(Self.N) m long\b"#) ?? all.take(#"\b(?-i:\#(letters[0])\#(letters[1])) ?(?:=|is) ?\#(Self.N) m\b"#) { L = PaperText.value(m[1]) }
        /// How far along from the hinge, as a part of the length.
        func place(_ far: String, _ from: String) -> Expr? {
            guard let L, let d = PaperText.value(far), Paper.size(d) >= 0, Paper.size(d) <= Paper.size(L) else { return nil }
            return from == start ? d : (from == end ? Paper.worked(L - d) : nil)
        }
        // Where the string is: the far end, unless another point has its distance.
        var held = L ?? .one
        if let m = all.take(#"\b(?:string|rope|cable|wire)\b[^.¦]*?\battached (?:to|at) (?:the )?(?:rod at )?(?:the )?(?:point )?(?-i:([A-Z]))\b"#), m[1] != end {
            guard let d = all.take(#"\b(?-i:\#(start)\#(m[1])) ?(?:=|is) ?\#(Self.N) m\b"#), let at = place(d[1], start), Paper.size(at) > 0 else { return nil }
            held = at
        } else if question.has(#"\battached\b"#) { guard question.has(#"\battached (?:to|at) (?:the )?(?:rod at )?(?:the )?(?:point |other end|end )?(?-i:\#(end))\b|\battached (?:to|at) (?:the|its) other end\b|\bother end\b"#) else { return nil } }
        // What it carries.
        var loads: [(mass: Expr, at: Expr)] = []
        for m in all.takeAll(#"\b(?:a |the )?(?:particle|load|block|mass|sign|lamp|object|weight)(?: (?-i:[A-Z]))? of (?:mass )?\#(Self.N) kg(?: (?:is|placed|attached|hangs|hung|suspended|fixed|at|to|from|on|the|rod|beam|end|point|a))*? (?:\#(Self.N) m from )?(?:the end )?(?-i:([A-Z]))\b"#) {
            guard let mass = PaperText.value(m[1]), let at = m[2].isEmpty ? (m[3] == end ? L ?? .one : nil) : place(m[2], m[3]) else { return nil }
            loads.append((mass, at))
        }
        let own = Self.masses(&all)
        var W: Expr?
        if let m = all.take(#"\bweight (?:of |is )?\#(Self.N) N\b"#) { W = PaperText.value(m[1]) }
        guard own.count <= 1, (own.isEmpty ? 0 : 1) + (W == nil ? 0 : 1) == (question.has(#"\buniform\b"#) ? 1 : 0), !(own.isEmpty && W == nil && loads.isEmpty) else { return nil }
        all.drop(#"\b(?:uniform|light|inextensible|rod|beam|pole|bar|horizontal(?:ly)?|vertical(?:ly)?|equilibrium|held|kept|maintained|rests?|remains|position|strings?|ropes?|cables?|wire|attached|fixed|joined|tied|end|ends|other|wall|above|point|makes|making|angle|tension|hinged?|smooth(?:ly)?|freely|mass(?:es)?|at rest|directly|one)\b"#)
        guard Self.isDone(all) else { return nil }
        let length = L ?? .one, whole = own.first.map { Paper.worked($0 * g) } ?? W ?? .zero
        let turning = Paper.worked(whole * length * .half + loads.reduce(.zero) { $0 + $1.mass * g * $1.at })
        let T = Paper.worked(turning / (held * ratio))
        let isPlain = L == nil, far: Expr = isPlain ? .symbol("L") : n(held)
        var right: [Expr] = []
        if whole != .zero { right.append(.multiply((own.first.map { [n($0), n(g)] } ?? [n(whole)]) + (isPlain ? [.half, .symbol("L")] : [n(Paper.worked(length * .half))]))) }
        for load in loads { right.append(.multiply([n(load.mass), n(g), isPlain ? .symbol("L") : n(load.at)])) }
        return told("tension", T, "N", [Step("Take moments about the hinge", "The force at the hinge has no moment there. Only the part of the tension at right angles to the rod turns it" + (whole == .zero ? ". " : ", and the weight acts at the middle. ") + (own.isEmpty && loads.isEmpty ? "" : gravity), [MathLine(.multiply([.symbol("T"), far, ratioName]), right.count == 1 ? right[0] : .add(right)), result("T", T)])])
    }
}
