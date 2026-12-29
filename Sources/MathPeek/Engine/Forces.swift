import Foundation

/// Forces told in words: F = ma with a driving force and a resistance, lifts, weight, a pulley, a car and its trailer,
/// components and resultants, slopes and friction, momentum. The masses, forces, angles and accelerations are taken out as they're
/// understood, with the words that go with them; if a number or a word that matters in mechanics is left, there's no answer.
enum Forces {
    static func problem(_ input: String) -> Problem? {
        let lower = input.lowercased()
        guard ["force", "mass", "kg", "weigh", " n ", "inclined", "component", "displacement", "momentum", "resultant", "slope", "plane", "ladder"].contains(where: { lower.contains($0) }), lower.contains(where: \.isNumber), input.count <= 900 else { return nil }
        let question = PaperText(input)
        guard !question.has(PaperText.argued), !question.has(#"(?<![A-Za-z])[2-9]?[ij]\b(?= ?[-+.)]|$)|[Σ∫]|\bper ?cent\b|%|£"#) else { return nil }
        if let found = towedResistance(question, input) { return found }
        guard let parts = Parts(question, input) else { return nil }
        for kind in [parts.towing, parts.leaning, parts.heldLevel, parts.overTheEdge, parts.onThePulley, parts.pulleyLanding, parts.pulley, parts.betweenStrings, parts.pushedTwoWays, parts.pulledSteadily, parts.onAPlane, parts.heldOnAPlane, parts.alongASlope, parts.drivenOnAHill, parts.lift, parts.falling, parts.friction, parts.pushedDown, parts.pulledOnSmooth, parts.component, parts.resultant, parts.weight, parts.momentum, parts.newton, parts.afterwards, parts.stopping, parts.risingOrSteady, parts.pushedAcross, parts.pulledOnRough, parts.roughnessFromMotion, parts.namedStrings, parts.heldAside, parts.fromTheFloor] {
            if let problem = kind() { return problem }
        }
        return nil
    }

    /// What was asked, and what was said before it.
    struct Parts {
        let question: PaperText, input: String
        var story: PaperText, ask: PaperText
        var g = Expr.number(.exact(Rational.make(49, 5)!)), isUsual = true
        /// The thing asked for, by the words it starts with.
        var goal = ""

        static let N = PaperText.number

        init?(_ question: PaperText, _ input: String) {
            self.question = question
            self.input = input
            var text = question
            text.rest = text.rest.replacingOccurrences(of: PaperText.forms, with: " ", options: [.regularExpression, .caseInsensitive])
            if let m = text.take(#"[(\[]?(?:,? ?\b(?:take|taking|use|using|assume|assuming|where|with|let|and) )?(?:the )?(?:value of )?(?:acceleration due to gravity|acceleration of free[- ]fall|gravitational field strength|gravity|(?-i:\bg))(?:,? ?(?-i:g),?)? ?(?:=|to be|as|is|of) ?(\d+(?:\.\d+)?) ?(?:mpss|N/kg|N kg\^-1)?(?! ?s\b)[)\]]?"#) {
                guard let said = PaperText.value(m[1]), (1...30).contains(Paper.size(said)) else { return nil }
                g = said; isUsual = false
                text.drop(#"\bon (?:the )?(?:surface of (?:the )?)?(?:moon|mars|earth|jupiter|venus|planet)\b"#)
            }
            text.drop(#"\b(?:air resistance (?:can be|is|may be) (?:ignored|neglected|negligible)|(?:ignore|ignoring|neglect|neglecting) (?:any |the )?(?:air )?(?:resistance|resistances|friction)|there (?:is|are) no (?:air )?(?:resistances?|friction)(?: forces?)?(?: to motion)?|no (?:other )?(?:resistances?|resistive forces?)(?: to motion)?|modelled as a (?:particle|uniform rod)|light(?: and)? inextensible|inextensible)\b"#)
            guard let start = text.rest.range(of: #"(?:^|(?<=[.?!¦,;:] )|(?<=\band ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
            var asked = PaperText.piece(String(text.rest[start.lowerBound...]))
            story = PaperText.piece(String(text.rest[..<start.lowerBound]))
            guard asked.take("^ ?" + PaperText.asking) != nil, !asked.isLeft(#"[.?;,] (?:and |hence |then )?"# + PaperText.asking), !asked.isLeft(#"\band (?:hence )?"# + PaperText.asking) else { return nil }
            asked.drop(#"^[ ¦]*(?:is|are|will be|was)\b"#)
            asked.rest = asked.rest.replacingOccurrences(of: #"^[ ¦]*(?:the |its |his |her |their |a |an )?(?:magnitude|size|value) of "#, with: " ", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #"^[ ¦]*(?:the |its |his |her |their |an? )?"#, with: "", options: [.regularExpression, .caseInsensitive])
            ask = asked
            for (name, pattern) in Self.goals where goal.isEmpty {
                if ask.take("^(?:" + pattern + #")(?![\w-])"#) != nil { goal = name }
            }
            guard !goal.isEmpty else { return nil }
            // (Two things asked for at once are two answers.)
            guard !ask.isLeft(#"\band (?:also )?(?:the |its )(?:magnitude |size )?(?:of the )?(?:"# + Self.goals.filter { $0.name != "force" }.map(\.pattern).joined(separator: "|") + #"|direction|angle|force)\b"#) else { return nil }
        }

        static let goals: [(name: String, pattern: String)] = [
            ("components", #"horizontal and (?:the )?vertical components"#),
            ("across", #"horizontal component"#), ("up", #"vertical component"#),
            ("weightDown", #"component of (?:its|the)(?: \w+'s)? weight(?: of the \w+)? (?:acting )?(?:down|parallel to|along)|component,? (?:down|parallel to|along) the (?:slope|plane),? of (?:its|the) weight"#),
            ("weightInto", #"component of (?:its|the)(?: \w+'s)? weight(?: of the \w+)? (?:acting )?(?:perpendicular|at right angles|normal) to"#),
            ("coefficient", #"(?:(?:least|smallest|minimum)(?: possible)? (?:value (?:of|for) )?(?:the )?)?(?:coefficient of (?:static )?friction|(?-i:μ))"#),
            ("mostFriction", #"(?:maximum|greatest|largest|limiting)(?: possible)?(?: value of)? (?:the )?(?:frictional force|friction|force of friction)"#),
            ("friction", #"frictional force|friction(?:al)?(?: force)?|force of friction"#),
            ("onPulley", #"(?:resultant )?force (?:that )?(?:(?:is )?(?:exerted|acting) )?(?:(?:by|that) the string )?(?:exerts )?(?:on|acting on|exerted on) the pulley(?: by the string)?"#),
            ("reaction", #"(?:normal )?(?:contact force|reaction(?: force)?)|normal force|force (?:exerted|that)(?: by)? (?:the )?(?:floor|lift|floor of the lift)|force(?= (?:exerted )?(?:by|on|at|from|of) the (?:wall|ground|ladder)\b)"#),
            ("tension", #"tensions?"#), ("driving", #"(?:driving|tractive|forward|engine'?s?|propulsive) (?:force|thrust)|thrust"#), ("braking", #"(?:constant |average )?braking force"#),
            ("resistance", #"(?:total |constant |average )?(?:resistance|resistances|resistive force|resisting force|drag|air resistance)(?: to (?:its |the )?motion| force| of the (?:water|air|liquid|oil))?"#),
            ("bearing", #"(?:bearing|direction,? as a bearing,?)(?: of (?:the |its )?(?:resultant|displacement|velocity)(?: force| velocity| speed| displacement)?)?"#),
            ("resultant", #"resultant(?: force| speed| velocity| displacement| of (?:the|these)(?: two)?(?: forces)?)?|(?:net|overall|unbalanced) force"#),
            ("displacement", #"displacement|distance (?:of the \w+ )?from (?:its |the )?(?:start(?:ing point)?|port|harbour)"#),
            ("deceleration", #"deceleration|retardation"#), ("acceleration", #"(?:initial |constant |common )?acceleration"#), ("weight", #"weight"#), ("mass", #"mass"#), ("momentum", #"momentum"#),
            ("distance", #"(?:total )?distance (?:(?:that )?(?:it|the \w+|(?-i:[A-Z])) )?(?:slides|travels|moves|travelled|moved|fallen|falls)(?: (?:up|down) the (?:plane|slope|ramp))?|how far (?:up|down|along) the (?:plane|slope|ramp)(?: does)?(?: (?:it|the \w+|(?-i:[A-Z])))?(?: (?:slides?|travels?|moves?|goes?|go))?|(?:how )?far (?:(?:does|did|will) )?(?:it|the \w+|(?-i:[A-Z])) (?:travels?|slides?|moves?|goes|go|travelled|moved)|(?:total )?distance (?:needed|taken|it takes|required)(?= to (?:stop|come to rest))"#),
            ("time", #"time(?: taken| it takes)?(?=[^.]*(?:slid|rest|reach|travel|mov|bottom|foot|fall|descend|cover))|time(?: (?:taken|it takes))?(?=[^.]*\bstop)|time taken(?= ?[.?]? ?$)|(?:how )?long (?:(?:does|did|will) )?(?:it|the \w+) (?:takes?|took)(?= to (?:stop|come to rest))|(?:how )?long (?:does |did |will )?it (?:takes?|took)(?= (?:for |before )?(?:it|the \w+|(?-i:[A-Z]))(?: to| comes?| stops?))"#),
            ("speed", #"(?:final )?(?:speed|velocity)"#), ("least", #"(?:least|minimum|smallest|greatest|maximum|largest) (?:possible )?(?:horizontal )?force"#), ("force", #"(?:horizontal |constant |average )*force"#),
        ]

        // MARK: Taking amounts out

        /// Every mass: "of mass 5 kg", "a 1200 kg car", "5 kg and 3 kg".
        static func masses(_ text: inout PaperText) -> [Expr] {
            text.takeAll(#"\b(?:(?:has |have |with |of |and )?(?:a )?(?:total )?mass(?:es)? (?:of |is |are |= ?|m ?= ?)?)?\#(N) kg\b"#).compactMap { PaperText.value($0[1]) }
        }
        /// What was put into kilograms, newtons, metres and seconds as the question was read: 150 tonnes is 150000 kg.
        func changed() -> [Step] {
            Science.unitSteps(ScienceReading.matches(#"(?<![\w.])(\d+(?:\.\d+)?) ?(tonnes?|kN|km|cm|kilomet(?:re|er)s?|centimet(?:re|er)s?|minutes?|mins?|grams?)(?![\w^/])"#, input).compactMap { found in
                guard let value = Double(found[1]), let have = Science.Question.measure(found[2]), let want = ["kg", "N", "m", "s"].map({ Measure($0) }).first(where: have.isLike) else { return nil }
                return "\(found[1]) \(have.name) is \(Science.shown(ScienceReading.tidy(value * have.size))) \(want.name)."
            })
        }
        /// An angle to something, or one given by its tangent: how it's written, and its sine and cosine.
        struct Angle { var text: String, sine: Expr, cosine: Expr }
        static func angle(_ text: inout PaperText) -> Angle? {
            if let m = text.take(#"\b(?:an angle |angle )?(?:of )?([αθβ])(?: to the horizontal)?,? (?:where|and|with|such that) (sin|cos|tan) ?\1 ?= ?(\d+)(?:/(\d+))?(?!\d|\.\d)"#), let top = Rational.parse(m[3]), let bottom = Rational.parse(m[4].isEmpty ? "1" : m[4]) {
                let a = Expr.number(.exact(top)), b = Expr.number(.exact(bottom))
                let third = Paper.worked((m[2] == "tan" ? a * a + b * b : b * b - a * a).squareRoot())
                guard Paper.size(third) > 0 else { return nil }
                switch m[2] {
                case "sin": return Angle(text: m[1], sine: Paper.worked(a / b), cosine: Paper.worked(third / b))
                case "cos": return Angle(text: m[1], sine: Paper.worked(third / b), cosine: Paper.worked(a / b))
                default: return Angle(text: m[1], sine: Paper.worked(a / third), cosine: Paper.worked(b / third))
                }
            }
            guard let m = text.take(#"\b(?:at |of |inclined )*(?:an angle )?(?:of )?\#(N)°"#), let size = PaperText.value(m[1]), Paper.size(size) > 0, Paper.size(size) < 90 else { return nil }
            return Angle(text: Paper.text(size) + "°", sine: .function(.sin, size), cosine: .function(.cos, size))
        }

        /// Words that say something about the forces or the motion. One left over means that it wasn't all understood.
        static let matters = #"\b(?:rough|smooth|coefficient|frict\w*|inclin\w*|slopes?|hill|planes?|ramp|angles?|vertical\w*|horizontal\w*|upwards?|downwards?|up|down|above|below|trailer|caravan|truck|engine|carriages?|tow\w*|pulley|strings?|ropes?|cables?|rod|lift|elevator|connected|attached|joined|two|both|each|another|other|second (?!s\b)|third|half|twice|double|triple|times|power|work|energy|impulse|collid\w*|collision|moment\w*|constant (?:speed|velocity)|steady|equilibrium|rest|stationary|limiting|point of|about to|just|resist\w*|driv\w*|brak\w*|thrust|weigh\w*|react\w*|tension|forces?|accelerat\w*|decelerat\w*|retard\w*|slow\w*|stops?|stopped|halt|initial\w*|final\w*|then|after|before|suddenly|breaks?|removed|increas\w*|decreas\w*|reduc\w*|maximum|greatest|minimum|least|per|extra|additional|opposite|direction|perpendicular|parallel|north\w*|south\w*|east\w*|west\w*|water|parachut\w*|hinge\w*|pivot|supports?|variable|varies|graph|moon|mars|planet|table|hang\w*|mass(?:es)?|density|volume|spring|elastic)\b|°|[=<>≤≥αθβμ]"#

        static func isDone(_ parts: PaperText...) -> Bool { parts.allSatisfy { !$0.hasNumbersLeft && !$0.isLeft(matters) } }

        // MARK: Writing it down

        var gravity: String { isUsual ? "Using g = 9.8 m/s²." : "Using g = \(Paper.text(g)) m/s²." }
        func n(_ value: Expr) -> Expr { Paper.shown(value) }
        func result(_ name: String, _ value: Expr) -> MathLine {
            let value = Paper.worked(value)
            return MathLine(.symbol(name), Engine.presentNumber(value, decimals: true).0, relation: value.number?.rational == nil ? "≈" : "=")
        }
        func told(_ name: String, _ value: Expr, _ unit: String?, _ steps: [Step], note: String? = nil) -> Problem? {
            var value = Paper.worked(value), unit = unit, steps = steps
            guard Paper.size(value).isFinite else { return nil }
            // "What is its mass in grams?": the answer's in kilograms until now.
            if let wanted = Measure.asked(in: input), let have = unit.flatMap(Science.Question.measure), wanted != have, wanted.name != have.name {
                guard wanted.isLike(have) else { return nil }
                let ratio = have.size / wanted.size, isMore = ratio >= 1
                guard let factor = PaperText.value(Science.shown(ScienceReading.tidy(isMore ? ratio : 1 / ratio))) else { return nil }
                if abs(ratio - 1) > 1e-12 {
                    value = Paper.worked(isMore ? value * factor : value / factor)
                    steps.append(Step("Give it in \(wanted.name)", isMore ? "1 \(have.name) is \(Paper.text(factor)) \(wanted.name), so multiply by \(Paper.text(factor))." : "1 \(wanted.name) is \(Paper.text(factor)) \(have.name), so divide by \(Paper.text(factor)).", [MathLine(Engine.presentNumber(value, decimals: true).0, suffix: wanted.name)]))
                }
                unit = wanted.name
            }
            return Paper.told(name, value, unit: unit, decimals: true, note: note, steps, text: input)
        }
        func minus(_ e: Expr) -> Expr { .multiply([.minusOne, e]) }

        // MARK: F = ma

        /// One thing, pushed or slowed along a line.
        func newton() -> Problem? {
            var story = story, ask = ask
            guard question.has(#"\bforces?\b|\bresist|\bthrust\b"#), ["acceleration", "deceleration", "mass", "force", "resultant", "driving", "braking", "resistance"].contains(goal) else { return nil }
            // Up or down, its weight is one of the forces: only the resultant itself can do without it.
            if question.has(#"\b(?:falls?|falling|fell|dropped|drops|sinks?|sinking|rises?|rising|thrown|descend\w*|ascend\w*|climb\w*|hover\w*|hang\w*|hung|suspended|balloon|helicopter|rocket|parachut\w*|skydiver|take-?off|lifted|lifts|crane)\b"#) { guard question.has(#"\b(?:resultant|net|overall|unbalanced) force\b"#) else { return nil } }
            // Everything said, the instruction's own words too ("the force needed to give a 1200 kg car an acceleration of 1.5 mpss").
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            story.rest = ""; ask.rest = ""
            var lead: [Step] = []
            if question.has(#"\d ?kmph\b"#) { guard let step = StraightLine.inMetres(&all) else { return nil }; lead = [step] }
            all.drop(#"\b(?:using )?(?-i:F) ?= ?(?-i:ma)\b"#)
            all.rest = all.rest.replacingOccurrences(of: #"\b(?:the |its )?brakes (?:are|were) applied,? and (?:it |the \w+ )(?:comes to rest|stops|comes to a stop) (?=in |after |over )"#, with: "it is brought to rest ", options: [.regularExpression, .caseInsensitive])
            all.drop(#"\bby (?:a |the |its )?(?:constant |uniform |steady )*(?:braking |resistive |retarding )?force\b(?! (?:of|is))|\bby (?:its|the) brakes\b|\b(?:the )?(?:size|magnitude) of\b"#)
            all.rest = all.rest.replacingOccurrences(of: #"\b(?:when |and )?(?:the |its )?brakes (?:are|were) applied,? (?:and )?(?:bringing|which bring|this brings|it is brought|it comes|and it comes) (?:it |the \w+ )?(?:uniformly )?to rest\b"#, with: "and is brought to rest", options: [.regularExpression, .caseInsensitive])
            all.drop(#"\b(?:on|along|over|across) (?:a )?(?:straight,? |smooth,? |level,? |horizontal,? )*(?:road|track|surface|table|plane|floor|ground|path)\b|\b(?:needed|required) to\b|\bacting (?:on|horizontally)\b"#)
            let N = Self.N
            var forward: Expr?, back: Expr?, whole: Expr?
            func amount(_ m: [String]?) -> Expr? { m.flatMap { PaperText.value($0[1]) } }
            let isSteady = all.take(#"\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: of \#(N) mps)?\b"#) != nil
            forward = amount(all.take(#"\b(?:driving|tractive|forward|propulsive|engine'?s?) (?:force|thrust)(?: (?:of|from) (?:the|its) (?:\w+))?(?: (?:of|is|=|provides|exerts))? ?\#(N) N\b"#) ?? all.take(#"\bthrust (?:of |is |= ?)?\#(N) N\b"#))
            back = amount(all.take(#"\b(?:total |constant |average )?(?:resistances?|resistive forces?|resisting forces?|frictional force|friction|air resistance|drag|braking force)(?: (?:to|forces?|opposing) (?:its |the |to )?(?:motion)?)?(?: acting on (?:it|the \w+))?(?: (?:of|is|are|=|totalling|total|totals|equal to))* ?\#(N) N\b"#))
            whole = amount(all.take(#"\b(?:resultant|net|overall|unbalanced) force (?:acting )?(?:on (?:it|the \w+) )?(?:of |is |= ?)?\#(N) N\b"#))
            if forward == nil, whole == nil, let m = all.take(#"\b(?:(?:single |constant |horizontal |forward )*force (?:of |is |= ?)?(?:magnitude )?)\#(N) N\b|\b\#(N) N force\b"#) { forward = PaperText.value(m[1].isEmpty ? m[2] : m[1]) }
            let kilograms = Self.masses(&all)
            guard kilograms.count == (goal == "mass" ? 0 : 1) || (goal == "resultant" && kilograms.isEmpty) else { return nil }
            var stage = StraightLine.Stage()
            guard StraightLine.read(&all, &stage) else { return nil }
            all.drop(#"\buniformly\b|\bconstantly\b|\bdistance\b"#)
            all.drop(#"\b(?:constant|uniform|an|its) (?:acceleration|deceleration)\b|\b(?:causes|produces|gives|has|with) (?:an )?acceleration\b|\b(?:slowed|slowing) down\b|\baccelerat\w+(?= *¦)|\bbrakes?\b(?= *¦)|\bbraking\b(?= *¦)|\bapplies (?:the|its) brakes\b|\b(?:the|its) engine(?: of the \w+)?(?: (?:produces|exerts|provides|gives|has))? ?"#)
            if isSteady { stage.a = .zero }
            guard Self.isDone(all) else { return nil }
            var steps = changed() + lead
            var a = stage.a
            if a == nil, stage.known == 3 {
                guard let found = stage.finding("a") else { return nil }
                a = found.value
                var known = stage.written("a")
                known.title = "Find the acceleration first"
                known.explanation = "You need it for F = ma. Write down what you know out of s, u, v, a and t, then pick the equation that fits."
                steps += [known] + found.steps
            } else if a != nil, stage.known > (isSteady ? 2 : 1) { return nil }
            let m = kilograms.first
            let D = whole ?? forward, R = whole == nil ? back : nil
            func equation(_ force: [Expr], _ mass: Expr, _ a: Expr) -> MathLine { MathLine(force.count == 1 ? force[0] : .add(force), .multiply([mass, a])) }
            /// The forces along the line, forwards taken as positive.
            func sides() -> [Expr]? {
                switch (D, R) {
                case (let D?, let R?): [n(D), minus(n(R))]
                case (let D?, nil): [n(D)]
                case (nil, let R?): [minus(n(R))]
                default: nil
                }
            }
            let net = D == nil && R == nil ? nil : Paper.worked((D ?? .zero) - (R ?? .zero))
            let why = R != nil && D != nil ? "The resultant force is the driving force less the resistance." : "Force = mass × acceleration. Put in the two you know."
            switch goal {
            case "resultant" where net != nil && D != nil && R != nil && a == nil:
                return told("resultant force", net!, "N", [Step("Take the resistance from the driving force", "They act in opposite directions.", [MathLine(.add([n(D!), minus(n(R!))]), n(net!))])])
            case "acceleration", "deceleration":
                guard a == nil, let net, let m, let sides = sides() else { return nil }
                let value = Paper.worked(net / m), isSlowing = Paper.size(value) < 0
                guard isSlowing == (goal == "deceleration") || goal == "acceleration" && D == nil else { return nil }
                steps.append(Step("Use F = ma", R != nil && D != nil ? why + " Divide it by the mass." : "Force = mass × acceleration, so divide the force by the mass.", [equation(sides, n(m), .symbol("a")), result("a", value)]))
                return told(goal, goal == "deceleration" ? Paper.worked(-value) : value, "m/s²", steps)
            case "mass":
                guard let a, let net, let sides = sides(), Paper.size(a) != 0 else { return nil }
                let value = Paper.worked(net / a)
                guard Paper.size(value) > 0 else { return nil }
                steps.append(Step("Use F = ma", R != nil && D != nil ? why + " Divide it by the acceleration." : "Force = mass × acceleration, so divide the force by the acceleration.", [equation(sides, .symbol("m"), n(a)), result("m", value)]))
                return told("mass", value, "kg", steps)
            default:
                guard let a, let m, whole == nil else { return nil }
                let ma = Paper.worked(m * a)
                switch goal {
                case "force", "resultant":
                    // (A push against a resistance isn't the resultant.)
                    guard D == nil, R == nil || goal == "force" else { return nil }
                    let value = R.map { Paper.worked(ma + $0) } ?? ma, isAgainst = R == nil && Paper.size(value) < 0
                    steps.append(Step("Use F = ma", R == nil ? "Force = mass × acceleration. Put in the two you know." : "The force has to beat the resistance as well.", [equation(R == nil ? [.symbol("F")] : [.symbol("F"), minus(n(R!))], n(m), n(a)), result("F", value)]))
                    if isAgainst { steps[steps.count - 1].explanation = "Multiply the mass by the acceleration. The minus only says the force acts against the motion, so give its size." }
                    return told("force", Paper.size(value) < 0 ? Paper.worked(-value) : value, "N", steps, note: Paper.size(value) < 0 ? "It acts against the motion." : nil)
                case "driving":
                    guard D == nil else { return nil }
                    let value = Paper.worked(ma + (R ?? .zero))
                    guard Paper.size(value) > 0 else { return nil }
                    steps.append(Step("Use F = ma", a == .zero ? "At a constant speed the acceleration is 0, so the forces balance." : (R == nil ? "Force = mass × acceleration. Put in the two you know." : "The resultant force is the driving force less the resistance."), [equation(R == nil ? [.symbol("D")] : [.symbol("D"), minus(n(R!))], n(m), n(a)), result("D", value)]))
                    return told("driving force", value, "N", steps)
                case "resistance":
                    guard R == nil else { return nil }
                    let value = Paper.worked((D ?? .zero) - ma)
                    guard Paper.size(value) > 0 else { return nil }
                    steps.append(Step("Use F = ma", a == .zero ? "At a constant speed the acceleration is 0, so the forces balance." : "The resistance acts against the motion.", [equation(D == nil ? [minus(.symbol("R"))] : [n(D!), minus(.symbol("R"))], n(m), n(a)), result("R", value)]))
                    return told("resistance", value, "N", steps)
                case "braking":
                    guard D == nil, Paper.size(a) < 0 else { return nil }
                    let value = Paper.worked(-ma - (R ?? .zero))
                    guard Paper.size(value) > 0 else { return nil }
                    steps.append(Step("Use F = ma", R == nil ? "The braking force acts against the motion." : "The brakes and the resistance both act against the motion.", [equation(R == nil ? [minus(.symbol("B"))] : [minus(.symbol("B")), minus(n(R!))], n(m), n(a)), result("B", value)]))
                    return told("braking force", value, "N", steps)
                default: return nil
                }
            }
        }

        // MARK: Up and down

        func weight() -> Problem? {
            guard ["weight", "mass"].contains(goal), question.has(#"\bweigh"#) else { return nil }
            var story = story, ask = ask
            if goal == "weight" {
                let all = Self.masses(&story) + Self.masses(&ask)
                guard all.count == 1, Self.isDone(story, ask) else { return nil }
                return told("weight", all[0] * g, "N", [Step("Multiply the mass by g", "Weight = mass × g. " + gravity, [MathLine(.symbol("W"), .multiply([n(all[0]), n(g)])), result("W", all[0] * g)])])
            }
            guard let m = story.take(#"\bweigh(?:t|s) (?:of |is |= ?)?\#(Self.N) N\b"#) ?? ask.take(#"\bweigh(?:t|s|ing) (?:of |is |= ?)?\#(Self.N) N\b"#), let W = PaperText.value(m[1]), Self.isDone(story, ask) else { return nil }
            return told("mass", W / g, "kg", [Step("Divide the weight by g", "Weight = mass × g, so turn it round. " + gravity, [MathLine(.symbol("m"), .multiply([n(W), .power(n(g), .minusOne)])), result("m", W / g)])])
        }

        /// A lift, or something raised by a cable.
        func lift() -> Problem? {
            guard ["tension", "reaction", "acceleration", "force"].contains(goal), question.has(#"\b(?:lift|elevator)\b|\b(?:suspended|hangs|hanging)\b|\b(?:lifted|raised|lowered) (?:vertically )?by\b|\bcrane\b|\bvertical(?:ly)?\b[^.]*\b(?:cable|rope|string|chain)\b|\b(?:cable|rope|string|chain)\b[^.]*\bvertical"#), !question.has(#"\b(?:pulley|plane|slope|rod|beam|resist)"#) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            // The lift's own mass, and that of whoever's in it.
            var own: Expr?, load: Expr?
            if let m = all.take(#"\b(?:lift|elevator)(?: has(?: a)?| of| with(?: a)?)? mass (?:of |is )?\#(Self.N) kg\b|\b\#(Self.N) kg (?:lift|elevator)\b"#) { own = PaperText.value(m[1].isEmpty ? m[2] : m[1]) }
            let others = Self.masses(&all)
            guard others.count <= 1 else { return nil }
            load = others.first
            if own == nil, !question.has(#"\b(?:lift|elevator)\b"#) { own = load; load = nil }
            // How it's moving: up is positive.
            var a: Expr?
            if all.take(#"\b(?:is )?(?:moving|travelling|moves|travels|raised|lowered|rises|descends|ascends)?(?: vertically)?(?: upwards?| downwards?)? ?(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: of \#(Self.N) mps)?\b|\b(?:is )?(?:at rest|stationary)\b"#) != nil { a = .zero }
            else if let m = all.take(#"\b(lifted|raised|hauled|lowered)\b[^.¦]*? (?:with (?:an |a )?(?:constant |uniform )?acceleration (?:of )?)\#(Self.N) mpss\b"#), let size = PaperText.value(m[2]) { a = m[1].lowercased() == "lowered" ? Paper.worked(-size) : size }
            else if let m = all.take(#"\b(accelerat\w+|decelerat\w+|acceleration|deceleration)(?: vertically)?(?: (upwards?|downwards?))?(?: (?:at|of|with|is|=))*(?: a constant rate of)? ?\#(Self.N) mpss(?: vertically)?(?: (upwards?|downwards?))?\b"#), let size = PaperText.value(m[3]) {
                let isSlowing = m[1].lowercased().hasPrefix("d"), way = (m[2] + m[4]).lowercased()
                let moving = way.isEmpty ? all.take(#"\b(?:moving|travelling|going|raised|lowered|moves|travels|is|vertically|an?)(?: vertically)? (upwards?|downwards?|upward|downward)\b"#)?[1].lowercased() ?? "" : way
                guard !moving.isEmpty else { return nil }
                a = moving.hasPrefix("up") != isSlowing ? size : Paper.worked(-size)
            } else if all.take(#"\b(?:is )?(?:suspended|hangs|hanging)(?: (?:freely|vertically|at rest|in equilibrium|stationary))*(?: (?:by|from|on|at)(?: the end of)?(?: a| an)?)?\b"#) != nil { a = .zero
            } else if let m = all.take(#"\b(upward|downward)s? acceleration (?:of |is )?\#(Self.N) mpss\b"#), let size = PaperText.value(m[2]) { a = m[1].lowercased() == "upward" ? size : Paper.worked(-size) }
            var pull: Expr?
            let isJustHanging = question.has(#"\b(?:hangs|hanging|suspended)\b"#) && !question.has(#"\bat rest\b|\bequilibrium\b|\bstationary\b|\bconstant speed\b|\bsteady speed\b"#)
            if let m = all.take(#"\btension (?:in (?:the|its) (?:cable|rope|string|chain) )?(?:of |is |= ?)?\#(Self.N) N\b"#) { pull = PaperText.value(m[1]) }
            all.drop(#"\b(?:in|by|on|from|of) (?:the|a|its) (?:\w+ )?(?:lift|elevator|cable|rope|string|chain)(?: cable| shaft)?\b|\b(?:lift|elevator)\b|\bvertical(?:ly)?(?= (?:cable|rope|string|chain|¦)| upwards?| downwards?)|\b(?:raised|lowered|lifted|pulled)(?: vertically)?(?: upwards?)?\b|\b(?:cable|rope|string|chain|crane)\b|\bvertical(?:ly)?\b|\bconnected to\b|\battached to\b|\bbetween the \w+ and the (?:floor|lift)(?: of the ¦)?"#)
            guard Self.isDone(all) else { return nil }
            func upward(_ name: String, _ mass: Expr, _ a: Expr, _ title: String) -> Problem? {
                let value = Paper.worked(mass * (g + a))
                guard Paper.size(value) >= 0 else { return nil }
                return told(title, value, "N", [Step("Use F = ma upwards", "The \(title) acts up and the weight acts down. " + (Paper.size(a) < 0 ? "The acceleration is downwards, so it's negative. " : (a == .zero ? "It isn't accelerating, so they balance. " : "")) + gravity, [MathLine(.add([.symbol(name), minus(.multiply([n(mass), n(g)]))]), .multiply([n(mass), n(a)])), result(name, value)])])
            }
            switch goal {
            case "tension", "force":
                guard let own, let a, pull == nil, goal == "tension" || !question.has(#"\blift\b|\belevator\b"#) else { return nil }
                return upward("T", load.map { Paper.worked(own + $0) } ?? own, a, "tension")
            case "reaction":
                guard let load, let a, pull == nil, question.has(#"\b(?:lift|elevator)\b"#) else { return nil }
                return upward("R", load, a, "reaction")
            default:
                guard let own, let pull, a == nil || isJustHanging && a == .zero else { return nil }
                let mass = load.map { Paper.worked(own + $0) } ?? own, value = Paper.worked(pull / mass - g)
                return told("acceleration", Paper.size(value) < 0 ? Paper.worked(-value) : value, "m/s²", [Step("Use F = ma upwards", "The tension acts up and the weight acts down. " + gravity, [MathLine(.add([n(pull), minus(.multiply([n(mass), n(g)]))]), .multiply([n(mass), .symbol("a")])), result("a", value)])], note: Paper.size(value) < 0 ? "It's downwards." : "It's upwards.")
            }
        }

        /// Something falling, or going up, through a resistance.
        func falling() -> Problem? {
            guard goal == "acceleration" || goal == "resistance", question.has(#"\b(?:fall(?:s|ing)|sink(?:s|ing))\b"#), !question.has(#"\b(?:string|rope|cable|plane|slope|lift|terminal|parachut\w*|reaches|upthrust)\b"#) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            let kilograms = Self.masses(&all)
            guard kilograms.count == 1, let m = kilograms.first else { return nil }
            var R: Expr?, a: Expr?
            if let m = all.take(#"\b(?:a |an |the )?(?:constant |upward |total )*(?:air )?resist(?:ance|ive force|ing force)(?: (?:to (?:its )?motion|force))?(?: (?:of|is|=))*(?: magnitude)? ?\#(Self.N) N\b"#) { R = PaperText.value(m[1]) }
            if let m = all.take(#"\b(?:with |has |an? )*(?:downward |constant )?accelerat(?:ion|es|ing) (?:of |is |at |downwards at )?\#(Self.N) mpss\b"#) { a = PaperText.value(m[1]) }
            all.drop(#"\bvertical(?:ly)?\b|\bdownwards?\b|\b(?:falls?|falling|sinks?|sinking)(?: freely)?\b|\bfrom rest\b|\bagainst\b|\bthrough (?:the )?(?:air|water|a liquid|oil)\b"#)
            guard Self.isDone(all) else { return nil }
            func equation(_ R: Expr, _ a: Expr) -> MathLine { MathLine(.add([.multiply([n(m), n(g)]), minus(R)]), .multiply([n(m), a])) }
            if goal == "acceleration", let R, a == nil {
                let value = Paper.worked(g - R / m)
                guard Paper.size(value) > 0 else { return nil }
                return told("acceleration", value, "m/s²", [Step("Use F = ma downwards", "The weight pulls it down and the resistance pushes up. " + gravity, [equation(n(R), .symbol("a")), result("a", value)])])
            }
            guard goal == "resistance", R == nil, let a, Paper.size(g - a) > 0 else { return nil }
            return told("resistance", m * (g - a), "N", [Step("Use F = ma downwards", "The weight pulls it down and the resistance pushes up. " + gravity, [equation(.symbol("R"), n(a)), result("R", m * (g - a))])])
        }

        // MARK: Two things joined

        func pulley() -> Problem? {
            guard question.has(#"\bpulley\b"#), ["acceleration", "tension"].contains(goal), !question.has(#"\b(?:plane|slope|inclined|wedge|table|moving pulley|rough|coefficient|resist)"#) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            let kilograms = Self.masses(&all)
            guard kilograms.count == 2, let heavy = kilograms.max(by: { Paper.size($0) < Paper.size($1) }), let light = kilograms.min(by: { Paper.size($0) < Paper.size($1) }), Paper.size(heavy) > Paper.size(light) else { return nil }
            // (How high they're held makes no difference to how they start.)
            if question.has(#"\breleased\b"#) {
                all.drop(#"\b(?:both |the |these |two )*(?:particles|they|masses|system) (?:are |is )?(?:initially )?held(?:,? (?:at rest|with the string taut)\b,?)* (?:at )?(?:a )?(?:height )?(?:of )?\#(Self.N) m above (?:a |the )?(?:horizontal )?(?:ground|floor)\b|\b(?:which |that )?(?:is )?fixed (?:at a point )?above (?:a |the )?(?:horizontal )?(?:ground|floor)\b|\b(?:and )?(?:in the subsequent motion,? )?(?-i:[A-Z]) does not reach the pulley\b|\bin the subsequent motion\b|\bimmediately after (?:the (?:particles|system)|they) (?:are|is) released\b|\b(?:and )?(?:with )?the (?:hanging|free) parts (?:of the string )?(?:are )?vertical\b|\b(?:with )?the string (?:is )?taut\b"#)
            }
            all.drop(#"\b(?:two|the) (?:particles|masses|objects|weights|blocks|bodies)\b|\b(?:are )?(?:connected|joined|attached)\b|\b(?:to|by) (?:the )?ends of\b|\b(?:light|smooth|fixed|small|frictionless) |\bstrings?\b|\bpulley\b|\b(?:and )?(?:is |are )?(?:released|held at rest|starts?|initially at rest)(?: from rest)?\b|\bfrom rest\b|\bpasses over\b|\bhang(?:s|ing)?(?: freely| vertically)*(?: on (?:each|either) side)?\b|\bvertical(?:ly)?\b|\brespectively\b|\bof the (?:system|particles|masses)\b|\beach (?:particle|mass)\b|\b(?:smooth|two|both|each)\b(?= ¦)|\bboth (?:particles|parts of the string)\b|\bheavier particle\b"#)
            guard Self.isDone(all) else { return nil }
            let a = Paper.worked((heavy - light) * g / (heavy + light)), T = Paper.worked(light * (g + a))
            var steps = [Step("Use F = ma for each one", "The \(Paper.text(heavy)) kg goes down and the \(Paper.text(light)) kg goes up, with the same acceleration and the same tension. " + gravity, [
                MathLine(.add([.multiply([n(heavy), n(g)]), minus(.symbol("T"))]), .multiply([n(heavy), .symbol("a")])), MathLine(.add([.symbol("T"), minus(.multiply([n(light), n(g)]))]), .multiply([n(light), .symbol("a")]))]),
                Step("Add the two equations", "T is taken away in one and added in the other, so it goes. Then solve for a.", [MathLine(.multiply([n(Paper.worked(heavy - light)), n(g)]), .multiply([n(Paper.worked(heavy + light)), .symbol("a")])), result("a", a)])]
            if goal == "acceleration" { return told("acceleration", a, "m/s²", steps) }
            steps.append(Step("Put a back in", "Use the equation for the lighter one.", [MathLine(.symbol("T"), .multiply([n(light), .add([n(g), Engine.presentNumber(a, decimals: true).0])])), result("T", T)]))
            return told("tension", T, "N", steps)
        }

        func towing() -> Problem? {
            guard question.has(#"\b(?:tow(?:s|ed|ing|bar| ?rope|-rope|-bar)?|pull(?:s|ing))\b"#), question.has(#"\b(?:trailer|caravan|truck|carriage|boat|sledge|van)\b"#), ["acceleration", "tension", "driving", "force"].contains(goal), !question.has(#"\b(?:hill|slope|inclined|angle|decelerat|brak|breaks|thrust in)"#) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            // (What tows is said first.)
            guard let order = question.text.range(of: #"\btow(?:s|ing)\b|\bpull(?:s|ing)\b|\btowed by\b|\bconnected\b"#, options: [.regularExpression, .caseInsensitive]), !String(question.text[order]).lowercased().hasSuffix("by"), !question.has(#"\btowed by\b|\bpulled by\b"#) else { return nil }
            let kilograms = Self.masses(&all)
            guard kilograms.count == 2 else { return nil }
            let car = kilograms[0], trailer = kilograms[1], N = Self.N
            var D: Expr?, front = Expr.zero, behind = Expr.zero, a: Expr?
            if let m = all.take(#"\b(?:the |its )?engine (?:of the \w+ )?(?:exerts|produces|provides|gives) (?:a |an )?(?:constant )?(?:driving |forward |tractive )?force of \#(N) N\b"#) { D = PaperText.value(m[1]) }
            else if let m = all.take(#"\b(?:driving|tractive|forward|engine'?s?) force (?:of (?:the|its) (?:car|engine|van|truck|locomotive|tractor) )?(?:is |of |= ?|exerts )?\#(N) N\b"#) { D = PaperText.value(m[1]) }
            if let m = all.take(#"\bresist\w*(?: forces?)?(?: (?:to (?:the )?motion|of|on|acting|are|is|the|car|van|and|trailer|caravan|truck|constant|magnitudes?))* \#(N) N and \#(N) N(?: respectively)?\b"#), let one = PaperText.value(m[1]), let two = PaperText.value(m[2]) { front = one; behind = two }
            // "200 N on the car and 300 N on the caravan"
            if front == .zero, behind == .zero, let m = all.take(#"\bresist\w*(?: forces?)?(?: (?:to (?:the )?motion|of|are|acting))* \#(N) N (?:on|acting on|for) the (?:car|van|truck|lorry|tractor|locomotive|engine) and \#(N) N (?:on|acting on|for) the (?:trailer|caravan|carriage|truck|boat|sledge)\b"#), let one = PaperText.value(m[1]), let two = PaperText.value(m[2]) { front = one; behind = two }
            // (One for the two of them says nothing about the tension.)
            var total = false
            if front == .zero, behind == .zero, let m = all.take(#"\b(?:a |the )?total resist\w*(?: forces?)?(?: (?:to (?:the )?motion|of|on|acting|is|the|car|and|trailer|caravan|truck|both|them))* \#(N) N\b"#), let one = PaperText.value(m[1]) { front = one; total = true }
            if total { guard ["acceleration", "driving"].contains(goal) else { return nil } }
            if let m = all.take(#"\baccelerat(?:es|ing|ion) (?:at |of |is )?(?:a rate of )?\#(N) mpss\b"#) { a = PaperText.value(m[1]) }
            let isSteady = all.take(#"\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: of \#(N) mps)?\b"#) != nil
            if isSteady { guard a == nil else { return nil }; a = .zero }
            all.drop(#"\b(?:is )?(?:tow(?:s|ing|ed)|pull(?:s|ing)|connected|attached|joined)(?: to)?\b|\b(?:trailer|caravan|truck|carriage|sledge)\b|\b(?:in |by )?(?:a |the )?(?:light )?(?:horizontal )?(?:rigid )?(?:tow[- ]?bar|tow[- ]?rope|rope|cable|bar|coupling|string)\b|\b(?:on|along) (?:a )?(?:straight,? |level,? |horizontal,? )*road\b|\brespectively\b|\bengine\b"#)
            guard Self.isDone(all) else { return nil }
            let both = Paper.worked(car + trailer), drag = Paper.worked(front + behind)
            let hasDrag = Paper.size(drag) > 0
            var steps: [Step] = []
            if a == nil {
                guard let D else { return nil }
                let found = Paper.worked((D - drag) / both)
                guard Paper.size(found) > 0 else { return nil }
                a = found
                steps.append(Step("Use F = ma for both together", "The tension is inside the pair, so it cancels. Use the total mass." + (hasDrag ? " The resistances act against the motion." : ""), [MathLine(hasDrag ? .add([n(D), minus(n(front))] + (total ? [] : [minus(n(behind))])) : n(D), .multiply([n(both), .symbol("a")])), result("a", found)]))
                if goal == "acceleration" { return told("acceleration", found, "m/s²", steps) }
            } else if D != nil { return nil }
            guard let a else { return nil }
            if goal == "tension" || goal == "force" && question.has(#"\bforce in the tow"#) {
                let T = Paper.worked(trailer * a + behind), hasBehind = Paper.size(behind) > 0
                steps.append(Step("Use F = ma for what's being towed", "Only the tension pulls it forward.", [MathLine(hasBehind ? .add([.symbol("T"), minus(n(behind))]) : .symbol("T"), .multiply([n(trailer), Engine.presentNumber(a, decimals: true).0])), result("T", T)]))
                return told("tension", T, "N", steps)
            }
            guard goal == "driving" else { return nil }
            let value = Paper.worked(both * a + drag)
            return told("driving force", value, "N", [Step("Use F = ma for both together", "The tension is inside the pair, so it cancels. Use the total mass." + (hasDrag ? " The resistances act against the motion." : ""), [MathLine(hasDrag ? .add([.symbol("D"), minus(n(front))] + (total ? [] : [minus(n(behind))])) : .symbol("D"), .multiply([n(both), n(a)])), result("D", value)])])
        }

        // MARK: Slopes and friction

        /// On a slope: down it is mg sin θ, into it mg cos θ.
        func onAPlane() -> Problem? {
            guard question.has(#"\b(?:plane|slope|ramp|hill|incline)\b"#), question.has(#"\binclined\b|\bangle\b|\d ?°"#), !question.has(#"\b(?:pulley|string|rope|tow\w*|projected|up (?:the|a)|pushed|pulled|horizontal force|force of|held|resist\w*)\b"#) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            guard let slope = Self.angle(&all) else { return nil }
            let kilograms = Self.masses(&all)
            guard kilograms.count <= 1 else { return nil }
            // (A mass that's only a letter cancels.)
            if ["coefficient", "acceleration"].contains(goal), kilograms.isEmpty { all.drop(#"\b(?:of |has |with )*mass (?-i:[mM])(?: kg)?\b"#) }
            var μ: Expr?
            if let m = all.take(#"\b(?:the )?coefficient of friction(?: between [^.¦]{3,40}?)? (?:is |of |= ?)\#(Self.N)(?![\w.]\d)"#) ?? all.take(#"\bμ ?= ?\#(Self.N)(?![\w.]\d)"#) { μ = PaperText.value(m[1]) }
            let isRough = all.take(#"\brough\b"#) != nil, isSmooth = all.take(#"\bsmooth\b"#) != nil
            guard isRough != isSmooth || (!isRough && !isSmooth && ["weightDown", "weightInto"].contains(goal)), !(isSmooth && μ != nil) else { return nil }
            let isLimiting = all.take(#"\b(?:is )?(?:just )?(?:on the point of|about to|in limiting equilibrium|on the verge of)(?: (?:sliding|slide|slip|slipping|moving|move))?(?: down)?\b"#) != nil || goal == "coefficient" && question.has(#"\b(?:least|smallest|minimum)(?: possible)? (?:value|coefficient)\b"#)
            // (Sliding steadily, friction's as big as it can be, and the forces still balance.)
            let isSteady = ["coefficient", "friction"].contains(goal) && all.take(#"\b(?:slides?|sliding|moves?|moving|travels?) (?:down (?:(?:a|the) (?:rough )?(?:plane|slope|ramp) )?)?(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: down)?\b"#) != nil
                || ["coefficient", "friction"].contains(goal) && question.has(#"\b(?:slides?|sliding|moves?|moving|travels?) (?:directly )?down\b"#) && all.take(#",? ?\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)\b"#) != nil && all.take(#"\b(?:slides?|sliding|moves?|moving|travels?) (?:directly )?down\b"#) != nil
            let isSliding = !isSteady && all.take(#"\b(?:slides?|sliding|moves?|accelerates|is released(?: from rest)?|released from rest)(?: freely)?(?: down)?\b"#) != nil
            let isAtRest = question.has(#"\b(?:rests?|at rest|in equilibrium|stationary|remains)\b"#) && !isSliding
            all.drop(#"\b(?:rests?|remains|is placed|placed|lies|is at rest|at rest|in equilibrium|stationary)\b"#)
            all.drop(#"\b(?:on|down|along|to|of|up)? ?(?:a|the|its) (?:line of greatest slope of the )?(?:fixed )?(?:plane|slope|ramp|hill|incline)(?: surface)?\b|\b(?:which |that )?(?:is )?inclined\b|\bto the horizontal\b|\b(?:plane|slope|ramp|hill|incline)\b|\bfrom rest\b|\bbetween the \w+ and the ¦|\bacting on (?:it|the \w+)\b|\bdown\b(?= ¦)"#)
            guard Self.isDone(all) else { return nil }
            let m = kilograms.first
            let sine = Expr.symbol("sin " + slope.text), cosine = Expr.symbol("cos " + slope.text)
            func value(_ e: Expr) -> Expr { Paper.worked(e) }
            func R() -> (Expr, Step)? { m.map { (value($0 * g * slope.cosine), Step("Resolve at right angles to the slope", "Nothing moves that way, so R balances that part of the weight: R = mg cos θ. " + gravity, [MathLine(.symbol("R"), .multiply([n($0), n(g), cosine])), result("R", $0 * g * slope.cosine)])) } }
            switch goal {
            case "weightDown":
                guard let m else { return nil }
                return told("component down the plane", m * g * slope.sine, "N", [Step("Find the part of the weight down the slope", "The weight is mg straight down. The part of it down the slope is mg sin θ. " + gravity, [MathLine(.multiply([n(m), n(g), sine]), Engine.presentNumber(value(m * g * slope.sine), decimals: true).0)])])
            case "weightInto":
                guard let m else { return nil }
                return told("component perpendicular to the plane", m * g * slope.cosine, "N", [Step("Find the part of the weight into the slope", "The weight is mg straight down. The part of it into the slope is mg cos θ. " + gravity, [MathLine(.multiply([n(m), n(g), cosine]), Engine.presentNumber(value(m * g * slope.cosine), decimals: true).0)])])
            case "reaction":
                guard let (value, step) = R() else { return nil }
                return told("normal reaction", value, "N", [step])
            case "coefficient":
                guard isRough, isLimiting || isSteady, μ == nil else { return nil }
                return told("coefficient of friction", slope.sine / slope.cosine, nil, [
                    Step("Balance the forces down the slope", (isSteady ? "Its speed doesn't change, so they balance, and as it's sliding friction" : "On the point of sliding, friction") + " is as big as it can be: F = μR.", [MathLine(.multiply([.symbol("μ"), .symbol("R")]), .multiply([.symbol("m"), .symbol("g"), sine]))]),
                    Step("Resolve at right angles to the slope", "Nothing moves that way, so R balances that part of the weight.", [MathLine(.symbol("R"), .multiply([.symbol("m"), .symbol("g"), cosine]))]),
                    Step("Divide one by the other", "m and g cancel.", [MathLine(.symbol("μ"), .multiply([sine, .power(cosine, .minusOne)]), .symbol("tan " + slope.text)), result("μ", slope.sine / slope.cosine)])])
            case "mostFriction", "friction":
                guard isRough, let (reaction, step) = R(), let m else { return nil }
                if let μ, goal == "mostFriction" || isSliding || isLimiting {
                    return told("friction", μ * reaction, "N", [step, Step("Multiply the reaction by μ", "Friction is at most μR.", [MathLine(.symbol("F"), .multiply([n(μ), Engine.presentNumber(reaction, decimals: true).0])), result("F", μ * reaction)])])
                }
                // At rest, it only has to balance the weight down the slope.
                guard goal == "friction", μ == nil, isAtRest || isLimiting || isSteady, !isSliding else { return nil }
                return told("friction", m * g * slope.sine, "N", [Step("Balance the forces along the slope", "\(isSteady ? "Its speed doesn't change" : "It's at rest"), so friction equals the part of the weight down the slope. " + gravity, [MathLine(.symbol("F"), .multiply([n(m), n(g), sine])), result("F", m * g * slope.sine)])])
            case "acceleration":
                guard isSliding, !isLimiting, isSmooth || μ != nil else { return nil }
                if isSmooth { return told("acceleration", g * slope.sine, "m/s²", [Step("Use F = ma down the slope", "Only the weight has a part down the slope, and m cancels. " + gravity, [MathLine(.multiply([.symbol("m"), .symbol("g"), sine]), .multiply([.symbol("m"), .symbol("a")])), MathLine(.symbol("a"), .multiply([n(g), sine])), result("a", g * slope.sine)])]) }
                guard let μ else { return nil }
                let a = value(g * (slope.sine - μ * slope.cosine))
                // (Friction is enough to hold it: it wouldn't slide.)
                guard Paper.size(a) > 0 else { return nil }
                return told("acceleration", a, "m/s²", [
                    Step("Find the friction", "At right angles to the slope, R = mg cos θ, and it's sliding, so F = μR.", [MathLine(.symbol("F"), .multiply([n(μ), .symbol("m"), .symbol("g"), cosine]))]),
                    Step("Use F = ma down the slope", "m cancels. " + gravity, [MathLine(.symbol("a"), .add([.multiply([n(g), sine]), minus(.multiply([n(μ), n(g), cosine]))])), result("a", a)])])
            default: return nil
            }
        }

        /// Held still on a smooth slope by a string or a push along it.
        func heldOnAPlane() -> Problem? {
            guard ["tension", "force", "reaction", "least"].contains(goal), question.has(#"\b(?:plane|slope|ramp|incline)\b"#), question.has(#"\bsmooth\b"#), question.has(#"\b(?:held|equilibrium|at rest|rests|stationary)\b"#), question.has(#"\bparallel to the (?:line of greatest slope|plane|slope|ramp)|\bup the (?:plane|slope|ramp)\b"#), !question.has(#"\b(?:rough|pulley|horizontal (?:force|string)|accelerat\w*|released|breaks?|cut)\b|\d N (?:up|acting)"#) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            guard let slope = Self.angle(&all) else { return nil }
            let kilograms = Self.masses(&all)
            var W: Expr?
            if let m = all.take(#"\bweight (?:of |is )?\#(Self.N) N\b"#) { W = PaperText.value(m[1]) }
            guard (kilograms.count == 1) != (W != nil), kilograms.count <= 1, !all.hasNumbersLeft else { return nil }
            let weight = W ?? Paper.worked(kilograms[0] * g), written = W.map { [n($0)] } ?? [n(kilograms[0]), n(g)]
            if goal == "reaction" { return told("normal reaction", weight * slope.cosine, "N", [Step("Resolve at right angles to the slope", "Nothing moves that way, so R balances that part of the weight." + (W == nil ? " " + gravity : ""), [MathLine(.symbol("R"), .multiply(written + [.symbol("cos " + slope.text)])), result("R", weight * slope.cosine)])]) }
            let name = goal == "tension" ? "T" : "P"
            return told(goal == "tension" ? "tension" : "force", weight * slope.sine, "N", [Step("Balance the forces along the slope", "It isn't moving, and with no friction only this holds back the part of the weight down the slope." + (W == nil ? " " + gravity : ""), [MathLine(.symbol(name), .multiply(written + [.symbol("sin " + slope.text)])), result(name, weight * slope.sine)])])
        }

        /// On rough level ground, pulled or pushed level or at an angle upwards.
        func friction() -> Problem? {
            guard question.has(#"\brough\b|\bfriction|\bμ"#), !question.has(#"\b(?:slope|(?<!rope )(?<!string )(?<!force )(?<!cable )(?<!chain )(?<!is )inclined|plane is inclined|ramp|hill|pulley|tow\w*|wall|ladder|decelerat\w*|to rest|resist\w*)\b"#), ["mostFriction", "friction", "acceleration", "coefficient", "reaction", "least", "force", "distance", "speed", "time"].contains(goal) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            let N = Self.N
            let kilograms = Self.masses(&all)
            var μ: Expr?, P: Expr?, rise: Angle?
            // How far, how fast or how long: from rest, with the pull there all the way.
            let isOnward = ["distance", "speed", "time"].contains(goal)
            var stage = StraightLine.Stage()
            if isOnward {
                guard question.has(#"\bfrom rest\b|\binitially at rest\b"#), !question.has(#"\b(?:then|removed|stops? pulling|breaks?|cut|after which|before|further|until|constant speed|steady speed)\b"#), StraightLine.read(&all, &stage), stage.known == 2, stage.u == .zero, stage.a == nil else { return nil }
            }
            if let m = all.take(#"\b(?:the )?coefficient of friction(?: between [^.¦]{3,60}?)? (?:is |of |= ?)?\#(N)(?![\w.]\d)"#) ?? all.take(#"\bμ ?= ?\#(N)(?![\w.]\d)"#) { μ = PaperText.value(m[1]) }
            all.rest = all.rest.replacingOccurrences(of: #"\b(?:the )?tension in the (?:rope|string|cable) is (?=[\d.]+ N)"#, with: "tension of ", options: [.regularExpression, .caseInsensitive])
            if let m = all.take(#"\b(?:a |the )?(?:constant )?(horizontal )?(?:pulling |pushing )?(?:force|push|pull|tension)(?: in the (?:string|rope))?(?: of| is)?(?: magnitude)? ?\#(N) N\b(?: (?:acting )?(horizontally))?"#) {
                P = PaperText.value(m[2])
                if all.isLeft("°") {
                    guard m[1].isEmpty, m[3].isEmpty, let found = Self.angle(&all), all.take(#"\b(?:above|to) the horizontal\b|\bupwards?\b"#) != nil, !question.has(#"\b(?:push\w*|below|downwards?)\b"#) else { return nil }
                    rise = found
                } else { guard !m[1].isEmpty || !m[3].isEmpty || question.has(#"\bhorizontal(?:ly)? (?:force|by|string|rope)\b|\bpulled horizontally\b"#) else { return nil } }
            }
            // (Dragged at a steady speed, friction is as big as it gets, and equal to the pull.)
            let isSteady = all.take(#"\b(?:at|with) (?:a )?(?:constant|steady) (?:speed|velocity)(?: of \#(N) mps)?\b"#) != nil
            let isLimiting = isSteady || all.take(#"\b(?:is )?(?:just )?(?:on the point of|about to|in limiting equilibrium|on the verge of|just enough to|just sufficient to|just)(?: (?:sliding|slide|slip|slipping|moving|move|moves))?(?: (?:it|the \w+))?\b"#) != nil
            all.drop(#"\brough\b|\b(?:on|along|across|over)? ?(?:a |the )?horizontal (?:surface|floor|table|ground|plane|road)\b|\b(?:rests?|is at rest|at rest|is placed|lies|pulled|pushed|dragged|is|by|slides?|moves?|acts?|applied|acting)(?= )|\bhorizontal(?:ly)?\b|\btable\b|\bneeded to (?:start |make )?(?:move|moving|it move)(?: it| the \w+)?\b|\bbetween the \w+ and the \w+\b|\brequired to move\b|\b(?:horizontal )?(?:string|rope)\b|\battached\b|\binclined\b(?= ¦)|\b(?:that|which) can be applied\b|\bwithout (?:the \w+ |it )?(?:moving|slipping|sliding)\b|\bbefore (?:the \w+|it) (?:moves|slips|slides)\b"#)
            if isOnward { all.drop(#"\b(?:after|when|once) (?:it|the \w+|(?-i:[A-Z]))(?: has| have)?(?= *¦)"#) }
            guard kilograms.count == 1, let m = kilograms.first, Self.isDone(all) else { return nil }
            let across = P.map { p in rise.map { Paper.worked(p * $0.cosine) } ?? p }, up = P.flatMap { p in rise.map { Paper.worked(p * $0.sine) } }
            let R = Paper.worked(m * g - (up ?? .zero))
            guard Paper.size(R) > 0 else { return nil }
            func seen(_ e: Expr) -> Expr { Engine.presentNumber(Paper.worked(e), decimals: true).0 }
            var steps = [Step("Balance the forces up and down", up == nil ? "The reaction equals the weight. " + gravity : "The pull lifts it a little, so the reaction is less than the weight. " + gravity, [up == nil ? MathLine(.symbol("R"), .multiply([n(m), n(g)])) : MathLine(.symbol("R"), .add([.multiply([n(m), n(g)]), minus(.multiply([n(P!), .symbol("sin " + rise!.text)]))])), result("R", R)])]
            if goal == "reaction" { return told("normal reaction", R, "N", steps) }
            if goal == "coefficient" {
                guard μ == nil, let across, isLimiting else { return nil }
                steps.append(Step("Use friction = μR", isSteady ? "At a steady speed the forces balance, so friction equals the pull." : "On the point of moving, friction equals the pull.", [MathLine(.multiply([.symbol("μ"), seen(R)]), seen(across)), result("μ", across / R)]))
                return told("coefficient of friction", across / R, nil, steps)
            }
            guard let μ else { return nil }
            let most = Paper.worked(μ * R)
            steps.append(Step("Multiply the reaction by μ", "Friction is at most μR.", [MathLine(.symbol("F"), .multiply([n(μ), seen(R)])), result("F", most)]))
            switch goal {
            case "mostFriction": return told("maximum friction", most, "N", steps)
            case "least", "force":
                guard P == nil, goal == "least" || isLimiting else { return nil }
                return told("force", most, "N", steps, note: "Any more than this and it moves.")
            case "friction":
                guard let across else { return isLimiting || question.has(#"\bslid|\bmoving\b|\bmoves\b"#) ? told("friction", most, "N", steps) : nil }
                if Paper.size(across) >= Paper.size(most) { return told("friction", most, "N", steps) }
                return told("friction", across, "N", steps + [Step("The pull is less than that", "So it doesn't move, and friction equals the pull.", [MathLine(.symbol("F"), seen(across))])])
            default:
                guard let across, !isLimiting, Paper.size(across) > Paper.size(most) else { return nil }
                let a = Paper.worked((across - most) / m)
                steps.append(Step("Use F = ma", "The resultant force is the pull less the friction.", [MathLine(.add([seen(across), minus(seen(most))]), .multiply([n(m), .symbol("a")])), result("a", a)]))
                if isOnward {
                    let letter = ["distance": "s", "speed": "v", "time": "t"][goal]!
                    guard stage[letter] == nil else { return nil }
                    stage.a = a
                    guard let found = stage.finding(letter), Paper.size(found.value) > 0 else { return nil }
                    return told(goal, found.value, ["s": "m", "v": "m/s", "t": "seconds"][letter]!, steps + found.steps)
                }
                return told("acceleration", a, "m/s²", steps)
            }
        }

        // MARK: Components and resultants

        func component() -> Problem? {
            guard ["across", "up", "components"].contains(goal), !question.has(#"\b(?:time|after \d|cliff|resultant)\b|\btwo\b"#) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            guard let m = all.take(#"\b(?:a |the )?(?:force|tension|speed|velocity|initial velocity|initial speed|thrust|with|at|pull|by|of|is)?(?: of)?(?: magnitude)? ?\#(Self.N) (N|mps|mpss|m)\b"#), let size = PaperText.value(m[1]), let angle = Self.angle(&all) else { return nil }
            guard let to = all.take(#"\b(?:to|with|above|below|from) the (?:upwards? |downwards? )?(horizontal|vertical|ground)\b"#) else { return nil }
            all.drop(#"\bof (?:the|its|this)(?: initial)? (?:force|velocity|speed|tension|displacement|acceleration|pull)\b|\b(?:force|velocity|speed|tension|initial\w*|makes?|pull)\b|\binclined\b|\bup\b|\bmaking\b|\bstring\b|\brope\b|\bangle\b|\bacting\b|\bupwards?\b"#)
            guard Self.isDone(all) else { return nil }
            let isUpright = to[1].lowercased() == "vertical", unit = ["N": "N", "mps": "m/s", "mpss": "m/s²"][m[2]] ?? "m"
            func part(_ isAcross: Bool) -> (Expr, Step) {
                // The part next to the angle has the cosine.
                let isNext = isAcross != isUpright, value = Paper.worked(size * (isNext ? angle.cosine : angle.sine))
                return (value, Step(isAcross ? "Resolve horizontally" : "Resolve vertically", isNext ? "It's next to the angle, so use cos." : "It's opposite the angle, so use sin.", [MathLine(.multiply([n(size), .symbol((isNext ? "cos " : "sin ") + angle.text)]), Engine.presentNumber(value, decimals: true).0)]))
            }
            if goal == "components" {
                let (x, first) = part(true), (y, second) = part(false)
                return Paper.told("components", [MathLine(.symbol("horizontal"), Engine.presentNumber(x, decimals: true).0, suffix: unit), MathLine(.symbol("vertical"), Engine.presentNumber(y, decimals: true).0, suffix: unit)], [first, second], text: input)
            }
            let (value, step) = part(goal == "across")
            return told(goal == "across" ? "horizontal component" : "vertical component", value, unit, [step])
        }

        func resultant() -> Problem? {
            guard ["resultant", "displacement", "speed", "bearing"].contains(goal) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            let N = Self.N, compass = #"(north|south|east|west)"#
            func seen(_ e: Expr) -> Expr { Engine.presentNumber(Paper.worked(e), decimals: true).0 }
            func square(_ a: Expr, _ b: Expr, _ unit: String, _ name: String) -> Problem? {
                let value = Paper.worked((a * a + b * b).squareRoot())
                return told(name, value, unit, [Step("Use Pythagoras", "The two are at right angles.", [MathLine(.symbol("R"), Expr.add([.power(n(a), .two), .power(n(b), .two)]).squareRoot()), result("R", value)])])
            }
            // North, then east.
            let ways = all.takeAll(#"\b\#(N) (m|mps|N)(?: (?:flowing|blowing|acting|travelling))?(?: (?:due|to the))? \#(compass)(?:wards?)?\b"#)
            if !ways.isEmpty {
                guard ways.count == 2, ways[0][2] == ways[1][2], let a = PaperText.value(ways[0][1]), let b = PaperText.value(ways[1][1]) else { return nil }
                let first = ways[0][3].lowercased(), second = ways[1][3].lowercased()
                guard ["north", "south"].contains(first) != ["north", "south"].contains(second) else { return nil }
                all.drop(#"\bthen\b|\bacross\b|\briver\b|\bflow(?:s|ing)\b|\bwind\b|\bboat\b|\bcurrent\b|\bforces?\b"#)
                guard Self.isDone(all), !question.has(#"\b(?:relative|time|wants?|steer\w*|directly)\b"#), (goal == "bearing") == question.has(#"\bbearing\b"#), goal != "speed" || question.has(#"\bresultant\b"#) else { return nil }
                if goal == "bearing" {
                    // Clockwise from north.
                    let isFirstNorth = ["north", "south"].contains(first), up = isFirstNorth ? a : b, side = isFirstNorth ? b : a
                    let isNorth = isFirstNorth ? first == "north" : second == "north", isEast = isFirstNorth ? second == "east" : first == "east"
                    let turn = atan2(Paper.size(side) * (isEast ? 1 : -1), Paper.size(up) * (isNorth ? 1 : -1)) * 180 / .pi, bearing = turn < 0 ? turn + 360 : turn
                    let acute = atan2(Paper.size(side), Paper.size(up)) * 180 / .pi
                    return Paper.told("bearing", .number(.real(bearing)), unit: "°", decimals: true, [Step("Find the angle from \(isNorth ? "north" : "south")", "The two are at right angles, so use tan.", [MathLine(.symbol("tan θ"), .multiply([n(side), .power(n(up), .minusOne)])), MathLine(parts: [.symbol("θ"), Chances.rough(acute)], relation: "≈", suffix: "°")]), Step("Measure it clockwise from north", "That's how a bearing is given.", [MathLine(Chances.rough(bearing), suffix: "°")])], text: input)
                }
                // (Kilometres were made metres: the answer goes back in what was said.)
                let isLong = ways[0][2] == "m" && question.input(input, has: #"\d ?(?:km|kilomet)"#)
                let by = isLong ? Expr.fraction(1, 1000) : .one
                return square(Paper.worked(a * by), Paper.worked(b * by), ["m": isLong ? "km" : "m", "mps": "m/s", "N": "N"][ways[0][2]]!, goal == "displacement" ? "displacement" : (ways[0][2] == "mps" ? "resultant speed" : "resultant"))
            }
            // Two forces and how they're set.
            guard goal == "resultant", let m = all.take(#"\b(?:(?:two|the) )?(?:horizontal |perpendicular )?forces?(?: of)?(?: magnitudes?)?(?: of)? ?\#(N) N and (?:a (?:force of )?)?\#(N) N\b"#), let a = PaperText.value(m[1]), let b = PaperText.value(m[2]) else { return nil }
            let isSquare = m[0].lowercased().contains("perpendicular") || all.take(#"\b(?:at right angles(?: to (?:each other|one another))?|perpendicular(?:ly)?(?: to (?:each other|one another))?|at (?:an angle of )?90°(?: to (?:each other|one another))?)"#) != nil
            all.drop(#"\bforces\b|\bto (?:each other|one another)\b|\beach other\b|\btwo\b|\bparticle\b"#)
            if isSquare { guard Self.isDone(all) else { return nil }; return square(a, b, "N", "resultant") }
            if all.take(#"\bin the same direction\b"#) != nil { guard Self.isDone(all) else { return nil }; return told("resultant", a + b, "N", [Step("Add them", "They act in the same direction.", [MathLine(.add([n(a), n(b)]), seen(a + b))])]) }
            if all.take(#"\bin opposite directions\b"#) != nil {
                guard Self.isDone(all) else { return nil }
                let (big, small) = Paper.size(a) >= Paper.size(b) ? (a, b) : (b, a)
                return told("resultant", big - small, "N", [Step("Take the smaller from the bigger", "They act in opposite directions.", [MathLine(.add([n(big), minus(n(small))]), seen(big - small))])], note: "It acts the way of the \(Paper.text(big)) N force.")
            }
            guard let between = all.take(#"\b(?:at |with )?(?:an )?(?:the )?(?:angle )?(?:of |between them (?:is|of) )?\#(N)°"#), let θ = PaperText.value(between[1]), Paper.size(θ) > 0, Paper.size(θ) < 180, question.has(#"\bto (?:each other|one another)\b|\bbetween (?:them|the (?:two )?forces)\b"#) else { return nil }
            all.drop(#"\bbetween (?:them|the (?:two )?forces)\b|\bangle\b"#)
            guard Self.isDone(all) else { return nil }
            let value = Paper.worked((a * a + b * b + .two * a * b * .function(.cos, θ)).squareRoot())
            return told("resultant", value, "N", [Step("Use the cosine rule", "Put the forces nose to tail: the angle in the triangle is 180° − \(Paper.text(θ))°, which makes the last sign +.", [MathLine(.power(.symbol("R"), .two), .add([.power(n(a), .two), .power(n(b), .two), .multiply([.two, n(a), n(b), .symbol("cos " + Paper.text(θ) + "°")])])), result("R", value)])])
        }

        func momentum() -> Problem? {
            guard question.has(#"\bmomentum\b"#), !question.has(#"\b(?:change|collid\w*|collision|impulse|rebound\w*|after|before|total|coalesce|sticks?|conservation)\b"#) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            all.drop(#"\b(?:using )?momentum ?= ?mass (?:×|x|\*) velocity\b"#)
            var p: Expr?, v: Expr?
            if let m = all.take(#"\bmomentum (?:of |is |= ?)?\#(Self.N) (?:kg ?mps|Ns|N s)\b"#) { p = PaperText.value(m[1]) }
            let kilograms = Self.masses(&all)
            if let m = all.take(#"\b(?:(?:is |are )?(?:moves|moving|travels|travelling|runs|running|flying|going) )?(?:at|with|of|has|and)?(?: a)?(?: constant)?(?: speed| velocity)?(?: of| is)? ?\#(Self.N) mps\b"#) { v = PaperText.value(m[1]) }
            guard Self.isDone(all), kilograms.count <= 1 else { return nil }
            switch (goal, kilograms.first, v, p) {
            case ("momentum", let m?, let v?, nil): return told("momentum", m * v, "kg m/s", [Step("Multiply the mass by the velocity", "Momentum = mass × velocity.", [MathLine(.symbol("p"), .multiply([n(m), n(v)])), result("p", m * v)])])
            case ("speed", let m?, nil, let p?): return told("velocity", p / m, "m/s", [Step("Divide the momentum by the mass", "Momentum = mass × velocity, so turn it round.", [MathLine(.symbol("v"), .multiply([n(p), .power(n(m), .minusOne)])), result("v", p / m)])])
            case ("mass", nil, let v?, let p?): return told("mass", p / v, "kg", [Step("Divide the momentum by the velocity", "Momentum = mass × velocity, so turn it round.", [MathLine(.symbol("m"), .multiply([n(p), .power(n(v), .minusOne)])), result("m", p / v)])])
            default: return nil
            }
        }
    }
}

private extension PaperText {
    /// Something in the question as it was written, before its units were made the same.
    func input(_ input: String, has pattern: String) -> Bool { input.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
}
