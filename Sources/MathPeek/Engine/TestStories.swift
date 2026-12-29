import Foundation

/// A hypothesis test told as a story: "A company claims that 30% of its customers buy online. In a random sample of 25 customers, 3 buy online. Test, at
/// the 5% level, whether the proportion is less than claimed." The claim gives H₀, what's to be tested gives H₁, and the test itself is the same as one
/// with its hypotheses written out. What was counted has to be the very thing the claim's about: a count of the others would turn it round.
enum TestStories {
    static func problem(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\btest\w*\b|\bhypothes\w*|\bcritical region\b|\bevidence\b"#), question.has(#"\d ?% (?:level|significance)|\bsignificance level\b|\blevel of significance\b"#), input.count <= 700,
              !question.has(#"\bH_?[01oO]\b|~|[μσλ]|\b(?:mean|normal\w*|average|correlation|poisson|median|variance|standard deviation|approximat\w*|contingency|goodness|independen\w*|regression|two samples|both samples|not|never|none|neither|without|fail(?:s|ed)?|explain|comment|assumption\w*|state (?:one|two)|power|type I+|actual)\b|n't\b"#) else { return nil }
        var text = question
        text.dropForms()
        // "It lands on heads 12 times", "a six is obtained 9 times": 12 heads, 9 sixes.
        for (said, usual) in [(#"\b(?:and |it |they |the coin |the dice |the die )*(?:lands? on|landed on|landing on|shows|showing|comes up|came up|turns up) (?:a )?(head|tail|six)(?:s|es)? (\d+) times\b"#, " and $2 $1s are obtained"),
                              (#"\b(?:a |the )?(head|tail|six)(?:s|es)? (?:is |was |are |were )?(?:obtained|thrown|rolled|scored|recorded|appears?|appeared|occurs?|occurred|comes? up|came up|shown|seen) (?:on )?(\d+) (?:times|occasions)\b"#, "$2 $1s are obtained")] {
            text.rest = text.rest.replacingOccurrences(of: said, with: usual, options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #"\bsixs\b"#, with: "sixes", options: .regularExpression)
        }
        text.rest = inDigits(text.rest)
        guard let sure = text.take(#"\b(?:(?:using|at|with|use) )?(?:the |a )?(\d+(?:\.\d+)?) ?%(?: (?:level of significance|significance level|level(?: of significance)?|significance))"#) ?? text.take(#"\b(?:level of significance|significance level) (?:of |is )?(\d+(?:\.\d+)?) ?%"#), let level = PaperText.value(sure[1]).map({ Paper.worked($0 * .fraction(1, 100)) }), (0.0005...0.25).contains(Paper.size(level)) else { return nil }
        // The sentence that says what to look for is the last with one of these words in it.
        let sentences = sentences(text.rest)
        guard let place = sentences.lastIndex(where: { has($0, Self.more) || has($0, Self.less) || has($0, Self.other) }) else { return nil }
        let aim = sentences[place], isMore = has(aim, Self.more), isLess = has(aim, Self.less), isTwo = !isMore && !isLess
        guard !(isMore && isLess), has(aim, #"\b(?:test\w*|whether|if|evidence|believes?|suspects?|thinks?|claims?|suggests?|investigate\w*|alternative)\b"#) else { return nil }
        let story = sentences[..<place].joined(separator: ". "), wantsRegion = question.has(#"\bcritical region\b"#)
        guard !wantsRegion || question.count(PaperText.asking) <= 1 else { return nil }

        // What's claimed: a percentage of them, or the chance of one.
        var claim: Expr?, about = ""
        var whole = PaperText.piece(story.isEmpty ? aim : story)
        // (A claim of "at least 30%" or "more than 30%" is what H₁ is about, not H₀.)
        guard !whole.has(#"\b(?:at least|at most|more than|less than|fewer than|over|under|up to|nearly|about|around|approximately) \d+(?:\.\d+)? ?%"#) else { return nil }
        // ("Cures 70% of patients": what's so for them is said before it.)
        let verb = whole.rest.range(of: #"\b[a-z]+(?= \d+(?:\.\d+)? ?% of [a-z ]+(?:[.;¦]|$))"#, options: [.regularExpression, .caseInsensitive]).map { String(whole.rest[$0]) } ?? ""
        if let m = whole.take(#"\b(\d+(?:\.\d+)?) ?% ([^.;¦]*)"#) {
            claim = PaperText.value(m[1]).map { Paper.worked($0 * .fraction(1, 100)) }; about = m[2] + " " + verb
            // What follows the claim in the same sentence may be the sample.
            whole.rest += " . " + m[2]
        } else if let m = whole.take(#"\b(?:the )?(?:probability|proportion|chance)(?: (?:that|of|for))? ([^.;¦]*?) (?:is|was|=|to be) (0?\.\d+|\d+/\d+)(?!\d|\.\d)"#) { claim = PaperText.value(m[2].hasPrefix(".") ? "0" + m[2] : m[2]); about = m[1] }
        else if question.has(#"\bcoin\b"#), question.has(#"\b(?:biased|fair|unbiased)\b"#), !question.has(#"\b(?:dice|die|cards?|counters?)\b"#) { claim = .half; about = "coin" }
        else if question.has(#"\b(?:die|dice)\b"#), question.has(#"\b(?:biased|fair|unbiased)\b"#), question.has(#"\bsix(?:es)?\b|\b6s\b"#), !question.has(#"\b(?:coin|two dice|sided|cards?)\b"#) { claim = .fraction(1, 6); about = "six" }
        guard let claim, Paper.size(claim) > 0, Paper.size(claim) < 1 else { return nil }
        // Said again in the last sentence, it has to be the same.
        var last = PaperText.piece(story.isEmpty ? "" : aim)
        for m in last.takeAll(#"\b(\d+(?:\.\d+)?) ?%"#) { guard let again = PaperText.value(m[1]), abs(Paper.size(again) / 100 - Paper.size(claim)) < 1e-9 else { return nil } }
        for m in last.takeAll(#"(?<![\d.])(0?\.\d+)"#) { guard let again = Double(m[1].hasPrefix(".") ? "0" + m[1] : m[1]), abs(again - Paper.size(claim)) < 1e-9 else { return nil } }
        var n: Int?, x: Int?, counted = ""
        let took = #"\b(?:random )?(?:sample|group|batch|survey|poll) of (?:size )?(\d+)\b|\bout of (?:the )?(\d+)\b"#
        if let m = last.take(took) { n = Int(m[1].isEmpty ? m[2] : m[1]) }
        guard !last.hasNumbersLeft else { return nil }

        // How many were looked at, and how many of them it was so for.
        let tries = #"\b(?:thrown|tossed|flipped|rolled|spun|tried|repeated|played|plays?|takes?|took|throws?|rolls?|tosses|spins?) (?:it |the \w+ |a \w+ )?(\d+) (?:times|throws|tosses|rolls|shots|attempts|penalties|games|free throws)\b|\bin (\d+) (?:throws|tosses|rolls|spins|trials|attempts|shots|games)\b"#
        if let m = whole.take(#"\b(\d+) (?:out )?of (?:the |these |a (?:random )?sample of )?(\d+)\b([^.;¦]*)"#) { x = Int(m[1]); n = Int(m[2]); counted = m[3] }
        if n == nil, let m = whole.take(took) ?? whole.take(tries) ?? whole.take(#"\b(?:given to|tried on|used on|used to treat|asks|asked|surveys|surveyed|checks|checked|inspects|inspected|examines|examined|plants|planted|tests|tested) (?:a random )?(\d+) [a-z]+(\b)"#) { n = Int(m[1].isEmpty ? m[2] : m[1]) }
        if x == nil, !wantsRegion, let m = whole.take(#"(?<![\d.])(\d+)(?!\d|\.\d| ?%)([^.;¦]*)"#) { x = Int(m[1]); counted = m[2] }
        guard let n, (2...1000).contains(n), !whole.hasNumbersLeft, wantsRegion ? x == nil : (x.map { $0 <= n } == true) else { return nil }
        // The count and the claim are of the same thing: it has a word of the claim's, and none that the claim hasn't ("buy in store" isn't "buy online").
        if !wantsRegion {
            let same: Set<String> = about == "coin" ? ["head", "tail"] : (about == "six" ? ["six", "6"] : Self.words(about))
            let these = Self.words(counted)
            guard !these.isEmpty, these.isSubset(of: same) else { return nil }
            // "Biased towards tails", when it's the heads that were counted.
            if let side = aim.range(of: #"(?<=\btowards |\bin favour of )\w+"#, options: [.regularExpression, .caseInsensitive]).map({ String(aim[$0]) }) { guard !Self.words(side).isDisjoint(with: Self.words(counted)) else { return nil } }
        } else if isTwo == false, about == "coin" || about == "six" { return nil }

        let sign = isMore ? ">" : (isLess ? "<" : "≠"), p = Paper.text(claim)
        guard var problem = HypothesisTests.binomial(n, claim, wantsRegion ? "region" : "test", level, x, isMore: isMore, isTwo: isTwo, isClosest: false, H1: sign, input) else { return nil }
        problem.lead.insert(Step("Write down the hypotheses", "H₀ is that nothing's different from what's claimed. H₁ is what's being tested for: \(isMore ? "more" : (isLess ? "less" : "a change either way")).", [MathLine(.symbol("H₀: p"), .symbol(p)), MathLine(.symbol("H₁: p"), .symbol(p), relation: sign)]), at: 0)
        return problem
    }

    // MARK: A mean

    /// "Bolts have lengths with standard deviation 0.2 cm. A sample of 16 has mean 5.1 cm. Test, at the 5% level, whether the mean is greater than 5 cm": the
    /// same story about a mean. It's put as its two hypotheses, and then it's the test that's written out in full.
    static func mean(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\btest\w*\b|\bhypothes\w*|\bevidence\b"#), question.has(#"\bmean\b"#), question.has(#"\bnormal(?:ly)?\b"#), question.has(#"\b(?:standard deviation|variance)\b"#), input.count <= 800,
              !question.has(#"\bH_?[01oO]\b|~|\b(?:poisson|correlation|regression|two samples|both samples|binomial|proportion|percentage|not|never|unbiased|estimate|critical|probability|p-value|type I+|before and after|difference|each sample|second sample|another sample|explain|assumption\w*)\b|n't\b"#) else { return nil }
        var text = question
        text.dropForms()
        guard let sure = text.take(#"\b(?:(?:using|at|with|use) )?(?:the |a )?(\d+(?:\.\d+)?) ?%(?: (?:level of significance|significance level|level(?: of significance)?|significance))"#) else { return nil }
        let N = #"(-?\d+(?:\.\d+)?)(?!\d|\.\d| ?%)"#
        let size = #"\bsample (?:of )?(?:size )?(\d+)\b"#
        var other = text
        guard let sample = other.take(size), let n = Int(sample[1]), n > 1, other.take(size) == nil else { return nil }
        // (The word stays: it's what says whose mean is whose.)
        text.rest = text.rest.replacingOccurrences(of: size, with: "sample", options: [.regularExpression, .caseInsensitive])
        var deviation = ""
        if let m = text.take(#"\bstandard deviation(?: (?:of|is|was|known to be|equal to|still|remains?|unchanged|at|has|its|the|their|[a-z]+s))*? "# + N) { deviation = m[1] }
        else if let m = text.take(#"\bvariance(?: (?:of|is|was|known to be|equal to|still|remains?|unchanged|at))*? "# + N), let square = PaperText.value(m[1]), let root = Optional(Paper.worked(square.squareRoot())), Paper.size(root) > 0 { deviation = root.number?.rational != nil ? Paper.text(root) : "" }
        guard let sd = Double(deviation), sd > 0 else { return nil }
        // Each mean that's said is the sample's or the one that's claimed.
        var seen: String?, claimed: String?
        let parts = sentences(text.rest)
        for said in parts {
            var part = StatsText.piece(said)
            let isSample = part.has(#"\bsample\b|\b(?:their|whose) mean\b|\bmean (?:[a-z]+ )?(?:of|for) (?:the|these|those)\b"#)
            while let m = part.take(#"\bmean\b([^.\d]{0,80}?)(?:(?<=[ £$=])|(?=-))"# + N) {
                // (In one sentence both may be said: the sample's mean comes after the word.)
                if isSample, !m[1].contains("than"), !m[1].contains("from") { guard seen == nil else { return nil }; seen = m[2] }
                else { guard claimed == nil || Double(claimed!) == Double(m[2]) else { return nil }; claimed = m[2] }
            }
            // "is greater than 5"
            if !isSample, let m = part.take(#"\b(?:than|from|above|below) "# + N) { guard claimed == nil || Double(claimed!) == Double(m[1]) else { return nil }; claimed = m[1] }
            guard !part.isLeft(#"\d"#) else { return nil }
        }
        guard let seen, let claimed, let aim = parts.last(where: { has($0, Self.more) || has($0, Self.less) || has($0, Self.other) }) else { return nil }
        let isMore = has(aim, Self.more), isLess = has(aim, Self.less)
        guard !(isMore && isLess), has(aim, #"\b(?:test\w*|whether|if|evidence|believes?|suspects?|thinks?|claims?|suggests?|investigate\w*)\b"#) else { return nil }
        let sign = isMore ? ">" : (isLess ? "<" : "≠")
        guard let written = StatsText("H0: μ = \(claimed), H1: μ \(sign) \(claimed). The standard deviation is \(deviation). A random sample of \(n) has mean \(seen). Carry out the test at the \(sure[1])% significance level."), var problem = HypothesisTests.problem(written, input) else { return nil }
        problem.lead.insert(Step("Write down the hypotheses", "H₀ is that the mean's what it's said to be. H₁ is what's being tested for: \(isMore ? "more" : (isLess ? "less" : "a change either way")).", [MathLine(.symbol("H₀: μ"), .symbol(claimed)), MathLine(.symbol("H₁: μ"), .symbol(claimed), relation: sign)]), at: 0)
        return problem
    }

    // MARK: A correlation

    /// "r = 0.62 and the critical value is 0.5494": bigger than that is enough evidence.
    static func correlation(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bcorrelation\b"#), question.has(#"\bcritical values?\b"#), question.has(#"\btest\w*\b|\bevidence\b|\bhypothes\w*"#), input.count <= 700,
              !question.has(#"\b(?:not|never|regression|hypotheses are|state|explain|spearman\w*)\b"#) || question.has(#"\bstate your (?:hypotheses|conclusion)\b"#) else { return nil }
        var text = question
        text.dropForms()
        let N = #"([-−]? ?0?\.\d+)(?!\d)"#
        guard text.take(#"\b(?:(?:using|at|with|use|for) )*(?:the |a )?(\d+(?:\.\d+)?) ?%(?: (?:level of significance|significance level|level(?: of significance)?|significance))"#) != nil,
              let limit = text.take(#"\bcritical value(?: +(?:for|of|at|is|was|=|a|the|one[- ]tailed|two[- ]tailed|this|test|sample|size|¦|\d+(?:\.\d+)? ?%|\d+(?!\.)|,))* *(?:=|is|of|was)? ?"# + N),
              let found = text.take(#"\b(?:correlation(?: coefficient)?|(?-i:r)|pmcc)\b(?:,? (?:(?-i:r),?|between [^.\d]{1,60}?|for [^.]{1,60}?|of [^.\d]{1,60}?|is|was|found to be|calculated (?:as|to be)))* ?=? ?"# + N) else { return nil }
        func number(_ said: String) -> Double? { let bare = said.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: " ", with: ""); return Double(bare.replacingOccurrences(of: #"^(-?)\."#, with: "$10.", options: .regularExpression)) }
        guard let c = number(limit[1]).map(abs), let r = number(found[1]), c > 0, c < 1, abs(r) <= 1, abs(abs(r) - c) > 1e-9 else { return nil }
        text.drop(#"\b(?:for |of |from )?(?:a |the )?(?:random )?(?:sample (?:of )?(?:size )?)?\d+ (?:pairs|people|students|points|observations|data|days|cities|countries|towns|cars|children|athletes|patients)\b|\bsample (?:of )?(?:size )?\d+\b|\b(?-i:n) ?= ?\d+\b"#)
        guard !text.isLeft(#"\d"#) else { return nil }
        let isPositive = question.has(#"\bpositive(?:ly)?\b"#), isNegative = question.has(#"\bnegative(?:ly)?\b"#)
        guard !(isPositive && isNegative) else { return nil }
        // One way has to be the way it's gone.
        let isEnough = isPositive ? r > c : (isNegative ? r < -c : abs(r) > c), sign = isPositive ? ">" : (isNegative ? "<" : "≠")
        let shown = Expr.number(.real(isPositive ? r : (isNegative ? r : abs(r)))), edge = Expr.number(.real(isNegative ? -c : c))
        return Paper.told("result of the test", [MathLine(.symbol(isEnough ? "Reject H₀" : "Don't reject H₀"))], [
            Step("Write down the hypotheses", "ρ is the correlation of everything the sample came from. H₀ is that there's none.", [MathLine(.symbol("H₀: ρ"), .zero), MathLine(.symbol("H₁: ρ"), .zero, relation: sign)]),
            Step("Compare r with the critical value", isEnough ? "It's further from 0 than the critical value, so there's enough evidence of \(isPositive ? "positive " : (isNegative ? "negative " : ""))correlation." : "It isn't past the critical value, so there isn't enough evidence of \(isPositive ? "positive " : (isNegative ? "negative " : ""))correlation.", [MathLine(shown, edge, relation: Paper.size(shown) > Paper.size(edge) ? ">" : "<")])], text: input)
    }

    // MARK: Words

    private static let more = #"\b(?:increased?|increasing|greater|higher|more|improved?|risen|gone up|larger|bigger|better|underestimat\w*|understat\w*|too low)\b|\bbiased (?:towards|in favour of)\b"#
    private static let less = #"\b(?:decreased?|decreasing|lower|less|fewer|reduced|fallen|smaller|gone down|dropped|overestimat\w*|overstat\w*|exaggerat\w*|too high)\b"#
    private static let other = #"\b(?:changed?|different|differs|biased|unfair|incorrect|wrong)\b"#

    private static func has(_ part: String, _ pattern: String) -> Bool { part.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }

    /// The words of a clause that say what it's about, each cut to how it starts, so that "buys" and "buy" are one.
    static func words(_ clause: String) -> Set<String> {
        let empty: Set<String> = ["the", "of", "a", "an", "are", "is", "was", "were", "in", "on", "at", "to", "and", "that", "its", "it", "his", "her", "their", "they", "them", "these", "those", "this", "who", "which", "have", "has", "had", "been", "be", "with", "for", "from", "by", "as", "only", "just", "out", "all", "random", "sample", "people", "customers", "students", "found", "said", "say", "do", "did", "does", "him", "she", "he", "or", "one", "would", "time", "times", "will", "obtained", "recorded", "observed", "seen", "got", "scored", "thrown", "rolled", "shown", "landing", "lands", "land"]
        return Set(clause.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty && !empty.contains($0) }.map { word in
            var stem = word
            for endings in [["s"], ["ing", "ed", "e"]] {
                if let ending = endings.first(where: { stem.count > $0.count + 2 && stem.hasSuffix($0) }) { stem.removeLast(ending.count) }
            }
            return stem
        })
    }

    private static func inDigits(_ text: String) -> String {
        ["two": "2", "three": "3", "four": "4", "five": "5", "seven": "7", "eight": "8", "nine": "9", "ten": "10", "eleven": "11", "twelve": "12", "twenty": "20", "thirty": "30", "forty": "40", "fifty": "50"].reduce(text) { $0.replacingOccurrences(of: #"\b\#($1.key)\b(?!-)"#, with: $1.value, options: [.regularExpression, .caseInsensitive]) }
    }

    /// Cut at each full stop that isn't the point in a number.
    private static func sentences(_ text: String) -> [String] {
        text.replacingOccurrences(of: #"(?<=\d)\.(?=\d)|(?<![\d\w])\.(?=\d)"#, with: "‹", options: .regularExpression).components(separatedBy: CharacterSet(charactersIn: ".?")).map { $0.replacingOccurrences(of: "‹", with: ".").trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
