import Foundation

/// Moments: force × distance (at an angle too), a balanced seesaw, a beam on two supports, a rod hinged at one end.
/// Every weight and every distance said has to have its place on the beam, or there's no answer.
enum Turning {
    static func problem(_ input: String) -> Problem? {
        let lower = input.lowercased()
        guard ["moment", "pivot", "support", "hinge", "seesaw", "see-saw", "balance"].contains(where: { lower.contains($0) }) || ["rod", "beam", "plank", "pole", "girder"].contains(where: { lower.contains($0) }) && ["string", "rope", "cable", "wire", "trestle"].contains(where: { lower.contains($0) }), lower.contains(where: \.isNumber), input.count <= 700 else { return nil }
        // "Find the weight that must be hung from A to keep the rod horizontal": something of that weight, there, and it's balanced.
        if let ask = input.range(of: #"\b(?:Find|Calculate|Work out|Determine|What is) the (?:mass|weight) (?:of the (?:particle|load|object) )?(?:that|which) (?:must|needs to|has to|should) be (?:hung|placed|attached|put|added|suspended) (?:at|from|on|to) (?:the end )?[A-Z] (?:to keep|so that|in order|for|to make|to balance|if)\b[^.?]*[.?]?\s*$"#, options: .regularExpression) {
            let said = String(input[ask]), isMass = said.contains(" mass ")
            guard let at = said.range(of: #"(?:at|from|on|to) (?:the end )?[A-Z] (?=to|so|in|for|if)"#, options: .regularExpression).flatMap({ said[$0].last(where: \.isUppercase) }), said.range(of: #"\b(?:horizontal|equilibrium|balance\w*)\b"#, options: .regularExpression) != nil,
                  var problem = problem(input.replacingCharacters(in: ask, with: "A particle of \(isMass ? "mass m kg" : "weight W N") is attached at \(at). The rod is in equilibrium. Find the \(isMass ? "mass" : "weight") of the particle.")) else { return nil }
            problem.text = input
            return problem
        }
        // ("Where must he sit?" asks how far from the pivot.)
        let question = PaperText(input.replacingOccurrences(of: #"\bwhere (?=(?:must|should|does|can|will|could)\b[^.?]*\b(?:sit|stand|be placed|be put)\b)"#, with: "how far from the pivot ", options: [.regularExpression, .caseInsensitive]))
        guard !question.has(PaperText.argued), !question.has(#"\bmoment of inertia\b|\bmomentum\b|\bmoments? of (?:a )?(?:the )?distribution\b|\bfrict\w*|\brough\b|\bwall\b|\bladder\b|\bcouple\b"#), let parts = Parts(question, input) else { return nil }
        // (About to tilt, one of the supports does nothing: the plain rules for two don't go for it.)
        if question.has(#"\btilt\w*|\btip(?:s|ping)?\b|\btoppl\w*|\babout to\b|\bpoint of\b"#) { return parts.tipping() }
        if let found = parts.balancePoint() ?? parts.onOnePivot() ?? parts.tipping() { return found }
        // (Something gives way or is taken off half-way through: the forces after that aren't the ones it's told with.)
        guard !question.has(#"\b(?:breaks?|snaps?|collapses?|gives? way|fails|cut|removed|taken away|taken off|walks?|walking|(?:is|are) moved|moves)\b"#) else { return nil }
        return parts.beam() ?? parts.balanced() ?? parts.single() ?? parts.onTwoSupports()
    }

    struct Parts {
        let question: PaperText, input: String
        var story: PaperText, ask: PaperText
        var g = Expr.number(.exact(Rational.make(49, 5)!)), isUsual = true

        static let N = PaperText.number

        init?(_ question: PaperText, _ input: String) {
            self.question = question
            self.input = input
            var text = question
            text.rest = text.rest.replacingOccurrences(of: PaperText.forms, with: " ", options: [.regularExpression, .caseInsensitive])
            if let m = text.take(#"[(\[]?(?:,? ?\b(?:take|taking|use|using|assume|where|with|let|and) )?(?:the )?(?:value of )?(?:acceleration due to gravity|gravity|(?-i:\bg))(?:,? ?(?-i:g),?)? ?(?:=|to be|as|is|of) ?(\d+(?:\.\d+)?) ?(?:mpss|N/kg)?(?! ?s\b)[)\]]?"#) {
                guard let said = PaperText.value(m[1]), (1...30).contains(Paper.size(said)) else { return nil }
                g = said; isUsual = false
            }
            text.drop(#"\b(?:using )?moment ?= ?force ?(?:×|x|\*) ?(?:perpendicular )?distance(?: from (?:the )?pivot)?\b|\bmodelled as (?:a |an )?(?:uniform )?(?:rod|beam|particles?|plank)\b"#)
            guard let start = text.rest.range(of: #"(?:^|(?<=[.?!¦,;:] )|(?<=\band ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
            var asked = PaperText.piece(String(text.rest[start.lowerBound...]))
            story = PaperText.piece(String(text.rest[..<start.lowerBound]))
            guard asked.take("^ ?" + PaperText.asking) != nil, !asked.isLeft(#"[.?;,] (?:and |hence |then )?"# + PaperText.asking), !asked.isLeft(#"\band (?:hence )?"# + PaperText.asking) else { return nil }
            asked.drop(#"^[ ¦]*(?:is|are|will be|was)\b"#)
            asked.rest = asked.rest.replacingOccurrences(of: #"^[ ¦]*(?:(?:the|its|their) )?(?:(?:magnitude|size|value)s? of )?(?:the |a |an )?"#, with: "", options: [.regularExpression, .caseInsensitive])
            ask = asked
        }

        /// What would change the turning, left unread.
        static let matters = #"\b(?:non-uniform|uniform|mass(?:es)?|weigh\w*|loads?|forces?|angles?|perpendicular|parallel|vertical\w*|upwards?|clockwise|anti-?clockwise|anticlockwise|equilibrium|supports?|supported|pivot\w*|hinged?|strings?|ropes?|cables?|end|ends|midpoint|mid-point|middle|centre|other|another|second(?! child)|two|both|each|equal|twice|half|double|third|same|total|tension|reaction|moment|light|heavy|further|between|respectively|distance|suspended|removed|then|now)\b|°|[=<>≤≥αθβ]"#
        static func isDone(_ parts: PaperText...) -> Bool { parts.allSatisfy { !$0.hasNumbersLeft && !$0.isLeft(matters) } }

        var gravity: String { isUsual ? "Using g = 9.8 m/s²." : "Using g = \(Paper.text(g)) m/s²." }
        func n(_ value: Expr) -> Expr { Paper.shown(value) }
        func result(_ name: String, _ value: Expr) -> MathLine {
            let value = Paper.worked(value)
            return MathLine(.symbol(name), Engine.presentNumber(value, decimals: true).0, relation: value.number?.rational == nil ? "≈" : "=")
        }
        func told(_ name: String, _ value: Expr, _ unit: String, _ steps: [Step]) -> Problem? {
            let value = Paper.worked(value)
            guard Paper.size(value).isFinite, Paper.size(value) > 0 else { return nil }
            return Paper.told(name, value, unit: unit, decimals: true, steps, text: input)
        }

        // MARK: One force

        func single() -> Problem? {
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            let N = Self.N
            var goal = ""
            if ask.isLeft(#"^(?:total )?(?:turning )?moment\b"#) { goal = "moment" } else if ask.isLeft(#"^(?:perpendicular )?distance\b|^how far\b"#) { goal = "distance" } else if ask.isLeft(#"^(?:perpendicular |smallest |minimum )?force\b"#) { goal = "force" }
            guard !goal.isEmpty else { return nil }
            var M: Expr?, F: Expr?, d: Expr?, θ: Expr?
            if let m = all.take(#"\bmoment(?: of(?: the| a)? force)?(?: about (?:the )?(?:pivot|(?-i:[A-Z])|hinge))? (?:of |is |= ?)?\#(N) Nm\b"#) ?? all.take(#"\b\#(N) Nm\b"#) { M = PaperText.value(m[1]) }
            if let m = all.take(#"\b(?:force |weight )?(?:of )?(?:magnitude )?\#(N) N\b(?: force)?"#) { F = PaperText.value(m[1]) }
            if let m = all.take(#"\b(?:an? )?(?:angle )?(?:of )?\#(N)°"#) { θ = PaperText.value(m[1]) }
            let isSquare = all.take(#"\bat (?:a )?right[- ]angles?(?: to (?:the |a |an )?(?:\w+))?\b|\bperpendicular(?:ly)?(?: to (?:the |a |an |its )?(?:\w+))?(?! ?distance)\b"#) != nil
            if let m = all.take(#"\b(?:at |acts |acting |from |of |a |the |is |,)*(?:perpendicular )?(?:distance )?(?:of |is |from (?:the )?(?:pivot|hinge) (?:of|is) )?\#(N) m\b(?:[ -](?:long|away))?(?: (?:from|to|away from) (?:the |a |its )?(?:pivot|hinge|point (?-i:[A-Z])|(?-i:[A-Z])|fulcrum|axis|nut|centre of the nut)\b)?"#) { d = PaperText.value(m[1]) }
            // (The angle is with the rod: with anything else, it's the other ratio.)
            if let θ, Paper.size(θ) != 90 { guard all.take(#"\bto (?:the |a |an )?(?:rod|beam|lever|spanner|door|handle|bar|plank|arm|wrench|line)\b"#) != nil, !isSquare, Paper.size(θ) > 0, Paper.size(θ) < 180 else { return nil } }
            else { all.drop(#"\bto (?:the |a |an )?(?:rod|beam|lever|spanner|door|handle|bar|plank|arm|wrench)\b"#) }
            all.drop(#"\b(?:the )?(?:moment|force|perpendicular distance|distance)\b(?! (?:between|\d))|\b(?:about|from) (?:the )?(?:pivot|hinge|point|axis|fulcrum)\b|\b(?:at|on|to|of) (?:the )?end\b|\bpivot\b|\bneeded\b|\bproduces?\b|\bturning\b"#)
            guard all.hasNumbersLeft == false, Self.isDone(all) else { return nil }
            let slope = θ.flatMap { Paper.size($0) == 90 ? nil : $0 }
            let sine = slope.map { Expr.symbol("sin " + Paper.text($0) + "°") }, ratio = slope.map { Expr.function(.sin, $0) } ?? .one
            let why = slope == nil ? "" : "Only the part of the force at right angles to the rod turns it, so use sin."
            switch (goal, M, F, d) {
            case ("moment", nil, let F?, let d?):
                return told("moment", F * d * ratio, "N m", [Step("Multiply the force by the distance", "Moment = force × perpendicular distance from the pivot." + (why.isEmpty ? "" : " " + why), [MathLine(.symbol("M"), .multiply([n(F), n(d)] + (sine.map { [$0] } ?? []))), result("M", F * d * ratio)])])
            case ("distance", let M?, let F?, nil) where slope == nil:
                return told("distance", M / F, "m", [Step("Divide the moment by the force", "Moment = force × perpendicular distance, so turn it round.", [MathLine(.symbol("d"), .multiply([n(M), .power(n(F), .minusOne)])), result("d", M / F)])])
            case ("force", let M?, nil, let d?) where slope == nil:
                return told("force", M / d, "N", [Step("Divide the moment by the distance", "Moment = force × perpendicular distance, so turn it round.", [MathLine(.symbol("F"), .multiply([n(M), .power(n(d), .minusOne)])), result("F", M / d)])])
            default: return nil
            }
        }

        // MARK: Balanced on a pivot

        /// A rod by itself balances on a pivot right under its centre of mass, wherever that is.
        func balancePoint() -> Problem? {
            guard question.has(#"\bnon-? ?uniform\b"#), question.has(#"\bbalance[sd]?\b|\bequilibrium\b"#), question.has(#"\b(?:pivot|support)\b"#), !question.has(#"\b(?:supports|two|strings?|ropes?|particles?|load|placed|attached|child|man|woman|and C|hinge\w*)\b"#) else { return nil }
            var story = story, ask = ask
            guard let to = ask.take(#"^(?:the )?(?:distance|how far)(?: (?:of|from))?(?: is)? (?:the |its )?(?:centre of (?:mass|gravity))(?: of the \w+)? (?:is )?from (?-i:([A-Z]))\b"#), !ask.isLeft(#"[A-Za-z0-9]"#),
                  let m = story.take(#"\b(?:pivot|support)\b[^.¦]{0,24}?\b\#(Self.N) m from (?-i:([A-Z]))\b"#), let d = PaperText.value(m[1]),
                  let L = story.take(#"\b(?:length|(?-i:[A-Z]{2})) (?:of |is |= ?)?\#(Self.N) m\b"#).flatMap({ PaperText.value($0[1]) }) ?? (to[1] == m[2] ? d : nil), Paper.size(d) <= Paper.size(L) else { return nil }
            story.drop(#"\b\#(Self.N) (?:kg|N)\b"#)
            guard Self.isDone(story) else { return nil }
            let value = to[1] == m[2] ? d : Paper.worked(L - d)
            return told("distance from \(to[1])", value, "m", [Step("It balances under its centre of mass", "The weight and the push of the pivot are the only forces, so they act along the same line." + (to[1] == m[2] ? "" : " Take the distance from \(m[2]) from the whole length."), [MathLine(.symbol("d"), to[1] == m[2] ? n(d) : .add([n(L), .multiply([.minusOne, n(d)])]), n(value))].filter { _ in true })])
        }

        func balanced() -> Problem? {
            guard question.has(#"\bbalance[sd]?\b|\bequilibrium\b|\bhorizontal(?:ly)?\b|\blevel\b"#), question.has(#"\b(?:see-?saw|pivot\w*)\b"#), !question.has(#"\bsupports?\b|\bstrings?\b|\bhinge"#) else { return nil }
            // (Its own weight only stays out of it when the pivot's in the middle.)
            let isMiddle = question.has(#"\bpivot\w* (?:is )?(?:at|about) (?:its|the) (?:centre|midpoint|mid-point|middle)\b|\bsee-?saw\b"#)
            if question.has(#"\buniform\b|\b(?:beam|plank|rod|see-?saw) (?:of |has )(?:mass|weight)\b"#), !isMiddle || !question.has(#"\buniform\b|\bsee-?saw\b"#) { return nil }
            var story = story, ask = ask
            let N = Self.N
            story.drop(#"\b(?:(?:uniform|light) )?(?:beam|plank|rod|see-?saw)(?: (?:of|has|with) (?:a )?(?:mass|weight) (?:of )?\#(N) (?:kg|N))\b"#)
            // Each person or weight with where they are: "weight 300 N sits 1.5 m from the pivot".
            let place = #"\b(?:(?:has |have |with |of )?(?:a )?(?:weight|mass) (?:of |is )?|weighing |weighs )?\#(N) (N|kg)(?: (?!¦)[a-z]+){0,6}? \#(N) m(?: (?:from|to|away from|on|left|right|of|the|one|other|side|and|its|a|centre|middle|pivot))*"#
            var known: [(load: Expr, unit: String, far: Expr)] = []
            // "A seesaw 4 m long, pivoted at its centre, with someone sitting at one end": the end is half of that away.
            if isMiddle, let m = story.take(#"\b(?:see-?saw|beam|plank|rod)(?: AB)?(?: is| of| has)?(?: a)?(?: length)?(?: of)? \#(N) m(?: long)?\b"#), let L = PaperText.value(m[1]) {
                let half = Paper.text(Paper.worked(L * .half))
                story.rest = story.rest.replacingOccurrences(of: #"\b(?:at|on) (?:one|the other|the) end\b(?: of (?:it|the \w+))?"#, with: half + " m from the pivot", options: [.regularExpression, .caseInsensitive])
            }
            for m in story.takeAll(place) + ask.takeAll(place) {
                guard let load = PaperText.value(m[1]), let far = PaperText.value(m[3]) else { return nil }
                known.append((load, m[2], far))
            }
            guard known.count == 1 else { return nil }
            var load: Expr?, unit = known[0].unit, far: Expr?
            if let m = story.take(#"\b(?:(?:has |have |with |of )?(?:a )?(?:weight|mass) (?:of |is )?|weighing |weighs )?\#(N) (N|kg)\b"#) ?? ask.take(#"\b(?:(?:has |have |with |of )?(?:a )?(?:weight|mass) (?:of |is )?|weighing |weighs )?\#(N) (N|kg)\b"#) { load = PaperText.value(m[1]); guard m[2] == unit else { return nil } }
            else if let m = story.take(#"\b\#(N) m from (?:the |its )?(?:pivot|centre|middle)\b"#) ?? ask.take(#"\b\#(N) m from (?:the |its )?(?:pivot|centre|middle)\b"#) { far = PaperText.value(m[1]) }
            unit = known[0].unit
            let wantsFar = ask.take(#"^(?:perpendicular )?distance\b|^(?:how )?far\b"#) != nil, wantsLoad = !wantsFar && ask.take(#"^(?:weight|mass|force)\b"#) != nil
            for part in 0..<2 {
                var one = part == 0 ? story : ask
                one.drop(#"\b(?:second|other|another|first)(?: (?:child|person|boy|girl|side|mass|weight|end|force|block|man|woman))?\b|\bpivot\w*\b|\b(?:at|about) (?:its|the) (?:centre|midpoint|mid-point|middle)\b|\b(?:uniform|light)\b|\bside\b|\bfrom the centre\b|\bequilibrium\b|\bhorizontal(?:ly)?\b|\bthe (?:centre|middle)\b|\bso that\b|\bits (?:weight|mass)\b|\bdistance\b|\bforce\b"#)
                if part == 0 { story = one } else { ask = one }
            }
            guard Self.isDone(story, ask) else { return nil }
            let one = known[0], turning = Paper.worked(one.load * one.far)
            let moment = Step("Find the moment on the side you know", unit == "kg" ? "Multiply the mass by its distance from the pivot. Every weight has the same g in it, so g can be left out." : "Use moment = force × distance from the pivot.", [MathLine(.multiply([n(one.load), n(one.far)]), n(turning), suffix: unit == "kg" ? nil : "N m")])
            if wantsFar, let load, far == nil {
                return told("distance", turning / load, "m", [moment, Step("Make the other side's moment equal to it", "It balances, so the two are the same. Divide by the \(unit == "kg" ? "mass" : "force") on that side to get the distance.", [MathLine(.multiply([n(load), .symbol("d")]), n(turning)), result("d", turning / load)])])
            }
            if wantsLoad, let far, load == nil {
                return told(unit == "kg" ? "mass" : "weight", turning / far, unit, [moment, Step("Make the other side's moment equal to it", "It balances, so the two are the same. Divide by the distance on that side to get the \(unit == "kg" ? "mass" : "force").", [MathLine(.multiply([n(far), .symbol(unit == "kg" ? "m" : "W")]), n(turning)), result(unit == "kg" ? "m" : "W", turning / far)])])
            }
            return nil
        }

        // MARK: A beam held in two places

        /// A beam AB on two supports or strings, or hinged at one end and held up at the other, with loads on it.
        func beam() -> Problem? {
            guard question.has(#"\b(?:beam|rod|plank|bar|bridge|shelf|pole)\b"#), question.has(#"\b(?:supports?|supported|hinged|strings?|ropes?|cables?|trestles)\b"#), !question.has(#"°|\bangle\b|\bseesaw\b"#) else { return nil }
            var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
            // "Supports at A and at C".
            all.rest = all.rest.replacingOccurrences(of: #"(?<=\bat [A-Z]) and at (?=[A-Z]\b)"#, with: " and ", options: .regularExpression)
            all.rest = all.rest.replacingOccurrences(of: #"\b((?:supports|strings|ropes|cables|trestles)),(?= at [A-Z] and [A-Z]\b)"#, with: "$1", options: .regularExpression)
            let N = Self.N
            // Which way round: the ends are A and B unless they're called something else.
            var ask = ask
            let ends = question.text.matches(#"(?<=\b(?:beam|plank|pole) )[A-Z]{2}\b|(?<=\b(?:rod|bar) )[A-Z]{2}\b"#).first.map { $0.map(String.init) } ?? ["A", "B"]
            let start = ends[0], end = ends[1]
            var L: Expr?, own: Expr?
            if let m = all.take(#"\b(?:of |has |with |and )*(?:a )?length (?:of |is )?\#(N) m\b"#) ?? all.take(#"\b(?-i:\#(start)\#(end)) (?:is|=|has length) ?\#(N) m(?: long)?\b"#) ?? all.take(#"\b\#(N) m long\b"#) { L = PaperText.value(m[1]) }
            guard let L, Paper.size(L) > 0 else { return nil }
            let isUneven = all.take(#"\bnon-? ?uniform\b"#) != nil, isUniform = !isUneven && all.take(#"\buniform\b"#) != nil, isLight = all.take(#"\blight (?=(?:rod|beam|plank|bar))"#) != nil
            // Loads with their place on it.
            func place(_ far: String, _ from: String) -> Expr? {
                guard let far = PaperText.value(far), Paper.size(far) >= 0, Paper.size(far) <= Paper.size(L) else { return nil }
                return from == start ? far : (from == end ? Paper.worked(L - far) : nil)
            }
            var loads: [(weight: Expr, mass: Expr?, at: Expr)] = []
            func weight(_ size: Expr, _ unit: String) -> Expr { unit == "kg" ? Paper.worked(size * g) : size }
            let amount = #"(?:(?:of |has |with |and )*(?:a )?(?:mass|weight) (?:of |is )?|weighing |of )?\#(N) (kg|N)\b"#
            for m in all.takeAll(#"\b(?:a |the )?(?:load|particle|block|man|woman|child|boy|girl|box|person|object|mass|weight|crate|stone|painter|gymnast)(?: (?-i:[A-Z]))? \#(amount)(?: (?:is|and|which|who|placed|attached|stands|standing|sits|sitting|hangs|hung|suspended|fixed|at|on|the|it|beam|rod|plank|a|point|distance|to|from|of))*? \#(N) m from (?:the end )?(?-i:([A-Z]))\b"#) {
                guard let size = PaperText.value(m[1]), let at = place(m[3], m[4]) else { return nil }
                loads.append((weight(size, m[2]), m[2] == "kg" ? size : nil, at))
            }
            for m in all.takeAll(#"\b(?:a |the )?(?:load|particle|block|man|child|box|person|object|mass|weight)(?: (?-i:[A-Z]))? \#(amount)(?: (?:is|and|placed|attached|stands|sits|hangs|suspended|fixed|on|the|beam|rod|plank))* at (?:the end |the point )?(?-i:([A-Z]))\b"#) {
                guard let size = PaperText.value(m[1]), let at = place("0", m[3]) else { return nil }
                loads.append((weight(size, m[2]), m[2] == "kg" ? size : nil, at))
            }
            if let m = all.take(#"\b(?:of |has |with |and |a )*(?:mass|weight) (?:of |is )?\#(N) (kg|N)\b"#) ?? all.take(#"\b\#(N) (kg) (?=(?:beam|rod|plank|bar))"#), let size = PaperText.value(m[1]) {
                own = size
                var at = Paper.worked(L * .half)
                if let c = all.take(#"\bcentre of mass (?:of the \w+ )?(?:is |at |which is )*(?:a distance )?(?:of )?\#(N) m from (?-i:([A-Z]))\b"#) { guard !isUniform, let there = place(c[1], c[2]) else { return nil }; at = there } else if !isUniform { return nil }
                loads.insert((weight(size, m[2]), m[2] == "kg" ? size : nil, at), at: 0)
            }
            guard own != nil || isLight, !loads.isEmpty else { return nil }

            // Where it's held.
            var held: [(name: String, at: Expr)] = []
            func add(_ name: String) -> Bool {
                if name == start { held.append((name, .zero)); return true }
                if name == end { held.append((name, L)); return true }
                // "AC = 1 m", "C is 1 m from A", "DB = 2 m".
                if let m = all.take(#"\b(?-i:(\#(start)\#(name)|\#(name)\#(start)|\#(name)\#(end)|\#(end)\#(name))) ?(?:=|is) ?\#(N) m\b"#), let at = place(m[2], m[1].contains(start) ? start : end) { held.append((name, at)); return true }
                if let m = all.take(#"\b(?-i:\#(name)),? (?:is |which is |where it is )?\#(N) m from (?-i:([A-Z]))\b"#), let at = place(m[1], m[2]) { held.append((name, at)); return true }
                return false
            }
            let holders = #"(?:supports?|strings?|ropes?|cables?|trestles|vertical (?:strings|ropes|cables))"#
            let isHinged = all.take(#"\b(?:is )?(?:freely |smoothly )?(?:hinged|pivoted) (?:at|to a (?:vertical )?wall at) (?:one end|its end (?-i:[A-Z])|(?:the end )?(?-i:\#(start)))\b"#) != nil
            if isHinged {
                guard all.take(#"\b(?:held |kept |is |and |in |a )*(?:horizontal(?:ly)?|equilibrium)?(?: position)? ?(?:by |with )(?:a |means of a )?(?:light )?(?:inextensible )?vertical (?:string|rope|cable|wire)(?: (?:attached|fixed|tied))?(?: to)?(?: (?:it|the rod|the beam))?(?: at)? (?:the other end|its other end|(?:the end )?(?-i:\#(end)))\b"#) != nil else { return nil }
                held = [(start, .zero), (end, L)]
            } else if all.take(#"\b(?:\#(holders)|supported|rests?|resting|suspended|held|hangs)(?: (?:horizontally|horizontal|in|a|position|on|two|vertical|smooth|by|light|inextensible|strings|supports|ropes|cables|attached|placed|equilibrium|and|at|to|the|one))* (?:at |to )?(?:each end|its ends|the ends|both ends|each of its ends|either end)\b(?: (?-i:\#(start)) and (?-i:\#(end)))?"#) != nil { held = [(start, .zero), (end, L)] }
            else if let m = all.take(#"\b(?:\#(holders)|supported|rests?|resting|suspended|held)(?: (?:horizontally|horizontal|in|a|position|on|two|vertical|smooth|by|light|inextensible|strings|supports|ropes|cables|attached|placed|equilibrium|and|to|its ends|the points|points|pivots))*(?: at| to)?(?: the)?(?: points?)? (?-i:([A-Z])) and (?-i:([A-Z]))\b"#) { guard m[1] != m[2], add(m[1]), add(m[2]) else { return nil } }
            guard held.count == 2, held[0].at != held[1].at else { return nil }

            // What's asked: the force at one of them.
            guard ask.isLeft(#"^(?:normal |vertical )?(?:reactions?(?: force)?|tension|force)\b"#) else { return nil }
            var wanted: Int?
            if let m = ask.take(#"\b(?:at|on|from|of)(?: the)?(?: support| string| rope| point| beam| rod)*(?: at| to| attached to)* (?-i:([A-Z]))\b"#) { wanted = held.firstIndex { $0.name == m[1] }; guard wanted != nil else { return nil } }
            else if isHinged, ask.isLeft(#"^tension\b"#) { wanted = 1 }
            guard let wanted, !ask.isLeft(#"\breactions\b|\beach\b|\bboth\b|\band\b"#) else { return nil }
            all.drop(#"\b(?:normal |vertical )?(?:reaction|tension|force)(?: force)?\b(?: (?:exerted|acting))?|\b(?:in|at|on|by|of|from) (?:the )?(?:support|string|rope|cable)s?\b|\b(?:in )?equilibrium\b|\bhorizontal(?:ly)?\b|\b(?:smooth|vertical|light|two)\b|\b(?:supports?|strings?)\b(?= ¦| \.| at)|\bat (?-i:[A-Z])\b|\bposition\b"#)
            guard Self.isDone(all) else { return nil }

            // Moments about the other one.
            let other = held[1 - wanted], span = Paper.worked(held[wanted].at - other.at)
            var turning = Expr.zero, terms: [Expr] = []
            for load in loads {
                let arm = Paper.worked(load.at - other.at)
                turning = Paper.worked(turning + load.weight * arm)
                if arm != .zero { terms.append(.multiply((load.mass.map { [n($0), n(g)] } ?? [n(load.weight)]) + [n(arm)])) }
            }
            let R = Paper.worked(turning / span)
            // (It would lift off: the beam tips instead.)
            guard Paper.size(R) > 0, Paper.size(Paper.worked(loads.map(\.weight).reduce(.zero, +) - R)) >= 0, !terms.isEmpty else { return nil }
            let name = isHinged ? "T" : "R"
            return told(isHinged || question.has(#"\btension\b"#) ? "tension" : "reaction", R, "N", [Step("Take moments about \(other.name)", "The force at \(other.name) has no moment there, so it drops out. " + (own != nil && isUniform ? "The weight of a uniform beam acts at its middle. " : "") + (loads.contains { $0.mass != nil } ? gravity : ""), [MathLine(.multiply([n(span), .symbol(name)]), terms.count == 1 ? terms[0] : .add(terms)), result(name, R)])])
        }
    }
}
