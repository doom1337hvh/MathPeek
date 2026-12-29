import Foundation

/// Arithmetic series with a letter in them, and series told as a story: so much saved in week 1, more each week after.
extension PureSeries {
    // MARK: A letter in what's given

    /// "The 4th term of an arithmetic sequence is 3k, and the sum of the first 6 terms is 7k + 9. Show that the first term is 9 − 8k"
    static func letteredProgression(_ q: PureQuestion) -> Problem? {
        var text = " " + q.sentences.map(numbered).joined(separator: " . ") + " ."
        guard text.range(of: #"\barithmetic (?:series|sequence|progression)\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        func take(_ pattern: String) -> [String]? {
            guard let m = PureQuestion.groups(pattern, in: text), let range = text.range(of: m[0]) else { return nil }
            text.replaceSubrange(range, with: " ")
            return m
        }
        let of = #"(?: (?:of|in) (?:the |this |an? )?(?:arithmetic )?(?:series|sequence|progression))?"#, find = #"(?:find|work out|calculate|determine|state|write down|what is)(?: (?:an expression for|the value of))?"#
        let maths = #"(-?(?:\(?[\d./]+\)?)?[a-zA-Z]?(?: ?[-+] ?(?:\(?[\d./]+\)?)?[a-zA-Z]?)?)(?= ?[.,]| and\b| in\b)"#, terms = #"(?: in terms of [a-z])?"#
        // What's asked: shown to be something, or found.
        enum Ask { case first, step, term(Int), sum(Int), letter(String) }
        func name(_ said: String, _ n: String) -> Ask? {
            let said = said.lowercased()
            if said.hasPrefix("1st") { return .first }
            if said.hasPrefix("common") { return .step }
            guard let n = Int(n), n >= 1, n <= 1000 else { return nil }
            return said.hasPrefix("sum") ? .sum(n) : .term(n)
        }
        let thing = #"(1st term|common difference|sum of (?:the )?first (\d+) terms|(\d+)(?:st|nd|rd|th) term)(?:,? [adS]\b,?)?"#
        var ask: Ask?, claim: Expr?
        if let m = take(#"(?:show|prove) that (?:the )?"# + thing + of + #" (?:is|=|equals)(?: given by)? "# + maths) { ask = name(m[1], m[2] + m[3]); claim = q.exactMaths(m[4]); guard claim != nil else { return nil } }
        else if let m = take(find + " (?:the )?" + thing + of + terms) { ask = name(m[1], m[2] + m[3]) }
        else if let m = take(find + #" ([a-zA-Z])(?= ?\.)"#) { ask = .letter(m[1]) }
        guard let ask else { return nil }
        // What's given: each is so many a's and so many d's.
        var facts: [(a: Rational, d: Rational, value: Expr, name: String)] = []
        while let m = take(#"(?:(?:has|with|have) )?(?:the |an? |its )?"# + thing + of + #"(?: is| ?=| equals| of)? "# + maths) {
            guard let value = q.exactMaths(m[4]), let kind = name(m[1], m[2] + m[3]) else { return nil }
            switch kind {
            case .first: facts.append((Rational(1), Rational(0), value, "a"))
            case .step: facts.append((Rational(0), Rational(1), value, "d"))
            case .term(let n): facts.append((Rational(1), Rational(n - 1), value, "a + \(n - 1)d"))
            case .sum(let n): guard let half = Rational.make(n * (n - 1), 2) else { return nil }; facts.append((Rational(n), half, value, "\(n)/2 (2a + \(n - 1)d)"))
            case .letter: return nil
            }
            if facts.count > 3 { return nil }
        }
        let letters = facts.reduce(into: Set<String>()) { $0.formUnion($1.value.symbols) }
        guard facts.count >= 2, letters.count == 1, let k = letters.first, !["a", "d", "n"].contains(k),
              text.replacingOccurrences(of: #"[.,]"#, with: " ", options: .regularExpression).range(of: #"^(?:\s|\b(?:an?|the|this|that|its?|has|have|is|are|with|and|of|in|for|where|given|arithmetic|series|sequence|progression|also|constant|"# + k + #")\b)*$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        // Two of them give a and d in terms of the letter.
        let (p, r) = (facts[0], facts[1])
        guard let left = p.a * r.d, let right = r.a * p.d, let across = left - right, !across.isZero else { return nil }
        func over(_ expr: Expr) -> Expr { Simplify.expand(Simplify.run(expr / .number(.exact(across)))) }
        func times(_ expr: Expr, _ n: Rational) -> Expr { .multiply([.number(.exact(n)), expr]) }
        let a = over(times(p.value, r.d) - times(r.value, p.d)), d = over(times(r.value, p.a) - times(p.value, r.a))
        var steps = [Step("Write what you're told with a and d", "The nth term is a + (n − 1)d, and the sum of n terms is n/2 (2a + (n − 1)d).", facts.map { MathLine(.symbol($0.name), $0.value) }),
                     Step("Solve for a and d", "", [MathLine(.symbol("a"), a), MathLine(.symbol("d"), d)])]
        var put: (Expr) -> Expr = { $0 }
        if facts.count == 3 {
            let last = facts[2]
            guard let (values, more) = ExactEquations.exact(Equation(left: Simplify.expand(times(a, last.a) + times(d, last.d)), right: last.value), k), values.count == 1 else { return nil }
            steps.append(Step("Use the last thing you're told", "", [MathLine(Simplify.expand(times(a, last.a) + times(d, last.d)), last.value)]))
            steps += more
            put = { Simplify.run($0.substituting(k, with: values[0])) }
            if case .letter(let wanted) = ask { return wanted == k ? Pure.told(k, [MathLine(.symbol(k), values[0])], steps) : nil }
        }
        let answer: (Expr, String?)
        switch ask {
        case .first: answer = (put(a), "a")
        case .step: answer = (put(d), "d")
        case .term(let n): answer = (put(Simplify.expand(a + times(d, Rational(n - 1)))), nil)
        case .sum(let n): guard let half = Rational.make(n * (n - 1), 2) else { return nil }; answer = (put(Simplify.expand(times(a, Rational(n)) + times(d, half))), nil)
        case .letter: return nil
        }
        if let claim { guard Simplify.expand(Simplify.run(claim - answer.0)).isZero else { return nil } }
        return Pure.told("the arithmetic series", [answer.1.map { MathLine(.symbol($0), answer.0) } ?? MathLine(answer.0)], steps)
    }

    // MARK: Told as a story

    /// "Sam saves £10 in week 1, £15 in week 2, £20 in week 3 and so on. How much does he save in total in 20 weeks?"
    static func story(_ q: PureQuestion) -> Problem? {
        var text = " " + q.sentences.joined(separator: " . ").lowercased() + " ."
        guard let unit = PureQuestion.groups(#"\b(week|month|year|day|row|hour|minute|lap|round)s?\b"#, in: text)?[1], text.range(of: #"\d"#, options: .regularExpression) != nil else { return nil }
        for (index, word) in ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth"].enumerated() where text.contains(word) {
            text = text.replacingOccurrences(of: #"\b"# + word + " (?=" + unit + #"\b)"#, with: "\(index + 1)th ", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: #"(?<=\d)(?:st|nd|rd)\b"#, with: "th", options: .regularExpression).replacingOccurrences(of: #"(?<=\d),(?=\d{3})| (?=000\b)"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\bthen (?=(?:increas|goes up|go up|ris|grow))"#, with: "", options: .regularExpression)
        // (Anything that changes the pattern, or asks for something other than one amount or a total.)
        guard text.range(of: #"\b(?:until|maximum|limit|except|stops?|then|constant|remains?|decreas\w+|reduc\w+|less|fewer|falls?|halv\w+|average|mean|difference|how many (?:weeks|months|years|days|hours|minutes)|which (?:week|month|year|day)|when|exceeds?|at least|more than £?\d|borrow\w*|owes?|interest|both|each of|bounces?)\b"#, options: .regularExpression) == nil else { return nil }
        func take(_ pattern: String) -> [String]? {
            guard let m = PureQuestion.groups(pattern, in: text), let range = text.range(of: m[0]) else { return nil }
            text.replaceSubrange(range, with: " ")
            return m
        }
        let units = "(?: ?(p|km|cm|m|kg|g|miles)(?![a-z]))?", amount = #"(£)?(\d+(?:\.\d+)?)"# + units + #"(?!\.?\d)(?! ?%)"#
        func place(_ n: Int) -> String { #"(?:(?:in|on|during|for|at the end of) )?(?:(?:the|his|her|their|its) )?(?:"# + "\(n)th " + unit + "|" + unit + " \(n)" + #")(?!\d)"# }
        // ("5 km each day in week 1": what's added up isn't what was done in the week.)
        for other in ["day", "week", "month", "year", "hour", "minute"] where other != unit && text.range(of: #"\b"# + other + #"s?\b"#, options: .regularExpression) != nil { return nil }
        let whole = text
        // The first amount, and how it goes on: the next two, or what's added or multiplied each time.
        func first(_ n: Int) -> (Rational, String, String)? {
            guard let m = take(amount + #"(?: [a-z]+){0,3}? "# + place(n)) ?? take(place(n) + #",?(?: [a-z']+){0,5}? "# + amount) , let value = q.rational(m[2]) else { return nil }
            return (value, m[1], m[3])
        }
        // "over a 20-year period, from year 1 to year 20 inclusive", "There are 25 rows": how long it all goes on.
        var lasts: Set<Int> = []
        while let m = take(#"(?:over|for|during) (?:the|an?|this|that) (\d+)[- ]"# + unit + " period") ?? take("from " + unit + " 1 (?:to|until) (?:and including )?" + unit + #" (\d+)(?: inclusive)?"#) ?? take(#"there are (\d+) "# + unit + "s(?: (?:of seats )?(?:in total|altogether))?(?= ?\\.)") { guard let n = Int(m[1]) else { return nil }; lasts.insert(n) }
        guard lasts.count <= 1, let one = first(1) else { return nil }
        var step: Rational?, ratio: Rational?
        if let m = take(#"(?:increas\w+|goes up|rises?|grows?)(?: [a-z]+){0,4}? by (£)?(\d+(?:\.\d+)?)"# + units + #"( ?%| per ?cent)?(?: (?!per\b|a\b|an\b|each\b|every\b)([a-z]+))? (?:each|every|per|a) (?:following |subsequent |successive )?"# + unit) ?? take(#"(£)?(\d+(?:\.\d+)?)"# + units + #"( ?%)?(?: (?!more\b)([a-z]+))? more(?: (?!than\b|each\b|every\b)([a-z]+))? (?:each|every|than (?:in |on )?the (?:previous|preceding)|than the (?:"# + unit + #"|one) (?:before|in front)(?: of it| it)?)(?: (?:following |successive )?"# + unit + ")?") {
            // ("By 20 points each day" is of what there was at first: 140 points.)
            let noun = m[5] + (m.count > 6 ? m[6] : "")
            guard let size = q.rational(m[2]), noun.isEmpty || whole.range(of: #"\d (?:more )?"# + noun + #"\b.*\d (?:more )?"# + noun + #"\b"#, options: .regularExpression) != nil, !["pence", "percent", "pounds"].contains(noun) else { return nil }
            if m[4].isEmpty { guard m[1] == one.1, m[3] == one.2 else { return nil }; step = size } else { ratio = (size / Rational(100)).flatMap { Rational(1) + $0 } }
        } else if let two = first(2), let three = first(3), two.1 == one.1, three.1 == one.1, two.2 == one.2, three.2 == one.2, let rise = two.0 - one.0, let again = three.0 - two.0 {
            if rise == again { step = rise } else if let r = two.0 / one.0, r * two.0 == three.0 { ratio = r }
        }
        guard (step == nil) != (ratio == nil), step.map({ $0 > Rational(0) }) ?? true, ratio.map({ $0 > Rational(1) }) ?? true else { return nil }
        // What's asked: the total so far, or one of them.
        let isTotal = q.ask.lowercased().range(of: #"\b(?:total|altogether|in all)\b"#, options: .regularExpression) != nil
        var n: Int?
        if isTotal { n = (take(#"(?:in|over|after|by the end of|for|during|at the end of) (?:the |these |his |her |their )?(?:first )?(\d+) "# + unit + "s?") ?? take(#"(?:by the end of|by|after|up to(?: and including)?|at the end of) (?:the )?(?:"# + unit + #" )?(\d+)(?:th "# + unit + ")?")).flatMap { Int($0[1]) } }
        else { n = (take(#"(?:in|on|during|for) (?:the )?(\d+)th "# + unit) ?? take(#"(?:in|on|during|for) "# + unit + #" (\d+)"#)).flatMap { Int($0[1]) } }
        if isTotal, n == nil { n = lasts.first }
        if let last = lasts.first, let n, n > last { return nil }
        // (25 000 people at the end of year 1, and how many at the end of year 5: not something added up.)
        if n == nil, !isTotal, whole.range(of: "at the end of (?:" + unit + " 1|(?:the )?1th " + unit + #")(?!\d)"#, options: .regularExpression) != nil { n = (take("(?:at|by) the end of " + unit + #" (\d+)"#) ?? take(#"(?:at|by) the end of the (\d+)th "# + unit)).flatMap { Int($0[1]) } }
        // Every number has been used, and it goes on the same way.
        guard let n, n >= 4, n <= 200, text.range(of: #"\d"#, options: .regularExpression) == nil, isTotal || !text.contains(" total") else { return nil }
        func shown(_ value: Rational, isMoney: Bool) -> String {
            let whole = value.isInteger
            if let text = q.rounded(value.double) { return text }
            return whole ? "\(value.numerator)" : (isMoney ? RoundedNumber.text(value.double, places: 2) : Format.decimal(value.double))
        }
        let isMoney = one.1 == "£", kind = step != nil ? "arithmetic" : "geometric"
        var size = 0.0, exact: Rational?
        let a = one.0
        if let d = step {
            exact = isTotal ? (d * Rational(n - 1)).flatMap { part in (a * Rational(2)).flatMap { $0 + part } }.flatMap { $0 * Rational(n) }.flatMap { $0 / Rational(2) } : (d * Rational(n - 1)).flatMap { a + $0 }
            size = exact?.double ?? .nan
        } else if let r = ratio {
            size = isTotal ? a.double * (pow(r.double, Double(n)) - 1) / (r.double - 1) : a.double * pow(r.double, Double(n - 1))
        }
        guard size.isFinite, exact != nil || ratio != nil else { return nil }
        let written = exact.map { shown($0, isMoney: isMoney) } ?? q.rounded(size) ?? (isMoney ? RoundedNumber.text(size, places: 2) : Format.decimal(size))
        let answer = MathLine(.symbol(one.1 + written + (one.2.isEmpty || one.2 == "p" ? "" : " ") + one.2))
        func plain(_ value: Rational) -> String { Format.decimal(value.double) }
        let rule = step != nil ? (isTotal ? "\(n)/2 × (2 × \(plain(a)) + \(n - 1) × \(plain(step!)))" : "\(plain(a)) + \(n - 1) × \(plain(step!))") : (isTotal ? "\(plain(a)) × (\(plain(ratio!))^\(n) − 1) ÷ (\(plain(ratio!)) − 1)" : "\(plain(a)) × \(plain(ratio!))^\(n - 1)")
        return Pure.told(isTotal ? "the total after \(n) \(unit)s" : "\(unit) \(n)", [answer], [
            Step("See the pattern", step != nil ? "It goes up by the same amount each \(unit): it's arithmetic, with a = \(plain(a)) and d = \(plain(step!))." : "It's multiplied by the same number each \(unit): it's geometric, with a = \(plain(a)) and r = \(plain(ratio!))."),
            Step(isTotal ? (step != nil ? "Use S = n/2 (2a + (n − 1)d)" : "Use S = a(rⁿ − 1)/(r − 1)") : (step != nil ? "Use a + (n − 1)d" : "Use arⁿ⁻¹"), "With n = \(n).", [MathLine(.symbol(rule), .symbol(written))])],
            note: "It's \(kind == "arithmetic" ? "an arithmetic" : "a geometric") series.")
    }

    // MARK: A ball that bounces

    /// "A ball is dropped from 10 m and each bounce reaches 3/5 of the previous height. Find the height after the 4th bounce."
    static func bounces(_ q: PureQuestion) -> Problem? {
        let text = q.sentences.map(numbered).joined(separator: " . ")
        guard text.contains("bounc") || text.contains("rebound") else { return nil }
        let share = #"(\d+(?:\.\d+)?%|\(?\d+/\d+\)?|0?\.\d+|half|(?:one|two|three|four) (?:thirds?|quarters?|fifths?))"#
        guard let m = PureQuestion.whole(#"(?:an? |the )?(?:\w+ )?ball is dropped (?:vertically )?(?:from|onto the ground from) (?:a height of )?(\d+(?:\.\d+)?) ?(m|cm|metres|centimetres)(?: (?:onto|above) (?:the |a )?(?:horizontal )?(?:ground|floor|surface))?(?:,? and| ?\.|,)? (?:(?:after|on|with|at) )?(?:each|every)(?: time it| bounce,? it| bounce)(?: bounces,? it)? (?:reaches|rises to|rebounds to|bounces (?:back )?(?:up )?to|goes up to) (?:a height (?:of|that is) |a height equal to )?"# + share + #"(?: of|×)? ?(?:the|its) (?:previous height|height (?:of|reached (?:after|on)|from) (?:the )?previous bounce|height (?:from which it|it) (?:fell|dropped|was dropped)(?: from)?|height before(?: it)?) ?\. (.+)"#, text),
              let height = q.rational(m[1]) else { return nil }
        let parts = ["one": 1, "two": 2, "three": 3, "four": 4], of = ["third": 3, "quarter": 4, "fifth": 5], said = m[3].lowercased()
        var r: Rational?
        if said == "half" { r = Rational.make(1, 2) }
        else if said.hasSuffix("%") { r = q.rational(String(said.dropLast())).flatMap { $0 / Rational(100) } }
        else if let words = Optional(said.split(separator: " ")), words.count == 2, let top = parts[String(words[0])], let under = of[words[1].hasSuffix("s") ? String(words[1].dropLast()) : String(words[1])] { r = Rational.make(top, under) }
        else { r = q.rational(said.trimmingCharacters(in: CharacterSet(charactersIn: "()"))) }
        guard let r, r > Rational(0), r < Rational(1) else { return nil }
        let unit = m[2].hasPrefix("c") ? "cm" : "m", find = #"(?:find|work out|calculate|determine|what is|how high is)(?: the)? "#
        func told(_ value: Rational, _ question: String, _ steps: [Step]) -> Problem {
            let written = q.rounded(value.double) ?? Format.decimal(value.double)
            return Pure.told(question, [MathLine(.symbol(written + " " + unit))], steps + [Step("So it's \(written) \(unit)", "", [])])
        }
        let (a, b) = (Format.decimal(height.double), Format.number(.exact(r)))
        if let ask = PureQuestion.whole(find + #"(?:maximum |greatest )?(?:height|the ball|it) ?(?:reached |of the ball |it reaches |the ball reaches |that the ball reaches )?(?:by the ball )?(?:after|on) (?:the |its )?(\d+|\w+)(?:st|nd|rd|th)? bounces?"#, m[4]) {
            let names = ["first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6]
            guard let n = Int(ask[1].prefix(while: \.isNumber)) ?? names[ask[1].lowercased()], n >= 1, n <= 60 else { return nil }
            var value = height
            for _ in 0..<n { guard let next = value * r else { return nil }; value = next }
            return told(value, "the height after bounce \(n)", [Step("Each bounce multiplies the height by \(b)", "It starts at \(a), so after n bounces it's \(a) × (\(b))ⁿ.", [MathLine(.symbol("\(a) × (\(b))^\(n)"), .symbol(Format.decimal(value.double)))])])
        }
        if PureQuestion.whole(find + #"total (?:vertical )?distance (?:travelled|moved|covered)(?: by the ball)?(?: (?:before|until|when) (?:it|the ball) (?:comes to rest|stops(?: bouncing| moving)?))?"#, m[4]) != nil {
            guard let once = height * r, let less = Rational(1) - r, let up = once / less, let both = up * Rational(2), let total = height + both else { return nil }
            return told(total, "the total distance", [Step("Add up all the bounces", "The heights are geometric, with first term \(Format.decimal(once.double)) and r = \(b): S = a/(1 − r).", [MathLine(.symbol("\(Format.decimal(once.double))/(1 − \(b))"), .symbol(Format.decimal(up.double)))]),
                                                      Step("Each one is up and down, and the first drop is only down", "", [MathLine(.symbol("\(a) + 2 × \(Format.decimal(up.double))"), .symbol(Format.decimal(total.double)))])])
        }
        return nil
    }
}
