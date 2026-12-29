import Foundation

/// Tides, wheels, temperatures and springs: a formula with a sine or cosine in it, a story that says what its letters are, and one thing asked.
/// "The depth, D metres, t hours after high tide is D = 5 + 1.8cos(30t)°. Find the depth 5 hours after high tide", "… the first time at
/// which the depth is 5.5 metres", "… the time between one high tide and the next".
enum TrigModels {
    /// What the story says: the formula, its letter, what the letter counts and from when, and what the formula gives.
    private struct Story {
        var name: String
        var expr: Expr
        var x: String
        var unit: AngleUnit
        /// "hour", and what it's counted from: "high tide", "midnight".
        var clock: String?
        var event: String?
        /// The time of day it's counted from, in hours.
        var start: Double?
        var measure: String?
        var range: AngleRange?
        /// Every word of the story, for telling what a question is about.
        var words: Set<String>
    }

    private static let units = ["metres": "m", "metre": "m", "meters": "m", "m": "m", "cm": "cm", "centimetres": "cm", "mm": "mm", "millimetres": "mm", "km": "km", "feet": "feet", "ft": "ft", "°c": "°C", "degrees celsius": "°C", "volts": "V", "amps": "A", "hours": "hours"]
    private static let most: Set<String> = ["maximum", "greatest", "largest", "highest", "max", "biggest"], least: Set<String> = ["minimum", "least", "smallest", "lowest", "min"]
    private static let periods = ["second": 1.0, "minute": 60, "hour": 3600, "day": 86400]
    private static let verbs = #"(?:find|calculate|work out|determine|what is|what was|what will be|state|write down|estimate|predict|hence|when|how (?:many|long|deep|high)|at what|after how (?:many|long))\b"#

    static func read(_ input: String) -> WordedTrig.Reading? {
        // (A formula in one letter with a trig function of it, and words of a story round it.)
        guard input.contains("="), WordedTrig.has(#"\b(?:hours?|minutes?|seconds?|days?|months?|metres|depth|height|temperature|tide|model\w*|wheel)\b"#, input),
              let (range, parts) = WordedTrig.groups(#"(?-i:\b([fgh])\s?\(\s?(t|x|θ)\s?\)|\b([A-Za-z]))\s?=\s?((?:(?!\s(?!(?:sin|cos|tan|sec|cosec|cot|pi)\b)[a-z]{2,}\b|\s(?:m|°C)\b)[^=,;?.:]|\.(?=\d))+)"#, in: input),
              let expr = Parser.expression(parts[4].trimmingCharacters(in: .whitespaces)), expr.containsTrig, expr.symbols.count == 1, let x = expr.symbols.first, TrigEquations.hasAngle(expr, x), parts[2].isEmpty || parts[2] == x else { return nil }
        var text = input
        text.replaceSubrange(range, with: " ⟂ ")
        guard let ask = WordedTrig.groups(#"(?:(?<=[.?;:,] )|(?<=⟂  )|\band |^\s*)(?=\#(verbs))"#, in: text) else { return nil }
        let told = String(text[..<ask.range.lowerBound])
        guard told.contains("⟂"), WordedTrig.has(#"[a-z]{3}"#, told) else { return nil }
        guard let story = story(told, name: parts[1].isEmpty ? parts[3] : parts[1], expr, x, parts[4], input) else { return nil }
        let asked = String(text[ask.range.upperBound...])
        // (One thing at a time: a second question is for `TrigParts`.)
        guard !WordedTrig.has(#"[.?;]\s*(?!give\b|to\b|correct\b)\S*[a-z]{3}|\band (?:hence )?(?:find|state|calculate|work out|write down|the time)\b"#, asked) else { return nil }
        return MathSettings.$angles.withValue(story.unit) { answer(asked, story) }
    }

    // MARK: The story

    private static func story(_ told: String, name: String, _ expr: Expr, _ x: String, _ formula: String, _ input: String) -> Story? {
        var text = told, unit: AngleUnit?
        func take(_ pattern: String) -> [String]? {
            guard let (range, parts) = WordedTrig.groups(pattern, in: text) else { return nil }
            text.replaceSubrange(range, with: " , ")
            return parts
        }
        if formula.contains("°") { unit = .degrees } else if WordedTrig.has(#"π|\bpi\b"#, formula) { unit = .radians }
        if let said = WordedTrig.groups(#"\b(?:in|using) (radians|degrees)\b(?! celsius)"#, in: input) {
            let own: AngleUnit = said.parts[1].lowercased() == "radians" ? .radians : .degrees
            if let unit, unit != own { return nil }
            unit = own
        }
        guard let unit else { return nil }
        var story = Story(name: name, expr: expr, x: x, unit: unit, words: Set(WordedTrig.split(told).words.flatMap { [$0, $0.replacingOccurrences(of: "'s", with: ""), $0.hasSuffix("s") ? String($0.dropLast()) : $0 + "s"] }))
        // 0 ≤ t ≤ 24
        if let found = take(#"(?<![\w.])(\d+(?:\.\d+)?)\s?(≤|<)\s?(?-i:\#(x))\s?(≤|<)\s?(\d+(?:\.\d+)?)(?![\w.])"#), let low = Parser.expression(found[1]), let high = Parser.expression(found[4]) {
            story.range = AngleRange(low: low, high: high, includesLow: found[2] == "≤", includesHigh: found[3] == "≤")
        }
        _ = take(#"(?<![\w.])(?-i:\#(x))\s?(?:≥|>)\s?0(?![\w.])"#)
        _ = take(#",?\s*\b(?:where|and|with) (?:the )?(?:angles?|\d*\.?\d*(?-i:\#(x))|calculator) (?:is |are )?(?:measured )?in (?:radians|degrees)\b"#)
        // What the letter counts, and from when.
        let event = #"(?:\s+(?:after|since|past|from|following)\s+((?:the )?(?:\d{1,2}(?::\d\d)? ?(?:am|pm)|[a-z]+(?: (?!(?:is|are|can|and|has|was|on|when|by|in|at|given|may|where|with|of)\b)[a-z]+){0,4})))?"#
        if let found = take(#"(?<![\w.])(?-i:\#(x))(?:\s+is)?(?:\s+(?:the|time|number|of|measured|in|taken))*\s+(second|minute|hour|day)s?\b"# + event) ?? take(#"\btime(?:,? (?-i:\#(x)),?)?(?: (?:is|measured|in|taken))* (second|minute|hour|day)s?\b"# + event) {
            story.clock = found[1].lowercased()
            story.event = found[2].isEmpty ? nil : plain(found[2])
            if let event = story.event { story.start = hour(event) }
        }
        // What the formula gives: "D metres", "T °C", "the depth in metres".
        let sizes = #"(metres?|meters|centimetres|millimetres|cm|mm|km|m|feet|ft|°C|degrees Celsius|volts|amps)"#
        if let found = WordedTrig.groups(#"(?-i:(?<![\w.])\#(name))(?:\s?\((?-i:\#(x))\))?,?\s?(?:is )?(?:the [a-z ]+? )?(?:measured )?(?:in )?\#(sizes)(?![\w])|⟂\s*\#(sizes)(?!\w)|\b(?:in )\#(sizes)(?!\w)"#, in: told) { story.measure = units[(found.parts.dropFirst().first { !$0.isEmpty } ?? "").lowercased()] }
        // (Any other number in it would be one that nothing here has a use for.)
        guard !WordedTrig.has(#"\d|[≤≥<>=]|\b(?:not|unless|except|only|twice|half|double)\b"#, text) else { return nil }
        return story
    }

    private static func plain(_ event: String) -> String { event.lowercased().replacingOccurrences(of: #"^(?:the|when)\s+|[.,]"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces) }

    /// Midnight, noon and "8 am" as hours into the day.
    private static func hour(_ event: String) -> Double? {
        if event == "midnight" { return 0 }
        if ["noon", "midday", "12 noon"].contains(event) { return 12 }
        guard let found = WordedTrig.groups(#"^(\d{1,2})(?:[:.](\d\d))? ?(am|pm|a\.m\.?|p\.m\.?)$"#, in: event), let hour = Double(found.parts[1]), (1...12).contains(hour) else {
            guard let found = WordedTrig.groups(#"^(\d\d)[:.]?(\d\d)$"#, in: event), let hour = Double(found.parts[1]), let minute = Double(found.parts[2]), hour < 24, minute < 60 else { return nil }
            return hour + minute / 60
        }
        return (hour == 12 ? 0 : hour) + (Double(found.parts[2]) ?? 0) / 60 + (found.parts[3].lowercased().hasPrefix("p") ? 12 : 0)
    }

    // MARK: What's asked

    private static func answer(_ asked: String, _ story: Story) -> WordedTrig.Reading? {
        var text = asked.trimmingCharacters(in: .whitespaces)
        func take(_ pattern: String, with: String = " ") -> [String]? {
            guard let (range, parts) = WordedTrig.groups(pattern, in: text) else { return nil }
            text.replaceSubrange(range, with: with)
            return parts
        }
        _ = take(#",?\s*\b(?:according to|given by|predicted by|using|use|in|from|by) (?:the|this) model(?: to(?= (?:find|predict|estimate|work out|calculate)))?"#)
        _ = take(#",?\s*\b(?:that )?(?:the|this) model (?:gives|predicts)"#)
        while take(#",?\s*\b(?:give|giving|leave|leaving) (?:your |the )?answers?(?= (?:to|correct|in|as)\b)"#) != nil {}
        _ = take(#"\babove (?:the )?ground(?: level)?\b"#)
        // "… is the depth first 7 metres": the depth is first 7 metres.
        if let turned = take(#"\b(?:is|will|does) (the [a-z]+(?: of the [a-z]+)?) ((?:first |next )?)(?:be |reach |equal )?(?=-?\d)"#, with: " ⟂⟂ ") { text = text.replacingOccurrences(of: "⟂⟂", with: "\(turned[1]) is \(turned[2])") }
        // How it's to be rounded, with its own words for it: "to the nearest minute".
        var nearest: String?
        if let found = take(#",?\s*\b(?:correct |rounded |accurate )?to the nearest (second|minute|hour|metre|centimetre|cm|degree|whole number|integer)\b"#) { nearest = found[1].lowercased() }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeRounding(&question)
        text = question.text
        guard !question.isBroken else { return .refused }
        /// The rest of the question's words: ones about the story, or that say nothing.
        func isKnown(_ rest: String, _ extra: Set<String>) -> Bool {
            let (words, maths) = WordedTrig.split(rest)
            return maths.allSatisfy { $0 == story.name || $0 == "," || $0 == story.x } && words.allSatisfy { story.words.contains($0) || WordedTrig.plain.contains($0) || extra.contains($0) || ["was", "will", "predict", "estimate", "does", "do"].contains($0) }
        }
        // High tide is the greatest depth, and low tide the least. (The one it's all counted from isn't the "first" one asked for.)
        if let found = take(#"(?<!(?:after|since|past|from|before|following) )(?<!(?:after|since|past|from|before|following) the )\b(first |next |earliest )?(high|low) (?:tide|water)\b(?! and)"#, with: " ⟂⟂ ") {
            guard WordedTrig.has(#"\b(?:times?|when|long|many)\b"#, text), !WordedTrig.has(#"\bbetween\b"#, text), let event = story.event, !event.contains("tide") else { return .refused }
            text = text.replacingOccurrences(of: "⟂⟂", with: "\(found[1])\(found[2].lowercased() == "high" ? "maximum" : "minimum")")
        }
        // "in the first 12 hours", "between midnight and noon": which of the times.
        var story = story
        if let found = take(#",?\s*\b(?:in|during|within|over|for) the first (\d+) (second|minute|hour|day)s?\b(?: (?:after|of|from) (?:midnight|the day|the start))?"#) {
            guard story.range == nil, found[2].lowercased() == story.clock, let last = Parser.expression(found[1]) else { return .refused }
            story.range = AngleRange(low: .zero, high: last)
        } else if story.clock == "hour", story.start == 0, story.range == nil, let found = take(#",?\s*\b(?:between midnight and (?:noon|midday)|(?:in|during|on|over|that) (?:the |that |a |one )?(?:first |same |whole )?(morning|day)(?! ?\w))"#) {
            story.range = AngleRange(low: .zero, high: .integer(found[1].lowercased() == "day" ? 24 : 12), includesHigh: false)
        }
        let R: Expr, wave: TrigForms.Wave
        guard let found = TrigForms.wave(of: story.expr) else { return .refused }
        (wave, R) = (found, TrigForms.reach(found))
        guard let (slope, start) = TrigEquations.linear(wave.angle, story.x), let height = R.evaluate(), let middle = wave.k.evaluate(), height > 0 else { return .refused }
        let turn = MathSettings.angles == .degrees ? 360.0 : 2 * .pi, period = turn / abs(slope)
        let f = TrigEquations.compiled(story.expr, story.x)
        func shown(_ value: Double, _ exact: Expr? = nil) -> Expr {
            let isWhole = abs(value - value.rounded()) < 1e-9
            // (1/600 of a second is better than 0.001667.)
            if question.rounding == nil, nearest == nil, abs(value) < 0.01, value != 0, abs((1 / value) - (1 / value).rounded()) < 1e-6 { return .fraction(1, Int((1 / value).rounded())) }
            if isWhole { return .integer(Int(value.rounded())) }
            if nearest == "metre" || nearest == "whole number" || nearest == "integer" || nearest == "degree" { return .integer(Int(value.rounded(.toNearestOrAwayFromZero))) }
            if let rounding = question.rounding { return .symbol(rounding.text(value)) }
            return exact ?? .number(.real((value * 1e6).rounded() / 1e6))
        }

        // How long before it starts again: "the time between two high tides", "the period".
        if WordedTrig.has(#"\bperiod\b|\btime between\b|\b(?:complete|full|one) (?:revolution|turn|cycle|oscillation|rotation)\b"#, text) {
            guard isKnown(text, ["period", "successive", "consecutive", "complete", "full", "revolution", "turn", "cycle", "oscillation", "rotation", "wheel", "takes", "take", "taken", "long", "how", "two", "next", "high", "low", "tide", "tides", "time", "times", "make", "maximum", "minimum", "greatest", "least", "highest", "lowest", "heights", "depths", "temperatures", "wave", "function", "model"]) else { return .refused }
            // (From a high tide to the low one after it is only half of it.)
            if most.contains(where: { text.lowercased().contains($0) }) && least.contains(where: { text.lowercased().contains($0) }) || WordedTrig.has(#"\bhigh\b"#, text) && WordedTrig.has(#"\blow\b"#, text) { return .refused }
            let rate = (MathSettings.angles == .degrees ? Expr.integer(360) : .multiply([.two, .pi])) / (PolynomialForm(wave.angle, in: story.x)?.coefficient(1) ?? .one)
            let exact = Simplify.run(rate), size = exact.symbols.isEmpty && Format.text(exact).contains("π") == false ? exact : nil
            return WordedTrig.told([MathLine(shown(period, size), suffix: story.clock.map { period == 1 ? $0 : $0 + "s" })], [Step("Divide a full turn by the number in front of \(story.x)", "The wave starts again when its angle has gone up by \(MathSettings.angles == .degrees ? "360°" : "2π").", [MathLine(.symbol("time"), rate, shown(period, size))])])
        }

        let isTime = WordedTrig.has(#"^\s*(?:when|at what|(?:after )?how (?:many|long)|(?:hence )?(?:find|calculate|work out|determine|what (?:is|are)|state|write down|estimate|predict)\s+(?:the )?(?:(?:first|earliest|next|two|exact|smallest|least|possible)\s+)*(?:times?|number of (?:hours|minutes|seconds|days)|(?:positive )?values? of (?-i:\#(story.x))|(?-i:\#(story.x)))\b)"#, text)
        let words = Set(WordedTrig.split(text).words)
        let isMost = !words.isDisjoint(with: most), isLeast = !words.isDisjoint(with: least)

        if !isTime {
            // The greatest, or the least.
            if isMost || isLeast {
                guard isMost != isLeast, story.range.map({ (($0.high.evaluate() ?? 0) - ($0.low.evaluate() ?? 0)) >= period - 1e-9 }) ?? true, isKnown(text, most.union(least).union(["possible"])) else { return .refused }
                let edge = TrigValues.tidy(isMost ? wave.k + R : wave.k - R), double = isMost ? middle + height : middle - height
                var steps: [Step] = []
                if !wave.a.isZero, !wave.b.isZero { steps.append(Step("Write it as one wave", "a sin x + b cos x is R sin(x + α), where R is √(a² + b²).", [MathLine(.symbol("R"), R)])) }
                steps.append(Step("Use the \(isMost ? "greatest" : "least") value of the wave", "Sine and cosine go from −1 to 1, so that part is \(isMost ? "at most \(Format.text(R))" : "at least \(Format.text(TrigValues.tidy(-R)))").", [MathLine(.symbol(story.name), .add([wave.k, isMost ? R : TrigValues.tidy(-R)]), edge)]).hinted(nil, TrigForms.reaching(wave)))
                return WordedTrig.told([MathLine(shown(double, Format.text(edge).contains("√") ? edge : nil), suffix: story.measure)], steps, close: Format.text(edge).contains("√") && question.rounding == nil && nearest == nil ? "≈ " + TrigForms.close(double) : nil)
            }
            // What it is at a time.
            var at: Double?
            let amount = #"(\d+(?:\.\d+)?)"#
            if let found = take(#"\b(?:when|at|if|at time|where|for) (?-i:\#(story.x))\s?=\s?\#(amount)(?: (second|minute|hour|day)s?\b)?"#) {
                guard found[2].isEmpty || found[2].lowercased() == story.clock else { return .refused }
                at = Double(found[1])
            } else if let found = take(#"\b(?:after |at |exactly )?\#(amount)( and a half)? (second|minute|hour|day)s?(?: later\b|\s+(?:after|since|past|from|following)\s+((?:the )?[a-z0-9: ]+?)(?=\s*(?:[.,?]|$|to\b|correct\b))|(?= *(?:[.,?]|$)))"#) ?? take(#"\bafter \#(amount)( and a half)? (second|minute|hour|day)s?\b()"#) {
                guard let own = story.clock, let size = Double(found[1]), let one = periods[found[3].lowercased()], let other = periods[own] else { return .refused }
                // (Counted from the same moment the formula counts from.)
                if !found[4].isEmpty { guard let event = story.event, isSame(plain(found[4]), event) else { return .refused } }
                at = (size + (found[2].isEmpty ? 0 : 0.5)) * one / other
            } else if let from = story.start, let own = story.clock, let other = periods[own], let found = take(#"\bat (\d{1,2}(?:[:.]\d\d)? ?(?:am|pm|a\.m\.?|p\.m\.?)|\d\d[:.]?\d\d|midday|noon|midnight)(?=\W|$)"#), let time = hour(plain(found[1])) {
                at = (time - from) * 3600 / other
                if let already = at, already < 0 { at = already + 24 * 3600 / other }
            } else if take(#"\binitial(?:ly)?\b|\b(?:at|from) the (?:start|beginning)\b"#) != nil { at = 0 }
            else if let event = story.event, let found = take(#"\bat (?:the )?(?:moment of |time of )?(\#(NSRegularExpression.escapedPattern(for: event)))\b"#), !found[1].isEmpty { at = 0 }
            guard let at, at >= 0, isKnown(text, ["deep", "high", "how", "warm", "hot"]) else { return .refused }
            if let range = story.range, let low = range.low.evaluate(), let high = range.high.evaluate(), at < low - 1e-9 || at > high + 1e-9 { return .refused }
            let time = Rational.parse(String(format: "%.8g", at)).map { Expr.number(.exact($0)) } ?? .number(.real(at)), put = story.expr.substituting(story.x, with: time)
            guard let value = put.evaluate(), value.isFinite else { return .refused }
            return WordedTrig.told([MathLine(shown(value), suffix: story.measure)], [Step("Put \(story.x) = \(Format.text(time)) in", MathSettings.angles == .radians ? "The angle is in radians." : "The angle is in degrees.", [MathLine(.symbol(story.name), put)]),
                                                                                    Step("Work it out", "Use a calculator, set to \(MathSettings.angles == .radians ? "radians" : "degrees").", [MathLine(.symbol(story.name), .number(.real((value * 1e9).rounded() / 1e9)), relation: abs(value * 1e6 - (value * 1e6).rounded()) < 1e-6 ? "=" : "≈")])])
        }

        // When it's so much, or at its greatest.
        var level: Double?, levelText = ""
        if isMost != isLeast { level = isMost ? middle + height : middle - height } else if !isMost {
            guard let found = take(#"\b(?:is|=|reaches|reach|be|equals?|equal to|to|of|was|at|falls to|rises to|drops to)\s+(?:(?:first|exactly|equal to|next|to|a height of|a depth of)\s+)*(-?\d+(?:\.\d+)?)\s?(metres?|meters|centimetres|cm|mm|km|m|feet|ft|°C|degrees(?: Celsius)?|volts|amps)?(?![\w.]*\d)(?= |[.,?]|$)"#), let value = Double(found[1]) else { return .refused }
            if !found[2].isEmpty, let own = story.measure, units[found[2].lowercased()] ?? own != own { return .refused }
            level = value
            levelText = found[1].replacingOccurrences(of: "-", with: "−")
        }
        guard let level, isMost != isLeast || abs(level - middle) <= height + 1e-9 else { return .refused }
        let isFirst = WordedTrig.has(#"\b(?:first|earliest|smallest positive|least positive|next)\b"#, asked), isAll = WordedTrig.has(#"\b(?:times|values)\b"#, text)
        // (Going up or coming down picks one of the two.)
        guard !WordedTrig.has(#"\b(?:rising|falling|increasing|decreasing|second|last|again|above|below|more|less|least once|between)\b"#, asked), isFirst || isAll || story.range != nil else { return .refused }
        // In what: minutes where the story has hours, or a time of day.
        var measure = story.clock, isOfDay = false
        if let found = WordedTrig.groups(#"\b(?:how many|number of|in) (second|minute|hour|day)s?\b"#, in: text) { measure = found.parts[1].lowercased() } else if story.start != nil, WordedTrig.has(#"\bat what time\b|\btimes?\b"#, text), !WordedTrig.has(#"\bvalues? of\b"#, text) { isOfDay = true }
        guard isKnown(text, most.union(least).union(["first", "earliest", "how", "many", "long", "minutes", "minute", "hours", "hour", "seconds", "second", "number", "time", "times", "next", "at", "after", "reaches", "reach", "occurs", "occur", "takes", "take", "until", "midnight", "noon", "positive", "smallest", "least", "day", "its", "smallest", "two"])) else { return .refused }
        let low = story.range?.low.evaluate() ?? 0, high = story.range?.high.evaluate() ?? low + period * 1.0001
        guard high - low < period * 50 else { return .refused }
        // Where the wave is as high as that, off its own angle.
        guard let a = wave.a.evaluate(), let b = wave.b.evaluate() else { return .refused }
        let half = turn / 2, top = atan2(a, b) / .pi * half, away = acos(max(-1, min(1, (level - middle) / height))) / .pi * half
        var times: [Double] = []
        for n in -60...60 { for side in [top + away, top - away] { times.append((side + Double(n) * turn - start) / slope) } }
        times = TrigEquations.distinct(times.filter { $0 >= low - 1e-9 && $0 <= high + 1e-9 }.map { abs($0 - ($0 * 60).rounded() / 60) < 1e-9 ? ($0 * 60).rounded() / 60 : $0 }, 1e-6)
        if story.range?.includesLow == false { times.removeAll { abs($0 - low) < 1e-9 } }
        if WordedTrig.has(#"\bpositive\b|\bafter\b"#, asked), isFirst, times.count > 1, times[0] < 1e-9 { times.removeFirst() }
        guard let first = times.first, times.allSatisfy({ abs(f($0) - level) < 1e-7 * max(1, abs(level)) }) else { return .refused }
        if !isFirst, !isAll, times.count != 1 { return .refused }
        let chosen = isFirst && !isAll ? [first] : times
        if words.contains("two"), chosen.count != 2 { return .refused }
        guard chosen.count <= 8 else { return .refused }
        let scale = (periods[story.clock ?? ""] ?? 1) / (periods[measure ?? ""] ?? 1)
        if measure != story.clock, story.clock == nil { return .refused }
        let answers = chosen.map { time -> MathLine in
            if isOfDay, let begin = story.start, let own = periods[story.clock ?? ""] {
                let minutes = Int(((begin * 60 + time * own / 60).rounded())) % 1440
                return MathLine(.symbol("\((minutes / 60 + 11) % 12 + 1):\(String(format: "%02d", minutes % 60)) \(minutes < 720 ? "am" : "pm")"))
            }
            let value = time * scale
            if let nearest, nearest == measure { return MathLine(.integer(Int(value.rounded())), suffix: value.rounded() == 1 ? nearest : nearest + "s") }
            return MathLine(shown(value), suffix: measure.map { abs(value - 1) < 1e-9 ? $0 : $0 + "s" })
        }
        let isOne = !wave.a.isZero && !wave.b.isZero
        let ratio = (level - middle) / height
        var steps = isMost != isLeast ? [Step("Think when the wave is \(isMost ? "greatest" : "least")", "That's when \(Format.text(story.expr)) comes to \(Format.text(shown(level))).", []).hinted(nil, "\(TrigForms.reaching(wave)) That's what to make it equal to.")] : [Step("Make an equation", "Put \(levelText) for \(story.name).", [MathLine(story.expr, .symbol(levelText))])]
        var finding = "Write the two parts as one wave, R sin(\(Format.text(wave.angle)) + α). Then undo the sine and work back to \(story.x)."
        if !isOne {
            let function: MathFunction = wave.a.isZero ? .cos : .sin, sign = ((wave.a.isZero ? b : a) < 0 ? -1.0 : 1)
            finding = "Use \(function.rawValue)⁻¹ to get \(Format.text(wave.angle)), then work back to \(story.x)."
            steps.append(Step("Get the \(function == .cos ? "cosine" : "sine") by itself", "Take everything else to the other side, then divide by what it's multiplied by.", [MathLine(.function(function, wave.angle), TrigEquations.recognised((ratio * sign * 1e11).rounded() / 1e11))]))
        }
        steps.append(Step("Find \(story.x)", "\(chosen.count == 1 ? "The first one that fits is this" : "These are the ones that fit").", chosen.map { MathLine(.symbol(story.x), .number(.real(($0 * 1e6).rounded() / 1e6))) })
            .hinted(nil, finding + (isFirst && !isAll ? " More than one angle fits, so take the first." : " Look for every angle that fits.")))
        if isOfDay { steps.append(Step("Write it as a time of day", "\(story.x) counts \(story.clock ?? "hour")s from \(story.event ?? "").", answers)) } else if scale != 1 { steps.append(Step("Change it to \(measure ?? "")s", scale > 1 ? "There are \(Format.decimal(scale)) \(measure ?? "")s in \(story.clock == "hour" ? "an" : "a") \(story.clock ?? ""), so multiply." : "There are \(Format.decimal((1 / scale).rounded())) \(story.clock ?? "")s in \(measure == "hour" ? "an" : "a") \(measure ?? ""), so divide.", answers)) }
        return WordedTrig.told(answers, steps)
    }

    /// "high tide" and "the high tide".
    private static func isSame(_ one: String, _ two: String) -> Bool { one == two || one.hasPrefix(two + " ") && !one.contains("before") }
}
