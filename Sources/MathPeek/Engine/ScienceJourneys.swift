import Foundation

/// Questions with more than one speed or density in them: a journey in stages and its average speed, a time of
/// setting off and a time of arriving, two liquids mixed.
enum ScienceJourneys {
    private typealias Amount = ScienceReading.Amount
    private typealias Working = Science.Working

    static func problem(_ input: String) -> Problem? {
        guard input.count <= 900 else { return nil }
        let small = input.lowercased()
        if small.contains("population density") { return population(input) }
        if small.contains("dens") { return mixture(input) }
        guard small.contains("speed") || small.contains("/h") || small.contains("mph") || small.contains("/s") || small.contains("journey") else { return nil }
        return clock(input) ?? stages(input)
    }

    // MARK: Clock times

    private struct Clock {
        var minutes: Int
        /// "am", "pm" or nothing, for a 24-hour time.
        var half: String
        var separator: String

        /// The same kind of time, so many minutes on.
        func later(_ count: Int) -> String? {
            let total = minutes + count
            guard (0..<24 * 60).contains(total) else { return nil }
            let hour = total / 60, minute = String(format: "%02d", total % 60)
            guard !half.isEmpty else { return String(format: "%02d", hour) + separator + minute }
            return "\((hour + 11) % 12 + 1)\(separator)\(minute) \(hour < 12 ? "am" : "pm")"
        }
    }

    /// "A train leaves at 09:40 and travels 150 km at 60 km/h. What time does it arrive?", "… leaves at 09:00 and arrives at 11:30".
    private static func clock(_ input: String) -> Problem? {
        guard let regex = Patterns.expression(pattern: #"(?<![\d.:£])(?:(\d{1,2})([.:])(\d{2})(?![\d:])(?: ?([ap])\.?m\.?(?![a-z]))?|(\d{1,2}) ?([ap])\.?m\.?(?![a-z])|\b(noon|midday|midnight)\b)"#, options: [.caseInsensitive]) else { return nil }
        var text = input, clocks: [(clock: Clock, before: String)] = []
        for match in regex.matches(in: input, range: NSRange(input.startIndex..., in: input)).reversed() {
            guard let whole = Range(match.range, in: input) else { continue }
            let group = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: input).map { String(input[$0]).lowercased() } ?? "" }
            let half = group[4] + group[6]
            // (4.5 and 2.25 are numbers: with a dot it's a time only when it says so.)
            if group[2] == ".", half.isEmpty { continue }
            var hour = Int(group[1] + group[5]) ?? 12
            let minute = Int(group[3]) ?? 0
            guard minute < 60, half.isEmpty ? hour < 24 : (1...12).contains(hour) else { return nil }
            if group[7] == "midnight" { return nil }
            if !half.isEmpty { hour = hour % 12 + (half == "p" ? 12 : 0) }
            let before = String(input[..<whole.lowerBound].suffix(60)).lowercased()
            clocks.insert((Clock(minutes: hour * 60 + minute, half: group[7].isEmpty ? (half.isEmpty ? "" : half + "m") : "pm", separator: group[2].isEmpty ? ":" : group[2]), before), at: 0)
            text.replaceSubrange(whole, with: "clocktime")
        }
        guard (1...2).contains(clocks.count) else { return nil }
        let small = text.lowercased()
        guard !ScienceReading.has(#"\bstop(?:s|ped)?\b|\bwait|\brest(?:s|ed)?\b|\bbreaks?\b|\breturn|\bback\b|\bthen\b|\beach\b|\bdelay|\blate\b|\bearl(?:y|ier)\b|\blater\b|\bmeet|\bovertak|\bcatch|\bother\b|\bboth\b|\banother\b|\bsecond\b(?! )|\btime (?:zone|difference)\b|\bahead\b|\bbehind\b|\blocal time\b|\bshould (?:have )?(?:arriv|got|reach)\w*|\bdue\b|\bscheduled\b|\bexpected\b|\bminimum\b|\bmaximum\b|\bspeed limit\b|\btable\b|\bfaster\b|\bslower\b"#, small) else { return nil }
        let leaves = #"\b(?:leaves?|left|leaving|departs?|departed|sets? (?:off|out)|starts?|started|begins?|began|from|takes? off)\b[^.]*$"#, arrives = #"\b(?:arriv(?:es?|ed|ing)|gets? (?:to|there|home)|got (?:to|there|home)|reach(?:es|ed)?|finish(?:es|ed)?|ends?|ended|until|lands?|landed|to|and)\b[^.]*$"#
        func isLeaving(_ words: String) -> Bool? {
            // The last such word before the time is the one it goes with.
            func last(_ pattern: String) -> Int? {
                let plain = pattern.replacingOccurrences(of: "[^.]*$", with: "")
                guard let found = Patterns.expression(pattern: plain)?.matches(in: words, range: NSRange(words.startIndex..., in: words)).last else { return nil }
                return found.range.location
            }
            switch (last(leaves), last(arrives)) {
            case let (a?, b?): return a > b
            case (_?, nil): return true
            case (nil, _?): return false
            default: return nil
            }
        }
        // Every other number's an amount of distance, speed or time.
        guard let reading = ScienceReading.read(text.replacingOccurrences(of: "clocktime", with: "that hour")) else { return nil }
        let amounts = reading.amounts
        guard amounts.allSatisfy({ $0.measure != nil && ["length", "speed", "time"].contains($0.kind) }) else { return nil }
        let speed = amounts.filter { $0.kind == "speed" }, distance = amounts.filter { $0.kind == "length" }
        if clocks.count == 2 {
            // The length of the journey is the time between them.
            guard amounts.count == 1, isLeaving(clocks[0].before) != false, isLeaving(clocks[1].before) != true, clocks[0].clock.half.isEmpty == clocks[1].clock.half.isEmpty else { return nil }
            // On another day: "8 am on Monday" to "2 pm on Tuesday", or "the next day".
            let week = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"], named = ScienceReading.matches(#"\b(\#(week.joined(separator: "|")))\b"#, small).compactMap { week.firstIndex(of: $0[1]) }
            guard named.isEmpty || named.count == 2 || Set(named).count == 1 else { return nil }
            var days = 0
            if ScienceReading.has(#"\bnext (?:day|morning|afternoon|evening)\b|\bfollowing (?:day|morning|afternoon|evening)\b"#, small) { days = 1 } else if named.count == 2 { days = (named[1] - named[0] + 7) % 7 }
            let gap = clocks[1].clock.minutes - clocks[0].clock.minutes + days * 24 * 60
            guard gap > 0, let first = clocks[0].clock.later(0), let last = clocks[1].clock.later(0), let target = reading.target else { return nil }
            // (With no am or pm, 1:30 could be the afternoon.)
            if clocks[0].clock.half.isEmpty, clocks[0].clock.minutes < 7 * 60, clocks[1].clock.minutes < 13 * 60, input.range(of: #"\b0\d[.:]"#, options: .regularExpression) == nil { return nil }
            let hours = ScienceReading.tidy(Double(gap) / 60)
            let isSameHour = clocks[0].clock.minutes / 60 == clocks[1].clock.minutes / 60 && days == 0
            var lead = [Step("Find how long it takes", "From \(first) to \(last) is \(length(gap)).").hinted(nil, "Count on from \(first) to \(last)" + (days == 0 ? "" : days == 1 ? " the next day" : " \(days) days later") + (isSameHour ? "." : clocks[0].clock.minutes % 60 == 0 ? ": the whole hours first, then any minutes left." : ": up to the next whole hour first, then the rest."))]
            if gap % 60 != 0 {
                lead.append(Step("Write the time in hours", "\(length(gap)) is \(gap) ÷ 60\(Science.shown(hours).count > 8 ? "" : " = \(Science.shown(hours))") hours.")
                    .hinted(nil, gap < 60 ? "1 hour is 60 minutes, so divide the minutes by 60." : "Divide the minutes by 60, then add the whole hours. (15 minutes isn't 0.15 h.)"))
            }
            if target.name == "speed", let way = distance.first, let unit = way.measure {
                let one = unit
                return Science.finished(Working(formula: "average speed = distance ÷ time", why: "Use", sum: "\(Science.typed(way.value))/(\(gap)/60)", unit: Self.speed(one, Measure("h")), before: lead), name: "Average speed", form: reading.form, wanted: reading.wanted, small: reading.small)
            }
            if target.name == "distance", let pace = speed.first, let measure = pace.measure, measure.parts.count == 2, let top = measure.parts.first(where: { $0.power == 1 }) {
                let inHours = Measure([top, .init(symbol: "h", power: -1)])
                guard measure == inHours || measure.isLike(inHours) && measure.parts.contains(where: { $0.symbol == "h" }) else { return nil }
                return Science.finished(Working(formula: "distance = speed × time", why: "Use", sum: "\(Science.typed(pace.value))*\(gap)/60", unit: Measure([top]), before: lead), name: "Distance", form: reading.form, wanted: reading.wanted, small: reading.small)
            }
            return nil
        }
        // One time told: the other end of the journey is wanted.
        let asksArrival = ScienceReading.has(#"\bwhat time\b[^.?]*\b(?:arrive|get|reach|finish|end|land)|\b(?:time of arrival|arrival time)\b|\bwhen (?:will|does|did|should)\b[^.?]*\b(?:arrive|get|reach|finish|land)"#, small)
        let asksLeaving = ScienceReading.has(#"\bwhat time\b[^.?]*\b(?:leave|set off|depart|start)|\bdeparture time\b|\bwhen (?:does|did|must|should)\b[^.?]*\b(?:leave|set off|depart|start)"#, small)
        guard asksArrival != asksLeaving, let isLeaving = isLeaving(clocks[0].before), isLeaving == asksArrival, amounts.count == 2, let way = distance.first, let pace = speed.first, let pay = pace.measure, let unit = way.measure else { return nil }
        let speedUnit = Measure(pay.parts.filter { $0.power > 0 })
        guard speedUnit.parts.count == 1, unit.isLike(speedUnit) else { return nil }
        let far = way.size(in: speedUnit), exact = far / pace.value * (Measure(pay.parts.filter { $0.power < 0 }.map { .init(symbol: $0.symbol, power: 1) }).size / 60)
        let minutes = ScienceReading.tidy(exact)
        guard abs(minutes - minutes.rounded()) < 1e-6, minutes >= 1, minutes < 1440, let told = clocks[0].clock.later(0), let other = clocks[0].clock.later(isLeaving ? Int(minutes) : -Int(minutes)) else { return nil }
        let hour = Measure(pay.parts.filter { $0.power < 0 }.map { .init(symbol: $0.symbol, power: 1) })
        guard let sum = Parser.expression("\(Science.typed(far))/\(Science.typed(pace.value))"), let size = sum.evaluate() else { return nil }
        let changed = unit == speedUnit ? "" : "\(way.shown) is \(Science.shown(far)) \(speedUnit.name). "
        var problem = Problem(kind: .worded(question: isLeaving ? "Time of arrival" : "Time of setting off", answers: [MathLine(.symbol(other))]), text: "", usesDecimals: true)
        problem.lead = [Step("Find how long it takes", changed + "Use time = distance ÷ speed.", [MathLine(sum, Science.plain(size), suffix: hour.name)]),
                        Step(isLeaving ? "Count on from \(told)" : "Count back from \(told)", "\(Science.shown(ScienceReading.tidy(size))) \(hour.name) is \(length(Int(minutes))), so it's \(other).")
                            .hinted(nil, hour == Measure("h") && Int(minutes) % 60 != 0 ? "Multiply the part of an hour by 60 to get minutes. Then \(isLeaving ? "add the time on" : "take the time off")." : nil)]
        return problem
    }

    /// "2 hours 30 minutes"
    private static func length(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        return [hours > 0 ? "\(hours) hour\(hours == 1 ? "" : "s")" : "", rest > 0 ? "\(rest) minute\(rest == 1 ? "" : "s")" : ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Miles in an hour are mph.
    private static func speed(_ way: Measure, _ time: Measure) -> Measure {
        way.base == ["mile": 1] && time == Measure("h") ? Science.Question.measure("mph") ?? way : Measure(way.parts + [.init(symbol: time.name, power: -1)])
    }

    // MARK: Journeys in stages

    /// "15 km at 20 km/h and then 10 km at 5 km/h. Work out the average speed for the whole journey."
    private static func stages(_ input: String) -> Problem? {
        guard let reading = ScienceReading.read(input), let target = reading.target, reading.amounts.count >= 3, reading.amounts.allSatisfy({ ["length", "speed", "time"].contains($0.kind) && $0.measure != nil && $0.value > 0 }) else { return nil }
        let isWhole = ScienceReading.has(#"\b(?:whole|total|entire|overall|complete|full|both)\b|\baverage speed (?:for|of|over|during) (?:the|his|her|their|its) (?:journey|trip|race|ride|run|walk)\b"#, reading.ask + " " + target.which)
        // ("Amy runs 400 m in 80 s and then walks 200 m in 100 s. Calculate her average speed.")
        guard isWhole || ScienceReading.has(#"^(?:his|her|their|its|the) (?:average|mean) speed$"#, reading.ask), !ScienceReading.has(#"\b(?:second|first|last|other|rest|remaining|next|final|third) (?:part|stage|half|section|leg|bit|\d|hours?|minutes?|of)\b|\breturn journey\b"#, reading.ask) else { return nil }
        guard !ScienceReading.has(#"\bhalf\b|\bremaind|\bthe rest of\b|\bremaining\b(?! \d)|\bfaster\b|\bslower\b|\btwice\b|\bdouble|\bless than\b|\bmore than\b|\blonger\b|\bshorter\b|\bexcluding\b|\bincluding\b(?! (?:the |any |all |his |her |its |their )?(?:stops?|rests?|breaks?|time|wait))|\bnot counting\b|\bignor|\bper cent\b|\baccelerat|\bdecelerat|\btowards\b|\bmeet\b|\beach (?:other|way)\b|\bevery\b|\bfrom rest\b|\bspeed limit\b|\bincreases? (?:his|her|its|their|the)\b|\bif (?:he|she|it|they)\b|\blaps?\b|\btimes\b"#, reading.small) else { return nil }
        // ("Its average speed for the whole 160 km journey is 50 km/h": told of all of it, not of a part.)
        guard !reading.amounts.contains(where: { ScienceReading.has(#"\b(?:whole|total|entire|overall|all)\b"#, $0.before + " " + $0.after) }) else { return nil }
        struct Stage { var way: Amount?, pace: Amount?, time: Amount?; var isStop = false }
        var stages: [Stage] = [], now = Stage()
        let stop = #"\b(?:stop(?:s|ped|ping)?|rest(?:s|ed)?|wait(?:s|ed)?|paus(?:es?|ed)|break|breaks)\b[^.]*$"#
        for (place, amount) in reading.amounts.enumerated() {
            let isFree = now.way == nil && now.pace == nil && now.time == nil
            if amount.kind == "time", ScienceReading.has(stop, amount.before) || ScienceReading.has(#"^ (?:stop|rest|break|wait)\b"#, amount.after) {
                guard isFree else { return nil }
                stages.append(Stage(time: amount, isStop: true))
                continue
            }
            switch amount.kind {
            case "length": guard now.way == nil else { return nil }; now.way = amount
            case "speed": guard now.pace == nil else { return nil }; now.pace = amount
            default: guard now.time == nil else { return nil }; now.time = amount
            }
            // Back the same way: the distance is the one there.
            let isBack = ScienceReading.has(#"\breturn(?:s|ed|ing)?\b|\bback\b"#, amount.before + " " + amount.after)
            if isFree, isBack, amount.kind != "length", place == reading.amounts.count - 1, stages.filter({ !$0.isStop }).count == 1 {
                let there = stages.first { !$0.isStop }!
                guard let way = there.way ?? nil else { return nil }
                now.way = way
            }
            if [now.way != nil, now.pace != nil, now.time != nil].filter({ $0 }).count == 2 { stages.append(now); now = Stage() }
        }
        guard now.way == nil, now.pace == nil, now.time == nil, stages.filter({ !$0.isStop }).count >= 2, stages.count <= 5 else { return nil }
        // "…and returns" with its own distance or none is one more stage: every way back has to have been one.
        if ScienceReading.has(#"\breturn(?:s|ed|ing)?\b|\bback\b"#, reading.small), stages.filter({ !$0.isStop }).count != 2 { return nil }
        // One unit of distance and one of time for all of it.
        let paces = reading.amounts.compactMap { $0.kind == "speed" ? $0.measure : nil }
        guard Set(paces.map(\.name)).count <= 1 else { return nil }
        let lengths = reading.amounts.compactMap { $0.kind == "length" ? $0.measure : nil }, times = reading.amounts.compactMap { $0.kind == "time" ? $0.measure : nil }
        var way: Measure, time: Measure
        if let pace = paces.first, let top = pace.parts.first(where: { $0.power == 1 }), let bottom = pace.parts.first(where: { $0.power == -1 }), pace.parts.count == 2 { way = Measure(top.symbol); time = Measure(bottom.symbol) }
        else {
            guard let first = lengths.first else { return nil }
            way = first
            time = times.contains(Measure("h")) || (["km", "mile"].contains(first.name) || first.base == ["mile": 1]) ? Measure("h") : times.first ?? Measure("s")
            if first.name == "m", times.allSatisfy({ $0 != Measure("h") }) { time = Measure("s") }
        }
        guard lengths.allSatisfy({ $0.isLike(way) }), times.allSatisfy({ $0.isLike(time) }) else { return nil }
        var steps: [Step] = [], ways: [String] = [], hours: [String] = [], farTexts: [String] = [], timeTexts: [String] = []
        let needsWay = target.name != "time", needsTime = target.name != "distance"
        for (place, stage) in stages.enumerated() {
            let part = "part \(place + 1)"
            if stage.isStop {
                let long = stage.time!.size(in: time)
                hours.append(Science.typed(long)); timeTexts.append(Science.typed(long))
                if let how = Science.how(stage.time!, into: time) { steps.append(Step("Count the stop as time too", "\(stage.time!.joined ?? stage.time!.shown) is \(fraction(stage.time!, time)) \(time.name).").hinted(nil, "Change it to the same unit as the rest. " + how)) }
                continue
            }
            let far = stage.way.map { Science.typed($0.size(in: way)) }, pace = stage.pace.map { Science.typed($0.value) }
            // (45 minutes is 45/60 of an hour, exactly.)
            let long = stage.time.map { exact($0, time) }
            if let far { ways.append(far); farTexts.append(far) } else if let pace, let long {
                ways.append("\(pace)*\(long)")
                guard let expr = Parser.expression("\(pace)*\(long)"), let size = expr.evaluate() else { return nil }
                farTexts.append(Science.typed(size))
                if needsWay { steps.append(Step("Find the distance for \(part)", "Use distance = speed × time.", [MathLine(expr, Science.plain(size), suffix: way.name)])) }
            } else { return nil }
            if let long { hours.append(long); timeTexts.append(Science.typed(stage.time!.size(in: time)))
                if needsTime, let how = Science.how(stage.time!, into: time) { steps.append(Step("Change the time for \(part)", "\(stage.time!.joined ?? stage.time!.shown) is \(fraction(stage.time!, time)) \(time.name).").hinted(nil, how)) }
            } else if let pace, let far {
                hours.append("\(far)/\(pace)")
                guard let expr = Parser.expression("\(far)/\(pace)"), let size = expr.evaluate() else { return nil }
                timeTexts.append(Science.typed(size))
                if needsTime { steps.append(Step("Find the time for \(part)", "Use time = distance ÷ speed.", [MathLine(expr, Science.plain(size), suffix: time.name)])) }
            } else { return nil }
        }
        let allWay = ways.joined(separator: "+"), allTime = hours.joined(separator: "+")
        func total(_ title: String, _ how: String, _ sum: String, _ shown: [String], _ unit: Measure) {
            guard let expr = Parser.expression(shown.joined(separator: "+")), let size = Parser.expression(sum)?.evaluate() else { return }
            steps.append(Step(title, how, [MathLine(expr, Science.plain(size), suffix: unit.name)]))
        }
        switch target.name {
        case "speed":
            guard ["average", "mean", "overall", "total average", "overall average"].contains(target.which) || target.which.contains("average") else { return nil }
            total("Add up all the distances", "The average speed is for the whole journey, so you need the total distance.", allWay, farTexts, way)
            total("Add up all the times", "You need the total time as well.", allTime, timeTexts, time)
            return Science.finished(Working(formula: "average speed = total distance ÷ total time", why: "Not the average of the speeds: use", sum: "(\(allWay))/(\(allTime))", unit: Self.speed(way, time), before: steps), name: "Average speed", form: reading.form, wanted: reading.wanted, small: reading.small)
        case "time":
            return Science.finished(Working(formula: "total time = the times added together", why: "Use", sum: allTime, unit: time, before: steps), name: "Total time", form: reading.form, wanted: reading.wanted, small: reading.small)
        case "distance":
            return Science.finished(Working(formula: "total distance = the distances added together", why: "Use", sum: allWay, unit: way, before: steps), name: "Total distance", form: reading.form, wanted: reading.wanted, small: reading.small)
        default: return nil
        }
    }

    /// A time as a sum in another unit: 45 min is 45/60 h.
    private static func exact(_ amount: ScienceReading.Amount, _ unit: Measure) -> String {
        guard let measure = amount.measure, measure != unit else { return Science.typed(amount.value) }
        let ratio = unit.size / measure.size
        return ratio > 1 ? "\(Science.typed(amount.value))/\(Science.typed(ratio))" : "\(Science.typed(amount.value))*\(Science.typed(1 / ratio))"
    }

    private static func fraction(_ amount: ScienceReading.Amount, _ unit: Measure) -> String {
        guard let measure = amount.measure else { return amount.written }
        let ratio = unit.size / measure.size, size = Science.shown(ScienceReading.tidy(Double(String(format: "%.6g", amount.size(in: unit))) ?? 0))
        return ratio > 1 ? "\(amount.written) ÷ \(Science.shown(ratio)) = \(size)" : size
    }

    // MARK: People and area

    /// "The population density of a town is 250 people per km². Its area is 40 km². Work out the population."
    private static func population(_ input: String) -> Problem? {
        let text = input.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: #"(?<=\d)[, ](?=\d{3}(?!\d))"#, with: "", options: .regularExpression)
        let area = #"(?:km²|km\^2|km2|square kilomet(?:re|er)s?|sq\.? km|square miles?)"#
        var rest = text, told: [String: Double] = [:], unit = ""
        /// "48000", "5 million" and "6.7 × 10⁷".
        func count(_ words: String) -> Double? {
            let isMillions = words.lowercased().contains("million")
            guard let size = Quantities.amount(words.replacingOccurrences(of: #"(?i) ?million"#, with: "", options: .regularExpression))?.value, size > 0 else { return nil }
            return isMillions ? size * 1_000_000 : size
        }
        func take(_ name: String, _ pattern: String) -> Bool {
            guard let found = ScienceReading.matches(pattern, rest).first else { return true }
            guard let size = count(found[1]) else { return false }
            told[name] = size
            let mine = ScienceReading.has("mile", found[0]) ? "miles" : "km"
            if name != "people" { guard unit.isEmpty || unit == mine else { return false }; unit = mine }
            rest = rest.replacingOccurrences(of: found[0], with: " ")
            return true
        }
        let number = #"(?<![\d.])(\d+(?:\.\d+)?(?: ?million|(?: ?[×x] ?10(?:\^\d|[⁰¹²³⁴⁵⁶⁷⁸⁹]+)))?)"#
        guard !ScienceReading.has(#"\bbillion\b|\bthousand\b|\bper cent\b|%|\bincreas|\bdecreas|\bmore\b|\bless\b|\bcompar|\bwhich\b"#, text), take("density", "\(number) (?:people|persons?|inhabitants) ?(?:per|/) ?\(area)"), take("area", "\(number) ?\(area)"),
              take("people", "\(number) (?:people|inhabitants|residents)\\b") else { return nil }
        if told["people"] == nil, let found = ScienceReading.matches("\\bpopulation (?:of [A-Za-z ]+ )?(?:is|was|of) \(number)(?![\\d.]*\\d)", rest).first, let size = count(found[1]) { told["people"] = size; rest = rest.replacingOccurrences(of: found[0], with: " population ") }
        // How it's to be rounded aside, there are no other numbers.
        let form = text.lowercased()
        let left = rest.replacingOccurrences(of: #"to \d (?:significant figures?|s\.?f\.?|decimal places?|d\.?p\.?)|\[\d marks?\]|\(\d\)|^\s*\d{1,2}[.)]\s"#, with: " ", options: .regularExpression)
        guard told.count == 2, !left.contains(where: \.isNumber), let ask = ScienceReading.matches(#"\b(?:work out|calculate|find|what is|estimate) (?:the |its )?(population density|population|area|number of people)\b"#, rest).last?[1].lowercased() else { return nil }
        let square = unit == "miles" ? "square miles" : "km²"
        let (sum, formula, suffix): (String, String, String)
        switch ask {
        case "population density": guard let p = told["people"], let a = told["area"] else { return nil }; (sum, formula, suffix) = ("\(Science.typed(p))/\(Science.typed(a))", "population density = population ÷ area", "people per \(unit == "miles" ? "square mile" : "km²")")
        case "area": guard let p = told["people"], let d = told["density"] else { return nil }; (sum, formula, suffix) = ("\(Science.typed(p))/\(Science.typed(d))", "area = population ÷ population density", square)
        default: guard let d = told["density"], let a = told["area"] else { return nil }; (sum, formula, suffix) = ("\(Science.typed(d))*\(Science.typed(a))", "population = population density × area", "people")
        }
        return Science.finished(Working(formula: formula, why: "Use", sum: sum, unit: nil, isSettled: true, sign: suffix), name: ask, form: form, wanted: nil, small: form)
    }

    // MARK: Mixtures

    /// "150 cm³ of liquid A with density 1.2 g/cm³ is mixed with 50 cm³ of liquid B with density 0.8 g/cm³. Work out the density of the mixture."
    private static func mixture(_ input: String) -> Problem? {
        guard ScienceReading.has(#"\bmix|\balloy\b|\bcombin|\bmelted\b|\btogether\b|\bto make\b|\bmade (?:from|by|of|with|using)\b|\badded\b"#, input), let reading = ScienceReading.read(input), let target = reading.target, ["density", "mass"].contains(target.name),
              reading.amounts.count == 4, reading.amounts.allSatisfy({ ["mass", "volume", "density"].contains($0.kind) && $0.value > 0 }) else { return nil }
        guard target.name != "mass" || target.which == "total" || ScienceReading.has(#"\bmixture\b|\balloy\b|\bliquid c\b"#, reading.ask),
              !ScienceReading.has(#"\beach\b|\bper cent\b|\btwice\b|\bhalf\b|\bequal|\bremaining\b|\bsame\b|\brest\b|\bevaporat|\bremoved\b|\bmore\b|\bless\b|\bcost"#, reading.small) else { return nil }
        // (The mixture's own density told: then it's one of the parts that's wanted.)
        guard !reading.amounts.contains(where: { ScienceReading.has(#"\b(?:mixture|alloy|new liquid|new metal|result)(?: now| which| that)? (?:(?:has|with|having|is|weighs) (?:a |an )?(?:total )?(?:mass |volume |density )?(?:of |is )?|of (?:mass|volume|density) (?:of )?)$|\b(?:mass|volume|density) of (?:the |this )?(?:final |new |resulting )?(?:mixture|alloy|liquid|metal) (?:is|was|of|=) $"#, $0.before) }) else { return nil }
        // Which substance each amount is of: the one named with it.
        let kind = #"(?:liquid|metal|fluid|substance|solution|material|solid|gas|type|bottle|block)"#
        func label(_ amount: ScienceReading.Amount) -> String? {
            let after = #"^ of (?:(?:the|some|pure|a) )?(?:\#(kind) )?([a-z]+)\b"#
            if let found = ScienceReading.matches(after, amount.after).first, !["mass", "volume", "density"].contains(found[1]), found[1] != "a" || ScienceReading.has(#"^ of (?:the )?\#(kind) a\b"#, amount.after) { return found[1] }
            // "90 g copper", and "tin 7.3 g/cm³".
            let plain: Set<String> = ["is", "are", "and", "with", "was", "has", "in", "to", "mixed", "or", "a", "the", "from", "it", "added", "together", "liquid", "metal"]
            if amount.kind != "density", let found = ScienceReading.matches(#"^ ([a-z]{3,})\b"#, amount.after).first, !plain.contains(found[1]) { return found[1] }
            if amount.kind == "density", let found = ScienceReading.matches(#"^,? ?(?:and )?([a-z]{3,})(?: is)? $"#, amount.before).first, !plain.contains(found[1]) { return found[1] }
            for pattern in [#"\bdensity of (?:the )?(?:\#(kind) )?([a-z]+)\b[^.]*$"#, #"\b(?:\#(kind) )?([a-z]+) (?:has|have|having|with) (?:a )?(?:mass|volume|density)\b[^.]*$"#, #"\bof (?:\#(kind) )?([a-z]+) (?:with|of|\(?density)[^.]*$"#] {
                if let found = ScienceReading.matches(pattern, amount.before).last, found[1] != "it", found[1] != "the" { return found[1] }
            }
            return nil
        }
        var labels = reading.amounts.map(label)
        // One after the other: a substance's two amounts together.
        let isPaired = reading.amounts[0].kind != reading.amounts[1].kind && reading.amounts[2].kind != reading.amounts[3].kind && Set([reading.amounts[0].kind, reading.amounts[1].kind]) != []
        for place in 0..<4 where labels[place] == nil {
            guard isPaired else { return nil }
            labels[place] = labels[place ^ 1] ?? "\(place / 2)"
        }
        let names = labels.compactMap { $0 }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        guard names.count == 2, names.allSatisfy({ name in labels.filter { $0 == name }.count == 2 }) else { return nil }
        guard target.name == "mass" || !names.contains(where: { ScienceReading.has("\\bdensity of (?:the )?(?:\(kind) )?\($0)\\b", reading.ask) }) else { return nil }
        let units = Dictionary(grouping: reading.amounts, by: \.kind)
        guard units.values.allSatisfy({ Set($0.map { $0.measure?.name }).count == 1 }) else { return nil }
        let density = units["density"]?.first?.measure
        let mass = units["mass"]?.first?.measure ?? density.flatMap { $0.parts.first { $0.power == 1 }.map { Measure($0.symbol) } }, volume = units["volume"]?.first?.measure ?? density.flatMap { $0.parts.first { $0.power == -3 }.map { Measure($0.symbol, 3) } }
        guard let mass, let volume, density == nil || density == Measure(mass.parts + volume.parts.map { .init(symbol: $0.symbol, power: -$0.power) }) || density!.name == mass.name + "/" + volume.name else { return nil }
        var steps: [Step] = [], masses: [String] = [], volumes: [String] = [], massTexts: [String] = [], volumeTexts: [String] = []
        for name in names {
            let own = zip(reading.amounts, labels).filter { $0.1 == name }.map(\.0)
            let m = own.first { $0.kind == "mass" }, v = own.first { $0.kind == "volume" }, d = own.first { $0.kind == "density" }
            let title = name.count == 1 && name.first!.isLetter ? name.uppercased() : name.first!.isNumber ? "part \(name == names[0] ? 1 : 2)" : name
            func num(_ amount: ScienceReading.Amount) -> String { Science.typed(amount.value) }
            if let m { masses.append(num(m)); massTexts.append(num(m)) } else if let v, let d, let expr = Parser.expression("\(num(d))*\(num(v))"), let size = expr.evaluate() {
                masses.append("\(num(d))*\(num(v))"); massTexts.append(Science.typed(size))
                steps.append(Step("Find the mass of \(title)", "Use mass = density × volume.", [MathLine(expr, Science.plain(size), suffix: mass.name)]))
            } else { return nil }
            if let v { volumes.append(num(v)); volumeTexts.append(num(v)) } else if let m, let d, let expr = Parser.expression("\(num(m))/\(num(d))"), let size = expr.evaluate() {
                volumes.append("\(num(m))/\(num(d))"); volumeTexts.append(Science.typed(size))
                if target.name == "density" { steps.append(Step("Find the volume of \(title)", "Use volume = mass ÷ density.", [MathLine(expr, Science.plain(size), suffix: volume.name)])) }
            } else { return nil }
        }
        let allMass = masses.joined(separator: "+"), allVolume = volumes.joined(separator: "+")
        if target.name == "mass" {
            return Science.finished(Working(formula: "total mass = the masses added together", why: "Use", sum: allMass, unit: mass, before: steps), name: "Total mass", form: reading.form, wanted: reading.wanted, small: reading.small)
        }
        for (title, how, sum, shown, unit) in [("Add the masses", "The density is for the whole mixture, so you need its total mass.", allMass, massTexts, mass), ("Add the volumes", "You need the total volume as well.", allVolume, volumeTexts, volume)] {
            guard let expr = Parser.expression(shown.joined(separator: "+")), let size = Parser.expression(sum)?.evaluate() else { return nil }
            steps.append(Step(title, how, [MathLine(expr, Science.plain(size), suffix: unit.name)]))
        }
        return Science.finished(Working(formula: "density of the mixture = total mass ÷ total volume", why: "Use", sum: "(\(allMass))/(\(allVolume))", unit: Measure(mass.parts + volume.parts.map { .init(symbol: $0.symbol, power: -$0.power) }), before: steps), name: "Density of the mixture", form: reading.form, wanted: reading.wanted, small: reading.small)
    }
}

/// Questions in two steps, where one amount has to be found on the way to another.
extension Science.Question {
    func twoStep() -> Science.Working? {
        for solver in [falling, landing, thrownUp, changingSpeed, wasted, thinking, energyGained, flow, solid, balanced, opposed, fallen, laps, counted, heated, hung, sameSpeed, sameStuff, emptied, pushed, daily, pressed, periodic, stretched, recoiling, timed, deepened] { if let working = solver() { return working } }
        return nil
    }

    /// "Pushes with a force of 45 N for 12 m in 15 s": the work done is the same however long it takes.
    private func timed() -> Science.Working? {
        guard name == "work done", which.isEmpty, isMoved, isPlain(), ["force,length,time", "force,length,mass", "force,length,mass,time"].contains(kinds.joined(separator: ",")), let push = one("force"), let way = one("length"), has(#"\bpush|\bpull|\bdrag|\btow"#), !has(#"\blift|\brais|\bupwards?\b|\bheight\b|\bhigh\b|\bweigh|\bramp\b|\bspring\b|\bpivot|\bfriction"#) else { return nil }
        var changes: [String] = []
        let extra = ["time": "time", "mass": "mass"].filter { !all($0.key).isEmpty }.values.sorted().joined(separator: " and the ")
        return .init(formula: "work done = force × distance", why: "The \(extra) \(extra.contains(" ") ? "make" : "makes") no difference to the work done. Use", sum: "\(num(push, "N", &changes))*\(num(way, "m", &changes))", unit: Measure("J"), changes: changes)
    }

    /// The pressure under water with the air pressing down on it as well.
    private func deepened() -> Science.Working? {
        let pressures = all("pressure")
        guard name == "pressure", pressures.count == 1, let air = pressures.first, ScienceReading.has(#"\batmospheric\b|\bsurface\b|\bair pressure\b"#, air.before + air.after), which.contains("total") || ScienceReading.has(#"\btotal\b"#, reading.ask), kinds == ["acceleration", "density", "length", "pressure"], isPlain(but: #"\btotal\b"#), let density = one("density"), let depth = one("length"), let field = one("acceleration"), let unit = air.measure else { return nil }
        var changes: [String] = []
        let ρ = num(density, "kg/m³", &changes), h = num(depth, "m", &changes), pascal = Measure("Pa")
        guard let expr = Parser.expression("\(h)*\(ρ)*\(Science.typed(field.value))"), let water = expr.evaluate() else { return nil }
        // (The liquid's pressure into the unit the air's is told in, and the total's wanted in.)
        let own = ScienceReading.tidy(water * pascal.size / unit.size), give = unit == pascal ? [] : [Step("Give it in \(unit.name)", "\(Science.shown(ScienceReading.tidy(water))) Pa is \(Science.shown(own)) \(unit.name).").hinted(nil, Science.turning(pascal, into: unit))]
        return .init(formula: "total pressure = pressure at the surface + pressure of the liquid", why: "The air presses down on the liquid too. Use", sum: "\(Science.typed(air.value))+\(Science.typed(own))", unit: unit,
                     before: Science.unitSteps(changes) + [Step("Find the pressure of the liquid", "Use pressure = depth × density × gravitational field strength.", [MathLine(expr, Science.plain(ScienceReading.tidy(water)), suffix: "Pa")])] + give)
    }

    private func num(_ amount: Science.Amount, _ unit: String, _ changes: inout [String]) -> String { Science.typed(size(amount, in: Science.Question.measure(unit)!, &changes)) }

    /// Something dropped: all its potential energy becomes kinetic, whatever its mass.
    private func falling() -> Science.Working? {
        guard name == "speed", has(#"\bfalls?\b|\bdropped\b|\bfalling\b|\bdrops\b|\bfell\b"#), has(#"\b(?:hits?|reach(?:es)?|strikes?|lands?|just before)\b"#), isPlain(but: #"\blost\b|\bloses?\b"#), !has(#"\bbounce|\brebound|\bthrown\b|\bprojected\b|\binitial"#),
              all("length").count == 1, all("mass").count <= 1, all("acceleration").count == 1, amounts.count == 2 + all("mass").count, all("mass").count == 1 else { return nil }
        var changes: [String] = []
        let height = num(all("length")[0], "m", &changes), field = num(all("acceleration")[0], "N/kg", &changes)
        return .init(formula: "speed = √(2 × gravitational field strength × height), from mgh = ½mv²", why: "All the potential energy becomes kinetic energy, and the mass cancels. Use", sum: "√(2*\(field)*\(height))", unit: Science.Question.measure("m/s"), changes: changes)
    }

    /// The kinetic energy of something as it lands: what its potential energy was.
    private func landing() -> Science.Working? {
        guard name == "kinetic energy", has(#"\bfalls?\b|\bdropped\b|\bfalling\b|\bdrops\b|\bfell\b"#), ScienceReading.has(#"\b(?:hits?|reach(?:es)?|strikes?|lands?|just before|at the bottom|as it)\b"#, reading.ask), isPlain(), !has(#"\bbounce|\brebound|\bthrown\b|\bprojected\b|\binitial"#), kinds == ["acceleration", "length", "mass"] else { return nil }
        var changes: [String] = []
        return .init(formula: "kinetic energy gained = potential energy lost = mass × gravitational field strength × height", why: "All the potential energy becomes kinetic energy. Use", sum: "\(num(all("mass")[0], "kg", &changes))*\(num(all("acceleration")[0], "N/kg", &changes))*\(num(all("length")[0], "m", &changes))", unit: Measure("J"), changes: changes)
    }

    /// Something thrown up: all its kinetic energy becomes potential.
    private func thrownUp() -> Science.Working? {
        guard name == "height", has(#"\b(?:thrown|projected|fired|launched|kicked|hit)\b"#), has(#"\bup(?:wards?)?\b"#), isPlain(), !has(#"\bangle\b|\bfrom a height\b|\babove the ground\b|\bcliff\b|\btower\b|\bbuilding\b"#), all("speed").count == 1, all("acceleration").count == 1, all("mass").count <= 1, amounts.count == 2 + all("mass").count else { return nil }
        var changes: [String] = []
        let speed = num(all("speed")[0], "m/s", &changes), field = num(all("acceleration")[0], "N/kg", &changes)
        return .init(formula: "height = speed² ÷ (2 × gravitational field strength), from ½mv² = mgh", why: "At the top all the kinetic energy has become potential energy. Use", sum: "\(speed)^2/(2*\(field))", unit: Measure("m"), changes: changes)
    }

    /// Water from a tap: a volume in a time.
    private func flow() -> Science.Working? {
        let isRate = { (a: Science.Amount) in a.measure?.base == ["m": 3, "s": -1] }
        let volume = all("volume"), time = all("time"), rate = amounts.filter(isRate)
        guard amounts.count == 2, isPlain(), has(#"\bflow|\bfill|\bempt|\bpump|\bpour|\bdrain|\btap\b|\bleak|\bpipe\b"#), !has(#"\bfull\b|\balready\b|\bpercent|\btaps\b|\bpumps\b(?! (?:water|out|oil))|\bdepth\b|\bradius\b|\bboth\b"#) else { return nil }
        if name == "rate", let volume = volume.first, let time = time.first, let over = volume.measure, let under = time.measure {
            return .init(formula: "rate of flow = volume ÷ time", why: "Use", sum: "\(Science.typed(volume.value))/\(Science.typed(time.value))", unit: Measure(over.parts + under.parts.map { .init(symbol: $0.symbol, power: -$0.power) }))
        }
        guard let rate = rate.first, let measure = rate.measure, let under = measure.parts.first(where: { $0.power < 0 }) else { return nil }
        let over = Measure(measure.parts.filter { $0.power > 0 }), clock = Measure(under.symbol)
        var changes: [String] = []
        if name == "time", let volume = volume.first { return .init(formula: "time = volume ÷ rate of flow", why: "Use", sum: "\(Science.typed(size(volume, in: over, &changes)))/\(Science.typed(rate.value))", unit: clock, changes: changes) }
        if name == "volume", let time = time.first { return .init(formula: "volume = rate of flow × time", why: "Use", sum: "\(Science.typed(rate.value))*\(Science.typed(size(time, in: clock, &changes)))", unit: over, changes: changes) }
        return nil
    }

    /// The mass or density of a cylinder, a ball or a prism, whose volume is worked out first.
    private func solid() -> Science.Working? {
        let isMass = name == "mass"
        guard name == "density" || isMass, isPlain(), all(isMass ? "density" : "mass").count == 1, all("length").count + all("area").count + 1 == amounts.count, !has(#"\bhollow\b|\bpipe\b|\btube\b|\bmade (?:from|of|up of) (?:a|two|three)\b|\bcone\b|\bhemi|\binside\b|\bouter\b|\binner\b|\bpyramid\b|\bfull\b|\bhole\b|\bmelted\b|\bper (?:metre|cm)\b|\bcircumference\b"#) else { return nil }
        let told = all(isMass ? "density" : "mass")[0], lengths = all("length")
        // In centimetres and grams, or metres and kilograms, whichever goes with what's told.
        let volume: Measure
        if isMass { guard let under = told.measure?.parts.first(where: { $0.power == -3 }) else { return nil }; volume = Measure(under.symbol) } else { guard let first = lengths.first?.measure else { return nil }; volume = first }
        guard ["cm", "m", "mm"].contains(volume.name) else { return nil }
        var changes: [String] = []
        func length(_ pattern: String) -> String? {
            let found = lengths.filter { ScienceReading.has("\\b(?:\(pattern))\\b[^.\\d]*$", $0.before) || ScienceReading.has("^ (?:\(pattern))\\b", $0.after) }
            return found.count == 1 ? Science.typed(size(found[0], in: volume, &changes)) : nil
        }
        func radius() -> String? { if let r = length("radius") { return length("diameter") == nil ? r : nil }; return length("diameter").map { "(\($0)/2)" } }
        var sum = "", formula = ""
        if has(#"\bcylind|\bcircular (?:rod|disc|base)\b"#) {
            guard lengths.count == 2, let r = radius(), let h = length("height|length|long|high|thickness|thick|tall") else { return nil }
            sum = "π*\(r)^2*\(h)"; formula = "volume of a cylinder = π × radius² × height"
        } else if has(#"\bsphere|\bspherical\b|\bball\b"#) {
            guard lengths.count == 1, let r = radius() else { return nil }
            sum = "4/3*π*\(r)^3"; formula = "volume of a sphere = 4/3 × π × radius³"
        } else if has(#"\bprism\b|\bcross[- ]section"#), let area = one("area"), lengths.count == 1, let h = length("height|length|long|high|thick|deep") {
            sum = "\(Science.typed(size(area, in: Measure(volume.name, 2), &changes)))*\(h)"; formula = "volume of a prism = area of cross-section × length"
        } else { return nil }
        guard let expr = Parser.expression(sum), let much = expr.evaluate(), much > 0 else { return nil }
        let cubic = Measure(volume.name, 3), first = Step("Find the volume", "Use \(formula).", [MathLine(expr, Science.plain(ScienceReading.tidy(much)), suffix: cubic.name)])
        let lead = Science.unitSteps(changes) + [first]
        if isMass { guard let top = told.measure?.parts.first(where: { $0.power == 1 }) else { return nil }; return .init(formula: "mass = density × volume", why: "Then use", sum: "\(Science.typed(told.value))*\(sum)", unit: Measure(top.symbol), before: lead) }
        guard let own = told.measure else { return nil }
        // (Kilograms go with metres, and grams with centimetres.)
        let top = volume.name == "cm" ? Measure("g") : volume.name == "m" ? Measure("kg") : own
        let weight = size(told, in: top, &changes)
        return .init(formula: "density = mass ÷ volume", why: "Then use", sum: "\(Science.typed(weight))/(\(sum))", unit: Measure(top.parts + [.init(symbol: volume.name, power: -3)]), before: Science.unitSteps(changes) + [first])
    }

    /// A beam that balances: the moments on the two sides are the same.
    private func balanced() -> Science.Working? {
        guard has(#"\bbalanc|\bequilibrium\b"#), has(#"\bpivot|\bseesaw\b|\bsee-saw\b"#), amounts.count == 3, isPlain(but: #"\bother side\b|\banother\b|\bother\b"#), !has(#"\bmass of the beam\b|\buniform\b|\bsame side\b|\bcentre of mass\b"#) else { return nil }
        let forces = all("force"), lengths = all("length")
        var changes: [String] = []
        // Which force goes with which distance: the two told next to each other first.
        guard forces.count + lengths.count == 3, amounts[0].kind != amounts[1].kind else { return nil }
        let force = amounts[0].kind == "force" ? amounts[0] : amounts[1], way = amounts[0].kind == "length" ? amounts[0] : amounts[1], other = amounts[2]
        guard let unit = way.measure, let push = force.measure else { return nil }
        let moment = ScienceReading.tidy(force.value * way.value)
        let known = Step("Find the moment on the side you know", "Use moment = force × distance from the pivot.", [MathLine(.symbol("\(Science.shown(force.value)) × \(Science.shown(way.value))"), Science.plain(moment), suffix: "\(push.name) \(unit.name)")])
        if other.kind == "length", ["force", "weight"].contains(name) {
            let far = size(other, in: unit, &changes)
            return .init(formula: "force = moment ÷ distance", why: "When it balances, the moment on the other side is the same. Use", sum: "\(Science.typed(moment))/\(Science.typed(far))", unit: push, before: Science.unitSteps(changes) + [known])
        }
        if other.kind == "force", name == "distance" {
            let load = size(other, in: push, &changes)
            return .init(formula: "distance = moment ÷ force", why: "When it balances, the moment on the other side is the same. Use", sum: "\(Science.typed(moment))/\(Science.typed(load))", unit: unit, before: Science.unitSteps(changes) + [known])
        }
        return nil
    }

    /// Two forces against each other, and what they do to a mass.
    private func opposed() -> Science.Working? {
        // ("Two forces of 20 N and 35 N": the two is only how many are told.)
        let amounts = amounts.filter { !($0.kind == "number" && $0.value == 2 && ScienceReading.has("^ (?:horizontal |vertical )?forces\\b", $0.after)) }
        guard has(#"\bopposite directions?\b"#), all("force").count == 2, all("mass").count == amounts.count - 2, isPlain(but: #"\bopposite directions?\b|\bresultant\b"#), let unit = all("force")[0].measure else { return nil }
        var changes: [String] = []
        let pair = all("force").map { size($0, in: name == "acceleration" ? Measure("N") : unit, &changes) }.sorted(by: >)
        guard pair[0] > pair[1] else { return nil }
        if name == "force", amounts.count == 2, which.contains("resultant") || ScienceReading.has(#"\b(?:resultant|net|overall)\b"#, reading.ask) { return .init(formula: "resultant force = bigger force − smaller force", why: "They act in opposite directions, so use", sum: "\(Science.typed(pair[0]))-\(Science.typed(pair[1]))", unit: unit, changes: changes) }
        guard name == "acceleration", amounts.count == 3 else { return nil }
        let mass = num(all("mass")[0], "kg", &changes), left = ScienceReading.tidy(pair[0] - pair[1])
        return .init(formula: "acceleration = resultant force ÷ mass", why: "Then use", sum: "\(Science.typed(left))/\(mass)", unit: Science.Question.measure("m/s²"),
                     before: Science.unitSteps(changes) + [Step("Find the resultant force", "They act in opposite directions, so take the smaller from the bigger.", [MathLine(.symbol("\(Science.shown(pair[0])) − \(Science.shown(pair[1]))"), Science.plain(left), suffix: "N")])])
    }

    /// The force that changes something's speed in a time.
    private func changingSpeed() -> Science.Working? {
        guard name == "force", all("mass").count == 1, all("time").count == 1, has(#"accelerat|decelerat|\bbrak|\bslows|\bspeeds up|\bspeed (?:changes|increases|decreases)|\bfrom rest\b|\bto rest\b|\bto a stop\b|\bbrought\b|\bstops\b|\bstopped\b"#),
              isPlain(but: #"\bincreases? (?:its|his|her|the) speed\b|\bbraking\b"#), !has(#"\bbounce|\brebound|\bopposite direction\b|\breaction time\b|\bthinking\b"#) else { return nil }
        let speeds = all("speed"), isRest = has(#"\bfrom rest\b|\bto rest\b|\bfrom (?:a )?stationary\b|\bto a (?:stop|standstill|halt)\b|\bstops\b|\bis stopped\b|\binitially (?:at rest|stationary)\b"#)
        guard amounts.count == 2 + speeds.count, speeds.count == 2 && !isRest || speeds.count == 1 && isRest else { return nil }
        var changes: [String] = []
        let mass = num(all("mass")[0], "kg", &changes), time = num(all("time")[0], "s", &changes)
        let sizes = speeds.map { size($0, in: Science.Question.measure("m/s")!, &changes) }.sorted(by: >), change = sizes[0] - (sizes.count > 1 ? sizes[1] : 0)
        guard change > 0, let expr = Parser.expression("(\(Science.typed(sizes[0]))-\(Science.typed(sizes.count > 1 ? sizes[1] : 0)))/\(time)"), let rate = expr.evaluate() else { return nil }
        let first = Step("Find the change in speed each second", "Use acceleration = change in speed ÷ time.", [MathLine(expr, Science.plain(rate), suffix: "m/s²")])
        return .init(formula: "force = mass × acceleration", why: "Then use", sum: "\(mass)*(\(Science.typed(sizes[0]))-\(Science.typed(sizes.count > 1 ? sizes[1] : 0)))/\(time)", unit: Measure("N"), before: Science.unitSteps(changes) + [first])
    }

    /// What isn't useful, from the efficiency.
    private func wasted() -> Science.Working? {
        guard ScienceReading.has(#"\bwast"#, reading.ask), has(#"\befficien"#), amounts.count == 2, let part = amounts.first(where: { $0.kind == "percent" || $0.kind == "number" }), let amount = amounts.first(where: { ["energy", "power"].contains($0.kind) }), let unit = amount.measure,
              ScienceReading.has(#"\befficien"#, part.before) || ScienceReading.has(#"^ efficien"#, part.after), isPlain(but: #"\befficien\w*|\buseful(?:ly)?\b|\btotal\b|\bwaste\w*|\bpercentage\b"#), ["energy", "power", "amount"].contains(name) || name == amount.kind else { return nil }
        let share = part.kind == "percent" ? part.value / 100 : part.value
        guard share > 0, share < 1 else { return nil }
        let isTotal = ScienceReading.has(#"\btotal\b|\binput\b|\bsuppl|\buses\b|\bused\b|\btakes in\b|\bgiven\b|\breceives\b|\btransfers\b"#, amount.before) || ScienceReading.has(#"^ (?:of )?(?:energy |power )?(?:is |are )?(?:supplied|input|in total)"#, amount.after)
        let isUseful = ScienceReading.has(#"\buseful|\boutput\b"#, amount.before) || ScienceReading.has(#"^ (?:of )?useful"#, amount.after)
        guard isTotal != isUseful else { return nil }
        let first = part.kind == "percent" ? [Step("Write the efficiency as a decimal", "\(part.written)% is \(Science.shown(share)).").hinted(nil, "Divide the percentage by 100.")] : []
        let left = Science.typed(ScienceReading.tidy(1 - share))
        if isTotal { return .init(formula: "wasted \(amount.kind) = (1 − efficiency) × total \(amount.kind) in", why: "Whatever isn't useful is wasted. Use", sum: "\(left)*\(Science.typed(amount.value))", unit: unit, before: first) }
        return .init(formula: "wasted \(amount.kind) = useful \(amount.kind) ÷ efficiency − useful \(amount.kind)", why: "Total in is useful out ÷ efficiency. Use", sum: "\(Science.typed(amount.value))/\(Science.typed(share))-\(Science.typed(amount.value))", unit: unit, before: first)
    }

    /// Thinking distance, and stopping distance from it.
    private func thinking() -> Science.Working? {
        guard name == "stopping distance", all("speed").count == 1, all("time").count == 1, has(#"\breact|\bthinking\b"#), isPlain(but: #"\btotal\b|\bbraking\b|\bthinking\b|\bstopping\b"#), !has(#"\bdecelerat|\baccelerat"#) else { return nil }
        guard let time = all("time").first, ScienceReading.has(#"\breact|\bthinking\b"#, time.before + time.after) else { return nil }
        var changes: [String] = []
        let speed = num(all("speed")[0], "m/s", &changes), reaction = num(time, "s", &changes)
        if ScienceReading.has(#"\bthinking distance\b"#, reading.ask) {
            guard amounts.count == 2 else { return nil }
            return .init(formula: "thinking distance = speed × reaction time", why: "Use", sum: "\(speed)*\(reaction)", unit: Measure("m"), changes: changes)
        }
        guard ScienceReading.has(#"\bstopping distance\b"#, reading.ask), amounts.count == 3, let braking = all("length").first, ScienceReading.has(#"\bbraking distance\b"#, braking.before + braking.after) else { return nil }
        return .init(formula: "stopping distance = speed × reaction time + braking distance", why: "The car keeps its speed while the driver reacts. Use", sum: "\(speed)*\(reaction)+\(num(braking, "m", &changes))", unit: Measure("m"), changes: changes)
    }

    /// The change in kinetic energy between two speeds.
    private func energyGained() -> Science.Working? {
        guard name == "kinetic energy", has(#"\b(?:change|increase|gain|decrease|loss|reduction) (?:in|of) (?:the |its |his |her )?kinetic energy\b|\bkinetic energy (?:gained|lost)\b"#), all("mass").count == 1, all("speed").count == 2, amounts.count == 3, isPlain(but: #"\blost\b|\bloss\b|\bgain\w*\b|\bincreases? \w+ speed\b"#), !has(#"\bbounce|\brebound"#) else { return nil }
        var changes: [String] = []
        let mass = num(all("mass")[0], "kg", &changes), sizes = all("speed").map { size($0, in: Science.Question.measure("m/s")!, &changes) }.sorted(by: >)
        return .init(formula: "change in kinetic energy = ½ × mass × (faster speed² − slower speed²)", why: "Use", sum: "0.5*\(mass)*(\(Science.typed(sizes[0]))^2-\(Science.typed(sizes[1]))^2)", unit: Measure("J"), changes: changes)
    }

    /// The potential energy something loses in a fall: as much as it had.
    private func fallen() -> Science.Working? {
        guard name == "gravitational potential energy", ScienceReading.has(#"\b(?:lost|loss|decrease|transferred)\b"#, reading.ask + " " + which), has(#"\bfalls?\b|\bdrops?\b|\bdropped\b|\bdives?\b|\bdescends?\b|\bjumps?\b|\bdown\b"#), isPlain(but: #"\blost\b|\bloss\b"#), kinds == ["acceleration", "length", "mass"], isHeight(all("length")[0]) else { return nil }
        var changes: [String] = []
        return .init(formula: "gravitational potential energy = mass × gravitational field strength × height", why: "Use", sum: "\(num(all("mass")[0], "kg", &changes))*\(num(all("acceleration")[0], "N/kg", &changes))*\(num(all("length")[0], "m", &changes))", unit: Measure("J"), changes: changes)
    }

    /// "8 laps of a 400 m track in 10 minutes"
    private func laps() -> Science.Working? {
        guard ["speed", "distance", "time"].contains(name), let count = one("number"), ScienceReading.has(#"^ (?:complete |full )?(?:laps|lengths|circuits)\b"#, count.after), let lap = one("length"), let unit = lap.measure, isPlain(but: #"\blaps\b"#), !has(#"\bfirst\b|\blast\b|\bmore\b|\bradius\b|\bdiameter\b|\bcircular\b|\bwide\b|\bby\b"#),
              ScienceReading.has(#"\b(?:track|pool|lap|circuit|length|course|field)\b"#, lap.before + lap.after) else { return nil }
        var changes: [String] = []
        let whole = ScienceReading.tidy(count.value * lap.value)
        let first = Step("Find the whole distance", "There are \(Science.shown(count.value)) of them, each \(lap.shown).", [MathLine(.symbol("\(Science.shown(count.value)) × \(Science.shown(lap.value))"), Science.plain(whole), suffix: unit.name)])
        if name == "distance", amounts.count == 2 { return .init(formula: "distance = number of laps × length of one", why: "Use", sum: "\(Science.typed(count.value))*\(Science.typed(lap.value))", unit: unit) }
        guard amounts.count == 3 else { return nil }
        if name == "speed", let time = one("time"), let clock = time.measure {
            // In metres a second unless the times are in hours.
            let isHours = clock == Measure("h"), top = isHours ? Measure("km") : Measure("m"), under = isHours ? Measure("h") : Measure("s")
            return .init(formula: "average speed = distance ÷ time", why: "Use", sum: "\(Science.typed(ScienceReading.tidy(whole * unit.size / top.size)))/\(Science.typed(size(time, in: under, &changes)))", unit: Measure(top.parts + [.init(symbol: under.name, power: -1)]), changes: changes, before: [first])
        }
        if name == "time", let pace = one("speed") {
            return .init(formula: "time = distance ÷ speed", why: "Use", sum: "\(Science.typed(ScienceReading.tidy(whole * unit.size)))/\(num(pace, "m/s", &changes))", unit: Measure("s"), changes: changes, before: [first])
        }
        return nil
    }

    /// "12 waves pass a point in 4 s": the frequency, and the speed from it. Or the frequency from how far a wave goes in a time.
    private func counted() -> Science.Working? {
        guard has(#"\bwaves?\b|\bripples?\b|\bvibrat|\boscillat|\bswings?\b"#), isPlain(), let time = one("time") else { return nil }
        var changes: [String] = []
        let long = num(time, "s", &changes)
        if let count = one("number"), ScienceReading.has(#"^ (?:complete |full |water |sound )?(?:waves?|ripples?|vibrations?|oscillations?|swings?|cycles)\b"#, count.after) || (ScienceReading.has(#"^ times\b"#, count.after) && ScienceReading.has(#"\b(?:vibrates|oscillates|swings) $"#, count.before)) {
            if name == "frequency", amounts.count == 2 { return .init(formula: "frequency = number of waves ÷ time", why: "Frequency is how many there are each second. Use", sum: "\(Science.typed(count.value))/\(long)", unit: Measure("Hz"), changes: changes) }
            if name == "period", amounts.count == 2 { return .init(formula: "period = time ÷ number of waves", why: "The period is the time for one. Use", sum: "\(long)/\(Science.typed(count.value))", unit: Measure("s"), changes: changes) }
            guard name == "speed", amounts.count == 3, let length = one("length"), ScienceReading.has(#"\bwavelength\b"#, length.before + length.after), let expr = Parser.expression("\(Science.typed(count.value))/\(long)"), let often = expr.evaluate() else { return nil }
            return .init(formula: "wave speed = frequency × wavelength", why: "Then use", sum: "\(Science.typed(count.value))/\(long)*\(num(length, "m", &changes))", unit: Science.Question.measure("m/s"), before: Science.unitSteps(changes) + [Step("Find the frequency", "How many waves there are each second.", [MathLine(expr, Science.plain(ScienceReading.tidy(often)), suffix: "Hz")])])
        }
        let lengths = all("length")
        guard name == "frequency", amounts.count == 3, lengths.count == 2, !has(#"\becho|\breflect"#) else { return nil }
        let isWave = lengths.map { ScienceReading.has(#"\bwavelength\b[^.]*$"#, $0.before) }
        guard isWave[0] != isWave[1] else { return nil }
        let wave = num(lengths[isWave[0] ? 0 : 1], "m", &changes), far = num(lengths[isWave[0] ? 1 : 0], "m", &changes)
        guard let expr = Parser.expression("\(far)/\(long)"), let pace = expr.evaluate() else { return nil }
        return .init(formula: "frequency = wave speed ÷ wavelength", why: "Then use", sum: "\(far)/\(long)/\(wave)", unit: Measure("Hz"), before: Science.unitSteps(changes) + [Step("Find the wave speed", "Use speed = distance ÷ time.", [MathLine(expr, Science.plain(ScienceReading.tidy(pace)), suffix: "m/s")])])
    }

    /// Something heated for a time by a heater of known power.
    private func heated() -> Science.Working? {
        guard name == "specific heat capacity", kinds == ["mass", "power", "temperature", "time"], has(#"\bheat"#), isPlain(), ScienceReading.has(#"\b(?:rises?|increases?|goes up|rise|increase|raised?|change)\b[^.]*\bby $|\b(?:rise|increase|change) (?:in temperature )?(?:of|is|was) $"#, all("temperature")[0].before) else { return nil }
        var changes: [String] = []
        let power = num(all("power")[0], "W", &changes), time = num(all("time")[0], "s", &changes), mass = num(all("mass")[0], "kg", &changes), rise = Science.typed(all("temperature")[0].value)
        guard let expr = Parser.expression("\(power)*\(time)"), let energy = expr.evaluate() else { return nil }
        return .init(formula: "specific heat capacity = energy ÷ (mass × temperature change)", why: "Then use", sum: "\(power)*\(time)/(\(mass)*\(rise))", unit: Science.Question.measure("J/kg °C"), before: Science.unitSteps(changes) + [Step("Find the energy supplied", "Use energy = power × time.", [MathLine(expr, Science.plain(energy), suffix: "J")])])
    }

    /// "A spring of length 12 cm stretches to 18 cm when a 3 N weight is hung on it."
    private func hung() -> Science.Working? {
        guard name == "spring constant" || name == "extension", has(#"\bspring\b"#), all("length").count == 2, isPlain(), amounts.count == (name == "extension" ? 2 : 3) || (name == "extension" && kinds == ["force", "length", "length"]) else { return nil }
        let lengths = all("length")
        guard ScienceReading.has(#"\b(?:length|long|unstretched|original|natural)\b"#, lengths[0].before + lengths[0].after), ScienceReading.has(#"\b(?:stretch(?:es|ed)?|extends?|extended|increases?|becomes?|to|new length)\b[^.]*\b(?:to|of|is|becomes) (?:a (?:new |total )?length of )?$"#, lengths[1].before), !ScienceReading.has(#"\bby $"#, lengths[1].before) else { return nil }
        var changes: [String] = []
        let a = size(lengths[0], in: Measure("m"), &changes), b = size(lengths[1], in: Measure("m"), &changes)
        guard b > a else { return nil }
        let more = ScienceReading.tidy(b - a), found = Step("Find the extension", "It's how much longer the spring gets.", [MathLine(.symbol("\(Science.shown(b)) − \(Science.shown(a))"), Science.plain(more), suffix: "m")])
        if name == "extension" {
            guard let unit = lengths[0].measure else { return nil }
            var none: [String] = []
            return .init(formula: "extension = stretched length − original length", why: "Use", sum: "\(Science.typed(size(lengths[1], in: unit, &none)))-\(Science.typed(lengths[0].value))", unit: unit)
        }
        guard let force = one("force") else { return nil }
        return .init(formula: "spring constant = force ÷ extension", why: "Then use", sum: "\(num(force, "N", &changes))/\(Science.typed(more))", unit: Science.Question.measure("N/m"), before: Science.unitSteps(changes) + [found])
    }

    /// "He walks 3 km in 45 minutes. How long would he take to walk 5 km at the same speed?"
    private func sameSpeed() -> Science.Working? {
        guard has(#"\b(?:same|this|that|constant|steady) (?:average |constant |steady )?(?:speed|pace|rate)\b"#), amounts.count == 3, isPlain(), all("length").count + all("time").count == 3, let known = [all("length"), all("time")].first(where: { $0.count == 1 })?.first, let unit = known.measure else { return nil }
        let pair = known.kind == "time" ? all("length") : all("time")
        // The two told together are the first two; the third is in the question itself.
        guard name == (known.kind == "time" ? "time" : "distance"), let own = pair[0].measure, amounts[2].place == pair[1].place, reading.ask.contains(pair[1].written.lowercased()), !reading.ask.contains(known.shown.lowercased()) else { return nil }
        var changes: [String] = []
        let first = size(pair[0], in: own, &changes), second = size(pair[1], in: own, &changes)
        guard first > 0 else { return nil }
        // Ten minutes reads better than 0.1666… of an hour.
        let result = known.value * second / first, minute = Measure("min")
        if unit == Measure("h"), abs(result * 100 - (result * 100).rounded()) > 1e-9, !ScienceReading.has(#"\bin hours\b"#, small) {
            let long = size(known, in: minute, &changes)
            return .init(formula: "\(Science.shown(long)) × \(Science.shown(second)) ÷ \(Science.shown(first))", why: "At the same speed, the time goes up with the distance:", sum: "\(Science.typed(long))*\(Science.typed(second))/\(Science.typed(first))", unit: minute, changes: changes)
        }
        return .init(formula: "\(known.shown) × \(Science.divided(second, pair[1]) ?? Science.shown(second)) ÷ \(Science.divided(first, pair[0]) ?? Science.shown(first))", why: "At the same speed, \(known.kind == "time" ? "the time goes up with the distance" : "the distance goes up with the time"):", sum: "\(Science.typed(known.value))*\(Science.typed(second))/\(Science.typed(first))", unit: unit, changes: changes)
    }

    /// "The mass of 20 cm³ of aluminium is 54 g. Work out the mass of 35 cm³ of aluminium."
    private func sameStuff() -> Science.Working? {
        guard amounts.count == 3, isPlain(), let known = name == "mass" ? one("mass") : name == "volume" ? one("volume") : nil, let unit = known.measure else { return nil }
        let pair = name == "mass" ? all("volume") : all("mass")
        guard pair.count == 2, amounts[2].place == pair[1].place, let own = pair[0].measure, reading.ask.contains(pair[1].written.lowercased()) else { return nil }
        // Of one substance: named the same both times, or said to be the same.
        let stuff = (pair + [known]).map { ScienceReading.matches(#"^ of (?:the |this |pure )?(?:same )?([a-z]+)"#, $0.after).first?[1] }
        guard let last = stuff[1], last == stuff[0] || last == stuff[2] || ScienceReading.has(#"^ of (?:the same|this|the) (?:metal|liquid|material|substance|wood|oil|alloy)\b"#, pair[1].after) else { return nil }
        var changes: [String] = []
        let first = size(pair[0], in: own, &changes), second = size(pair[1], in: own, &changes)
        guard first > 0 else { return nil }
        return .init(formula: "\(known.shown) × \(Science.shown(second)) ÷ \(Science.shown(first))", why: "The density is the same, so the mass and the volume go up together:", sum: "\(Science.typed(known.value))*\(Science.typed(second))/\(Science.typed(first))", unit: unit, changes: changes)
    }

    /// "A jug with 500 cm³ of oil has a mass of 750 g. The empty jug has a mass of 300 g. Work out the density of the oil."
    private func emptied() -> Science.Working? {
        let masses = all("mass")
        guard name == "density", masses.count == 2, amounts.count == 3, let space = one("volume"), let room = space.measure, let own = masses[0].measure, isPlain(but: #"\btotal\b"#), !has(#"\bhalf\b|\bpart(?:ly|ially)\b|\bstone\b|\bsinks?\b|\bdisplace|\boverflow"#) else { return nil }
        var isEmpty = masses.map { ScienceReading.has(#"\b(?:empty|on its own|by itself)\b[^.,;]*$"#, $0.before) || ScienceReading.has(#"^ (?:when (?:it is |it's )?)?empty\b"#, $0.after) }
        // "A beaker has a mass of 165 g. When 150 cm³ of a liquid is poured in, the total mass is 285 g."
        if isEmpty == [false, false], has(#"\bpour(?:s|ed)\b|\badd(?:s|ed)\b|\bfill(?:s|ed)\b|\bcontain"#) {
            let holder = #"(?:beaker|bottle|jug|flask|cylinder|container|cup|bucket|tank|jar|dish|tube|bowl)"#
            let isHolder = masses.map { ScienceReading.has("\\b\(holder) (?:has a mass of|has mass|weighs|is) $|\\bmass of (?:a |the |an )?(?:\\w+ )?\(holder) (?:is|was|=) $", $0.before) && isAlone($0) }, isAll = masses.map { ScienceReading.has(#"\b(?:total|combined|together|altogether|now|new)\b[^.;]*$"#, $0.before) || !isAlone($0) }
            if isHolder[0] != isHolder[1], isAll == isHolder.map({ !$0 }) { isEmpty = isHolder }
        }
        guard isEmpty[0] != isEmpty[1], !ScienceReading.has(#"\b(?:empty|glass|plastic|jug|bottle|beaker|cylinder|container|cup|bag|box|tank)$"#, reading.ask) else { return nil }
        let gram = Measure("g"), unit = room == Measure("cm", 3) ? gram : room == Measure("m", 3) ? Measure("kg") : own
        var changes: [String] = []
        let empty = size(masses[isEmpty[0] ? 0 : 1], in: unit, &changes), full = size(masses[isEmpty[0] ? 1 : 0], in: unit, &changes), volume = Science.typed(space.value)
        guard full > empty else { return nil }
        let held = ScienceReading.tidy(full - empty)
        return .init(formula: "density = mass ÷ volume", why: "Then use", sum: "\(Science.typed(held))/\(volume)", unit: Measure(unit.parts + room.parts.map { .init(symbol: $0.symbol, power: -$0.power) }),
                     before: Science.unitSteps(changes) + [Step("Find the mass of what's inside", "Take the empty mass from the full one.", [MathLine(.symbol("\(Science.shown(full)) − \(Science.shown(empty))"), Science.plain(held), suffix: unit.name)])])
    }

    /// "Its momentum changes from 4 kg m/s to 10 kg m/s in 3 s. Calculate the force.", and the change in momentum between two speeds.
    private func pushed() -> Science.Working? {
        guard has(#"\bmomentum\b"#), !has(#"\bbounce|\brebound|\bopposite\b|\bcollid|\bcollision\b|\bbackwards?\b|\bexplo"#), !amounts.contains(where: { $0.value < 0 }) else { return nil }
        var changes: [String] = []
        if name == "force", all("momentum").count == 2, let time = one("time"), amounts.count == 3, isPlain(), has(#"\bfrom [\d.]"#), let unit = all("momentum")[0].measure, unit == Science.Question.measure("kg m/s") {
            let sizes = all("momentum").map { size($0, in: unit, &changes) }.sorted(by: >)
            return .init(formula: "force = change in momentum ÷ time", why: "Use", sum: "(\(Science.typed(sizes[0]))-\(Science.typed(sizes[1])))/\(num(time, "s", &changes))", unit: Measure("N"), changes: changes)
        }
        guard name == "momentum", ScienceReading.has(#"\b(?:change|gain|increase|decrease|loss) (?:in|of)\b"#, reading.ask + " " + which + " in"), ScienceReading.has(#"\b(?:change|gain|increase|decrease|loss) (?:in|of) (?:the |its |his |her )?(?:\w+'s )?momentum\b"#, small), all("speed").count == 2, let mass = one("mass"), amounts.count == 3, isPlain(but: #"\bloss\b|\bgain\w*\b"#) else { return nil }
        let kilos = num(mass, "kg", &changes), sizes = all("speed").map { size($0, in: Science.Question.measure("m/s")!, &changes) }.sorted(by: >)
        return .init(formula: "change in momentum = mass × (faster speed − slower speed)", why: "Use", sum: "\(kilos)*(\(Science.typed(sizes[0]))-\(Science.typed(sizes[1])))", unit: Science.Question.measure("kg m/s"), changes: changes)
    }

    /// "A 150 W television is used for 4 hours a day. How many kWh does it use in 30 days?", and what that costs.
    private func daily() -> Science.Working? {
        let times = all("time"), prices = all("price"), hour = Measure("h"), day = Measure("days")
        guard ["energy", "cost"].contains(name), let power = one("power"), times.count == 2 || (times.count == 1 && has(#"\b(?:in|for|over|during) a week\b"#)), amounts.count == 1 + times.count + prices.count, isPlain(but: #"\b(?:each|every) day\b|\btotal\b"#), !has(#"\bweekdays?\b|\bschool days?\b|\bstandby\b"#) else { return nil }
        let everyDay = #"^ (?:a|per|each|every) day\b|^ daily\b"#
        guard let one = times.first(where: { ScienceReading.has(everyDay, $0.after) || ScienceReading.has(#"\b(?:each|every) day for (?:about )?$"#, $0.before) }), let long = one.measure, long == hour || long == Measure("min") else { return nil }
        let many = times.first { $0.place != one.place }
        if let many { guard !ScienceReading.has(everyDay, many.after), many.measure == day || many.measure == Measure("weeks") else { return nil } }
        var changes: [String] = []
        let kilowatts = num(power, "kW", &changes), hours = size(one, in: hour, &changes), days = many.map { size($0, in: day, &changes) } ?? 7
        guard hours <= 24 else { return nil }
        let energy = "\(kilowatts)*\(Science.typed(hours))*\(Science.typed(days))"
        if name == "energy" {
            guard prices.isEmpty, reading.wanted == nil || reading.wanted == Measure("kWh") else { return nil }
            return .init(formula: "energy in kWh = power in kW × hours each day × number of days", why: "Use", sum: energy, unit: Measure("kWh"), changes: changes)
        }
        guard prices.count == 1, let price = prices[0].measure, price.parts.contains(where: { $0.symbol == "kWh" }), let expr = Parser.expression(energy), let used = expr.evaluate() else { return nil }
        let isPence = price.parts.contains { $0.symbol == "p" }, units = Science.typed(ScienceReading.tidy(used)), before = Science.unitSteps(changes) + [Step("Find the energy used", "Use energy in kWh = power in kW × hours each day × number of days.", [MathLine(expr, Science.plain(ScienceReading.tidy(used)), suffix: "kWh")])]
        if isPence, used * prices[0].value >= 100, reading.wanted == nil || reading.wanted == Measure("£") {
            return .init(formula: "cost = energy in kWh × price per kWh, then ÷ 100 for pounds", why: "Use", sum: "\(units)*\(Science.typed(prices[0].value))/100", unit: Measure("£"), before: before, isSettled: true)
        }
        return .init(formula: "cost = energy in kWh × price per kWh", why: "Use", sum: "\(units)*\(Science.typed(prices[0].value))", unit: Measure(isPence ? "p" : "£"), before: before)
    }

    /// Two pistons with one liquid between them: the pressure is the same on both.
    private func pressed() -> Science.Working? {
        let areas = all("area")
        guard name == "force", has(#"\bhydraulic|\bpistons?\b"#), areas.count == 2, let push = one("force"), amounts.count == 3, isPlain(but: #"\bsmaller\b|\blarger\b"#), let unit = areas[0].measure, let own = push.measure else { return nil }
        // Which piston each amount belongs to: named before it, or straight after.
        func side(_ text: String, last: Bool) -> String? {
            let found = ScienceReading.matches(#"\b(small|large|big|narrow|wide|first|second|master|slave|input|output|A|B|X|Y)(?:er)?\b(?= (?:piston|cylinder)|$|[ ,.])"#, text)
            return (last ? found.last : found.first)?[1]
        }
        func piston(_ amount: Science.Amount) -> String? { side(amount.before.components(separatedBy: ". ").last ?? "", last: true) ?? side(amount.after.components(separatedBy: ". ").first ?? "", last: false) }
        guard let first = piston(areas[0]), let second = piston(areas[1]), first != second else { return nil }
        // (The force's piston comes after it: "a force of 10 N is applied to the small piston".)
        guard let pushed = side(push.after.components(separatedBy: ". ").first ?? "", last: false) ?? side(push.before.components(separatedBy: ". ").last ?? "", last: true), let asked = side(reading.ask, last: false),
              Set([pushed, asked]) == Set([first, second]) else { return nil }
        var changes: [String] = []
        let near = size(areas[pushed == first ? 0 : 1], in: unit, &changes), far = size(areas[pushed == first ? 1 : 0], in: unit, &changes)
        guard near > 0 else { return nil }
        return .init(formula: "force ÷ area is the same for both pistons, so force = \(push.shown) × \(Science.shown(far)) ÷ \(Science.shown(near))", why: "The pressure is the same all through the liquid:", sum: "\(Science.typed(push.value))*\(Science.typed(far))/\(Science.typed(near))", unit: own, changes: changes)
    }

    /// A wave's speed from its period: one wavelength goes by in one period.
    private func periodic() -> Science.Working? {
        guard has(#"\bwave|\bripple"#), isPlain(), amounts.count == 2, let time = one("time"), ScienceReading.has(#"\b(?:time )?period\b[^.,;]*$"#, time.before) else { return nil }
        var changes: [String] = []
        if name == "speed", let way = one("length"), ScienceReading.has(#"\bwavelength\b[^.,;]*$"#, way.before) || ScienceReading.has(#"^ wavelength\b"#, way.after) {
            return .init(formula: "wave speed = wavelength ÷ period", why: "One whole wave goes past in each period. Use", sum: "\(num(way, "m", &changes))/\(num(time, "s", &changes))", unit: Science.Question.measure("m/s"), changes: changes)
        }
        if name == "wavelength", let pace = one("speed") {
            return .init(formula: "wavelength = wave speed × period", why: "A wave moves on by one wavelength in each period. Use", sum: "\(num(pace, "m/s", &changes))*\(num(time, "s", &changes))", unit: Measure("m"), changes: changes)
        }
        return nil
    }

    /// The energy in a spring from the force on it, with no spring constant told.
    private func stretched() -> Science.Working? {
        guard name.hasSuffix("energy"), has(#"\bspring\b|\belastic"#), has(#"\b(?:stretches|extends|is stretched|is extended|is compressed|compresses) by\b|\bextension\b"#), has(#"\bstored\b|\belastic potential energy\b"#), isPlain(), !has(#"\blimit of proportionality\b|\boriginal|\blong\b|\blength\b|\bconstant\b"#), amounts.count == 2, let push = one("force"), let way = one("length") else { return nil }
        var changes: [String] = []
        return .init(formula: "elastic potential energy = ½ × force × extension", why: "The force grows steadily from nothing as it stretches, so use", sum: "0.5*\(num(push, "N", &changes))*\(num(way, "m", &changes))", unit: Measure("J"), changes: changes)
    }

    /// "A 5 kg rifle fires a 0.01 kg bullet at 500 m/s. Calculate the recoil speed of the rifle."
    private func recoiling() -> Science.Working? {
        let masses = all("mass"), small = #"(?:bullet|shell|cannonball|shot|pellet|projectile)"#, large = #"(?:rifle|gun|cannon|pistol)"#
        guard name == "speed", ScienceReading.has(#"\brecoil"#, reading.ask + " " + which), has(#"\bfire[sd]?\b|\bfiring\b"#), masses.count == 2, let pace = one("speed"), amounts.count == 3, isPlain() else { return nil }
        func isOf(_ thing: String, _ amount: Science.Amount) -> Bool { ScienceReading.has("^ (?:\\w+ )?\(thing)\\b", amount.after) || ScienceReading.has("\\b\(thing) (?:(?:has|with|of) (?:a )?mass(?: of)?|\\(mass) $", amount.before) }
        guard let bullet = masses.first(where: { isOf(small, $0) && !isOf(large, $0) }), let gun = masses.first(where: { isOf(large, $0) && !isOf(small, $0) }) else { return nil }
        var changes: [String] = []
        let light = num(bullet, "kg", &changes), fast = num(pace, "m/s", &changes), heavy = num(gun, "kg", &changes)
        return .init(formula: "mass of gun × recoil speed = mass of bullet × its speed", why: "The momentum is nothing before, so the two are equal and opposite afterwards:", sum: "\(light)*\(fast)/\(heavy)", unit: Science.Question.measure("m/s"), changes: changes)
    }
}
