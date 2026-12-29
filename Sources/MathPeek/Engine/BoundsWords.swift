import Foundation

/// Bounds: a measurement and how accurately it was made, what it could have been, and the
/// greatest or least something worked out from it can be. Every combination of the ends is
/// tried, so it needs no rule for which end goes where.
enum BoundsWords {
    typealias Unit = NumberWords.Unit

    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }

    /// Something measured, with the least and the most it could be.
    private struct Measured {
        var name: String, value: Rational, unit: Unit, low: Rational, high: Rational, said: String, accuracy: String, isCut: Bool
        /// A number of people or cars: whole, so the most is one less than the end.
        var isCount: Bool { if case .count = unit { true } else { false } }
    }

    private static let unitName = #"(?:\#(NumberQuestion.unitWord)(?:/(?:s|h|hour|second|cm\^?3|m\^?3))?|m\^2|cm\^2|m\^3|cm\^3|volts?|amps?|ohms?|newtons?|degrees|N|V|A|°C|°)"#
    private static let amount = #"([£€$])?([-−–]?\d+(?:\.\d+)?)(?: ?(\#(unitName))(?![a-z/]))?"#
    private static let to = #"(?:to (?:(?:the )?nearest (?:(\d+(?:\.\d+)?(?:/\d+)?) ?)?((?:whole )?(?:number|unit|integer)|tenth|hundredth|thousandth|ten|hundred|thousand|million|\#(NumberQuestion.unitWord)(?![a-z])|penny|pound|degree)?(?: of an? \#(NumberQuestion.unitWord))?|(\d|one|two|three|four) ?(decimal places?|d\.?p\.?|significant figures?|sig\.? ?figs?|s\.?f\.?|digits?)(?![a-z])))"#
    private static let how = #"(?:correct(?:ed)?|accurate|rounded(?: off)?|measured|given|recorded|written|weighed)"#

    /// The width of what rounds to a number: one in the last place kept.
    private static func step(_ value: Rational, _ own: Unit, size: String, name: String, count: String, kind: String) -> Rational? {
        if !count.isEmpty {
            guard let n = NumberQuestion.count(count) else { return nil }
            if kind.lowercased().hasPrefix("d"), !kind.lowercased().hasPrefix("dig") { return Rational(10).power(-n) }
            guard n >= 1, !value.isZero else { return nil }
            let first = Int(String(format: "%.11e", value.double).split(separator: "e").last ?? "0") ?? 0
            return Rational(10).power(first - n + 1)
        }
        let many = size.isEmpty ? Rational(1) : NumberWords.size(size), name = name.lowercased()
        guard let many, many.numerator > 0 else { return nil }
        if name.isEmpty || ["whole number", "whole unit", "number", "unit", "integer"].contains(name) { return many }
        if let ten = ["tenth": -1, "hundredth": -2, "thousandth": -3, "ten": 1, "hundred": 2, "thousand": 3, "million": 6][name] { return Rational(10).power(ten) }
        if name == "penny" { return own.isMoney ? Rational.make(1, 100) : nil }
        if name == "pound" { return own.isMoney ? Rational(1) : nil }
        if name == "degree" { return many }
        // "3.24 m to the nearest centimetre": in the measurement's own unit.
        guard case .measure(let mine) = own, let a = NumberQuestion.unit(mine), let b = NumberQuestion.unit(name), a.kind == b.kind else { return nil }
        return (b.size / a.size).flatMap { $0 * many }
    }

    /// The measurements in a question, taken out with § left for each.
    private static func measured(_ rest: inout Telling) -> [Measured]? {
        var all: [Measured] = []
        // "Jim rounds a number, m, to one decimal place. The result is 6.0", "x is truncated to 2 decimal places and the answer is 5.61".
        if let found = rest.take(#"(?:\b[A-Z][a-z]+ |\b(?:he|she) )?(?:rounds?|rounded|truncates?|truncated|(?:is |was |has been )(?:rounded|truncated)) (?:off )?(?:(?:the|a|an|her|his|this) )?(?:(number|value|length|mass|weight|height|answer|time|distance)s?)?,? ?(?-i:([a-zA-Z]))?,? ?(?:cm |kg |m )?(?:(?:is |was )?(?:rounded |truncated )?)?\#(to)(?:\.|,)? ?(?:and |so )?(?:(?:the|his|her|their|its) (?:result|answer|value|rounded value|truncated value|number)(?: (?:(?:he|she) (?:gets|got)|given|obtained))?|it|he gets|she gets|to give|giving|which gives|gives)?(?: (?:is|was|=|of))? \#(amount)"#, leaving: "§") {
            guard let one = made(Array(found[7...9]), Array(found[3...6]), name: found[2], isCut: has("truncat", found[0])) else { return nil }
            return [one]
        }
        // "A number rounded to the nearest 1000 is 25 000."
        if let found = rest.take(#"\b(?:a|the) (?:number|length|mass|weight|distance|time|height|population|attendance)(?: of [a-z ]+?)?,? (?:when )?(rounded|truncated|correct)(?: off)? \#(to),? is \#(amount)"#, leaving: "§") {
            guard let one = made(Array(found[6...8]), Array(found[2...5]), name: "", isCut: found[1].lowercased() == "truncated") else { return nil }
            return [one]
        }
        // "A number, x, is rounded to 2 significant figures. The answer is 160", with the letter before.
        if let found = rest.take(#"(?:\b(?:a|the) )?(?:number|value|length|mass|weight|height|time|distance)?,? ?(?-i:\b([a-zA-Z])\b)?,? ?(?:cm,? |kg,? |m,? )?(?:is|was|has been|when)?,? ?(rounded|truncated|correct)(?: off)? \#(to)(?:\.|,)? ?(?:and |so )?(?:the (?:result|answer|value|number)|it|to give|giving|this gives)?(?: (?:is|was|=|of))? \#(amount)"#, leaving: "§") {
            guard let one = made(Array(found[7...9]), Array(found[3...6]), name: found[1], isCut: found[2].lowercased() == "truncated") else { return nil }
            return [one]
        }
        // Each with its own accuracy, or several with one between them.
        let own = #"(?:(?-i:\b([a-zA-Z])\b)(?:,? ?=| is| has the value) ?)?\#(amount)(?: ((?!correct|rounded|to\b|measured|truncated|given|accurate|each\b|both\b|when\b|is\b|was\b|and\b|long\b|wide\b|tall\b|high\b|heavy\b|by\b)[a-z]+)(?: [a-z]+){0,5}?)?,? ?(?:(?:long|wide|tall|high|heavy|each|which is|and is|is|was|has been|when|,|\() ?)*(?:\#(how)|(truncated))? ?\#(to)\)?(?: each)?"#
        while let found = rest.take(#"(?<![\d.])"# + own, leaving: "§") {
            guard var one = made(Array(found[2...4]), Array(found[7...10]), name: found[1], isCut: !found[6].isEmpty) else { return nil }
            // (A noun between the number and its accuracy: what there are that many of.)
            if one.unit == .none, !found[5].isEmpty { one.unit = .count(found[5]) }
            all.append(one)
        }
        guard !all.isEmpty else { return nil }
        return all
    }

    /// One measurement: its sign, number and unit, and the four pieces its accuracy is read in.
    private static func made(_ amount: [String], _ to: [String], name: String, isCut: Bool) -> Measured? {
        let isNegative = amount[1].first.map { "-−–".contains($0) } ?? false
        guard let size = Rational.parse(isNegative ? String(amount[1].dropFirst()) : amount[1]), let value = isNegative ? Rational(0) - size : size, !(isNegative && isCut) else { return nil }
        let unit: Unit = !amount[0].isEmpty ? .coins(amount[0]) : amount[2].isEmpty ? .none : .measure(amount[2])
        // (Written the way that accuracy would leave it: 8.4 isn't to 2 decimal places, nor 63 to the nearest 10.)
        guard let step = step(value, unit, size: to[0], name: to[1], count: to[2], kind: to[3]), step.numerator > 0, (value / step)?.isInteger == true, let half = step / Rational(2),
              // (1000 to 1 significant figure: just below it, the figures go up in hundreds, so it's half of that. The same goes for 100, 10, 1.0 …)
              let under = !to[2].isEmpty && has("^(?:s|dig)", to[3]) && isPowerOfTen(value) ? half / Rational(10) : half,
              let low = isCut ? value : value - under, let high = isCut ? value + step : value + half else { return nil }
        let said: String
        if !to[2].isEmpty { let n = NumberQuestion.count(to[2]) ?? 0; said = "\(n) \(has("^d(?!ig)", to[3]) ? "decimal place" : has("^dig", to[3]) ? "digit" : "significant figure")\(n == 1 ? "" : "s")" }
        else { said = "the nearest \([to[0], to[1]].filter { !$0.isEmpty }.joined(separator: " "))" }
        return Measured(name: name, value: value, unit: unit, low: low, high: high, said: NumberWords.said(value, unit), accuracy: said, isCut: isCut)
    }

    private static func isPowerOfTen(_ value: Rational) -> Bool {
        guard value.numerator > 0 else { return false }
        let index = log10(value.double)
        return abs(index - index.rounded()) < 1e-12
    }

    static func problem(_ question: NumberQuestion) -> Problem? {
        guard has(#"\bbounds?\b|≤|\berror interval\b|\bpossible\b|\btruncat|\b(?:smallest|least|greatest|largest|lowest|highest|minimum|maximum) (?:value|number|length|mass|weight|amount|it|the)\b|\bsafely\b|\bsuitable degree of accuracy\b"#, question.text), has(#"\bto (?:the )?nearest\b|\bto (?:\d|one|two|three|four) ?(?:d|s|significant|decimal|digit)"#, question.text) else { return nil }
        let form = question.form
        if let problem = back(question.text) { return problem }
        // "both correct to 1 decimal place": the same for each of them.
        var rest = Telling(shared(question.text))
        guard let known = measured(&rest) else { return nil }
        if known.contains(where: { $0.value.numerator < 0 }) { return interval(known, rest, form) ?? belowZero(known, rest, form) }
        return interval(known, rest, form) ?? ends(known, rest, form, question.text) ?? several(known, rest, form)
    }

    /// "length 9.2 cm and width 5.6 cm, both correct to 1 decimal place" as "length 9.2 cm correct to 1 decimal place and width 5.6 cm correct to 1 decimal place".
    private static func shared(_ text: String) -> String {
        guard let found = groups(#"(\d[^.]*(?:\.\d[^.]*)*?),? (?:(?:which|and) are |where |with )?(?:(?:the )?(?:measurements|values|lengths|numbers) are )?(?:both|each|all)(?: (?:are|is|measured|given|being|have been|of these|values|measurements|lengths|of which are|numbers))*,? ?(\#(how) )?\#(to)"#, in: text) else { return text }
        let phrase = groups(#"(\#(how) )?\#(to)$"#, in: found[0])?[0] ?? ""
        guard !phrase.isEmpty, let head = groups(#"^(.*?),? (?:(?:which|and) are |where |with )?(?:(?:the )?(?:measurements|values|lengths|numbers) are )?(?:both|each|all)\b"#, in: found[0])?[1], !has(#"\bnearest\b|\bdecimal|\bsignificant"#, head) else { return text }
        let marked = head.replacingOccurrences(of: "(?<![\\d.])(\\d+(?:\\.\\d+)?(?: ?\(unitName)(?![a-z/]))?)", with: "$1 \(phrase)", options: .regularExpression)
        return text.replacingOccurrences(of: found[0], with: marked)
    }

    /// "The upper bound of a length, rounded to the nearest 10 cm, is 85 cm. What is the length to the nearest 10 cm?": from the bound back.
    private static func back(_ text: String) -> Problem? {
        guard let found = groups(#"^(?:the )?(upper|lower) bound (?:of|for) (?:the |an? )?(?:length|mass|weight|height|number|value|width|distance|time)(?: of [a-z ]+?)?,? (?:when )?(?:\#(how) )?\#(to),? (?:is|=) \#(amount)[.,]? (?:\#(PercentWords.ask)) (?:the |this )?(?:rounded )?(?:length|mass|weight|height|number|value|width|distance|time)(?:,? (?:when )?(?:\#(how) )?\#(to))?[.?]?$"#, in: text) else { return nil }
        let isUpper = found[1].lowercased() == "upper"
        guard let end = Rational.parse(found[7]), found[6].isEmpty || !found[6].isEmpty else { return nil }
        let unit: Unit = !found[6].isEmpty ? .coins(found[6]) : found[8].isEmpty ? .none : .measure(found[8])
        guard found[4].isEmpty, let step = step(end, unit, size: found[2], name: found[3], count: found[4], kind: found[5]), let half = step / Rational(2), let value = isUpper ? end - half : end + half, (value / step)?.isInteger == true else { return nil }
        // (Asked to the same accuracy, or to none named.)
        if found.count > 12, !(found[9] + found[10] + found[11]).isEmpty { guard Array(found[9...12]) == Array(found[2...5]) else { return nil } }
        return NumberWords.told("the rounded value", NumberWords.said(value, unit), [Step("Halve the accuracy", "A bound is half of the accuracy \(isUpper ? "above" : "below") the rounded value.", [line("\(NumberWords.said(step, unit)) ÷ 2", NumberWords.said(half, unit))]), Step(isUpper ? "Take it off the bound" : "Add it to the bound", "That goes back to the middle, where the rounded value is.", [line("\(NumberWords.said(end, unit)) \(isUpper ? "−" : "+") \(NumberWords.said(half, unit))", NumberWords.said(value, unit))])])
    }

    // MARK: One measurement

    private static func shown(_ value: Rational, _ unit: Unit) -> String { NumberWords.said(value, unit) }

    /// "The temperature is −4 °C to the nearest degree. Write down the lower bound": the bound itself, and nothing worked out from it.
    private static func belowZero(_ known: [Measured], _ given: Telling, _ form: NumberQuestion.Form) -> Problem? {
        guard known.count == 1, !form.isRounded, form.unit == nil else { return nil }
        let one = known[0]
        var rest = given
        guard let asked = rest.take(#"\#(PercentWords.ask) (?:the )?(?:(upper|lower) bound|(greatest|highest|maximum|largest|warmest|least|lowest|minimum|smallest|coldest) (?:possible )?(?:value|temperature|number))\b[^.?§]*[.?]?$"#), !has(#"\band\b|\bdifference\b|\bsum\b"#, asked[0]), rest.isSpent(), !rest.has(#"\d"#) else { return nil }
        let isHigh = has("^(?:upper|greatest|highest|maximum|largest|warmest)$", asked[1] + asked[2])
        return NumberWords.told("the \(isHigh ? "upper" : "lower") bound", shown(isHigh ? one.high : one.low, one.unit), [why(one)])
    }

    private static func why(_ one: Measured) -> Step {
        if one.isCut { return Step("See what gives \(one.said) when it's cut off", "Truncating drops the digits after that place, so the number is \(one.said) or more, and less than the next one up.", [MathLine(.symbol("from \(shown(one.low, one.unit)) up to \(shown(one.high, one.unit))"))])
            .hinted(nil, "Truncating drops the digits after that place, so the real number is this or more. How far can it go before that last digit changes?") }
        let half = one.high - one.value
        if let under = one.value - one.low, let half, under != half { return Step("Halve the accuracy", "\(one.said) is to \(one.accuracy). Above it the last figure goes up in steps of \(shown(half * Rational(2) ?? half, one.unit)); just below it, a figure shorter, in steps of \(shown(under * Rational(2) ?? under, one.unit)). It's half a step either way.", [line("\(shown(one.value, one.unit)) − \(shown(under, one.unit))", shown(one.low, one.unit)), line("\(shown(one.value, one.unit)) + \(shown(half, one.unit))", shown(one.high, one.unit))])
            .hinted("Go half a step each way", "\(one.said) is to \(one.accuracy). Just below it the numbers have one figure fewer, so the steps there are 10 times smaller.") }
        return Step("Halve the accuracy", "\(one.said) is to \(one.accuracy), so it can be up to half of that either way: \(half.map { shown($0, one.unit) } ?? "").", [line("\(shown(one.value, one.unit)) − \(half.map { shown($0, one.unit) } ?? "")", shown(one.low, one.unit)), line("\(shown(one.value, one.unit)) + \(half.map { shown($0, one.unit) } ?? "")", shown(one.high, one.unit))])
            .hinted("Go half a step each way", one.accuracy.hasPrefix("the nearest") ? "\(one.said) is to \(one.accuracy), so halve that. Take it off for the lower end, and add it on for the upper end."
                : "\(one.said) is to \(one.accuracy). Halve the place value of its last figure, then take that off and add it on.")
    }

    /// "Write down the error interval for m": low ≤ m < high.
    private static func interval(_ known: [Measured], _ given: Telling, _ form: NumberQuestion.Form) -> Problem? {
        guard known.count == 1, has(#"\berror interval\b|\binequality\b|\brange of (?:possible )?values\b|(?:≤|<) ?(?-i:[a-zA-Z]) ?(?:<|≤)"#, given.text), !form.isRounded, form.unit == nil else { return nil }
        let one = known[0]
        var rest = given
        guard let asked = rest.take(#"\b(?:complete|copy and complete|write down|fill in) (?:the |this )?(?:statement|inequality|error interval|missing (?:numbers|values))?(?: for (?-i:[a-zA-Z]))?[:.,]? ?(?:[.…_ ]*(?:≤|<) ?(?-i:[a-zA-Z]) ?(?:<|≤)[.…_ ]*)$"#) ?? rest.take(#"(?:(?:work out|find|write down|write|state|give|what is|complete|using inequalities,? write down|use inequalities to write down) )(?:the |an )?(?:error interval|inequality to show the error interval|inequality|range of (?:possible )?values)[^.?§]*[.?]?$"#), rest.isSpent(), !rest.has(#"\d"#) else { return nil }
        // The letter it's called, there or in the question.
        // ("for the length in m" names a unit; "for the length, l" names it.)
        let letter = groups(#"(?<!\bin )(?-i:\b([a-zA-Z])\b)[.?]*$"#, in: asked[0])?[1] ?? groups(#"(?-i:\b([a-zA-Z])\b)(?=[ ,.]|$)"#, in: asked[0].replacingOccurrences(of: #"\b(?:a|A|I|an)\b|\bin (?:cm|mm|kg|km|g|m|s|l)[.?]*$"#, with: "", options: .regularExpression))?[1] ?? one.name
        let name = letter.isEmpty ? "x" : letter
        return NumberWords.told("the error interval for \(name)", "\(NumberWords.written(one.low)) ≤ \(name) < \(NumberWords.written(one.high))", [why(one), Step("Write it as an inequality", "\(NumberWords.written(one.low)) itself \(one.isCut ? "is cut to" : "rounds up to") \(NumberWords.written(one.value)), so it's included; \(NumberWords.written(one.high)) \(one.isCut ? "isn't" : "would round up to the next one"), so it isn't.", []).hinted(nil, one.isCut ? "Would the lower end be cut to \(NumberWords.written(one.value))? Would the upper end? Use ≤ for an end that counts, and < for one that doesn't." : "Would the lower end round to \(NumberWords.written(one.value))? Would the upper end? Use ≤ for an end that counts, and < for one that doesn't.")])
    }

    private static let most = #"(?:upper bound|greatest|largest|maximum|highest|biggest|longest|heaviest|most|tallest|fastest)"#, fewest = #"(?:lower bound|smallest|least|minimum|lowest|shortest|lightest|fewest|slowest)"#

    /// Which end is asked for: the upper, the lower, or both.
    private static func wanted(_ asked: String) -> (low: Bool, high: Bool)? {
        let isBoth = has(#"\b(?:upper and lower|lower and upper|greatest and least|least and greatest|smallest and largest|largest and smallest|maximum and minimum|minimum and maximum) \b|\bbounds\b"#, asked)
        let high = has("\\b\(most)\\b", asked) || isBoth, low = has("\\b\(fewest)\\b", asked) || isBoth
        return low || high ? (low, high) : nil
    }

    private static func answers(_ low: Number?, _ high: Number?, _ unit: Unit, _ form: NumberQuestion.Form, _ steps: [Step], _ name: String) -> Problem? {
        var steps = steps, lines: [MathLine] = []
        // (Both: the lower first, each said.)
        for (value, end) in [(low, "lower bound"), (high, "upper bound")] {
            guard let value else { continue }
            guard value.double > 0 || low == nil, let one = NumberWords.answer(value, unit, form, steps: &steps) else { return nil }
            lines.append(low != nil && high != nil ? MathLine(parts: [.symbol(end)] + one.parts, relation: "=", suffix: one.suffix) : one)
        }
        guard !lines.isEmpty else { return nil }
        var problem = Problem(kind: .worded(question: name, answers: lines), text: "", usesDecimals: false)
        problem.lead = steps
        return problem
    }

    /// The bound of the measurement itself, or of something made from it alone: so many of them, a square's area, a cube's volume.
    private static func ends(_ known: [Measured], _ given: Telling, _ form: NumberQuestion.Form, _ whole: String) -> Problem? {
        guard known.count == 1 else { return nil }
        var one = known[0]
        if one.unit == .none, one.name.isEmpty, has(#"\b(?:attendance|crowd|audience|population|number of (?:people|fans|students|visitors|spectators|supporters))\b"#, given.text) { one.unit = .count("") }
        var rest = given
        // "if it is a whole number": then it's counted in ones.
        if one.unit == .none, rest.take(#",? ?\b(?:if|given that|where) (?:it|the number|(?-i:[a-z])) is (?:a whole number|an integer)\b|\b(?:the|this) number is (?:a whole number|an integer)[.,]?"#) != nil { one.unit = .count("") }
        let first = why(one)
        guard let asked = rest.take(#"\#(PercentWords.ask) (?!.*\b\#(PercentWords.ask) )[^.?§]*[.?]?$"#)?[0], let ends = wanted(asked) else { return nil }
        var unit = one.unit
        if one.unit == .none, has(#"\bnumber of (?!\#(NumberQuestion.unitWord)\b)[a-z]+|\bhow many\b"#, given.text), !has(#"\ba number\b"#, given.text) { unit = .count("") }
        if case .count = unit { unit = .count("") }
        func scaled(_ times: Rational, _ power: Int = 1) -> (Number?, Number?) {
            func value(_ end: Rational) -> Number? { end.power(power).flatMap { $0 * times }.map(Number.exact) }
            return (ends.low ? value(one.low) : nil, ends.high ? value(one.high) : nil)
        }
        func worked(_ times: Rational, _ power: Int, _ title: String, _ unit: Unit, _ note: String = "") -> Problem? {
            let (low, high) = scaled(times, power)
            let lines = [(low, one.low), (high, one.high)].compactMap { value, end in value.map { line((times == Rational(1) ? "" : "\(NumberWords.written(times)) × ") + shown(end, one.unit) + (power > 1 ? NumberWords.raised(power) : ""), NumberWords.said($0, unit)) } }
            return answers(low, high, unit, form, [first, Step(title, note, lines)], "the bound")
        }
        func squared(_ power: Int) -> Unit { if case .measure(let name) = one.unit { return .measure(name + NumberWords.raised(power)) } else { return .none } }
        let isLeft = !rest.isSpent(allowing: #"each|every|square|cube|side|given|same"#)
        // A shape from its one length.
        if has(#"\bsquare\b|\bcube\b|\bequilateral\b|\bregular\b"#, given.text), case .measure = one.unit, !isLeft {
            let isCube = has(#"\bcube\b"#, given.text), text = given.text
            let sides: Rational? = has(#"\bsquare\b|\bcube\b"#, text) ? Rational(4) : has(#"\bequilateral\b"#, text) ? Rational(3) : ["pentagon": 5, "hexagon": 6, "octagon": 8, "decagon": 10].first(where: { has("\\bregular \($0.key)\\b", text) }).map { Rational($0.value) }
            guard let sides else { return nil }
            let isSide = has(#"\b(?:sides?|edges?|lengths?)\b[^.§]*§|§[^.§]*\b(?:sides?|edges?)\b"#, given.text), isRound = has(#"\bperimeter\b[^.§]*§"#, given.text)
            if isRound, !isCube {
                guard has(#"\b(?:sides?|length)\b"#, asked), !has(#"\barea\b"#, asked), let share = Rational(1) / sides else { return nil }
                let (low, high) = scaled(share)
                return answers(low, high, one.unit, form, [first, Step("Divide by the number of sides", "All the sides are equal.", [(low, one.low), (high, one.high)].compactMap { value, end in value.map { line("\(shown(end, one.unit)) ÷ \(sides.numerator)", NumberWords.said($0, one.unit)) } })], "the bound")
            }
            guard isSide else { return nil }
            if isCube {
                if has(#"\bvolume\b"#, asked) { return worked(Rational(1), 3, "Cube the side", squared(3), "The volume of a cube is side × side × side.") }
                if has(#"\bsurface area\b"#, asked) { return worked(Rational(6), 2, "Find the area of the 6 faces", squared(2), "Each face is a square: side × side.") }
                return nil
            }
            if has(#"\barea\b"#, asked) { return sides == Rational(4) ? worked(Rational(1), 2, "Square the side", squared(2), "The area of a square is side × side.") : nil }
            if has(#"\bperimeter\b"#, asked) { return worked(sides, 1, "Add up the sides", one.unit, "They're all the same length, so multiply by how many there are.") }
            guard !has(#"\b(?:diagonal|volume)\b"#, asked) else { return nil }
        }
        // So many of the same.
        if let many = groups(#"\b(?:of|by|for|in|with|weight of|mass of|length of|is) (?:the |these |all )?(\d+|ten|twelve|six|five|four|three|two) (?:of (?:these|the|them) ?)?(?:identical |such |of these |full )?([a-z]+)\b"#, in: asked), let n = NumberQuestion.count(many[1]), !NumberWords.has(#"\d"#, asked.replacingOccurrences(of: many[0], with: "")), one.unit != .none {
            // (Things counted: the most in each is one short of the end.)
            if case .count = one.unit {
                guard !isLeft, !rest.has(#"\d"#), n > 1, has(#"\b(?:in|of)\b"#, many[0]), !has(#"\bbounds?\b"#, asked), one.low.isInteger, one.high.isInteger, let most = one.high - Rational(1), let low = one.low * Rational(n), let high = most * Rational(n) else { return nil }
                return answers(ends.low ? .exact(low) : nil, ends.high ? .exact(high) : nil, unit, form, [first, Step("Multiply by how many there are", ends.high ? "They're counted in whole numbers, so the most in each is \(NumberWords.written(most))." : "", [line("\(n) × \(NumberWords.written(ends.high ? most : one.low))", NumberWords.written(ends.high ? high : low))]).hinted(nil, ends.high ? "They're counted in whole numbers, so the most in each is one less than the upper end." : "Use the lower end for each one.")], "the bound")
            }
            guard case .measure = one.unit else { return nil }
            guard !isLeft, !rest.has(#"\d"#), n > 1, has("\\b\(NSRegularExpression.escapedPattern(for: String(many[2].dropLast())))", given.text.replacingOccurrences(of: asked, with: "")) || has("them|these|identical", many[0]) else { return nil }
            return worked(Rational(n), 1, "Multiply by how many there are", one.unit, "Each one could be right at its \(ends.high && ends.low ? "end" : ends.high ? "upper end" : "lower end").")
        }
        // "Each ticket costs £5": an exact amount for each of them.
        if case .count = one.unit, let price = rest.take(#"\b(?:each|every|a|one|the cost of (?:a|each)) [a-z]+ (?:costs?|pays?|is|was|cost|paid) (£\d+(?:\.\d+)?)(?: each)?"#), let cost = NumberWords.size(price[1]) {
            guard rest.isSpent(), !rest.has(#"\d"#), has(#"\b(?:money|amount|income|takings|total|cost|much|revenue)\b"#, asked), let low = one.low * cost, let end = (one.high - Rational(1)).flatMap({ $0 * cost }) else { return nil }
            return answers(ends.low ? .exact(low) : nil, ends.high ? .exact(end) : nil, .money, form, [first, Step("Multiply by the price", ends.high ? "People come in whole numbers, so the most is \(NumberWords.written((one.high - Rational(1))!))." : "", [line("\(NumberWords.written(ends.high ? (one.high - Rational(1))! : one.low)) × \(price[1])", NumberWords.said(ends.high ? end : low, .money))]).hinted(nil, ends.high ? "People come in whole numbers, so the most is one less than the upper end." : "Use the lower end for the number of people.")], "the bound")
        }
        guard !isLeft, !has(#"\d"#, asked + rest.text), !has(#"\b(?:area|volume|perimeter|total|circumference|speed|difference|each|cost)\b"#, asked) || has(#"\b(?:area|volume|perimeter|total|circumference|speed|cost)\b[^.§]*§"#, given.text) else { return nil }
        // (A sum in the letter is worked out below.)
        guard !has(#"[√+×÷*^()\-−]"#, asked) else { return nil }
        // "The upper bound of the space remaining if six cupboards fit": the bound of something else. Every name in the asking has to be one that's been told, or an ordinary one for a measurement.
        let plain = #"\b(?:what|is|was|are|were|the|a|an|of|for|in|at|on|to|that|this|it|its|his|her|their|there|could|can|might|may|be|been|have|has|had|write|down|work|out|find|calculate|state|give|upper|lower|bounds?|greatest|largest|maximum|highest|biggest|longest|heaviest|most|tallest|fastest|smallest|least|minimum|lowest|shortest|lightest|fewest|slowest|possible|possibly|actual|true|real|exact|value|length|width|height|depth|mass|weight|number|size|amount|time|distance|age|temperature|capacity|volume|population|attendance|speed|people|and|or|who|which|attended|centimetres?|metres?|grams?|kilograms?|kilometres?|cm|mm|km|kg|m|g|ml|l|litres?|seconds?|minutes?|hours?)\b"#
        let before = PercentWords.words(whole.replacingOccurrences(of: asked.trimmingCharacters(in: .whitespaces), with: " ")), names = PercentWords.words(asked.replacingOccurrences(of: plain, with: " ", options: [.regularExpression, .caseInsensitive]))
        guard names.subtracting(before).subtracting([one.name.lowercased()]).isEmpty, Telling(asked).isSpent(allowing: "what|work out|find|calculate|most|least|and") else { return nil }
        // The measurement itself. A whole number of things stops one short of the end.
        if case .count = unit, !has(#"\bbounds?\b"#, asked) {
            guard one.low.isInteger || one.low.denominator == 2, let top = one.high.isInteger ? one.high - Rational(1) : Rational(one.high.numerator / one.high.denominator) else { return nil }
            let bottom = one.low.isInteger ? one.low : Rational(one.low.numerator / one.low.denominator + 1)
            return answers(ends.low ? .exact(bottom) : nil, ends.high ? .exact(top) : nil, unit, form, [first] + (ends.high ? [Step("Keep to whole numbers", "\(NumberWords.written(one.high)) would round up to the next one, so the most it can be is \(NumberWords.written(top)).", []).hinted(nil, "The upper end itself would round up to the next one. What's the biggest whole number below it?")] : []), "the bound")
        }
        if case .count = unit { unit = .none }
        return answers(ends.low ? .exact(one.low) : nil, ends.high ? .exact(one.high) : nil, unit, form, [first], "the bound")
    }

    // MARK: Several measurements

    /// Bounds of something worked out from two or three measurements, by its formula in letters or the words for it.
    private static func several(_ known: [Measured], _ given: Telling, _ form: NumberQuestion.Form) -> Problem? {
        guard (2...3).contains(known.count) || known.count == 1 && !known[0].name.isEmpty || known.count == 1 && has(#"\b(?:carry|lift|hold|load|safely)\b"#, given.text), !known.contains(where: \.isCount) else { return nil }
        var rest = given
        // A formula told: "V = IR", "T = √(L/g)".
        var formula: (name: String, expr: Expr)?
        let plainText = rest.text
        if let regex = Patterns.expression(pattern: #"(?<![A-Za-z§])([A-Za-z]) ?= ?((?!§)[A-Za-z0-9√(][^=§,;]*?)(?=\. |\.$|,| [A-Z][a-z]|$| where\b| and\b)"#) {
            for match in regex.matches(in: plainText, range: NSRange(plainText.startIndex..., in: plainText)) {
                guard let whole = Range(match.range, in: plainText), let name = Range(match.range(at: 1), in: plainText), let body = Range(match.range(at: 2), in: plainText), let expr = Parser.expression(String(plainText[body])), !expr.symbols.isEmpty, expr.symbols.allSatisfy({ $0.count == 1 }) else { continue }
                guard formula == nil else { return nil }
                formula = (String(plainText[name]), expr)
                rest.text = rest.text.replacingOccurrences(of: String(plainText[whole]), with: " ")
            }
        }
        guard let asked = rest.take(#"\#(PercentWords.ask) (?!.*\b\#(PercentWords.ask) )[^.?§]*[.?]?$|\bby considering bounds,? [^.?§]*[.?]?$"#)?[0] else { return nil }
        let isSuitable = has(#"\bsuitable degree of accuracy\b|\bby considering bounds\b"#, asked)
        let ends = wanted(asked)
        guard isSuitable || (ends != nil && !(ends!.low && ends!.high)) else { return nil }
        // (As many as can safely be carried is the least that it could manage.)
        let isLoad = known.count == 1 && known[0].name.isEmpty, isHigh = isLoad ? false : ends?.high ?? true
        guard !isLoad || has(#"\b(?:safe(?:ly)?|definitely|guaranteed?|certain|sure)\b"#, given.text) else { return nil }
        let names = known.map(\.name)

        var expr: Expr?, target = "", unit = Unit.none, note = "", tokens: [(String, Measured)] = []
        if names.allSatisfy({ !$0.isEmpty }), Set(names).count == names.count {
            tokens = Array(zip(names, known))
            // What's asked for: a sum in the letters, or the formula's own letter.
            guard let said = groups(#"(?:bound (?:for|of)|value (?:for|of)|possible value (?:for|of)|work out|find|calculate) (?:the value (?:for|of) )?(?!the )(.+?)(?:,? to a suitable.*| where .*)?[.?]?$"#, in: asked)?[1].trimmingCharacters(in: CharacterSet(charactersIn: " .?")), let wanted = Parser.expression(said) else { return nil }
            target = said
            if case .symbol(let letter) = wanted, !names.contains(letter) {
                guard let formula else { return nil }
                if letter == formula.name { expr = formula.expr } else { expr = solved(formula, for: letter) }
                note = "\(formula.name) = \(Format.text(formula.expr))"
            } else { expr = wanted }
            guard let expr, expr.symbols == Set(names) else { return nil }
        } else {
            // (What can be carried, taken out of the words where it's told.)
            if known.count == 1 { _ = rest.take(#"\b(?:maximum|max|safe(?:ly)?|up to|at most|no more than|limit|greatest|load|carry|hold|total)\b[^.§]*?\d+(?:\.\d+)? ?\#(NumberQuestion.unitWord)\b"#) }
            guard names.allSatisfy(\.isEmpty), formula == nil, let story = story(known, given.text, asked) else { return nil }
            (expr, target, unit, note) = (story.expr, story.name, story.unit, story.note)
            tokens = story.tokens
        }
        guard let expr, rest.isSpent(allowing: #"each|both|all|given|then|one|same|total|times|another|other|second|first"#), !rest.has(#"\d"#) else { return nil }
        // Every combination of ends; and nothing in between that's further out.
        func value(_ chosen: [Double]) -> Double? {
            var filled = expr
            for (index, token) in tokens.enumerated() { filled = filled.substituting(token.0, with: .number(.real(chosen[index]))) }
            return filled.evaluate()
        }
        func tries(_ choices: [[Double]]) -> [([Double], Double)]? {
            var all: [[Double]] = [[]]
            for choice in choices { all = all.flatMap { row in choice.map { row + [$0] } } }
            var results: [([Double], Double)] = []
            for row in all { guard let one = value(row), one.isFinite else { return nil }; results.append((row, one)) }
            return results
        }
        guard let corners = tries(tokens.map { [$0.1.low.double, $0.1.high.double] }), let inside = tries(tokens.map { [$0.1.low.double, $0.1.value.double, $0.1.high.double] }),
              let least = corners.min(by: { $0.1 < $1.1 }), let greatest = corners.max(by: { $0.1 < $1.1 }), let low = inside.map(\.1).min(), let high = inside.map(\.1).max(), low >= least.1 - 1e-12 * abs(least.1), high <= greatest.1 + 1e-12 * abs(greatest.1) else { return nil }
        func working(_ pick: ([Double], Double)) -> MathLine {
            var filled = expr
            for (index, token) in tokens.enumerated() { filled = filled.substituting(token.0, with: .symbol(NumberWords.written(pick.0[index] == token.1.low.double ? token.1.low : token.1.high))) }
            return MathLine(filled, .symbol(NumberWords.longhand(RoundedNumber.exact(pick.1).map(Number.exact) ?? .real(pick.1))), relation: RoundedNumber.exact(pick.1) == nil ? "≈" : "=")
        }
        /// Which ends to use, from what's done with them.
        func which(_ isGreatest: Bool) -> String {
            let text = Format.text(expr), isDivided = text.contains("/"), isTaken = text.contains("−"), isAdded = text.contains("+")
            let big = isGreatest ? "big" : "small", small = isGreatest ? "small" : "big"
            if !isDivided, !isTaken { return "Make \(tokens.count > 2 ? "every part" : tokens.count > 1 ? "both parts" : "it") as \(big) as possible." }
            if isDivided, !isTaken, !isAdded { return "Make the top as \(big) as possible and the bottom as \(small) as possible." }
            if isTaken, !isDivided, tokens.count == 2 { return "Start with the \(big)gest it can be, and take away the \(small)est.".replacingOccurrences(of: "smallgest", with: "smallest").replacingOccurrences(of: "bigest", with: "biggest") }
            return "Anything you add or multiply by should be as \(big) as possible, and anything you take away or divide by as \(small) as possible."
        }
        var steps = [Step("Find the bounds of each measurement", "Half of what each is accurate to, either way.", tokens.filter { $0.1.low != $0.1.high }.map { MathLine(.symbol($0.1.said), .symbol("\(NumberWords.written($0.1.low)) to \(NumberWords.written($0.1.high))"), relation: ":") })
            .hinted(nil, tokens.contains { $0.1.isCut } ? "A rounded number can be half a step out either way. A truncated one can only be bigger." : "Halve what each one is accurate to. Take that off for the lower bound, and add it on for the upper bound.")]
        if isSuitable {
            // As accurate as both ends agree.
            var best: String?
            for places in stride(from: 6, through: -3, by: -1) where best == nil {
                let a = RoundedNumber.text(least.1, places: places), b = RoundedNumber.text(greatest.1, places: places)
                if a == b, Double(a.replacingOccurrences(of: "−", with: "-")) != 0 { best = a; steps.append(Step("Work out both bounds of \(target)", note, [working(least), working(greatest)]).hinted(nil, which(true) + " Then do the opposite for the lower bound.")); steps.append(Step("Round them until they agree", places > 0 ? "Both are \(a) to \(places) decimal place\(places == 1 ? "" : "s")." : "Both round to \(a).", []).hinted(nil, "Round both of them the same way, a figure less each time. Stop as soon as they match.")) }
            }
            guard let best, !form.isRounded else { return nil }
            return NumberWords.told("\(target) to a suitable accuracy", best + suffix(unit), steps)
        }
        let pick = isHigh ? greatest : least
        // Which end of each gives it.
        let used = tokens.indices.map { index in "\(pick.0[index] == tokens[index].1.high.double ? "upper" : "lower") bound of \(tokens[index].0.count == 1 && names[0] != "" ? tokens[index].0 : tokens[index].0)" }.joined(separator: " and the ")
        steps.append(Step(isLoad ? "Divide by the most each could be" : "Choose the ends that make it \(isHigh ? "greatest" : "least")", isLoad ? note + "." : (note.isEmpty ? "" : note + ". ") + "Use the \(used).", [working(pick)]).hinted(nil, isLoad ? "To be safe, take each one at its heaviest: use the upper bound." : (note.isEmpty ? "" : note + ". ") + which(isHigh)))
        var form = form
        if case .measure(let own) = unit, let wanted = form.unit { guard NumberQuestion.unit(own).map({ $0.kind == NumberQuestion.unit(wanted)?.kind && $0.size == NumberQuestion.unit(wanted)?.size }) == true else { return nil }; form.unit = nil }
        // (Counted: whole ones only.)
        if target == "how many" {
            let whole = Int((pick.1 + 1e-9).rounded(.down))
            steps.append(Step("Only whole ones count", "You can't carry part of one, so leave off anything after the point.", []))
            return NumberWords.told("how many", "\(whole)", steps)
        }
        guard let answer = NumberWords.answer(RoundedNumber.exact(pick.1).map(Number.exact) ?? .real(pick.1), unit, form, steps: &steps) else { return nil }
        return NumberWords.told("the \(isHigh ? "upper" : "lower") bound", answer, steps)
    }

    private static func suffix(_ unit: Unit) -> String { if case .measure(let name) = unit { return " " + name } else { return "" } }

    /// A formula turned round for another of its letters, where it's a plain factor on the top or the bottom.
    private static func solved(_ formula: (name: String, expr: Expr), for letter: String) -> Expr? {
        guard formula.expr.symbols.contains(letter) else { return nil }
        let one = formula.expr.substituting(letter, with: .one)
        func at(_ x: Double) -> Double? {
            var filled = formula.expr.substituting(letter, with: .number(.real(x)))
            for (index, other) in filled.symbols.sorted().enumerated() { filled = filled.substituting(other, with: .number(.real(1.37 + 0.61 * Double(index)))) }
            return filled.evaluate()
        }
        guard let a = at(1), let b = at(2), let c = at(3), a != 0 else { return nil }
        if abs(b - 2 * a) < 1e-9, abs(c - 3 * a) < 1e-9 { return .symbol(formula.name) / Simplify.run(one) }
        if abs(b - a / 2) < 1e-9, abs(c - a / 3) < 1e-9 { return one / .symbol(formula.name) }
        return nil
    }

    private struct Story { var expr: Expr, tokens: [(String, Measured)], name: String, unit: Unit, note: String }

    /// The sum the words stand for: a rectangle's area, a speed, what's left of a string.
    private static func story(_ known: [Measured], _ text: String, _ asked: String) -> Story? {
        func kind(_ one: Measured) -> String { if case .measure(let name) = one.unit { return NumberQuestion.unit(name)?.kind ?? name } else { return "" } }
        func name(_ one: Measured) -> String { if case .measure(let name) = one.unit { return name } else { return "" } }
        // How many can be carried: the least it can hold over the most each can be.
        if known.count <= 2, has(#"\bhow many|\bnumber of\b"#, asked), has(#"\b(?:carry|lift|hold|load|safely)\b"#, text) {
            if known.count == 1, let limit = groups(#"\b(?:maximum|max|safe(?:ly)?|up to|at most|no more than|limit|greatest|load|carry|hold|total)\b[^.§]*?(\d+(?:\.\d+)?) ?(\#(NumberQuestion.unitWord))\b"#, in: text), let most = Rational.parse(limit[1]), let a = NumberQuestion.unit(limit[2]), let b = NumberQuestion.unit(name(known[0])), a.kind == b.kind, let same = (a.size / b.size).flatMap({ $0 * most }) {
                let exact = Measured(name: "", value: same, unit: known[0].unit, low: same, high: same, said: NumberWords.said(same, known[0].unit), accuracy: "", isCut: false)
                return Story(expr: .symbol("load") / .symbol("each"), tokens: [("load", exact), ("each", known[0])], name: "how many", unit: .none, note: "To be safe, take each one at its heaviest")
            }
            return nil
        }
        guard known.count == 2 else { return nil }
        let pieces = text.components(separatedBy: "§")
        guard pieces.count == 3 else { return nil }
        let a = known[0], b = known[1]
        if has(#"\brectang|\bfield\b|\blawn\b|\bfloor\b|\bcard\b"#, text), kind(a) == "length", name(a) == name(b), has(#"\blength\b|\blong\b|\bwidth\b|\bwide\b|\bby\b|\bmeasures?\b|\bsides?\b"#, text), !has(#"\bpath\b|\btriang|\bcub(?:e|oid)\b|\bheight\b|\bdiagonal\b"#, text) {
            let tokens = [("length", a), ("width", b)]
            if has(#"\barea\b"#, asked) { return Story(expr: .symbol("length") * .symbol("width"), tokens: tokens, name: "area", unit: .measure(name(a) + "²"), note: "Area is length × width") }
            if has(#"\bperimeter\b"#, asked) { return Story(expr: .integer(2) * (.symbol("length") + .symbol("width")), tokens: tokens, name: "perimeter", unit: a.unit, note: "The perimeter is twice the length and the width together") }
            return nil
        }
        if has(#"\btriang"#, text), kind(a) == "length", name(a) == name(b), has(#"\bbase\b"#, text), has(#"\bheight\b"#, text), has(#"\barea\b"#, asked) {
            return Story(expr: .half * .symbol("base") * .symbol("height"), tokens: [("base", a), ("height", b)], name: "area", unit: .measure(name(a) + "²"), note: "Area is half of base × height")
        }
        let isSpeed = has(#"\bspeed\b"#, asked)
        if isSpeed, let far = [a, b].first(where: { ["length", "mile"].contains(kind($0)) }), let long = [a, b].first(where: { kind($0) == "time" }) {
            let short = ["s": "s", "second": "s", "seconds": "s", "hour": "h", "hours": "h"], over = short[name(long).lowercased()], up = ["m": "m", "metre": "m", "metres": "m", "km": "km", "kilometre": "km", "kilometres": "km"][name(far).lowercased()]
            // (In another unit than the ones given: that's more to do.)
            if let said = groups(#"\bin (km/h|m/s|mph|kilometres per hour|metres per second|miles per hour)\b"#, in: asked)?[1] { guard ["km/h": "km/h", "m/s": "m/s", "kilometres per hour": "km/h", "metres per second": "m/s", "mph": "mph", "miles per hour": "mph"][said.lowercased()] == (kind(far) == "mile" ? (over == "h" ? "mph" : "") : "\(up ?? "")/\(over ?? "")") else { return nil } }
            guard let over, kind(far) == "mile" || up != nil else { return nil }
            return Story(expr: .symbol("distance") / .symbol("time"), tokens: [("distance", far), ("time", long)], name: "speed", unit: .measure(kind(far) == "mile" ? (over == "h" ? "mph" : "miles/s") : "\(up!)/\(over)"), note: "Speed is distance ÷ time")
        }
        if kind(a) == kind(b), name(a) == name(b), !kind(a).isEmpty || a.unit == .none {
            // What's left when one is cut from the other, or how much more one is.
            if has(#"\b(?:left|remaining|remains)\b"#, asked), has(#"\b(?:cut off|cuts? off|cuts?|removed|used|uses|taken|poured|sawn)\b"#, text), a.value.double > b.value.double { return Story(expr: .symbol("whole") - .symbol("cut"), tokens: [("whole", a), ("cut", b)], name: "what's left", unit: a.unit, note: "What's left is the whole less what's taken") }
            if has(#"\bdifference\b"#, asked) { let (x, y) = a.value.double > b.value.double ? (a, b) : (b, a); return Story(expr: .symbol("bigger") - .symbol("smaller"), tokens: [("bigger", x), ("smaller", y)], name: "the difference", unit: a.unit, note: "") }
            if has(#"\btotal\b|\btogether\b|\bcombined\b|\bsum\b"#, asked) { return Story(expr: .symbol("first") + .symbol("second"), tokens: [("first", a), ("second", b)], name: "the total", unit: a.unit, note: "") }
        }
        return nil
    }
}
