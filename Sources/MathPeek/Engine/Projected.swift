import Foundation

/// Projectiles: something thrown at an angle from level ground, or thrown level from a height. How long it's in the air,
/// how high and how far it goes, its height or speed at a time, and its velocity in i and j.
enum Projected {
    static func problem(_ input: String) -> Problem? {
        let lower = input.lowercased()
        guard ["project", "thrown", "throws", "kick", "hit", "fired", "launch", "struck", "shot"].contains(where: { lower.contains($0) }), lower.contains(where: \.isNumber), input.count <= 700 else { return nil }
        let question = PaperText(plain(input))
        if let found = speedNeeded(question, input) { return found }
        guard !question.has(PaperText.argued), question.has(#"\bhorizontal\w*\b|°|\d ?i ?[-+]"#), question.has(#"\bmps\b"#), !question.has(#"\b(?:kg|mass|vertically|\#(isAtWall(question) ? "fence" : "wall")|fence|net|clears?|just|bounc\w*|rebound\w*|slope|(?<!horizontal )plane|another|two|second (?:ball|particle|stone)|collid\w*|resistance (?:of|is) \d|wind|hits? (?:a|the) (?:target|tree)|target|crossbar|(?<!° )below the horizontal|downwards)\b"#) else { return nil }
        return read(question, input)
    }

    private static let N = PaperText.number

    /// The same said the usual way: "The angle of projection is 30° to the horizontal" goes with the speed, and a height above
    /// the lettered point it's thrown from is one above the point of projection, wherever that is.
    private static func plain(_ input: String) -> String {
        var text = input.replacingOccurrences(of: #"\.\s+(?:The|Its) angle of projection is ([αθβ]|\d+(?:\.\d+)?°)(?: (?:to|above) the horizontal)?"#, with: ", at an angle of $1 above the horizontal", options: .regularExpression)
        guard let from = text.range(of: #"\bfrom (?:a |the )?point ([A-Z])\b"#, options: .regularExpression), let letter = text[from].last else { return text }
        let above = #"\babove (?:the (?:level|height) of |the point )?\#(letter)(?![\w′'])"#
        guard let asked = text.range(of: #"\b(?:greatest|maximum) height\b[^.?]*?\#(above)"#, options: .regularExpression) else { return text }
        text.replaceSubrange(asked, with: text[asked].replacingOccurrences(of: above, with: "above the point of projection", options: .regularExpression))
        // (How high the cliff is makes no difference to that.)
        return text.replacingOccurrences(of: #"(?<=\bpoint \#(letter)),? (?:which is )?(?:(?:on|at the (?:top|edge) of) (?:a |the )?(?:vertical )?(?:cliff|tower|building)(?: above (?:the )?(?:horizontal |level )?(?:ground|sea))?|\d+(?:\.\d+)? ?(?:m|metres) (?:vertically )?above (?:the )?(?:horizontal |level )?(?:ground|sea)(?: level)?),?"#, with: "", options: .regularExpression)
    }

    /// "Find the height at which it hits a wall 15 m away": how high it is when it's gone so far along.
    private static func isAtWall(_ question: PaperText) -> Bool {
        question.has(#"\bheight\b[^.]*\b(?:hits|strikes|meets|reaches|hitting)\b[^.]*\bwall\b|\bhow (?:high|far) (?:up|above)\b[^.]*\b(?:hits?|strikes?)\b"#) && question.has(#"\bwall\b[^.]*\b\#(N) m\b|\b\#(N) m\b[^.]*\bwall\b"#) && !question.has(#"\b(?:rebound|bounce|after hitting|clears?)"#)
    }

    private static func read(_ question: PaperText, _ input: String) -> Problem? {
        var text = question
        text.rest = text.rest.replacingOccurrences(of: PaperText.forms, with: " ", options: [.regularExpression, .caseInsensitive])
        var g = Expr.number(.exact(Rational.make(49, 5)!)), isUsual = true
        if let m = text.take(#"[(\[]?(?:,? ?\b(?:take|taking|use|using|assume|where|with|let|and) )?(?:the )?(?:value of )?(?:acceleration due to gravity|gravity|(?-i:\bg))(?:,? ?(?-i:g),?)? ?(?:=|to be|as|is|of) ?(\d+(?:\.\d+)?) ?(?:mpss|N/kg)?(?! ?s\b)[)\]]?"#) {
            guard let said = PaperText.value(m[1]), (1...30).contains(Paper.size(said)) else { return nil }
            g = said; isUsual = false
        }
        let gravity = isUsual ? "Using g = 9.8 m/s²." : "Using g = \(Paper.text(g)) m/s²."
        text.drop(#"\b(?:air resistance (?:can be|is|may be) (?:ignored|neglected|negligible)|(?:ignore|ignoring|neglect|neglecting) (?:any |the )?(?:air )?resistance|modelled as a particle|moves? freely(?: under gravity)?|(?:freely )?under gravity)\b"#)
        guard let start = text.rest.range(of: #"(?:^|(?<=[.?!¦,;:] )|(?<=\band ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        var ask = PaperText.piece(String(text.rest[start.lowerBound...])), story = PaperText.piece(String(text.rest[..<start.lowerBound]))
        guard ask.take(#"^ ?(?:find|work out|calculate|determine|what(?:'s| is| are| was| will be)?|hence find|write down|state|evaluate|estimate|obtain)?\b ?"#) != nil, !ask.isLeft(#"[.?;,¦] (?:and |hence |then )?"# + PaperText.asking.replacingOccurrences(of: "|how|", with: "|")) else { return nil }
        ask.rest = ask.rest.replacingOccurrences(of: #"^[ ¦]*"#, with: "", options: .regularExpression)
        func n(_ value: Expr) -> Expr { Paper.shown(value) }
        func result(_ name: String, _ value: Expr) -> MathLine {
            let value = Paper.worked(value)
            return MathLine(.symbol(name), Engine.presentNumber(value, decimals: true).0, relation: value.number?.rational == nil ? "≈" : "=")
        }
        func told(_ name: String, _ value: Expr, _ unit: String, _ steps: [Step], note: String? = nil) -> Problem? {
            let value = Paper.worked(value)
            guard Paper.size(value).isFinite else { return nil }
            return Paper.told(name, value, unit: unit, decimals: true, note: note, steps, text: input)
        }

        // How it starts: along (x) and up (y).
        var x: Expr, y: Expr, lead: [Step] = [], isVector = false
        if let m = story.take(#"\b(?:with |an |a |initial )*(?:velocity|speed)? ?(?:of )?\(? ?\#(N) ?i ?([-+]) ?(\d+(?:\.\d+)?) ?j ?\)? ?mps\b"#), let along = PaperText.value(m[1]), let up = PaperText.value(m[3]) {
            x = along; y = m[2] == "-" ? Paper.worked(-up) : up; isVector = true
        } else {
            guard let m = story.take(#"\b(?:with |at )?(?:an? )?(?:initial )?(?:speed|velocity)?(?: of)? ?\#(N) mps\b"#), let speed = PaperText.value(m[1]), Paper.size(speed) > 0 else { return nil }
            if let a = story.take(#"\b(?:at |inclined )*(?:an angle )?(?:of )?([αθβ])(?: (?:to|above|with) the horizontal)?,? (?:where|and|with|such that) (sin|cos|tan) ?\1 ?= ?(\d+)/(\d+)(?: (?:to|above) the horizontal)?"#), let top = Rational.parse(a[3]), let under = Rational.parse(a[4]) {
                let p = Expr.number(.exact(top)), q = Expr.number(.exact(under)), third = Paper.worked((a[2] == "tan" ? p * p + q * q : q * q - p * p).squareRoot())
                guard Paper.size(third) > 0 else { return nil }
                let sine = Paper.worked(a[2] == "sin" ? p / q : (a[2] == "cos" ? third / q : p / third)), cosine = Paper.worked(a[2] == "cos" ? p / q : (a[2] == "sin" ? third / q : q / third))
                x = Paper.worked(speed * cosine); y = Paper.worked(speed * sine)
                lead = [Step("Split the velocity into its two parts", "Along the ground uses cos, and up uses sin.", [MathLine(.symbol("across"), .multiply([n(speed), cosine]), Engine.presentNumber(x, decimals: true).0), MathLine(.symbol("up"), .multiply([n(speed), sine]), Engine.presentNumber(y, decimals: true).0)])]
            } else if let a = story.take(#"\b(?:at |and |in a direction |inclined )*(?:an angle )?(?:of )?\#(N)°(?: (to|above|with|below) the (?:horizontal))"#), let angle = PaperText.value(a[1]), Paper.size(angle) > 0, Paper.size(angle) < 90 {
                let isDown = a[2].lowercased() == "below"
                x = Paper.worked(speed * .function(.cos, angle)); y = Paper.worked(speed * .function(.sin, angle))
                let written = Paper.text(angle) + "°"
                lead = [Step("Split the velocity into its two parts", "Along the ground uses cos, and up uses sin.", [MathLine(.symbol("across"), .multiply([n(speed), .symbol("cos " + written)]), Engine.presentNumber(x, decimals: true).0, relation: "="), MathLine(.symbol("up"), .multiply([n(speed), .symbol("sin " + written)]), Engine.presentNumber(y, decimals: true).0, relation: "=")])]
                if isDown { y = Paper.worked(-y); lead = [Step("Split the velocity into its two parts", "Along the ground uses cos. The part that's down is negative, as up is taken as positive.", [MathLine(.symbol("across"), .multiply([n(speed), .symbol("cos " + written)]), Engine.presentNumber(x, decimals: true).0, relation: "="), MathLine(.symbol("up"), .multiply([.minusOne, n(speed), .symbol("sin " + written)]), Engine.presentNumber(y, decimals: true).0, relation: "=")])] }
            } else {
                guard story.take(#"\bhorizontally\b|\bin a horizontal direction\b"#) != nil else { return nil }
                x = speed; y = .zero
            }
        }
        // Where it starts: on the ground, or a height above it.
        var h = Expr.zero, hasHeight = false
        if let m = story.take(#"\b(?:from |at )?(?:a |the )?(?:vertical )?height (?:of )?\#(N) m(?: above(?: the)?(?: horizontal| level)? (?:ground|floor|sea))?"#)
            ?? story.take(#"\b(?:from |at |off )*(?:a point |the top of |the edge of |a window |a balcony )*(?:a |an |the )?(?:vertical )?(?:cliff|tower|building|bridge|wall|table)?(?: which is| that is| of height| is|,)* ?\#(N) m (?:high|tall|above(?: the)?(?: horizontal| level)?(?: (?:sea level|ground|sea|water|floor|beach))?)"#)
            ?? story.take(#"\b(?:from |at )?(?:a |the )?(?:top of |edge of )?(?:a |an |the )?\#(N) m (?:high |tall )?(?:cliff|tower|building|bridge|table)\b"#) {
            guard let up = PaperText.value(m[1]), Paper.size(up) > 0 else { return nil }
            h = up; hasHeight = true
        }
        var along: Expr?
        if isAtWall(question) {
            guard let m = story.take(#"\b(?:towards |at |to |hits |strikes )*(?:a |the )?(?:smooth )?(?:vertical )?wall,?(?: (?:which|that) is)?(?: at)?(?: a)?(?: horizontal)?(?: distance)?(?: of)? ?\#(N) m(?: (?:away|from|the|point|of|projection|horizontally|(?-i:[A-Z])))*"#) ?? ask.take(#"\b(?:a |the )?(?:vertical )?wall,?(?: (?:which|that) is)?(?: a)?(?: distance)?(?: of)? ?\#(N) m(?: (?:away|from|the|point|of|projection|horizontally|(?-i:[A-Z])))*"#), let d = PaperText.value(m[1]), Paper.size(d) > 0,
                  ask.take(#"^(?:the )?(?:vertical )?(?:height|how (?:high|far) (?:up|above))[^.]*"#) != nil, Paper.size(x) > 0 else { return nil }
            along = d
        }
        let isFromGround = story.take(#"\b(?:from|on|at|over) (?:a point (?:(?-i:[A-Z]) )?(?:on|at) )?(?:the |a )?(?:horizontal |level )*(?:ground(?: level)?|plane|surface)\b"#) != nil
        guard !(hasHeight && isFromGround) else { return nil }

        // "It lands 35 m from the foot of the cliff. Find the height of the cliff."
        if along == nil, !hasHeight, !isFromGround, ask.take(#"\b(?:the )?(?:vertical )?height of (?:the )?(?:cliff|tower|building|table|bridge|window)\b|\bhow high (?:is )?the (?:cliff|tower|building|table|bridge|window)(?: is)?\b"#) != nil {
            guard let m = story.take(#"\b(?:and )?(?:it |the \w+ )?(?:hits|lands|reaches|strikes)(?: (?:on|in|at|the|horizontal|level|ground|sea|water|floor|beach|a point))*(?: (?:which|that) is)?(?: at)?(?: a)?(?: horizontal)?(?: distance)?(?: of)? \#(N) m (?:horizontally )?(?:from|away from) (?:the )?(?:(?:foot|base|bottom)(?: of the (?:cliff|tower|building|table|bridge))?|(?:cliff|tower|building|table))\b"#), let far = PaperText.value(m[1]), Paper.size(far) > 0, Paper.size(x) > 0 else { return nil }
            story.drop(#"\bfrom (?:the )?(?:top|edge)(?: of (?:a|the))?(?: vertical)?(?: (?:cliff|tower|building|table|bridge))?\b|\bfrom (?:a|the) (?:horizontal )?(?:cliff|tower|building|table|bridge|window)\b|\bhorizontal(?:ly)?\b"#)
            guard !story.hasNumbersLeft, !ask.hasNumbersLeft, !story.isLeft(#"\b(?:direction|angle|vertical|then|before|half|twice|passes|below|speed|velocity|while|times?|when|height)\b|[=<>°]"#), !ask.isLeft(#"\b(?:and|above|speed|time)\b"#) else { return nil }
            let t = Paper.worked(far / x), drop = Paper.worked(.half * g * t * t - y * t)
            guard Paper.size(drop) > 0 else { return nil }
            func seen(_ e: Expr) -> Expr { Engine.presentNumber(Paper.worked(e), decimals: true).0 }
            lead.append(Step("How long is it in the air?", "Along the ground it goes at a steady speed: time = distance ÷ speed.", [MathLine(.symbol("t"), .multiply([n(far), .power(seen(x), .minusOne)])), result("t", t)]))
            lead.append(Step("How far does it drop in that time?", "Use s = ut + ½at². " + (y == .zero ? "It starts with no speed downwards. " : "Down is taken as positive here. ") + gravity, [MathLine(.symbol("h"), .add([.multiply([.half, n(g), .power(seen(t), .two)])] + (y == .zero ? [] : [.multiply([.minusOne, seen(y), seen(t)])]))), result("h", drop)]))
            return told("height", drop, "m", lead)
        }

        // The time said, the end of it, and what's wanted. (An angle is measured from the horizontal, unless it's said to be from the vertical.)
        let isFromVertical = ask.take(#"\b(?:with|to|from|and) (?:the )?(?:(?:upward|downward) )?vertical\b"#) != nil
        var time: Expr?
        if let m = ask.take(#"\b(?:after|at time|when t ?=|at) ?\#(N) s\b(?: later)?"#) ?? ask.take(#"\b\#(N) s (?:later|after (?:it is |being )?(?:projection|projected|thrown|hit|kicked))\b"#) ?? story.take(#"\bafter \#(N) s\b"#) { time = PaperText.value(m[1]) }
        let isLanding = ask.take(#"\b(?:when |before |until |as |at which |with which |to )?(?:it |the \w+(?: \w+)?|he |she )?(?:first )?(?:hits|lands|reaches|strikes|hit|land|reach|to reach|landing|hitting|reaching)(?: (?:on|in|at))?(?: (?:the|horizontal|level|ground|sea|water|floor|beach|again))*\b"#) != nil
        func asks(_ pattern: String) -> Bool { ask.take(pattern) != nil }
        var goal = along == nil ? "" : "wall"
        if along != nil { guard time == nil else { return nil } }
        else if !isFromVertical, !isLanding, let m = ask.take(#"\b(?:the |its )?(horizontal|vertical) component of (?:the |its )?(initial )?(?:velocity|speed)(?: of (?:the \w+|projection|(?-i:[A-Z])))?(?: when it is projected)?\b"#) {
            // (After a while the upward part has changed, so it has to be said which.)
            guard !m[2].isEmpty || m[0].contains("projection") || time != nil, m[2].isEmpty || time == nil else { return nil }
            goal = m[1].lowercased() == "horizontal" ? "across" : "upward"
        }
        else if asks(#"\bhow far from the (?:foot|base|bottom) of the (?:cliff|tower|building|table)\b|\b(?:the )?horizontal (?:distance|range)(?: (?:travelled|it travels|covered))?\b|\b(?:the |its )?range on (?:the |a )?(?:horizontal|level) (?:plane|ground)\b|\b(?:the )?range\b|\bhow far\b|\b(?:the )?distance from the (?:foot|base|bottom) of the \w+\b"#) { goal = "range" }
        else if asks(#"\b(?:the )?(?:greatest|maximum) height(?: (?:reached|above the (?:ground|point of projection|point from which it (?:is|was) projected)|it reaches|of the \w+))*|\bhow high\b"#) { goal = "top" }
        else if asks(#"\b(?:the )?(?:total )?time of flight\b|^how long (?:is|was|does|will) (?:it|the \w+(?: \w+)?) (?:be |stay |remain )?in the air\b|\bhow long (?:it|the \w+(?: \w+)?) (?:is|was|stays|remains|will be) in the air\b|\b(?:the )?time (?:that )?(?:it|the \w+) (?:is|spends|stays) in the air\b"#) || (isLanding && asks(#"\b(?:the )?time(?: (?:taken|it takes))?(?: for)?\b|\bhow long\b"#)) { goal = "time" }
        else if time == nil, asks(#"\b(?:the )?time(?: (?:taken|it takes))? to (?:¦ )?(?:its )?(?:greatest|maximum) height\b"#) { goal = "topTime" }
        else if asks(#"\b(?:the )?(?:acute )?(?:angle|direction)\b(?: (?:between|and|at which|in which|that|with|to|below|the horizontal|its (?:path|velocity|motion)|it is (?:moving|travelling)|of (?:its |the )?(?:motion|velocity|travel|ball|particle|stone)|makes|(?:it|the \w+) (?:is )?(?:moving|travelling|makes)?|when|¦|as))*"#) { goal = "direction" }
        else if asks(#"\b(?:the |its )?velocity\b"#) { goal = isVector ? "velocity" : "speed" } else if asks(#"\b(?:the |its )?speed\b"#) { goal = "speed" } else if time != nil, asks(#"\b(?:the |its )?height\b"#) { goal = "height" }
        guard !goal.isEmpty, !isFromVertical || goal == "direction" else { return nil }
        // "Its speed when it is 10 m above the ground": on the way up or down, that's the same.
        var level: Expr?
        if goal == "speed", !isVector, time == nil, !isLanding, let m = ask.take(#"\b(?:when |at the (?:instant|moment|point) when |as |at )?(?:it |the (?:ball|stone|particle|golf ball|cricket ball) )?(?:is |reaches |passes |first reaches )?(?:at |to )?(?:a (?:vertical )?height of )?\#(N) m(?: (?:above (?:the )?(?:horizontal )?(?:ground|point of projection|starting point)|high))?\b"#) {
            guard m[0].contains("height") || m[0].contains("above") || m[0].contains("high"), !(hasHeight && !m[0].contains("ground")), let H = PaperText.value(m[1]) else { return nil }
            level = Paper.worked(H - h)
        }
        for part in 0..<2 {
            var one = part == 0 ? story : ask
            one.drop(#"\bprojected\b|\bpoint (?-i:[A-Z])\b|\bhorizontal(?:ly)?\b(?= ¦)"#)
            guard !one.hasNumbersLeft, !one.isLeft(#"\b(?:direction|angle|vertical|horizontal|highest|then|before|half|twice|passes|above|below|bearing|vector|displacement|height|speed|velocity|while|times?|when)\b|[=<>°]|\band (?:the|its|how)\b"#) else { return nil }
            if part == 0 { story = one } else { ask = one }
        }
        guard Paper.size(x) >= 0 else { return nil }
        // (Thrown downwards it never gets higher than where it started, and it has to have somewhere to fall to.)
        if Paper.size(y) < 0 { guard hasHeight, goal != "top", goal != "topTime" else { return nil } }
        func seen(_ e: Expr) -> Expr { Engine.presentNumber(Paper.worked(e), decimals: true).0 }

        /// When it comes down to the ground.
        func flight() -> Expr? {
            if hasHeight {
                guard y == .zero else {
                    let t = Paper.worked((y + (y * y + .two * g * h).squareRoot()) / g)
                    lead.append(Step("How long until it lands?", "Use s = ut + ½at² upwards. It ends \(Paper.text(h)) m below where it started. " + gravity, [MathLine(.multiply([.minusOne, n(h)]), .add([.multiply([seen(y), .symbol("t")]), .multiply([.minusOne, .half, n(g), .power(.symbol("t"), .two)])])), result("t", t)]))
                    return t
                }
                let t = Paper.worked((.two * h / g).squareRoot())
                lead.append(Step("How long does it fall?", "Use s = ½gt² downwards: it starts with no speed that way. " + gravity, [MathLine(n(h), .multiply([.half, n(g), .power(.symbol("t"), .two)])), result("t", t)]))
                return t
            }
            // (Nothing says that it lands at the height it started from.)
            guard isFromGround || isLanding || goal == "time" || goal == "range", Paper.size(y) > 0 else { return nil }
            let t = Paper.worked(.two * y / g)
            lead.append(Step("When is it back on the ground?", "Use s = ut + ½at² upwards. Its height is 0 again. " + gravity, [MathLine(.zero, .add([.multiply([seen(y), .symbol("t")]), .multiply([.minusOne, .half, n(g), .power(.symbol("t"), .two)])])), result("t", t)]))
            return t
        }
        switch goal {
        case "across": return lead.isEmpty ? nil : told("horizontal component", x, "m/s", lead, note: nil)
        case "upward":
            guard let time else { return lead.isEmpty ? nil : told("vertical component", y, "m/s", lead) }
            return told("vertical component", y - g * time, "m/s", lead + [Step("Only the upward part changes", "v = u − gt, with up as positive. " + gravity, [MathLine(.symbol("up"), .add([seen(y), .multiply([.minusOne, .multiply([n(g), n(time)])])])), result("up", y - g * time)])])
        case "wall":
            guard let along, hasHeight || Paper.size(y) > 0 else { return nil }
            let t = Paper.worked(along / x), up = Paper.worked(h + y * t - .half * g * t * t)
            // (It's landed before it gets there.)
            guard Paper.size(up) >= 0 else { return nil }
            lead.append(Step("When does it get to the wall?", "Along the ground it goes at a steady speed: time = distance ÷ speed.", [MathLine(.symbol("t"), .multiply([n(along), .power(seen(x), .minusOne)])), result("t", t)]))
            lead.append(Step("How high is it then?", "Use s = ut + ½at² upwards. " + gravity, [MathLine(.symbol("h"), .add((hasHeight ? [n(h)] : []) + [.multiply([seen(y), seen(t)]), .multiply([.minusOne, .half, n(g), .power(seen(t), .two)])])), result("h", up)]))
            return told("height", up, "m", lead)
        case "time":
            guard time == nil, let t = flight() else { return nil }
            return told("time", t, "seconds", lead)
        case "range":
            guard let t = time ?? flight() else { return nil }
            lead.append(Step("Along the ground it goes at a steady speed", "Distance = speed × time.", [MathLine(.symbol("x"), .multiply([seen(x), seen(t)])), result("x", x * t)]))
            return told("horizontal distance", x * t, "m", lead)
        case "top", "topTime":
            guard time == nil, !isLanding, Paper.size(y) > 0 else { return nil }
            if goal == "topTime" { return told("time", y / g, "seconds", lead + [Step("At the top it stops going up", "v = u − gt with v = 0. " + gravity, [MathLine(.zero, .add([seen(y), .multiply([.minusOne, n(g), .symbol("t")])])), result("t", y / g)])]) }
            let rise = Paper.worked(y * y / (.two * g))
            lead.append(Step("At the top it stops going up", "v² = u² − 2gh with v = 0. " + gravity, [MathLine(.zero, .add([.power(seen(y), .two), .multiply([.minusOne, .two, n(g), .symbol("h")])])), result("h", rise)]))
            // (From a cliff, is it above the cliff or the sea? Only what's said.)
            if hasHeight { guard question.has(#"\bheight (?:(?:reached|of the \w+|it reaches) )*above (?:the )?(?:horizontal )?(?:ground|sea)\b"#) else { return nil }; lead.append(Step("Add the height it started from", "The rise is only measured from where it was thrown.", [MathLine(.add([seen(rise), n(h)]), seen(rise + h))])); return told("greatest height", rise + h, "m", lead) }
            return told("greatest height", rise, "m", lead)
        case "height":
            guard let time, !isLanding else { return nil }
            let up = Paper.worked(h + y * time - .half * g * time * time)
            guard Paper.size(up) >= 0 else { return nil }
            return told("height", up, "m", lead + [Step("Use s = ut + ½at² upwards", gravity, [MathLine(.symbol("h"), .add((hasHeight ? [n(h)] : []) + [.multiply([seen(y), n(time)]), .multiply([.minusOne, .half, n(g), .power(n(time), .two)])])), result("h", up)])])
        case "speed" where level != nil:
            guard let level, Paper.size(y * y - .two * g * level) >= 0 else { return nil }
            let across = Paper.worked(x * x), upward = Paper.worked(y * y - .two * g * level), speed = Paper.worked((across + upward).squareRoot())
            lead.append(Step("How fast is it going up or down there?", "v² = u² − 2gh, with u the upward part. " + gravity, [MathLine(.power(.symbol("up"), .two), .add([.power(seen(y), .two), .multiply([.minusOne, .two, n(g), n(level)])]), seen(upward))]))
            lead.append(Step("Put the two parts together", "The part along the ground stays the same. Use Pythagoras.", [MathLine(.symbol("speed"), Expr.add([.power(seen(x), .two), seen(upward)]).squareRoot()), result("speed", speed)]))
            return told("speed", speed, "m/s", lead)
        default:
            guard let t = time ?? (isLanding ? flight() : nil), time == nil || !isLanding else { return nil }
            let down = Paper.worked(y - g * t)
            lead.append(Step("Only the upward part changes", "v = u − gt. The part along the ground stays the same. " + gravity, [MathLine(.symbol("up"), .add([seen(y), .multiply([.minusOne, .multiply([n(g), seen(t)])])])), result("up", down)]))
            if goal == "direction" {
                guard Paper.size(x) > 0, Paper.size(down) != 0 else { return nil }
                let isDown = Paper.size(down) < 0
                guard !isFromVertical || isDown else { return nil }
                let size = isDown ? Paper.worked(-down) : down, turn = atan2(Paper.size(size), Paper.size(x)) * 180 / .pi
                if isFromVertical {
                    return told("angle", .number(.real(90 - turn)), "°", lead + [Step("Find the angle with the vertical", "It's the part along the ground over the part downwards.", [MathLine(.symbol("tan θ"), .multiply([seen(x), .power(seen(size), .minusOne)])), MathLine(.symbol("θ"), Chances.rough(90 - turn), relation: "≈", suffix: "°")])])
                }
                return told("angle", .number(.real(turn)), "°", lead + [Step("Find the angle with the horizontal", "It's going \(isDown ? "down" : "up"), so the angle is \(isDown ? "below" : "above") the horizontal.", [MathLine(.symbol("tan θ"), .multiply([seen(size), .power(seen(x), .minusOne)])), MathLine(.symbol("θ"), Chances.rough(turn), relation: "≈", suffix: "°")])])
            }
            if goal == "velocity" { return Paper.told("velocity", [MathLine(.symbol("(" + Format.text(PlaneVectors.Vector(i: x, j: down).expr) + ")"), suffix: "m/s")], lead, text: input) }
            let speed = Paper.worked((x * x + down * down).squareRoot())
            lead.append(Step("Put the two parts together", "Use Pythagoras.", [MathLine(.symbol("speed"), Expr.add([.power(seen(x), .two), .power(seen(down), .two)]).squareRoot()), result("speed", speed)]))
            return told("speed", speed, "m/s", lead)
        }
    }
}
