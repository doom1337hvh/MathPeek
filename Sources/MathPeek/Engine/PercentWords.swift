import Foundation

/// Percentages in stories: a price going up or down once and what it was, is or changed by, one
/// thing a percentage more than another, changes one after another, one amount as a percentage of
/// another, and tax. The whole question is read, with a mark left where each amount (§) and each
/// change (¶) was, so what's round them says which is which.
enum PercentWords {
    typealias Unit = NumberWords.Unit
    typealias Amount = Telling.Amount

    static func problem(_ given: NumberQuestion) -> Problem? {
        guard has(#"%|\bpercent|\bfraction\b|\d/\d|\b(?:by|of) (?:a|one) (?:half|third|quarter|fifth|tenth)\b|\b(?:a|one) (?:half|third|quarter|fifth) (?:off|more|less)\b"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        question.text = undated(question.text)
        // "£28 840 a year … each year": all of it by the year, so that needn't be said.
        if let found = groups(#"£\d+(?:\.\d+)? (?:per|an?|each|every) (hour|day|week|month|year)\b"#, in: question.text), !has(#"\binterest\b|\binvest|\bcompound\b"#, question.text) {
            let spans = Set(NumberQuestion.every(#"\b(hour|day|week|month|year)(?:s|ly)?\b"#, in: question.text).map { $0[1].lowercased() })
            if spans == [found[1].lowercased()], !has(#"\d+(?:\.\d+)?% (?:per|an?|each|every) |\b(?:each|every|per|an?) \#(found[1]) (?:for|after)|\b\#(found[1])(?:s|ly)\b"#, question.text) { question.text = question.text.replacingOccurrences(of: #"(?i) (?:per|an?|each|every) \#(found[1])\b"#, with: "", options: .regularExpression) }
        }
        // "Kim's salary is £28 000 … How much more does she earn each year?"
        else if has(#"\b(?:annual )?salary\b"#, question.text), !has(#"\b(?:interest|month\w*|weeks?|weekly|hour\w*|days?|years)\b|% (?:per|an?|each|every) "#, question.text), let found = groups(#"(?:,)? (?:per|a|each|every) year(?=[.?]?$)"#, in: question.text) { question.text = question.text.replacingOccurrences(of: found[0], with: "") }
        // "reduced by 1/5", "1/3 off": a fraction does what its percentage does.
        if let (text, step) = inPercent(question.text) {
            question.text = text
            guard var problem = [compared, chained, single].lazy.compactMap({ $0(question) }).first else { return nil }
            problem.lead.insert(step, at: 0)
            return problem
        }
        for kind in [plainly, asShare, fromTo, tax, multiplier, compared, chained, single] { if let problem = kind(question) { return problem } }
        return nil
    }

    /// "In 2019 a car was worth £16 000. By 2021 it had gone down by 15%. How much was it worth in 2021?": the years only say which came first, where the change is the whole of it and the later one is asked for.
    private static func undated(_ text: String) -> String {
        let sentences = NumberQuestion.sentences(text), year = #"\b((?:19|20)\d\d)\b"#
        guard sentences.count == 3, !has(#"\b(?:each|every|per|annual\w*|yearly|a) (?:year|annum)|\bannual|\byearly|\bcompound|\binterest"#, text), !sentences[0].contains("%"), NumberQuestion.every("%", in: sentences[1]).count == 1, !sentences[2].contains("%") else { return text }
        let years = sentences.map { NumberQuestion.every(year, in: $0).compactMap { Int($0[1]) } }
        guard years[0].count == 1, years[2].count == 1, let first = years[0].first, let last = years[2].first, first < last, years[1] == [last] || years[1] == [first, last] else { return text }
        let plain = sentences.map { $0.replacingOccurrences(of: #"(?i),? ?\b(?:between \d{4} and|from \d{4} to|in the year|at the (?:start|end) of|in|by|at) \#(year),?"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
        guard !plain.contains(where: { has(year, $0) }), let asked = plain.last else { return text }
        return (plain.dropLast() + [asked.trimmingCharacters(in: CharacterSet(charactersIn: " .?")) + " now?"]).joined(separator: " ").replacingOccurrences(of: #" in total(?=[.,])"#, with: "", options: .regularExpression)
    }

    /// A price going up or down by a fraction, told as a percentage.
    private static func inPercent(_ input: String) -> (String, Step)? {
        guard !input.contains("%") else { return nil }
        var text = input
        for (word, size) in [("half", "1/2"), ("third", "1/3"), ("quarter", "1/4"), ("fifth", "1/5"), ("tenth", "1/10")] { text = text.replacingOccurrences(of: "(?i)\\b(?:a|one) \(word)(?= (?:off|more|less|extra)\\b|[.,])", with: size, options: .regularExpression) }
        guard let found = groups(#"\b(?:increas(?:es?|ed|ing)|rais(?:es?|ed)|r(?:ises?|ose|isen)|decreas(?:es?|ed|ing)|reduc(?:es?|ed|ing)|f(?:alls?|ell|allen)|drop(?:s|ped)?|cut|lower(?:s|ed)?|reduction|discount|decrease|increase)\b(?: [a-z]+){0,5}? (?:by|of) (\d/\d+)(?=[.,?]| in\b| on\b| and\b| then\b| to\b)|(?<![\d./])(\d/\d+)(?= off\b| (?:reduction|discount|increase|decrease|extra)\b| (?:more|less|longer|heavier|taller) than\b)"#, in: text),
              case let written = found[1] + found[2], NumberQuestion.every(#"\d/\d+"#, in: text).count == 1, let size = NumberWords.size(written), size.double < 1, let percent = size * Rational(100), NumberWords.stops(percent) || percent.denominator == 3 else { return nil }
        let shown = NumberWords.stops(percent) ? NumberWords.written(percent) : "\(percent.numerator / 3) \(percent.numerator % 3)/3"
        return (text.replacingOccurrences(of: written, with: shown + "%"), Step("Write the fraction as a percentage", "Divide the top by the bottom, then multiply by 100.", [line(written, shown + "%")]))
    }

    static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static func said(_ value: Rational, _ unit: Unit = .none) -> String { NumberWords.said(value, unit) }

    // MARK: A change by a percentage

    /// "Reduce £65 by 30%", "Increase 240 g by 15%": an amount of something, so the answer is one too.
    private static func plainly(_ question: NumberQuestion) -> Problem? {
        // "Find 3/7 of £84": the answer's in pounds too.
        if let found = groups(#"^(?:\#(ask)) (\d+/\d+|\d+(?:\.\d+)?%) of (?=[£€$]|\d[\d.]* ?(?:\#(NumberQuestion.unitWord))\b)([^%/]+?)[.?]?$"#, in: question.text), let share = NumberWords.size(found[1]) {
            var telling = Telling(found[2])
            guard let amount = telling.takeAmount(), telling.text.trimmingCharacters(in: .whitespaces) == "§", let value = amount.value * share else { return nil }
            var steps = found[1].contains("%") ? [Step("Write the percentage as a decimal", "Per cent means out of 100, so divide by 100.", [line(found[1], NumberWords.written(share))]), Step("Multiply", "", [line("\(NumberWords.written(share)) × \(said(amount.value, amount.unit))", said(value, amount.unit))]).hinted("Multiply \(said(amount.value, amount.unit)) by that", "“Of” means multiply.")]
                : [Step("Divide by the bottom number", "The bottom says how many equal parts to split it into.", [line("\(said(amount.value, amount.unit)) ÷ \(share.denominator)", (amount.value / Rational(share.denominator)).map { said($0, amount.unit) } ?? "")])] + (share.numerator == 1 ? [] : [Step("Multiply by the top number", "The top says how many of those parts you want.", [line("\((amount.value / Rational(share.denominator)).map { said($0, amount.unit) } ?? "") × \(share.numerator)", said(value, amount.unit))])])
            guard let answer = NumberWords.answer(.exact(value), amount.unit, question.form, steps: &steps) else { return nil }
            return NumberWords.told("\(found[1]) of \(found[2])", answer, steps)
        }
        guard let found = groups(#"^(increase|raise|decrease|reduce|lower) (?=[£€$]|\d[\d.]* ?(?:\#(NumberQuestion.unitWord)|p)\b)([^%]+?) by (\d+(?:\.\d+)?)%[.?]?$"#, in: question.text), let rate = Rational.parse(found[3]) else { return nil }
        var telling = Telling(found[2])
        let change = Change(isUp: has("^(?:inc|rai)", found[1]), rate: rate)
        guard let amount = telling.takeAmount(), telling.text.trimmingCharacters(in: .whitespaces) == "§", let multiplier = change.multiplier, multiplier.numerator > 0, let value = amount.value * multiplier else { return nil }
        var steps = [change.step, Step("Multiply", "", [line("\(said(amount.value, amount.unit)) × \(NumberWords.written(multiplier))", said(value, amount.unit))]).hinted("Multiply \(said(amount.value, amount.unit)) by it", "That gives the new amount in one go.")]
        guard let answer = NumberWords.answer(.exact(value), amount.unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told("after the change", answer, steps)
    }

    struct Change {
        var isUp: Bool, rate: Rational
        var percent: String { NumberWords.written(rate) + "%" }
        /// What it's multiplied by.
        var multiplier: Rational? { (rate / Rational(100)).flatMap { isUp ? Rational(1) + $0 : Rational(1) - $0 } }
        /// "20% off leaves 80%", as the first step of the working.
        var step: Step {
            let left = isUp ? Rational(100) + rate : Rational(100) - rate, all = left.map(NumberWords.written) ?? ""
            return Step("Find the multiplier", isUp ? "Going up by \(percent) makes 100% into \(all)%." : "Going down by \(percent) leaves \(all)%.",
                        [NumberWords.line("100% \(isUp ? "+" : "−") \(percent)", "\(all)% = \(multiplier.map(NumberWords.written) ?? "")")])
                .hinted(nil, isUp ? "Add the \(percent) to 100%, then divide by 100 to write it as a decimal." : "Take the \(percent) from 100%, then divide by 100 to write it as a decimal.")
        }
    }

    static let rate = #"(\d+(?:\.\d+)?|\d+ \d/\d+)%"#
    private static let further = #"(?:an? )?(?:further |another |additional |extra )?"#
    /// "increases", "increases the price of a kettle by", "rises in value by": the word for going up or down, and what's between it and its percentage.
    private static let between = #"(?:(?: [a-z'’-]+){0,7}? by| in (?:value|price|size|cost|number|weight|mass|height))?"#
    private static let addedOn = #"(?: (?:is|are|was|were|has been|will be))?(?: then)?(?: (?:added|charged|included|made|given))?(?:(?: on)? (?:to|on) (?:the|this|its|his|her|a|your|all) (?:price|cost|bill|amount|total|meal|prices|cost price)| on(?=[.,]))?"#
    private static let ups: [String] = [
        #"(?:increas(?:es?|ed|ing)|rais(?:es?|ed|ing)|r(?:ises?|ose|isen|ising)|gr(?:ows?|ew|own|owing)|go(?:es|ne)? up|went up|going up|up(?= by| \d)|appreciat(?:es?|ed)|gain(?:s|ed)?|puts? up|marks? up|marked up|climb(?:s|ed)|jump(?:s|ed))\#(between) \#(further)\#(rate)(?: of (?:its|their) (?:original |previous )?(?:value|price|weight|mass))?"#,
        #"(?:(?:adds?|added|makes?|made|making|wants? to make|gives?|gave|gets?|got) (?:on )?(?:an? )?)?\#(rate) (?:pay |price |salary |wage )?(?:increase|rise|raise|growth|gain|mark-?up|profit|bonus|service charge|tip|booking fee|surcharge|commission|extra free|extra|more(?! than))(?: (?:in|on) (?:the |its |her |his |their )?(?:price|value|pay|salary|cost))?"#,
        #"(?:pay |price |salary |wage )?(?:increase|rise|raise|growth|gain|mark-?up|profit|bonus|service charge|tip|booking fee|surcharge) of \#(further)\#(rate)\#(addedOn)"#,
        #"the (?:rate|cost) of (?:vat|value added tax|sales tax) is \#(rate)"#,
        #"(?:(?:adds?|added|charges?|charged) )?(?:vat|value added tax(?: \(vat\))?|sales tax|tax)(?: is| was)?(?: then)?(?: charged| added| paid)?(?: (?:to|on) the (?:price|bill|cost))?(?: at| of|:)?(?: a rate of| the rate of)? \#(rate)\#(addedOn)"#,
        #"(?:(?:adds?|added|charges?|charged|pays?|paid) )?\#(rate) (?:vat|sales tax|value added tax)\#(addedOn)"#,
        #"(?:adds?|added|puts?) (?:on )?\#(further)\#(rate)(?: on)?(?: (?:to|for) (?:the|its|this|a) (?:price|cost|bill|amount|service|tip))?"#,
    ]
    private static let downs: [String] = [
        #"(?:decreas(?:es?|ed|ing)|reduc(?:es?|ed|ing)|f(?:alls?|ell|allen|alling)|drop(?:s|ped)?|go(?:es|ne)? down|went down|going down|down(?= by| \d)|depreciat(?:es?|ed)|lower(?:s|ed)?|cuts?|shr(?:inks?|ank|unk)|los(?:es?|t|ing)|marks? down|marked down|declin(?:es?|ed))\#(between) \#(further)\#(rate)(?: of (?:its|their|his|her|the) (?:original |previous |starting |initial )?(?:value|price|weight|mass|body weight|height|population))?"#,
        #"\#(rate)[- ](?:off|discount|reduction|decrease|loss|fall|drop|price cut|pay cut|depreciation|cut|saving)(?: (?:on |in )?(?:all |the |its |their |every(?:thing| item)? ?)*(?:(?:normal|usual|original|marked) )?(?:prices?|items?|values?|goods|stock|clothes|shoes|toys|cost)?(?![a-z]))?"#,
        #"(?:discount|reduction|decrease|loss|fall|drop|price cut|pay cut|depreciation|cut|saving) of \#(further)\#(rate)(?: (?:is|was) (?:given|made))?"#,
    ]
    /// The first change in a question, taken out with ¶ left where it was.
    static func takeChange(_ telling: inout Telling) -> Change? {
        // Whichever is said first, and of those the longest.
        var best: (at: Int, length: Int, isUp: Bool, pattern: String)?
        for (isUp, patterns) in [(true, ups), (false, downs)] {
            for pattern in patterns {
                guard let regex = Patterns.expression(pattern: "\\b" + pattern, options: [.caseInsensitive]) ?? nil,
                      let match = regex.firstMatch(in: telling.text, range: NSRange(telling.text.startIndex..., in: telling.text)) else { continue }
                // (By where its percentage is: that's what tells one change from the next.)
                guard let whole = Range(match.range, in: telling.text), let sign = telling.text[whole].firstIndex(of: "%") else { continue }
                let at = telling.text.distance(from: telling.text.startIndex, to: sign)
                if best == nil || at < best!.at || (at == best!.at && match.range.length > best!.length) { best = (at, match.range.length, isUp, pattern) }
            }
        }
        guard let best, let found = telling.take("\\b" + best.pattern, leaving: "¶"), let written = found.dropFirst().first(where: { !$0.isEmpty }), let rate = NumberWords.size(written), rate.numerator > 0 else { return nil }
        return Change(isUp: best.isUp, rate: rate)
    }

    // MARK: What's asked

    static let ask = #"(?:how much (?:is|was|are|were|will|would)(?= (?:the|his|her|its|their)\b)|work out|find|calculate|what (?:is|was|will be|would be|were|will|would)|how much|how (?:many|tall|heavy|long|high|old|far|wide|deep|big|fast)|write down|state|determine|what did|what does|what (?:mass|weight|amount|quantity|length|volume|number|sum)(?= (?:of|is|are|does|did|will|would|should|must|has|have|can)\b))"#

    /// "in one year", "last year": when it happened, and not a rate for each.
    private static let onceOnly = #",? ?\b(?:in|during|over|after|at the (?:start|end|beginning) of|by the end of|at the) (?:one|a|the|1|that|this|its|his|her)(?: first)? (?:year|month|week|day)\b|\b(?:last|this) (?:year|month|week)\b"#

    private enum Asked { case old, new, change }

    /// Whether the amount told is what there was before the change or after it, from the words round it.
    private static func isAfter(_ text: String) -> Bool? {
        // "a £90 jacket", "£15 000 new": what it costs in the shop.
        if has(#"\ba § (?!sale)[a-z]|§,? (?:when )?new\b|\bthen-year\b[^.?§]{0,45}§"#, text) { return false }
        let final = [#"§[^.?§]{0,40}? (?:in|during) (?:a|the|this|that)(?: ¶| spring| summer| winter| january| big)?,? sale\b"#, #"§[^.?§]{0,40}? (?:after|including|inclusive|inc|with vat|now|today|includes?)\b"#, #"\bsale\b[^.?§]{0,20}\b(?:price|cost)[^.?§]{0,25}§"#,
                     #"\bsale (?:price )?§"#, #"\b(?:new|sale|reduced|final|selling|discounted|increased|current|total|resulting)\b[^.?§]{0,45}§"#, #"¶ to §"#, #"\bnow\b[^.?§]{0,25}§"#, #"\b(?:result|answer|total)\b[^.?§]{0,12}§"#,
                     #"\b(?:including|includes|inclusive of|with|includes a|including a)\b (?:vat|tax|the vat|¶)[^.?§]*§"#, #"\bafter (?:a |the |an |this |his |her )?(?:¶|increase|reduction|discount|rise|pay rise|vat)[^.?§]*§"#, #"§,? (?:which |and )?(?:mak(?:es|ing)|made|at|for) (?:a |an )?¶"#,
                     #"\bs(?:old|ells?|elling)\b[^.?§]{0,50}§\.?[^.?§]*¶"#, #"\bat the end\b[^.?§]*§|\bby the end\b[^.?§]*§"#, #"§[^.?§]*\. ?(?:this|the price|the cost|the total|it) (?:price )?(?:includes|is after|is inclusive of|already includes)\b"#, #"¶ (?:is |was )?(?:already )?included"#,
                     #"\ba ¶[^.?§]{0,30}(?:so|and)[^.?§]{0,20}\b(?:pays|paid|costs)\b[^.?§]{0,10}§"#, #"\b(?:pays|paid|buys|bought)\b[^.?§]{0,40}§[^.?§]*\b(?:sale|with (?:a )?¶|after|at ¶|¶)"#, #"\bin (?:a|the)(?: ¶)? sale\b[^.?§]*§"#]
        let start = [#"\b(?:normal|normally|usual|usually|original|originally|full|old|previous|previously|first|marked|list|regular)\b[^.?§]{0,45}§"#, #"§,? (?:plus|\+|excluding|before|without|exclusive|ex\b|normally|usually|originally)"#, #"§,? (?:and|\+) (?:vat )?¶"#,
                     #"\bbefore (?:vat|tax|the)\b[^.?§]{0,30}§"#, #"\b(?:was|were)\b [^.?§]{0,12}§\. (?:it|they|the [a-z ]+|this) (?:has|have|is|are) (?:now |since )?(?:been )?¶"#, #"\bfrom §"#]
        let isFinal = final.contains { has($0, text) }, isStart = start.contains { has($0, text) }
        // ("a coat costs £60 in a sale" and "normally costs £60 … in the sale" can both look like the first.)
        if isFinal && isStart { return nil }
        if isFinal { return true }
        if isStart { return false }
        return nil
    }

    /// "A coat costs £51 in a sale after a reduction of 15%. What was its original price?", "Kim gets a 4% pay rise. Her new salary is £27 040. What was it before?",
    /// "A plumber charges £145 plus VAT at 20%. Work out the total cost", "A TV costs £540 including 20% VAT. How much is the VAT?"
    private static func single(_ question: NumberQuestion) -> Problem? {
        guard question.text.filter({ $0 == "%" }).count == 1 else { return nil }
        var rest = Telling(question.text)
        guard let change = takeChange(&rest), let multiplier = change.multiplier, multiplier.numerator > 0 else { return nil }
        // (Every year, or for so many years: that's a change again and again.)
        guard !rest.has(#"¶ (?:each|every|per|a(?= (?:year|month|week|day|hour|time)\b)|for each|for every) (?!sale)|\bper annum\b|\bannual(?:ly)?\b|\b(?:each|every) (?:year|month|week|day|time)\b|\binterest\b|\binvest|\byears\b|\bmonths\b|\bbounce"#) else { return nil }
        let years = Set(NumberQuestion.every(#"\b(?:in|since|from) ((?:19|20)\d\d)\b"#, in: rest.text).map { $0[1] })
        guard years.count <= 1 else { return nil }
        if !years.isEmpty { while rest.take(#"\b(?:in|since|from) (?:19|20)\d\d\b"#, leaving: "then-year") != nil {} }
        guard let amount = rest.takeAmount(), !rest.has(#"\d"#) else { return nil }
        // A wage for an hour stays one for an hour.
        var periods = Set<String>()
        while rest.take(#"\blast (?:year|month|week)\b|\b(?:a|one) (?:year|month|week) ago\b"#, leaving: "then-year") != nil {}
        while rest.take(#"\bthis (?:year|month|week)\b"#, leaving: "now") != nil {}
        while let found = rest.take(onceOnly, leaving: found(onceOnly, rest.text).map { has("end", $0) ? "at the end" : has("start|beginning", $0) ? "at the start" : "meanwhile" } ?? "") { _ = found }
        while let found = rest.take(#"\b(?:per|a|an|each|every) (hour|day|week|month|year|litre|kg|metre)\b|\b(hourly|weekly|monthly|yearly|annual)\b"#, leaving: "") {
            periods.insert(["hourly": "hour", "weekly": "week", "monthly": "month", "yearly": "year", "annual": "year"][found[2].lowercased()] ?? found[1].lowercased())
        }
        guard periods.count <= 1 else { return nil }

        // What's asked: the words of it are taken out, so that they don't count as said of the amount.
        let old = #"original|originally|normal|normally|usual|usually|full|old|previous|initial|undiscounted|pre-sale"#
        let asks: [(Asked, String)] = [
            (.change, #"\#(ask) (?:the )?(?:amount of )?¶ (?:on|for|of) [^.?]*[.?]?$"#),
            (.change, #"\#(ask) (?:the )?(?:amount (?:of )?)?(?:the )?(?:discount|reduction|increase|decrease|rise|pay rise|vat|tax|profit|loss|saving|tip|service charge|bonus|mark-?up)(?: (?:in|on|of|that)\b[^.?§]*)?(?: did [^.?§]*)?[.?]?$"#),
            (.change, #"\b(?:how much|what amount of) (?:of (?:this|the)[^.?§]{0,20} is )?(?:vat|tax|profit|discount|loss)\b[^.?§]*[.?]?$"#),
            (.change, #"\bby how much (?:did|does|has|was|is|will)?[^.?§]*(?:go(?:ne)? (?:up|down)|increase|decrease|reduced|rise|risen|fall|fallen|drop|change|raised)[^.?§]*[.?]?$"#),
            (.change, #"\bhow much (?:[a-z]+ ){0,3}?(?:does|did|do|will|would|can|is|has) [^.?§]*\b(?:sav(?:e|ed|ing)|los(?:e|t)|go(?:ne)? (?:up|down)|grow[n]?|fall(?:en)?|drop(?:ped)?|gain(?:ed)?)\b[^.?§]*[.?]?$|\bhow much (?:more|less|cheaper) [^.?§]*\b(?:now|after|than before|earns?|in the sale)\b[^.?§]*[.?]?$"#),
            (.old, #"\#(ask) [^.?]*?\b(?:\#(old))\b[^.?]*[.?]?$"#),
            (.old, #"\#(ask) [^.?]*?\b(?:before|without|excluding|exclusive of|not including)\b[^.?]*[.?]?$"#),
            (.old, #"\#(ask) [^.?§]*\b(?:at the start|then-year)\b[^.?§]*[.?]?$"#),
            (.old, #"\#(ask) (?:the )?number(?: i (?:started with|thought of|was thinking of))?[.?]?$|\bwhat number did [a-z]+ (?:start with|think of)[.?]?$"#),
            (.old, #"\bhow much (?:did|does) [^.?§]*\b(?:pay|buy|spend)\b[^.?§]*[.?]?$|\bhow much [^.?§]*\b(?:paid|pays|spent)\b[^.?§]*[.?]?$|\bwhat did [^.?§]* (?:pay|buy)\b[^.?§]*[.?]?$|\#(ask) (?:the |its |his |her )?cost price[^.?§]*[.?]?$"#),
            (.new, #"\#(ask) [^.?]*?\b(?:new|sale|reduced|final|total|selling|discounted|increased|now|after|including|with vat|altogether|in all|current|sold for|at the end|bill)\b[^.?]*[.?]?$"#),
            (.new, #"\bhow much (?:does|did|will|would|do|must|should|is|are|money does) [^.?§]*[.?]?$|\bwhat (?:does|will|would|did) [^.?§]*\b(?:pay|cost|earn|charge|sell|weigh)\b[^.?§]*[.?]?$|\bhow (?:many|heavy|tall|long|high) [^.?§]*[.?]?$|\#(ask) (?:the |its |his |her |their )?(?:price|cost|value|mass|weight|height|length|population|amount|salary|pay|wage)[^.?§]*[.?]?$"#),
        ]
        var asked: Asked?, wording = ""
        for (kind, pattern) in asks {
            // (Only the last sentence asks, unless the amount is told after it.)
            guard let found = groups(pattern, in: rest.text) else { continue }
            // "Work out the original price of a coat that costs § in the sale after ¶": what's told is kept.
            wording = found[0]
            if found[0].contains("§") || found[0].contains("¶") {
                guard let head = groups(#"^\#(ask) (?:the )?(?:amount of )?(?=¶ (?:on|for|of))|^\#(ask) (?:the |its |his |her |their )?(?:[a-z]+ ){0,3}?(?:price|cost|value|salary|number|mass|weight|amount|vat|discount|profit)(?: (?:before|without|excluding) (?:the )?(?:vat|sale|discount|reduction|increase))?(?: of| for)?"#, in: found[0]) else { return nil }
                rest.text = rest.text.replacingOccurrences(of: found[0], with: String(found[0].dropFirst(head[0].count)))
                wording = head[0]
            } else {
                rest.text = rest.text.replacingOccurrences(of: found[0], with: " ")
            }
            asked = kind
            break
        }
        guard var asked else { return nil }
        // ("How much more is it than bag B?" is about something else as well.)
        // ("The radius, 5 cm, goes up by 20%. Work out the new area" wants more than the new radius.)
        if let size = groups(#"\b(surface area|area|volume|perimeter|circumference|capacity)\b"#, in: wording)?[1], !has("\\b\(size)\\b", rest.text), groups(#"\d ?(?:mm|cm|m|km)\b(?! ?[²³^23])"#, in: question.text) != nil { return nil }
        guard !has(#"\bthan\b(?! (?:before|it (?:was|did|cost)|(?:he|she|they) (?:did|was|were)|last|usual|normal))|\bcompared?\b"#, wording) else { return nil }
        let isProfit = has(#"\b(?:profit|loss|mark-?up)\b"#, question.text), after = isAfter(rest.text)
        // "The reduction was £45", "He saves £12": the amount is the change itself.
        let isGap = has(#"(?<!\b(?:before|with|without|excluding|including|after|plus|the before) )(?<!\b(?:before|with|without|excluding|including|after) (?:the|this|a) )\b(?:reduction|increase|decrease|discount|saving|rise|vat|profit|loss|tip|service charge|difference|deposit|tax) (?:is|was|of|=|:) §|\b(?:saves?|saved) §|\b(?:reduced|increased|went up|goes up|fell|falls?|rises?|rose|dropped|lost|loses|up|down) by §|§ (?:off|discount|less|more|cheaper)\b"#, rest.text)
        // "How much did he pay?" is what it cost him where he sells it on, and what's left to pay after a discount.
        if case .old = asked, has(#"\b(?:pay|buy|spend)\b"#, wording), !has(#"\b(?:\#(old)|before|without|excluding|start)\b"#, wording), !isProfit { asked = .new }
        guard rest.isSpent(allowing: #"after|before|now|new|original(?:ly)?|total|increas\w*|decreas\w*|reduc\w*|profit|loss|discount|vat|tax|includ\w*|excluding|without|not|sells?|sold|selling|change|then|given|not including|last|one"#) || rest.text.contains("then-year") && rest.isSpent(allowing: #"after|before|now|new|then|year|original(?:ly)?|increas\w*|decreas\w*|reduc\w*"#) else { return nil }
        guard !rest.has(#"\bnot\b(?! including)|n't\b"#) else { return nil }

        let start: Rational, end: Rational, unit = amount.unit
        var steps: [Step]
        let sentenceOrder = rest.text.firstIndex(of: "§").flatMap { a in rest.text.firstIndex(of: "¶").map { a < $0 } } ?? false
        if isGap {
            guard let share = change.rate / Rational(100), let before = amount.value / share, let now = change.isUp ? before + amount.value : before - amount.value else { return nil }
            (start, end) = (before, now)
            if case .change = asked { return nil }
            steps = [Step("Divide by the percentage", "\(said(amount.value, unit)) is \(change.percent) of what it was before. Write that as a decimal and divide by it.", [line("\(said(amount.value, unit)) ÷ \(NumberWords.written(share))", said(before, unit))])]
            if case .new = asked { steps.append(Step(change.isUp ? "Add the change on" : "Take the change off", "That goes from what it was before to what it is now.", [line("\(said(before, unit)) \(change.isUp ? "+" : "−") \(said(amount.value, unit))", said(now, unit))])) }
        } else { switch after {
        case true?:
            guard let before = amount.value / multiplier else { return nil }
            (start, end) = (before, amount.value)
            // (The price it's sold at, given the price it's sold at: something was misread.)
            if case .new = asked { return nil }
            steps = [change.step, Step("Divide by the multiplier", "\(said(amount.value, unit)) is what it is after the change, so go back by dividing.", [line("\(said(amount.value, unit)) ÷ \(NumberWords.written(multiplier))", said(before, unit))])]
            if case .change = asked { steps.append(Step("Find the difference", "The question asks how much it changed by.", [line("\(said(max(start, end), unit)) − \(said(min(start, end), unit))", said(change.isUp ? (end - start)! : (start - end)!, unit))])) }
        default:
            // Nothing says it's afterwards. Before, where it's said to be or it's told before the change.
            guard after == false || sentenceOrder || has("¶ (?:on|for|of) ", rest.text) || { if case .new = asked { return true } else { return false } }(), let now = amount.value * multiplier, let part = amount.value * change.rate, let gap = part / Rational(100) else { return nil }
            if case .old = asked { return nil }
            (start, end) = (amount.value, now)
            if case .change = asked { steps = [Step("Find \(change.percent) of \(said(amount.value, unit))", "Divide by 100 to find 1%, then multiply by the percentage.", [line("\(NumberWords.written((change.rate / Rational(100))!)) × \(said(amount.value, unit))", said(gap, unit))])] }
            else { steps = [change.step, Step("Multiply", "", [line("\(said(amount.value, unit)) × \(NumberWords.written(multiplier))", said(now, unit))]).hinted("Multiply \(said(amount.value, unit)) by it", "That gives the new amount in one go.")] }
        } }
        let wanted: Rational?, name: String
        switch asked {
        case .old: (wanted, name) = (start, "before the change")
        case .new: (wanted, name) = (end, "after the change")
        case .change: (wanted, name) = (change.isUp ? end - start : start - end, "the change")
        }
        guard let wanted, let answer = NumberWords.answer(.exact(wanted), unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told(name, answer, steps)
    }

    private static func found(_ pattern: String, _ text: String) -> String? { groups(pattern, in: text)?[0] }
    private static func max(_ a: Rational, _ b: Rational) -> Rational { a.double > b.double ? a : b }
    private static func min(_ a: Rational, _ b: Rational) -> Rational { a.double > b.double ? b : a }

    // MARK: One thing against another

    /// The words that name something, for telling two things apart.
    static func words(_ text: String) -> Set<String> {
        let small: Set<String> = ["the", "a", "an", "of", "is", "was", "are", "were", "in", "on", "and", "his", "her", "its", "their", "than", "does", "did", "do", "to", "at", "that", "this", "has", "have", "had", "for", "it", "many", "much", "there"]
        return Set(text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { word in
            // (A capital by itself is a name, "bag A"; "a bag" isn't.)
            if word.count == 1, word.first!.isUppercase { return "·" + word }
            var low = word.lowercased()
            // ("this" and "does" aren't more than one of anything.)
            if low.count > 3, !small.contains(low), low.hasSuffix("s"), !low.hasSuffix("ss") { low.removeLast() }
            return low
        }).subtracting(small)
    }

    /// "Bag B costs 25% more than bag A. Bag A costs £40. How much does bag B cost?", "A is 20% more than B. A = 60. Work out B."
    private static func compared(_ question: NumberQuestion) -> Problem? {
        guard question.text.filter({ $0 == "%" }).count == 1, question.text.contains(" than ") else { return nil }
        var rest = Telling(question.text)
        guard let found = rest.take(#"([^.?,;]*?) (?:is|are|was|costs?|cost|weighs?|earns?|has|have|scored|scores|sold|sells|ran|contains|holds|saves?|spends?|got|gets?|received)(?: worth)? \#(rate) (more|less|fewer|bigger|larger|greater|smaller|heavier|lighter|longer|shorter|taller|higher|lower|cheaper|dearer|older|younger)(?: expensive)?(?: [a-z]+){0,2} than ([^.?,;]*?)(?: (?:does|did|do|is|has|costs?|earns?|weighs?))?(?=[.?,;]| and )"#, leaving: "¶"), let r = NumberWords.size(found[2]) else { return nil }
        // "Tom is 180 cm tall. He is 20% taller than Ben": he's the one the sentence before is about.
        var subject = found[1]
        if has(#"^\W*(?:he|she|it|this|they)\W*$"#, subject), let before = rest.text.components(separatedBy: "¶").first, let named = groups(#"([^.?]+?) (?:is|are|was|costs?|weighs?|earns?|has|scored|got|ran) [^.?]*\. ?$"#, in: before) { subject = named[1] }
        let isUp = has("^(?:more|bigger|larger|greater|heavier|longer|taller|higher|dearer|older)$", found[3]), change = Change(isUp: isUp, rate: r)
        let left = words(subject), right = words(found[4]), one = left.subtracting(right), other = right.subtracting(left)
        guard let multiplier = change.multiplier, multiplier.numerator > 0, !one.isEmpty, !other.isEmpty, let amount = rest.takeAmount(), !rest.has(#"\d"#) else { return nil }
        guard let clause = groups(#"[^.?,;]*§[^.?,;]*"#, in: rest.text)?[0], let asked = groups(#"\#(ask) (?!.*\#(ask))[^.?]*[.?]?$"#, in: rest.text)?[0], !asked.contains("§") else { return nil }
        // Which one the amount is of, and which is asked for: one or the other, not both.
        func side(_ text: String) -> Bool? {
            let said = words(text), isOne = !said.isDisjoint(with: one), isOther = !said.isDisjoint(with: other)
            return isOne == isOther ? nil : isOne
        }
        guard !has(#"\b(?:more|less|difference|altogether|total|between|percentage|both|together)\b"#, asked), let told = side(clause), let wanted = side(asked), told != wanted else { return nil }
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ").replacingOccurrences(of: clause, with: " ")
        guard rest.isSpent() else { return nil }
        guard let value = told ? amount.value / multiplier : amount.value * multiplier else { return nil }
        let unit = amount.unit, by = NumberWords.written(multiplier)
        var steps = [Step("Find the multiplier", "\(change.percent) \(found[3].lowercased()) than something is \(NumberWords.written((multiplier * Rational(100))!))% of it.", [line("\(NumberWords.written((multiplier * Rational(100))!))%", by)]).hinted(nil, change.isUp ? "Add the \(change.percent) to 100%, then divide by 100 to write it as a decimal." : "Take the \(change.percent) from 100%, then divide by 100 to write it as a decimal."),
                     Step(told ? "Divide by the multiplier" : "Multiply", told ? "\(said(amount.value, unit)) is after the \(change.percent), so go back by dividing." : "", [line("\(said(amount.value, unit)) \(told ? "÷" : "×") \(by)", said(value, unit))]).hinted(told ? nil : "Multiply \(said(amount.value, unit)) by it", told ? "\(said(amount.value, unit)) is after the \(change.percent), so go back by dividing." : "That gives the new amount in one go.")]
        guard let answer = NumberWords.answer(.exact(value), unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told("the other amount", answer, steps)
    }

    // MARK: One change after another

    /// "The price of a TV is increased by 20% and then decreased by 20%. Work out the overall percentage change", or what a price is after both, or was before both.
    private static func chained(_ question: NumberQuestion) -> Problem? {
        let count = question.text.filter { $0 == "%" }.count
        guard (2...4).contains(count), !has(#"\binterest\b|\binvest|\bper annum\b|\b(?:each|every) (?:year|month|week|day)\b"#, question.text) else { return nil }
        var rest = Telling(question.text), changes: [Change] = []
        while changes.count < count {
            if let first = changes.last, !rest.has(ups.joined(separator: "|") + "|" + downs.joined(separator: "|")), let more = rest.take(#"\b(?:by|of|(?:by |of )?(?:another|a further|an additional|an extra)) \#(rate)"#, leaving: "¶"), let r = NumberWords.size(more[1]) {
                changes.append(Change(isUp: first.isUp, rate: r))
                continue
            }
            // "rise by 5% one year and 8% the next"
            if let first = changes.last, changes.count == 1, !has(#"%[^.]*\b(?:increas|decreas|reduc|rise|rose|fall|fell|drop|off|discount|up|down)[a-z]*\b[^.%]*%"#, question.text), let more = rest.take(#"\b(?:and|then|and then|followed by) (?:by )?\#(rate)(?= (?:(?:in |the )*(?:next|following|second)\b))(?: in)?(?: the (?:next|following|second)(?: (?:year|month|week|day))?)"#, leaving: "¶"), let r = NumberWords.size(more[1]) {
                changes.append(Change(isUp: first.isUp, rate: r))
                continue
            }
            guard let next = takeChange(&rest) else { return nil }
            changes.append(next)
        }
        // (Said of the same thing: a change in the number sold and one in the price aren't a chain.)
        guard changes.allSatisfy({ ($0.multiplier?.numerator ?? 0) > 0 }), hasOneSubject(question.text, changes.count) else { return nil }
        if let span = rest.take(#"\b(?:after|over|at the end of) (?:the )?(\d|two|three|four|both) (?:years|months|weeks|days)\b"#, leaving: "after") { guard span[1].lowercased() == "both" ? count == 2 : NumberQuestion.count(span[1]) == count else { return nil } }
        while rest.take(#"\b(?:(?:the )?(?:following|next|first|second|third) (?:year|week|month|day)|(?:one|a) (?:year|week|month) later|(?:in )?one (?:year|week|month)|(?:in|from|since|by) (?:19|20)\d\d|in (?:january|february|march|april|may|june|july|august|september|october|november|december)|on (?:mon|tues|wednes|thurs|fri|satur|sun)day)\b"#) != nil {}
        let total = changes.compactMap(\.multiplier).reduce(Optional(Rational(1))) { product, next in product.flatMap { $0 * next } }
        guard let total else { return nil }
        let product = changes.compactMap(\.multiplier).map(NumberWords.written).joined(separator: " × ")
        let first = Step("Find each multiplier", changes.allSatisfy(\.isUp) ? "Add each percentage to 100%, then divide by 100 to write it as a decimal." : !changes.contains(where: \.isUp) ? "Take each percentage from 100%, then divide by 100 to write it as a decimal." : "Add an increase to 100%, and take a decrease from 100%. Then divide by 100.", changes.map { line("\($0.percent) \($0.isUp ? "up" : "down")", $0.multiplier.map(NumberWords.written) ?? "") })
        let harmless = #"takes? (?:off )?(?:a further|another)|then|after\w*|again|also|increas\w*|decreas\w*|reduc\w*|original|new|now|before|not|next|first|discount|vat|both"#
        if let asked = rest.take(#"\#(ask) (?:the )?(?:overall |total |single |final |combined |equivalent )+(?:percentage |% )?(?:change|increase|decrease|reduction|profit|loss|discount)\b[^.?§]*[.?]?$|\#(ask) (?:the )?percentage (?:change|increase|decrease|reduction) (?:in|of) [^.?§]*[.?]?$"#) {
            guard !has(#"§"#, rest.text) else { return nil }
            if let amount = rest.takeAmount() { _ = amount }
            guard rest.isSpent(allowing: harmless + "|§"), let gap = total - Rational(1), let percent = gap * Rational(100), !gap.isZero else { return nil }
            let isUp = percent.numerator > 0, size = isUp ? percent : percent.negated
            let said = asked[0].lowercased()
            // ("What is the overall percentage increase?" of what goes down has no answer to give.)
            guard !(has("increase|profit", said) && !isUp), !(has("decrease|reduction|loss|discount", said) && isUp) else { return nil }
            var steps = [first, Step("Multiply them", "One change after another is one multiplier times the next: the percentages can't just be added.", [line(product, NumberWords.written(total))]),
                         Step("Compare it with 1", "\(NumberWords.written(total)) is \(NumberWords.written((total * Rational(100))!))% of what it was.", []).hinted(nil, "How far above or below 1 it is, that's the change. Multiply that by 100 for the percentage.")]
            guard var answer = NumberWords.answer(.exact(size), .percent, question.form, steps: &steps) else { return nil }
            if has(#"\bchange\b"#, said) { answer = directed(answer, isUp ? "increase" : "decrease") }
            return NumberWords.told("the overall change", answer, steps)
        }
        guard let amount = rest.takeAmount(), !rest.has(#"[\d%]"#) else { return nil }
        let asksOld = groups(#"\#(ask) [^.?§]*\b(?:original|originally|before|normal|initial|at the start|first cost)\b[^.?§]*[.?]?$"#, in: rest.text), asksNew = groups(#"\#(ask) [^.?§]*\b(?:new|final|now|after|sale|total|pay|cost|price|value|population|worth|end)\b[^.?§]*[.?]?$"#, in: rest.text)
        guard let asked = (asksOld ?? asksNew)?[0], !has(#"\b(?:discount|reduction|increase|save|difference|more|less|percentage)\b"#, asked) || has(#"\b(?:after|before) (?:the|both|these|this)\b"#, asked) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ")
        let isLast = rest.has(#"\b(?:final|now|new|end|after (?:both|these|the|all))\b[^.?§]*§|§[^.?]*\b(?:after|now)\b"#), at = rest.text.firstIndex(of: "§"), from = rest.text.firstIndex(of: "¶")
        guard rest.isSpent(allowing: harmless), let at, let from else { return nil }
        let unit = amount.unit
        let value: Rational?, last: Step
        if asksOld != nil {
            guard isLast else { return nil }
            value = amount.value / total
            last = Step("Divide by the multipliers", "\(said(amount.value, unit)) is after every change, so go back by dividing.", [line("\(said(amount.value, unit)) ÷ (\(product))", value.map { said($0, unit) } ?? "")])
        } else {
            guard !isLast, at < from || rest.has(#"\b(?:original|starting|initial|normal|usual)\b[^.?]*§"#) else { return nil }
            value = amount.value * total
            last = Step("Multiply by each in turn", "Each change works on what was there after the one before.", [line("\(said(amount.value, unit)) × \(product)", value.map { said($0, unit) } ?? "")])
        }
        var steps = [first, last]
        guard let value, let answer = NumberWords.answer(.exact(value), unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told(asksOld != nil ? "before the changes" : "after the changes", answer, steps)
    }

    /// Whether the changes can be multiplied: all of one thing, or of two whose product is what's asked (a rectangle's sides for its area, the price and the number sold for the takings).
    private static func hasOneSubject(_ text: String, _ count: Int) -> Bool {
        let sides = Set(NumberQuestion.every(#"\b(?:length|width|height|base|radius|diameter|sides?)\b"#, in: text).map { $0[0].lowercased() })
        if !sides.isEmpty { return count == 2 && sides == ["length", "width"] && has(#"\brectang"#, text) && has(#"\bpercentage (?:change|increase|decrease) in (?:the |its )?area\b"#, text) }
        if has(#"\bnumber of\b"#, text), has(#"\b(?:prices?|costs?)\b"#, text) { return has(#"\b(?:income|revenue|takings|money (?:taken|made)|total sales)\b"#, text) }
        return true
    }

    /// "Write down the multiplier for a 3.5% decrease", "What single multiplier increases an amount by 12%?"
    private static func multiplier(_ question: NumberQuestion) -> Problem? {
        guard has(#"\bmultiplier\b|\bdecimal number\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        guard let change = takeChange(&rest), let value = change.multiplier, value.numerator > 0, rest.take(#"\#(NumberWords.ask) (?:the )?(?:single |decimal )*multiplier(?: (?:for|that|which|to|used|you|would|represents?|use|is|equivalent|needed|can|be|an|amount|a|number|the|gives?))*\b"#) != nil || rest.take(#"\bwhat (?:single |decimal )*multiplier\b"#) != nil,
              rest.isSpent() else { return nil }
        return NumberWords.told("the multiplier", NumberWords.written(value), [change.step])
    }

    // MARK: One amount as a part of another

    /// "Express 45p as a percentage of £1.80", "What fraction of 2 hours is 45 minutes?", "Sophie scored 42 out of 56. What percentage did she get?"
    private static func asShare(_ question: NumberQuestion) -> Problem? {
        let number = #"((?:£|€|\$)?\d+(?:\.\d+)?(?:p\b| ?\#(NumberQuestion.unitWord)\b)?)"#, text = question.text
        var form = question.form
        let isPercent: Bool, part: String, whole: String
        if let found = groups(#"^(?:write|express|give|work out|find|calculate|what is) \#(number)(?: as an? |, as an? )(percentage|fraction)(?: \(%\))? of \#(number)(?:,? in its (?:simplest|lowest) (?:form|terms))?[.?]?$"#, in: text) {
            (part, whole, isPercent) = (found[1], found[3], found[2].lowercased() == "percentage")
        } else if let found = groups(#"^(?:what|work out (?:the|what)|find (?:the|what)|calculate (?:the|what)|write down (?:the|what)) (percentage|fraction|%) (?:of|is) \#(number)(?: is| of) \#(number)[.?]?$"#, in: text) {
            let isOf = has(#"(?:percentage|fraction|%) of "#, text)
            guard isOf ? has(#" is \d| is £"#, text) : has(#"(?:percentage|fraction|%) is .* of "#, text) else { return nil }
            (whole, part, isPercent) = (isOf ? found[2] : found[3], isOf ? found[3] : found[2], found[1].lowercased() != "fraction")
        } else if let found = groups(#"^(?:in an? [a-z ]+,? )?[A-Za-z ]+ (?:scored|got|gets?|scores|answered|achieved|has|obtained) (\d+(?:\.\d+)?)(?: marks| questions| correct| right)? out of (?:a (?:possible|total(?: of)?) )?(\d+)(?: marks| questions)?(?: (?:in|on) an? [a-z ]+)?(?: correct(?:ly)?| right)?\. (?:what is this as an? (percentage|fraction)|(?:what|which) (percentage) (?:did|does|is|of the (?:marks|questions|test) did) [^.?\d]*|(?:work out|calculate|find|write|express) (?:his|her|their|this|the|[A-Z][a-z]+'s) (?:score|mark|result)? ?(?:as an? (percentage|fraction)|(percentage)(?: score| mark)?))[.?]?$"#, in: text) {
            guard !has(#"\bnot\b|\bwrong\b|\bincorrect\b|n't\b|\blose|\blost\b"#, text) else { return nil }
            (part, whole, isPercent) = (found[1], found[2], !(found[3] + found[5]).lowercased().contains("fraction"))
        } else { return nil }
        guard form.unit == nil, let a = amount(part), let b = amount(whole), a.kind == b.kind, b.size.numerator > 0, let share = a.size / b.size else { return nil }
        var steps: [Step] = []
        if a.unit != b.unit { steps.append(Step("Use the same unit", "You can only compare them when they're in the same unit.", [line("\(part) out of \(whole)", "\(NumberWords.written(a.size)) out of \(NumberWords.written(b.size))")])) }
        let fraction = a.size.isInteger && b.size.isInteger ? "\(a.size.numerator)/\(b.size.numerator)" : "\(NumberWords.written(a.size)) ÷ \(NumberWords.written(b.size))"
        if isPercent {
            guard let percent = share * Rational(100) else { return nil }
            form.isPercentage = false
            steps.append(Step("Write it as a fraction, then multiply by 100", "The part goes on the top and the whole goes on the bottom.", [MathLine(.symbol("\(fraction) × 100"), .symbol(NumberWords.stops(percent) ? NumberWords.written(percent) : NumberWords.longhand(.exact(percent))), relation: NumberWords.stops(percent) ? "=" : "≈")]))
            guard let answer = NumberWords.answer(.exact(percent), .percent, form, steps: &steps) else { return nil }
            return NumberWords.told("\(part) as a percentage of \(whole)", answer, steps)
        }
        guard !form.isRounded else { return nil }
        steps.append(Step("Write it as a fraction and simplify", "The part goes on the top and the whole goes on the bottom.", [MathLine(.symbol(fraction), .number(.exact(share)))]))
        return NumberWords.told("\(part) as a fraction of \(whole)", MathLine(.number(.exact(share))), steps)
    }

    private static func amount(_ written: String) -> (size: Rational, kind: String, unit: String)? {
        if let found = groups(#"^([£€$])(\d+(?:\.\d+)?)$"#, in: written), let size = Rational.parse(found[2]).flatMap({ $0 * Rational(100) }) { return (size, found[1] == "£" ? "money" : found[1], found[1]) }
        guard let found = groups(#"^(\d+(?:\.\d+)?) ?([a-z]*)$"#, in: written), let size = Rational.parse(found[1]) else { return nil }
        if found[2].isEmpty { return (size, "", "") }
        guard let unit = NumberQuestion.unit(found[2]), let all = size * unit.size else { return nil }
        return (all, unit.kind, NumberWords.written(unit.size))
    }

    /// "15% decrease": which way a change went, as part of the answer.
    private static func directed(_ answer: MathLine, _ way: String) -> MathLine { MathLine(.symbol(answer.text.replacingOccurrences(of: "  ", with: " ") + " " + way)) }

    // MARK: From one amount to another

    /// "The population went from 1240 to 1385. Work out the percentage increase", "He buys a bike for £120 and sells it for £150. Work out his percentage profit".
    private static func fromTo(_ question: NumberQuestion) -> Problem? {
        guard has(#"\bpercentage (?:increase|decrease|change|profit|loss|reduction|gain|discount|saving|rise|fall|drop)|\bpercentage[^.?]*\b(?:increase|decrease|reduced|profit|loss|go(?:ne)? (?:up|down)|rise|risen|fall|fallen|change|lose|lost|saved?|discount)"#, question.text), !question.text.contains("%") else { return nil }
        var rest = Telling(question.text)
        // "Work out the percentage change from 40 to 34": told and asked in one.
        if let found = groups(#"^(\#(ask) (?:the )?percentage (?:increase|decrease|change|reduction)(?: in [a-z ]+?)?,?) (?:from|when|if)(?: [a-z ]+?)? ([£€$]?\d[^ ]*(?: \#(NumberQuestion.unitWord))?) (?:to|(?:is |are )?(?:changes?|changed|increases?|increased|decreases?|decreased|reduced|goes up|goes down|rises|falls)(?: to)?) ([£€$]?\d[^ ?]*?(?: \#(NumberQuestion.unitWord))?)[.?]?$"#, in: question.text) {
            rest.text = "It went from \(found[2]) to \(found[3]). \(found[1])."
        }
        guard let asked = rest.take(#"(?:(?:\#(ask)|what|by what|write) [^.?]*)?\bpercentage\b(?! of\b)[^.?]*[.?]?$"#), !has(#"\d"#, asked[0]) else { return nil }
        // Two years: the first of them is what it was, the second what it is.
        let year = #"\b(?:in|by|from|since|to|between|and|during) ((?:19|20)\d\d)\b(?! people| students)"#
        let dates = NumberQuestion.every(year, in: rest.text).compactMap { Int($0[1]) }
        while let found = rest.take(year, leaving: "‡"), let one = Int(found[1]) { rest.text = rest.text.replacingOccurrences(of: "‡", with: Set(dates).count == 2 ? (one == dates.min() ? "originally" : "now") : "¤") }
        guard Set(dates).count <= 2 else { return nil }
        while rest.take(#"\blast (?:year|month|week)\b|\bat (?:birth|the start)\b"#, leaving: "originally") != nil {}
        while rest.take(#"\bthis (?:year|month|week)\b|\b(?:one|a|\d+|two|three|four|five|six|ten) (?:years?|months?|weeks?|days?) later\b"#, leaving: "now") != nil {}
        while rest.take(#"\b(?:(?:one|a|\d+) (?:years?|months?|weeks?) (?:later|ago)|last (?:year|month|week)|this (?:year|month|week)|(?:the )?(?:next|following|previous) (?:year|month|week|day))\b"#) != nil {}
        // "sells them for 45p each", "sells each pen for 45p": every one of them.
        var count: Rational?, steps: [Step] = []
        let money = #"([£€$]?\d+(?:\.\d+)?p?)"#
        if let found = rest.take(#"\b(?:buys?|bought) (?:a (?:box|pack|case|bag|crate|tray|packet) of )?(\d+) [a-z ]+? for (?:a total of )?\#(money)(?! each| per)"#, leaving: "from \(groups(#"\b(?:buys?|bought) (?:a [a-z]+ of )?\d+ [a-z ]+? for (?:a total of )?\#(money)"#, in: rest.text)?[1] ?? "")") {
            guard rest.take(#"\b(?:each|per [a-z]+|every one)\b"#, leaving: "") != nil else { return nil }
            count = Rational.parse(found[1])
        }
        var amounts: [Amount] = []
        let before = #"\b(?:from|buys?|bought|costs?|cost|pays|paid|was|were|had|weighed|originally|normally|normal price|usual price|original price|usually|started)\b"#, now = #"\b(?:to|sells?|sold|is now|now|new|reduced to|sale|in a sale|increased to|has|weighs|after|then)\b"#
        amounts = rest.takeAmounts()
        guard amounts.count == 2, !rest.has(#"\d"#), var first = same(amounts[0], amounts[1])?.0, var second = same(amounts[0], amounts[1])?.1 else { return nil }
        // Which was first is the order they're told in, unless the words say the other way round.
        let pieces = rest.text.components(separatedBy: "§")
        guard pieces.count == 3 else { return nil }
        let isOldFirst = has(before + #"[^§]*$"#, pieces[0]) && !has(#"\b(?:now|sold|sells|sale price|is worth|reduced to)\b[^§]*$"#, pieces[0]), isNewSecond = has(now, pieces[1])
        if !(isOldFirst && isNewSecond) {
            // "It is now £45. It was £60."
            guard has(#"\b(?:now|sale price|sold|sells)\b"#, pieces[0]), has(#"\b(?:was|bought|normal|normally|original|originally|usual|cost|paid)\b"#, pieces[1]), !has(#"\b(?:was|bought|cost|paid)\b"#, pieces[0]) else { return nil }
            swap(&first, &second)
        }
        guard rest.isSpent(allowing: #"now|new|then|increas\w*|decreas\w*|reduc\w*|sells?|sold|original(?:ly)?|before|after\w*|given|previous|next|profit|loss|discount|same|later|again"#) else { return nil }
        let unit: Unit = amounts[0].unit
        if let count {
            guard let all = second * count else { return nil }
            steps.append(Step("Find what they all sell for", "Multiply the price of one by how many there are.", [line("\(NumberWords.written(count)) × \(said(second, .money))", said(all, .money))]))
            second = all
        }
        guard first.numerator > 0, let gap = second - first, !gap.isZero, let share = gap / first, let percent = share * Rational(100) else { return nil }
        let isUp = gap.numerator > 0, size = isUp ? gap : gap.negated, whole = isUp ? percent : percent.negated, words = asked[0].lowercased()
        guard !(has("increase|profit|gain|rise|risen|up", words) && !isUp && !has("loss|decrease|change", words)), !(has("decrease|loss|lose|reduc|discount|fall|drop|down|saving|save", words) && isUp && !has("profit|increase|change", words)) else { return nil }
        let shown: Unit = count == nil ? unit : .money
        steps += [Step("Find the change", "Take the smaller amount from the bigger one.", [line("\(said(isUp ? second : first, shown)) − \(said(isUp ? first : second, shown))", said(size, shown))]),
                  Step("Divide by the first amount, then multiply by 100", "A percentage change is always out of what there was to begin with.", [MathLine(.symbol("\(said(size)) ÷ \(said(first)) × 100"), .symbol(NumberWords.stops(whole) ? NumberWords.written(whole) : NumberWords.longhand(.exact(whole))), relation: NumberWords.stops(whole) ? "=" : "≈")])]
        guard var answer = NumberWords.answer(.exact(whole), .percent, question.form, steps: &steps) else { return nil }
        if has(#"\bchange\b|\bor\b"#, words) { answer = directed(answer, isUp ? (has("profit", words) ? "profit" : "increase") : (has("loss", words) ? "loss" : "decrease")) }
        return NumberWords.told("the percentage change", answer, steps)
    }

    /// Two amounts in the same unit, or nil where they're of different kinds.
    static func same(_ a: Amount, _ b: Amount) -> (Rational, Rational)? {
        if a.unit == b.unit { return (a.value, b.value) }
        if let x = a.inPounds, let y = b.inPounds { return (x, y) }
        switch (a.unit, b.unit) {
        case (.measure(let one), .measure(let two)):
            guard let x = NumberQuestion.unit(one), let y = NumberQuestion.unit(two), x.kind == y.kind, let p = a.value * x.size, let q = b.value * y.size else { return nil }
            return (p, q)
        case (.count, .none), (.none, .count), (.count, .count): return (a.value, b.value)
        default: return nil
        }
    }

    // MARK: Tax

    /// "Sam earns £30 000 a year. He pays no tax on the first £12 570 and 20% tax on the rest. How much tax does he pay?"
    private static func tax(_ question: NumberQuestion) -> Problem? {
        guard question.text.filter({ $0 == "%" }).count == 1, has(#"\btax\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        let money = #"£(\d+(?:\.\d+)?)"#
        guard let free = rest.take(#"\b(?:(?:he|she|they|[A-Z][a-z]+) (?:pays|pay|does not pay|doesn't pay) (?:no |any )?(?:income )?tax on the first|(?:the )?(?:first)|(?:his|her|the|a) (?:personal|tax-free|tax free) (?:tax )?allowance (?:is|of)|(?:no |0% )(?:income )?tax (?:is paid )?on the first) \#(money)(?: (?:(?:of (?:his|her|their|the) (?:income|earnings|salary|wages?|pay) )?(?:is|are) (?:tax[- ]free|not taxed)|of (?:his|her|their|the) (?:income|earnings|salary|wages?|pay)|(?:he|she|they) earns?|is not taxed))?"#),
              let rated = rest.take(#"(?:(?:and|but) )?(?:then )?(?:(?:he|she|they|[A-Z][a-z]+) (?:pays|pay) )?(?:income )?(?:tax (?:at|of) )?(?:a rate of )?\#(rate)(?: (?:income )?tax)?(?: is paid)? on (?:the rest|the remainder|the remaining (?:amount|money|income|salary|part|£?\d+)|anything (?:over|above)(?: this| that)?|everything (?:over|above)(?: this| that)?|all (?:the |other )?(?:rest|income|money|earnings)(?: over| above)? ?(?:this|that)?|(?:the|any) (?:amount|money|income|earnings) (?:over|above) (?:this|that))(?: of (?:his|her|their|the) (?:income|earnings|salary|wages?|pay))?"#),
              let salary = rest.take(#"\b(?:earns?|earned|is paid|gets?|salary (?:is|of)|income (?:is|of)|wages? (?:is|are|of)|(?:pays|paid)(?: [a-z]+)?) \#(money)(?: (?:a|per|each|in a|in one|in a) year| per annum| annually)?"#),
              let first = Rational.parse(free[1]), let r = Rational.parse(rated[1]), let all = Rational.parse(salary[1]), let over = all - first, over.numerator > 0, let part = over * r, let paid = part / Rational(100) else { return nil }
        let wantsLeft = rest.take(#"\#(ask) (?:money |of (?:his|her|the) (?:salary|income|wages|pay) )?(?:does|will|is|did|has|do) (?:he|she|they|[A-Z][a-z]+) (?:have |take home|left|get|keep|earn)[^.?]*\b(?:after|left|home)\b[^.?]*[.?]?$|\#(ask) (?:his|her|their|the|[A-Z][a-z]+'s) (?:take-home|take home|net) (?:pay|salary|income)[^.?]*[.?]?$|\#(ask) (?:his|her|their|the|[A-Z][a-z]+'s) (?:pay|salary|income)? ?after (?:the )?tax[^.?]*[.?]?$"#) != nil
        guard wantsLeft || rest.take(#"\#(ask) (?:the )?(?:total )?(?:amount of )?(?:income )?tax\b[^.?]*[.?]?$"#) != nil, rest.isSpent(allowing: "tax") else { return nil }
        // (A month's tax out of a year's pay is another step.)
        guard !has(#"\b(?:month|week|monthly|weekly)\b"#, question.text) else { return nil }
        var steps = [Step("Take off what isn't taxed", "Tax is only paid on what's left.", [line("\(said(all, .money)) − \(said(first, .money))", said(over, .money))]),
                     Step("Find \(rated[1])% of the rest", "Divide by 100 to find 1%, then multiply by the percentage.", [line("\(NumberWords.written((r / Rational(100))!)) × \(said(over, .money))", said(paid, .money))])]
        var value = paid
        if wantsLeft { guard let left = all - paid else { return nil }; value = left; steps.append(Step("Take the tax off", "Take it from the whole of the pay, not only the taxed part.", [line("\(said(all, .money)) − \(said(paid, .money))", said(left, .money))])) }
        guard let answer = NumberWords.answer(.exact(value), .money, question.form, steps: &steps) else { return nil }
        return NumberWords.told(wantsLeft ? "pay after tax" : "the tax", answer, steps)
    }
}
