import Foundation

/// Motion given as a formula in t: s = t³ − 6t² + 9t, v = 6t − 3t², a = 6t − 2 with a value to start from.
/// Differentiate to go from displacement to velocity to acceleration, and integrate to come back, with where it's at rest,
/// the greatest velocity or height, and how far it goes counting any turning back.
enum ChangingMotion {
    static func problem(_ input: String) -> Problem? {
        guard input.contains("t") || input.contains("x"), input.contains("=") || input.contains("(") , input.count <= 700 else { return nil }
        // Metres and seconds only: with v in km/h or t in minutes, a time turned into seconds isn't the t of the formula.
        guard !hasOtherUnits(input) else { return nil }
        let question = PaperText(input)
        guard !question.has(PaperText.argued), !question.has(#"\b(?:parametric|tangent|normal to|gradient|population|temperature|volume|radius|£|two particles|collid\w*|meets?|another|other particle|second particle|force|mass|kg)\b|(?<![A-Za-z])[2-9]?[ij]\b(?= ?[-+=.]|$)|[Σ∫]"#) else { return nil }
        // The only inequality it can have says when the formula holds: "t ≥ 0", "0 ≤ t ≤ 6".
        let times = #"(?<![\d.])0 ?[≤<]=? ?t(?: ?[≤<]=? ?\#(PaperText.number))?|(?<![A-Za-z])t ?[≥>]=? ?0(?!\d|\.\d)"#
        guard question.text.replacingOccurrences(of: times, with: " ", options: .regularExpression).range(of: "[<>≤≥]", options: .regularExpression) == nil else { return nil }
        return Reader(question, input)?.answer()
    }

    /// Whether anything is measured in something other than metres and seconds. (h may be a height.)
    private static func hasOtherUnits(_ input: String) -> Bool {
        input.range(of: #"(?<![A-Za-z])(?:km|cm|mm|kmh|kph|mph|kilomet\w*|centimet\w*|millimet\w*|miles?|feet|hours?|hrs?|minutes?|mins?|days?)(?![A-Za-z])"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private struct Reader {
        let question: PaperText, input: String
        var story: PaperText, ask: PaperText
        /// The one that's given, and its formula.
        var letter = "", rule = Expr.zero, variable = "t"
        /// 0 for a displacement or height, 1 for a velocity, 2 for an acceleration.
        var level = 0
        /// Values it has at a time: v = 5 when t = 0.
        var conditions: [(level: Int, t: Expr, value: Expr)] = []
        /// "0 ≤ t ≤ 6": the motion the formula is for ends then.
        var end: Expr?

        private static let formula = #"(?:[-(] ?)*(?:\d|t|x|√|sin|cos|e\^|π)(?:[-+()/\d ^√πtx·×]|\.(?=\d)|sin|cos|e\^)*"#

        init?(_ question: PaperText, _ input: String) {
            self.question = question
            self.input = input
            var text = question
            text.rest = text.rest.replacingOccurrences(of: PaperText.forms, with: " ", options: [.regularExpression, .caseInsensitive])
            // "ds/dt", "v = ds/dt": what each is, which goes without saying.
            text.rest = text.rest.replacingOccurrences(of: #"\bv ?= ?d[sx] ?/ ?dt\b|\ba ?= ?dv ?/ ?dt\b"#, with: " ", options: .regularExpression)
            guard let start = text.rest.range(of: #"(?:^|(?<=[.?!,;:] )|(?<=\band )|(?<=\bhence ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) ?? text.rest.range(of: #"^d[svx] ?/ ?dt when\b"#, options: .regularExpression).map({ $0.lowerBound..<$0.lowerBound }) else { return nil }
            ask = PaperText.piece(String(text.rest[start.upperBound...]))
            story = PaperText.piece(String(text.rest[..<start.lowerBound]))
            guard ask.rest.range(of: #"[.?;,] (?:and |hence )?"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
            // The formula, wherever it's said.
            for part in 0..<2 where letter.isEmpty {
                var one = part == 0 ? story : ask
                if let m = one.take(#"(?<![A-Za-z/])(?-i:([sxhydrva]))(?: ?\(t\))? ?= ?(?=(?:sin|cos|[-+()/\d. ^√π])*(?:t|x|e\^))(\#(Self.formula))(?= ?(?:[,.;?]|$|\b(?:mps|mpss|m|metres|and|when|where|for|after|find|with|at|is|N)\b))(?: ?(?:mpss|mps|metres|m)\b)?"#, cased: true),
                   let expr = Parser.expression(m[2]), expr.symbols == ["t"] || (expr.symbols == ["x"] && ["y", "h"].contains(m[1])) {
                    letter = m[1]; rule = expr
                    variable = expr.symbols.first!
                }
                if part == 0 { story = one } else { ask = one }
            }
            // "It has acceleration (6t − 4) mpss", "its velocity at time t s is 3t^2 − 2 mps".
            if letter.isEmpty, let m = story.take(#"\b(acceleration|velocity|displacement)(?: (?:from O|of (?:the|a|an) \w+(?: (?-i:[A-Z]))?|of (?-i:[A-Z])|at time t(?: s| seconds)?|after t(?: s| seconds)?))*,? (?:is |of |given by |= ?)*\(?(\#(Self.formula))\)? ?(?:mpss|mps|metres|m)\b"#), let expr = Parser.expression(m[2].filter { $0 == ")" }.count > m[2].filter { $0 == "(" }.count ? String(m[2].dropLast(m[2].hasSuffix(" ") ? 2 : 1)) : m[2]), expr.symbols == ["t"] {
                rule = expr
                letter = ["a": "a", "v": "v", "d": "s"][String(m[1].lowercased().prefix(1))]!
            }
            guard !letter.isEmpty else { return nil }
            level = letter == "v" ? 1 : (letter == "a" ? 2 : 0)
            // A path of a ball in x isn't motion in t: only how high it goes.
            if variable == "x", !question.has(#"\b(?:path|height|ball|arch|bridge|trajectory)\b"#) { return nil }
            if letter == "y", variable == "t", !question.has(#"\bheight\b"#) { return nil }
            func levelOf(_ letter: String) -> Int { letter == "v" ? 1 : (letter == "a" ? 2 : 0) }
            let N = PaperText.number
            if let m = story.take(#"(?:\b(?:for|where|when|in the interval) )?\(?(?<![\d.])0 ?[≤<]=? ?t ?[≤<]=? ?\#(N)(?: s\b)?\)?"#) {
                guard variable == "t", let last = PaperText.value(m[1]), Paper.size(last) > 0 else { return nil }
                end = last
            }
            // "When t = 0, v = 5 and s = 0": both of them then.
            if let m = story.take(#"\b(?:when|at) (?:time )?t ?= ?\#(N)(?: s)?,? (?-i:([svx])) ?= ?\#(N)(?: mps| m)?(?:,? and |, )(?-i:([svx])) ?= ?\#(N)(?: mps| m)?\b"#) ?? story.take(#"()(?<![A-Za-z])(?-i:([svx])) ?= ?\#(N)(?: mps| m)?(?:,? and |, )(?-i:([svx])) ?= ?\#(N)(?: mps| m)?,? (?:when|at) t ?= ?0(?: s)?\b"#), m[2] != m[4] {
                guard let t = m[1].isEmpty ? .zero : PaperText.value(m[1]), let one = PaperText.value(m[3]), let other = PaperText.value(m[5]) else { return nil }
                conditions.append((levelOf(m[2]), t, one)); conditions.append((levelOf(m[4]), t, other))
            }
            while let m = story.take(#"(?:\b(?:when|at) )?(?<![A-Za-z])t ?= ?\#(N)(?: s)?,? (?:the )?(?:then )?(?-i:([svx])) ?= ?\#(N)(?: mps| m)?\b"#), conditions.count < 3 {
                guard let t = PaperText.value(m[1]), let value = PaperText.value(m[3]) else { return nil }
                conditions.append((levelOf(m[2]), t, value))
            }
            while let m = story.take(#"(?<![A-Za-z])(?-i:([svx])) ?= ?\#(N)(?: mps| m)?,? (?:when|at|and) t ?= ?\#(N)(?: s)?\b"#), conditions.count < 3 {
                guard let value = PaperText.value(m[2]), let t = PaperText.value(m[3]) else { return nil }
                conditions.append((levelOf(m[1]), t, value))
            }
            // "At t = 0, P is at the origin with velocity 5 mps", "when t = 0, it is moving with speed 5 mps in the positive direction".
            if let m = story.take(#"\b(?:when|at) (?:time )?t ?= ?0(?: s)?,? (?:the \w+|it|P)(?: (?:is|has|leaves|passes through))?(?: (?:at |through )?(the (?:fixed )?(?:point|origin) ?O?|(?-i:O)))?,? ?(?:and )?(?:is )?(?:moving |travelling )?(?:with |has )?(?:a )?(velocity|speed)(?: of)? \#(N) mps\b(?: in the (?:positive (?:x-? ?)?direction|direction of (?:x )?increasing(?: x)?))?"#), let value = PaperText.value(m[3]) {
                guard m[2].lowercased() == "velocity" || !m[3].hasPrefix("-"), !story.isLeft(#"\b(?:negative|decreasing|towards)\b"#) else { return nil }
                conditions.append((1, .zero, value))
                if !m[1].isEmpty { conditions.append((0, .zero, .zero)) }
            }
            // "When t = 0 its velocity is 3 mps", "the velocity of P is 8 mps when t = 0", at any time.
            if let m = story.take(#"\b(?:when|at) (?:time )?t ?= ?\#(N)(?: s)?,? (?:its |the )?(velocity|acceleration)(?: of (?:the \w+|(?-i:[A-Z])))? (?:is |was |= ?)\#(N) (mps|mpss)\b(?! in)"#), let t = PaperText.value(m[1]), let value = PaperText.value(m[3]) {
                guard (m[2].lowercased() == "velocity") == (m[4].lowercased() == "mps") else { return nil }
                conditions.append((m[4].lowercased() == "mps" ? 1 : 2, t, value))
            } else if let m = story.take(#"\b(?:its |the )?(velocity|acceleration)(?: of (?:the \w+|(?-i:[A-Z])))? (?:is |was |= ?)\#(N) (mps|mpss),? (?:when|at) (?:time )?t ?= ?\#(N)(?: s)?\b"#), let value = PaperText.value(m[2]), let t = PaperText.value(m[4]) {
                guard (m[1].lowercased() == "velocity") == (m[3].lowercased() == "mps") else { return nil }
                conditions.append((m[3].lowercased() == "mps" ? 1 : 2, t, value))
            }
            if story.take(#"\b(?:starts?|starting|moves|moving) from rest (?:at|from) (?:the (?:fixed )?(?:point|origin) ?O?|(?-i:O))(?![A-Za-z])"#) != nil { conditions.append((1, .zero, .zero)); conditions.append((0, .zero, .zero)) }
            if story.take(#"\b(?:is )?(?:initially at rest|starts from rest|at rest when t ?= ?0|at rest initially)\b"#) != nil { conditions.append((1, .zero, .zero)) }
            if story.take(#"\b(?:(?:particle |P |it |object |body )?(?:is |starts |starting )?(?:initially |starts |starting ))(?:at|from) (?:the (?:fixed )?(?:point|origin) ?O?|(?-i:O))\b(?! (?:when|at) )|\b(?:is |starts |starting |initially |when t ?= ?0,? )*(?:at|from|passes through) (?:the (?:fixed )?(?:point|origin) ?O?|(?-i:O))(?: (?:when|at) (?:time )?t ?= ?0| initially)\b"#) != nil { conditions.append((0, .zero, .zero)) }
            if story.take(#"\b(?:when|at) (?:time )?t ?= ?0(?: s)?,? (?:the \w+|it|P) (?:is at|passes through|leaves) (?:the (?:fixed )?(?:point|origin) ?O?|(?-i:O))(?![A-Za-z])"#) != nil { conditions.append((0, .zero, .zero)) }
            else if story.take(#"\b(?:the \w+ |it |(?-i:[A-Z]) )(?:is at|passes through|leaves) (?:the (?:fixed )?(?:point|origin)(?: O)?|(?-i:O)),? (?:when|at) (?:time )?t ?= ?0(?: s)?\b"#) != nil { conditions.append((0, .zero, .zero)) }
            if story.take(#"\b(?:when|at) (?:time )?t ?= ?0(?: s)?,? (?:the \w+|it|P) is (?:instantaneously )?at rest\b"#) != nil { conditions.append((1, .zero, .zero)) }
            if let m = story.take(#"\b(?:has |with )?(?:an )?initial (?:velocity|speed) (?:of |is )?\#(N) mps\b"#), let value = PaperText.value(m[1]) { conditions.append((1, .zero, value)) }
        }

        private func n(_ value: Expr) -> Expr { Paper.shown(value) }
        private var decimals: Bool { question.has(#"\d\.\d"#) }
        private func unit(_ level: Int) -> String? { question.has(#"\bmetres?\b|\bmps\b|\bmpss\b|\bm\b"#) ? ["m", "m/s", "m/s²"][level] : nil }
        private func name(_ level: Int) -> String { level == self.level ? letter : (level == 1 ? "v" : (level == 2 ? "a" : (["s", "x", "h", "y"].contains(letter) ? letter : "s"))) }

        private func tidy(_ expr: Expr) -> Expr { Simplify.run(Simplify.expand(Simplify.run(expr))) }
        /// (Angles that change with time are in radians, so a sine that's left is worked out here, before anything takes it for degrees.)
        private func at(_ expr: Expr, _ t: Expr) -> Expr {
            MathSettings.$angles.withValue(.radians) {
                let value = Simplify.run(expr.substituting(variable, with: t))
                return value.containsTrig ? .number(.real(value.evaluate() ?? .nan)) : value
            }
        }
        private func size(_ expr: Expr, _ t: Double) -> Double { MathSettings.$angles.withValue(.radians) { expr.substituting(variable, with: .number(.real(t))).evaluate() } ?? .nan }

        /// How its values run: degree 1, 2 or 3 in t, or nil for anything else.
        private func degree(_ expr: Expr) -> Int? {
            var next = tidy(expr), count = 0
            while !next.symbols.isEmpty { guard count < 5 else { return nil }; next = tidy(MathSettings.$angles.withValue(.radians) { Calculus.derivative(next, variable) }); count += 1 }
            return count
        }

        private func rate(_ expr: Expr) -> Expr { tidy(MathSettings.$angles.withValue(.radians) { Calculus.derivative(expr, variable) }) }
        /// The integral with no constant, for powers of t (and what the calculus knows).
        private func whole(_ expr: Expr) -> Expr? { MathSettings.$angles.withValue(.radians) { Integration.antiderivative(tidy(expr), variable) }.map { tidy($0.result) } }

        /// The times when it's 0, none before the start. Nil where they can't be found exactly.
        private func zeros(_ expr: Expr) -> [Expr]? {
            guard let degree = degree(expr) else { return nil }
            if degree == 0 { return [] }
            if degree <= 2 {
                // (No real answer: it's never 0.)
                guard let found = GivenFormula.solve(expr, .zero, "t", isWanted: true) else {
                    guard degree == 2 else { return nil }
                    let a = size(expr, 0), b = size(expr, 1), c = size(expr, 2), second = (c - 2 * b + a) / 2, first = b - a - second
                    return first * first - 4 * second * a < 0 || (first >= 0 && a > 0 && second > 0) ? [] : nil
                }
                return found.values.filter { Paper.size($0) >= -1e-12 }
            }
            // t comes out of all of it.
            guard degree == 3, at(expr, .zero) == .zero else { return nil }
            guard let rest = zeros(tidy(Simplify.expand(.multiply([expr, .power(.symbol("t"), .minusOne)])))) else { return nil }
            return [.zero] + rest.filter { Paper.size($0) > 1e-12 }
        }

        private func isDone(_ story: PaperText, _ ask: PaperText) -> Bool {
            var left = ask
            left.drop(#"\b(?:the|an?|is|are|it|its|of|for|and|with|has|have|by|in|to|on|at|from|if|then|particle|ball|object|body|car|point|when|this|that|which|time|t|x|s|v|a|h|y|m|motion|does|do|will|expression|terms|as|function|value|instant|instantaneously|momentarily|moving|P|Q|O|above|ground|reached|reaches|by|travelled|travels|moves|taken|subsequently|first|seconds?|metres|mps|mpss|vector)\b|[()]"#)
            if left.isLeft(#"[a-z0-9=]"#) { return false }
            var told = story
            told.drop(#"\b(?:for |where |when )?t ?[≥>]=? ?0\b|(?<![\d.])0 ?[≤<]=? ?t\b"#)
            return !told.hasNumbersLeft && !told.isLeft(#"=|\b(?:again|returns?|constant acceleration|graph|until|then|hits?|lands?|after)\b(?! t\b)"#)
        }

        func answer() -> Problem? {
            var ask = ask
            let N = PaperText.number
            // The derivative by name: "Find ds/dt when t = 2".
            var goal = -1, isSpeed = false, isDistance = false, isDerivative = false
            if let m = ask.take(#"\bd([svxhy]) ?/ ?dt\b"#) {
                guard m[1] == letter, variable == "t" else { return nil }
                goal = level + 1; isDerivative = true
            }
            // Between two times, or in the first few seconds.
            var span: (Expr, Expr)?
            if let m = ask.take(#"\b(?:between|from)(?: the times?)? t ?= ?\#(N)(?: s)? (?:and|to) t ?= ?\#(N)(?: s)?\b"#), let a = PaperText.value(m[1]), let b = PaperText.value(m[2]) { span = (a, b) }
            else if let m = ask.take(#"\b(?:in|during|over|for) (?:the )?first \#(N) s\b(?: of (?:its|the) motion)?"#), let b = PaperText.value(m[1]) { span = (.zero, b) }
            else if let m = ask.take(#"\b(?:in|during) the interval 0 ?≤ ?t ?≤ ?\#(N)"#), let b = PaperText.value(m[1]) { span = (.zero, b) }
            // Back where it started.
            let isBack = ask.take(#"\b(?:when |at which |that |before |until |for |taken |to )*(?:it |the \w+ |(?-i:[A-Z]) )?(?:first |next )?(?:returns?|is back|gets back|comes back|to return)(?: to| at)? (?:its (?:starting|initial|original) (?:point|position)|the (?:fixed )?(?:point|origin)(?: O)?|(?-i:O)|where it started)(?![A-Za-z])"#) != nil
            // "The range of values of t for which the velocity is negative."
            var side = 0
            if ask.take(#"\b(?:range|set|interval|values?)(?: of(?: values of)?)?(?: t| time)?,? (?:for|during|in) which (?:the |its )?velocity(?: of (?:the \w+|(?-i:[A-Z])))? is negative\b|\b(?:range|set|interval|values?)(?: of(?: values of)?)?(?: t| time)?,? (?:for|during|in) which (?:it|the \w+|(?-i:[A-Z])) (?:is )?(?:moving|moves|travelling|travels) in the negative(?: x-?)? ?direction\b"#) != nil { side = -1 }
            else if ask.take(#"\b(?:range|set|interval|values?)(?: of(?: values of)?)?(?: t| time)?,? (?:for|during|in) which (?:the |its )?velocity(?: of (?:the \w+|(?-i:[A-Z])))? is positive\b|\b(?:range|set|interval|values?)(?: of(?: values of)?)?(?: t| time)?,? (?:for|during|in) which (?:it|the \w+|(?-i:[A-Z])) (?:is )?(?:moving|moves|travelling|travels) in the positive(?: x-?)? ?direction\b"#) != nil { side = 1 }
            // (Its greatest speed one way is its greatest velocity.)
            let isForward = ask.take(#"\bin the (?:positive(?: x-?)? ?direction|direction of (?:x )?increasing(?: x)?)\b"#) != nil
            // "How far P is from O when t = 3": the size of its displacement.
            let isFromO = ask.take(#"\b(?:the )?distance(?: of (?:the \w+|(?-i:[A-Z])))?(?: is)? from (?:the (?:fixed )?(?:point|origin)(?: O)?|(?-i:O)|its starting point)(?![A-Za-z])|\b(?:how )?far (?:is )?(?:the \w+|it|(?-i:[A-Z])) (?:is )?from (?:the (?:fixed )?(?:point|origin)(?: O)?|(?-i:O)|its starting point)(?![A-Za-z])"#) != nil
            // Its greatest or least.
            let isMost = ask.take(#"\b(?:the )?(?:maximum|greatest|highest|largest)(?: value of)?\b"#) != nil, isLeast = !isMost && ask.take(#"\b(?:the )?(?:minimum|least|lowest)(?: value of)?\b"#) != nil
            // At rest; when something's nothing.
            let isGrounded = letter == "h" && ask.take(#"\b(?:when |before |for |to |until |taken |at which |that )*(?:it |the \w+ )?(?:to )?(?:hits?|reach(?:es)?|lands? on|strikes?|returns? to) the ground\b"#) != nil
            let isAtRest = ask.take(#"\b(?:is |comes |are )?(?:instantaneously |momentarily )?(?:at|to) (?:instantaneous )?rest\b|\bv ?= ?0\b|\b(?:its |the )?velocity (?:is|of the \w+ is) (?:zero|0)\b|\bstops?\b|\bchanges direction\b|\bis not moving\b"#) != nil
            let isStill = ask.take(#"\b(?:its |the )?acceleration (?:is|of the \w+ is) (?:zero|0)\b|\ba ?= ?0\b"#) != nil
            // The moment.
            var time: Expr?
            if let m = ask.take(#"\b(?:when |at |time |after |where )*t ?= ?\#(N)(?: s)?\b"#) ?? ask.take(#"\b(?:after|at) \#(N) s\b"#) { time = PaperText.value(m[1]) }
            let isInitial = ask.take(#"\binitial(?:ly)?\b"#) != nil
            if isInitial { guard time == nil else { return nil }; time = .zero }
            if isFromO { guard goal < 0, span == nil, !isMost, !isLeast, !isBack, side == 0 else { return nil }; goal = 0 }
            else if side != 0 { guard goal < 0, span == nil, time == nil, !isMost, !isLeast, !isAtRest, !isStill, !isBack else { return nil }; goal = 1 }
            else if goal < 0 {
                if ask.take(#"\b(?:the )?acceleration\b|(?<![A-Za-z])(?-i:a)(?![A-Za-z])(?! (?:particle|ball|function))"#) != nil { goal = 2 }
                else if ask.take(#"\b(?:the )?velocity\b|(?<![A-Za-z])(?-i:v)(?![A-Za-z])"#) != nil { goal = 1 }
                else if ask.take(#"\b(?:the )?speed\b"#) != nil { goal = 1; isSpeed = !isForward }
                else if ask.take(#"\b(?:the )?(?:total )?distance\b"#) != nil { goal = 0; isDistance = true }
                else if ask.take(#"\b(?:the )?(?:displacement|position|height)\b(?: from O)?|(?<![A-Za-z])(?-i:[sxhy])(?![A-Za-z])"#) != nil { goal = 0 }
                else if ask.take(#"\b(?:the )?(?:values? of t|times?|when)\b"#) != nil { goal = 3 }
            } else if isAtRest || isStill || span != nil || isMost || isLeast { return nil }
            guard goal >= 0, isDone(story, ask), goal <= 3, !isForward || goal == 1 && isMost else { return nil }
            // All of its motion, when nothing less is asked for; and nothing's known of it after that.
            if let end {
                if isDistance, span == nil, time == nil, !isMost, !isLeast, !isAtRest, !isStill { span = (.zero, end) }
                guard Paper.size(time ?? .zero) <= Paper.size(end), Paper.size(span?.1 ?? .zero) <= Paper.size(end) else { return nil }
            }

            var steps: [Step] = []
            /// Down from what's given to a rate, or up to a total with its constant found.
            func formula(_ wanted: Int) -> Expr? {
                var current = rule, at = level
                while at < wanted {
                    let before = current
                    current = rate(current); at += 1
                    steps.append(Step(at == 1 ? "Differentiate for the velocity" : "Differentiate for the acceleration", (at == 1 ? "Velocity is how fast the displacement changes." : "Acceleration is how fast the velocity changes.") + " " + Calculus.words([before], variable), [MathLine(.symbol(name(at)), .symbol("d\(name(at - 1))/dt"), current)]))
                }
                while at > wanted {
                    at -= 1
                    guard let total = whole(current), let known = conditions.first(where: { $0.level == at }) else { return nil }
                    let constant = Paper.worked(known.value - self.at(total, known.t))
                    guard constant.number != nil else { return nil }
                    current = tidy(total + constant)
                    steps.append(Step(at == 1 ? "Integrate for the velocity" : "Integrate for the displacement", "Add one to each power and divide by the new power. Don't forget the constant.", [MathLine(.symbol(name(at)), total + .symbol("c"))]))
                    steps.append(Step("Find the constant", "Put in what you're told: \(name(at)) = \(Paper.text(known.value)) when t = \(Paper.text(known.t)).", [MathLine(.symbol("c"), n(constant)), MathLine(.symbol(name(at)), current)]))
                }
                return current
            }
            /// The first time after the start that it's back where it began.
            func back(_ goal: Int, _ isPlain: Bool) -> Problem? {
                guard goal == 3, isPlain, end == nil else { return nil }
                var place = rule
                if level == 2 { guard let v = formula(1) else { return nil }; place = v }
                if level > 0 {
                    guard let total = whole(place) else { return nil }
                    place = total
                    steps.append(Step("Integrate for the displacement from the start", "Add one to each power and divide by the new power. It starts from nothing, so there's no constant.", [MathLine(.symbol("s"), place)]))
                } else {
                    let first = Paper.worked(at(rule, .zero))
                    if first != .zero { place = tidy(rule - first); steps.append(Step("Take off where it starts", "\(name(0)) = \(Paper.text(first)) when t = 0.", [MathLine(rule, n(first))])) }
                }
                guard at(place, .zero) == .zero, let all = zeros(place) else { return nil }
                let later = all.filter { Paper.size($0) > 1e-9 }.sorted { Paper.size($0) < Paper.size($1) }
                guard let first = later.first else { return nil }
                steps.append(Step("Put the displacement equal to 0", "Back at the start it's zero again. One answer is the time it set off, so take the other.", [MathLine(place, .zero), MathLine(.symbol("t"), Paper.answer(first, decimals: decimals).value)]))
                return Paper.told("time", first, unit: "seconds", decimals: decimals, steps, text: input)
            }
            if isBack { return back(goal, time == nil && span == nil && !isMost && !isLeast && !isAtRest && !isStill && !isDistance) }
            func told(_ level: Int, _ value: Expr, as title: String? = nil) -> Problem? {
                Paper.told(title ?? ["displacement", "velocity", "acceleration"][level], value, unit: isDerivative ? nil : unit(level), decimals: decimals, steps, text: input)
            }
            func put(_ t: Expr, _ expr: Expr, _ level: Int) -> Expr {
                let value = Paper.worked(at(expr, t))
                steps.append(Step("Put in \(variable) = \(Paper.text(t))", "Put it into the formula for \(name(level)).", [MathLine(.symbol(name(level)), GivenFormula.shown(expr.substituting(variable, with: n(t))), Engine.presentNumber(value, decimals: decimals).0)]))
                return value
            }
            /// The times it's 0, as a step.
            func when(_ expr: Expr, _ level: Int, _ why: String) -> [Expr]? {
                guard let times = zeros(expr)?.filter({ Paper.size($0) <= end.map(Paper.size) ?? .infinity }), !times.isEmpty else { return nil }
                steps.append(Step(why, "Solve for t. A time before the start doesn't count.", [MathLine(expr, .zero)] + times.map { MathLine(.symbol("t"), Paper.answer($0, decimals: decimals).value) }))
                return times
            }

            // How far it goes: the total between two times, turning round counted.
            if goal == 0, let span, !isMost, !isLeast, !isAtRest, !isStill {
                guard time == nil, Paper.size(span.0) >= 0, Paper.size(span.0) < Paper.size(span.1) else { return nil }
                guard let velocity = level == 1 ? rule : (level == 0 ? rate(rule) : formula(1)) else { return nil }
                guard let place = level == 0 ? rule : whole(velocity) else { return nil }
                guard let turns = zeros(velocity) else { return nil }
                let inside = turns.filter { Paper.size($0) > Paper.size(span.0) + 1e-9 && Paper.size($0) < Paper.size(span.1) - 1e-9 }
                    // (Only where it really changes sign.)
                    .filter { size(velocity, Paper.size($0) - 1e-4) * size(velocity, Paper.size($0) + 1e-4) < 0 }
                let isTotal = isDistance, marks = [span.0] + (isTotal ? inside : []) + [span.1]
                if level == 0 {
                    if isTotal { steps.append(Step("Differentiate for the velocity", "It turns round where the velocity is zero. " + Calculus.words([rule], variable), [MathLine(.symbol("v"), velocity)])) }
                } else { steps.append(Step("Integrate the velocity", "The displacement is the area under the velocity. Add one to each power and divide by the new power.", [MathLine(.symbol(name(0)), place)])) }
                if isTotal, !turns.isEmpty { steps.append(Step("When does it turn round?", "Put the velocity equal to zero and solve. " + Calculus.solvingWords(velocity, "t"), turns.map { MathLine(.symbol("t"), Paper.answer($0, decimals: decimals).value) })) }
                let places = marks.map { Paper.worked(at(place, $0)) }
                steps.append(Step(isTotal && !inside.isEmpty ? "Find where it is at each of those times" : "Put in the two times", isTotal && !inside.isEmpty ? "Put in the start, each time it turns and the end." : "Put each one into the formula for \(name(0)).", zip(marks, places).map { MathLine(.symbol("\(name(0))(\(Paper.text($0)))"), Paper.answer($1, decimals: decimals).value) }))
                var total = Expr.zero, parts: [Expr] = []
                for index in places.indices.dropFirst() {
                    var part = Paper.worked(places[index] - places[index - 1])
                    if isTotal, Paper.size(part) < 0 { part = Paper.worked(-part) }
                    parts.append(part); total = Paper.worked(total + part)
                }
                steps.append(Step(parts.count > 1 ? "Add the distances" : "Take one from the other", parts.count > 1 ? "Each stretch counts as positive, whichever way it goes." : "Where it ends, minus where it starts.", [parts.count > 1 ? MathLine(.add(parts.map { Paper.answer($0, decimals: decimals).value }), Paper.answer(total, decimals: decimals).value) : MathLine(Paper.answer(total, decimals: decimals).value)]))
                return told(0, total, as: isTotal ? "distance" : "displacement")
            }
            guard span == nil, !isDistance || goal == 0 && level != 0 || goal == 0 else { return nil }

            // When it's at rest, or not speeding up.
            if isGrounded {
                guard goal == 3, time == nil, !isAtRest, !isStill, !isMost, !isLeast, let times = when(rule, 0, "On the ground, h = 0"), let last = times.last, Paper.size(last) > 0 else { return nil }
                return Paper.told("time", last, unit: "seconds", decimals: decimals, steps, text: input)
            }
            if goal == 3 {
                guard time == nil else { return nil }
                if isMost || isLeast || isAtRest == isStill { return nil }
                guard let expr = formula(isAtRest ? 1 : 2), let times = when(expr, isAtRest ? 1 : 2, isAtRest ? "At rest, v = 0" : "Put a = 0") else { return nil }
                let lines = times.map { MathLine(.symbol("t"), Paper.answer($0, decimals: decimals).value) }
                var problem = Paper.told(times.count == 1 ? "time" : "times", lines, steps, text: input)
                problem.isTogether = false
                return problem
            }
            // The greatest or least of one: where its rate is 0.
            if isMost || isLeast {
                guard time == nil, !isAtRest, !isStill, let expr = goal == level ? rule : formula(goal) else { return nil }
                // (A speed is greatest at an end as often as not, and that needs an end.)
                guard !isSpeed, degree(expr) == 2 else { return nil }
                let slope = rate(expr), bend = Paper.size(rate(slope))
                guard isMost ? bend < 0 : bend > 0, let turn = GivenFormula.solve(slope, .zero, variable, isWanted: true)?.values.first, Paper.size(turn) >= 0, Paper.size(turn) <= end.map(Paper.size) ?? .infinity else { return nil }
                steps.append(Step(isMost ? "It's greatest where its rate of change is 0" : "It's least where its rate of change is 0", goal < 2 ? "The rate of change of the \(goal == 1 ? "velocity" : "displacement") is the \(goal == 1 ? "acceleration" : "velocity"), so put that equal to zero and solve." : "Differentiate it, put that equal to zero and solve.", [MathLine(slope, .zero), MathLine(.symbol(variable), Paper.answer(turn, decimals: decimals).value)]))
                let value = put(turn, expr, goal)
                return told(goal, value, as: (isMost ? "greatest " : "least ") + (letter == "h" || letter == "y" ? "height" : ["displacement", "velocity", "acceleration"][goal]))
            }
            guard let expr = goal == level ? rule : formula(goal) else { return nil }
            if side != 0 {
                // Which side of 0 it's on, between the times when it's at rest.
                guard let degree = degree(expr), degree == 1 || degree == 2, let times = zeros(expr), times.count == degree, end == nil, let first = times.map(Paper.size).min(), let last = times.map(Paper.size).max(), first >= 0, let early = times.first(where: { Paper.size($0) == first }), let late = times.first(where: { Paper.size($0) == last }) else { return nil }
                let t = Expr.symbol("t"), isEarly = size(expr, last + 1) * Double(side) < 0
                func shown(_ e: Expr) -> Expr { Paper.answer(e, decimals: decimals).value }
                steps.append(Step("When is the velocity 0?", "It can only change direction there. " + Calculus.solvingWords(expr, "t"), [MathLine(expr, .zero)] + times.map { MathLine(t, shown($0)) }))
                var lines: [MathLine]
                if degree == 2 { guard first != last else { return nil }; lines = isEarly ? [MathLine(parts: [shown(early), t, shown(late)], relation: "<")] : [MathLine(t, shown(late), relation: ">")] } else { lines = isEarly ? [MathLine(t, shown(late), relation: "<")] : [MathLine(t, shown(late), relation: ">")] }
                // (Before the first time as well, on the outside.)
                if degree == 2, !isEarly, first > 0 { lines.insert(MathLine(.symbol("0 ≤ t < \(Paper.text(early))")), at: 0) }
                steps.append(Step("Check the sign on each side", "\(name(1)) is \(side < 0 ? "negative" : "positive") for these times.", lines)
                    .hinted(nil, "Try a time on each side in the velocity, and keep where it's \(side < 0 ? "negative" : "positive")."))
                var problem = Paper.told("range of t", lines, steps, text: input)
                problem.isTogether = false
                return problem
            }
            // At the time when it's at rest.
            if isAtRest || isStill {
                guard time == nil, goal != (isAtRest ? 1 : 2) else { return nil }
                let zero = isAtRest ? 1 : 2, before = steps
                guard let still = zero == level ? rule : (steps = [], formula(zero)).1 else { return nil }
                steps = before + steps.filter { step in !before.contains { $0.title == step.title } }
                guard let times = when(still, zero, isAtRest ? "At rest, v = 0" : "Put a = 0"), times.count <= 2 else { return nil }
                let values = times.map { put($0, expr, goal) }
                if values.count == 1 { return told(goal, values[0]) }
                let lines = zip(times, values).map { MathLine(.symbol("\(name(goal))(\(Paper.text($0)))"), Paper.answer($1, decimals: decimals).value) }
                return Paper.told(["displacements", "velocities", "accelerations"][goal], lines, steps, text: input)
            }
            guard let time else {
                // The formula itself, in terms of t.
                guard goal != level, !isDistance, !isSpeed else { return nil }
                return Paper.told(isDerivative ? "d\(letter)/dt" : ["displacement", "velocity", "acceleration"][goal], [MathLine(.symbol(isDerivative ? "d\(letter)/dt" : name(goal)), expr)], steps, text: input)
            }
            guard Paper.size(time) >= 0, !isDistance else { return nil }
            var value = put(time, expr, goal)
            if isSpeed, Paper.size(value) < 0 {
                value = Paper.worked(-value)
                steps.append(Step("The speed is its size", "It's moving backwards, so v is negative.", [MathLine(Paper.answer(value, decimals: decimals).value)]))
            }
            if isFromO, Paper.size(value) < 0 {
                value = Paper.worked(-value)
                steps.append(Step("The distance is its size", "It's on the negative side of O.", [MathLine(Paper.answer(value, decimals: decimals).value)]))
            }
            return told(goal, value, as: isFromO ? "distance from O" : isSpeed ? "speed" : (goal == 0 && letter == "h" ? "height" : nil))
        }
    }
}
