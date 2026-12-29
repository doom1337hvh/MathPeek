import Foundation

/// Chances whose event is said in a roundabout way: "a bag is rejected if its mass is less than 488 g", "she leaves 20 minutes before school starts",
/// "P(X < 3 or X > 7)", "P(|X − 10| < 1)", "the upper quartile is 34". Each is put in plain words and answered by the rules for those, so
/// whatever they can't account for isn't answered here either.
enum ChanceWording {
    static func problem(_ question: StatsText, _ input: String) -> Problem? {
        guard input.count <= 700 else { return nil }
        return aboutAPoint(question, input) ?? outside(question, input) ?? byRule(question, input) ?? inTime(question, input) ?? fromQuartiles(question, input) ?? toldInSigns(question, input) ?? FurtherChances.ofACrowd(question, input) ?? saidPlainly(question, input)
    }

    private static let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
    private static let N = #"(-?\d+(?:\.\d+)?)(?!\d|\.\d)"#

    private static func groups(_ pattern: String, _ text: String) -> (all: Range<String.Index>, parts: [String])? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let all = Range(match.range, in: text) else { return nil }
        return (all, (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
    }

    // MARK: In signs

    /// "P(|X − 10| < 1)": X is less than 1 from 10.
    private static func aboutAPoint(_ question: StatsText, _ input: String) -> Problem? {
        guard question.count(#"\bP ?\("#) == 1, let m = groups(#"\bP ?\( ?\| ?((?-i:[A-Z])) ?(?:([-−+]) ?(\d+(?:\.\d+)?) ?)?\| ?([<>≤≥]) ?(\d+(?:\.\d+)?) ?\)"#, question.text), var middle = m.parts[3].isEmpty ? .zero : PaperText.value(m.parts[3]), let far = PaperText.value(m.parts[5]), Paper.size(far) > 0 else { return nil }
        if m.parts[2] == "+" { middle = Paper.worked(-middle) }
        guard let low = Paper.worked(middle - far).number?.rational, let high = Paper.worked(middle + far).number?.rational else { return nil }
        let X = m.parts[1], sign = m.parts[4], a = PaperText.written(low), b = PaperText.written(high)
        let isInside = sign == "<" || sign == "≤"
        let event = isInside ? "P(\(a) \(sign) \(X) \(sign) \(b))" : "P(\(X) \(sign == ">" ? "<" : "≤") \(a) or \(X) \(sign) \(b))"
        let plain = question.text.replacingCharacters(in: m.all, with: event)
        guard var problem = isInside ? Chances.plain(plain) : StatsText(plain).flatMap({ outside($0, plain) }) else { return nil }
        let isBelow = Paper.size(middle) < 0, minus = middle == .zero ? X : "\(X) \(isBelow ? "+" : "−") \(Paper.text(isBelow ? Paper.worked(-middle) : middle))"
        problem.lead.insert(Step("What does |\(minus)| mean?", "It's how far \(X) is from \(Paper.text(middle)). \(isInside ? "Within" : "More than") \(Paper.text(far)) of it is \(isInside ? "between \(a.replacingOccurrences(of: "-", with: "−")) and \(b.replacingOccurrences(of: "-", with: "−"))" : "below \(a.replacingOccurrences(of: "-", with: "−")) or above \(b.replacingOccurrences(of: "-", with: "−"))").", []), at: 0)
        problem.text = input
        return problem
    }

    /// "P(X < 3 or X > 7)": everything but what's between.
    private static func outside(_ question: StatsText, _ input: String) -> Problem? {
        guard question.count(#"\bP ?\("#) == 1 else { return nil }
        var parts: [String], all: Range<String.Index>
        if let m = groups(#"\bP ?\( ?((?-i:[A-Z])) ?([<≤]) ?"# + N + #" (?:or|∪) ((?-i:[A-Z])) ?([>≥]) ?"# + N + #" ?\)"#, question.text) { parts = m.parts; all = m.all }
        else if let m = groups(#"\bP ?\( ?((?-i:[A-Z])) ?([>≥]) ?"# + N + #" (?:or|∪) ((?-i:[A-Z])) ?([<≤]) ?"# + N + #" ?\)"#, question.text) { parts = [m.parts[0], m.parts[4], m.parts[5], m.parts[6], m.parts[1], m.parts[2], m.parts[3]]; all = m.all }
        else { return nil }
        guard parts[1] == parts[4], let a = Double(parts[3]), let b = Double(parts[6]), a < b else { return nil }
        let X = parts[1], low = parts[2] == "<" ? "≤" : "<", high = parts[5] == ">" ? "≤" : "<"
        guard let one = FurtherChances.measured(question.text.replacingCharacters(in: all, with: "P(\(parts[3]) \(low) \(X) \(high) \(parts[6]))")), let value = one.value(one.event) else { return nil }
        let name = "P(\(X) \(parts[2]) \(parts[3]) or \(X) \(parts[5]) \(parts[6]))".replacingOccurrences(of: "-", with: "−")
        return Chances.answer(name, 1 - value, one.steps + [rest(name, value)], text: input)
    }

    private static func rest(_ name: String, _ value: Double) -> Step {
        Step("Take it from 1", "It's everything that isn't between them.", [MathLine(parts: [.symbol(name), .add([.one, .multiply([.minusOne, Chances.rough(value)])]), Chances.rough(1 - value)], relation: "≈")])
    }

    // MARK: Signs and words

    /// "The time taken, T minutes, is modelled by T ~ N(28, 6.25). Find the probability that a runner takes more than 30 minutes": told in signs and asked in words.
    private static func toldInSigns(_ question: StatsText, _ input: String) -> Problem? {
        guard question.count("~") == 1, !question.has(#"\bP ?\(|\b(?:hypothes\w*|significance|test)\b"#),
              let m = groups(#"(,? (?:is|are|can be|may be|could be|was|were) (?:modelled|described|represented|given) (?:by|as|using)(?: the| a)?(?: random variable| normal distribution| normal| distribution| model)*,?)? ?\b((?-i:[A-Z])) ?~ ?N ?\( ?(-?\d+(?:\.\d+)?) ?, ?(\d+(?:\.\d+)?)( ?\^ ?2)? ?\)"#, question.text) else { return nil }
        let spread = "\(m.parts[5].isEmpty ? "variance" : "standard deviation") \(m.parts[4])"
        // (The letter's own place in the sentence, "T minutes,", has nothing more to say.)
        var text = question.text.replacingCharacters(in: m.all, with: (m.parts[1].isEmpty ? " \(m.parts[2]) is" : " are") + " normally distributed with mean \(m.parts[3]) and \(spread)")
        text = text.replacingOccurrences(of: #",? ?(?-i:\b\#(m.parts[2]))(?: ?(?:cm|mm|km|kg|mg|ml|litres?|hours?|minutes?|seconds?|years?|days?|marks?|grams?|metres?|g|m|s|l)\b)?,(?= )"#, with: "", options: options).trimmingCharacters(in: .whitespaces)
        guard let plain = StatsText(text), !plain.has(PaperText.argued), var problem = ChanceStories.problem(plain, text) ?? byRule(plain, text) ?? inTime(plain, text) ?? FurtherChances.problem(plain, text) else { return nil }
        problem.text = input
        return problem
    }

    // MARK: A name for some of them

    /// "A bag is rejected if its mass is less than 488 g." Asked about the rejected ones, the condition goes in place of the name.
    private static func byRule(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bnormal(?:ly)? distribut\w+|\bfollows? a normal\b|\bmodelled by a normal\b"#) else { return nil }
        let unit = #"(?: ?(?:cm|mm|km|kg|mg|ml|litres?|hours?|minutes?|seconds?|years?|days?|marks?|grams?|metres?|g|m|s|l)\b)?"#, below = ChanceStories.under, over = ChanceStories.above
        let one = "(?:" + below + "|" + over + ")(?: than| of)? "
        let ends = "((?:" + one + #")-?\d+(?:\.\d+)?"# + unit + "(?: or (?:" + one + #")-?\d+(?:\.\d+)?"# + unit + ")?)"
        let called = #"(?:(?:classed|classified|described|graded|labelled|sold|known|considered|said|regarded|counted) (?:as |to be )?)?(?:a |an )?['‘"“]?([a-z]+)['’"”]?"#
        let patterns = [
            // "A bag is rejected if its mass is less than 488 g or more than 514 g."
            (#"(?<=^|[.;¦] |[.;¦]  )(?:A|An|Any|The|Each)?\b[^.;¦\d%]{2,40}? (?:is|are|will be) "# + called + #" (?:if|when|whenever) (?:its|their|the|it|they|he|she|his|her)\b[^.;¦\d%]{0,40}? "# + ends + #" ?(?=[.;¦]|$)"#, 1, 2),
            // "Bags with a mass of less than 488 g are rejected."
            (#"(?<=^|[.;¦] |[.;¦]  )(?:Any |All )?[^.;¦\d%]{2,40}? (?:(?:with|that|which|who|weighing|having|lasting|measuring|taking)\b[^.;¦\d%]{0,40}? )?"# + ends + #",? (?:is|are|will be) "# + called + #" ?(?=[.;¦]|$)"#, 2, 1)]
        var text = question.text, rules: [String: String] = [:]
        // "Cannot be used" is a name for them too, and the ones that can be are the rest.
        text = text.replacingOccurrences(of: #"\b(?:cannot|can ?not|can't|can’t) be (?:used|sold)\b"#, with: "is unusable", options: options)
        if text.range(of: "is unusable", options: options) != nil { text = text.replacingOccurrences(of: #"\bcan be (?:used|sold)\b"#, with: "is not unusable", options: options) }
        for (pattern, name, condition) in patterns {
            while let m = groups(pattern, text) {
                let word = m.parts[name].lowercased()
                guard rules[word] == nil, rules.count < 4 else { return nil }
                rules[word] = m.parts[condition].trimmingCharacters(in: .whitespaces)
                text.replaceSubrange(m.all, with: "")
            }
        }
        guard !rules.isEmpty, let start = groups(#"(?:^|(?<=[.?!¦,;] )|(?<=[.?!¦,;]  ))(?:hence |also )?(?:find|calculate|work out|determine|what|how many|estimate|state|write down)\b[^¦]*$"#, text) else { return nil }
        var story = String(text[..<start.all.lowerBound]), ask = String(text[start.all])
        if rules["rejected"] != nil, rules["accepted"] == nil { ask = ask.replacingOccurrences(of: #"\b(is|are|be|being) accepted\b"#, with: "$1 not rejected", options: options) }
        let asked = rules.keys.filter { groups(#"\b\#($0)\b"#, ask) != nil }
        // (Not one of them: everything else.)
        var isRest = false
        if asked.count == 1, let m = groups(#"\b(is|are|be|being) (not \#(asked[0]))\b"#, ask) { isRest = true; ask.replaceSubrange(m.all, with: "\(m.parts[1]) \(asked[0])") }
        guard asked.count == 1, let word = asked.first, let condition = rules[word], groups(#"\b(?:not|never|isn't|aren't|both|given|if|exactly|at least|at most|all|none|neither|either)\b"#, ask) == nil,
              // (Anything else said about them — how many are rejected, what one costs — is another question.)
              groups(#"\b\#(word)\b"#, story) == nil, groups(#"\b\#(word)\b.*\b\#(word)\b"#, ask) == nil else { return nil }
        let place = #"\b(?:(is|are|be|being|will be|would be|to be)(?: (?:classed|classified|described|graded|labelled|sold|known|considered|regarded|counted)(?: as| to be)?)? )(?:a |an )?['‘"“]?\#(word)['’"”]?"#
        guard let m = groups(place, ask) else { return nil }
        // Both ends of it: 1 less what's between.
        let two = groups("^(?:" + below + #")(?: than| of)? "# + N + unit + " or (?:" + over + ")(?: than| of)? " + N + unit + "$", condition)
        if condition.range(of: " or ", options: options) != nil {
            guard let two, let a = Double(two.parts[1]), let b = Double(two.parts[2]), a < b, groups(isRest ? #"\b(?:probability|proportion|percentage)\b"# : #"\bprobability\b"#, ask) != nil, groups(#"\b(?:at least|at most|no (?:more|less|fewer))\b"#, condition) == nil else { return nil }
            ask.replaceSubrange(m.all, with: "\(m.parts[1]) between \(two.parts[1]) and \(two.parts[2])")
            story = story.replacingOccurrences(of: #"^[ ¦]+"#, with: "", options: .regularExpression)
            if isRest {
                guard var problem = Chances.plain(story + ask) else { return nil }
                problem.text = input
                return problem
            }
            guard let one = FurtherChances.measured(story + ask), let value = one.value(one.event) else { return nil }
            let X = one.letter, name = "P(\(X) < \(two.parts[1]) or \(X) > \(two.parts[2]))".replacingOccurrences(of: "-", with: "−")
            return Chances.answer(name, 1 - value, one.steps + [rest(name, value)], text: input)
        }
        var said = condition
        if isRest {
            guard let end = groups(#"-?\d.*$"#, condition) else { return nil }
            said = (groups("^(?:" + below + ")", condition) != nil ? "more than " : "less than ") + end.parts[0]
        }
        ask.replaceSubrange(m.all, with: "\(m.parts[1]) \(said)")
        guard var problem = Chances.plain(story + ask) else { return nil }
        problem.text = input
        return problem
    }

    /// "She leaves home 20 minutes before school starts. Find the probability that she is late": the journey takes more than 20 minutes.
    private static func inTime(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bnormal(?:ly)? distribut\w+"#), question.has(#"\b(?:late|on time|in time)\b"#),
              let left = groups(#"(?:,? ?\b(?:if|when|given that) )?\b(?:he|she|[a-z]+) (?:leaves|sets off|sets out|left|starts out|departs)(?: (?:home|the house|from home|for (?:work|school|college)))? (\d+(?:\.\d+)?) (minutes|mins?) before (?:the |his |her )?(?:school|work|lessons?|class|college|train|bus|meeting|exam|film|lecture)(?: (?:starts?|begins?|leaves|departs|is due|is due to (?:start|leave|begin)|opens))?"#, question.text),
              question.has(#"\btime (?:taken |it takes |that it takes )?[^.;¦\d]{0,60}?\b(?:to|for|of|is|taken)\b"#) else { return nil }
        var text = question.text.replacingCharacters(in: left.all, with: "")
        guard let m = groups(#"\b(is|are|be|will be|was|arrives?|gets? (?:there|to (?:work|school)))(?: (?:at )?(?:school|work|college))? (not late|late|on time|in time)(?: for (?:the |her |his )?(?:school|work|lessons?|class|college|train|bus|meeting|exam|film|lecture))?\b"#, text), groups(#"\b(?:not|isn't|never|days|times|week|both)\b"#, text) == nil || m.parts[2].lowercased() == "not late" else { return nil }
        text.replaceSubrange(m.all, with: "takes \(m.parts[2].lowercased() == "late" ? "more" : "less") than \(left.parts[1]) minutes")
        guard text.range(of: #"\bminutes\b.*\bminutes\b"#, options: .regularExpression) != nil, var problem = Chances.plain(text) else { return nil }
        problem.lead.insert(Step(m.parts[2].lowercased() == "late" ? "Late means it takes more than \(left.parts[1]) minutes" : "In time means it takes less than \(left.parts[1]) minutes", "", []), at: 0)
        problem.text = input
        return problem
    }

    // MARK: Quartiles

    /// "The upper quartile is 34 cm": a quarter of them are above 34 cm. From one, the mean or the standard deviation; from two, both.
    private static func fromQuartiles(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bnormal(?:ly)? distribut\w+"#), question.has(#"\bquartiles?\b|\bpercentile\b"#), !question.has(#"~|\binterquartile\b|\bIQR\b|\bsample\b|%"#) else { return nil }
        var text = question.text, means: [String] = []
        let of = #"(?: of (?:the |these |a normal )?[a-z]+(?: of [a-z]+)?)?"#, unit = #"( ?(?:cm|mm|km|kg|mg|ml|hours?|minutes?|seconds?|years?|days?|marks?|grams?|metres?|g|m|s|l)\b)?"#
        while let m = groups(#"\b(?:the )?(?:(upper|third|lower|first) quartile|(\d{1,2})(?:st|nd|rd|th) percentile)"# + of + #" (?:is|=|of|are) ?"# + N + unit, text) {
            let share: Int, isAbove: Bool
            if m.parts[2].isEmpty { share = 25; isAbove = ["upper", "third"].contains(m.parts[1].lowercased()) } else { guard let k = Int(m.parts[2]), k > 0, k != 50 else { return nil }; share = k; isAbove = false }
            guard means.count < 2 else { return nil }
            means.append(m.parts[2].isEmpty ? "A quarter of them are \(isAbove ? "above" : "below") \(m.parts[3])." : "\(share)% of them are below \(m.parts[3]).")
            text.replaceSubrange(m.all, with: "\(share)% of values are \(isAbove ? "above" : "below") \(m.parts[3])\(m.parts[4])")
        }
        guard !means.isEmpty else { return nil }
        // (Two in one sentence: one each.)
        text = text.replacingOccurrences(of: #"(\d ?[a-z]*),? and (?=\d+% of values)"#, with: "$1. ", options: .regularExpression)
        guard var problem = Chances.plain(text) ?? (question.has(#"\bquartiles? of a normal distribution\b"#) ? Chances.plain("The values are normally distributed. " + text) : nil) else { return nil }
        problem.lead.insert(Step("What the \(question.has(#"\bpercentile\b"#) ? "percentile" : "quartile")\(means.count > 1 ? "s" : "") say\(means.count > 1 ? "" : "s")", means.joined(separator: " "), []), at: 0)
        problem.text = input
        return problem
    }

    // MARK: The same thing said another way

    /// "A coin with P(head) = 0.55", "3 out of every 5 customers", "taller than Steven", "the time by which 90% have finished": put the plain way, for the plain rules.
    private static func saidPlainly(_ question: StatsText, _ input: String) -> Problem? {
        var text = question.text
        func swap(_ pattern: String, _ with: String) { text = text.replacingOccurrences(of: pattern, with: with, options: options) }
        let numbers = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"], p = #"(0?\.\d+|\d+/\d+)(?!\d|\.\d)"#
        // The chance of a face, in signs or straight after the coin.
        func face(_ said: String) -> String? {
            switch said.lowercased() {
            case "h", "head", "heads", "a head": return "a head"
            case "t", "tail", "tails", "a tail": return "a tail"
            default: return Int(said).flatMap { (1...6).contains($0) ? "a \(numbers[$0 - 1])" : nil } ?? (numbers.prefix(6).contains(said.lowercased().replacingOccurrences(of: "a ", with: "")) ? "a " + said.lowercased().replacingOccurrences(of: "a ", with: "") : nil)
            }
        }
        if question.has(#"\b(?:coin|die|dice)\b"#) {
            if let m = groups(#",? ?(?:\b(?:has|having|with|where|for which|is such that|such that|so that|is biased so that) )+(?-i:P) ?\( ?(heads?|tails?|(?-i:[HT])|(?:a )?(?:one|two|three|four|five|six)|[1-6]) ?\) ?= ?"# + p, text), let one = face(m.parts[1]) {
                text.replaceSubrange(m.all, with: ". The probability of getting \(one) is \(m.parts[2])")
            } else if let m = groups(#",? ?(?:\b(?:has|having|with) )(?:a |the )?(?:probability|chance) (?:of )?(?:(?:getting|landing on|landing|showing|throwing) )?((?:a )?(?:heads?|tails?|one|two|three|four|five|six)) (?:of |is |equal to |= ?)?"# + p, text), let one = face(m.parts[1]) {
                text.replaceSubrange(m.all, with: ". The probability of getting \(one) is \(m.parts[2])")
            } else if let m = groups(#",? ?(?:\b(?:has|having|with) )(?:a |the )?(?:probability|chance) (?:of |= ?)?"# + p + #" (?:of |that it (?:lands on|shows|lands) )(?:(?:getting|landing on|landing|showing|throwing) )?((?:a )?(?:heads?|tails?|one|two|three|four|five|six))\b"#, text), let one = face(m.parts[2]) {
                text.replaceSubrange(m.all, with: ". The probability of getting \(one) is \(m.parts[1])")
            }
        }
        // "3 out of every 5 customers", "one in four students": a fraction of them all. (Not "3 of the 20 chosen", which is what was seen.)
        let number = #"(\d+|"# + numbers.joined(separator: "|") + ")"
        func count(_ s: String) -> Int? { Int(s) ?? numbers.firstIndex(of: s.lowercased()).map { $0 + 1 } }
        if let m = groups(#"\b(on average,? |an average of |in general,? |generally,? )?"# + number + #" (?:out of|in|of) (every |each )?"# + number + #" (?:of (?:the |its |all )?)?(?=[a-z]{3,})"#, text), let a = count(m.parts[2]), let b = count(m.parts[4]), a < b, !m.parts[1].isEmpty || !m.parts[3].isEmpty || a == 1 {
            text.replaceSubrange(m.all, with: "\(a)/\(b) of ")
            swap(#"^(?:in [^,.;\d]{3,40},? )(?=\#(a)/\#(b) of )"#, "")
        }
        // "Steven is 180 cm tall… taller than Steven."
        if question.has(#"\bnormal(?:ly)? distribut\w+"#), let m = groups(#"(?<=^|[.;¦] |[.;¦]  )((?-i:[A-Z])[a-z]+) (?:is|weighs|takes|scores|scored|took|has a (?:height|mass|weight|score|time) of|runs it in) (\d+(?:\.\d+)? ?(?:cm|mm|km|kg|mg|ml|hours?|minutes?|seconds?|years?|marks?|grams?|metres?|g|m|s)?)(?: tall| long| heavy| old)?(?: ?\.|,? and\b)"#, text) {
            let name = m.parts[1], rest = text.replacingCharacters(in: m.all, with: "")
            if groups(#"\bthan (?-i:\#(name))\b(?! ?'s)"#, rest) != nil, !["He", "She", "It", "They", "The", "This", "That"].contains(name) {
                text = rest.replacingOccurrences(of: #"\bthan (?-i:\#(name))\b"#, with: "than " + m.parts[2].trimmingCharacters(in: .whitespaces), options: options)
                guard text.range(of: #"\b\#(name)\b"#, options: .regularExpression) == nil else { return nil }
            }
        }
        // "X has a binomial distribution with mean 12 and variance 3. Find n and p."
        if !question.has("~"), question.has(#"\bfind (?:the )?(?:values? of )?(?:n|p)\b"#) {
            swap(#"\b(?:The )?(?:discrete )?(?:random variable )?((?-i:[A-Z])) (?:has|follows) (?:a |the )?binomial distribution(?: (?:B ?\(n, ?p\)|with parameters n and p))?,?(?: (?:with|and has|which has|has)(?: a)? mean (?:of )?"# + N + #" and(?: a)? variance (?:of )?"# + N + ")?", "$1 ~ B(n, p). E($1) = $2 and Var($1) = $3")
            swap(#"\bE\([A-Z]\) = and Var\([A-Z]\) = (?=[.;]|$)|\bE\([A-Z]\) =  and Var\([A-Z]\) = ?(?=[ .;]|$)"#, "")
        }
        // "The pass mark is 10. Find the probability that she passes": that she gets at least 10 right.
        if let mark = groups(#"(?<=^|[.;¦] |[.;¦]  )(?:The pass mark (?:for the test )?is (\d+)(?: marks?| correct answers?| out of \d+)?|To pass(?: the (?:test|exam|quiz))?,? (?:a|the|each) \w+ (?:must|needs to|has to|need to) (?:get|answer) (?:at least )?(\d+)(?: or more)?(?: of the)?(?: questions?| answers?)?(?: correct(?:ly)?| right)?) ?\."#, text),
           !mark.parts[1].isEmpty || groups(#"\bat least\b|\bor more\b"#, mark.parts[0]) != nil,
           let passes = groups(#"\b(probability|chance) (?:that|of) ((?:he|she|the [a-z]+|(?-i:[A-Z])[a-z]+)) (?:passes|will pass|passing|pass)(?: the (?:test|exam|quiz))?(?= ?[.?¦]* ?$)"#, text), mark.all.upperBound <= passes.all.lowerBound {
            text.replaceSubrange(passes.all, with: "\(passes.parts[1]) that \(passes.parts[2]) gets at least \(mark.parts[1].isEmpty ? mark.parts[2] : mark.parts[1]) correct")
            text.replaceSubrange(mark.all, with: "")
        }
        // "Each dart has probability 0.2 of landing in the bullseye", "D is the number of darts that land in it. Find P(D ≥ 10)".
        swap(#"\b(?:Each|Every|Any) ([a-z]+(?: [a-z]+)?) has (?:a |the )?(?:probability|chance) (?:of )?"# + p + #" of (?=[a-z]+ing\b)([^.;¦\d]{3,60}?)(?= ?[.;¦])"#, "The probability of a $1 $3 is $2")
        if !question.has("~"), let said = groups(#"(?<=^|[.;¦] |[.;¦]  )(?:Let |The )?(?:discrete )?(?:random variable )?((?-i:[A-Z])) (?:is|be|represents?|denotes?|stands for|counts) the (?:total )?number of ([^.;,¦\d]{3,70}?) ?[.;]"#, text),
           let asked = groups(#"(?<=[.;¦] |[.;¦]  )(?:hence |also )?((?:find|calculate|work out|determine|what is) )?(?-i:P) ?\( ?(?-i:\#(said.parts[1])) ?([<>≤≥=]) ?(\d+) ?\)(?= ?[.?¦]* ?$)"#, text), said.all.upperBound <= asked.all.lowerBound,
           let words = ["<": "fewer than", ">": "more than", "≤": "at most", "≥": "at least", "=": "exactly"][asked.parts[2]] {
            text.replaceSubrange(asked.all, with: "Find the probability that \(words) \(asked.parts[3]) \(said.parts[2])")
            text.replaceSubrange(said.all, with: "")
        }
        // "The time by which 90% of the students have finished."
        swap(#"\bthe time (?:by|within) which (\d+(?:\.\d+)? ?%) of (the |all )?([a-z ]{3,30}?) (?:have|will have|had) (?:finished|completed (?:it|the \w+)|arrived|answered)(?: (?:it|the \w+))?(?= ?[.?]? ?$)"#, "the time that $1 of $2$3 take less than")
        // "The probability that she hits the target at least once": at least one hit.
        swap(#"\b(probability|chance) (?:that|of) (?:(?:he|she|it|they|the [a-z]+|(?-i:[A-Z])[a-z]+) )?([^.;¦\d]{3,60}?) at least once\b"#, "$1 of at least one $2")
        guard text != question.text, let plain = StatsText(text), !plain.has(PaperText.argued), var problem = Chances.plain(text) ?? Counted.problem(plain, text) else { return nil }
        problem.text = input
        return problem
    }
}
