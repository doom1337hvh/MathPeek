import Foundation

/// An amount wanted in another unit: "Convert 72 km/h to m/s", "How many cm³ are in 2.5 dm³?", "What is 350 ml
/// in litres?", "250 cm³ = … dm³". Only where the question is that and nothing else, and both units measure the same thing.
enum UnitConversions {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 220, input.contains(where: \.isNumber) || input.lowercased().contains(" in a") else { return nil }
        var text = input
        for (from, to) in [("−", "-"), ("–", "-"), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("º", "°"), ("µ", "μ"), ("\n", " ")] { text = text.replacingOccurrences(of: from, with: to) }
        text = text.replacingOccurrences(of: #"(?<=\d) (?=\d{3}(?![\d.]))"#, with: "", options: .regularExpression).replacingOccurrences(of: #"(?i)(?<= in hours)[, ]+as a decimal"#, with: "", options: .regularExpression)
        for pattern in [#"[\[(] ?\d{1,2} ?marks? ?[\])]"#, #"\(\d\)\s*$"#, #"^\s*(?:Q(?:uestion)? ?\d{1,2}[:.)]?|\d{1,2} ?[.)]|\(?[a-h]\)|\((?:i|ii|iii|iv|v)\))\s"#, #"\s+"#] { text = text.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive]) }
        // How it's to be rounded or written is read apart from the units.
        let form = text.lowercased()
        for pattern in [#"[,.]? ?\(?(?:(?:give|write|giving|writing) your answer )?(?:correct )?to (?:\d|one|two|three|four) ?(?:significant figures?|s\.? ?f\.?|decimal places?|d\.? ?p\.?)\)?"#, #"[,.]? ?(?:(?:give|write) your answer )?(?:correct )?to the nearest whole number"#, #"[,.]? ?(?:(?:give|write|giving) your answer )?in standard form"#] {
            text = text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .?:"))
        // The unit wanted may be named twice, once where the answer goes: "Convert 5 km to m. ........ m".
        text = text.replacingOccurrences(of: #"[.:]?\s*(?:=\s*)?(?:_{2,}|\.{3,}|…+)\s*[^\s]*$"#, with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .?:"))
        let blank = input.range(of: #"(?:_{2,}|\.{3,}|…|\?|\[ ?\]|□)\s*(?=[A-Za-zΩμ°])"#, options: .regularExpression) != nil
        if let share = share(text, form) ?? part(text, form) ?? miles(text, form) ?? stated(text, form) { return share }
        // "The pressure is 25 N/cm². Convert this to N/m²."
        if let found = ScienceReading.matches(#"(?i)^[^.?]*?(?<![\d.])(-?\d[\d.,]*(?: ?[×x] ?10(?:\^\S+|[⁰¹²³⁴⁵⁶⁷⁸⁹⁻]+))? ?[^\s\d]\S*(?: per [a-z]+)?)\. (?:convert|change|express|write|give|what is|work out|find) (?:(?:this|it|that|the|his|her|its)(?: (?:speed|pressure|density|mass|length|distance|area|volume|time|energy|power|weight|height))? )?(?:to|into|in|as) ([^\d]+[23]?)$"#, text).first,
           text.replacingOccurrences(of: found[1], with: "").filter({ $0.isASCII && $0.isNumber }).isEmpty { text = "Convert \(found[1]) to \(found[2])" }
        let verbs = #"(?:convert|change|express|write|give|turn|rewrite)"#
        let shapes: [(pattern: String, amount: Int, unit: Int)] = [
            ("^\(verbs) (?:an? (?:speed|density|mass|length|volume|area|time|energy|power|current|temperature|pressure|distance) of )?(.+?) (?:to|into|in|as) (?:an? (?:speed|volume|mass|temperature) in )?([^\\d]+[23]?)$", 1, 2),
            (#"^what is (.+?) (?:in|converted to|as) ([^\d]+[23]?)$"#, 1, 2),
            (#"^how many (.+?) (?:are there |are |is there )?in (.+)$"#, 2, 1),
            (#"^how many (.+?) (?:is|are|does|make up|equals?) (.+?)(?: equal(?: to)?| make| contain)?$"#, 2, 1),
            (#"^(\d.*?) (?:in|to|into) ([^\d]+[23]?)$"#, 1, 2),
        ]
        var amount = "", unit = ""
        // "250 cm³ = ... dm³"
        if blank, let line = Self.line(input) { (amount, unit) = line }
        else {
            for shape in shapes {
                if let found = ScienceReading.matches(shape.pattern, text).first { amount = found[shape.amount]; unit = found[shape.unit]; break }
            }
        }
        guard !amount.isEmpty, !unit.isEmpty else { return nil }
        unit = unit.trimmingCharacters(in: CharacterSet(charactersIn: " .?")).replacingOccurrences(of: #"^(?:the unit |units of |the units? )"#, with: "", options: .regularExpression)
        guard let (value, have) = told(amount) else { return nil }
        // Hours and minutes are two units, and one answer.
        if unit.range(of: #"^hours and minutes$|^minutes and seconds$"#, options: [.regularExpression, .caseInsensitive]) != nil { return split(value, have, unit.lowercased().hasPrefix("h")) }
        let letters = Array(unit)
        guard let (want, end) = Measure.read(letters, at: 0), end == letters.count, want.isLike(have) else { return nil }
        // "4 kg 250 g to kg": all of it in the smaller one first.
        if want == have, let small = ScienceReading.matches(#"[A-Za-z]+ ?(?:and )?[\d.]+ ?([A-Za-z]+)$"#, amount).first?[1], let least = Measure.read(Array(small), at: 0)?.measure, least.isLike(have), least != have {
            return worked(ScienceReading.tidy(value * have.size / least.size), least, want, amount, form)
        }
        guard want != have else { return nil }
        // Months aren't all one length, and neither are most things sold in miles: only units that are fixed sizes of each other get here.
        return worked(value, have, want, amount, form)
    }

    /// "250 cm³ = ........ dm³", with the unit after the gap.
    private static func line(_ input: String) -> (String, String)? {
        guard let found = ScienceReading.matches(#"^\s*(?:\(?[a-z]\)\s*|\d{1,2}(?:\.|\))\s+)?([\d][^=]*?)\s*=\s*(?:_{2,}|\.{2,}|…+|\?|\[ ?\]|□)\s*([^\s\d=].*?)\s*$"#, input.replacingOccurrences(of: "\n", with: " ")).first else { return nil }
        return (found[1], found[2])
    }

    /// "2 hours 15 minutes", "1.5 × 10³ kg", "3½ hours", "an hour".
    private static func told(_ text: String) -> (Double, Measure)? {
        let plain = text.trimmingCharacters(in: .whitespaces)
        if let times = ScienceReading.matches(#"^(\d+(?:\.\d+)?|an?) ?(hours?|hrs?|h|minutes?|mins?) ?(?:and )?(\d+(?:\.\d+)?) ?(minutes?|mins?|m|seconds?|secs?|s)$"#, plain).first {
            let first = Double(times[1]) ?? 1
            guard let second = Double(times[3]), let large = Measure.read(Array(times[2].lowercased()), at: 0)?.measure, let small = Measure.read(Array(times[4].hasPrefix("m") ? "min" : times[4]), at: 0)?.measure, large.size == small.size * 60, second < 60 else { return nil }
            return (first + second / 60, large)
        }
        // "4 kg 250 g", "2 m 35 cm", "3 days 6 hours"
        if let two = ScienceReading.matches(#"^(\d+) ?([A-Za-z]+) (?:and )?(\d+(?:\.\d+)?) ?([A-Za-z]+)$"#, plain).first, let first = Double(two[1]), let second = Double(two[3]),
           let large = Measure.read(Array(two[2]), at: 0), large.end == two[2].count, let small = Measure.read(Array(two[4]), at: 0), small.end == two[4].count,
           large.measure.isLike(small.measure), large.measure.size > small.measure.size, second * small.measure.size < large.measure.size { return (ScienceReading.tidy(first + second * small.measure.size / large.measure.size), large.measure) }
        if let half = ScienceReading.matches(#"^(\d+)([½¼¾]) ?(.+)$"#, plain).first, let whole = Double(half[1]), let measure = Measure.read(Array(half[3]), at: 0), measure.end == half[3].count { return (whole + (["½": 0.5, "¼": 0.25, "¾": 0.75][half[2]] ?? 0), measure.measure) }
        if let one = ScienceReading.matches(#"^(?:an?|one) (.+)$"#, plain).first, let measure = Measure.read(Array(one[1]), at: 0), measure.end == one[1].count { return (1, measure.measure) }
        guard let found = Quantities.amount(plain), let measure = found.measure else { return nil }
        return (found.value, measure)
    }

    /// "What percentage of 80 g is 28 g?", "Express 45 minutes as a percentage of 2 hours": both in the same unit first.
    private static func share(_ text: String, _ form: String) -> Problem? {
        guard form.contains("percent") else { return nil }
        var part = "", whole = ""
        if let found = ScienceReading.matches(#"(?i)^(?:what|calculate what|work out what|find what) percent(?:age)? of (.+?) (?:is|are|does) (.+)$"#, text).first { (whole, part) = (found[1], found[2]) }
        else if let found = ScienceReading.matches(#"(?i)^(?:(?:write|express|give|calculate|work out|find) (.+?)|what is (.+?)) as a percentage of (.+)$"#, text).first { (part, whole) = (found[1] + found[2], found[3]) }
        guard !part.isEmpty, let first = Quantities.amount(part), let second = Quantities.amount(whole), !part.contains("%"), !whole.contains("%"), first.value > 0, second.value > 0 else { return nil }
        var a = first.value, b = second.value, steps: [Step] = []
        switch (first.measure, second.measure) {
        case (nil, nil): break
        case let (one?, two?):
            guard one.isLike(two), !one.name.hasPrefix("°") else { return nil }
            if abs(one.size / two.size - 1) > 1e-12 {
                // Into the smaller of the two units.
                let small = one.size < two.size ? one : two
                a = ScienceReading.tidy(a * one.size / small.size); b = ScienceReading.tidy(b * two.size / small.size)
                steps.append(Step("Use the same units", one.size < two.size ? "\(whole) is \(Science.shown(b)) \(small.name)." : "\(part) is \(Science.shown(a)) \(small.name)."))
            }
        default: return nil
        }
        guard let expr = Parser.expression("\(Science.typed(a))/\(Science.typed(b))*100"), let result = expr.evaluate() else { return nil }
        steps.append(Step("Divide by the whole, then multiply by 100", "The whole is \(whole).", [MathLine(expr, Science.plain(result), suffix: "%")]))
        let round = Science.rounding(form, ScienceReading.tidy(result))
        if let round { steps.append(Step("Round it", round.how)) }
        var problem = Problem(kind: .worded(question: "\(part) as a percentage of \(whole)", answers: [MathLine(Science.plain(round?.value ?? result), suffix: "%")]), text: "", usesDecimals: true)
        problem.lead = steps
        return problem
    }

    /// "What is 20% of 3 kg in grams?", "Work out 3/4 of 2 km in metres."
    private static func part(_ text: String, _ form: String) -> Problem? {
        guard let found = ScienceReading.matches(#"(?i)^(?:what is|work out|find|calculate) (?:(\d+(?:\.\d+)?) ?%|(\d+)/(\d+)) of (.+?)(?:,| in|[.,] give your answer in| giving your answer in) ([^\d,]+)$"#, text).first,
              let amount = Quantities.amount(found[4]), let have = amount.measure else { return nil }
        let unit = Array(found[5].replacingOccurrences(of: #"^(?:in|give your answer in|giving your answer in) "#, with: "", options: .regularExpression))
        guard let (want, end) = Measure.read(unit, at: 0), end == unit.count, want.isLike(have), !have.name.hasPrefix("°") else { return nil }
        let value = ScienceReading.tidy(amount.value * have.size / want.size)
        let sum = found[1].isEmpty ? "\(found[2])/\(found[3])*\(Science.typed(value))" : "\(found[1])/100*\(Science.typed(value))"
        guard found[3] != "0", let expr = Parser.expression(sum) else { return nil }
        var problem = Problem(kind: .evaluate(expr), text: "", usesDecimals: true)
        if want != have { problem.lead = [Step("Use the unit asked for", "\(found[4]) is \(Science.shown(value)) \(want.name).")] }
        problem.unit = .measure(want.name)
        return problem
    }

    /// What the units of old are called, one word for all the ways each is written, and what the metric ones are.
    private static func unitName(_ word: String) -> String? {
        let small = word.lowercased()
        let names: [String: [String]] = ["mile": ["mile", "miles"], "foot": ["foot", "feet", "ft"], "inch": ["inch", "inches"], "yard": ["yard", "yards"], "pound": ["pound", "pounds", "lb", "lbs"], "ounce": ["ounce", "ounces", "oz"], "stone": ["stone", "stones"], "pint": ["pint", "pints"], "gallon": ["gallon", "gallons"], "ton": ["ton", "tons"], "hectare": ["hectare", "hectares", "ha"], "acre": ["acre", "acres"]]
        return names.first { $0.value.contains(small) }?.key
    }

    /// "5 miles is approximately 8 km. How many km is 35 miles?", "Use 1 foot = 30 cm to change 5 feet to metres."
    private static func stated(_ text: String, _ form: String) -> Problem? {
        let number = #"(\d+(?:\.\d+)?)"#, word = #"([A-Za-z]+²?³?)"#
        let same = #"(?:=|≈|is|are|is the same as|is equal to|equals|is (?:about|approximately|roughly|around)(?: equal to)?|is approximately the same as|(?:about|approximately) equals)"#
        guard let rate = ScienceReading.matches("(?<![\\d.])\(number) ?\(word) ?\(same) ?(?:about |approximately |roughly )?\(number) ?\(word)(?![A-Za-z²³/])", text).first, let a = Double(rate[1]), let b = Double(rate[3]), a > 0, b > 0 else { return nil }
        // One of the two is a unit that isn't changed by tens: the metric ones are read without being told.
        guard (unitName(rate[2]) == nil) != (unitName(rate[4]) == nil) || (unitName(rate[2]) != nil && unitName(rate[2]) != unitName(rate[4])) else { return nil }
        // (Pounds and euros are money, which is changed elsewhere: whatever isn't a unit of old has to be a unit that's known.)
        guard [rate[2], rate[4]].allSatisfy({ unit in unitName(unit) != nil || Measure.read(Array(unit), at: 0)?.end == unit.count }) else { return nil }
        let rest = text.replacingOccurrences(of: rate[0], with: " ¶ ").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        let lead = #"^(?:¶ ?[.,;)]* ?)?(?:(?:use|using|given that|given|take|you may use)?(?: the)?(?: fact| conversion| approximation)?(?: that)? ?¶?[,.]? ?(?:to )?)?"#, end = #"[ .?,()]*(?:(?:use|using|given that|given|take|you may use)?(?: the)?(?: fact| conversion| approximation)?(?: that)? ?¶)?[ .?)]*$"#
        var told = "", from = "", to = ""
        if let found = ScienceReading.matches("\(lead)(?:convert|change|write|express|work out|what is) \(number) ?\(word) (?:in|to|into|as) \(word)\(end)", rest).first { (told, from, to) = (found[1], found[2], found[3]) }
        else if let found = ScienceReading.matches("\(lead)(?:work out |calculate |find )?(?:approximately |about |roughly )?how many \(word) (?:are (?:there )?in|is|are|there are in|does|equals?|make) \(number) ?\(word)(?: equal)?\(end)", rest).first { (to, told, from) = (found[1], found[2], found[3]) }
        // "A road is 24 km long. How many miles is this?": the amount in a sentence of its own.
        else if let found = ScienceReading.matches("^(?:¶ ?[.,;]? ?)?([^.?¶\\d]*[^.?¶\\d\\w])\(number) ?\(word)( [^.?¶\\d]*)?[.] (?:¶[.]? )?([^.?¶\\d]+?)[.? ]*(?:(?:use|using|take|given|given that|you may use)?(?: the (?:fact|conversion))?(?: that)? ?¶)?[. ]*$", rest).first {
            let telling = (found[1] + found[4]).lowercased(), ask = found[5].lowercased()
            guard !ScienceReading.has(#"\b(?:each|per|every|more|less|than|half|twice|times|another|costs?|square|cube|minutes?|hours?|seconds?|about to|not)\b"#, telling) else { return nil }
            if let wanted = ScienceReading.matches(#"^how many ([a-z]+²?³?) (?:is|are) (?:this|that|it)$|^how many ([a-z]+²?³?) does (?:it|he|she|the \w+) (?:hold|weigh|contain)$|^(?:convert|change) (?:this|it|that|the (?:length|distance|mass|weight|area|volume)) (?:in)?to ([a-z]+²?³?)$"#, ask).first { to = wanted[1] + wanted[2] + wanted[3] }
            else if let wanted = ScienceReading.matches(#"^(?:what is|work out|find|calculate) (?:its|this|the|her|his) (width|length|height|depth|weight|mass|area|distance|capacity|volume)(?: of the \w+)? in ([a-z]+²?³?)$"#, ask).first {
                // Told one side, not asked for another.
                let sides = ["width": #"\bwide\b|\bwidth\b"#, "length": #"\blong\b|\blength\b"#, "height": #"\btall\b|\bhigh\b|\bheight\b"#, "depth": #"\bdeep\b|\bdepth\b"#]
                if let side = sides[wanted[1]] { guard ScienceReading.has(side, telling) else { return nil } }
                to = wanted[2]
            } else { return nil }
            (told, from) = (found[2], found[3])
        }
        guard let size = Double(told), size > 0 else { return nil }
        /// How many of a unit of the fact one of this unit is.
        func links(_ unit: String, _ side: String) -> Double? {
            if unit.lowercased() == side.lowercased() { return 1 }
            if let one = unitName(unit) { return one == unitName(side) ? 1 : nil }
            guard unitName(side) == nil, let mine = Measure.read(Array(unit), at: 0), mine.end == unit.count, let other = Measure.read(Array(side), at: 0), other.end == side.count, mine.measure.isLike(other.measure) else { return nil }
            return mine.measure.size / other.measure.size
        }
        let turned: (over: Double, under: Double, words: String, first: Double, second: Double, middle: String, side: String)
        if let x = links(from, rate[2]), let y = links(to, rate[4]) { turned = (b, a, rate[0], x, y, rate[2], rate[4]) }
        else if let x = links(from, rate[4]), let y = links(to, rate[2]) { turned = (a, b, rate[0], x, y, rate[4], rate[2]) }
        else { return nil }
        var steps: [Step] = [], start = size
        if abs(turned.first - 1) > 1e-12 {
            start = ScienceReading.tidy(size * turned.first)
            steps.append(Step("Use the unit in the fact", "\(told) \(from) is \(Science.shown(start)) \(turned.middle)."))
        }
        let sum = Science.typed(start) + (turned.over == 1 ? "" : "*\(Science.typed(turned.over))") + (turned.under == 1 ? "" : "/\(Science.typed(turned.under))")
        guard let expr = Parser.expression(sum), let middle = expr.evaluate() else { return nil }
        let found = ScienceReading.tidy(middle / turned.second), how = [turned.under == 1 ? nil : "divide by \(Science.shown(turned.under))", turned.over == 1 ? nil : "multiply by \(Science.shown(turned.over))"].compactMap { $0 }.joined(separator: " and ")
        steps.append(Step("Use the fact you're given", "\(turned.words.trimmingCharacters(in: .whitespaces)), so \(how).", [MathLine(expr, Science.plain(ScienceReading.tidy(middle)), suffix: turned.side)]))
        if abs(turned.second - 1) > 1e-12 { steps.append(Step("Change to the unit asked for", turned.second > 1 ? "1 \(to) is \(Science.shown(turned.second)) \(turned.side), so divide by \(Science.shown(turned.second))." : "1 \(turned.side) is \(Science.shown(ScienceReading.tidy(1 / turned.second))) \(to), so multiply by \(Science.shown(ScienceReading.tidy(1 / turned.second))).", [MathLine(Science.plain(found), suffix: to)])) }
        let round = Science.rounding(form, found)
        if let round { steps.append(Step("Round it", round.how)) }
        var problem = Problem(kind: .worded(question: "\(told) \(from) in \(to)", answers: [MathLine(round.map { $0.text.map { .symbol($0) } ?? Science.plain($0.value) } ?? Science.plain(found), suffix: to)]), text: "", usesDecimals: true)
        if round == nil { problem.approximation = Science.shortened(found, to) }
        problem.lead = steps
        return problem
    }

    /// "Convert 60 mph to km/h. Use 5 miles = 8 km."
    private static func miles(_ text: String, _ form: String) -> Problem? {
        let mile = #"(?:miles?)"#, km = #"(?:km|kilomet(?:re|er)s?)"#, number = #"(\d+(?:\.\d+)?)"#
        guard let rate = ScienceReading.matches("(?i)(?<![\\d.])\(number) ?\(mile) ?(?:=|is|≈|is about|is approximately|is the same as) ?\(number) ?\(km)\\b", text).first.map({ ($0[0], Double($0[1]), Double($0[2])) }) ?? ScienceReading.matches("(?i)(?<![\\d.])\(number) ?\(km) ?(?:=|is|≈|is about|is approximately|is the same as) ?\(number) ?\(mile)\\b", text).first.map({ ($0[0], Double($0[2]), Double($0[1])) }),
              let a = rate.1, let b = rate.2, a > 0, b > 0 else { return nil }
        let rest = text.replacingOccurrences(of: rate.0, with: " ")
        guard let found = ScienceReading.matches(#"(?i)^\W*(?:(?:use|using|given that|take)\W*(?:to )?)?(?:convert|change|what is|write|express) (?:a speed of )?(\d+(?:\.\d+)?) ?(mph|miles per hour|km/h|kilometres per hour|m/s|metres per second) (?:to|into|in) (mph|miles per hour|km/h|kilometres per hour|m/s|metres per second)[\s.,?]*(?:use|using|given that|take|you may use)?(?: the fact)?(?: that)?\W*$"#, rest).first, let value = Double(found[1]) else { return nil }
        func kind(_ unit: String) -> String { let small = unit.lowercased(); return small.hasPrefix("mph") || small.hasPrefix("mil") ? "mph" : small.hasPrefix("k") ? "km/h" : "m/s" }
        let from = kind(found[2]), to = kind(found[3])
        let up = "\(Science.shown(a)) mile\(a == 1 ? "" : "s") is \(Science.shown(b)) km, so"
        let (sum, why): (String, String)
        switch (from, to) {
        case ("mph", "km/h"): (sum, why) = ("\(Science.typed(b))/\(Science.typed(a))", "\(up) divide by \(Science.shown(a)) and multiply by \(Science.shown(b)).")
        case ("km/h", "mph"): (sum, why) = ("\(Science.typed(a))/\(Science.typed(b))", "\(up) divide by \(Science.shown(b)) and multiply by \(Science.shown(a)).")
        case ("mph", "m/s"): (sum, why) = ("\(Science.typed(b))/\(Science.typed(a))*1000/3600", "\(up) divide by \(Science.shown(a)) and multiply by \(Science.shown(b)) for km/h. Then 1 km is 1000 m and 1 hour is 3600 s.")
        case ("m/s", "mph"): (sum, why) = ("3600/1000*\(Science.typed(a))/\(Science.typed(b))", "1 hour is 3600 s and 1 km is 1000 m, which gives km/h. Then \(up) divide by \(Science.shown(b)) and multiply by \(Science.shown(a)).")
        default: return nil
        }
        return Science.finished(Science.Working(formula: "\(to) from \(from)", why: why + " That's", sum: "\(Science.typed(value))*\(sum)", unit: Science.Question.measure(to)), name: "Speed in \(to)", form: form, wanted: nil, small: form)
    }

    private static func split(_ value: Double, _ have: Measure, _ isHours: Bool) -> Problem? {
        let large = Measure(isHours ? "h" : "min"), small = Measure(isHours ? "min" : "s")
        guard have.isLike(large) else { return nil }
        let count = ScienceReading.tidy(value * have.size / small.size)
        guard abs(count - count.rounded()) < 1e-6, count >= 60 else { return nil }
        let whole = Int(count.rounded()), first = whole / 60, rest = whole % 60
        let names = isHours ? ("hour", "minute") : ("minute", "second")
        let answer = "\(first) \(names.0)\(first == 1 ? "" : "s") \(rest) \(names.1)\(rest == 1 ? "" : "s")"
        var problem = Problem(kind: .worded(question: "\(Science.shown(value)) \(have.name)", answers: [MathLine(.symbol(answer))]), text: "", usesDecimals: true)
        problem.lead = [Step("Find the whole \(names.0)s", "There are 60 \(names.1)s in \(isHours ? "an hour" : "a minute"), and \(first * 60) of the \(whole) \(names.1)s make \(first) \(names.0)\(first == 1 ? "" : "s"). That leaves \(rest).", [MathLine(.symbol("\(whole) ÷ 60"), .symbol("\(first) remainder \(rest)"))])]
        return problem
    }

    private static func worked(_ value: Double, _ have: Measure, _ want: Measure, _ written: String, _ form: String) -> Problem? {
        var steps: [Step] = [], sum: String
        // Degrees Celsius and kelvin start from different places.
        if have.parts.count == 1, want.parts.count == 1, Set([have.name, want.name]) == ["°C", "K"] {
            let isUp = have.name == "°C"
            steps.append(Step("Change the temperature", "0 °C is 273 K, so \(isUp ? "add" : "take away") 273."))
            sum = "\(Science.typed(value))\(isUp ? "+" : "-")273"
        } else {
            let ratio = have.size / want.size
            if have.parts.count == 1, want.parts.count == 1 {
                let isMore = ratio >= 1, factor = isMore ? ratio : 1 / ratio
                guard abs(factor - factor.rounded()) < 1e-6 * factor else { return nil }
                // Squares and cubes of lengths: 100² of one in the other.
                let power = have.parts[0].power, side = pow(factor, 1 / Double(max(power, 1)))
                var why = isMore ? "1 \(have.name) is \(Science.shown(factor.rounded())) \(want.name), so multiply by \(Science.shown(factor.rounded()))." : "1 \(want.name) is \(Science.shown(factor.rounded())) \(have.name), so divide by \(Science.shown(factor.rounded()))."
                if power > 1, want.parts[0].power == power, abs(side - side.rounded()) < 1e-6 {
                    let (large, small) = isMore ? (have, want) : (want, have)
                    why = "1 \(large.parts[0].symbol) is \(Science.shown(side.rounded())) \(small.parts[0].symbol), so 1 \(large.name) is \(Array(repeating: Science.shown(side.rounded()), count: power).joined(separator: " × ")) = \(Science.shown(factor.rounded())) \(small.name). " + (isMore ? "Multiply" : "Divide") + " by it."
                }
                let ways = power == 2 ? "an area has two directions, so square" : "a volume has three directions, so cube"
                steps.append(Step("Compare the units", why).hinted(nil, why.hasSuffix("by it.") ? "1 \((isMore ? have : want).parts[0].symbol) is \(Science.shown(side.rounded())) \((isMore ? want : have).parts[0].symbol), and \(ways) the \(Science.shown(side.rounded())). Then \(isMore ? "multiply" : "divide") by that." : why))
                sum = "\(Science.typed(value))\(isMore ? "*" : "/")\(Science.typed(factor.rounded()))"
            } else {
                // One part at a time: the kilometres into metres, then the hours into seconds.
                sum = Science.typed(value)
                var lines: [String] = []
                var left = want.parts
                for part in have.parts {
                    guard let place = left.firstIndex(where: { $0.power == part.power && Measure($0.symbol).isLike(Measure(part.symbol)) }) else {
                        // Not part for part ("J/s" to "W"): the whole thing at once.
                        guard abs(ratio - 1) < 1e-12 || abs(ratio - ratio.rounded()) < 1e-9 || abs(1 / ratio - (1 / ratio).rounded()) < 1e-9 else { return nil }
                        lines = ["1 \(have.name) is \(Science.shown(ratio)) \(want.name)."]
                        sum = "\(Science.typed(value))*\(Science.typed(ratio))"
                        left = []
                        break
                    }
                    let other = left.remove(at: place)
                    let one = Measure([.init(symbol: part.symbol, power: abs(part.power))]), two = Measure([.init(symbol: other.symbol, power: abs(other.power))])
                    let factor = one.size / two.size
                    if abs(factor - 1) < 1e-12 { continue }
                    let isMore = factor > 1, size = (isMore ? factor : 1 / factor).rounded()
                    let isTimes = isMore == (part.power > 0)
                    lines.append("1 \(isMore ? one.name : two.name) is \(Science.shown(size)) \(isMore ? two.name : one.name), so \(isTimes ? "multiply" : "divide") by \(Science.shown(size)).")
                    sum += "\(isTimes ? "*" : "/")\(Science.typed(size))"
                }
                guard left.isEmpty else { return nil }
                steps.append(Step("Change one unit at a time", lines.joined(separator: " ")))
            }
        }
        guard let expr = Parser.expression(sum), let result = expr.evaluate() else { return nil }
        if let rounded = Science.rounding(form, ScienceReading.tidy(result)) {
            var problem = Problem(kind: .worded(question: written, answers: [MathLine(rounded.text.map { .symbol($0) } ?? Science.plain(rounded.value), suffix: want.name)]), text: "", usesDecimals: true)
            problem.lead = steps + [Step("Work it out", "", [MathLine(expr, Science.plain(result), suffix: want.name)]), Step(form.contains("standard form") ? "Write it in standard form" : "Round it", rounded.how)]
            return problem
        }
        var problem = Problem(kind: .evaluate(expr), text: "", usesDecimals: true)
        problem.lead = steps
        problem.unit = .measure(want.name)
        return problem
    }
}
