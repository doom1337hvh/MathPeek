import Foundation

/// Something hanging still, as papers word it: from two strings with their own letters and angles, or from one string that a horizontal force holds aside.
extension Forces.Parts {
    private func seen(_ value: Expr) -> Expr { Engine.presentNumber(Paper.worked(value), decimals: true).0 }

    /// What's left after the words that only say how it's set up: strings tied to a ceiling, a particle at C, all in one vertical plane.
    private static func tidied(_ given: PaperText) -> PaperText {
        var all = given
        let L = #"(?-i:[A-Z])"#, string = #"(?:strings?|ropes?|cables?|wires?|cords?)"#
        for pattern in [#"\b(?:which (?:is|are) )?(?:in|lie in|lies in|all in) (?:the same |a |one )(?:fixed )?vertical plane\b(?: perpendicular to the \w+)?"#, #"\b(?:the )?points? \#(L)(?: and \#(L))? (?:is|are|being) (?:fixed )?(?:on|at) (?:the same|a) horizontal (?:level|line|ceiling)\b"#,
                        #"\b(?:the )?(?:other )?(?:ends?|points?),? ?(?:\#(L)(?: and \#(L))?,? )?(?:of (?:the|each|both) \#(string) )?(?:is|are) (?:attached|fixed|fastened|tied)(?: to| at)? (?:(?:two |a |the )?(?:fixed )?(?:points?|horizontal ceiling|ceiling|beam|hook)(?: \#(L)(?: and \#(L))?)?|\#(L))(?: (?:on|of|in) (?:a |the )?(?:fixed )?(?:horizontal )?ceiling| on the same horizontal level)?\b"#,
                        #"\b(?:is |are )?(?:attached|fastened|tied|fixed)(?: at \#(L))? to (?:one end|the ends?|an end)(?: \#(L))? of (?:a|one|two|the)(?: (?:light|inextensible|identical|separate)(?: and|,)?)* \#(string)\b(?:,? (?:\#(L)\#(L)|\#(L)(?: and \#(L))?)(?: and \#(L)\#(L))?\b)?"#,
                        #"\bby (?:means of )?(?:a|two|the)(?: (?:light|inextensible|separate)(?: and|,)?)* \#(string)\b(?:,? \#(L)\#(L)(?: and \#(L)\#(L))?\b)?"#, #"\bto (?:a |two |the )?(?:fixed )?(?:points?(?: \#(L)(?: and \#(L))?)?|(?:horizontal )?ceiling)\b(?: (?:on|of|in) (?:a |the )?(?:fixed )?(?:horizontal )?ceiling| on the same horizontal level)?"#,
                        #"\b(?:hangs?|hanging|rests|held|suspended|supported|remains|is|are|it|and|the|a|with|of|so that|in|at rest|(?:in )?equilibrium|both|taut|light|inextensible|particle|(?-i:[PQC]))\b"#] {
            all.drop(pattern)
        }
        return all
    }

    /// What hangs there, by its mass or its weight.
    private func load(_ all: inout PaperText) -> (W: Expr, written: Expr, isMass: Bool)? {
        let kilograms = Self.masses(&all)
        if kilograms.count == 1 { return (Paper.worked(kilograms[0] * g), .multiply([n(kilograms[0]), n(g)]), true) }
        guard kilograms.isEmpty, let m = all.take(#"\b(?:of |has |with |a )*(?:weight|weighing) (?:of |is )?\#(Self.N) N\b"#), let W = PaperText.value(m[1]), Paper.size(W) > 0 else { return nil }
        return (W, n(W), false)
    }

    /// "AC is inclined at 35° to the horizontal and BC at 25°": two strings by their letters, and the tension in one or both.
    func namedStrings() -> Problem? {
        guard goal == "tension", question.has("°"), question.has(#"\b(?:strings|ropes|cables|wires)\b"#), question.has(#"\b(?:hangs?|hanging|suspended|supported|held|equilibrium)\b"#),
              !question.has(#"\b(?:pulley|ring|bead|beam|rod|plank|ladder|horizontal (?:force|string|rope|cable|wire)|(?:string|rope|cable|wire) (?-i:[A-Z]{2}) is horizontal|slope|accelerat\w*|lift|third|three|elastic|friction|rough|smooth|below|breaks?|cut|perpendicular|right angles)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        guard let load = load(&all) else { return nil }
        let S = #"((?-i:[A-Z]{2}))"#, string = #"(?:the )?(?:strings?|ropes?|cables?|wires?)? ?"#, at = #",? ?(?:(?:is|are|makes?|making|inclined|at|an|angles?|of|the) )*"#, from = #"(?:to|with) the (?:downward |upward )?(vertical|horizontal)"#
        var one: (String, Expr), two: (String, Expr), isUpright: Bool
        if let m = all.take(#"\b\#(string)\#(S)\#(at)\#(Self.N)° \#(from),?(?: and| while)? \#(string)\#(S)\#(at)\#(Self.N)°(?: \#(from))?"#), let a = PaperText.value(m[2]), let b = PaperText.value(m[5]) {
            guard m[6].isEmpty || m[6].lowercased() == m[3].lowercased() else { return nil }
            one = (m[1], a); two = (m[4], b); isUpright = m[3].lowercased() == "vertical"
        } else if let m = all.take(#"\b\#(string)\#(S) and \#(string)\#(S)\#(at)(?:\#(from) at )?(?:angles (?:of )?)?\#(Self.N)° and \#(Self.N)°(?: \#(from))?(?: respectively)?"#), let a = PaperText.value(m[4]), let b = PaperText.value(m[5]) {
            let way = (m[3] + m[6]).lowercased()
            guard way == "vertical" || way == "horizontal" else { return nil }
            one = (m[1], a); two = (m[2], b); isUpright = way == "vertical"
        } else { return nil }
        // (Both tied to the same thing, and each from its own end.)
        guard one.0 != two.0, Set(one.0).intersection(Set(two.0)).count == 1, Paper.size(one.1) > 0, Paper.size(one.1) < 90, Paper.size(two.1) > 0, Paper.size(two.1) < 90 else { return nil }
        var asked: [String] = []
        if let m = all.take(#"‖[ ¦]*(?:in |of )?(?:the )?(?:tension )?(?:in )?\#(string)\#(S)(?: and (?:in )?(?:the )?\#(string)\#(S))?(?= ?[.?¦]* ?$)"#) { asked = [m[1], m[2]].filter { !$0.isEmpty } }
        else if all.take(#"‖[ ¦]*(?:in |of )?(?:each(?: of the)?|both(?: of the)?|the)(?: two)? (?:strings?|ropes?|cables?|wires?)(?= ?[.?¦]* ?$)"#) != nil { asked = [one.0, two.0] }
        guard !asked.isEmpty, Set(asked).isSubset(of: [one.0, two.0]), !all.isLeft("°") else { return nil }
        all = Self.tidied(all)
        all.drop(#"\b(?-i:\#(one.0)|\#(two.0))\b|\b(?:strings?|ropes?|cables?|wires?|attached|two)\b"#)
        guard Self.isDone(all), !all.isLeft(#"(?-i:\b[A-Z]{2}\b)"#) else { return nil }
        let up = isUpright ? "cos" : "sin", across = isUpright ? "sin" : "cos"
        func size(_ f: String, _ angle: Expr) -> Expr { f == "sin" ? .function(.sin, angle) : .function(.cos, angle) }
        func name(_ f: String, _ angle: Expr) -> Expr { .symbol(f + " " + Paper.text(angle) + "°") }
        let a = one.1, b = two.1, bottom = Paper.worked(size(up, a) * size(across, b) + size(up, b) * size(across, a))
        let first = Paper.worked(load.W * size(across, b) / bottom), second = Paper.worked(load.W * size(across, a) / bottom)
        guard Paper.size(first) > 0, Paper.size(second) > 0 else { return nil }
        let T1 = "T₁", T2 = "T₂"
        let steps = [Step("Balance the forces across", "T₁ is the tension in \(one.0) and T₂ the tension in \(two.0).", [MathLine(.multiply([.symbol(T1), name(across, a)]), .multiply([.symbol(T2), name(across, b)]))]),
                     Step("Balance the forces up and down", "Together they hold up the weight. " + (load.isMass ? gravity : ""), [MathLine(.add([.multiply([.symbol(T1), name(up, a)]), .multiply([.symbol(T2), name(up, b)])]), load.written)]),
                     Step("Solve the two together", "", [result(T1, first), result(T2, second)])]
        if asked.count == 1 { return told("tension in \(asked[0])", asked[0] == one.0 ? first : second, "N", steps) }
        return Paper.told("tension in each", [result("tension in \(one.0)", first), result("tension in \(two.0)", second)].map { var line = $0; line.suffix = "N"; return line }, steps, text: input)
    }

    /// Held aside by a horizontal force with its string at an angle: across, the force is the tension's part; up, the tension holds the weight.
    func heldAside() -> Problem? {
        guard ["tension", "force", "weight", "mass"].contains(goal), question.has(#"\bhorizontal force\b"#), question.has(#"\b(?:string|rope|cable|wire)\b"#), question.has("°"), question.has(#"\b(?:equilibrium|at rest|rests)\b"#),
              !question.has(#"\b(?:pulley|ring|bead|beam|rod|plank|ladder|slope|inclined plane|rough|smooth|friction|accelerat\w*|two|both|strings|three|elastic|surface|table|floor|ground|removed|breaks?|cut|least|greatest|perpendicular)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        guard let m = all.take(#"\b(?:with |and |so that )*(?:the |its )?(?:string|rope|cable|wire)?(?: (?-i:[A-Z]{2}))? ?(?:(?:is|makes|making|inclined|at|an|angle|of|then) )*\#(Self.N)° (?:to|with) the (?:downward |upward )?(vertical|horizontal)\b"#), let said = PaperText.value(m[1]), Paper.size(said) > 0, Paper.size(said) < 90, !all.isLeft("°") else { return nil }
        let isUpright = m[2].lowercased() == "vertical", up = isUpright ? "cos" : "sin", across = isUpright ? "sin" : "cos"
        func size(_ f: String) -> Expr { f == "sin" ? .function(.sin, said) : .function(.cos, said) }
        func name(_ f: String) -> Expr { .symbol(f + " " + Paper.text(said) + "°") }
        var push: Expr?, pull: Expr?
        if let m = all.take(#"\b(?:a |the )?(?:constant )?horizontal force(?: of)?(?: magnitude)? \#(Self.N) N\b"#) { push = PaperText.value(m[1]) }
        if let m = all.take(#"\b(?:the )?tension in the (?:string|rope|cable|wire) (?:is|of) \#(Self.N) N\b"#) { pull = PaperText.value(m[1]) }
        let load = load(&all)
        guard [push != nil, pull != nil, load != nil].filter({ $0 }).count == 1, !(goal == "tension" && pull != nil), !(goal == "force" && push != nil), !(["weight", "mass"].contains(goal) && load != nil) else { return nil }
        all.drop(#"\b(?:by |under the action of )?(?:a |the )?horizontal force\b(?: (?:is |which is )?(?:applied to|acting on|acts on) (?:it|the \w+|(?-i:[A-Z])))?"#)
        all.drop(#"\b(?:is |which is )?(?:applied to|acting on|acts on) (?:it|the \w+|(?-i:[A-Z]))\b|\bin the (?:string|rope|cable|wire)\b|\b(?:string|rope|cable|wire) is taut\b|\bholds\b"#)
        all = Self.tidied(all)
        all.drop(#"\b(?:strings?|ropes?|cables?|wires?|ends?|one|other|fixed|attached|pulled|aside|to one side)\b"#)
        guard Self.isDone(all) else { return nil }
        let T: Expr, F: Expr, W: Expr, symbolT = Expr.symbol("T"), symbolF = Expr.symbol("F")
        var steps: [Step] = []
        if let load {
            W = load.W; T = Paper.worked(W / size(up)); F = Paper.worked(T * size(across))
            steps.append(Step("Balance the forces up and down", "Only the string holds it up. " + (load.isMass ? gravity : ""), [MathLine(.multiply([symbolT, name(up)]), load.written), result("T", T)]))
            if goal == "force" { steps.append(Step("Balance the forces across", "The force is equal to the part of the tension that's across.", [MathLine(symbolF, .multiply([seen(T), name(across)])), result("F", F)])) }
        } else {
            if let push { F = push; T = Paper.worked(push / size(across)); steps.append(Step("Balance the forces across", "The force is equal to the part of the tension that's across.", [MathLine(.multiply([symbolT, name(across)]), n(push)), result("T", T)])) }
            else if let pull { T = pull; F = Paper.worked(pull * size(across)); if goal == "force" { steps.append(Step("Balance the forces across", "The force is equal to the part of the tension that's across.", [MathLine(symbolF, .multiply([n(pull), name(across)])), result("F", F)])) } }
            else { return nil }
            W = Paper.worked(T * size(up))
            if goal == "weight" || goal == "mass" { steps.append(Step("Balance the forces up and down", "Only the string holds it up.", [MathLine(.symbol("W"), .multiply([seen(T), name(up)])), result("W", W)])) }
        }
        switch goal {
        case "tension": return told("tension", T, "N", steps)
        case "force": return told("horizontal force", F, "N", steps)
        case "weight": return told("weight", W, "N", steps)
        default:
            let m = Paper.worked(W / g)
            return told("mass", m, "kg", steps + [Step("Divide the weight by g", gravity, [MathLine(.symbol("m"), .multiply([seen(W), .power(n(g), .minusOne)])), result("m", m)])])
        }
    }

    /// Someone or something on the floor of a lift, and the push of the floor on it: that alone gives the lift's acceleration, whatever's said of the cable.
    func fromTheFloor() -> Problem? {
        guard goal == "acceleration", question.has(#"\blift\b"#), question.has(#"\breaction\b"#), !question.has(#"\b(?:pulley|plane|slope|two (?:crates|boxes|people|men|women|blocks)|on top of|respectively)\b"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        guard let m = all.take(#"\b(?:a|the|an) (man|woman|person|boy|girl|student|crate|box|block|parcel|package|case|load|passenger|child) (?:of |has |with |whose )?(?:a )?mass (?:of |is )?\#(Self.N) kg\b"#), let mass = PaperText.value(m[2]), Paper.size(mass) > 0,
              let push = all.take(#"\b(?:a |the )?(?:constant )?(?:normal )?reaction(?: force)?(?: (?:on|of|from|by|exerted|acting|between|the|and|floor|lift|\#(m[1])))*(?: (?:is|of))?(?: magnitude)? \#(Self.N) N(?: (?:from|on|by) the (?:floor(?: of the lift)?|lift|\#(m[1])))?(?! ?[a-z]*m\b)"#), let R = PaperText.value(push[1]) else { return nil }
        // What's said of the lift itself is for its cable.
        all.drop(#"\b(?:a |the )?lift(?: has(?: a)?| of| with(?: a)?)? mass (?:of |is )?\#(Self.N) kg\b|\b(?:a |the )?(?:constant )?(?:upwards? |downwards? )?resistance(?: to (?:the |its )?motion)?(?: of| is)?(?: magnitude)? \#(Self.N) N(?: on the lift)?\b|\b(?:a |the )?tension in the cable (?:is|of) \#(Self.N) N\b"#)
        guard !all.hasNumbersLeft, !all.isLeft(#"\b(?:masses|weight|another|other|each|both|constant speed|after|then|stops?|deceleration)\b|=|°"#) else { return nil }
        let a = Paper.worked((R - mass * g) / mass)
        guard abs(Paper.size(a)) > 1e-9 else { return nil }
        let isDown = Paper.size(a) < 0, size = isDown ? Paper.worked(-a) : a
        // (Which way it's said to speed up has to agree.)
        if question.has(#"\b(?:descend\w*|lowered|downwards?|goes down|moving down)\b(?! resist)"#), !isDown { return nil }
        if question.has(#"\b(?:ascend\w*|raised|rises)\b"#), isDown { return nil }
        return told("acceleration", size, "m/s²", [
            Step("Look at the \(m[1]) by itself", "The floor pushes up on the \(m[1]) with \(Paper.text(R))N and the weight acts down. " + gravity, [MathLine(isDown ? .add([.multiply([n(mass), n(g)]), minus(n(R))]) : .add([n(R), minus(.multiply([n(mass), n(g)]))]), .multiply([n(mass), .symbol("a")])), result("a", size)])], note: isDown ? "It's downwards." : "It's upwards.")
    }
}

/// Forces said in a longer way than the rules read: a scale pan carrying a brick is a lift with someone in it, "the greatest value of P for which it stays at rest"
/// is the most it can be pushed. Put the plain way, the same rules answer it, or they don't.
enum ForceWords {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 900, input.range(of: #"\bscale pan\b|\bcage\b|\bbasket\b|\bplatform\b|\b(?:lifts|raises|hoists|lowers) (?:a|the)\b|\b(?:lowered|raised|lifted)\b|(?:greatest|maximum|largest) (?:possible )?(?:value of [A-Z]\b|(?:horizontal )?force for which\b)|\bmodelled as\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        var text = PaperText(input).text
        func swap(_ pattern: String, _ with: String) { text = text.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive]) }
        // (Light strings and particles are what the rules take them for.)
        swap(#"(?<=[.;] )(?:The|Both|Each)[^.;\d]{2,50}? (?:is|are) (?:to be )?modelled as (?:a |two )?(?:light(?: and)? inextensible strings?|light strings?|light rods?|particles?)(?: and the [a-z]+ as (?:a )?(?:light(?: and)? inextensible strings?|light strings?|particles?))? ?\."#, "")
        // "A crane lifts a crate of mass 400 kg with acceleration 0.7 mpss."
        swap(#"\b(?:A|The) (?:crane|helicopter|winch|motor|machine) (?:lifts|raises|hoists) (a|the) ([^.;¦]{2,40}?)(?: vertically)?(?: upwards?)? (?=(?:with|at) )"#, "$1 $2 is raised by a cable ")
        swap(#"\b(?:A|The) (?:crane|helicopter|winch|motor|machine) lowers (a|the) ([^.;¦]{2,40}?)(?: vertically)?(?: downwards?)? (?=(?:with|at) )"#, "$1 $2 is lowered by a cable ")
        swap(#"\b(is|are) (?:being )?(raised|lifted|lowered) (?:vertically )?(?:by|on|using) (?:a|the) (?:vertical )?(?:cable|rope|chain)(?: ?\. (?:It|The \w+) has| with|,)? (?:an? )?(?:constant )?(deceleration|retardation) (?:of )?(?=\d)"#, "$1 moving on a cable $2 with $3 ")
        swap(#"\bon a cable lowered with"#, "downwards on a vertical cable with")
        swap(#"\bon a cable (?:raised|lifted) with"#, "upwards on a vertical cable with")
        let pan = #"(?:scale pan|cage|basket|platform)"#
        if text.range(of: #"\b\#(pan)\b"#, options: [.regularExpression, .caseInsensitive]) != nil, text.range(of: #"\blift\b|\bpulley\b"#, options: [.regularExpression, .caseInsensitive]) == nil {
            swap(#"(?:^|(?<=[.;] ))A (?:light )?(?:vertical )?(?:rope|cable|string|chain)(?: (?-i:[A-Z]{2}))? (?:has its end (?-i:[A-Z]) |is )attached to (?:the top of )?(?:a|the) \#(pan) ?\."#, "")
            swap(#"\bforce exerted (?:on the \#(pan) by the ([a-z]+)|by the ([a-z]+) on the \#(pan)|on the ([a-z]+) by the \#(pan)|by the \#(pan) on the ([a-z]+))"#, "normal reaction between the $1$2$3$4 and the lift")
            swap(#"\b\#(pan)\b"#, "lift")
            swap(#"\b(?:using|by means of|by) (?:the |a )(?:vertical )?(rope|cable|string|chain)(?: (?-i:[A-Z]{2}))?\b"#, "by a cable")
            swap(#"\btension in the (?:rope|string|chain|cable)(?: (?-i:[A-Z]{2}))?\b"#, "tension in the cable")
            swap(#"\b(?:is )?(raised|lowered) (?:vertically )?(?:upwards? |downwards? )?with "#, "is $1 with ")
        }
        swap(#"\b(?:A|The) (?:constant )?horizontal force(?: of)?(?: magnitude)? (?-i:([A-Z])) N (?:is applied to|acts on) (?:it|the [a-z]+|(?-i:[A-Z])) ?\.([^?]*?)\b(?:greatest|maximum|largest)(?: possible)? value of (?-i:\1) (?:for which|such that|if) (?:it|the ([a-z]+)|(?-i:[A-Z])) (?:stays|remains|is|is to remain) (?:at rest|in equilibrium|stationary)"#, "$2greatest horizontal force that can be applied without the object moving")
        swap(#"\b(?:A|The) (?:constant )?horizontal force (?:is applied to|acts on) (?:it|the [a-z]+|(?-i:[A-Z])) ?\.(?=[^?]*\b(?:greatest|maximum|largest) (?:possible )?(?:horizontal )?force)"#, "")
        swap(#"\b(greatest|maximum|largest) (?:possible )?(?:size of the |magnitude of the )?(?:horizontal )?force for which (?:it|the [a-z]+|(?-i:[A-Z])) (?:stays|remains|is) (?:at rest|in equilibrium|stationary)"#, "greatest horizontal force that can be applied without the object moving")
        guard text != PaperText(input).text, var problem = Forces.problem(text) else { return nil }
        problem.text = input
        return problem
    }
}
