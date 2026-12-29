import Foundation

/// Hypothesis tests written with their hypotheses (H₀: p = 0.3, H₁: p > 0.3), binomial or for a normal mean: the p-value,
/// the critical region, the actual significance level, or whether to reject H₀. And the normal approximation to a binomial.
enum HypothesisTests {
    static func problem(_ question: StatsText, _ input: String) -> Problem? { tested(question, input) ?? approximated(question, input) ?? TestStories.problem(question, input) ?? TestStories.mean(question, input) ?? TestStories.correlation(question, input) }

    private static let N = #"((?<![\d.])-?\d+(?:\.\d+)?(?:/\d+)?)(?!\d|\.\d|/| ?%)"#

    private static func tested(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bH_?[0oO]\b"#), question.has(#"\bH_?1\b"#) else { return nil }
        var text = question
        // The two hypotheses.
        guard let null = text.takeCased(#"\bH_?[0oO] ?:? ?(p|μ) ?= ?\#(N)"#), let other = text.takeCased(#"\bH_?1 ?:? ?(p|μ) ?(>|<|≠|!=|=/=) ?\#(N)"#), null[1] == other[1], null[2] == other[3], let start = PaperText.value(null[2]) else { return nil }
        let isMore = other[2] == ">", isLess = other[2] == "<", isTwo = !isMore && !isLess
        let H1 = isMore ? ">" : (isLess ? "<" : "≠")
        // How sure it has to be.
        var level: Expr?
        if let m = text.take(#"\b(?:(?:using|at|with|use) )?(?:the |a )?\#(PaperText.number) ?%(?: (?:level of significance|significance level|level(?: of significance)?|significance))"#) ?? text.take(#"\b(?:level of significance|significance level) (?:of |is |= ?)?\#(PaperText.number) ?%"#) { level = PaperText.value(m[1]).map { Paper.worked($0 * .fraction(1, 100)) } }
        // "The probability in each tail is as close as possible to 2.5%", in a sentence of its own or with the instruction.
        let near = #"(?:as close(?:ly)? as possible to|closest to|as near as possible to) \#(PaperText.number)( ?%)?"#
        var isClosest = false
        if let m = text.take(#",? ?\b(?:(?:such|so) that |with |where |given that |and )?(?:the |a )?(?:probability|area|size|chance)(?: of (?:rejection|rejecting (?-i:H)_?0|the rejection region|incorrectly rejecting (?-i:H)_?0))?(?: (?:in|of|for|at))? (?:each|either|the|both|each of the)? ?(?:two )?(?:tails?|ends?) (?:(?:is|are|should be|being|to be|must be) )?\#(near)"#), let each = PaperText.value(m[1]) {
            // (A level said as well has to be the two tails together.)
            let both = Paper.worked(m[2].isEmpty ? each * .two : each * .fraction(1, 50))
            guard level.map({ abs(Paper.size($0) - Paper.size(both)) < 1e-9 }) ?? true, isTwo else { return nil }
            level = both; isClosest = true
        } else { isClosest = text.take(#"[^.]*\b(?:as close as possible to|closest to|as near as possible to)\b[^.]*\.?"#) != nil }
        text.dropForms()

        // What's asked.
        var goal = ""
        if text.take(#"\b(?:find |calculate |work out |state |determine |write down |hence |the )*(?:the )?(?:actual (?:level of significance|significance level)|probability of (?:incorrectly |wrongly )?rejecting (?-i:H)_?[0oO](?: (?:incorrectly|when it is true))?)(?: of (?:this|the) test)?\b"#) != nil { goal = "actual" }
        if goal.isEmpty, text.take(#"\b(?:find |calculate |work out |state |determine |what is |the )+(?:the )?p-? ?value\b"#) != nil { goal = "p" }
        if goal.isEmpty, text.take(#"\b(?:find |calculate |work out |state |determine |write down |what is |the )+(?:the )?critical (?:regions?|values?)\b(?: (?:for|of)(?: (?:a|the|this|one-tailed|two-tailed|one tailed|two tailed|hypothesis|test))+(?: statistic)?(?: (?-i:X(?:bar)?))?)?"#) != nil { goal = "region" }
        if goal.isEmpty, text.take(#"\b(?:carry out|test|conduct|perform|determine|state|complete|is there)\b[^.]*?(?=[.?]|¦|$)"#) != nil { goal = "test" }
        guard !goal.isEmpty else { return nil }

        func isDone() -> Bool {
            text.drop(#"\b(?:one|two)-? ?tailed\b|\b(?:test|tests|hypothesis|hypotheses|against|alternative|null|single|significant|significance|carried|out|conducted|use|using|model|observed|observation|statistic|sample|trials|successes|evidence|there|enough|sufficient|result|this|region|tail|each|critical|conclusion|clearly|your|to|at|for|of)\b|\bH_?[01oO]\b"#)
            return text.isEmptyStory
        }

        if null[1] == "p" {
            // X ~ B(20, 0.3), or n = 20.
            var n: Int?
            if let m = text.takeCased(#"(?:\b[A-Z] ?~ ?|\b(?:[Dd]istribution|from|has|by|is) (?:the |a )?(?:binomial )?(?:distribution )?)(?:B|Bin) ?\( ?(\d+) ?, ?(\d+(?:\.\d+)?(?:/\d+)?|p) ?\)"#) {
                n = Int(m[1])
                if let p = PaperText.value(m[2]), p != start { return nil }
            } else if let m = text.takeCased(#"\bn ?= ?(\d+)(?!\d|\.\d)"#) { n = Int(m[1]) } else if let m = text.take(#"\b(?:in |of |out of |a sample of )?(\d+) trials\b"#) ?? text.take(#"\b(?:in |from )?(?:a |the )?(?:random )?sample of (?:size )?(\d+)\b,?"#) { n = Int(m[1]) }
            guard let n, (1...1000).contains(n) else { return nil }
            var seen: Int?
            if goal == "p" || goal == "test" {
                guard let m = text.take(#"\b(?:the |an )?(?:observed (?:value|number of successes)|test statistic|value of (?-i:X)|observation)(?: (?:of|for) (?-i:X))?(?: (?:is|was|of))?(?: (?-i:[xX]) ?=)? ?(\d+)(?!\d|\.\d|%| ?%)"#) ?? text.takeCased(#"\b[xX] ?= ?(\d+)(?!\d|\.\d)"#) ?? text.take(#"\b(\d+) successes(?: (?:are|were) (?:observed|recorded|obtained))?"#), let x = Int(m[1]), x <= n else { return nil }
                seen = x
            }
            guard isDone() else { return nil }
            return binomial(n, start, goal, level, seen, isMore: isMore, isTwo: isTwo, isClosest: isClosest, H1: H1, input)
        }
        // A mean: X ~ N(μ, σ²), a sample of n, and its mean.
        guard goal != "actual" else { return nil }
        var sd: Expr?
        if let m = text.takeCased(#"\b[A-Z] ?~ ?N ?\( ?(?:μ|\#(PaperText.number)) ?, ?(\d+(?:\.\d+)?)( ?\^ ?2)? ?\)"#) {
            if let mean = PaperText.value(m[1]), mean != start { return nil }
            sd = PaperText.value(m[2]).map { m[3].isEmpty ? Paper.worked($0.squareRoot()) : $0 }
        } else if let m = text.take(#"\b(?:population )?(?:standard deviation|(?-i:σ))(?: (?:of|is))? ?=? ?\#(PaperText.number)(?!\d|\.\d)"#) { sd = PaperText.value(m[1]) }
        guard let sd, let m = text.take(#"\b(?:a |the )?(?:random )?sample (?:of )?(?:size )?(?:of |is )?(\d+)(?: (?:observations|values))?\b|\b(?-i:n) ?= ?(\d+)(?!\d|\.\d)"#), let n = Int(m[1].isEmpty ? m[2] : m[1]), n > 0 else { return nil }
        let error = Paper.worked(sd / Expr.integer(n).squareRoot())
        let spread = Step("Find the sample mean's standard deviation", "The mean of a sample varies less than one value does. Its standard deviation is σ ÷ √n.", [MathLine(.symbol("σ∕√n"), .multiply([Paper.shown(sd), .power(Expr.integer(n).squareRoot(), .minusOne)]), Engine.presentNumber(error, decimals: true).0)])
        if goal == "region" {
            guard let level, isDone(), let z = Chances.z(for: 1 - Paper.size(level) / (isTwo ? 2 : 1)) else { return nil }
            let low = Paper.size(start) - z * Paper.size(error), high = Paper.size(start) + z * Paper.size(error)
            func bound(_ sign: String, _ value: Double) -> MathLine { MathLine(parts: [.symbol("X̄"), .number(.real((value * 10_000).rounded() / 10_000))], relation: sign) }
            var problem = Paper.told("critical region", isTwo ? [bound("<", low), bound(">", high)] : [isMore ? bound(">", high) : bound("<", low)], [spread, Step("Find the z that leaves \(isTwo ? "half the level in each tail" : "the level in the tail")", "", [MathLine(.symbol("z"), Chances.rough(z), relation: "≈")]), Step("Turn it back into a mean", "μ ± z × σ ÷ √n, on the side H₁ points to.", (isTwo ? [low, high] : [isMore ? high : low]).map { MathLine(.symbol("X̄"), Chances.rough($0), relation: "≈") })], text: input)
            problem.isTogether = false
            return problem
        }
        guard let mean = text.takeCased(#"\b(?:[xX]bar|sample mean|mean|the sample mean|mean of the sample|its mean)(?: (?:of|is|was))? ?=? ?\#(PaperText.number)(?!\d|\.\d)"#).flatMap({ PaperText.value($0[1]) }), isDone() else { return nil }
        let z = (Paper.size(mean) - Paper.size(start)) / Paper.size(error)
        let tail = isTwo ? 2 * Chances.below(-abs(z)) : (isMore ? Chances.below(-z) : Chances.below(z))
        let steps = [spread, Step("Change the sample mean to a z-value", "How many of those it is from the mean in H₀.", [MathLine(parts: [.symbol("z"), .multiply([.add([Paper.shown(mean), .multiply([.minusOne, Paper.shown(start)])]), .power(Engine.presentNumber(error, decimals: true).0, .minusOne)]), Chances.rough(z)], relation: "≈")]), Step("Find the p-value", isTwo ? "The chance of a mean at least this far out, either way: twice one tail." : "The chance of a mean at least this far out, if H₀ is true.", [Chances.line(isTwo ? "2 × P(Z > \(Format.text(Chances.rough(abs(z)))))" : "P(Z \(isMore ? ">" : "<") \(Format.text(Chances.rough(z))))", tail)])]
        if goal == "p" { return Chances.answer("p-value", tail, steps, text: input) }
        return level.flatMap { concluded(tail, $0, steps, input) }
    }

    /// Whether to reject H₀, with the reason.
    private static func concluded(_ tail: Double, _ level: Expr, _ steps: [Step], _ input: String) -> Problem? {
        let limit = Paper.size(level), rejects = tail < limit
        guard abs(tail - limit) > 1e-9 else { return nil }
        let short = Chances.rough(tail)
        return Paper.told("result of the test", [MathLine(.symbol(rejects ? "Reject H₀" : "Don't reject H₀"))], note: "The p-value is about \(Format.text(short)).", steps + [Step("Compare it with the significance level", rejects ? "It's smaller, so this would be unlikely if H₀ were true: there's enough evidence for H₁." : "It isn't smaller, so this could easily happen if H₀ were true: there isn't enough evidence for H₁.", [MathLine(short, Paper.shown(level), relation: rejects ? "<" : ">")])], text: input)
    }

    static func binomial(_ n: Int, _ start: Expr, _ goal: String, _ level: Expr?, _ seen: Int?, isMore: Bool, isTwo: Bool, isClosest: Bool, H1: String, _ input: String) -> Problem? {
        let p = Paper.size(start)
        guard p > 0, p < 1 else { return nil }
        func atMost(_ r: Int) -> Double { r < 0 ? 0 : Chances.binomial(n, p, from: 0, to: min(r, n)) }
        func atLeast(_ r: Int) -> Double { r > n ? 0 : Chances.binomial(n, p, from: max(r, 0), to: n) }
        let model = Step("Write down the distribution if H₀ is true", "Use the value of p that H₀ gives.", [MathLine(.symbol("X ~ B(\(n), \(Paper.text(start)))"))])
        if goal == "p" || goal == "test" {
            guard let x = seen else { return nil }
            // (Two ways it could be extreme: the tail it's in, twice.)
            let above = isTwo ? Double(x) >= Double(n) * p : isMore
            let tail = above ? atLeast(x) : atMost(x), value = isTwo ? min(1, 2 * tail) : tail
            var lines = [above ? Chances.line("P(X ≥ \(x))", tail) : Chances.line("P(X ≤ \(x))", tail)]
            if above, x > 0 { lines.insert(Chances.line("1 − P(X ≤ \(x - 1))", tail), at: 0) }
            var steps = [model, Step("Find the chance of a result at least this extreme", "H₁ says p \(H1) \(Paper.text(start)), so \(isTwo ? "take the tail that \(x) is in" : (above ? "that's \(x) or more" : "that's \(x) or fewer")).", lines)]
            if isTwo { steps.append(Step("Double it", "H₁ goes both ways, so the other tail counts too.", [Chances.line("2 × \(Format.text(Chances.rough(tail)))", value)])) }
            if goal == "p" { return Chances.answer("p-value", value, steps, text: input) }
            return level.flatMap { concluded(value, $0, steps, input) }
        }
        guard let level else { return nil }
        let limit = Paper.size(level) / (isTwo ? 2 : 1)
        guard limit > 0, limit < 0.5 else { return nil }
        /// The last value of each tail that keeps it within the level, or the closest to it where that's what's asked.
        func lower() -> Int? {
            let last = (0...n).last { atMost($0) <= limit }
            if isClosest { let next = (last ?? -1) + 1; if abs(atMost(next) - limit) < abs((last.map(atMost) ?? 0) - limit) { return next } }
            return last
        }
        func upper() -> Int? {
            let first = (0...n).first { atLeast($0) <= limit }
            if isClosest { let next = (first ?? n + 1) - 1; if next >= 0, abs(atLeast(next) - limit) < abs((first.map(atLeast) ?? 0) - limit) { return next } }
            return first
        }
        var answers: [MathLine] = [], steps = [model], total = 0.0
        let limitText = Paper.text(Paper.worked(isTwo ? level * .half : level))
        if isTwo || !isMore {
            guard let c = lower() else { return nil }
            answers.append(c == 0 ? MathLine(.symbol("X"), .zero) : MathLine(.symbol("X"), .integer(c), relation: "≤"))
            steps.append(Step("Find where the lower tail stops", isClosest ? "The tail closest to \(limitText)." : "The biggest tail that isn't over \(limitText).", [Chances.line("P(X ≤ \(c))", atMost(c)), Chances.line("P(X ≤ \(c + 1))", atMost(c + 1))]))
            total += atMost(c)
        }
        if isTwo || isMore {
            guard let c = upper() else { return nil }
            answers.append(c == n ? MathLine(.symbol("X"), .integer(n)) : MathLine(.symbol("X"), .integer(c), relation: "≥"))
            steps.append(Step("Find where the upper tail starts", isClosest ? "The tail closest to \(limitText)." : "The biggest tail that isn't over \(limitText).", [Chances.line("P(X ≥ \(c))", atLeast(c)), Chances.line("P(X ≥ \(c - 1))", atLeast(c - 1))]))
            total += atLeast(c)
        }
        if goal == "actual" {
            return Chances.answer("actual significance level", total, steps + [Step("The chance of landing in it", isTwo ? "Add the two tails." : "It's the chance of rejecting H₀ when it's true.", [Chances.line("P(critical region)", total)])], text: input)
        }
        var problem = Paper.told("critical region", answers, steps, text: input)
        problem.isTogether = false
        return problem
    }

    // MARK: Normal in place of binomial

    private static func approximated(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bapproximat"#), question.has(#"~ ?(?:B|Bin) ?\("#), question.has(#"\bnormal\b|~ ?N ?\("#), !question.has(#"\b(?:poisson|H_?[01])\b"#) else { return nil }
        var text = question
        guard let b = text.takeCased(#"\b([A-Z]) ?~ ?(?:B|Bin) ?\( ?(\d+) ?, ?(\d+(?:\.\d+)?(?:/\d+)?) ?\)"#), let n = Int(b[2]), let p = PaperText.value(b[3]), Paper.size(p) > 0, Paper.size(p) < 1, n >= 10 else { return nil }
        let size = Expr.integer(n), mean = Paper.worked(size * p), variance = Paper.worked(size * p * (.one - p)), sd = Paper.worked(variance.squareRoot())
        // (Too few for it to be a fair stand-in.)
        guard Paper.size(mean) >= 5, Paper.size(size * (.one - p)) >= 5 else { return nil }
        text.dropForms()
        let first = Step("Match the mean and the variance", "The mean is np and the variance is np(1 − p).", [MathLine(.symbol("μ"), .multiply([size, Paper.shown(p)]), Paper.shown(mean)), MathLine(.symbol("σ²"), .multiply([size, Paper.shown(p), Paper.shown(Paper.worked(.one - p))]), Paper.shown(variance))])
        let words = #"\b(?:using|use|by|suitable|appropriate|approximat\w+|normal|can|be|may|estimate|probability|value|values|and|binomial)\b"#
        // Its mean and variance.
        if text.takeCased(#"\b[A-Z] ?~ ?N ?\( ?μ ?, ?σ ?\^ ?2 ?\)"#) != nil {
            guard text.takeCased(#"\b(?:values? of )?μ and (?:of )?σ( ?\^ ?2)?"#).map({ $0[1].isEmpty }) != nil else { return nil }
            let isSquared = question.has(#"\bμ and (?:of )?σ ?\^ ?2"#)
            text.drop(words); text.drop(#"\b(?:find|state|write down|calculate|work out)\b"#)
            guard text.isEmptyStory else { return nil }
            return Paper.told("μ and σ", [MathLine(.symbol("μ"), Paper.shown(mean)), isSquared ? MathLine(.symbol("σ²"), Paper.shown(variance)) : MathLine(.symbol("σ"), Engine.presentNumber(sd, decimals: true).0)], [first], text: input)
        }
        guard let m = text.takeCased(#"\bP ?\(([^()]+)\)(?! ?=)"#), let event = Chances.Event(m[1], of: b[1]), event.isPlain, let whole = event.whole(n), whole.low <= whole.high else { return nil }
        text.drop(words); text.drop(#"\b(?:find|state|calculate|work out|hence)\b"#)
        guard text.isEmptyStory else { return nil }
        // Half a unit further out at each end, so that whole numbers become stretches.
        let low = whole.low == 0 ? nil : Paper.text(Paper.worked(.integer(whole.low) - .half)), high = whole.high == n ? nil : Paper.text(Paper.worked(.integer(whole.high) + .half))
        let written = low != nil && high != nil ? "\(low!) < Y < \(high!)" : (low != nil ? "Y > \(low!)" : "Y < \(high ?? "")")
        guard low != nil || high != nil, let spread = Chances.Event(written, of: "Y"), let (value, steps) = Chances.area(spread, mean: mean, sd: sd, "Y") else { return nil }
        return Chances.answer("P(\(event.name))", value, note: "It's an approximation, by the normal distribution.", [first, Step("Make it continuous", "X only takes whole numbers, so go half a unit past the end.", [MathLine(parts: [.symbol("P(\(event.name))"), .symbol("P(\(spread.name))")], relation: "≈")])] + steps, text: input)
    }
}
