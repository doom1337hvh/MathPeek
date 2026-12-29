import Foundation

/// Physics questions in words: "A car of mass 1200 kg travels at 15 m/s. Calculate its kinetic energy."
/// Each formula says what kinds of amount it needs, told apart by their units and the words round them. An
/// answer is given only when every number in the question has its place in the formula, and nothing in the words
/// says there's more to it (friction, "each", "twice"): better nothing than an answer to a simpler question.
enum Science {
    typealias Amount = ScienceReading.Amount

    static func problem(_ input: String) -> Problem? {
        // ("Find the speed halfway through this time": none of the formulas is about part of the way.)
        guard input.range(of: #"(?i)\b(?:half ?-?way|half of (?:this|that|the) (?:time|distance)|half the (?:time|distance))\b"#, options: .regularExpression) == nil else { return nil }
        let text = withAsk(input)
        if let found = ScienceLines.problem(text) ?? UnitConversions.problem(text) { return found }
        // Miles beside kilometres: all of it in one of the two first.
        switch MilesAndMetres.evened(text) {
        case .alike: return answered(text)
        case .unclear: return nil
        case .changed(let even, let step):
            guard var problem = UnitConversions.problem(even) ?? answered(even) else { return nil }
            problem.lead.insert(step, at: 0)
            return problem
        }
    }

    private static func answered(_ text: String) -> Problem? {
        if let found = ScienceFormulas.problem(text) ?? ScienceJourneys.problem(text) ?? ChemistryAtoms.problem(text) ?? Chemistry.problem(text) ?? ScienceExtras.problem(text) { return found }
        guard let reading = ScienceReading.read(text), let target = reading.target else { return nil }
        let question = Question(reading, target.name, target.which)
        guard !question.isBeyond, let working = question.worked() ?? question.twoStep() ?? question.chained() else { return nil }
        return finished(working, name: question.name, form: reading.form, wanted: reading.wanted, small: reading.small)
    }

    /// "mass = 12 kg, volume = 3 m³, density = ?" asks for the density, as a list of what's known does.
    static func withAsk(_ text: String) -> String {
        guard text.contains("?") || text.contains("_") || text.contains("..."), text.count < 300,
              let blank = text.range(of: #"(?i)(?:^|(?<=[\s,;.]))(?:average )?(?:speed|distance|time|density|mass|volume|force|area|pressure|acceleration|energy|power|current|voltage|potential difference|resistance|charge|weight|frequency|wavelength|momentum)\s*[=:]\s*(?:\?|_{2,}|\.{3,})\s*$"#, options: .regularExpression) else { return text }
        let before = String(text[..<blank.lowerBound])
        guard !ScienceReading.has(#"\?|\b(?:calculate|find|what|how)\b"#, before.replacingOccurrences(of: #"(?i)\b(?:work out|find|calculate) the (?:missing|unknown) (?:value|quantity|number|amount)\b"#, with: " ", options: .regularExpression)) else { return text }
        let name = text[blank].components(separatedBy: CharacterSet(charactersIn: "=:"))[0].trimmingCharacters(in: .whitespaces).lowercased()
        let told = before.replacingOccurrences(of: #"(?i)\b(?:work out|find|calculate) the (?:missing|unknown) (?:value|quantity|number|amount)\b\s*[:.]?"#, with: " ", options: .regularExpression)
        return told.trimmingCharacters(in: CharacterSet(charactersIn: " ,;.\n")) + ". Calculate the \(name)."
    }

    // MARK: A worked answer

    /// A formula with its numbers in, ready to be worked out.
    struct Working {
        /// The formula in words or letters, turned round for what's wanted: "speed = distance ÷ time".
        var formula: String
        /// Why that one, in a sentence.
        var why: String
        /// The numbers in it, as an expression the engine reads.
        var sum: String
        /// What the sum comes out in.
        var unit: Measure?
        /// Changes of units made first, one line each.
        var changes: [String] = []
        /// Steps before the formula, for what had to be found first.
        var before: [Step] = []
        /// Another way the answer's often written: 0.7 as 70%.
        var also: String?
        /// The answer is in the unit it should be, whatever the question's words seem to ask for.
        var isSettled = false
        /// A sign after the number instead of a unit: "%".
        var sign: String?
        /// What the step that works it out is called, and how it's done, where that isn't putting numbers in a formula
        /// or `why` says something that's only known afterwards.
        var title: String?
        var how: String?
    }

    static func plain(_ value: Double) -> Expr {
        let tidy = Double(String(format: "%.10g", value)) ?? value
        if abs(tidy - tidy.rounded()) < 1e-9 * max(1, abs(tidy)), abs(tidy) < 1e15, abs(tidy) >= 1 || tidy == 0 { return .integer(Int(tidy.rounded())) }
        return .number(.real(tidy))
    }

    /// A number as it goes into a sum: 0.0025, 3*10^8.
    static func typed(_ value: Double) -> String {
        // 20 minutes is 1/3 of an hour, and 0.3333333333 of one isn't quite.
        if String(format: "%.9g", abs(value)).filter({ $0.isNumber && $0 != "0" }).count >= 7, abs(value) >= 1e-5, abs(value) < 1e5 {
            for under in [3.0, 6, 7, 9, 12, 18, 36, 60, 90, 180, 360, 720, 3600] {
                let over = value * under
                let near = (over * 100).rounded() / 100
                guard abs(over) < 1e6, abs(over - near) < 4e-10 * abs(over), near == near.rounded() || under == 3600, near != 0 else { continue }
                return "(\(short(near))/\(Int(under)))"
            }
        }
        guard value != 0, abs(value) >= 1e7 || abs(value) < 1e-5 else { return value < 0 ? "(\(short(value)))" : short(value) }
        let power = Int(floor(log10(abs(value)) + 1e-12)), front = ScienceReading.tidy(value / pow(10, Double(power)))
        return "(\(short(front))*10^\(power < 0 ? "(\(power))" : String(power)))"
    }

    private static func short(_ value: Double) -> String {
        let noughts = value != 0 && abs(value) < 1 ? min(5, Int(-floor(log10(abs(value)))) - 1) : 0
        var text = String(format: "%.\(10 + noughts)f", ScienceReading.tidy(value))
        if text.contains(".") { while text.hasSuffix("0") { text.removeLast() }; if text.hasSuffix(".") { text.removeLast() } }
        return text
    }

    /// 0.0025, 3 × 10⁸, for the words of a step.
    static func shown(_ value: Double) -> String { value != 0 && (abs(value) >= 1e7 || abs(value) < 1e-5) ? standard(value) : short(value).replacingOccurrences(of: "-", with: "−") }

    /// 40/60 for the hours in 40 minutes, where they're a decimal that never ends.
    static func divided(_ value: Double, _ amount: Amount) -> String? {
        guard amount.kind == "time", let measure = amount.measure, short(value).filter(\.isNumber).count > 8 else { return nil }
        let small = ScienceReading.tidy(amount.value * measure.size), under = ScienceReading.tidy(small / value)
        // (In minutes over 60 where it's whole minutes, and in seconds over 3600 if not.)
        if under == 3600, abs(small / 60 - (small / 60).rounded()) < 1e-6 { return "\(shown((small / 60).rounded()))/60" }
        guard [60, 3600].contains(under) else { return nil }
        if abs(small - small.rounded()) < 1e-6 { return "\(shown(small.rounded()))/\(Int(under))" }
        return shown(small).count <= 6 ? "\(shown(small))/\(Int(under))" : nil
    }

    static func standard(_ value: Double) -> String {
        guard value != 0 else { return "0" }
        let raised: [Character: Character] = ["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "-": "⁻"]
        let power = Int(floor(log10(abs(value)) + 1e-12)), front = value / pow(10, Double(power))
        let digits = String(format: "%.9g", front)
        return digits.replacingOccurrences(of: "-", with: "−") + " × 10" + String(String(power).compactMap { raised[$0] })
    }

    /// The step that puts the amounts into the units the formula works in, if any of them had to be changed. For the hint,
    /// which unit goes to which and what to multiply or divide by, and not what each comes to.
    static func unitSteps(_ changes: [String]) -> [Step] {
        guard !changes.isEmpty else { return [] }
        let said = changes.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let step = Step("Change the units first", said.joined(separator: " "))
        var turns: [String] = [], hows: [String] = []
        for change in said {
            // "2 h 30 min is 2.5 h.", "95 MHz is 9.5 × 10⁷ Hz."
            if let joined = ScienceReading.matches(#"^\d+ (h|min) [\d.]+ (?:min|s) is .*? (h|min|s)\.$"#, change).first, let how = joinedTime[joined[1] + joined[2]] {
                turns.append("the time to \(unitWord(Measure(joined[2])))")
                hows.append(how)
                continue
            }
            let number = "[\\d.,×÷/ ⁰¹²³⁴⁵⁶⁷⁸⁹⁻−]+?"
            guard let found = ScienceReading.matches("^\(number)(\\p{L}.*|Ω|£.*) is \(number)(\\p{L}.*|Ω)\\.$", change).first, let have = Question.measure(found[1]), let want = Question.measure(found[2]), have.isLike(want), let how = turning(have, into: want) else { return [step] }
            let turn = "\(unitWord(have)) to \(unitWord(want))"
            if !turns.contains(turn) { turns.append(turn); hows.append(how) }
        }
        let title = "Change " + turns.joined(separator: " and ")
        var named = step
        if turns.count <= 2, title.count <= 45 { named.title = title }
        return [named.hinted(nil, hows.joined(separator: " "))]
    }

    private static let joinedTime = [
        "hh": "Divide the minutes by 60, then add the whole hours. (15 minutes isn't 0.15 h.)",
        "hmin": "Multiply the hours by 60, then add the minutes.",
        "hs": "Multiply the hours by 60 and add the minutes. Then multiply by 60 again to get seconds.",
        "minmin": "Divide the seconds by 60, then add the whole minutes.",
        "mins": "Multiply the minutes by 60, then add the seconds.",
        "minh": "Turn it all into seconds, then divide by 3600.",
    ]

    /// How one amount goes to another unit, for a hint. Nil if there's nothing to change.
    static func how(_ amount: Amount, into unit: Measure) -> String? {
        guard let measure = amount.measure else { return nil }
        if amount.joined != nil { return joinedTime[measure.name + unit.name] }
        return measure == unit ? nil : turning(measure, into: unit)
    }

    /// "seconds", and "cm³" as it is.
    static func unitWord(_ unit: Measure, one: Bool = false) -> String {
        let words = ["s": "seconds", "min": "minutes", "h": "hours", "tonnes": "tonnes", "days": "days", "weeks": "weeks", "months": "months", "years": "years", "miles": "miles", "l": "litres"]
        guard let word = words[unit.name] else { return unit.name }
        return one ? String(word.dropLast()) : word
    }

    /// "1 dm³ is 10 × 10 × 10 = 1000 cm³, so divide by 1000."
    static func turning(_ have: Measure, into want: Measure) -> String? {
        let ratio = have.size / want.size, isUp = ratio >= 1
        let (big, small) = isUp ? (have, want) : (want, have)
        var many = ScienceReading.tidy(isUp ? ratio : 1 / ratio), isOver = false
        // (1 km/min is 16.66… m/s: the other way round it's 0.06, which can be written.)
        func isShort(_ value: Double) -> Bool { abs(value * 1e4 - (value * 1e4).rounded()) < 1e-6 * max(1, value * 1e4) }
        if !isShort(many) { many = ScienceReading.tidy(1 / many); isOver = true }
        guard isShort(many), abs(ratio - 1) > 1e-12 else { return nil }
        let (one, other) = isOver ? (small, big) : (big, small)
        var count = shown(many)
        // A square or a cube: each side is so many times as long.
        if !isOver, one.parts.count == 1, other.parts.count == 1, one.parts[0].power == other.parts[0].power, [2, 3].contains(one.parts[0].power) {
            let side = Measure(one.parts[0].symbol).size / Measure(other.parts[0].symbol).size
            if isShort(side) { count = [String](repeating: shown(ScienceReading.tidy(side)), count: one.parts[0].power).joined(separator: " × ") + " = " + count }
        }
        return "1 \(unitWord(one, one: true)) is \(count) \(unitWord(other)), so \(isUp != isOver ? "multiply" : "divide") by \(shown(many))."
    }

    /// The answer in the unit and form asked for, with its steps.
    static func finished(_ working: Working, name: String, form: String, wanted: Measure?, small text: String) -> Problem? {
        let working = name == "efficiency" ? Question.asPercentage(working, text) : working
        guard let expr = Parser.expression(working.sum), var value = expr.evaluate(), value.isFinite else { return nil }
        value = ScienceReading.tidy(value)
        var steps = working.before
        steps += unitSteps(working.changes)
        var unit = working.unit
        steps.append(Step(working.title ?? "Put the numbers in the formula", working.why + " " + working.formula + ".", [MathLine(expr, plain(value), suffix: unit?.name ?? working.sign)]))
        if let how = working.how { steps[steps.count - 1] = steps[steps.count - 1].hinted(nil, how) }
        if let wanted, !working.isSettled {
            guard let have = unit, wanted.isLike(have) else { return nil }
            if have != wanted, have.name != wanted.name {
                let ratio = have.size / wanted.size, changed = ScienceReading.tidy(value * have.size / wanted.size)
                if abs(ratio - 1) > 1e-12 {
                    steps.append(Step("Give it in \(wanted.name)", ratio >= 1 ? "1 \(have.name) is \(shown(ratio)) \(wanted.name), so multiply by \(shown(ratio))." : "1 \(wanted.name) is \(shown(1 / ratio)) \(have.name), so divide by \(shown(1 / ratio)).",
                                      [MathLine(plain(changed), suffix: wanted.name)]))
                }
                value = changed
            }
            unit = wanted
        }
        var suffix = unit?.name ?? working.sign
        // Asked for the units, in words where the question has them in words.
        if suffix == "mph", !text.contains("mph"), text.contains("units") { suffix = "miles per hour" }
        // Hours and minutes, where the question wants them so.
        if let unit, let both = ScienceReading.matches(#"\b(hours and minutes|minutes and seconds)\b"#, text).first?[1], unit.isLike(Measure("s")) {
            let isHours = both.hasPrefix("h"), names = isHours ? ("hour", "minute") : ("minute", "second")
            var small = ScienceReading.tidy(value * unit.size / (isHours ? 60 : 1))
            if form.contains("nearest \(names.1)") { small = small.rounded(.toNearestOrAwayFromZero) }
            guard abs(small - small.rounded()) < 1e-6 else { return nil }
            let whole = Int(small.rounded()), first = whole / 60, rest = whole % 60
            let answer = "\(first) \(names.0)\(first == 1 ? "" : "s") \(rest) \(names.1)\(rest == 1 ? "" : "s")"
            steps.append(Step("Write it in \(both)", "That's \(whole) \(names.1)s\(form.contains("nearest") ? " to the nearest \(names.1)" : ""), and every 60 of them make 1 \(names.0).", [MathLine(.symbol(answer))])
                .hinted(nil, unit == Measure(isHours ? "h" : "min") ? "Keep the whole \(names.0)s, and multiply the decimal part by 60 to get the \(names.1)s." : "Every 60 \(names.1)s make 1 \(names.0). What's left over is the \(names.1)s."))
            return made(name, [MathLine(.symbol(answer))], nil, steps)
        }
        // Ten minutes, and not 0.1666… of an hour, where no unit is asked for.
        if unit == Measure("h"), wanted == nil, name == "time", rounding(form, value) == nil, shortened(value, suffix) != nil, abs(value * 60 - (value * 60).rounded()) < 1e-6 {
            let whole = Int((value * 60).rounded()), hours = whole / 60, rest = whole % 60
            let answer = (hours == 0 ? "" : "\(hours) hour\(hours == 1 ? "" : "s") ") + "\(rest) minute\(rest == 1 ? "" : "s")"
            steps.append(Step("Write it in \(hours == 0 ? "minutes" : "hours and minutes")", "Multiply \(hours == 0 ? "" : "the part of an hour ")by 60, as there are 60 minutes in an hour.", [MathLine(.symbol(answer))]))
            return made(name, [MathLine(.symbol(answer))], nil, steps)
        }
        var answer = MathLine(plain(value), suffix: suffix)
        var approximation: String?
        // Pounds are written with their pence.
        if unit == Measure("£") {
            let pence = (value * 100).rounded() / 100
            answer = MathLine(.symbol("£" + (abs(pence - pence.rounded()) < 1e-9 ? String(Int(pence.rounded())) : String(format: "%.2f", pence))))
        } else if let round = rounding(form, value) {
            steps.append(Step(form.contains("standard form") ? "Write it in standard form" : "Round it", round.how))
            answer = MathLine(round.text.map { .symbol($0) } ?? plain(round.value), suffix: suffix)
            // (In standard form and not rounded: how it would usually be written goes beside it.)
            if !form.contains("significant"), !form.contains("decimal"), !form.contains("nearest"), !ScienceReading.has(#"\bs\.? ?f\b|\bd\.? ?p\b"#, form), form.contains("standard form"), shortened(value, suffix) != nil, let near = rounded(value, 3) { approximation = standard(near) + (suffix.map { " " + $0 } ?? "") }
        } else if isBetterInStandardForm(value, text) {
            answer = MathLine(.symbol(standard(value)), suffix: suffix)
            approximation = shortened(value, suffix)
        } else { approximation = shortened(value, suffix) }
        var problem = made(name, [answer], approximation, steps)
        problem.note = working.also
        return problem
    }

    /// Whether a number is better as 1.8 × 10¹⁴: very big or small, in a question that writes its own that way.
    static func isBetterInStandardForm(_ value: Double, _ text: String) -> Bool {
        value != 0 && (abs(value) >= 1e6 || abs(value) < 1e-3) && text.range(of: #"[×x*·] ?10 ?(?:\^|[⁰¹²³⁴⁵⁶⁷⁸⁹⁻])"#, options: .regularExpression) != nil
    }

    /// An answer that doesn't come out, how it would usually be written: 34.4 for 34.4444444444.
    static func shortened(_ value: Double, _ suffix: String?) -> String? {
        guard value != 0, String(format: "%.9g", abs(value)).components(separatedBy: "e")[0].filter(\.isNumber).replacingOccurrences(of: "^0+|0+$", with: "", options: .regularExpression).count > 6, let near = rounded(value, 3) else { return nil }
        let text = abs(near) >= 1e7 || abs(near) < 1e-5 ? standard(near) : figures(near, 3)
        return text + (suffix.map { $0 == "%" ? $0 : " " + $0 } ?? "")
    }

    private static func made(_ name: String, _ answers: [MathLine], _ approximation: String?, _ steps: [Step]) -> Problem {
        var problem = Problem(kind: .worded(question: name.prefix(1).uppercased() + name.dropFirst(), answers: answers), text: "", usesDecimals: true)
        problem.lead = steps
        problem.approximation = approximation
        return problem
    }

    static func rounded(_ value: Double, _ figures: Int) -> Double? {
        guard value != 0 else { return 0 }
        let power = Double(figures) - 1 - floor(log10(abs(value)))
        let moved = power >= 0 ? value * pow(10, power) : value / pow(10, -power)
        let whole = ScienceReading.tidy(moved).rounded(.toNearestOrAwayFromZero)
        return ScienceReading.tidy(power >= 0 ? whole / pow(10, power) : whole * pow(10, -power))
    }

    /// A rounded number with the noughts that show how far it was rounded: 13.0 to 3 significant figures.
    static func figures(_ value: Double, _ count: Int) -> String {
        guard value != 0, abs(value) < 1e7, abs(value) >= 1e-5 else { return shown(value) }
        let places = max(0, count - 1 - Int(floor(log10(abs(value)) + 1e-12)))
        return String(format: "%.\(places)f", value).replacingOccurrences(of: "-", with: "−")
    }

    /// The form the question wants the answer in, and the answer in it.
    static func rounding(_ text: String, _ value: Double) -> (value: Double, text: String?, how: String)? {
        var result = value, how = "", written: String?
        let counts = ["one": 1, "two": 2, "three": 3, "four": 4]
        if let found = ScienceReading.matches(#"\bto (\d|one|two|three|four) ?(significant figures?|s\.? ?f\.?|sig\.? figs?\.?|decimal places?|d\.? ?p\.?)"#, text).first {
            guard let places = Int(found[1]) ?? counts[found[1]] else { return nil }
            if found[2].hasPrefix("s") { result = rounded(value, places) ?? value; how = "To \(places) significant figure\(places == 1 ? "" : "s")."; written = figures(result, places) }
            else { result = ScienceReading.tidy((ScienceReading.tidy(value * pow(10, Double(places)))).rounded(.toNearestOrAwayFromZero) / pow(10, Double(places))); how = "To \(places) decimal place\(places == 1 ? "" : "s")."; if abs(result) < 1e9 { written = String(format: "%.\(places)f", result).replacingOccurrences(of: "-", with: "−") } }
        } else if let found = ScienceReading.matches(#"\bto the nearest (whole number|integer|ten|hundred|thousand|10|100|1000|minute|second|metre|kilometre|gram|kilogram|degree|joule|newton|watt|mile|year|day|hour|km|cm|kg|g|m|s|j|n|w)\b"#, text).first {
            let size: Double = ["ten": 10.0, "10": 10, "hundred": 100, "100": 100, "thousand": 1000, "1000": 1000.0][found[1]] ?? 1.0
            result = (ScienceReading.tidy(value / size)).rounded(.toNearestOrAwayFromZero) * size
            how = "To the nearest \(found[1])."
        }
        if text.range(of: #"\bstandard form\b"#, options: .regularExpression) != nil {
            return (result, standard(result), (how.isEmpty ? "" : how + " ") + "A number from 1 up to 10, times a power of ten.")
        }
        return how.isEmpty ? nil : (result, written, how)
    }
}

// MARK: - Putting the amounts in their places

extension Science {
    final class Question {
        let reading: ScienceReading
        let name: String
        let which: String
        let small: String
        var amounts: [Amount]

        init(_ reading: ScienceReading, _ name: String, _ which: String) {
            self.reading = reading
            self.name = name
            self.which = which
            small = reading.small
            amounts = reading.amounts
            // ("The two trucks" only counts what's been told already.)
            amounts.removeAll(where: counting)
        }

        func has(_ pattern: String) -> Bool { ScienceReading.has(pattern, small) }
        var kinds: [String] { amounts.map(\.kind).sorted() }
        func all(_ kind: String) -> [Amount] { amounts.filter { $0.kind == kind } }

        /// Words that mean there's more to a question than its formula: a share of something, several of a thing, something lost on the way.
        private static let traps = #"\bfriction|\bresisti(?:ve|on)|\bair resistance|\bdrag\b|\btwice\b|\bdoubl|\btripl|\bhalv|\bhalf\b(?![- ]li)|\bthird\b|\bquarter\b|\btimes (?:as|the|more|greater|faster|heavier)\b|\bremaining\b|\bleft over\b|\bwast|\blost\b|\bloses?\b|\befficien|\beach\b|\bevery\b|\banother\b|\bboth\b|\bpair of\b|\bmore\b|\bless\b|\bextra\b|\bfurther\b|\badditional|\bthen\b|\bafterwards\b|\breturn|\bround trip\b|\bback\b|\baltogether\b|\bcombined\b|\btotal\b|\bslope\b|\bincline|\bangle\b|\bparallel\b|\bopposite direction|\bagainst\b|\bnot\b|\bexcept\b|\bunless\b|\bneither\b|\bincreased? by\b|\breduced? (?:by|to)\b|\bdecreased? by\b|\bper cent\b|\bpercentage\b|\buseful\b|\bidentical\b|\brebound|\bbounc|\brevers(?:e|es|ed|ing)\b|\btakes off\b|\bstops for\b|\brests for\b|\bhow (?:much|many) (?:more|less|further|longer|faster)\b"#

        /// Whether nothing in the words stands in the way, leaving out those a formula knows about.
        func isPlain(but allowed: String? = nil) -> Bool {
            var text = small
            for pattern in [#"(?:ignor|neglect)(?:e|ing) (?:the )?(?:effects? of )?(?:any )?(?:air resistance|friction|drag)(?: (?:and|or) (?:air resistance|friction|drag))?"#, #"(?:air resistance|friction|drag) (?:is|can be|may be) (?:negligible|ignored|neglected)"#, #"\bno (?:friction|air resistance|drag)\b"#, #"\bfrictionless\b"#, #"\ban extension\b"#, allowed ?? ""] where !pattern.isEmpty {
                text = text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
            }
            // "A cyclist and her bike have a total mass of 90 kg": one mass, and all of it.
            if all("mass").count == 1, amounts.filter({ $0.kind == "number" }).isEmpty, ScienceReading.has(#"\b(?:total|combined) mass\b[^.]*$|\btogether\b[^.]*$"#, all("mass")[0].before) || ScienceReading.has(#"^ (?:in total|altogether)\b"#, all("mass")[0].after) {
                text = text.replacingOccurrences(of: #"\b(?:total|combined) (?=mass\b|(?:kinetic|gravitational|potential) |momentum\b|weight\b|energy\b)|\b(?:in total|altogether|together)\b"#, with: "", options: .regularExpression)
            }
            return !ScienceReading.has(Self.traps, text)
        }

        // MARK: The formulas

        /// One formula, turned round for what's wanted: the kinds of amount it needs with the unit each goes in as, the letters they have
        /// in the sum, and what comes out.
        struct Rule {
            var targets: [String]
            /// "mass:kg:m speed:m/s:v"
            var needs: String
            var formula: String
            var sum: String
            var unit: String
            /// Words there must be, and words there mustn't.
            var needsWords: String?
            var bars: String?
            init(_ targets: String, _ needs: String, _ formula: String, _ sum: String, _ unit: String, needs words: String? = nil, bars: String? = nil) {
                self.targets = targets.components(separatedBy: "|"); self.needs = needs; self.formula = formula; self.sum = sum; self.unit = unit; needsWords = words; self.bars = bars
            }
        }

        private static let moving = #"\bcrests?\b|\btroughs?\b|\bamplitude\b|accelerat|decelerat|\bfrom rest\b|\bto rest\b|\bbrak|\bstops?\b|\bfinal\b|\bmaximum\b|\btop speed|\bfalls?\b|\bdropped\b|\bthrown\b|\bspeeds up\b|\bslows\b|\bprojected\b|\bvertical|\bupwards?\b|\bdownwards?\b|\bgravity\b|\b(?:hits?|reach(?:es)?) the ground\b|\blaunched\b|\bfired\b|\bparticle\b"#
        private static let lifts = #"\blift|\brais|\bclimb|\bup\b|\bupwards?\b|\bhigh\b|\bheight|\bvertical|\bfall|\bdrop|\babove\b|\bshel(?:f|ves)\b|\bstairs\b|\bhoist|\bgravitational\b|\bascend"#
        private static let springs = #"\bspring|\bstretch|\bexten(?:d|sion)|\bcompress|\belastic\b"#

        private static let rules: [Rule] = [
            // Energy and work
            Rule("kinetic energy|energy", "mass:kg:m speed:m/s:v", "kinetic energy = ½ × mass × speed²", "0.5*m*v^2", "J", needs: #"kinetic"#),
            Rule("speed", "energy:J:E mass:kg:m", "speed = √(2 × kinetic energy ÷ mass)", "√(2*E/m)", "m/s", needs: #"kinetic"#),
            Rule("mass", "energy:J:E speed:m/s:v", "mass = 2 × kinetic energy ÷ speed²", "2*E/v^2", "kg", needs: #"kinetic"#),
            Rule("gravitational potential energy|energy|work done", "mass:kg:m acceleration:N/kg:g length:m:h", "gravitational potential energy = mass × gravitational field strength × height", "m*g*h", "J", needs: lifts),
            Rule("gravitational potential energy", "force:N:W length:m:h", "gravitational potential energy = weight × height", "W*h", "J", needs: #"\bweigh"#),
            Rule("height|distance", "energy:J:E mass:kg:m acceleration:N/kg:g", "height = energy ÷ (mass × gravitational field strength)", "E/(m*g)", "m", needs: lifts),
            Rule("mass", "energy:J:E acceleration:N/kg:g length:m:h", "mass = energy ÷ (gravitational field strength × height)", "E/(g*h)", "kg", needs: lifts),
            Rule("elastic potential energy|energy|work done", "stiffness:N/m:k length:m:e", "elastic potential energy = ½ × spring constant × extension²", "0.5*k*e^2", "J", needs: springs, bars: #"\bto a length\b|\boriginal|\bnatural length"#),
            Rule("extension", "stiffness:N/m:k energy:J:E", "extension = √(2 × elastic potential energy ÷ spring constant)", "√(2*E/k)", "m", needs: springs),
            Rule("spring constant", "energy:J:E length:m:e", "spring constant = 2 × elastic potential energy ÷ extension²", "2*E/e^2", "N/m", needs: springs, bars: #"\bto a length\b|\boriginal|\bnatural length"#),
            Rule("work done|energy", "force:N:F length:m:s", "work done = force × distance", "F*s", "J", bars: springs + #"|\bmoment\b|\bpivot|\bat right angles\b|\bperpendicular"#),
            Rule("force", "energy:J:E length:m:s", "force = work done ÷ distance", "E/s", "N", bars: springs + #"|\bkinetic\b.*\bpotential\b"#),
            Rule("distance|height", "energy:J:E force:N:F", "distance = work done ÷ force", "E/F", "m", bars: springs),
            // Power
            Rule("power", "energy:J:E time:s:t", "power = energy transferred ÷ time", "E/t", "W"),
            Rule("energy|work done", "power:W:P time:s:t", "energy transferred = power × time", "P*t", "J"),
            Rule("time", "energy:J:E power:W:P", "time = energy transferred ÷ power", "E/P", "s"),
            Rule("power", "force:N:F length:m:s time:s:t", "power = force × distance ÷ time", "F*s/t", "W", bars: springs),
            Rule("power", "force:N:F speed:m/s:v", "power = force × speed", "F*v", "W", bars: #"accelerat|\bfrom rest\b"#),
            Rule("power", "mass:kg:m acceleration:N/kg:g length:m:h time:s:t", "power = mass × gravitational field strength × height ÷ time", "m*g*h/t", "W", needs: lifts),
            Rule("force", "power:W:P speed:m/s:v", "force = power ÷ speed", "P/v", "N"),
            Rule("speed", "power:W:P force:N:F", "speed = power ÷ force", "P/F", "m/s"),
            // Electricity
            Rule("power", "current:A:I voltage:V:V", "power = potential difference × current", "V*I", "W"),
            Rule("power", "current:A:I resistance:Ω:R", "power = current² × resistance", "I^2*R", "W"),
            Rule("power", "voltage:V:V resistance:Ω:R", "power = potential difference² ÷ resistance", "V^2/R", "W"),
            Rule("current", "power:W:P voltage:V:V", "current = power ÷ potential difference", "P/V", "A"),
            Rule("current", "voltage:V:V resistance:Ω:R", "current = potential difference ÷ resistance", "V/R", "A"),
            Rule("current", "charge:C:Q time:s:t", "current = charge ÷ time", "Q/t", "A"),
            Rule("current", "power:W:P resistance:Ω:R", "current = √(power ÷ resistance)", "√(P/R)", "A"),
            Rule("voltage", "current:A:I resistance:Ω:R", "potential difference = current × resistance", "I*R", "V"),
            Rule("voltage", "power:W:P current:A:I", "potential difference = power ÷ current", "P/I", "V"),
            Rule("voltage", "energy:J:E charge:C:Q", "potential difference = energy transferred ÷ charge", "E/Q", "V"),
            Rule("resistance", "voltage:V:V current:A:I", "resistance = potential difference ÷ current", "V/I", "Ω"),
            Rule("resistance", "voltage:V:V power:W:P", "resistance = potential difference² ÷ power", "V^2/P", "Ω"),
            Rule("resistance", "power:W:P current:A:I", "resistance = power ÷ current²", "P/I^2", "Ω"),
            Rule("charge", "current:A:I time:s:t", "charge = current × time", "I*t", "C"),
            Rule("charge", "energy:J:E voltage:V:V", "charge = energy transferred ÷ potential difference", "E/V", "C"),
            Rule("time", "charge:C:Q current:A:I", "time = charge ÷ current", "Q/I", "s"),
            Rule("energy|work done", "charge:C:Q voltage:V:V", "energy transferred = charge × potential difference", "Q*V", "J"),
            Rule("energy|work done", "current:A:I voltage:V:V time:s:t", "energy transferred = potential difference × current × time", "V*I*t", "J"),
            Rule("energy", "current:A:I resistance:Ω:R time:s:t", "energy transferred = current² × resistance × time", "I^2*R*t", "J"),
            Rule("force", "field:T:B current:A:I length:m:l", "force = magnetic flux density × current × length", "B*I*l", "N"),
            // Forces
            Rule("force", "mass:kg:m acceleration:m/s²:a", "force = mass × acceleration", "m*a", "N", bars: #"\bupwards?\b|\blift"#),
            Rule("acceleration|deceleration", "force:N:F mass:kg:m", "acceleration = force ÷ mass", "F/m", "m/s²", bars: #"\bupwards?\b|\bweigh"#),
            Rule("mass", "force:N:F acceleration:m/s²:a", "mass = force ÷ acceleration", "F/a", "kg", bars: #"\bweigh|\bgravit"#),
            Rule("weight", "mass:kg:m acceleration:N/kg:g", "weight = mass × gravitational field strength", "m*g", "N"),
            Rule("mass", "force:N:W acceleration:N/kg:g", "mass = weight ÷ gravitational field strength", "W/g", "kg", needs: #"\bweigh|\bgravit"#),
            Rule("field strength", "force:N:W mass:kg:m", "gravitational field strength = weight ÷ mass", "W/m", "N/kg"),
            Rule("force", "stiffness:N/m:k length:m:e", "force = spring constant × extension", "k*e", "N", needs: springs, bars: #"\bto a length\b|\boriginal|\bnatural length"#),
            Rule("extension", "force:N:F stiffness:N/m:k", "extension = force ÷ spring constant", "F/k", "m"),
            Rule("spring constant", "force:N:F length:m:e", "spring constant = force ÷ extension", "F/e", "N/m", needs: springs, bars: #"\bto a length\b|\boriginal|\bnatural length|\blong\b"#),
            Rule("moment", "force:N:F length:m:d", "moment = force × distance from the pivot", "F*d", "N m"),
            Rule("force|weight", "moment:N·m:M length:m:d", "force = moment ÷ distance from the pivot", "M/d", "N"),
            Rule("distance", "moment:N·m:M force:N:F", "distance = moment ÷ force", "M/F", "m"),
            Rule("momentum", "mass:kg:m speed:m/s:v", "momentum = mass × velocity", "m*v", "kg m/s"),
            Rule("force", "momentum:kg m/s:p time:s:t", "force = change in momentum ÷ time", "p/t", "N", needs: #"\bmomentum\b[^.]*\bchang|\bchanges? (?:in|of) (?:its )?momentum\b|\bmomentum (?:increases|decreases) by\b|\bloses all (?:of )?its momentum\b"#),
            Rule("speed", "momentum:kg m/s:p mass:kg:m", "velocity = momentum ÷ mass", "p/m", "m/s"),
            Rule("mass", "momentum:kg m/s:p speed:m/s:v", "mass = momentum ÷ velocity", "p/v", "kg"),
            // Pressure
            Rule("pressure", "length:m:h density:kg/m³:ρ acceleration:N/kg:g", "pressure = depth × density × gravitational field strength", "h*ρ*g", "Pa", needs: #"\bdeep|\bdepth|\bcolumn|\bbelow|\bliquid|\bwater|\bunder"#),
            Rule("depth|height", "pressure:Pa:p density:kg/m³:ρ acceleration:N/kg:g", "depth = pressure ÷ (density × gravitational field strength)", "p/(ρ*g)", "m"),
            Rule("pressure", "mass:kg:m acceleration:N/kg:g area:m²:A", "pressure = mass × gravitational field strength ÷ area", "m*g/A", "Pa"),
            // Waves
            Rule("speed", "frequency:Hz:f length:m:λ", "wave speed = frequency × wavelength", "f*λ", "m/s", needs: #"\bwavelength|\bcrests?\b|\bwaves? (?:is|are|of length)"#),
            Rule("wavelength", "speed:m/s:v frequency:Hz:f", "wavelength = wave speed ÷ frequency", "v/f", "m"),
            Rule("frequency", "speed:m/s:v length:m:λ", "frequency = wave speed ÷ wavelength", "v/λ", "Hz", needs: #"\bwavelength"#),
            Rule("frequency", "time:s:T", "frequency = 1 ÷ time period", "1/T", "Hz", needs: #"\bperiod\b|\bone (?:complete )?(?:wave|oscillation|vibration|swing|cycle)\b"#),
            Rule("period", "frequency:Hz:f", "time period = 1 ÷ frequency", "1/f", "s"),
            // Heat
            Rule("energy", "mass:kg:m heat capacity:J/kg °C:c temperature:°C:Δ", "energy = mass × specific heat capacity × temperature change", "m*c*Δ", "J"),
            Rule("specific heat capacity", "energy:J:E mass:kg:m temperature:°C:Δ", "specific heat capacity = energy ÷ (mass × temperature change)", "E/(m*Δ)", "J/kg °C"),
            Rule("temperature change", "energy:J:E mass:kg:m heat capacity:J/kg °C:c", "temperature change = energy ÷ (mass × specific heat capacity)", "E/(m*c)", "°C"),
            Rule("mass", "energy:J:E heat capacity:J/kg °C:c temperature:°C:Δ", "mass = energy ÷ (specific heat capacity × temperature change)", "E/(c*Δ)", "kg"),
            Rule("energy", "mass:kg:m latent heat:J/kg:L", "energy = mass × specific latent heat", "m*L", "J"),
            Rule("specific latent heat", "energy:J:E mass:kg:m", "specific latent heat = energy ÷ mass", "E/m", "J/kg"),
            Rule("mass", "energy:J:E latent heat:J/kg:L", "mass = energy ÷ specific latent heat", "E/L", "kg"),
            Rule("time", "mass:kg:m heat capacity:J/kg °C:c temperature:°C:Δ power:W:P", "time = mass × specific heat capacity × temperature change ÷ power", "m*c*Δ/P", "s"),
        ]

        /// Formulas whose answer comes out in whatever units the amounts are in: km and hours give km/h, g and cm³ give g/cm³.
        private static let ownUnits: [Rule] = [
            Rule("speed", "length:s time:t", "speed = distance ÷ time", "s/t", "", bars: moving + #"|\bwavelength\b"#),
            Rule("distance|height|depth", "speed:v time:t", "distance = speed × time", "v*t", "", bars: moving),
            Rule("time", "length:s speed:v", "time = distance ÷ speed", "s/v", "", bars: moving + #"|\bwavelength\b"#),
            Rule("density", "mass:m volume:V", "density = mass ÷ volume", "m/V", ""),
            Rule("mass", "density:D volume:V", "mass = density × volume", "D*V", ""),
            Rule("volume", "mass:m density:D", "volume = mass ÷ density", "m/D", ""),
            Rule("pressure", "force:F area:A", "pressure = force ÷ area", "F/A", ""),
            Rule("force|weight", "pressure:p area:A", "force = pressure × area", "p*A", ""),
            Rule("area", "force:F pressure:p", "area = force ÷ pressure", "F/p", ""),
        ]

        func worked() -> Working? {
            stillness() ?? special() ?? table().map(inKilowattHours) ?? natural()
        }

        /// Energy that's wanted in kWh is kilowatts × hours: nothing has to go through joules.
        private func inKilowattHours(_ working: Working) -> Working {
            guard working.formula == "energy transferred = power × time", working.before.isEmpty, amounts.count == 2, let power = one("power"), let time = one("time"), let unit = Self.measure("kWh"), reading.wanted == unit, let kilowatts = Self.measure("kW") else { return working }
            var changes: [String] = []
            let sum = "\(Science.typed(size(power, in: kilowatts, &changes)))*\(Science.typed(size(time, in: Measure("h"), &changes)))"
            return Working(formula: "energy in kWh = power in kW × time in hours", why: "Use", sum: sum, unit: unit, changes: changes, also: working.also)
        }

        /// The one amount of a kind, or nil if there's none or more than one.
        func one(_ kind: String) -> Amount? { let found = all(kind); return found.count == 1 ? found[0] : nil }

        /// An amount's size in a unit, with a line saying so where it had to be changed.
        func size(_ amount: Amount, in unit: Measure, _ changes: inout [String]) -> Double {
            let value = amount.size(in: unit)
            if let measure = amount.measure, measure.name != unit.name, abs(value - amount.value) > 1e-12 * abs(value) { changes.append("\(amount.joined ?? amount.shown) is \(Science.divided(value, amount) ?? Science.shown(value)) \(unit.name).") }
            else if let joined = amount.joined, value == amount.value { changes.append("\(joined) is \(Science.divided(value, amount) ?? Science.shown(value)) \(unit.name).") }
            return value
        }

        static func measure(_ text: String) -> Measure? {
            let characters = Array(text)
            guard let (measure, end) = Measure.read(characters, at: 0), end == characters.count else { return nil }
            return measure
        }

        /// "kg m/s" and the letter: "mass:kg:m" and "heat capacity:J/kg °C:c" pulled apart.
        private static func parts(_ needs: String) -> [(kind: String, unit: String, letter: String)] {
            ScienceReading.matches(#"([a-z][a-z ]*?):(?:([^:]+):)??(\p{L})(?: |$)"#, needs).map { ($0[1].trimmingCharacters(in: .whitespaces), $0[2], $0[3]) }
        }

        /// The sum with the numbers in the letters' places.
        static func filled(_ sum: String, _ values: [String: Double]) -> String {
            var result = ""
            for character in sum { result += values[String(character)].map(Science.typed) ?? String(character) }
            return result
        }

        private func table() -> Working? {
            // One adjective changes nothing ("average"), another asks for something else ("final", "useful").
            // The total resistance or current of a circuit goes with the whole circuit, never with one lamp in it.
            let whole = #"\btotal (?:resistance|current|voltage|potential difference|power)\b"#
            let isWhole = has(whole) && !ScienceReading.has(#"\b(?:one|first|second|third|other|single|branch|either)\b"#, reading.ask)
                && (name == "energy" || !ScienceReading.has(#"\b(?:across|through|of|in|for|by) (?!(?:the |this |a )?(?:whole |power |mains |entire |electric(?:al)? |series )?(?:battery|supply|cells?|circuit|source|power pack|generator)\b)"#, reading.ask))
            if which == "total" { guard isWhole, !has(#"\b(?:two|three|four|five|six|identical|several)\b"#) else { return nil } }
            guard isPlain(but: isWhole ? whole : nil), ["", "total", "average", "mean", "constant", "electrical", "magnitude of the", "size of the", "value of the", "amount of", "gain in", "gain of", "increase in", "change in", "loss of", "loss in", "decrease in", "minimum", "resultant", "uniform", "steady"].contains(which) else { return nil }
            var amounts = amounts, before: [Step] = []
            // A length "from 10 cm to 14 cm" is an extension of 4 cm, and a temperature from 20 °C to 80 °C a change of 60 °C.
            for kind in ["temperature", "length"] where all(kind).count == 2 && (kind == "temperature" || has(Self.springs)) {
                guard let (first, last) = fromTo(all(kind)), let unit = first.measure, let other = last.measure, unit.isLike(other) else { return nil }
                let start = first.value, end = last.size(in: unit), change = ScienceReading.tidy(abs(end - start))
                before.append(Step(kind == "length" ? "Find the extension" : "Find the temperature change", kind == "length" ? "How much longer it is than before." : "From \(first.shown) to \(last.shown).", [MathLine(.symbol("\(Science.shown(max(start, end))) − \(Science.shown(min(start, end)))"), Science.plain(change), suffix: unit.name)]))
                amounts.removeAll { $0.kind == kind }
                amounts.append(Amount(value: change, written: Science.shown(change), measure: unit, kind: kind, before: "by ", after: "", place: 0..<0))
            }
            // One temperature by itself has to be the change, and not where it ends up.
            if before.isEmpty, let only = one("temperature"), !ScienceReading.has(#"\bby (?:about )?$|\b(?:rise|change|increase|drop|fall|decrease|difference)\b[^.]*$"#, only.before) { return nil }
            // A spring stretched "to 14 cm" isn't stretched by it.
            if has(Self.springs), before.isEmpty, let only = one("length"), ScienceReading.has(#"\bto (?:a |an? new |its new )?(?:length of |total length of )?$"#, only.before) { return nil }
            // Which way a weight moves matters: pushed along the floor, it isn't the force doing the work.
            if ["work done", "energy", "power"].contains(name), let force = one("force"), ScienceReading.has(#"\bweigh"#, force.before), !has(Self.lifts) { return nil }
            // Something held still, or carried along level ground, has no work done on it by the force that holds it up.
            if ["work done", "energy", "power"].contains(name), one("force") != nil, one("length") != nil, !isMoved { return nil }
            // One speed is only a change of speed if it starts or ends at rest.
            if asksChange, ["momentum", "kinetic energy", "speed"].contains(name), !has(Self.fromRest + "|" + Self.toRest) { return nil }
            // The numbers of a circuit with several things in it aren't all about one of them.
            if !isWhole, isCircuit { return nil }
            let given = amounts.map(\.kind).sorted()
            for rule in Self.rules where rule.targets.contains(name) {
                let needs = Self.parts(rule.needs)
                guard needs.map(\.kind).sorted() == given else { continue }
                if let words = rule.needsWords, !has(words) { continue }
                if let bars = rule.bars, has(bars) { continue }
                var values: [String: Double] = [:], changes: [String] = []
                for need in needs {
                    guard let amount = amounts.first(where: { $0.kind == need.kind }), let unit = Self.measure(need.unit) else { return nil }
                    // The strength of gravity is told by its unit or its name, and another acceleration isn't it.
                    let isGravity = amount.measure?.parts.contains { $0.symbol == "N" } == true || ScienceReading.has(#"\bg ?=|\bg (?:as|is)\b|gravit|free fall"#, amount.before + amount.after)
                    if need.kind == "acceleration", (need.letter == "g") != isGravity { return nil }
                    // The words have to say it's what the formula means by the letter.
                    guard let part = fits(amount, need.letter, rule) else { return nil }
                    let size = size(amount, in: unit, &changes)
                    values[need.letter] = ScienceReading.tidy(size * part.times)
                    if part.times != 1 { before.append(Step(need.letter == "d" ? "Find the distance from the pivot" : "Find the wavelength", part.why, [MathLine(.symbol("\(Science.shown(size)) \(part.times < 1 ? "÷" : "×") 2"), Science.plain(ScienceReading.tidy(size * part.times)), suffix: unit.name)])) }
                }
                // A weight and a mass may both be "force and mass" to the units.
                if rule.unit == "m/s²", name == "deceleration" || has("decelerat"), name == "acceleration" { return nil }
                return Working(formula: rule.formula, why: "Use", sum: Self.filled(rule.sum, values), unit: Self.measure(rule.unit), changes: changes, before: before)
            }
            return nil
        }

        /// Two amounts told as a change: "from 20 °C to 80 °C", "rises from … to …", "original length 10 cm … new length 14 cm".
        func fromTo(_ pair: [Amount]) -> (Amount, Amount)? {
            guard pair.count == 2 else { return nil }
            func starts(_ a: Amount) -> Bool { ScienceReading.has(#"\bfrom (?:a |an |its )?(?:\w+ ){0,4}$|\b(?:initial|original|starting|unstretched|natural|start)\b[^.]*$|^ (?:initially|at first|at the start)"#, a.before + "") || ScienceReading.has(#"^ (?:initially|at first|at the start)"#, a.after) }
            func ends(_ a: Amount) -> Bool { ScienceReading.has(#"\bto (?:a |an |its )?(?:\w+ ){0,4}$|\b(?:final|new|stretched|reaches|becomes|is now|end)\b[^.]*$"#, a.before) }
            let first = pair[0], last = pair[1]
            if starts(first), ends(last), !starts(last) { return (first, last) }
            if starts(last), !starts(first), ends(first) || !ends(last) { return (last, first) }
            return nil
        }

        // MARK: Speed, density and pressure, in the units they come in

        private func natural() -> Working? {
            guard isPlain(but: #"\btotal (?:distance|time|mass|volume|journey|force|weight|area)\b|\bhalf an hour\b|\bquarter of an hour\b"#),
                  ["", "average", "mean", "constant", "total", "steady", "uniform", "size of the", "value of the"].contains(which) else { return nil }
            var amounts = amounts, before: [Step] = []
            // How wide or how round something is isn't how far it goes.
            if ["speed", "time"].contains(name), all("length").contains(where: { ScienceReading.has(#"\b(?:width|radius|diameter|circumference|side|sides|wide) (?:is |of |length )*$"#, $0.before) || ScienceReading.has(#"^ (?:wide|in (?:radius|diameter))\b"#, $0.after) }) { return nil }
            // The volume of a cube, a box or a room from its edges, and the area of the face it stands on.
            if let solid = shape(ScienceReading.has(#"^(?:pressure|force|weight)$"#, name) ? "area" : "volume") {
                before.append(solid.step)
                amounts.removeAll { $0.kind == "length" }
                amounts.append(solid.amount)
            }
            // A stone lowered into a measuring cylinder: its volume is how far the water rises.
            if name == "density", amounts.filter({ $0.kind == "volume" }).count == 2, has(#"\b(?:reading|level|water|volume) (?:rises|rose|increases|goes up|is now|becomes)\b|\brises to\b"#) {
                let pair = amounts.filter { $0.kind == "volume" }
                guard let unit = pair[0].measure, let other = pair[1].measure, unit == other, pair[1].value > pair[0].value, ScienceReading.has(#"\bto (?:a |the )?(?:\w+ ){0,3}$|\bis now $"#, pair[1].before) else { return nil }
                let risen = ScienceReading.tidy(pair[1].value - pair[0].value)
                before.append(Step("Find the volume", "The water goes up by the volume of the object.", [MathLine(.symbol("\(pair[1].written) − \(pair[0].written)"), Science.plain(risen), suffix: unit.name)]))
                amounts.removeAll { $0.kind == "volume" }
                amounts.append(Amount(value: risen, written: Science.shown(risen), measure: unit, kind: "volume", before: "", after: "", place: 0..<0))
            }
            let given = amounts.map(\.kind).sorted()
            for rule in Self.ownUnits where rule.targets.contains(name) {
                let needs = Self.parts(rule.needs)
                guard needs.map(\.kind).sorted() == given else { continue }
                if let bars = rule.bars, has(bars) { continue }
                let used = needs.compactMap { need in amounts.first { $0.kind == need.kind } }
                guard used.count == needs.count else { return nil }
                guard let units = units(for: used) else { return nil }
                var values: [String: Double] = [:], changes: [String] = []
                for (need, amount) in zip(needs, used) {
                    guard let unit = units(amount) else { return nil }
                    values[need.letter] = size(amount, in: unit, &changes)
                }
                guard let result = units(nil) else { return nil }
                return Working(formula: rule.formula, why: "Use", sum: Self.filled(rule.sum, values), unit: result, changes: changes, before: before)
            }
            return nil
        }

        /// Which units to work in: those of the answer where it says, those of a speed or density that's given, and otherwise the ones the
        /// amounts are in. Given back as what to turn each amount into, and (for nil) what the answer comes out in.
        private func units(for used: [Amount]) -> ((Amount?) -> Measure?)? {
            let wanted = reading.wanted
            // What the answer is made of, by kind.
            let made: [String: (String, String)] = ["speed": ("length", "time"), "density": ("mass", "volume"), "pressure": ("force", "area")]
            func pieces(_ measure: Measure) -> (top: Measure, bottom: Measure)? {
                let top = measure.parts.filter { $0.power > 0 }, bottom = measure.parts.filter { $0.power < 0 }
                guard top.count == 1, bottom.count == 1 else { return nil }
                return (Measure(top), Measure(bottom.map { .init(symbol: $0.symbol, power: -$0.power) }))
            }
            // Three amounts: the one that's a rate (told or asked for), and the two it's made of.
            let kinds = ["speed": "speed", "density": "density", "pressure": "pressure"]
            guard let rate = used.first(where: { kinds[$0.kind] != nil })?.kind ?? kinds[name], let (over, under) = made[rate] else { return nil }
            var top: Measure?, bottom: Measure?
            if let told = used.first(where: { $0.kind == rate })?.measure {
                if let (a, b) = pieces(told) { top = a; bottom = b } else if rate == "pressure" { top = Measure("N"); bottom = Measure("m", 2) } else { return nil }
            } else if let wanted {
                if let (a, b) = pieces(wanted) { top = a; bottom = b } else if rate == "pressure", wanted.isLike(Measure("Pa")) { top = Measure("N"); bottom = Measure("m", 2) } else { return nil }
            }
            guard var a = top ?? used.first(where: { $0.kind == over })?.measure, var b = bottom ?? used.first(where: { $0.kind == under })?.measure else { return nil }
            if top == nil, rate == "speed", let length = a.parts.first?.symbol, let time = b.parts.first?.symbol {
                // Nobody gives a car's speed in miles per minute, or a runner's in metres per minute.
                if ["miles", "km"].contains(length), time == "min" || time == "s" && has(#"\bcar\b|\btrain\b|\bbus\b|\bcycl"#) { b = Measure("h") }
                if length == "m", time == "min" { b = Measure("s") }
                if length == "m", time == "h" { return nil }
            }
            if top == nil, rate == "density" {
                // Densities are given in g/cm³ or kg/m³, not in kg/cm³ or g/m³.
                if a == Measure("kg"), b == Measure("cm", 3) { a = Measure("g") }
                if a == Measure("g"), b == Measure("m", 3) { a = Measure("kg") }
            }
            let (over1, under1) = (a, b)
            return { [a = over1, b = under1] amount in
                guard let amount else {
                    if self.name == rate {
                        if rate == "pressure", a == Measure("N"), b == Measure("m", 2), self.reading.wanted == Measure("Pa") || self.has(#"\bpascals?\b|\bpa\b"#) { return Measure("Pa") }
                        return Measure(a.parts + b.parts.map { .init(symbol: $0.symbol, power: -$0.power) })
                    }
                    return ["length": a, "mass": a, "force": a, "time": b, "volume": b, "area": b][self.name == "distance" || self.name == "height" || self.name == "depth" ? "length" : self.name == "weight" ? "force" : self.name]
                }
                if amount.kind == over { return a }
                if amount.kind == under { return b }
                return Measure(a.parts + b.parts.map { .init(symbol: $0.symbol, power: -$0.power) }).isLike(amount.measure ?? .none) ? (rate == "pressure" && amount.measure?.parts.count == 1 ? Measure("Pa") : amount.measure) : nil
            }
        }

        /// A volume or an area from the lengths that make it: "4 cm by 5 cm by 10 cm", "a cube with sides of 2 cm", "5 m long, 4 m wide and 3 m high".
        private func shape(_ kind: String) -> (amount: Amount, step: Step)? {
            let lengths = all("length")
            guard !lengths.isEmpty, all(kind).isEmpty, let unit = lengths[0].measure, unit.parts.count == 1 else { return nil }
            let sides = lengths.map { $0.size(in: unit) }
            let raised = Measure(unit.parts[0].symbol, kind == "area" ? 2 : 3)
            func made(_ value: Double, _ sum: String, _ words: String) -> (Amount, Step) {
                (Amount(value: value, written: Science.shown(value), measure: raised, kind: kind, before: "", after: "", place: 0..<0),
                 Step(kind == "area" ? "Find the area" : "Find the volume", words, [MathLine(.symbol(sum), Science.plain(value), suffix: raised.name)]))
            }
            let isJoined = lengths.dropFirst().allSatisfy { ScienceReading.has(#"^\s*(?:by|x|×|\*)\s*$"#, $0.before) }
            let areDimensions = isJoined || (has(#"\blong\b|\blength\b"#) && has(#"\bwide\b|\bwidth\b"#) && (kind == "area" || has(#"\bhigh\b|\bheight\b|\bdeep\b|\bdepth\b|\btall\b|\bthick"#)))
            if kind == "volume" {
                if lengths.count == 1, has(#"\bcub(?:e|ic)\b"#), !has(#"\bcuboid\b"#), has(#"\b(?:sides?|edges?|lengths?)\b"#) { return made(ScienceReading.tidy(pow(sides[0], 3)), "\(Science.shown(sides[0]))³", "A cube's volume is its side cubed.") }
                guard lengths.count == 3, areDimensions, !has(#"\bcylind|\bprism|\bpyramid|\bcone\b|\bsphere|\btriang"#) else { return nil }
                return made(ScienceReading.tidy(sides[0] * sides[1] * sides[2]), sides.map(Science.shown).joined(separator: " × "), "Length × width × height.")
            }
            if lengths.count == 1, has(#"\bsquare\b(?! ?(?:cm|m\b|met|cent))"#), has(#"\bsides?\b"#) { return made(ScienceReading.tidy(sides[0] * sides[0]), "\(Science.shown(sides[0]))²", "A square's area is its side squared.") }
            guard lengths.count == 2, areDimensions, !has(#"\btriang|\bcirc"#) else { return nil }
            return made(ScienceReading.tidy(sides[0] * sides[1]), sides.map(Science.shown).joined(separator: " × "), "Length × width.")
        }
    }
}
