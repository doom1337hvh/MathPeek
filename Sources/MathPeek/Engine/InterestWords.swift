import Foundation

/// A percentage that happens again and again: simple and compound interest, depreciation and
/// growth by the year (or month, or bounce). What there is at the end, the interest alone,
/// what's lost, what there was at the start, how many years, or what one year adds.
enum InterestWords {
    typealias Unit = NumberWords.Unit

    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }

    private static let period = #"(?:year|annum|month|week|day|hour|quarter|minute)"#
    private static let wordCount = #"(?:\d+|one|two|three|four|five|six|seven|eight|nine|ten|twelve)"#
    private static let ask = PercentWords.ask

    static func problem(_ given: NumberQuestion) -> Problem? {
        if let problem = rate(given) ?? doubling(given) { return problem }
        guard given.text.contains("%"), has(#"\binterest\b|\binvest|\bannum\b|\bannual|\b(?:each|every|per|a) \#(period)\b|\bdepreciat|\bappreciat|\b\#(wordCount) \#(period)s\b|\bbounce|\byearly\b|\b(?:first|second|third) year\b"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        return yearByYear(question) ?? steady(question)
    }

    /// "The number of bacteria doubles every hour. There are 200 bacteria at 1 pm. How many are there at 5 pm?", "It halves every 3 years. How many will there be in 12 years?"
    private static func doubling(_ given: NumberQuestion) -> Problem? {
        guard has(#"\b(?:doubl|trebl|tripl|halv)es\b"#, given.text), !given.text.contains("%") else { return nil }
        var rest = Telling(given.text)
        guard let found = rest.take(#"\b(doubles|trebles|triples|halves)(?: in (?:number|size|value))? every (?:(\d+|two|three|four|five|six|ten) )?(second|minute|hour|day|week|month|year)s?\b"#, leaving: ""), let each = found[2].isEmpty ? 1 : NumberQuestion.count(found[2]), each > 0 else { return nil }
        let unit = found[3].lowercased(), isUp = found[1].lowercased() != "halves", by = found[1].lowercased() == "doubles" || !isUp ? 2 : 3
        // How long: said, or from one time of day to another.
        var time: Int?
        let clock = #"(\d{1,2}) ?(am|pm)"#
        if let one = rest.take(#",? ?\bat \#(clock)\b"#, leaving: "then"), let two = rest.take(#",? ?\bat \#(clock)\b"#, leaving: "later"), unit == "hour", let a = Int(one[1]), let b = Int(two[1]), (1...12).contains(a), (1...12).contains(b) {
            time = (b % 12 + (two[2].lowercased() == "pm" ? 12 : 0)) - (a % 12 + (one[2].lowercased() == "pm" ? 12 : 0))
        } else if let one = rest.take(#",? ?\b(?:after|in|at the end of) (\d+|two|three|four|five|six|ten) \#(unit)s\b|\b(\d+|two|three|four|five|six|ten) \#(unit)s later\b"#, leaving: "later") { time = NumberQuestion.count(one[1] + one[2]) }
        // (The time asked for is in the question itself, after the number there was to start with.)
        guard let time, time > 0, time % each == 0, time / each <= 20, let amount = rest.takeAmount(), !rest.has(#"\d"#), let asked = NumberQuestion.sentences(rest.text).last, has(#"\blater\b"#, asked), !asked.contains("§"), has(#"^(?:\#(PercentWords.ask)|how (?:many|much))\b"#, asked), !has(#"\b(?:more|less|fewer|times|percentage|fraction|ago|before)\b"#, asked) else { return nil }
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ")
        guard rest.isSpent(allowing: "then|now|start|beginning"), !rest.has(#"\blater\b"#), let many = Rational(by).power(time / each), let value = isUp ? amount.value * many : amount.value / many else { return nil }
        if case .count = amount.unit { guard value.isInteger else { return nil } }
        let times = time / each, name = by == 3 ? "trebles" : isUp ? "doubles" : "halves"
        var steps = [Step("Find how many times it \(name)", "Divide the whole time by how long each one takes.", each == 1 ? [] : [line("\(time) ÷ \(each)", "\(times)")]),
                     Step(isUp ? "Multiply by \(by) that many times" : "Halve it that many times", isUp ? "Multiplying again and again is a power: use how many times as the power." : "Halving again and again is dividing by a power of 2: use how many times as the power.", [line("\(NumberWords.said(amount.value, amount.unit)) \(isUp ? "×" : "÷") \(by)\(NumberWords.raised(times))", NumberWords.said(value, amount.unit))])]
        if each == 1 { steps[0] = Step("It \(name) once every \(unit)", "That's \(times) times.", []) }
        guard let answer = NumberWords.answer(.exact(value), amount.unit, given.form, steps: &steps) else { return nil }
        return NumberWords.told("how many later", answer, steps)
    }

    /// "£4000 is invested for 2 years at R% per annum compound interest. It's worth £4243.60 at the end. Work out R."
    private static func rate(_ given: NumberQuestion) -> Problem? {
        guard has(#"\brate\b|(?-i:\b[a-zA-Z]) ?%"#, given.text), has(#"\binterest\b|\bdepreciat|\binvest|\bper annum\b|\b(?:each|every|per|a) year\b"#, given.text), !has(#"\d ?%"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        var rest = Telling(question.text)
        let isSimple = has(#"\bsimple\b"#, rest.text), isDown = has(#"\bdepreciat|\bdecreas|\bfalls?\b|\bfell\b"#, rest.text)
        guard isSimple || isDown || has(#"\bcompound\b|\b(?:increases?|grows?|rises?) by\b"#, rest.text) else { return nil }
        let letter = rest.take(#"(?-i:\b([a-zA-Z])) ?%"#)?[1] ?? ""
        guard let asked = rest.take(#"\#(ask) (?:the )?(?:value of )?(?:(?-i:([a-zA-Z]))|(?:annual |yearly |percentage )?(?:rate(?: of (?:simple |compound )?(?:interest|depreciation))?|interest rate|percentage rate)(?: per annum| per year| each year)?)[.?]?$"#), asked[1] == letter || asked[1].isEmpty,
              let span = rest.take(#"\b(?:for|after|over|at the end of|in) (?:the |a period of |these )?(\d+|two|three|four|five|six|ten) years?(?: later)?\b"#), let n = NumberQuestion.count(span[1]), (1...50).contains(n) else { return nil }
        while let again = rest.take(#"\b(?:for|after|over|at the end of|in) (?:the |these |this )?(\d+|two|three|four|five|six|ten) years?(?: later)?\b"#) { guard NumberQuestion.count(again[1]) == n else { return nil } }
        let amounts = rest.takeAmounts()
        guard amounts.count == 2, amounts.allSatisfy({ $0.unit == amounts[0].unit }), !rest.has(#"\d"#), rest.isSpent(allowing: "each|every|per|a|interest|simple|compound|total|now|then|after|gets?|increas\\w*|decreas\\w*|at the end|same") else { return nil }
        let start = amounts[0].value, end = amounts[1].value, unit = amounts[0].unit
        // The second amount: what it's worth at the end, or the interest by itself.
        let isInterest = has(#"\b(?:interest|earns?|earned|gets?|receives?)\b[^.§]*§(?=[^§]*$)|§ (?:in |of )?interest"#, rest.text) && !has(#"\b(?:worth|value|total|altogether|in the account|balance)\b[^.§]*§(?=[^§]*$)|§ in the account"#, rest.text)
        guard start.numerator > 0, let whole = isInterest ? start + end : end, isDown ? whole.double < start.double : whole.double > start.double, let ratio = whole / start else { return nil }
        var steps: [Step], percent: Double
        if isSimple {
            guard let gain = whole - start, let each = gain / Rational(n), let share = each / start, let hundred = share * Rational(100) else { return nil }
            percent = hundred.double
            steps = [Step("Find the interest for one year", "Simple interest is the same every year, so share it out between the years.", [line("\(NumberWords.said(gain, unit)) ÷ \(n)", NumberWords.said(each, unit))]), Step("Write it out of what was invested", "", [line("\(NumberWords.said(each)) ÷ \(NumberWords.said(start)) × 100", "\(NumberWords.longhand(.exact(hundred)))%")]).hinted("Write it as a percentage of what was put in", "Divide it by what was put in, then multiply by 100.")]
        } else {
            let one = pow(ratio.double, 1 / Double(n))
            percent = abs(one - 1) * 100
            let root = n == 2 ? "√" : n == 3 ? "∛" : ""
            steps = [Step("Find what it's multiplied by altogether", "Divide the amount at the end by the amount at the start.", [line("\(NumberWords.said(whole, unit)) ÷ \(NumberWords.said(start, unit))", NumberWords.longhand(.exact(ratio)))]),
                     Step("Take the \(n == 2 ? "square root" : n == 3 ? "cube root" : "\(n)th root") for one year", "The same multiplier is used \(n) times.", [line(root.isEmpty ? "\(NumberWords.longhand(.exact(ratio)))^(1/\(n))" : "\(root)\(NumberWords.longhand(.exact(ratio)))", String(format: "%.6g", one) + (abs(one * 1e5 - (one * 1e5).rounded()) < 1e-6 ? "" : "…"))])]
        }
        // Money is rounded to the penny, so a rate a hair from a round one is that one.
        var form = question.form
        let near = (percent * 100).rounded() / 100
        if !form.isRounded {
            let check = isSimple ? start.double * (1 + near * Double(n) / 100) : start.double * pow(1 + (isDown ? -near : near) / 100, Double(n))
            guard abs(check - whole.double) < 0.0051 * Swift.max(1, unit.isMoney ? 1 : 0) || abs(percent - near) < 1e-9 else { return nil }
            percent = near
            form.places = nil
        }
        guard let answer = NumberWords.answer(RoundedNumber.exact(percent).map(Number.exact) ?? .real(percent), .percent, form, steps: &steps) else { return nil }
        return NumberWords.told(letter.isEmpty ? "the rate" : letter, letter.isEmpty ? answer : MathLine(.symbol(answer.text.replacingOccurrences(of: "%", with: ""))), steps)
    }

    private enum Wanted { case end, interest, lost, start, time, share }

    /// The question with its rate (¶), its length of time (‡) and its amounts (§) taken out.
    private struct Reading {
        var rest: Telling, isUp = true, rate = Rational(0), each = "year", isSimple = false, isCompound = false, times: Int? = nil, ordinal: Int? = nil
        var amounts: [Telling.Amount] = []
    }

    private static func read(_ text: String) -> Reading? {
        var reading = Reading(rest: Telling(text))
        reading.isSimple = has(#"\bsimple\b"#, text)
        reading.isCompound = has(#"\bcompound(?:ed)?\b"#, text)
        guard !(reading.isSimple && reading.isCompound) else { return nil }
        let each = #"(?: ?(?:per|each|every|a|an) (\#(period))|(?: |, )?(annually|p\.? ?a\.?(?![a-z])|yearly|monthly|weekly|daily))"#, kind = #"(?:(?:annual |yearly )?(?:simple |compound )?interest)"#, r = #"(\d+(?:\.\d+)?)%"#
        // "a ball rises to 70% of the height it fell from": what's kept, not what's lost.
        if let found = reading.rest.take(#"\b(?:reach(?:es)?|ris(?:es?|ing)|bounces?|goes|comes) (?:back )?(?:up )?(?:to )?(?:a height (?:of|that is) )?\#(r) of (?:its|the) (?:previous|last)?(?: ?(?:maximum )?height)?(?: (?:it (?:fell|dropped|was dropped) from|from which it (?:fell|dropped|was dropped)|before|of the (?:previous|last) bounce|it reached before))?"#, leaving: "¶"), has(#"\bbounce"#, text), let kept = Rational.parse(found[1]), let lost = Rational(100) - kept, lost.numerator > 0 {
            reading.isUp = false; reading.rate = lost; reading.each = "bounce"; reading.isCompound = true
            _ = reading.rest.take(#"\b(?:after|on|with|at) (?:each|every) bounce,?|\b(?:each|every) (?:time (?:it bounces)?|bounce)\b,?"#)
        } else {
            let up = #"(?:increas(?:es?|ed|ing)|r(?:ises?|ose|isen|ising)|gr(?:ows?|ew|own|owing)|go(?:es|ne|ing)? up|went up|appreciat(?:es?|ed|ing)|gain(?:s|ed)?|multipl(?:y|ies))"#
            let down = #"(?:decreas(?:es?|ed|ing)|reduc(?:es?|ed|ing)|f(?:alls?|ell|allen|alling)|drop(?:s|ped|ping)?|go(?:es|ne|ing)? down|went down|depreciat(?:es?|ed|ing)|lower(?:s|ed)?|shr(?:inks?|ank|inking)|los(?:es?|t|ing)|declin(?:es?|ed|ing)|depreciation|decay(?:s|ed|ing)?)"#
            let between = #"(?:(?: [a-z'-]+){0,6}? (?:by|at)| in value| of)?(?: an?)?(?: (?:annual |yearly |constant |steady )?rate of)?(?: about)?"#, after = #"(?: (?:interest|depreciation|growth))?(?: of (?:its|the|their) (?:original |previous |initial )?(?:value|price|mass|weight|population|height|value at the (?:start|beginning) of (?:the|that|each) year))?(?:,? (?:compound|simple)(?: interest)?)?"#
            if let found = reading.rest.take(#"(?:\b(?:each|every) (\#(period)),? [^.§]{0,60}?)?\b(?:(\#(up))|(\#(down)))\#(between) \#(r)\#(after)\#(each)?(?:,? (?:compound|simple)(?: interest)?)?"#, leaving: "¶"), !found[2].isEmpty || !found[3].isEmpty {
                guard let rate = Rational.parse(found[4]) else { return nil }
                reading.isUp = found[3].isEmpty; reading.rate = rate
                guard let named = unit(found[1], found[5], found[6]) ?? every(&reading.rest) else { return nil }
                reading.each = named
                if !reading.isSimple { reading.isCompound = true }
            } else if let found = reading.rest.take(#"\b(?:the )?(?:(?:it|which|that|the (?:account|bank|investment|savings account|building society)|and|who|they) )*(?:(?:earn|pay|get|receiv|gain|offer|giv|add|charg)(?:s|es|e|ing|ed|id)? )?(?:at |of |with |by |for |is |and |in an? [a-z ]*?(?:account|bank)[a-z ]*? )*(?:an? )?(?:(?:simple|compound|annual|yearly|fixed) )*(?:interest )?(?:(?:is )?(?:paid|added|earned|charged) )?(?:is |of |at )?(?:(?:the|an?) )?(?:(?:interest |annual |yearly |compound |simple )*rate (?:of (?:interest |compound interest |simple interest )?)?(?:is |of )?)?\#(r)\#(each)?(?: \#(kind))?\#(each)?(?:,? (?:compound(?:ed)?|simple)(?: annually)?(?: interest)?)?(?: (?:is )?(?:paid|added|earned))?"#, leaving: "¶") {
                guard let rate = Rational.parse(found[1]), has(#"\binterest\b|\binvest|\bsav(?:es|ings|ed)\b|\baccount\b"#, text) else { return nil }
                reading.rate = rate
                reading.each = unit("", found[2] + found[4], found[3] + found[5]) ?? every(&reading.rest) ?? "year"
            } else { return nil }
        }
        // How long: "for 3 years", "after 4 bounces", "3 years ago", "in the third year".
        let ordinals = ["first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "1st": 1, "2nd": 2, "3rd": 3, "4th": 4, "5th": 5, "6th": 6]
        let ordinal = ordinals.keys.sorted().joined(separator: "|"), name = reading.each == "bounce" ? "bounce" : period
        var spans: [Int] = []
        func scaled(_ count: String, _ unit: String) -> Int? {
            guard let n = NumberQuestion.count(count), n > 0 else { return nil }
            if unit == reading.each { return n }
            return ["month year": 12 * n, "quarter year": 4 * n, "day week": 7 * n][reading.each + " " + unit] ?? (reading.each == "year" && unit == "month" && n % 12 == 0 ? n / 12 : nil)
        }
        if let found = reading.rest.take(#"\b(?:during|in|for|over) (?:the )?(\#(ordinal)) \#(name)\b(?! and)"#, leaving: "in-one") { reading.ordinal = ordinals[found[1].lowercased()] }
        while let found = reading.rest.take(#"\b(?:after|at the end of|by the end of) (?:the |its |his |her )?(\#(ordinal)) (\#(name))\b"#, leaving: "after ‡") { guard let n = ordinals[found[1].lowercased()] else { return nil }; spans.append(n) }
        while let found = reading.rest.take(#"\b(\#(wordCount)) (\#(name))s? ago\b"#, leaving: "‡ ago") { guard let n = scaled(found[1], found[2].lowercased()) else { return nil }; spans.append(n) }
        while let found = reading.rest.take(#"\b(?:(?:for|over|in|during|within) (?:a (?:period|total) of |the (?:next |first |last |past )?|exactly |next )?)(\#(wordCount)|a|an) (\#(name))s?(?:'s?)?(?: time)?\b"#, leaving: "for ‡") { guard let n = scaled(["a", "an"].contains(found[1].lowercased()) ? "1" : found[1], found[2].lowercased()) else { return nil }; spans.append(n) }
        while let found = reading.rest.take(#"\b(?:(?:after|at the end of|by the end of) (?:the |these |this |those )?|)(\#(wordCount)|a|an) (?:full |complete |whole )?(\#(name))s?(?:'s?)?(?: time)?(?: later)?\b"#, leaving: "after ‡") { guard let n = scaled(["a", "an"].contains(found[1].lowercased()) ? "1" : found[1], found[2].lowercased()) else { return nil }; spans.append(n) }
        while reading.rest.take(#"\b(?:at the end of|after|over) (?:the|this|that) (?:time|period|investment)\b"#, leaving: "after ‡") != nil {}
        guard Set(spans).count <= 1 else { return nil }
        reading.times = spans.first
        // The year it is now, and another, are how long.
        let dates = NumberQuestion.every(#"\b(?:in|since|from|by|on(?: 1(?:st)?)? january|at the (?:start|end|beginning) of) ((?:19|20)\d\d)\b"#, in: reading.rest.text).compactMap { Int($0[1]) }
        if !dates.isEmpty {
            guard Set(dates).count == 2, reading.times == nil, reading.each == "year", let a = dates.min(), let b = dates.max() else { return nil }
            reading.times = b - a
            while let found = reading.rest.take(#"\b(?:in|since|from|by|on(?: 1(?:st)?)? january|at the (?:start|end|beginning) of) ((?:19|20)\d\d)\b"#, leaving: "‡") { reading.rest.text = reading.rest.text.replacingOccurrences(of: "‡", with: Int(found[1]) == a ? "originally" : "after-then") }
        }
        reading.amounts = reading.rest.takeAmounts()
        guard !reading.rest.has(#"[\d%]"#) else { return nil }
        return reading
    }

    /// "each year", said somewhere else in the sentence.
    private static func every(_ rest: inout Telling) -> String? {
        guard let found = rest.take(#",? ?\b(?:each|every|per) (\#(period))\b|\bannually\b|\byearly\b|\bper annum\b|\bmonthly\b"#) else { return nil }
        return unit("", found[1], found[1].isEmpty ? found[0].trimmingCharacters(in: .whitespaces) : "")
    }
    private static func unit(_ first: String, _ second: String, _ word: String) -> String? {
        let name = (first + second).lowercased()
        if !name.isEmpty { return name == "annum" ? "year" : name }
        guard !word.isEmpty else { return nil }
        return ["monthly": "month", "weekly": "week", "daily": "day"][word.lowercased()] ?? "year"
    }

    private static func steady(_ question: NumberQuestion) -> Problem? {
        guard question.text.filter({ $0 == "%" }).count == 1, var reading = read(question.text) else { return nil }
        // Interest that's neither called simple nor compound can only be told apart from one year of it.
        let isInterest = has(#"\binterest\b"#, question.text)
        if !reading.isSimple, !reading.isCompound { guard isInterest, reading.times == 1 || has(#"\binvest|\bsav"#, question.text) && reading.times == 1 else { return nil }; reading.isCompound = true }
        guard (1...2).contains(reading.amounts.count) else { return nil }

        // What's asked for.
        let asks: [(Wanted, String)] = [
            (.time, #"\b(?:after |for |work out |find |calculate |what is )?(?:how many (?:complete |whole |full |more )?\#(reading.each == "bounce" ? "bounces" : "(?:years|months|weeks|days)")|how long|(?:the )?(?:value of|number of (?:years|months)|least number of (?:whole |complete )?years)(?: [nt])?|(?:the )?value of [nt])\b[^.?]*[.?]?$"#),
            (.share, #"\#(ask) [^.?§]*\bin-one\b[^.?§]*[.?]?$"#),
            (.lost, #"\bhow much (?:value |money |of its value )?(?:does|did|will|would|has|have) [^.?§]*\b(?:los(?:e|t)|depreciate[ds]?|fall(?:en)?|go(?:ne)? down|drop(?:ped)?|decrease[ds]?)\b[^.?§]*[.?]?$|\#(ask) (?:the )?(?:total )?(?:loss|fall|drop|decrease|reduction|depreciation) in (?:its |the )?(?:value|price)[^.?§]*[.?]?$|\#(ask) (?:the )?(?:total )?(?:amount|value) (?:lost|it (?:has )?(?:lost|depreciates by|loses))\b[^.?§]*[.?]?$|\bhow (?:much|many) (?:[a-z]+ ){0,2}?(?:fewer|less|shorter|lower|lighter|smaller|cheaper)\b[^.?§]*[.?]?$|\bby how much [^.?§]*\b(?:fall(?:en)?|decrease[ds]?|gone down|depreciate[ds]?|reduced)\b[^.?§]*[.?]?$"#),
            (.start, #"\#(ask) [^.?§]*\b(?:originally|original|initial|initially|at the start|when (?:it was )?new|invested|put in|ago|first|to start with|did [a-zA-Z]+ invest|deposited|starting)\b(?! (?:for|over) ‡)[^.?§]*[.?]?$|\bhow much (?:did|does|must|should|money did) [^.?§]*\b(?:invest|put|deposit|borrow|save)\b[^.?§]*[.?]?$"#),
            (.interest, #"\#(ask)(?: much)? (?:the |his |her |their )?(?:total |amount of |money )*(?:the )?(?:simple |compound )?interest\b[^.?§]*[.?]?$|\bhow much (?:total )?(?:simple |compound )?interest\b[^.?§]*[.?]?$|\#(ask) (?:the )?(?:total )?(?:amount (?:of money )?|money )?(?:earned|gained) in interest\b[^.?§]*[.?]?$|\bhow much (?:more )?(?:money )?(?:has|does|will|did|would) [^.?§]*\b(?:earn(?:ed)?|gain(?:ed)?|made|make)\b[^.?§]*[.?]?$|\bhow (?:much|many) (?:[a-z]+ ){0,2}?(?:more|taller|higher|longer|heavier|bigger|larger|wider|thicker|deeper)\b(?! interest)[^.?§]*[.?]?$|\bhow much (?:[a-z]+ )?(?:has|have|did|does|will|would) [^.?§]*\b(?:gr[eo]w[ns]?|increase[ds]?|risen?|gone up|go up)\b(?! to\b)[^.?§]*[.?]?$|\bby how much [^.?§]*\b(?:increase[ds]?|grow[ns]?|gone up|go up|rise[ns]?)\b[^.?§]*[.?]?$"#),
            (.end, #"\#(ask) [^.?§]*[.?]?$|\#(ask) [^.?§]*§[^.?]*[.?]?$"#),
        ]
        var wanted: Wanted?, wording = ""
        for (kind, pattern) in asks {
            // "Work out the simple interest on £600 at 5%": asked and told at once.
            if kind == .interest, reading.amounts.count == 1, let head = reading.rest.take(#"\#(ask)(?: much)? (?:the )?(?:total |amount of )*(?:the )?(?:simple |compound )?interest (?:earned |paid |gained |received |due |charged )?(?:on|when|if|for|from)(?= [^.?]*§)"#) { wanted = kind; wording = head[0]; break }
            guard let found = reading.rest.take(pattern) else { continue }
            if found[0].contains("§"), kind != .time {
                // "Find the value of £500 after 3 years at 4%…": the amount is what it starts from.
                guard kind == .end, has(#"\b(?:value|total amount|amount|total|much) (?:of |is |will )?(?:an? (?:investment|deposit|loan) of |in the account (?:if|when) |if |when )?§"#, found[0]) else { return nil }
                reading.rest.text += " §"
            }
            (wanted, wording) = (kind, found[0])
            break
        }
        guard var wanted else { return nil }
        // (A question with two things asked, or a word that changes it.)
        guard reading.rest.isSpent(allowing: #"after|after-then|now|then|interest|simple|compound|originally|original|new|ago|first|gives?|in-one|total|increas\w*|decreas\w*|each|every|per|same|last|before|not"#), !reading.rest.has(#"\b(?:each|every|per) (?!bounce|year|time)|\bnot\b|\b(?:withdraw|takes? out|spends?|adds? another|instead|tax)\b"#) else { return nil }
        guard !has(#"\b(?:percentage|fraction|than|difference|compared?|each|average|half|double|twice|per (?!annum))\b"#, wording) else { return nil }

        let r = reading.rate, unit = reading.amounts[0].unit, times = reading.times ?? reading.ordinal
        guard let share = r / Rational(100), let m = reading.isUp ? Rational(1) + share : Rational(1) - share, m.numerator > 0 else { return nil }
        func said(_ value: Number) -> String { NumberWords.said(value, unit) }
        func said(_ value: Rational) -> String { NumberWords.said(value, unit) }
        let by = NumberWords.written(m), every = reading.each
        func finish(_ value: Number?, _ steps: [Step], _ name: String) -> Problem? {
            var steps = steps
            guard let value, value.double.isFinite, value.double > 0 else { return nil }
            var unit = unit
            // (People, cars and bees are whole: said how to round, or not answered.)
            if case .count = unit, question.form.isRounded { unit = .none }
            guard let answer = NumberWords.answer(value, unit, question.form, steps: &steps) else { return nil }
            return NumberWords.told(name, answer, steps)
        }
        let multiplier = Step("Find the multiplier for one \(every)", reading.isUp ? "Going up by \(NumberWords.written(r))% makes 100% into \(NumberWords.written((m * Rational(100))!))%." : "Losing \(NumberWords.written(r))% leaves \(NumberWords.written((m * Rational(100))!))%.", [line("\(NumberWords.written((m * Rational(100))!))%", by)])
            .hinted(nil, reading.isUp ? "Add the percentage to 100%, then divide by 100 to write it as a decimal." : "Take the percentage from 100%, then divide by 100 to write it as a decimal.")
        func power(_ n: Int) -> Number? { m.power(n).map(Number.exact) ?? .real(pow(m.double, Double(n))) }
        func shownPower(_ n: Int) -> String { n == 1 ? by : by + NumberWords.raised(n) }

        // Which amount is the one at the end: said to be worth it now, or after the time.
        func isEnd(_ text: String) -> Bool { has(#"\b(?:now|is worth|will be worth|has grown to|after|today|(?:final|finishing|closing) (?:value|amount|balance|total|price))\b[^.?§]{0,40}§|§[^.?§]{0,25}\b(?:now|today|after ‡)"#, text) && !has(#"\b(?:invest(?:s|ed)?|puts?|deposit(?:s|ed)?|saves|bought|cost|(?<!there )was) [^.?§]{0,15}§|§ (?:is|was) (?:invested|put|deposited)|ago[^.?§]{0,30}§|\boriginally[^.?§]{0,40}§"#, text) }

        // (For what it comes to later, only an amount said to be there after that time is the end: "is worth £16 000" is where it starts.)
        let isDone = has(#"\b(?:final|finishing|closing) (?:value|amount|balance|total|price)\b[^.?§]{0,40}§|\bafter ‡[^.?§]*§|§[^.?§]{0,25}\bafter ‡|\bafter-then\b[^.?§]*§"#, reading.rest.text) && !has(#"\b(?:invest|put|deposit|(?<!there )was|cost)[a-z]* [^.?§]{0,15}§"#, reading.rest.text)
        // The amount told is the one at the end, and nothing asked for is: however it's put, it's what it was at the start.
        if case .end = wanted, isDone || isEnd(reading.rest.text) && has(#"\b(?:was|were|did|bought|paid)\b"#, wording), !has(#"\b(?:after|now|today|will|later|at the end|for|in|by) ?(?:‡|\b)"#, wording.replacingOccurrences(of: #"\b(?:for|in|by) (?!‡)"#, with: " ", options: .regularExpression)) { wanted = .start }

        switch wanted {
        case .time:
            guard reading.times == nil else { return nil }
            guard reading.amounts.count == 2, reading.amounts[0].unit == reading.amounts[1].unit else { return nil }
            let first = reading.amounts[0].value, second = reading.amounts[1].value
            if reading.isSimple {
                // The interest wanted, or what it grows to.
                let gained: Rational? = has(#"\b(?:earn|make|get|gain|receive)[a-z]* (?:a total of )?§|§ (?:in |of )?(?:simple )?interest|\binterest (?:is|of|to be|earned is|reaches) §"#, wording + " " + reading.rest.text + " " + question.text.replacingOccurrences(of: reading.amounts[1].said, with: "§")) ? second : second - first
                guard let gained, gained.numerator > 0, let one = first * share, let n = gained / one, n.isInteger, n.numerator > 0 else { return nil }
                return NumberWords.told("how many \(every)s", "\(n.numerator) \(every)\(n.numerator == 1 ? "" : "s")", [Step("Find the interest for one \(every)", "It's \(NumberWords.written(r))% of what was put in: find 1%, then multiply.", [line("\(NumberWords.written(share)) × \(said(first))", said(one))]), Step("Divide", "Simple interest is the same every \(every).", [line("\(said(gained)) ÷ \(said(one))", "\(n.numerator)")]).hinted("Divide all the interest by that", "Simple interest is the same every \(every), so see how many of them it takes.")])
            }
            guard !has(#"\b(?:more than|less than|at least|over|under|below|exceed|double|half|halve)\b"#, question.text) else { return nil }
            let target = second.double, start = first.double
            guard start > 0, target > 0, (target > start) == reading.isUp else { return nil }
            let n = (log(target / start) / log(m.double)).rounded()
            guard n >= 1, n <= 200, let whole = power(Int(n)) else { return nil }
            let value = first.double * whole.double
            // (To the penny, or as exact as it's told.)
            guard abs(value - target) < (unit.isMoney ? 0.0051 : 0.51) else { return nil }
            let before = Int(n) - 1
            var lines = [MathLine(.symbol("\(said(first)) × \(shownPower(Int(n)))"), .symbol(said(second)))]
            if before >= 1, let less = power(before) { lines.insert(MathLine(.symbol("\(said(first)) × \(shownPower(before))"), .symbol(NumberWords.pounds(first.double * less.double).replacingOccurrences(of: "£", with: unit.isMoney ? "£" : ""))), at: 0) }
            return NumberWords.told("how many \(every)s", "\(Int(n)) \(every)\(n == 1 ? "" : "s")", [multiplier, Step("Try powers until it matches", "Keep multiplying by \(by), and count how many times it takes.", lines)])
        case .share:
            guard let n = reading.ordinal, reading.times == nil || reading.times! >= n, reading.amounts.count == 1, !isDone, has(#"\b(?:interest|grow|grew|increase|gain)\b"#, wording) || !reading.isUp else { return nil }
            if reading.isSimple { guard let one = reading.amounts[0].value * share else { return nil }; return finish(.exact(one), [Step("Simple interest is the same every \(every)", "", [line("\(NumberWords.written(share)) × \(said(reading.amounts[0].value))", said(one))]).hinted("Find \(NumberWords.written(r))% of what was put in", "Simple interest is the same every \(every).")], "the interest that \(every)") }
            guard has(#"\b(?:interest|lose|lost|depreciat|gr[eo]w|increase|gain|fall|drop)"#, wording), let before = power(n - 1) else { return nil }
            let there = Number.exact(reading.amounts[0].value) * before, one = there * .exact(share)
            var steps = n > 1 ? [multiplier, Step("Find what's there after \(n - 1) \(every)\(n == 2 ? "" : "s")", "Multiply by the multiplier once for each \(every).", [line("\(said(reading.amounts[0].value)) × \(shownPower(n - 1))", said(there))])] : []
            steps.append(Step("Find \(NumberWords.written(r))% of that", "Divide by 100 to find 1%, then multiply by the percentage.", [line("\(NumberWords.written(share)) × \(said(there))", said(one))]))
            return finish(one, steps, "in \(every) \(n)")
        case .start:
            guard let n = times, reading.amounts.count == 1 else { return nil }
            let value = reading.amounts[0].value, text = reading.rest.text
            // "He earns £48 simple interest over 4 years. How much did he invest?"
            if has(#"§ (?:in |of |simple |compound )*interest|\binterest (?:is|was|earned is|of) §"#, text) {
                guard reading.isSimple, let all = share * Rational(n), let start = value / all else { return nil }
                return finish(.exact(start), [Step("Find what percentage that is altogether", "Simple interest is the same every \(every).", [line("\(NumberWords.written(r))% × \(n)", "\(NumberWords.written((r * Rational(n))!))%")]), Step("Divide", "", [line("\(said(value)) ÷ \(NumberWords.written(all))", said(start))]).hinted("Divide the interest by that percentage", "Write the percentage as a decimal first.")], "at the start")
            }
            guard isEnd(text) || has(#"\bago\b"#, wording) && !has(#"\b(?:was|cost)\b[^.?§]*§"#, text) else { return nil }
            if reading.isSimple {
                guard let part = share * Rational(n), let all = Rational(1) + part, let start = value / all else { return nil }
                return finish(.exact(start), [Step("Find the percentage it has become", "\(NumberWords.written(r))% more, \(n) times.", [line("100% + \(n) × \(NumberWords.written(r))%", "\(NumberWords.written((all * Rational(100))!))%")]).hinted(nil, "Simple interest adds the same percentage every \(every). Start from 100% and add it once for each \(every)."), Step("Divide by it", "", [line("\(said(value)) ÷ \(NumberWords.written(all))", said(start))]).hinted(nil, "Write the percentage as a decimal, then divide the amount at the end by it.")], "at the start")
            }
            guard let whole = power(n), let start = Number.exact(value) / whole else { return nil }
            return finish(start, [multiplier, Step("Divide by it once for each \(every)", "\(said(value)) is what it is after \(n) \(every)\(n == 1 ? "" : "s"), so go back by dividing.", [line("\(said(value)) ÷ \(shownPower(n))", said(start))]).hinted(nil, "You know the amount at the end, so go backwards. Use the number of \(every)s as the power.")], "at the start")
        case .end, .interest, .lost:
            guard let n = reading.times, reading.amounts.count == 1, !isDone else { return nil }
            let first = reading.amounts[0].value
            // "3 years ago it was £15 000": its value now goes forwards; its value then goes back.
            if has(#"\bago\b"#, wording) { return nil }
            if reading.isSimple {
                guard let one = first * share, let all = one * Rational(n), let end = first + all, reading.isUp else { return nil }
                var steps = [Step("Find the interest for one \(every)", "It's \(NumberWords.written(r))% of what was put in: find 1%, then multiply.", [line("\(NumberWords.written(share)) × \(said(first))", said(one))]), Step("Multiply by the number of \(every)s", "Simple interest is the same every \(every).", [line("\(said(one)) × \(n)", said(all))])]
                if wanted == .interest { return finish(.exact(all), steps, "the interest") }
                guard wanted == .end else { return nil }
                steps.append(Step("Add it on", "The total is what was put in and the interest together.", [line("\(said(first)) + \(said(all))", said(end))]))
                return finish(.exact(end), steps, "the total")
            }
            guard let whole = power(n) else { return nil }
            let end = Number.exact(first) * whole
            var steps = [multiplier, Step(n == 1 ? "Multiply" : "Multiply by it once for each \(every)", "", [line("\(said(first)) × \(shownPower(n))", said(end))]).hinted(n == 1 ? "Multiply by it" : nil, n == 1 ? "That gives the new amount in one go." : "Use the number of \(every)s as the power.")]
            if wanted == .end { return finish(end, steps, "after \(n) \(every)\(n == 1 ? "" : "s")") }
            guard (wanted == .interest) == reading.isUp else { return nil }
            let gap = reading.isUp ? end - .exact(first) : .exact(first) - end
            steps.append(Step(reading.isUp ? (isInterest ? "Take away what was put in" : "Take away what it was at first") : "Take it from what it was", "The question asks for the change, not the new amount.", [line(reading.isUp ? "\(said(end)) − \(said(first))" : "\(said(first)) − \(said(end))", said(gap))]))
            return finish(gap, steps, reading.isUp ? (isInterest ? "the interest" : "how much more") : "how much less")
        }
    }

    /// "Interest is 4% for the first year and 2.5% for each extra year": a different rate for some of the years.
    private static func yearByYear(_ question: NumberQuestion) -> Problem? {
        let count = question.text.filter { $0 == "%" }.count
        guard (2...4).contains(count), !has(#"\bsimple\b"#, question.text) else { return nil }
        var rest = Telling(question.text)
        let r = #"(\d+(?:\.\d+)?)%(?: (?:compound )?interest| of its value(?: at the start of the year)?)?(?: (?:per annum|per year))?"#, ordinals = ["first": 1, "second": 2, "third": 3, "fourth": 4, "1st": 1, "2nd": 2, "3rd": 3, "4th": 4]
        let down = has(#"\bdepreciat|\blos(?:es?|t)\b|\bfalls?\b|\bdecreas|\bdrops?\b"#, question.text), up = has(#"\binterest\b|\binvest|\bincreas|\brises?\b|\bgrows?\b"#, question.text)
        guard down != up else { return nil }
        let then = #"(?:for|in|during|at the end of|over)"#
        var rates: [Int: Rational] = [:], others: Rational?, from = 0
        if let found = rest.take(#"\b\#(r) \#(then) (?:each of )?(?:the )?first (?:(two|three|2|3) years|year)"#), let one = Rational.parse(found[1]) {
            let many = found[2].isEmpty ? 1 : NumberQuestion.count(found[2]) ?? 1
            for n in 1...many { rates[n] = one }
            from = many
        } else if let found = rest.take(#"\b\#(then) (?:the )?first (?:(two|three|2|3) years|year)[^.%]{0,40}? \#(r)"#), let one = Rational.parse(found[2]) {
            let many = found[1].isEmpty ? 1 : NumberQuestion.count(found[1]) ?? 1
            for n in 1...many { rates[n] = one }
            from = many
        } else { return nil }
        let extra = #"(?:(?:each|every|all|the|any|of) )*(?:extra|other|further|following|subsequent|remaining|additional|next|more|later) (?:(two|three|four|\d+) )?years?(?: (?:after that|afterwards|after))?|(?:each|every) year after (?:that|this|the first(?: year)?)|each year (?:afterwards|thereafter|after)"#
        if let found = rest.take(#"\b\#(r) \#(then) (?:\#(extra))"#) ?? rest.take(#"\b\#(r) (?:each year )?(?:after that|afterwards|thereafter)"#), let other = Rational.parse(found[1]) {
            others = other
            // "the next 2 years"
            if found.count > 2, let many = NumberQuestion.count(found[2]) { for n in (from + 1)...(from + many) { rates[n] = other }; others = nil }
        } else if let found = rest.take(#"\b\#(then) (?:\#(extra))[^.%]{0,40}? \#(r)"#), let other = Rational.parse(found[2]) {
            guard found[1].isEmpty else { return nil }
            others = other
        }
        while let found = rest.take(#"\b\#(r) \#(then) (?:the )?(second|third|fourth|2nd|3rd|4th) year"#) { guard let n = ordinals[found[2].lowercased()], rates[n] == nil, let one = Rational.parse(found[1]) else { return nil }; rates[n] = one }
        guard !rest.text.contains("%") else { return nil }
        var length: Int?
        while let found = rest.take(#"\b(?:for|after|at the end of|over|by the end of) (?:a period of |the |these )?(\d+|two|three|four|five|six) years?\b|\b(\d+|two|three|four|five|six) years later\b"#, leaving: "after") {
            guard let n = NumberQuestion.count(found[1] + found[2]), length == nil || length == n else { return nil }
            length = n
        }
        if let found = rest.take(#"\bat the end of the (second|third|fourth) year\b"#) { guard length == nil else { return nil }; length = ordinals[found[1].lowercased()] }
        guard let amount = rest.takeAmount(), !rest.has(#"\d"#) else { return nil }
        let n = length ?? (others == nil ? rates.count : 0)
        guard (2...30).contains(n) else { return nil }
        var multipliers: [Rational] = []
        for year in 1...n {
            guard let rate = rates[year] ?? others, let share = rate / Rational(100), let m = up ? Rational(1) + share : Rational(1) - share else { return nil }
            multipliers.append(m)
        }
        guard rates.keys.allSatisfy({ $0 <= n }) else { return nil }
        // "It is worth £13 770 after 2 years. What did it cost new?": back from the end.
        let isEnd = rest.has(#"\b(?:now|is worth|has|had|worth|after)\b[^.?§]{0,40}§"#) && !rest.has(#"\b(?:invest(?:s|ed)?|puts?|deposit(?:s|ed)?|saves|bought|cost|was) [^.?§]{0,15}§"#)
        let asksStart = rest.take(#"\#(ask) [^.?§]*\b(?:new|original|originally|invest|invested|at the start|initial|before)\b[^.?§]*[.?]?$"#) != nil
        guard isEnd == asksStart else { return nil }
        let isInterest = !asksStart && rest.take(#"\#(ask) (?:the )?(?:total )?(?:amount of )?(?:compound )?interest\b[^.?§]*[.?]?$|\bhow much interest\b[^.?§]*[.?]?$"#) != nil
        guard asksStart || isInterest || rest.take(#"\#(ask) [^.?§]*[.?]?$"#).map({ !has(#"\b(?:percentage|lost?|lose|more|less|than|difference|ago|original|invested?)\b(?! after)"#, $0[0]) || has(#"\bvalue of (?:the|his|her) (?:investment)"#, $0[0]) }) == true else { return nil }
        guard rest.isSpent(allowing: "after|then|interest|compound|first|new|now|original|lose|loses|lost"), !rest.has(#"\bago\b"#) else { return nil }
        var value = Number.exact(amount.value), runs: [(Rational, Int)] = []
        for m in multipliers { guard let next = asksStart ? value / .exact(m) : value * .exact(m) else { return nil }; value = next; if let last = runs.last, last.0 == m { runs[runs.count - 1].1 += 1 } else { runs.append((m, 1)) } }
        let product = runs.map { NumberWords.written($0.0) + ($0.1 > 1 ? NumberWords.raised($0.1) : "") }.joined(separator: " × ")
        var steps = [Step("Find the multiplier for each year", up ? "Add each percentage to 100%, then divide by 100 to write it as a decimal." : "Take each percentage from 100%, then divide by 100 to write it as a decimal.", runs.map { line("\(NumberWords.written((($0.0 - Rational(1))! * Rational(up ? 100 : -100))!))% \(up ? "up" : "down")", NumberWords.written($0.0)) }),
                     Step(asksStart ? "Divide by the one for each year" : "Multiply by the one for each year in turn", asksStart ? "\(NumberWords.said(amount.value, amount.unit)) is what it is at the end, so go back by dividing." : "Each year's change works on what was there after the year before.", [line("\(NumberWords.said(amount.value, amount.unit)) \(asksStart ? "÷ (\(product))" : "× \(product)")", NumberWords.said(value, amount.unit))])]
        if isInterest { guard up else { return nil }; let gap = value - .exact(amount.value); steps.append(Step("Take away what was put in", "What's left is the interest.", [line("\(NumberWords.said(value, amount.unit)) − \(NumberWords.said(amount.value, amount.unit))", NumberWords.said(gap, amount.unit))])); value = gap }
        guard let answer = NumberWords.answer(value, amount.unit, question.form, steps: &steps) else { return nil }
        return NumberWords.told(isInterest ? "the interest" : "after \(n) years", answer, steps)
    }
}
