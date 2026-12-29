import Foundation

/// A letter said in words to be a count: "A fair coin is thrown 8 times and X is the number of heads. Find P(X ≥ 6)." That's X ~ B(8, 1/2), and what's asked is
/// then the same as if it had been written so. The number of goes and the chance of each both have to be said, and nothing else may be left over.
enum Counted {
    static func problem(_ question: StatsText, _ input: String) -> Problem? { lettered(question, input) ?? onDays(question, input) ?? parameters(question, input) ?? mostLikely(question, input) ?? enough(question, input) }

    /// "The probability that it rains on any day is 0.3. Find the probability that it rains on exactly 2 days in a week": each day's another go.
    private static func onDays(_ question: StatsText, _ input: String) -> Problem? {
        guard input.count <= 400, question.has(#"\bprobability\b"#), !question.has(#"~|\b(?:until|before|first|consecutive|successive|row|normal\w*|poisson|approximat\w*|test|given that|if it|then|both|either|or not|not|never|mean|expect\w*|next day|previous|weekend|weekdays?|follow\w*)\b"#) else { return nil }
        let count = #"((?:(?:exactly|at least|at most|more than|fewer than|less than|no more than) )?(?:\d+|one|two|three|four|five|six|none))"#, days = #"(?:days?|mornings?|evenings?|nights?|occasions?)"#
        let pattern = #"^\s*(?:the |an? )?probability (?:that|of) ([^.;¦]*?) on (?:a|an|any|each|one)(?: given| particular| single| random(?:ly chosen)?| school| one)? (?:day|morning|evening|night|occasion) is (0?\.\d+|\d+/\d+)[.,;]? *(?:¦ )*(?:(?:find|calculate|work out|determine|what is) )?(?:the )?probability that,? (?:(?:in|during|over) (?:a (?:given |particular )?(week)(?: of 7 days)?|(?:a period of |the next |a )?(\d+)[- ]\#(days)(?: period)?),? )?\1 on "# + count + #"(?: of (?:the|these|those) (?:7 |\d+ )?\#(days)| \#(days))?(?: (?:in|during|over|out of) (?:(?:a|the next|one) (?:given |particular )?(week)(?: of 7 days)?|(?:a period of |the next |a )?(\d+)[- ]\#(days)(?: period)?))?[. ]*(?:give your answer[^¦]*)?$"#
        var text = question
        // "Each day, the probability that a train is late is 0.15 … the train is late on at most one day in a 5-day week."
        text.rest = text.rest.replacingOccurrences(of: #"^\s*(?:on )?(?:each|any|every) (day|morning|evening|night),? the probability (that|of) ([^.;¦]*?) is (?=\.?\d)"#, with: "the probability $2 $3 on any $1 is ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\b(\d+)[- ]day (?:school |working |work )?week\b"#, with: "$1 day period", options: [.regularExpression, .caseInsensitive])
        for thing in Set(text.rest.lowercased().matches(#"(?<=\ba )[a-z]+(?= (?:is|are|was|has|does|goes|breaks|arrives|runs)\b)"#)) { text.rest = text.rest.replacingOccurrences(of: #"\bthe \#(thing) (?=(?:is|are|was|has|does|goes|breaks|arrives|runs)\b)"#, with: "a \(thing) ", options: [.regularExpression, .caseInsensitive]) }
        guard let m = text.take(pattern), m.count > 7 else { return nil }
        let inWeeks = [m[3], m[6]].filter { !$0.isEmpty }, inDays = [m[4], m[7]].filter { !$0.isEmpty }
        guard inWeeks.count + inDays.count == 1, let n = inDays.first.flatMap(Int.init) ?? (inWeeks.isEmpty ? nil : 7), n > 1, n <= 100 else { return nil }
        var said = m[5].lowercased()
        for (word, digit) in ["none": "0", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6"] { said = said.replacingOccurrences(of: #"\b\#(word)\b"#, with: digit, options: .regularExpression) }
        guard let r = said.matches(#"\d+$"#).first.flatMap(Int.init), r <= n else { return nil }
        let signs = [("at least", "≥"), ("at most", "≤"), ("no more than", "≤"), ("more than", ">"), ("fewer than", "<"), ("less than", "<")]
        let sign = signs.first { said.hasPrefix($0.0) }?.1 ?? "=", p = m[2].hasPrefix(".") ? "0" + m[2] : m[2]
        guard var problem = Chances.problem("X ~ B(\(n), \(p)). Find P(X \(sign) \(r)).") else { return nil }
        problem.lead.insert(Step("Write down the distribution", "X is the number of days out of \(n), taking each day to be separate from the others, so it's binomial.", [MathLine(.symbol("X ~ B(\(n), \(p))"))]), at: 0)
        return problem
    }

    /// "In a binomial distribution n = 20 and p = 0.35. Find P(X ≥ 8)": the two numbers said by name.
    private static func parameters(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bbinomial\b"#), input.count <= 300, !question.has(#"~|\b(?:normal\w*|approximat\w*|test|hypothes\w*|poisson)\b"#) else { return nil }
        var text = question
        guard let n = text.takeCased(#"\bn ?= ?(\d{1,3})(?!\d|\.\d)"#), let p = text.takeCased(#"\bp ?= ?(0?\.\d+|\d+/\d+)(?!\d|\.\d)"#), let start = text.rest.range(of: #"\b(?:find|work out|calculate|determine|what|write down|state)\b"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let story = StatsText.piece(String(text.rest[..<start.lowerBound])), ask = String(text.rest[start.lowerBound...])
        let letters = Set(ask.matches(#"(?<=[( ])[A-Z](?=[) <>≤≥=|])"#)).subtracting(["P", "E"])
        guard !story.isLeft(#"\d|[<>≤≥]"#), letters.count == 1, let letter = letters.first else { return nil }
        guard var problem = Chances.problem("\(letter) ~ B(\(n[1]), \(p[1].hasPrefix(".") ? "0" + p[1] : p[1])). " + ask) else { return nil }
        problem.text = input
        return problem
    }

    /// The most likely value of a binomial count: the last one that's more likely than the one before it.
    private static func mostLikely(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"~ ?(?:B|Bin) ?\("#), question.has(#"\b(?:most likely|most probable|mode|modal)\b"#), input.count <= 250 else { return nil }
        var text = question
        guard let who = text.takeCased(#"\b([A-Z]) ?~ ?(?:B|Bin) ?\( ?(\d{1,3}) ?, ?(0?\.\d+|\d+/\d+) ?\)"#), let n = Int(who[2]), let p = PaperText.value(who[3].hasPrefix(".") ? "0" + who[3] : who[3]), n > 0, Paper.size(p) > 0, Paper.size(p) < 1 else { return nil }
        guard text.take(#"\b(?:most likely|most probable) (?:value|outcome|number(?: of successes)?)(?: (?:of|for) (?-i:\#(who[1])))?\b|\b(?:mode|modal value)(?: (?:of|for) (?-i:\#(who[1])))?\b"#) != nil else { return nil }
        text.drop(#"\b(?:find|write down|determine|state|calculate|work out|what|is|the|random|variable|discrete|given|that|has|distribution|and|of|for|a)\b"#)
        guard !text.isLeft(#"[a-z0-9]"#) else { return nil }
        let edge = Paper.worked(.integer(n + 1) * p), size = Paper.size(edge), isWhole = abs(size - size.rounded()) < 1e-9, top = isWhole ? Int(size.rounded()) : Int(size.rounded(.down))
        guard top <= n else { return nil }
        let X = Expr.symbol(who[1])
        let values = isWhole ? [top - 1, top] : [top]
        func row(_ r: Int) -> MathLine { MathLine(.symbol("P(\(who[1]) = \(r))"), Chances.rough(Chances.binomial(n, Paper.size(p), r)), relation: "≈") }
        return Paper.told("most likely value", values.map { MathLine(X, .integer($0)) }, [
            Step("Each value is more likely than the last up to (n + 1)p", isWhole ? "That's a whole number, so it and the one before are equally likely." : "The most likely value is the whole number just below it.", [MathLine(parts: [.symbol("(n + 1)p"), .multiply([.integer(n + 1), Paper.shown(p)]), Paper.shown(edge)])]),
            Step("Check with the values beside it", "", ((values[0] - 1)...(top + 1)).filter { (0...n).contains($0) }.map(row))], text: input)
    }

    /// "The probability of a hit is 0.4. Find the least number of shots needed so that the probability of at least one hit is more than 0.99."
    private static func enough(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:least|smallest|minimum|fewest) number\b"#), question.has(#"\bat least (?:one|1)\b"#), input.count <= 400, !question.has(#"~|\b(?:normal\w*|approximat\w*|test (?:at|whether|the)|hypothes\w*|poisson|without|replacement|both|either|not|no|never)\b"#) else { return nil }
        var text = question
        let P = #"(0?\.\d+|\d+/\d+|\d+(?:\.\d+)? ?%)(?!\d|\.\d)"#
        // The goal first, as it's a probability too.
        guard let goal = text.take(#"\b(?:find |calculate |work out |determine |what is )?(?:the )?(?:least|smallest|minimum|fewest) number of ([^.;¦]{2,60}?)(?: (?:needed|required|necessary|she|he|they|it|should|must|need|needs|to|take|make|be|taken|made))*,? (?:so that|such that|if|for which|in order that|for|to ensure that|to make)(?: that)? (?:the |a )?(?:probability|chance) (?:of|that) (?:(?:she|he|they|it|there|getting|having|scoring|obtaining|gets?|has|is|are|scores?|hits?|wins?) )*at least (?:one|1)(?: of (?:them|these|the [a-z]+))? ?([^.;¦]*?)(?: (?:is|to be|being|exceeds?|greater|more|bigger|higher|larger|than))* ?(at least |over |≥ ?|> ?)?"# + P) else { return nil }
        let words = goal[0].lowercased(), isAtLeast = goal[3].hasPrefix("at least") || goal[3].hasPrefix("≥")
        guard isAtLeast || words.range(of: #"\b(?:more|greater|bigger|higher|larger) than|\bexceeds?\b|\bover\b|>"#, options: .regularExpression) != nil else { return nil }
        func value(_ said: String) -> Expr? {
            let bare = said.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
            guard let found = PaperText.value(bare.hasPrefix(".") ? "0" + bare : bare) else { return nil }
            let p = said.contains("%") ? Paper.worked(found / .integer(100)) : found
            return Paper.size(p) > 0 && Paper.size(p) < 1 ? p : nil
        }
        guard let sure = value(goal[4]) else { return nil }
        guard let m = text.take(#"\b(?:the )?(?:probability|chance) (?:that|of) ([^.;¦]{2,80}?) (?:is|=|was) "# + P) ?? text.take(#"()"# + P + #" of (?:the |all |a )?([^.;¦]{2,80})"#)
                // (A die's sixes are one in six, when nobody says that it's biased.)
                ?? (question.has(#"\b(?:die|dice)\b"#) && !question.has(#"\bbias\w*|\b(?:two|three|four|eight|ten|twelve|twenty)[- ](?:dice|sided)\b|\bunfair\b|\bloaded\b"#) && goal[2].range(of: #"^(?:a )?(?:six|6|one|two|three|four|five|[1-5])$"#, options: [.regularExpression, .caseInsensitive]) != nil ? ["", goal[2], "1/6"] : nil), let p = value(m[2]) else { return nil }
        let about = m[1].isEmpty ? (m.count > 3 ? m[3] : "") : m[1]
        // The one that's wanted is what the chance is of.
        let wanted = TestStories.words(goal[2]), said = TestStories.words(about)
        guard !said.isEmpty, !wanted.isEmpty, wanted.isSubset(of: said), !text.isLeft(#"\d"#) else { return nil }
        let q = Paper.worked(.one - p), left = Paper.worked(.one - sure), sign = isAtLeast ? "≤" : "<"
        let exact = log(Paper.size(left)) / log(Paper.size(q)), nearest = exact.rounded()
        let least: Int
        if abs(exact - nearest) < 1e-9 { least = Int(nearest) + (isAtLeast ? 0 : 1) } else { least = Int(exact.rounded(.up)) }
        guard least >= 1, least < 5000 else { return nil }
        let n = Expr.symbol("n")
        func check(_ n: Int) -> MathLine { MathLine(.power(Paper.shown(q), .integer(n)), .number(.real((pow(Paper.size(q), Double(n)) * 1e6).rounded() / 1e6)), relation: "≈") }
        return Paper.told("least number", [MathLine(n, .integer(least))], [
            Step("At least one is all but none", "In n goes, the chance of none is (1 − p)ⁿ.", [MathLine(.add([.one, .multiply([.minusOne, .power(Paper.shown(q), n)])]), Paper.shown(sure), relation: isAtLeast ? "≥" : ">"), MathLine(.power(Paper.shown(q), n), Paper.shown(left), relation: sign)]),
            Step("Take logs", "The log of a number below 1 is negative, so dividing by it turns the sign round.", [MathLine(n, .multiply([.function(.log, Paper.shown(left)), .power(.function(.log, Paper.shown(q)), .minusOne)]), relation: isAtLeast ? "≥" : ">"), MathLine(n, Chances.rough(exact), relation: isAtLeast ? "≥" : ">")]),
            Step("Round up to a whole number", "", (least > 1 ? [check(least - 1)] : []) + [check(least)])], text: input)
    }

    private static func lettered(_ question: StatsText, _ input: String) -> Problem? {
        guard input.count <= 600, question.has(#"\bnumber (?:of|that|who|which)\b"#), question.has(#"\b(?:P ?\(|E ?\(|Var ?\(|mean|variance|standard deviation|expect\w*)"#),
              !question.has(#"~|\b(?:until|before|first|without|replaced|replacement|normal\w*|poisson|approximat\w*|test (?:at|whether|the)|hypothes\w*|significance|given that|each \w+ (?:has|contains)|total|sum|difference|score|scores|win|wins|pays out|cost|biased towards|twice as likely|equally likely|not|either|both|two (?:dice|coins)|or)\b"#) else { return nil }
        var text = question
        guard let m = text.take(#"\b(?:let |and |then )?(?:the )?(?:discrete )?(?:random variable )?(?-i:([A-Z])) (?:is|be|represents?|denotes?|stands for|counts|=)(?: defined (?:as|to be))? ?(?:the )?(?:total )?number (?:of (?:times )?)?([^.;,¦]*?)(?= (?:when|if) |[.;,¦]| and find\b| that (?:are|is) |$)( that (?:are|is) [^.;,¦]*)?"#) else { return nil }
        let letter = m[1], thing = (m[2] + m[3]).lowercased()
        // What's asked has to be about that letter.
        guard let start = text.rest.range(of: #"(?:^|(?<=[.?!;,¦] )|(?<=\band ))(?:hence )?(?:find|work out|calculate|determine|what|write down|state|evaluate)\b"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let ask = String(text.rest[start.lowerBound...])
        guard ask.range(of: #"\([^()]*(?-i:\b\#(letter))\b|\b(?:of|for) (?-i:\#(letter))\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        var story = StatsText.piece(String(text.rest[..<start.lowerBound]) + " " + thing)

        // How many goes.
        var n: Int?
        if let m = story.take(#"\b(?:is |are )?(?:thrown|tossed|flipped|rolled|spun|repeated) (\d+) times\b|\b(?:random )?(?:sample|batch|pack|box|group) of (\d+)(?: [a-z]+){0,2}?(?: (?:is|are) (?:taken|chosen|selected|picked|tested|checked|inspected))?\b|\b(?:throws|tosses|rolls|takes|spins|plays|has|makes|tests|checks|inspects|plants|buys|picks|chooses|selects|asks|contains) (?:a |the )?(\d+) [a-z]+s\b|\b(\d+) (?:[a-z]+ ){1,2}?(?:are|were) (?:randomly )?(?:chosen|selected|picked|planted|tested|checked|inspected|examined|asked|surveyed|sown)(?: at random)?\b|\bin (\d+) (?:throws|tosses|rolls|spins|trials|attempts|shots|games|penalties|goes)\b|\b(?:takes|has|makes) (\d+) (?:shots|penalties|attempts|throws|free throws|goes)\b"#) {
            n = m[1...6].first { !$0.isEmpty }.flatMap(Int.init)
        }
        guard let n, (2...200).contains(n) else { return nil }

        // The chance of each.
        var p = ""
        let isCoin = question.has(#"\bcoin\b"#), isDie = question.has(#"\b(?:die|dice)\b"#), isFair = question.has(#"\b(?:fair|unbiased)\b"#)
        if let m = story.take(#"\b(?:has|with) (?:a )?probability (?:of )?(0?\.\d+|\d+/\d+) (?:of|that) ((?:[a-z]+ ?)+)"#) {
            guard Self.isSame(m[2], thing) else { return nil }
            p = m[1].hasPrefix(".") ? "0" + m[1] : m[1]
        } else if let m = story.take(#"\b([a-z][^.;¦]*?) with (?:a )?(?:constant )?(?:probability|chance) (?:of )?(0?\.\d+|\d+/\d+)(?!\d|\.\d| of\b| that\b)"#) {
            guard Self.isSame(m[1], thing) else { return nil }
            p = m[2].hasPrefix(".") ? "0" + m[2] : m[2]
        } else if let m = story.take(#"\b(?:where |and )?(?:the )?(?:probability|chance) (?:that |of )(?:(?:getting|scoring|obtaining|throwing|it|a|an|the|any|each|one|lands|landing|shows|showing|on|he|she|they|randomly chosen|given|particular) )*([^.;¦]*?) (?:is|=|of|as) (0?\.\d+|\d+/\d+)(?!\d|\.\d)"#) {
            guard Self.isSame(m[1], thing) else { return nil }
            p = m[2].hasPrefix(".") ? "0" + m[2] : m[2]
        } else if let m = story.take(#"\b(\d+(?:\.\d+)?) ?% of (?:the |all |its )?([^.;¦]*)"#), let part = Double(m[1]), part > 0, part < 100, let share = Rational.parse(m[1]) {
            guard Self.isSame(m[2], thing) else { return nil }
            p = Paper.text(Paper.worked(.number(.exact(share)) / .integer(100)))
        } else if isCoin, isFair, !isDie, thing.range(of: #"^(?:heads?|tails?)(?: (?:obtained|thrown|seen|that (?:are|is) (?:obtained|thrown|seen)))?$"#, options: .regularExpression) != nil { p = "1/2" }
        else if isDie, isFair, !isCoin, !question.has(#"\b(?:[a-z0-9]+[- ]sided|faces?|sections?)\b"#) || question.has(#"\b(?:six|6)[- ]sided\b"#), thing.range(of: #"^(?:ones|twos|threes|fours|fives|six(?:es)?|[1-6]'?s)(?: (?:obtained|thrown|rolled|scored|seen))?$"#, options: .regularExpression) != nil {
            p = "1/6"; story.drop(#"\b(?:six|6)[- ]sided\b|\b[1-6]'?s\b"#)
        }
        guard !p.isEmpty, !story.isLeft(#"\d"#), !(isCoin && isFair && p != "1/2") else { return nil }
        guard var problem = Chances.problem("\(letter) ~ B(\(n), \(p)). " + ask) else { return nil }
        problem.lead.insert(Step("Write down the distribution", "\(letter) counts how many times it happens in \(n) goes, with the same chance each time, so it's binomial.", [MathLine(.symbol("\(letter) ~ B(\(n), \(p))"))]), at: 0)
        return problem
    }

    /// Whether what's counted is what the chance is of: "faulty pens" and "pens are faulty". Nothing in it may be new.
    private static func isSame(_ about: String, _ thing: String) -> Bool {
        let one = TestStories.words(about), two = TestStories.words(thing)
        return !one.isEmpty && !two.isEmpty && (two.isSubset(of: one) || one.isSubset(of: two) && two.count <= one.count + 1)
    }
}
