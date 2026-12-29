import Foundation

/// The commonest kinds of GCSE number question, each read whole: a rule here takes the question
/// apart, says what every number and every condition in it is for, and gives nothing where something
/// is left over. (`Worded` and `WordedNumber` have the longer and rarer kinds, and are tried after.)
/// Conversions, rounding, ordering, reciprocals, factors, powers, surds and standard form are here;
/// percentages, ratio, proportion and bounds have files of their own.
enum NumberWords {
    private static let known = Memo<Problem?>()

    static func problem(_ input: String) -> Problem? { known.value(for: input) { read(input) } }

    private static func read(_ input: String) -> Problem? {
        guard let question = NumberQuestion(input), !question.form.isUnknown else { return nil }
        let kinds: [(NumberQuestion) -> Problem?] = [
            rounded, ordered, larger, converted, shown, reciprocal, recurringSum, halfway, manyIn, factorQuestion, commonQuestion, primePowers, powerForm, surdForm, standardWords,
            standardStory, chained, roundedSum, NumberAsks.problem, FactorWords.problem, estimatedRoot, AccountWords.problem, InterestWords.problem, PercentWords.problem, BoundsWords.problem, RelationWords.problem, RatioWords.problem, TradeWords.problem, MoneyWords.problem, ShareWords.problem, RecipeWords.problem, SideWords.problem, ProportionWords.problem,
        ]
        for kind in kinds {
            if var problem = kind(question), let solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty {
                problem.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
                return problem
            }
        }
        return nil
    }

    // MARK: Pieces shared by the kinds

    /// A question whose answer was worked out here, with its steps.
    static func told(_ question: String, _ answer: MathLine, _ steps: [Step]) -> Problem {
        var problem = Problem(kind: .worded(question: question.replacingOccurrences(of: "/", with: "∕"), answers: [answer]), text: "", usesDecimals: false)
        problem.lead = steps
        return problem
    }
    static func told(_ question: String, _ answer: String, _ steps: [Step]) -> Problem { told(question, MathLine(.symbol(answer)), steps) }

    static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    static func every(_ pattern: String, in text: String) -> [[String]] { NumberQuestion.every(pattern, in: text) }
    static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }

    /// "work out", "what is", "write down the value of": what asks for something by name.
    static let ask = #"(?:hence,? )?(?:work out|find|calculate|what is|what's|write down|write|give|state|determine|evaluate|circle)(?: the (?:exact )?value of)?"#

    /// A line of working in plain text: "0.85 × 40 = 34".
    static func line(_ left: String, _ right: String) -> MathLine { MathLine(.symbol(left), .symbol(right)) }

    /// A number written in the question, exactly: 3/4, 2 1/2, 0.35, 45%, 3.2 × 10^4, rec(0.1,6), 1.5 million.
    static let item = #"(?:rec\(\d*\.\d*,\d+\)|-?\d+ \d+/\d+|-?\d+/\d+|-?\d+(?:\.\d+)? ?× ?10\^-?\d+|-?\d+(?:\.\d+)?(?: (?:thousand|million|billion|trillion)\b)?%?)"#

    static func size(_ written: String) -> Rational? {
        var text = written.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "£", with: "")
        if text.hasPrefix("rec(") {
            guard let found = groups(#"^rec\((\d*)\.(\d*),(\d+)\)$"#, in: text), let units = Int(found[1].isEmpty ? "0" : found[1]), let still = Int(found[2].isEmpty ? "0" : found[2]), let turning = Int(found[3]),
                  found[2].count + found[3].count <= 12 else { return nil }
            let shift = power(ten: found[2].count), nines = power(ten: found[3].count) - 1
            return Rational.make((units * shift + still) * nines + turning, shift * nines)
        }
        let isNegative = text.hasPrefix("-")
        if isNegative { text.removeFirst() }
        var size: Rational?
        if let found = groups(#"^(\d+) (\d+)/(\d+)$"#, in: text), let whole = Int(found[1]), let top = Int(found[2]), let bottom = Int(found[3]) {
            // (12 3/4 is mixed; 3 15/4 isn't how one is written.)
            guard top < bottom else { return nil }
            size = Rational.make(top, bottom).flatMap { $0 + Rational(whole) }
        } else if let found = groups(#"^(\d+)/(\d+)$"#, in: text), let top = Int(found[1]), let bottom = Int(found[2]) {
            size = Rational.make(top, bottom)
        } else if let found = groups(#"^(\d+(?:\.\d+)?) ?× ?10\^(-?\d+)$"#, in: text), let front = Rational.parse(found[1]), let index = Int(found[2]), let ten = Rational(10).power(index) {
            size = front * ten
        } else if let found = groups(#"^(\d+(?:\.\d+)?)(?: (thousand|million|billion|trillion))?(%)?$"#, in: text), let front = Rational.parse(found[1]) {
            size = front
            if !found[2].isEmpty { size = size.flatMap { $0 * Rational(["thousand": 1000, "million": 1_000_000, "billion": 1_000_000_000, "trillion": 1_000_000_000_000][found[2].lowercased()]!) } }
            if !found[3].isEmpty { size = size.flatMap { $0 / Rational(100) } }
        }
        return isNegative ? size?.negated : size
    }

    static func power(ten index: Int) -> Int { Int(pow(10, Double(index))) }

    /// A number as it's best written: whole, a decimal that ends, or a fraction.
    static func written(_ value: Rational) -> String { stops(value) ? decimal(value) : Format.number(.exact(value)) }
    static func written(_ value: Number) -> String { value.rational.map(written) ?? Format.decimal(value.double) }

    /// Whether a fraction is a decimal that comes to an end.
    static func stops(_ value: Rational) -> Bool {
        var bottom = value.denominator
        while bottom % 2 == 0 { bottom /= 2 }
        while bottom % 5 == 0 { bottom /= 5 }
        return bottom == 1
    }

    /// A fraction that ends, written out in full however long it is: 1/128 is 0.0078125.
    static func decimal(_ value: Rational) -> String {
        guard !value.isInteger else { return Format.number(.exact(value)) }
        var places = 0, scaled = value
        while !scaled.isInteger, places < 15, let next = scaled * Rational(10) { scaled = next; places += 1 }
        guard scaled.isInteger else { return Format.decimal(value.double) }
        var digits = String(abs(scaled.numerator))
        while digits.count <= places { digits = "0" + digits }
        return (value.numerator < 0 ? "−" : "") + digits.dropLast(places) + "." + digits.suffix(places)
    }

    /// A fraction bigger than one as a whole number and a fraction: 17/5 is "3 2/5".
    static func mixed(_ value: Rational) -> MathLine {
        let top = abs(value.numerator), units = top / value.denominator, left = top % value.denominator
        guard left != 0, units != 0 else { return MathLine(.number(.exact(value))) }
        return MathLine(parts: [.integer(value.numerator < 0 ? -units : units), .fraction(left, value.denominator)], relation: "")
    }
    static func mixedText(_ value: Rational) -> String { mixed(value).text.replacingOccurrences(of: "  ", with: " ") }

    /// A decimal that goes on for ever, a dot over the first and last of the digits that repeat. Nil past twelve digits.
    static func recurring(_ value: Rational) -> (dotted: String, long: String)? {
        let top = abs(value.numerator), bottom = value.denominator
        guard bottom < 1_000_000, top < Int.max / 100 else { return nil }
        var digits: [Int] = [], seen: [Int: Int] = [:], rest = top % bottom
        while rest != 0, seen[rest] == nil, digits.count < 24 {
            seen[rest] = digits.count
            rest *= 10
            digits.append(rest / bottom)
            rest %= bottom
        }
        guard rest != 0, let start = seen[rest], digits.count - start <= 12 else { return nil }
        let front = (value.numerator < 0 ? "−" : "") + "\(top / bottom)." + digits[..<start].map(String.init).joined(), turning = digits[start...].map(String.init)
        var dotted = front + turning[0] + "\u{0307}"
        if turning.count > 1 { dotted += turning.dropFirst().joined() + "\u{0307}" }
        return (dotted, front + String(repeating: turning.joined(), count: max(2, 6 / turning.count)) + "…")
    }

    static func standard(_ value: Double) -> String {
        guard value != 0 else { return "0" }
        let pieces = String(format: "%.9e", value).split(separator: "e")
        let index = Int(pieces[1]) ?? 0
        return "\(Format.decimal(Double(pieces[0]) ?? 0)) × 10\(raised(index))"
    }

    static func raised(_ index: Int) -> String {
        let digits: [Character: Character] = ["0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "-": "⁻"]
        return String(String(index).map { digits[$0] ?? $0 })
    }

    static func pounds(_ value: Double) -> String {
        let text = RoundedNumber.text(abs(value), places: 2)
        return (value < 0 ? "−£" : "£") + (text.hasSuffix(".00") ? String(text.dropLast(3)) : text)
    }

    /// What an answer is an amount of.
    enum Unit: Equatable {
        case none, percent, count(String), measure(String), coins(String)
        static let money = Unit.coins("£")
        var isMoney: Bool { if case .coins = self { true } else { false } }
    }

    /// "centimetres" as cm.
    private static func short(_ name: String) -> String { shorts[name.lowercased()] ?? name }
    private static let shorts = ["centimetres": "cm", "centimetre": "cm", "metres": "m", "metre": "m", "kilometres": "km", "kilometre": "km", "millimetres": "mm", "millimetre": "mm", "grams": "g", "gram": "g", "kilograms": "kg", "kilogram": "kg", "millilitres": "ml", "millilitre": "ml"]

    /// An amount in the middle of some working: £4.50, 35p, 2.4 kg, 1/3.
    static func said(_ value: Number, _ unit: Unit = .none) -> String {
        let size = value.isNegative ? value.negated : value, minus = value.isNegative ? "−" : ""
        let places = size.rational.flatMap { $0 * Rational(100) }?.isInteger == true
        switch unit {
        case .coins(let sign): return minus + sign + (places ? String(pounds(size.double).dropFirst()) : longhand(size))
        case .measure("p"): return written(value) + "p"
        case .measure(let long):
            let name = short(long)
            return (size.rational.map(stops) == false ? mixedText(value.rational!) : written(value)) + (name.isEmpty ? "" : " " + name)
        case .percent: return written(value) + "%"
        case .none, .count: return size.rational.map(stops) == false ? Format.number(value) : (size.rational == nil ? longhand(size) : written(value))
        }
    }
    static func said(_ value: Rational, _ unit: Unit = .none) -> String { said(.exact(value), unit) }

    /// An amount written the way the question wants it, with the step that rounds or converts it.
    /// Nil where it can't be: a number of people that isn't whole, a unit of another kind.
    static func answer(_ value: Number, _ unit: Unit = .none, _ form: NumberQuestion.Form, steps: inout [Step]) -> MathLine? {
        var value = value, unit = unit
        guard value.double.isFinite else { return nil }
        if let wanted = form.unit, wanted.contains(" and ") {
            // "in hours and minutes": the whole ones, then what's left over in the smaller unit.
            guard case .measure(let own) = unit, let a = NumberQuestion.unit(own), a.kind == "time", let exact = value.rational, exact.numerator >= 0, !form.isRounded else { return nil }
            let names = wanted.components(separatedBy: " and ")
            guard names.count == 2, let big = NumberQuestion.unit(names[0]), let small = NumberQuestion.unit(names[1]), let all = (exact * a.size).flatMap({ $0 / small.size }), all.isInteger, let many = big.size / small.size, many.isInteger else { return nil }
            let whole = all.numerator / many.numerator, over = all.numerator % many.numerator
            func count(_ n: Int, _ name: String) -> String { "\(n) \(n == 1 ? String(name.dropLast()) : name)" }
            let text = [whole > 0 ? count(whole, names[0]) : "", over > 0 ? count(over, names[1]) : ""].filter { !$0.isEmpty }.joined(separator: " ")
            if !exact.isInteger || a.size != big.size { steps.append(Step("Write it in \(wanted)", "There are \(many.numerator) \(names[1]) in \(names[0] == "hours" ? "an hour" : "a \(names[0].dropLast())").", [line("\(written(value)) \(own)", text)])
                .hinted(nil, a.size == big.size ? "Keep the whole \(names[0]), and multiply what's left over by \(many.numerator) to get \(names[1])." : "There are \(many.numerator) \(names[1]) in \(names[0] == "hours" ? "an hour" : "a \(names[0].dropLast())"). See how many whole \(names[0]) fit, and what's left over.")) }
            return MathLine(.symbol(text))
        }
        if let wanted = form.unit {
            switch unit {
            case .coins:
                if has("^(?:pence|p)$", wanted) { return value.rational.flatMap { $0 * Rational(100) }.map { MathLine(.symbol(written($0) + "p")) } }
                guard has("^(?:£|pounds?|€|euros?|dollars)$", wanted) else { return nil }
            case .measure(let own):
                if own.isEmpty { unit = .measure(wanted); break }
                guard let a = NumberQuestion.unit(own), let b = NumberQuestion.unit(wanted), a.kind == b.kind else { return nil }
                if a.size != b.size, let scale = a.size / b.size {
                    let changed = value * .exact(scale)
                    steps.append(Step("Change the units", "", [line("\(written(value)) \(own)", "\(written(changed)) \(wanted)")])
                        .hinted("Change \(own) to \(wanted)", scale.isInteger ? "1 \(own) is \(scale.numerator) \(wanted), so multiply." : scale.numerator == 1 ? "\(scale.denominator) \(own) make 1 \(wanted), so divide." : nil))
                    value = changed
                }
                unit = .measure(wanted)
            case .none, .count, .percent: return nil
            }
        }
        var suffix = "", prefix = ""
        switch unit {
        case .none: break
        case .coins(let sign): prefix = (value.isNegative ? "−" : "") + sign; if value.isNegative { value = value.negated }
        case .percent: suffix = "%"
        case .count(let noun): suffix = noun.isEmpty ? "" : " " + noun
        case .measure("p"): suffix = "p"
        case .measure(let name): suffix = name.isEmpty ? "" : " " + short(name)
        }
        if form.isStandard {
            guard value.double > 0 else { return nil }
            var front = value.double
            if form.isRounded {
                // (The figures of the number in front: 2 decimal places there, or so many figures of it all.)
                let index = -RoundedNumber.places(ofFigures: 1, in: value.double)
                let count = form.figures.map { $0 - 1 } ?? max(form.places ?? 0, 0)
                front = NSDecimalNumber(decimal: RoundedNumber.places(value.double, count - index)).doubleValue
                steps.append(Step("Round to \(form.said)", "", [MathLine(.symbol(standard(value.double)), .symbol(standard(front)), relation: "≈")]).hinted(nil, nextDigitDecides))
            }
            // (Working too big to write out is in standard form already.)
            if steps.last?.lines.last?.parts.last.map(Format.text) != standard(front) {
                steps.append(Step("Write it in standard form", "A number from 1 up to 10, times a power of ten.")
                    .hinted(nil, "Move the point to just after the first digit that isn't 0. The places it moves give the power" + (value.double < 1 ? ", with a minus because the number is less than 1." : ".")))
            }
            return MathLine(.symbol(prefix + standard(front) + suffix))
        }
        if form.isRounded {
            let places = form.places ?? RoundedNumber.places(ofFigures: form.figures ?? 3, in: value.double)
            let text = RoundedNumber.text(value.double, places: places)
            if text != written(value), text != RoundedNumber.text(value.double, places: 12) {
                steps.append(Step("Round to \(form.said)", "", [MathLine(.symbol(prefix + longhand(value) + suffix), .symbol(prefix + text + suffix), relation: "≈")]).hinted(nil, nextDigitDecides))
            }
            return MathLine(.symbol(prefix + text + suffix))
        }
        switch unit {
        case .coins:
            let text = pounds(value.double)
            if (value.rational ?? RoundedNumber.exact(value.double)).flatMap({ $0 * Rational(100) })?.isInteger != true {
                steps.append(Step("Round to the nearest \(prefix.hasSuffix("£") ? "penny" : "cent")", "Money has two decimal places.", [MathLine(.symbol(prefix + longhand(value)), .symbol(prefix + text.dropFirst()), relation: "≈")]))
            }
            return MathLine(.symbol(prefix + text.dropFirst()))
        case .count:
            guard let whole = value.integer ?? RoundedNumber.exact(value.double).flatMap({ $0.isInteger ? $0.numerator : nil }), whole >= 0 else { return nil }
            return MathLine(.symbol("\(whole)\(suffix)"))
        default: break
        }
        guard let exact = value.rational ?? RoundedNumber.exact(value.double) else { return MathLine(.symbol(Format.decimal(value.double) + suffix)) }
        if form.isPercentage, unit == .none { return exact * Rational(100) == nil ? nil : MathLine(.symbol(written((exact * Rational(100))!) + "%")) }
        if form.isMixed, abs(exact.numerator) > exact.denominator, !exact.isInteger { var mixed = mixed(exact); mixed.suffix = suffix.isEmpty ? nil : suffix.trimmingCharacters(in: .whitespaces); return mixed }
        if form.isFraction || (unit == .none && !stops(exact)) { return MathLine(.number(.exact(exact)), suffix: suffix.isEmpty ? nil : suffix.trimmingCharacters(in: .whitespaces)) }
        if stops(exact) { return MathLine(.symbol(decimal(exact) + suffix)) }
        var line = mixed(exact)
        line.suffix = suffix.trimmingCharacters(in: .whitespaces)
        return line
    }

    /// How to find a percentage or a fraction of an amount.
    static func ofWay(_ part: String) -> String {
        if part.contains("%") { return "Divide by 100 to find 1%, then multiply by the percentage." }
        if part.hasPrefix("1/") { return "Divide by the bottom of the fraction." }
        return part.contains("/") ? "Divide by the bottom of the fraction, then multiply by the top." : "“Of” means multiply."
    }

    /// "1 km is 1000 m, so multiply."
    static func unitWay(from: String, to: String) -> String? {
        guard let one = NumberQuestion.unit(from), let other = NumberQuestion.unit(to), one.kind == other.kind, let scale = one.size / other.size, scale != Rational(1) else { return nil }
        if scale.isInteger { return "1 \(from) is \(written(scale)) \(to), so multiply." }
        return scale.numerator == 1 ? "\(scale.denominator) \(from) make 1 \(to), so divide." : nil
    }

    static let nextDigitDecides = "Look at the first digit you're leaving off: five or more rounds up, and anything less leaves it as it is."

    static func longhand(_ value: Number) -> String {
        if let exact = value.rational, stops(exact) { return decimal(exact) }
        return String(format: "%.6g", value.double) + "…"
    }

    // MARK: Rounding

    /// "Round 3.4567 to 2 decimal places", "Write 0.6995 correct to 3 decimal places", "8.965 to 2dp",
    /// "What is 0.00507 rounded to 1 significant figure?", "Truncate 6.879 to 1 decimal place".
    private static func rounded(_ question: NumberQuestion) -> Problem? {
        let text = question.text
        guard text.count <= 120, has(#"\bto\b"#, text), !question.form.isRounded, !question.form.isStandard else { return nil }
        guard let found = groups(#"^(?:please )?(?:(round|write|give|express|correct|state|what is|work out|find|approximate|change|calculate|truncate)(?: off)? )?(?:the )?(?:number |decimal )?(£)?(-?\d+(?:\.\d+)?|-?\d+/\d+|-?\d+ \d+/\d+)( ?(?:\#(NumberQuestion.unitWord)|%)(?![a-z]))?(?: as a decimal)?(?: (truncated))?\#(NumberQuestion.accuracy)[.?]?$"#, in: text),
              let value = size(found[3]) else { return nil }
        let isCut = found[1].lowercased() == "truncate" || !found[5].isEmpty
        let unit = found[4].trimmingCharacters(in: .whitespaces)
        let nearest = found[6].replacingOccurrences(of: "£", with: ""), name = found[7].lowercased()
        func shown(_ text: String) -> String { found[2] + text + (unit.isEmpty ? "" : unit == "%" ? "%" : " " + unit) }
        let asked = shown(Format.number(.real(value.double)))
        // The nearest kilogram is a whole one only of a number of kilograms, and the nearest penny is hundredths only of pounds.
        if NumberQuestion.names[name] == nil, !name.isEmpty {
            guard let own = NumberQuestion.unit(unit), let wanted = NumberQuestion.unit(name), own.kind == wanted.kind, own.size == wanted.size else { return nil }
        }
        if ["penny", "pence", "pound"].contains(name) { guard !found[2].isEmpty else { return nil } }
        guard let read = NumberQuestion.accuracy(found, from: 6) else {
            // The nearest 5, 20, 0.5.
            guard let step = Rational.parse(nearest), step.numerator > 0, !isCut, let count = value / step else { return nil }
            let whole = RoundedNumber.places(count.double, 0)
            guard let size = Rational.parse(NSDecimalNumber(decimal: abs(whole)).stringValue).flatMap({ $0 * step }) else { return nil }
            let near = value.numerator < 0 ? size.negated : size
            return told("\(asked) to the nearest \(nearest)", shown(decimal(near)), [Step("Find the nearest multiple of \(nearest)", "\(asked) lies between two multiples of \(nearest); this one is nearer.")
                .hinted(nil, "Find the one just below \(asked) and the one just above. Which is closer?")])
        }
        guard read.figures == nil || !value.isZero else { return nil }
        let places = read.places ?? RoundedNumber.places(ofFigures: read.figures!, in: value.double)
        if isCut {
            // (Cut to so many figures: counted from the number's own first digit.)
            let digits = String(format: "%.11e", abs(value.double)).split(separator: "e").last.flatMap { Int($0) } ?? 0
            let count = read.places ?? (read.figures! - 1 - digits)
            let answer = RoundedNumber.text(RoundedNumber.truncated(value.double, count), places: count)
            return told("\(asked) truncated to \(read.said)", shown(answer), [Step("Cut it off", "Truncating keeps the digits up to there and drops the rest, however big the next digit is.", [line("\(asked)", shown(answer))])])
        }
        let answer = RoundedNumber.text(value.double, places: places)
        let digit = nextDigit(value.double, places)
        let why = digit.map { "The next digit is \($0), so it \($0 >= 5 ? "rounds up" : "stays as it is")." } ?? "The next digit decides: 5 or more rounds up."
        let keep = read.figures.map { "Count \($0) digit\($0 == 1 ? "" : "s") from the first that isn't a nought. " } ?? (places > 0 ? "Keep \(places) digit\(places == 1 ? "" : "s") after the point. " : "")
        return told("\(asked) to \(read.said)", shown(answer), [Step("Look at the next digit", keep + why, [MathLine(.symbol(asked), .symbol(shown(answer)), relation: "≈")])
            .hinted(nil, (keep.isEmpty ? places == 0 ? "Keep the digits before the point. " : "Keep the digits down to the place you're rounding to, and put noughts after them. " : keep) + "If the next digit is five or more, round up. If it's less, leave it.")])
    }

    private static func nextDigit(_ value: Double, _ places: Int) -> Int? {
        var from = RoundedNumber.digits(abs(value)) * (places >= 0 ? pow(Decimal(10), places + 1) : 1) / (places < 0 ? pow(Decimal(10), -places - 1) : 1), whole = Decimal()
        NSDecimalRound(&whole, &from, 0, .down)
        return NSDecimalNumber(decimal: whole).stringValue.last.flatMap { Int(String($0)) }
    }

    // MARK: Order and size

    /// An item in a list of numbers, with the unit it may carry.
    private static let listed = #"(?:rec\(\d*\.\d*,\d+\)|-?\d+ \d+/\d+|-?\d+/\d+|(?:-?\d+(?:\.\d+)? ?× ?)?-?\d+(?:\.\d+)?\^-?\d+|-?\d+(?:\.\d+)?√\d+|√\d+(?:\.\d+)?|[£]?-?\d+(?:\.\d+)?%?(?: ?\#(NumberQuestion.unitWord)\b|p\b)?|π)"#

    private static func sized(_ written: String) -> Double? {
        if let size = size(written) { return size.double }
        if let found = groups(#"^£(\d+(?:\.\d+)?)$"#, in: written) { return Double(found[1]).map { $0 * 100 } }
        if let found = groups(#"^(-?\d+(?:\.\d+)?) ?([a-z]+)$"#, in: written), let front = Double(found[1]), let unit = NumberQuestion.unit(found[2]) { return front * unit.size.double }
        guard let expr = Parser.expression(written) else { return nil }
        return expr.symbols.isEmpty ? expr.evaluate() : nil
    }

    private static func kind(_ written: String) -> String {
        if written.hasPrefix("£") { return "money" }
        return groups(#"^-?\d+(?:\.\d+)? ?([a-z]+)$"#, in: written).flatMap { NumberQuestion.unit($0[1])?.kind } ?? ""
    }

    /// "Write these numbers in order, starting with the smallest: 0.6, 1/3, 45%, 2/5".
    private static func ordered(_ question: NumberQuestion) -> Problem? {
        guard has(#"\border\b"#, question.text) else { return nil }
        let rising = #"smallest|lowest|least|lightest|shortest|coldest|cheapest|youngest|slowest"#, falling = #"largest|biggest|greatest|highest|heaviest|longest|warmest|hottest|tallest|most expensive|oldest|fastest"#
        var rest = Telling(question.text)
        // (The list comes after the words, or between "Arrange" and "in order".)
        var isRising: Bool?
        func note(_ up: Bool) -> Bool { if let known = isRising, known != up { return false }; isRising = up; return true }
        if let found = rest.take(#"\bin(?:to)? (ascending|descending|increasing|decreasing) order(?: of (?:size|value|magnitude))?"#) { isRising = has("^(?:asc|incr)", found[1]) }
        if let found = rest.take(#"\bin(?:to)? (?:numerical )?order(?: of (?:their )?(?:size|value|magnitude|mass|length|weight))?|\border(?= (?:these|the following|from))"#) { _ = found }
        if let found = rest.take(#",? ?(?:\bfrom (?:the )?)(\#(rising)|\#(falling)) to (?:the )?(?:\#(rising)|\#(falling))\b"#) { guard note(has("^(?:\(rising))$", found[1])) else { return nil } }
        while let found = rest.take(#"[,.(]? ?(?:\bstart(?:ing)?(?: from| with)?,? (?:with |from )?)?(?:the )?\b(\#(rising)|\#(falling))\b(?: (?:number|value|fraction|decimal|percentage|one|temperature|mass|length|amount)s?)?(?: first)?\)?"#) { guard note(has("^(?:\(rising))$", found[1])) else { return nil } }
        guard let isRising else { return nil }
        rest.text = rest.text.replacingOccurrences(of: #"\b(?:write|put|arrange|place|list|order|rewrite|sort)\b|\b(?:these|the|those|following|this|list|of|numbers?|fractions?|decimals?|percentages?|temperatures?|values?|cards?|masses|weights|lengths?|amounts?|integers?|directed|six|five|four|three|seven|below|and|set|down)\b|¤"#, with: " ", options: [.regularExpression, .caseInsensitive])
        // What's left is the list and nothing else.
        let body = rest.text.trimmingCharacters(in: CharacterSet(charactersIn: " .:,;"))
        let pieces = every(listed, in: body).map { $0[0].trimmingCharacters(in: .whitespaces) }
        guard pieces.count >= 3, pieces.count <= 10, body.replacingOccurrences(of: listed, with: "", options: [.regularExpression, .caseInsensitive]).range(of: #"[^\s,;.:]"#, options: .regularExpression) == nil else { return nil }
        if !body.contains(","), pieces.contains(where: { $0.filter(\.isNumber).count > 3 && !$0.contains(".") }) || pieces.contains(where: { has(#"^\d+ \d"#, $0) }) {
            // (Gaps between numbers, or inside them: there's no telling where one ends.)
            return nil
        }
        let sizes = pieces.compactMap(sized), kinds = Set(pieces.map(kind))
        guard sizes.count == pieces.count, kinds.count == 1 else { return nil }
        let items = zip(pieces, sizes).sorted { isRising ? $0.1 < $1.1 : $0.1 > $1.1 }
        for (one, next) in zip(items, items.dropFirst()) where abs(one.1 - next.1) < 1e-12 * max(1, abs(one.1)) { return nil }
        var steps: [Step] = []
        if kinds == [""], pieces.contains(where: { $0.contains(where: { "/%√^(π".contains($0) }) }) {
            steps.append(Step("Write them all as decimals", "Numbers are easiest to compare in the same form.",
                              zip(pieces, sizes).filter { $0.0 != Format.decimal($0.1) }.map { MathLine(.symbol(neat($0.0)), .symbol(shortDecimal($0.1)), relation: abs((Double(shortDecimal($0.1).replacingOccurrences(of: "−", with: "-")) ?? 0) - $0.1) < 1e-12 ? "=" : "≈") }))
        } else if kinds != [""], Set(pieces.compactMap { groups(#"([a-z£]+)"#, in: $0)?[1] }).count > 1 {
            steps.append(Step("Use the same unit for them all", "Then the numbers can be compared.", []))
        }
        let below = sizes.contains { $0 < 0 } ? "The further a number is below 0, the smaller it is. " : ""
        steps.append(Step("Put them in order", below + (pieces.contains(where: { $0.contains(".") }) ? "Compare the digits from the left, one place at a time, then write each number as it was given." : "Write each number as it was given."),
                          [MathLine(.symbol(items.map { shortDecimal($0.1) }.joined(separator: isRising ? " < " : " > ")))]))
        if kinds != [""] { steps[steps.count - 1].lines = [] }
        return told("\(isRising ? "smallest" : "largest") first", items.map { neat($0.0) }.joined(separator: ", "), steps)
    }

    private static func shortDecimal(_ value: Double) -> String { Format.decimal(NSDecimalNumber(decimal: RoundedNumber.places(value, 4)).doubleValue == value ? value : (NSDecimalNumber(decimal: RoundedNumber.places(value, abs(value) < 0.001 ? 8 : 4)).doubleValue)) }

    /// A number as it was written, with a proper minus sign and raised powers.
    static func neat(_ written: String) -> String {
        if let size = groups(#"^rec\("#, in: written).flatMap({ _ in size(written) }), let shown = recurring(size) { return shown.dotted }
        var text = written.replacingOccurrences(of: "-", with: "−")
        while let found = groups(#"\^(−?\d+)"#, in: text) { text = text.replacingOccurrences(of: found[0], with: raised(Int(found[1].replacingOccurrences(of: "−", with: "-")) ?? 0)) }
        return text
    }

    /// "Which is larger, 3/5 or 5/8?", "Which of these fractions is the smallest: 2/3, 5/8, 7/10".
    private static func larger(_ question: NumberQuestion) -> Problem? {
        guard has(#"^which\b"#, question.text),
              let found = groups(#"^which (?:number |fraction |decimal |one |of these |of the following |of )*(?:(?:numbers|fractions|decimals|two fractions|two numbers) )?(?:is|has) (?:the )?(larger|bigger|greater|smaller|less|largest|biggest|greatest|smallest)(?: (?:number|fraction|value|one))?[,:;?.]? ?(.+?)[?.]?$"#, in: question.text)
                ?? groups(#"^which of (.+?) is (?:the )?(larger|bigger|greater|smaller|less|largest|biggest|greatest|smallest)[?.]?$"#, in: question.text).map({ [$0[0], $0[2], $0[1]] }) else { return nil }
        let most = !has("^(?:smaller|less|smallest)$", found[1])
        let pieces = every(item, in: found[2]).map { $0[0] }
        guard pieces.count >= 2, pieces.count <= 6, found[2].replacingOccurrences(of: "\(item)|\\bor\\b|\\band\\b|[,; ]", with: "", options: [.regularExpression, .caseInsensitive]).isEmpty else { return nil }
        let sizes = pieces.compactMap { size($0) }
        guard sizes.count == pieces.count, let best = most ? sizes.max() : sizes.min(), sizes.filter({ $0 == best }).count == 1, let place = sizes.firstIndex(of: best) else { return nil }
        var steps: [Step] = []
        // Fractions over the same bottom; anything else as decimals.
        if pieces.allSatisfy({ has(#"^\d+/\d+$"#, $0) }), let bottom = commonBottom(sizes.map(\.denominator)), bottom < 100_000 {
            steps.append(Step("Write them with the same bottom number", "\(bottom) is a multiple of every bottom number.", zip(pieces, sizes).map { line($0, "\($1.numerator * (bottom / $1.denominator))/\(bottom)") })
                .hinted(nil, "Find a number that all the bottoms go into. Then multiply the top and bottom of each fraction by the same number."))
        } else {
            steps.append(Step("Write them as decimals", "A fraction is its top divided by its bottom, and a percentage is divided by 100.", zip(pieces, sizes).map { MathLine(.symbol(neat($0)), .symbol(shortDecimal($1.double)), relation: stops($1) ? "=" : "≈") }))
        }
        steps.append(Step("Compare them", "\(neat(pieces[place])) is the \(found[1].lowercased()).").hinted(nil, steps[0].title.hasSuffix("bottom number") ? "The bottoms are the same now, so compare the tops." : "Compare the digits from the left, one place at a time."))
        return told("which is \(found[1].lowercased())", neat(pieces[place]), steps)
    }

    static func commonBottom(_ bottoms: [Int]) -> Int? {
        var common: Int? = 1
        for bottom in bottoms { common = common.flatMap { Rational.lcm($0, bottom) } }
        return common
    }

    // MARK: Fractions, decimals and percentages

    /// "Write 3/8 as a decimal", "Convert rec(0.,27) into a fraction in its lowest terms", "Change 17/5 to a mixed number", "Express 0.004 as a percentage".
    private static func converted(_ question: NumberQuestion) -> Problem? {
        var question = question
        question.takeAccuracy()
        let ending = #"(?:(?: in| to) (?:its |their |the )?(?:simplest|lowest|simplified) (?:form|terms)|,? fully simplified)?[.?]?$"#
        let targets = #"(recurring decimal|terminating decimal|decimal number|decimal|proper fraction|improper fraction|top[- ]heavy fraction|vulgar fraction|common fraction|fraction|mixed number|mixed fraction|percentage|ordinary number|normal number)"#
        guard let found = groups(#"^(?:(?:write|express|convert|change|give|turn|what is|work out|rewrite)(?: down)? )?(?:the )?(?:number |recurring decimal |decimal |fraction |percentage |improper fraction |top-heavy fraction |mixed number )?(\#(item)) (?:as|to|into|in)(?: an?| the)? (?:equivalent |single |exact |simplified |simple )*\#(targets)\#(ending)"#, in: question.text),
              let value = size(found[1]) else { return nil }
        let target = found[2].lowercased(), given = neat(found[1]), form = question.form
        guard !form.isStandard, form.unit == nil else { return nil }
        let isPercent = found[1].hasSuffix("%"), isRecurring = found[1].hasPrefix("rec("), isFraction = found[1].contains("/")
        let hundredths = Step("A percentage is out of 100", "Divide by 100: every digit moves two places to the right.", [line(given, written(value))]).hinted("Divide it by 100", "Per cent means out of 100. Every digit moves two places to the right.")
        func rounded(_ value: Rational, _ sign: String, _ steps: [Step]) -> Problem? {
            var steps = steps
            guard let line = answer(.exact(value), sign.isEmpty ? .none : .percent, form, steps: &steps) else { return nil }
            return told("\(given) as a \(target)", line, steps)
        }
        if has("decimal", target) {
            if form.isRounded { return rounded(value, "", [isPercent ? hundredths : Step("Divide the top by the bottom", "A fraction is a division.", [MathLine(.symbol(given), .symbol(longhand(.exact(value))))])]) }
            if stops(value) {
                guard target != "recurring decimal" else { return nil }
                return told("\(given) as a decimal", decimal(value), [isPercent ? hundredths : divided(value, given)])
            }
            guard let shown = recurring(value) else { return nil }
            return told("\(given) as a decimal", shown.dotted, [Step("Divide the top by the bottom", "The remainders come back round, so the digits repeat for ever.", [line(given, shown.long)]).hinted(nil, "A fraction is a division. Keep going until a remainder comes back: from there the digits repeat."),
                                                                Step("Put dots over what repeats", "A dot goes over the first and the last digit of the part that repeats.", [line(shown.long, shown.dotted)])])
        }
        if has("ordinary|normal", target) { return told("\(given) as an ordinary number", decimal(value), [movedPoint(found[1], value)]) }
        guard !form.isRounded || target == "percentage" else { return nil }
        if target == "percentage" {
            guard !isPercent, let times = value * Rational(100) else { return nil }
            var steps = [Step("Multiply by 100", isFraction && !stops(value) ? "Divide the top by the bottom, then multiply by 100." : "A percentage is how many hundredths there are.", [line("\(given) × 100", form.isRounded || !stops(times) ? longhand(.exact(times)) : written(times))])]
            guard let line = answer(.exact(times), .percent, form, steps: &steps) else { return nil }
            return told("\(given) as a percentage", line, steps)
        }
        if target.hasPrefix("mixed") {
            guard value.denominator > 1, abs(value.numerator) > value.denominator else { return nil }
            var steps = isRecurring ? algebra(found[1], value) : []
            let units = abs(value.numerator) / value.denominator, left = abs(value.numerator) % value.denominator
            if !isRecurring, !isFraction { steps.append(Step("Write it as a fraction", isPercent ? "Put it over 100, then cancel." : "Put the digits after the point over 10, 100 or 1000, then cancel.", [MathLine(.symbol(given), .number(.exact(value)))])) }
            steps.append(Step("See how many wholes there are", "\(abs(value.numerator)) ÷ \(value.denominator) is \(units) remainder \(left): \(units) whole\(units == 1 ? "" : "s"), and \(left) out of \(value.denominator) left over.")
                .hinted(nil, "How many whole \(value.denominator)s go into the top? What's left over stays over \(value.denominator)."))
            return told("\(given) as a mixed number", mixed(value), steps)
        }
        if has("improper|heavy", target) {
            guard let parts = groups(#"^(\d+) (\d+)/(\d+)$"#, in: found[1]), let whole = Int(parts[1]), let top = Int(parts[2]), let bottom = Int(parts[3]) else { return nil }
            return told("\(given) as an improper fraction", MathLine(.fraction(whole * bottom + top, bottom)),
                        [Step("Change the whole number into the fraction's parts", "Each whole is \(bottom) parts, so \(whole) wholes are \(whole * bottom), and \(top) more.", [line("\(whole) × \(bottom) + \(top)", "\(whole * bottom + top)")])
                            .hinted("Multiply the whole number by the bottom", "Each whole is \(bottom) parts. Then add the top, and keep the bottom the same.")])
        }
        // To a fraction.
        if isRecurring { return told("\(given) as a fraction", form.isMixed ? mixed(value) : MathLine(.number(.exact(value))), algebra(found[1], value)) }
        guard !isFraction, !found[1].contains("^") else { return nil }
        let digits = found[1].replacingOccurrences(of: "%", with: "")
        let places = digits.contains(".") ? digits.split(separator: ".")[1].count : 0
        guard places + (isPercent ? 2 : 0) <= 9, places > 0 || isPercent, let top = Int(digits.replacingOccurrences(of: ".", with: "")) else { return nil }
        let bottom = power(ten: places + (isPercent ? 2 : 0))
        var steps = [Step(isPercent ? "A percentage is out of 100" : "Write it over a power of ten", isPercent ? (places > 0 ? "Make the top a whole number by multiplying the top and bottom by \(power(ten: places))." : "") : "\(places) digit\(places == 1 ? "" : "s") after the point, so it goes over \(bottom).", [line(given, "\(top)/\(bottom)")])
            .hinted(isPercent ? "Write it over a hundred" : "Use tenths, hundredths or thousandths", isPercent ? "Per cent means out of a hundred." + (places > 0 ? " Then multiply the top and bottom by \(power(ten: places)), to make the top a whole number." : "")
                : "Count the digits after the point: one means tenths, two means hundredths, three means thousandths.")]
        if bottom != value.denominator { steps.append(Step("Simplify", "Divide the top and bottom by \(bottom / value.denominator).", [MathLine(.symbol("\(top)/\(bottom)"), .number(.exact(value)))]).hinted(nil, "Find the biggest number that goes into the top and the bottom, and divide both by it.")) }
        return told("\(given) as a fraction", form.isMixed ? mixed(value) : MathLine(.number(.exact(value))), steps)
    }

    private static func divided(_ value: Rational, _ given: String) -> Step {
        // Over 10, 100 or 1000 where the bottom goes into one; long division otherwise.
        for places in 1...4 where power(ten: places) % value.denominator == 0 && value.denominator > 1 && !given.contains(" ") {
            let bottom = power(ten: places), times = bottom / value.denominator
            if times > 1 { return Step("Make the bottom \(bottom)", "Multiply the top and bottom by \(times), or divide the top by the bottom.", [MathLine(.symbol(given), .symbol("\(value.numerator * times)/\(bottom)"), .symbol(decimal(value)))])
                .hinted(nil, "Multiply the top and the bottom by the same number. Then it's easy to write as a decimal.") }
        }
        return Step("Divide the top by the bottom", "A fraction is a division.", [line(given, decimal(value))])
    }

    private static func movedPoint(_ written: String, _ value: Rational) -> Step {
        let index = groups(#"\^(-?\d+)$"#, in: written).flatMap { Int($0[1]) } ?? 0
        if index == 0 { return Step("Work out the power of 10 first", "Any number to the power 0 is 1, so nothing moves.", [line(neat(written), decimal(value))]).hinted(nil, "Any number (apart from 0) to the power 0 is 1.") }
        let count = abs(index), places = "\(count) place\(count == 1 ? "" : "s")"
        return Step("Move the digits", index < 0 ? "Multiplying by 10 to the power −\(count) is dividing by 10, \(count) time\(count == 1 ? "" : "s"): the number gets smaller." : "Multiplying by 10 to the power \(count) is multiplying by 10, \(count) time\(count == 1 ? "" : "s"): the number gets bigger.", [line(neat(written), decimal(value))])
            .hinted("Move the digits \(places)", index < 0 ? "A minus power divides by 10 that many times, so the number gets smaller." : "The power says how many times to multiply by 10, so the number gets bigger.")
    }

    /// x = 0.2727…, 100x = 27.2727…, 99x = 27: how a recurring decimal is turned into a fraction.
    private static func algebra(_ written: String, _ value: Rational) -> [Step] {
        guard let found = groups(#"^rec\((\d*)\.(\d*),(\d+)\)$"#, in: written), let whole = Int(found[1].isEmpty ? "0" : found[1]) else { return [] }
        let fixed = found[2], turning = found[3], low = power(ten: fixed.count), high = power(ten: fixed.count + turning.count)
        guard let front = Int("\(whole)\(fixed)"), let all = Int("\(whole)\(fixed)\(turning)") else { return [] }
        let tail = String(repeating: turning, count: max(2, 6 / turning.count)) + "…"
        func times(_ n: Int) -> String { n == 1 ? "x" : "\(n)x" }
        var steps = [Step("Call it x", "Write out a few of the digits that repeat, so you can line them up later.", [line("x", "\(whole).\(fixed)\(tail)")]),
                     Step("Line up the digits that repeat", low == 1 ? "Multiply by \(high), so that the digits after the point are the same as x's." : "Multiply by \(low) and by \(high), so that the digits after the point are the same in both.",
                          (low == 1 ? [] : [line(times(low), "\(front).\(tail)")]) + [line(times(high), "\(all).\(tail)")]),
                     Step("Take one from the other", "Everything after the point goes.", [line("\(times(high)) − \(times(low))", "\(all) − \(front)"), line(times(high - low), "\(all - front)")]),
                     Step("Divide by \(high - low)", "That leaves x on its own, as a fraction.", [line("x", "\(all - front)/\(high - low)")])]
        if value.denominator != high - low { steps.append(Step("Simplify", "Divide the top and bottom by \((high - low) / value.denominator).", [MathLine(.symbol("x"), .number(.exact(value)))]).hinted(nil, "Find the biggest number that goes into the top and the bottom, and divide both by it.")) }
        return steps
    }

    /// "Show that 2 1/3 × 3 3/4 = 8 3/4", "Prove algebraically that the recurring decimal 0.25̇7̇ can be written as 17/66", "Show that
    /// (5 + √3)/(2 − √3) can be written in the form a + b√3": the working is the answer, and what's said has to come out true.
    private static func shown(_ question: NumberQuestion) -> Problem? {
        let text = question.text
        guard has(#"\b(?:show|prove)\b"#, text), !question.form.isRounded else { return nil }
        let proof = #"(?:use algebra to |using algebra,? |by using algebra,? )?(?:show|prove)(?: algebraically| using algebra)?(?: that)?"#
        let equals = #"(?:=|is equal to|equals|is equivalent to|is|can be (?:written|expressed) as|has the value|as)(?: the fraction| a fraction)?"#
        if let found = groups(#"^\#(proof) (?:the )?(?:recurring decimal |decimal )?(rec\([\d.,]+\)) \#(equals) (\d+/\d+|\d+ \d+/\d+)[.?]?$"#, in: text)
            ?? groups(#"^(?:given that )?(?:let )?([a-z]) ?= ?(rec\([\d.,]+\))[.,]? \#(proof) \1 \#(equals) (\d+/\d+|\d+ \d+/\d+)[.?]?$"#, in: text).map({ [$0[0], $0[2], $0[3]] }) {
            guard let value = size(found[1]), let said = size(found[2]), value == said else { return nil }
            return told("\(neat(found[1])) = \(found[2])", found[2].contains(" ") ? mixed(said) : MathLine(.symbol(found[2])), algebra(found[1], value))
        }
        // A sum in numbers, and what it comes to.
        if let found = groups(#"^\#(proof) (.+?) ?(?:=|is equal to|equals) ?(-?[\d.,/ √]+)[.?]?$"#, in: text), !found[1].contains("="), !has("[a-z]{2}", found[1].replacingOccurrences(of: "rec(", with: "").replacingOccurrences(of: " of ", with: " ")),
           let sum = Parser.expression(found[1]), let said = Parser.expression(found[2]), sum.symbols.isEmpty, said.symbols.isEmpty, let a = sum.evaluate(), let b = said.evaluate(), abs(a - b) < 1e-9 * max(1, abs(b)) {
            guard found[1].contains(where: { "+-×÷/√^".contains($0) }) || found[1].contains(" of ") else { return nil }
            var problem = Problem(kind: .evaluate(sum), text: "", usesDecimals: found[1].contains("."))
            problem.writtenAnswer = said
            return problem
        }
        // "can be written in the form a + b√3": worked out, and it has to come out that way.
        if let found = groups(#"^\#(proof) (.+?) can be (?:written|expressed|simplified) (?:in the form|as|to) (.+?)(?:,? where .*)?[.?]?$"#, in: text), !has("[a-z]{2}", found[1]),
           let sum = Parser.expression(found[1]), sum.symbols.isEmpty, let root = groups(#"√ ?\(?(\d+)"#, in: found[2])?[1] {
            var problem = Problem(kind: .evaluate(sum), text: "", usesDecimals: false)
            guard let worked = Engine.solve(problem, angles: .degrees), let last = worked.answers.first?.parts.last else { return nil }
            let written = Format.text(last)
            guard every(#"√ ?(\d+)"#, in: written).allSatisfy({ $0[1] == root }), written.contains("√"), !written.contains("/") || found[2].contains("/") else { return nil }
            problem.text = text
            return problem
        }
        return nil
    }

    /// "Find the reciprocal of 1¼": the number turned over.
    private static func reciprocal(_ question: NumberQuestion) -> Problem? {
        guard question.text.lowercased().contains("reciprocal"), !question.form.isRounded, let found = groups(#"^\#(ask) the reciprocal of (\#(item))[.?]?$"#, in: question.text), !found[1].contains("^"),
              let value = size(found[1]), !value.isZero, let flipped = Rational(1) / value else { return nil }
        var steps: [Step] = []
        if found[1].contains(" ") || found[1].contains(".") || found[1].contains("%") { steps.append(Step("Write it as a single fraction", found[1].contains(" ") ? "Multiply the whole number by the bottom, then add the top." : found[1].contains("%") ? "Put it over 100, then cancel." : "Put the digits after the point over 10, 100 or 1000, then cancel.", [MathLine(.symbol(neat(found[1])), .number(.exact(value)))])) }
        steps.append(Step("Turn it upside down", "The reciprocal of a number is 1 divided by it: the top and bottom swap places.", [MathLine(.symbol("1 ÷ \(Format.number(.exact(value)))"), .number(.exact(flipped)))]))
        return told("the reciprocal of \(neat(found[1]))", question.form.isMixed ? mixed(flipped) : MathLine(.number(.exact(flipped))), steps)
    }

    /// "Work out rec(0.,3) × rec(0.,27). Give your answer as a fraction": each one a fraction first.
    private static func recurringSum(_ question: NumberQuestion) -> Problem? {
        guard question.text.contains("rec("), !question.form.isRounded, let found = groups(#"^(?:\#(ask) )?(\#(item)(?: ?[-+×÷] ?\#(item))+)(?: as a (?:single )?fraction)?(?: in its (?:simplest|lowest) (?:form|terms))?[.?]?$"#, in: question.text),
              let sum = Parser.expression(found[1]), let value = Simplify.run(sum).number?.rational else { return nil }
        let pieces = every(#"rec\([\d.,]+\)"#, in: found[1]).map { $0[0] }
        let steps = [Step("Write each recurring decimal as a fraction", "One digit repeating is that many ninths, two digits that many ninety-ninths.", pieces.compactMap { piece in size(piece).map { MathLine(.symbol(neat(piece)), .number(.exact($0))) } }),
                     Step("Work out the sum", found[1].contains("÷") ? "To divide by a fraction, turn it upside down and multiply." : found[1].contains("×") ? "Multiply the tops, and multiply the bottoms." : "Write the fractions over the same bottom number first.", [MathLine(sum, .number(.exact(value)))])]
        return told("the sum as a fraction", question.form.isMixed ? mixed(value) : MathLine(.number(.exact(value))), steps)
    }

    /// "Find the fraction halfway between 1/4 and 2/3."
    private static func halfway(_ question: NumberQuestion) -> Problem? {
        guard let found = groups(#"^(?:(?:what|which) (?:number|fraction|decimal|value) is|(?:\#(ask) )?(?:the |a )?(?:number|fraction|decimal|value)?)(?: that is| which is| that lies| exactly)*(?: exactly)? ?(?:halfway|half way|midway|mid-way)(?: point)? between (\#(item)) and (\#(item))[.?]?$"#, in: question.text), !question.form.isRounded,
              let a = size(found[1]), let b = size(found[2]), let sum = a + b, let half = sum / Rational(2) else { return nil }
        let isDecimal = !(found[1] + found[2]).contains("/")
        var steps = [Step("Add them", "Halfway between two numbers is their mean.", [MathLine(.symbol("\(neat(found[1])) + \(neat(found[2]))"), isDecimal ? .symbol(written(sum)) : .number(.exact(sum)))]), Step("Halve it", isDecimal ? "Divide it by 2." : "Divide it by 2. For a fraction, that's the same as doubling the bottom.")]
        if question.form.isMixed || question.form.isPercentage { guard let line = answer(.exact(half), .none, question.form, steps: &steps) else { return nil }; return told("halfway", line, steps) }
        return told("halfway between \(neat(found[1])) and \(neat(found[2]))", isDecimal ? MathLine(.symbol(written(half))) : MathLine(.number(.exact(half))), steps)
    }

    /// "How many 1/4s are there in 6?"
    private static func manyIn(_ question: NumberQuestion) -> Problem? {
        guard let found = groups(#"^how many (?:times does )?(\d+/\d+|\d+ \d+/\d+|\d*\.\d+|\d+|halves|thirds|quarters|fifths|sixths|eighths|tenths)'?s?(?: are there| are| go| fit| will go| goes)? (?:in|into|make) (\d+ \d+/\d+|\d+/\d+|\d+(?:\.\d+)?)[.?]?$"#, in: question.text), !question.form.isRounded else { return nil }
        let names = ["halves": 2, "thirds": 3, "quarters": 4, "fifths": 5, "sixths": 6, "eighths": 8, "tenths": 10]
        guard let small = names[found[1].lowercased()].flatMap({ Rational.make(1, $0) }) ?? size(found[1]), let big = size(found[2]), let count = big / small, count.isInteger else { return nil }
        return told("how many \(found[1]) in \(found[2])", "\(count.numerator)", [Step("Divide", "Dividing by a fraction is multiplying by it turned upside down.", [line("\(found[2]) ÷ \(Format.number(.exact(small)))", "\(count.numerator)")])
            .hinted("Divide \(found[2]) by \(Format.number(.exact(small)))", small.isInteger ? "How many fit in is a division." : "How many fit in is a division. Dividing by a fraction is multiplying by it turned upside down.")])
    }

    // MARK: Factors, multiples and primes

    static func primes(of n: Int) -> [Int] {
        var rest = n, factor = 2, parts: [Int] = []
        while rest > 1, factor * factor <= rest { if rest % factor == 0 { parts.append(factor); rest /= factor } else { factor += 1 } }
        if rest > 1 { parts.append(rest) }
        return parts
    }

    /// 2³ × 3²
    static func product(_ parts: [Int]) -> String {
        guard !parts.isEmpty else { return "1" }
        let counted = Dictionary(grouping: parts, by: { $0 }).mapValues(\.count)
        return counted.keys.sorted().map { "\($0)" + (counted[$0]! > 1 ? raised(counted[$0]!) : "") }.joined(separator: " × ")
    }

    private static func divisions(_ n: Int) -> [MathLine] {
        var rest = n
        return primes(of: n).map { prime in defer { rest /= prime }; return line("\(rest) ÷ \(prime)", "\(rest / prime)") }
    }

    private static func factors(of n: Int) -> [Int] { (1...n).filter { n % $0 == 0 } }

    /// "List all the factors of 28", "Write down the first five multiples of 7", "Is 91 a prime number?", "Work out the cube of 4".
    private static func factorQuestion(_ question: NumberQuestion) -> Problem? {
        let text = question.text
        guard text.count <= 160, !question.form.isRounded, has(#"factor|multiple|prime|square|cube|lcm|hcf"#, text) else { return nil }
        let start = #"^(?:write down|write|list|find|give|state|what are|work out)(?: all)?(?: of)?(?: the)?"#
        if let found = groups(#"\#(start) (?:positive )?(?:whole number )?factors of (\d+)[.?]?$"#, in: text), let n = Int(found[1]), n >= 1, n <= 10000 {
            let all = factors(of: n)
            let pairs = all.filter { $0 * $0 <= n }.map { line("\($0) × \(n / $0)", "\(n)") }
            return told("the factors of \(n)", all.map(String.init).joined(separator: ", "), [Step("Find the pairs that multiply to \(n)", "Try 1, 2, 3 and so on, until the pairs meet in the middle.", pairs).hinted(nil, "Start with 1 and the number itself, then go up one at a time until the pairs meet in the middle.")])
        }
        if let found = groups(#"\#(start) (?:positive )?common factors of (\d+)(?:,| and) (\d+)(?: and (\d+))?[.?]?$"#, in: text) {
            let numbers = found[1...3].compactMap { Int($0) }
            guard numbers.allSatisfy({ $0 >= 1 && $0 <= 10000 }) else { return nil }
            let common = factors(of: numbers[0]).filter { f in numbers.allSatisfy { $0 % f == 0 } }
            return told("common factors", common.map(String.init).joined(separator: ", "), [Step("List the factors of each", "Find them in pairs that multiply to make the number: start with 1 and the number itself.", numbers.map { line("\($0)", factors(of: $0).map(String.init).joined(separator: ", ")) }), Step("Keep the ones in every list", "A common factor goes into all of the numbers.")])
        }
        if let found = groups(#"\#(start) first (\d+|[a-z]+) multiples of (\d+)[.?]?$"#, in: text), let count = NumberQuestion.count(found[1]), count >= 1, count <= 12, let n = Int(found[2]), n >= 1 {
            return told("multiples of \(n)", (1...count).map { "\($0 * n)" }.joined(separator: ", "), [Step("Count up in \(n)s", "The multiples of \(n) are its times table, starting from \(n) itself.")])
        }
        if let found = groups(#"^is (\d+) (?:a )?prime(?: number)?[.?]?(?: (?:give a reason|explain|show)[^.?]*[.?]?)?$"#, in: text), let n = Int(found[1]), n >= 1, n < 1_000_000 {
            let parts = primes(of: n)
            if n == 1 { return told("is 1 prime", "No, 1 isn't prime", [Step("Count its factors", "A prime number has exactly two factors. 1 has only one, itself.")]) }
            if parts.count == 1 { return told("is \(n) prime", "Yes, \(n) is prime", [Step("Try dividing by the primes", "None of the primes up to √\(n) ≈ \(shortDecimal(Double(n).squareRoot())) goes into \(n), so its only factors are 1 and \(n).").hinted("Look for a number that goes into \(n)", tryPrimes)]) }
            return told("is \(n) prime", "No, \(n) isn't prime", [Step("Look for a factor", "\(n) divides by \(parts[0]), so it has more than two factors.", [line("\(parts[0]) × \(n / parts[0])", "\(n)")]).hinted("Look for a number that goes into \(n)", tryPrimes)])
        }
        if let found = groups(#"^\#(ask) (?:the )?(square|cube) of (-?\d+(?:\.\d+)?|\d+/\d+)[.?]?$"#, in: text), let base = Parser.expression(found[2]) {
            return Problem(kind: .evaluate(.power(base, .integer(found[1].lowercased() == "square" ? 2 : 3))), text: "", usesDecimals: found[2].contains("."))
        }
        // The smallest number both go into, or the largest that goes into both, however it's put.
        if let found = groups(#"^\#(ask) the (?:smallest|lowest|least|first) (?:whole |positive )?(?:number|integer)(?: that is| which is)? (?:a )?(?:common )?multiple of (?:both )?(\d+)(?:, (\d+))? and (\d+)[.?]?$"#, in: text)
            ?? groups(#"^\#(ask) the (?:smallest|lowest|least) (?:whole |positive )?(?:number|integer) that (?:both )?(\d+)(?:, (\d+))? and (\d+) (?:both |all )?(?:go|divide) into(?: exactly)?[.?]?$"#, in: text)
            ?? groups(#"^\#(ask) the (?:smallest|lowest|least) (?:whole |positive )?(?:number|integer) (?:that is|which is|that can be) (?:exactly )?divi(?:sible|ded(?: exactly)?) by (?:both )?(\d+)(?:, (\d+))? and (?:by )?(\d+)[.?]?$"#, in: text) {
            return common([found[1], found[2], found[3]].compactMap { Int($0) }, wantsFactor: false, given: nil, form: question.form)
        }
        if let found = groups(#"^\#(ask) the (?:largest|greatest|biggest|highest) (?:whole |positive )?(?:number|integer) that (?:divides(?: exactly)? into|is a factor of|goes into)(?: both)? (\d+)(?:, (\d+))? and (\d+)(?: exactly)?[.?]?$"#, in: text) {
            return common([found[1], found[2], found[3]].compactMap { Int($0) }, wantsFactor: true, given: nil, form: question.form)
        }
        return nil
    }

    private static let tryPrimes = "Try the small primes in turn, up to its square root. If one of them goes in exactly, it isn't prime."
    private static let powersOfPrimes = #"\d+(?:\^\d+)?(?: ?[×x.·] ?\d+(?:\^\d+)?)*"#

    /// 2^3 × 3^2 × 5 as its primes, or a plain whole number as its own.
    private static func primeParts(_ written: String) -> [Int]? {
        let pieces = every(#"(\d+)(?:\^(\d+))?"#, in: written)
        if pieces.count == 1, pieces[0][2].isEmpty { return Int(pieces[0][1]).flatMap { $0 >= 2 && $0 < 10_000_000_000 ? primes(of: $0) : nil } }
        var parts: [Int] = []
        for piece in pieces {
            guard let base = Int(piece[1]), base < 100_000, primes(of: base) == [base], let count = piece[2].isEmpty ? 1 : Int(piece[2]), count >= 1, count <= 40 else { return nil }
            parts += Array(repeating: base, count: count)
        }
        return parts.sorted()
    }

    static func common(_ numbers: [Int], wantsFactor: Bool, given: [(name: String, parts: [Int])]?, form: NumberQuestion.Form) -> Problem? {
        let sets = given ?? numbers.map { (name: "\($0)", parts: primes(of: $0)) }
        guard sets.count >= 2, given != nil || numbers.allSatisfy({ $0 >= 1 && $0 < 1_000_000_000 }) else { return nil }
        var chosen: [Int] = []
        for prime in Set(sets.flatMap(\.parts)).sorted() {
            let counts = sets.map { $0.parts.filter { $0 == prime }.count }
            chosen += Array(repeating: prime, count: wantsFactor ? counts.min()! : counts.max()!)
        }
        guard let value = chosen.reduce(Optional(1), { a, b in a.flatMap { Rational.multiply($0, b) } }) else { return nil }
        let name = wantsFactor ? "HCF" : "LCM"
        // (Given as primes, they're ready.)
        let steps = (given != nil ? [] : [Step("Write each as a product of primes", "Divide each one by the smallest prime that goes in, again and again, until you get to 1.", sets.map { line($0.name, product($0.parts)) })])
            + [Step(wantsFactor ? "Take the primes they share" : "Take each prime the most times it appears", wantsFactor ? "Each prime counts the fewest times it appears in any of them." : "Anything they share is only counted once.", [line(name, product(chosen))])
                .hinted(nil, wantsFactor ? "Use a prime only if it's in all of them, and use its smallest power. Then multiply them together." : "Go through every prime there is, and use its biggest power. Then multiply them together.")]
        return told("the \(name) of \(sets.map(\.name).joined(separator: " and "))", form.isIndex ? product(chosen) : "\(value)", steps)
    }

    /// "Work out the HCF of 2³ × 3² × 5 and 2² × 3⁴", "The HCF of two numbers is 6, the LCM is 72. One of the numbers is 18. Find the other."
    private static func commonQuestion(_ question: NumberQuestion) -> Problem? {
        let text = question.text
        guard has(#"\b(?:hcf|lcm)\b|\b(?:highest|greatest|lowest|least|smallest) common\b"#, text), !question.form.isRounded else { return nil }
        let factor = #"(?:highest|greatest|largest|biggest) common factor(?: \((?:hcf|gcf)\))?|hcf(?: \((?:highest|greatest) common factor\))?"#, multiple = #"(?:lowest|least|smallest) common multiple(?: \(lcm\))?|lcm(?: \((?:lowest|least) common multiple\))?"#
        // Given as primes multiplied.
        if let found = groups(#"^\#(ask) the (?:(\#(factor))|(\#(multiple))) of (?:the numbers )?(\#(powersOfPrimes))(?:, (\#(powersOfPrimes)))? and (\#(powersOfPrimes))[.?]?$"#, in: text) {
            let written = [found[3], found[4], found[5]].filter { !$0.isEmpty }, parts = written.compactMap(primeParts)
            guard parts.count == written.count else { return nil }
            return common([], wantsFactor: !found[1].isEmpty, given: zip(written, parts).map { (neat($0), $1) }, form: question.form)
        }
        // One number and both of those: HCF × LCM is the two numbers multiplied.
        if let hcf = groups(#"\b(?:\#(factor))[^.?\d]{0,60}? (?:is|=) (\d+)\b"#, in: text), let lcm = groups(#"\b(?:\#(multiple))[^.?\d]{0,60}? (?:is|=) (\d+)\b"#, in: text), let h = Int(hcf[1]), let l = Int(lcm[1]) {
            var rest = Telling(text)
            guard rest.take(NSRegularExpression.escapedPattern(for: hcf[0])) != nil, rest.take(NSRegularExpression.escapedPattern(for: lcm[0])) != nil,
                  let one = rest.take(#"\b(?:one (?:of the (?:two )?numbers|number|of them)|the (?:first|smaller|larger) number|[a-z]) (?:is|=) (\d+)"#), let a = Int(one[1]),
                  rest.take(#"\b(?:\#(ask)) (?:the )?(?:value of (?:the )?)?(?:other|second|larger|smaller)(?: number| one)?\b"#) != nil, rest.isSpent(allowing: "two|both|numbers?"), a > 0, h > 0, l % a == 0, a % h == 0,
                  let whole = Rational.multiply(h, l), whole % a == 0 else { return nil }
            let b = whole / a
            guard Rational.gcd(a, b) == h, Rational.lcm(a, b) == l else { return nil }
            return told("the other number", "\(b)", [Step("Multiply the HCF and the LCM", "The HCF times the LCM is always the two numbers multiplied together.", [line("\(h) × \(l)", "\(whole)")]), Step("Divide by the number you know", "That leaves the other one.", [line("\(whole) ÷ \(a)", "\(b)")])])
        }
        return nil
    }

    /// "Write 72 as a product of powers of its prime factors", "756 = 2² × 3³ × 7. Find the smallest whole number that 756 must be multiplied by to give a square number."
    private static func primePowers(_ question: NumberQuestion) -> Problem? {
        let text = question.text
        guard has(#"\bprime|\bsquare|\bcube|\bindex\b"#, text), !question.form.isRounded else { return nil }
        if let found = groups(#"^(?:write|express|give) (?:the number )?(\d+) as (?:a|the) product of (?:(powers) of )?(?:its |the )?(?:prime factors|primes|prime numbers)(,? (?:in|using) (?:index (?:form|notation)|powers|indices))?[.?]?$"#, in: text)
            ?? groups(#"^(?:(?:\#(ask)) )?(?:the )?prime (?:factorisation|factorization|factor decomposition|decomposition) of ()()(\d+)[.?]?$"#, in: text).map({ [$0[0], $0[3], "powers", ""] }), let n = Int(found[1]), n >= 2, n < 1_000_000_000 {
            guard !found[2].isEmpty || !found[3].isEmpty || question.form.isIndex else { return nil }
            let parts = primes(of: n)
            return told("\(n) as primes", product(parts), [Step("Divide by the smallest prime that goes in, again and again", parts.count == 1 ? "\(n) is prime already." : "The primes divided by, multiplied together, make \(n).", divisions(n) + (parts.count > 1 ? [line("\(n)", parts.map(String.init).joined(separator: " × "))] : []))
                            .hinted(nil, "Stop when you get to 1. The primes you divided by multiply together to make \(n).")]
                        + (Set(parts).count < parts.count ? [Step("Use powers", "Count how many times each prime appears: that's its power.", [line(parts.map(String.init).joined(separator: " × "), product(parts))])] : []))
        }
        // "Write 80 as a product of its prime factors. Hence find the smallest whole number n such that 80n is a cube number.": the same question said with a letter.
        if let found = groups(#"^(?:(?:write|express) (\d+) as (?:a|the) product of (?:powers of )?(?:its |the )?(?:prime factors|primes)(?:,? in index form)?\. |(?:given that )?\d+ ?= ?\#(powersOfPrimes)[.,] )?(?:hence,? |hence or otherwise,? )?(?:\#(ask)) the (?:smallest|lowest|least) (?:possible )?(?:positive )?(?:whole )?(?:number|integer|value of)?,? ?([a-z]),? (?:such that|so that|for which|that makes|if) (\d+) ?×? ?([a-z]) (?:is |a |is a )?(?:perfect )?(square|cube)(?: number)?[.?]?$"#, in: text), found[2] == found[4], let n = Int(found[3]), n >= 2, found[1].isEmpty || found[1] == found[3] {
            let start = groups(#"^(?:given that )?(\d+) ?= ?\#(powersOfPrimes)[.,] "#, in: text)?[0] ?? ""
            return primePowers(NumberQuestion("\(start)Find the smallest whole number that \(n) must be multiplied by to give a \(found[5].lowercased()) number.") ?? question)
        }
        // The smallest number to multiply by for a square (or a cube): every prime's power made even.
        guard has(#"\b(?:square|cube)(?: number)?\b"#, text), has(#"\b(?:smallest|lowest|least)\b"#, text) else { return nil }
        var rest = Telling(text)
        var given: (n: Int, parts: [Int])?, letter = ""
        if let fact = rest.take(#"^(?:given that )?(\d+|[A-Za-z]) ?= ?(\d+(?:\^\d+)?(?: ?[×x] ?\d+(?:\^\d+)?)+)[.,]?"#) {
            guard let parts = primeParts(fact[2]), let n = parts.reduce(Optional(1), { a, b in a.flatMap { Rational.multiply($0, b) } }) else { return nil }
            if let said = Int(fact[1]) { guard said == n else { return nil } } else { letter = fact[1] }
            given = (n, parts)
        }
        let isGiven = given != nil
        guard let found = rest.take(#"\#(ask) the (?:smallest|lowest|least) (?:possible )?(?:positive )?(?:whole )?(?:number|integer|value of [a-z])(?: that| which| by which)? (\d+|(?-i:[A-Z])|[a-z]) (?:must|can|should|could|needs? to|has to) be (multiplied|divided) by (?:in order )?(?:to (?:give|make|get|be|become|produce)|so that (?:the (?:answer|result|product) is|it is|it becomes)) (?:a )?(?:perfect )?(square|cube)(?: numbers?)?"#)
                ?? rest.take(#"\#(ask) the (?:smallest|lowest|least) (?:possible )?(?:positive )?(?:whole )?(?:number|integer) by which (\d+|(?-i:[A-Z])|[a-z]) (?:must|can|should|could|needs? to|has to) be (multiplied|divided) (?:in order )?(?:to (?:give|make|get|be|become|produce)|so that (?:the (?:answer|result|product) is|it is|it becomes)) (?:a )?(?:perfect )?(square|cube)(?: numbers?)?"#),
              rest.isSpent() else { return nil }
        if let n = Int(found[1]) { if let given { guard given.n == n else { return nil } } else { guard n >= 2, n < 1_000_000_000 else { return nil }; given = (n, primes(of: n)) } } else { guard !letter.isEmpty, found[1] == letter else { return nil } }
        guard let given else { return nil }
        let each = found[3].lowercased() == "square" ? 2 : 3, isTimes = found[2].lowercased() == "multiplied"
        var needed: [Int] = []
        for prime in Set(given.parts).sorted() {
            let count = given.parts.filter { $0 == prime }.count % each
            if count > 0 { needed += Array(repeating: prime, count: isTimes ? each - count : count) }
        }
        let value = needed.reduce(1, *)
        return told("make a \(found[3].lowercased()) number", "\(value)",
                    (isGiven ? [] : [Step("Write it as a product of primes", "Divide by the smallest prime that goes in, again and again, until you get to 1.", [line(found[1], product(given.parts))])]) +
                    [Step("Make every power \(each == 2 ? "even" : "a multiple of 3")", "In a \(found[3].lowercased()) number every prime appears \(each == 2 ? "an even number of times" : "in threes"). \(needed.isEmpty ? "They all do already." : "\(isTimes ? "Missing" : "Spare"): \(product(needed)).")", [line(isTimes ? "multiply by" : "divide by", "\(value)")])
                        .hinted(nil, "In a \(found[3].lowercased()) number every prime appears \(each == 2 ? "an even number of times" : "in threes"). Which ones don't here? \(isTimes ? "Multiply by what's missing" : "Divide by what's spare")." )])
    }

    // MARK: Powers and surds

    /// "Write 1/32 as a power of 2", "Write 1/81 in the form 3ⁿ", "Write 2 × 2 × 2 × 5 × 5 in index form", "Given that 2ⁿ = 32, find n".
    private static func powerForm(_ question: NumberQuestion) -> Problem? {
        let text = question.text.replacingOccurrences(of: "ⁿ", with: "^n").replacingOccurrences(of: "ˣ", with: "^x").replacingOccurrences(of: "ʸ", with: "^y")
        guard !question.form.isRounded else { return nil }
        if let found = groups(#"^(?:write|express|give) (\d+(?: ?× ?\d+)+) (?:in|using) (?:index (?:form|notation)|powers|indices)[.?]?$"#, in: text) ?? (question.form.isIndex ? groups(#"^(?:write|express|simplify|give) (\d+(?: ?× ?\d+)+)[.?]?$"#, in: text) : nil) {
            let parts = every(#"\d+"#, in: found[1]).compactMap { Int($0[0]) }
            guard parts.count >= 2, parts.allSatisfy({ $0 >= 2 }), Set(parts).count < parts.count else { return nil }
            return told("\(found[1]) in index form", product(parts), [Step("Count how many times each number appears", "The small raised number says how many of them are multiplied together.")])
        }
        if let found = groups(#"^(?:write|express|give) (?:the number )?(\d+/\d+|\d+(?:\.\d+)?|√\d+|\d+√\d+) (?:as a (?:single )?power of (\d+)|in the form (\d+)\^\(?([a-z])\)?(?:,? where [a-z] is an? [a-z ]+)?)[.?]?$"#, in: text), let base = Int(found[2].isEmpty ? found[3] : found[2]), base >= 2,
           let value = Parser.expression(found[1])?.evaluate(), value > 0 {
            guard let index = index(of: value, base) else { return nil }
            var lines: [MathLine] = []
            if index.isInteger, index.numerator < 0, let whole = Rational(base).power(-index.numerator) { lines = [line("\(base)\(raised(-index.numerator))", "\(whole.numerator)"), line("1/\(whole.numerator)", "\(base)\(raised(index.numerator))")] } else if index.isInteger { lines = [line("\(base)\(raised(index.numerator))", found[1])] }
            let shown = index.isInteger ? MathLine(.symbol("\(base)\(raised(index.numerator))")) : MathLine(.power(.integer(base), .number(.exact(index))))
            return told("\(found[1]) as a power of \(base)", shown, [Step(index.numerator < 0 ? "One over a power is a negative power" : (index.isInteger ? "Count the \(base)s multiplied together" : "A root is a fraction power"), index.isInteger ? "" : "A square root is the power one half.", lines)
                .hinted(index.numerator < 0 && index.isInteger ? "Write the bottom as a power of \(base) first" : index.isInteger ? nil : "Write the root as a power",
                        !index.isInteger ? "A square root is the power one half. Multiplying powers of the same number adds the powers." : index.numerator < 0 ? "Then 1 over that is the same power with a minus in front." : "Keep multiplying by \(base) until you get there, and count how many \(base)s you used.")])
        }
        // 2ˣ = 64, with words before it or after it that ask for x.
        guard text.contains("^") else { return nil }
        if let problem = onePower(text) { return problem }
        var rest = Telling(text)
        guard let found = rest.take(#"(?<![\d.^×÷+*/-] ?)\b(\d+|\d+/\d+)\^\(?([a-z])\)? ?= ?(\d+/\d+|\d+(?:\.\d+)?)(?![\d^]| ?[×÷+/*-])"#), let base = size(found[1]), base.numerator > 0, base != Rational(1), let value = size(found[3]), value.numerator > 0,
              rest.take(#"^\W*(?:given that|if|when|where|solve(?: the equation)?)?\W*¤\W*(?:(?:so )?(?:work out|find|write down|what is|calculate|solve)(?: the value of| to find(?: the value of)?| for)? \#(found[2])(?: (?:if|when|where|given that) ¤)?\W*)?$"#) != nil
                || rest.take(#"^\W*(?:work out|find|write down|what is|calculate)(?: the value of)? \#(found[2])(?: if| when| where| given that| so that| such that)?\W*¤\W*$"#) != nil, !rest.has("[a-z]"),
              let index = index(of: value, base) else { return nil }
        // Both sides as powers of the same number.
        var steps: [Step] = []
        if index.isInteger, base.isInteger {
            steps.append(Step("Write \(found[3]) as a power of \(found[1])", index.numerator < 0 ? "Write the bottom as a power of \(found[1]) first. One over a power is a negative power." : "Keep multiplying by \(found[1]) until you get there, and count how many \(found[1])s you used.", [line(found[3], "\(found[1])\(raised(index.numerator))")]))
        } else if base.isInteger, let root = Rational.exactRoot(base.numerator, index.denominator) {
            steps.append(Step("Write both as powers of \(root)", "Keep multiplying by \(root) until you get to each one, and count how many \(root)s you used.", [line("\(found[1])", "\(root)\(raised(index.denominator))"), line(found[3], "\(root)\(raised(index.numerator))")])
                .hinted("Write both as powers of the same number", "Look for a smaller number that \(found[1]) and \(found[3]) are both powers of."))
            steps.append(Step("Match the powers", "", [line("\(index.denominator)\(found[2])", "\(index.numerator)".replacingOccurrences(of: "-", with: "−"))])
                .hinted("Set the powers equal", "A power of a power multiplies. Both sides are powers of \(root) now, so the powers must match."))
        }
        steps.append(Step("The powers must be the same", "", [MathLine(.symbol(found[2]), .number(.exact(index)))])
            .hinted(steps.count > 1 ? "Divide by \(index.denominator)" : "Set the powers equal", steps.count > 1 ? "That leaves \(found[2]) on its own." : "Both sides are powers of the same number, so the powers must match."))
        return told("\(found[1])^\(found[2]) = \(found[3])", MathLine(.symbol(found[2]), .number(.exact(index))), steps)
    }

    /// "Write 3² ÷ 3⁶ as a single power of 3", "Write 4³ × 8 in the form 2ⁿ": the powers added and taken away, whatever comes out.
    private static func onePower(_ text: String) -> Problem? {
        func numbersIn(_ text: String) -> [Int] { every(#"-?\d+"#, in: text).compactMap { Int($0[0]) } }
        let term = #"(?:\(\d+\^-?\d+\)\^-?\d+|\d+\^-?\d+|\d+)"#, run = #"\#(term)(?: ?[×÷] ?\#(term))*"#
        guard let found = groups(#"^(?:write|express|simplify|give|work out) (\#(run)|\(?\#(run)\)? ?[/÷] ?\(?\#(run)\)?),? (?:(?:giving|leaving|writing) your answer )?(?:as a (?:single )?power of (\d+)|in the form (\d+)\^\(?[a-z]\)?(?:,? where [a-z] is an? [a-z ]+)?)[.?]?$"#, in: text), let base = Int(found[2] + found[3]), base >= 2, found[1].contains("^") else { return nil }
        // Each piece as a power of the base; what's under a line or after ÷ (…) is taken away.
        var total = 0, sum: [Int] = [], changed: [MathLine] = [], isUnder = false, sign = 1
        for piece in every(#"\(\d+\^-?\d+\)\^-?\d+|\d+\^-?\d+|\d+|[×÷/()]"#, in: found[1]).map({ $0[0] }) {
            switch piece {
            case "×": sign = 1
            case "÷", "/": sign = -1
            case "(": isUnder = sign == -1; sign = 1
            case ")": isUnder = false; sign = 1
            default:
                let numbers = every(#"-?\d+"#, in: piece).compactMap { Int($0[0]) }
                guard let first = numbers.first, first >= 2, let whole = index(of: Double(first), base), whole.isInteger, numbers.dropFirst().allSatisfy({ abs($0) <= 40 }) else { return nil }
                let power = numbers.dropFirst().reduce(whole.numerator, *)
                if first != base || numbers.count > 2 { changed.append(line(neat(piece), "\(base)\(raised(power))")) }
                let signed = (isUnder ? -1 : 1) * sign * power
                sum.append(signed); total += signed
            }
        }
        guard !sum.isEmpty, abs(total) <= 200 else { return nil }
        func shown(_ n: Int) -> String { "\(n)".replacingOccurrences(of: "-", with: "−") }
        var steps = changed.isEmpty ? [] : [Step("Write each as a power of \(base)", "Count how many \(base)s multiply together to make each one. A power of a power multiplies.", changed)]
        if sum.count > 1 {
            // (Taking away a negative power adds it.)
            let written = sum.enumerated().map { $0.offset == 0 ? shown($0.element) : ($0.element < 0 ? "− \(-$0.element)" : "+ \($0.element)") }.joined(separator: " ")
            let isAdded = !found[1].contains(where: { "÷/".contains($0) }), isOnlyDivided = !found[1].contains("×")
            steps.append(Step("Add the powers to multiply, take them away to divide", "", [line(written, shown(total))])
                .hinted(isAdded ? "Add the powers" : isOnlyDivided ? "Take the powers away" : "Add the powers for ×, take away for ÷",
                        (isAdded ? "Multiplying powers of the same number adds the powers." : isOnlyDivided ? "Dividing powers of the same number takes the second power from the first." : "That works because they're all powers of the same number.")
                            + (numbersIn(found[1]).contains { $0 < 0 } ? " Watch the minus signs." : "")))
        }
        return told("one power of \(base)", "\(base)\(total == 1 ? "" : raised(total))", steps)
    }

    /// The power that takes a base to a value, where it's a whole number or a simple fraction.
    private static func index(of value: Double, _ base: Int) -> Rational? {
        let index = log(value) / log(Double(base))
        for bottom in 1...6 {
            let top = (index * Double(bottom)).rounded()
            if abs(index - top / Double(bottom)) < 1e-10 { return Rational.make(Int(top), bottom) }
        }
        return nil
    }
    private static func index(of value: Rational, _ base: Rational) -> Rational? {
        let index = log(value.double) / log(base.double)
        guard index.isFinite else { return nil }
        for bottom in 1...6 {
            let top = (index * Double(bottom)).rounded()
            guard abs(index - top / Double(bottom)) < 1e-10, abs(top) < 200 else { continue }
            return Rational.make(Int(top), bottom)
        }
        return nil
    }

    /// "Write 4√3 in the form √n", "5√8 can be written in the form k√2. Find the value of k", "Given that a = 3 + √5, find a² in the form p + q√5".
    private static func surdForm(_ question: NumberQuestion) -> Problem? {
        let text = question.text
        guard text.contains("√"), !question.form.isRounded else { return nil }
        let whole = #"(?:,? where \#("(?:[a-z](?:, [a-z])* and )?")[a-z] (?:is|are) (?:an? |both |all )?(?:positive )?(?:whole )?(?:integers?|numbers?|constants?|prime numbers?))?"#
        if let found = groups(#"^(?:write|express) (\d+) ?√ ?(\d+) (?:in the form|as) √ ?(?-i:\(?([a-zA-Z])\)?)\#(whole)(?:[.,;]?(?: and)?(?: hence)? (?:find|work out|state|write down|give) the value of (?-i:([a-zA-Z])))?[.?]?$"#, in: text), found[4].isEmpty || found[4] == found[3], let a = Int(found[1]), let b = Int(found[2]), let square = Rational.multiply(a, a), let n = Rational.multiply(square, b) {
            let steps = [Step("Put the number under the root", "It goes in squared: \(a) is √\(square).", [line("√\(square) × √\(b)", "√\(n)")]).hinted(nil, "Square it to put it under the root: a√b is √(a² × b).")]
            return found[4].isEmpty ? told("\(a)√\(b) as one root", "√\(n)", steps) : told(found[4], line(found[4], "\(n)"), steps)
        }
        if let found = groups(#"^(.+?) (?:can be (?:written|expressed)|is written) in the form ([a-z]) ?√ ?(\d+)\#(whole)[.,]? (?:work out|find|write down|what is) the value of \2[.?]?$"#, in: text)
            ?? groups(#"^(?:write|express|simplify) (.+?),?(?: giving your answer)? in the form ([a-z]) ?√ ?(\d+)\#(whole)[.?]?$"#, in: text), !has("[a-z]{2}|[=]", found[1]),
           let sum = Parser.expression(found[1]), sum.symbols.isEmpty, let value = sum.evaluate(), let root = Int(found[3]) {
            let times = value / Double(root).squareRoot()
            guard let k = RoundedNumber.exact((times * 1e8).rounded() / 1e8), abs(k.double - times) < 1e-9 else { return nil }
            var problem = Problem(kind: .evaluate(sum), text: "", usesDecimals: false)
            guard let worked = Engine.solve(problem, angles: .degrees) else { return nil }
            if has("the value of", text) { return told("\(found[2]) in \(found[1])", MathLine(.symbol(found[2]), .number(.exact(k))), worked.steps + [Step("Read off \(found[2])", "It's the number in front of the root.", [MathLine(.symbol(neat(found[1])), .symbol("\(k == Rational(1) ? "" : Format.number(.exact(k)))√\(root)"))])]) }
            // (Only where it comes out as that root by itself.)
            guard let last = worked.answers.first?.parts.last, every(#"√(\d+)"#, in: Format.text(last)).allSatisfy({ $0[1] == found[3] }) else { return nil }
            problem.text = text
            return problem
        }
        // A letter that's a surd, and a sum in it.
        if let found = groups(#"^(?:given that )?(?-i:([a-z])) ?= ?([-\d√()+ ]+?)(?:,? and (?-i:([a-z])) ?= ?([-\d√()+ ]+?))?[.,]? (?:work out|find|calculate|write|express|show)(?: the value of)? ([a-z0-9^+×÷/()√ -]+?)(?:,? (?:giving your answer |give your answer )?in the form [a-z0-9+√ -]+?\#(whole)| in its simplest form)?[.?]?$"#, in: text), !has("[a-z]{3}", found[5]),
           let a = Parser.expression(found[2]), a.symbols.isEmpty, var sum = Parser.expression(found[5]) {
            sum = sum.substituting(found[1], with: a)
            if !found[3].isEmpty { guard let b = Parser.expression(found[4]), b.symbols.isEmpty, found[3] != found[1] else { return nil }; sum = sum.substituting(found[3], with: b) }
            guard sum.symbols.isEmpty, case .symbol? = Parser.expression(found[5]).flatMap({ $0 }) .map({ $0.contains(found[1]) ? Expr.symbol("") : .zero }) else { return nil }
            var problem = Problem(kind: .evaluate(sum), text: "", usesDecimals: false)
            problem.lead = [Step("Put in the value\(found[3].isEmpty ? "" : "s")", "Put brackets round it, so that all of it is squared or multiplied.", [MathLine(.symbol(neat(found[5])), sum)])]
            return problem
        }
        return nil
    }

    // MARK: Standard form

    /// "Write 24 million in standard form", "Half of 6 × 10⁸ in standard form", "(6 × 10⁻³) × (5 × 10⁸) in standard form".
    private static func standardWords(_ question: NumberQuestion) -> Problem? {
        let text = question.text
        if let found = groups(#"^(?:(?:write|express|give|convert|change|what is) )?(?:the number )?(\d+(?:\.\d+)?|\d+(?:\.\d+)? (?:thousand|million|billion|trillion)|\d+(?:\.\d+)? ?× ?10\^-?\d+) (?:in|into|to|using) standard form[.?]?$"#, in: text), let value = size(found[1]) ?? (Parser.expression(found[1])?.evaluate()).flatMap({ RoundedNumber.exact($0) }), value.numerator > 0 {
            let form = standard(value.double)
            guard form != neat(found[1]) else { return nil }
            var steps: [Step] = []
            if has("[a-z]", found[1]) { steps.append(Step("Write it out", "", [line(found[1], decimal(value))])
                .hinted("Write it out in full", ["thousand": "A thousand has three noughts.", "million": "A million has six noughts.", "billion": "A billion has nine noughts.", "trillion": "A trillion has twelve noughts."].first { found[1].lowercased().hasSuffix(" " + $0.key) }?.value)) }
            steps.append(Step("Write it as a number from 1 up to 10, times a power of ten", found[1].contains("×") ? "Change the number in front, and make the power bigger or smaller to match." : "Count how many places the digits move: that's the power.", [line(neat(found[1]), form)])
                .hinted(found[1].contains("×") ? "Make the number in front from 1 up to 10" : "Move the point to just after the first digit",
                        found[1].contains("×") ? "If you make the number in front smaller, make the power bigger to match. If you make it bigger, make the power smaller."
                            : "Count the places it moves: that gives the power." + (value.double < 1 ? " It's a minus power, because the number is less than 1." : "")))
            return told("\(neat(found[1])) in standard form", form, steps)
        }
        // One standard-form number divided by another, written without brackets: each is one number.
        // (Left to right would multiply by the last power of ten instead.)
        let number = #"(\d(?:\.\d+)?) ?[×x] ?10\^(-?\d+)"#
        if let found = groups(#"^(?:\#(ask) )?\(?\#(number)\)? ?(?:÷|/|divided by) ?\(?\#(number)\)?(?: (?:as an? (ordinary number)|in (standard form)))?[.?]?$"#, in: text), let a = Double(found[1]), let b = Double(found[3]), let m = Int(found[2]), let n = Int(found[4]), a >= 1, b >= 1 {
            var form = question.form
            if !found[6].isEmpty { form.isStandard = true }
            guard form.unit == nil else { return nil }
            let front = a / b, value = front * pow(10, Double(m - n))
            var steps = [Step("Divide the numbers and the powers separately", "Each number in standard form is one number, so the whole of the second is divided by.", [line("\(found[1]) ÷ \(found[3])", Format.decimal(front)), line("10\(raised(m)) ÷ 10\(raised(n))", "10\(raised(m - n))")])
                .hinted(nil, "Divide the numbers in front. For the powers of 10, take the second power from the first.")]
            let exact = Rational.parse(found[1]).flatMap { x in Rational.parse(found[3]).flatMap { x / $0 } }.flatMap { q in Rational(10).power(m - n).flatMap { q * $0 } }
            guard let line = answer(exact.map(Number.exact) ?? .real(value), .none, form, steps: &steps) else { return nil }
            return told("\(neat("\(found[1]) × 10^\(m)")) ÷ (\(neat("\(found[3]) × 10^\(n)")))", line, steps)
        }
        guard question.form.isStandard || has(#"in standard form[.?]?$"#, text) else { return nil }
        let body = text.replacingOccurrences(of: #",? (?:giving your answer )?in standard form[.?]?$"#, with: "", options: [.regularExpression, .caseInsensitive])
        guard let found = groups(#"^(?:\#(ask) )?(half of |double |twice |a (?:third|quarter|fifth|tenth) of )?([-\d.()×÷+/^√ ]+?)[.?]?$"#, in: body), found[2].contains("^"), let sum = Parser.expression(found[2]), let size = sum.evaluate(), size > 0 else { return nil }
        let times: [String: (Expr, Double)] = ["half of ": (.half, 0.5), "double ": (.two, 2), "twice ": (.two, 2), "a third of ": (.fraction(1, 3), 1.0 / 3), "a quarter of ": (.fraction(1, 4), 0.25), "a fifth of ": (.fraction(1, 5), 0.2), "a tenth of ": (.fraction(1, 10), 0.1)]
        let value = size * (times[found[1].lowercased()]?.1 ?? 1)
        var form = question.form
        form.isStandard = true
        var steps = (found[1].isEmpty ? FractionSums.standardStart(found[2]).map { [$0] } ?? [] : []) + [Step("Work it out", "", [line((found[1].isEmpty ? "" : found[1]) + neat(found[2]), Format.decimal(value))])]
        guard let line = answer(.real(value), .none, form, steps: &steps) else { return nil }
        return told("\(found[1])\(neat(found[2])) in standard form", line, steps)
    }

    /// How numbers in standard form are multiplied or divided: "Divide the numbers in front, and take one power of 10 from the other."
    private static func separately(_ isDivided: Bool, _ one: String, _ other: String) -> String {
        guard one.contains("10^") || other.contains("10^") else { return "" }
        if one.contains("10^"), other.contains("10^") { return isDivided ? " Divide the numbers in front, and take the second power of 10 from the first." : " Multiply the numbers in front, and add the powers of 10." }
        return isDivided ? "" : " Multiply the numbers, and keep the power of 10."
    }

    /// Standard form in a story of two amounts: how many times bigger, how long, the mass of so many.
    private static func standardStory(_ question: NumberQuestion) -> Problem? {
        guard question.text.contains("10^") else { return nil }
        var question = question
        question.takeAccuracy()
        var rest = Telling(question.text)
        if rest.take(#",? ?(?:give your answer )?in standard form\b"#) != nil { question.form.isStandard = true }
        let form = question.form
        let number = #"(\d+(?:\.\d+)? ?× ?10\^-?\d+|\d+(?:\.\d+)?(?: (?:thousand|million|billion))?)"#
        func value(_ written: String) -> Number? { size(written).map(Number.exact) ?? Parser.expression(written)?.evaluate().map(Number.real) }
        func finish(_ value: Number?, _ unit: Unit, _ steps: [Step], _ what: String) -> Problem? {
            var steps = steps
            guard let value, value.double > 0, let line = answer(value, unit, form, steps: &steps) else { return nil }
            return told(what, line, steps)
        }
        // "How many times bigger is 8 × 10⁷ than 2 × 10³?": the two of them right there.
        if let two = groups(#"^how many times (?:bigger|larger|greater|as (?:big|large|great)) (?:is|as) \#(number) (?:than|as|is) \#(number)[?.]?$"#, in: rest.text), let first = value(two[1]), let second = value(two[2]) {
            let isTurned = has(#"\bas \#(number) is\b"#, rest.text) || first.double < second.double
            guard !isTurned else { return nil }
            return finish(first / second, .none, [Step("Divide the bigger by the smaller", "How many times bigger one is than the other is a division." + separately(true, two[1], two[2]), [line("(\(neat(two[1]))) ÷ (\(neat(two[2])))", longhandReal(first / second))])], "how many times bigger")
        }
        // "How many times bigger is A than B?": the first named over the second.
        if let asked = rest.take(#"\bhow many times (?:as )?(?:bigger|larger|greater|heavier|longer|further|farther|more massive|wider|higher|faster|brighter|big|large|heavy|far|more)(?: (?:is|was|does|than|from)\b)? ?(.+?) (?:than|as) (.+?)[?.]?$"#) {
            let facts = every(#"([A-Za-z][A-Za-z' ]*?) (?:is|was|has a [a-z]+ of|has|=) (?:about |approximately |roughly )?\#(number) ?([a-z²³/^0-9]*)"#, in: rest.text)
            guard facts.count == 2, facts[0][3].lowercased() == facts[1][3].lowercased(), let first = value(facts[0][2]), let second = value(facts[1][2]) else { return nil }
            // Which is which: the words each amount is said of that the other isn't.
            // (A capital by itself is a name: "country A".)
            func words(_ text: String) -> Set<String> { Set(text.split(whereSeparator: { !$0.isLetter }).map { $0.count == 1 && $0.first!.isUppercase ? "·" + $0 : $0.lowercased() }.filter { $0.count >= 3 || $0.hasPrefix("·") }) }
            let own = [words(facts[0][1]).subtracting(words(facts[1][1])), words(facts[1][1]).subtracting(words(facts[0][1]))]
            let a = words(asked[1]), b = words(asked[2])
            guard !own[0].isEmpty, !own[1].isEmpty else { return nil }
            let isFirst = !a.isDisjoint(with: own[0]) && a.isDisjoint(with: own[1]) && b.isDisjoint(with: own[0]), isSecond = !a.isDisjoint(with: own[1]) && a.isDisjoint(with: own[0]) && b.isDisjoint(with: own[1])
            guard isFirst != isSecond else { return nil }
            for fact in facts { _ = rest.take(NSRegularExpression.escapedPattern(for: fact[0])) }
            guard rest.isSpent() else { return nil }
            let (top, bottom, over, under) = isFirst ? (first, second, facts[0][2], facts[1][2]) : (second, first, facts[1][2], facts[0][2])
            return finish(top / bottom, .none, [Step("Divide the bigger by the smaller", "How many times bigger one is than the other is a division." + separately(true, over, under), [line("(\(neat(over))) ÷ (\(neat(under)))", longhandReal(top / bottom))])], "how many times bigger")
        }
        // "Work out the difference between the areas", "How much further is…": one take away the other.
        let facts = every(#"\b(?:is|was|has|of|weighs|travels(?: at)?|=) (?:about |approximately |roughly )?\#(number)(?: ([a-zμ]+(?:[²³]|\^[23])?(?:/[a-z]+)?)\b)?"#, in: rest.text)
        if facts.count == 2, facts[0][2].lowercased() == facts[1][2].lowercased(), let a = value(facts[0][1]), let b = value(facts[1][1]) {
            var left = rest
            if left.take(#"\#(ask) (?:the )?(difference|total|sum)(?: (?!number)[a-z]+)?(?: (?:between|in|of)[^.?]*)?[.?]?$"#) != nil {
                let isSum = has(#"\#(ask) (?:the )?(?:total|sum)\b"#, rest.text)
                for fact in facts { _ = left.take(NSRegularExpression.escapedPattern(for: fact[0])) }
                guard left.isSpent() else { return nil }
                let big = a.double >= b.double ? 0 : 1, result = isSum ? a + b : (big == 0 ? a - b : b - a)
                return finish(result, unit(facts[0][2]), [Step(isSum ? "Add them" : "Take the smaller from the bigger", "Write them with the same power of ten first, or as ordinary numbers.", [line("\(neat(facts[big][1])) \(isSum ? "+" : "−") \(neat(facts[1 - big][1]))", longhandReal(result))])], isSum ? "the total" : "the difference")
            }
        }
        // "The mass of an atom is 2 × 10⁻²³ g. How many atoms are there in 50 g?": how many of one thing go into so much.
        if let one = groups(#"^(?:the )?(?:mass|weight) of (?:a|an|one|1|each) (?:single )?([a-z]+(?: (?!is\b|of\b)[a-z]+)?)(?: of ([a-z]+))? is (?:about |approximately )?\#(number) ?(\#(NumberQuestion.unitWord))[.,] how many (?:of (?:these|the) )?([a-z]+(?: (?!are\b|is\b)[a-z]+)?)(?: of ([a-z]+))? (?:are|would|will)(?: there| be)*(?: needed)?(?: in| have a mass of| to make| make) \#(number) ?(\#(NumberQuestion.unitWord))(?: of ([a-z]+))?[.?]?$"#, in: rest.text),
           let each = value(one[3]), let all = value(one[7]), let a = NumberQuestion.unit(one[4]), let b = NumberQuestion.unit(one[8]), a.kind == b.kind, !PercentWords.words(one[1] + " " + one[2]).isDisjoint(with: PercentWords.words(one[5] + " " + one[6])), let change = b.size / a.size {
            let inside = all * .exact(change)
            var steps = change == Rational(1) ? [] : [Step("Use the same unit", "Change the \(one[8]) to \(one[4]), to match the mass of one.", [line("\(neat(one[7])) \(one[8])", "\(longhandReal(inside)) \(one[4])")])]
            steps.append(Step("Divide by the mass of one", "How many fit into the whole mass is a division." + separately(true, change == Rational(1) ? one[7] : "", one[3]), [line("\(change == Rational(1) ? neat(one[7]) : longhandReal(inside)) ÷ (\(neat(one[3])))", longhandReal(inside / each))]))
            return finish(inside / each, .none, steps, "how many")
        }
        // "It travels 7.8 × 10⁷ km in 2 × 10³ hours. Work out its average speed."
        if let found = groups(#"\b(?:travels|travelled|flies|flew|moves|moved|goes|went|covers|covered) (?:a distance of )?(?:about )?\#(number) ?(km|m|miles|metres|kilometres) in (?:a time of )?\#(number) ?(hours?|seconds?|h|s)[.,]"#, in: rest.text), let far = value(found[1]), let time = value(found[3]) {
            var left = rest
            _ = left.take(NSRegularExpression.escapedPattern(for: found[0]))
            let length = found[2].hasPrefix("mi") ? "miles" : found[2].hasPrefix("k") ? "km" : "m", per = found[4].hasPrefix("h") ? "h" : "s"
            if let asked = left.take(#"\#(ask) (?:the |its |his |her )?(?:average )?speed(?: of (?:the )?[a-z ]+?)?(?:,? in ([a-z/ ]+))?[.?]?$"#), left.isSpent(), form.unit == nil || form.unit == "\(length)/\(per)" {
                let named = asked[1].lowercased().replacingOccurrences(of: "kilometres", with: "km").replacingOccurrences(of: "metres", with: "m").replacingOccurrences(of: " per hour", with: "/h").replacingOccurrences(of: " per second", with: "/s")
                let unit = length == "miles" ? (per == "h" ? "mph" : "miles/s") : "\(length)/\(per)"
                guard named.isEmpty || named == unit || named == "miles/h" && unit == "mph" else { return nil }
                var plain = form; plain.unit = nil
                var steps = [Step("Speed is distance ÷ time", "", [line("(\(neat(found[1]))) ÷ (\(neat(found[3])))", longhandReal(far / time))]).hinted("Divide the distance by the time", "Speed is distance ÷ time." + separately(true, found[1], found[3]))]
                guard let speed = far / time, let answer = answer(speed, .measure(unit), plain, steps: &steps) else { return nil }
                return told("the average speed", answer, steps)
            }
        }
        // "The area of a country is 2.4 × 10⁵ km². Its population is 6 × 10⁷. Work out the number of people per km²."
        if let area = groups(#"\b(?:area|size)(?: of [a-z ]+?)? (?:is|of) (?:about )?\#(number) ?(km²|km\^2|square (?:kilometres|km|miles))"#, in: rest.text), let people = groups(#"\bpopulation(?: of (?!\d)[a-z ]+?)? (?:is|of|was) (?:about )?\#(number)(?! ?(?:km|m|square))"#, in: rest.text), let a = value(area[1]), let p = value(people[1]) {
            var left = rest
            _ = left.take(NSRegularExpression.escapedPattern(for: area[0])); _ = left.take(NSRegularExpression.escapedPattern(for: people[0]))
            if left.take(#"\#(ask) (?:the )?(?:(?:average |mean )?number of people (?:per|for each|in each|for every) (?:km²|km\^2|square (?:kilometre|km|mile))|population density)(?: of [a-z ]+?)?(?:,? in people (?:per|/) ?(?:km²|km\^2|square (?:kilometre|km|mile)))?[.?]?$"#) != nil, left.isSpent() {
                return finish(p / a, .none, [Step("Divide the people by the area", "“Per” means share the people out over each square." + separately(true, people[1], area[1]), [line("(\(neat(people[1]))) ÷ (\(neat(area[1])))", longhandReal(p / a))])], "people for each square")
            }
        }
        // "Light travels at 3 × 10⁸ m/s. How long does it take to travel 1.5 × 10¹¹ m?", "How far does it travel in 500 seconds?"
        if let speed = groups(#"^[^.?]*?\b(?:at|speed (?:of [a-z ]+ )?(?:is|of)|travels) (?:a speed of |about |approximately )?\#(number) ?(m|km|miles|metres|kilometres)(?:/| per )(s|h|second|hour)\b[.,]"#, in: rest.text), let v = value(speed[1]) {
            let own = [speed[2].first == "m" && speed[2] != "miles" ? "m" : speed[2].hasPrefix("k") ? "km" : "miles", speed[3].hasPrefix("s") ? "s" : "h"]
            var left = rest
            _ = left.take(NSRegularExpression.escapedPattern(for: speed[0]))
            if let asked = left.take(#"\bhow (long|far|many (?:seconds|hours|metres|kilometres|miles)) (?:does|will|would) [^.?\d]*?\#(number) ?(m|km|miles|metres|kilometres|s|h|seconds?|minutes?|hours?)\b[^.?\d]*[.?]?$"#), left.isSpent(), var amount = value(asked[2]) {
                // (Minutes, at so many metres a second.)
                var change: [Step] = []
                if asked[3].hasPrefix("minute"), let seconds = Rational.make(own[1] == "s" ? 60 : 1, own[1] == "s" ? 1 : 60) {
                    let inSpeeds = amount * .exact(seconds)
                    change = [Step("Change the minutes to \(own[1] == "s" ? "seconds" : "hours")", "", [line("\(neat(asked[2])) \(own[1] == "s" ? "×" : "÷") 60", longhandReal(inSpeeds))]).hinted(nil, "The speed is for each \(own[1] == "s" ? "second, and there are 60 seconds in a minute" : "hour, and there are 60 minutes in an hour").")]
                    amount = inSpeeds
                }
                let given = !change.isEmpty ? own[1] : asked[3].hasPrefix("k") ? "km" : asked[3].hasPrefix("mi") ? "miles" : asked[3].hasPrefix("m") ? "m" : asked[3].hasPrefix("s") ? "s" : "h"
                let named = asked[1].lowercased(), isLong = named == "long" || has("seconds|hours", named)
                // (In the speed's own units, or it isn't this one step.)
                guard given == (isLong ? own[0] : own[1]), !named.contains("many ") || named.hasSuffix(isLong ? (own[1] == "s" ? "seconds" : "hours") : ["m": "metres", "km": "kilometres", "miles": "miles"][own[0]]!) else { return nil }
                if isLong { return finish(amount / v, .measure(own[1] == "s" ? "seconds" : "hours"), [Step("Time is distance ÷ speed", "", [line("(\(neat(asked[2]))) ÷ (\(neat(speed[1])))", longhandReal(amount / v))]).hinted("Divide the distance by the speed", "Time is distance ÷ speed." + separately(true, asked[2], speed[1]))], "how long") }
                return finish(v * amount, .measure(own[0]), change + [Step("Distance is speed × time", "", [line("\(neat(speed[1])) × \(change.isEmpty ? neat(asked[2]) : longhandReal(amount))", longhandReal(v * amount))]).hinted("Multiply the speed by the time", "Distance is speed × time." + separately(false, speed[1], change.isEmpty ? asked[2] : ""))], "how far")
            }
        }
        // "There are 6.02 × 10²³ atoms in one mole. How many atoms are there in 5 moles?"
        if let one = groups(#"\bthere are (?:about |approximately )?\#(number) ([a-z]+(?: [a-z]+)?) in (?:a|an|one|1|each|every) ([a-z]+)(?: of [a-z]+)?[.,]"#, in: rest.text), let each = value(one[1]),
           let asked = groups(#"\bhow many ([a-z]+(?: [a-z]+)?) (?:are|would|will)(?: there)?(?: be)? in \#(number) ([a-z]+)(?: of [a-z]+)?[.?]?$"#, in: rest.text), let count = value(asked[2]), one[2].lowercased() == asked[1].lowercased() {
            func stem(_ word: String) -> String { word.lowercased().hasSuffix("s") ? String(word.lowercased().dropLast()) : word.lowercased() }
            var left = rest
            guard stem(one[3]) == stem(asked[3]), left.take(NSRegularExpression.escapedPattern(for: one[0])) != nil, left.take(NSRegularExpression.escapedPattern(for: asked[0])) != nil, left.isSpent() else { return nil }
            return finish(each * count, .none, [Step("Multiply by how many there are", "You know how many are in one." + separately(false, one[1], asked[2]), [line("\(neat(one[1])) × \(neat(asked[2]))", longhandReal(each * count))])], "how many")
        }
        // One of them, and how many: "A grain has a mass of 6.5 × 10⁻⁴ g. Work out the total mass of 8000 grains."
        if let one = groups(#"\b(?:a|an|one|each|the|1) ([a-z]+(?: [a-z]+){0,4}?) (?:is|weighs|has|has an? [a-z]+(?: [a-z]+)? of|contains|travels|does|can do|are|makes|=) (?:about |approximately )?\#(number)(?: ([a-zμ]+(?:[²³]|\^[23])?))?\b"#, in: rest.text), let each = value(one[2]),
           let asked = groups(#"(?:\#(ask)|how (?:many|much|far|long|thick|high|tall|heavy)) [^.?]*?\b\#(number) ([a-z]+(?: [a-z]+)?)[^.?]*[.?]?$"#, in: rest.text), let count = value(asked[1]) {
            // The same thing both times.
            func stem(_ word: Substring) -> String { word.hasSuffix("s") ? String(word.dropLast()) : String(word) }
            let first = Set(one[1].lowercased().split(separator: " ").map(stem)).subtracting(["the", "of", "a", "an", "mass", "in"]), second = asked[2].lowercased().split(separator: " ").map(stem)
            var left = rest
            guard let thing = second.last(where: { first.contains($0) }), !thing.isEmpty, left.take(NSRegularExpression.escapedPattern(for: one[0])) != nil,
                  left.take(NSRegularExpression.escapedPattern(for: asked[0])) != nil, left.isSpent(), !has(#"\b(?:left|remain|difference|more|less|percentage|average|each|per)\b"#, asked[0]) else { return nil }
            // (Asked in the unit it was given in, or no other named.)
            if let named = groups(#"\bin (\#(NumberQuestion.unitWord))\b"#, in: asked[0]) { guard let a = NumberQuestion.unit(named[1]), let b = NumberQuestion.unit(one[3]), a.kind == b.kind, a.size == b.size else { return nil } }
            let result = each * count
            return finish(result, unit(one[3]), [Step("Multiply by how many there are", "You know the amount for one." + separately(false, one[2], asked[1]), [line("\(neat(one[2])) × \(neat(asked[1]))", longhandReal(result))])], "the total")
        }
        return nil
    }

    private static func unit(_ word: String) -> Unit { NumberQuestion.unit(word.replacingOccurrences(of: #"[²³]|\^[23]"#, with: "", options: .regularExpression)) == nil ? .none : .measure(word.replacingOccurrences(of: "^2", with: "²").replacingOccurrences(of: "^3", with: "³")) }

    private static func longhandReal(_ value: Number?) -> String { value.map { $0.rational.map { stops($0) ? decimal($0) : longhand(.exact($0)) } ?? Format.decimal($0.double) } ?? "" }

    // MARK: One step after another

    /// "Increase 80 by 25% and then decrease the answer by 10%", "Find 15% of 60. Add 12 to your answer", "Work out the difference between 20% of 80 and 15% of 60".
    private static func chained(_ question: NumberQuestion) -> Problem? {
        let text = question.text
        guard text.count <= 160, question.form.unit == nil else { return nil }
        let number = #"£?\d+(?:\.\d+)?"#
        func portion(_ found: [String], _ at: Int) -> (value: Number, said: String)? {
            // "30% of 80", "3/4 of 60", "12 × 5", "80"
            guard let b = size(found[at + 1]) else { return nil }
            if found[at].isEmpty { return (.exact(b), found[at + 1]) }
            guard let a = size(found[at]), let product = a * b else { return nil }
            return (.exact(product), "\(found[at]) of \(found[at + 1])")
        }
        let isMoney = text.contains("£")
        func finish(_ value: Number, _ steps: [Step]) -> Problem? {
            var steps = steps
            guard let line = answer(value, isMoney ? .money : .none, question.form, steps: &steps) else { return nil }
            return told("one step, then the next", line, steps)
        }
        let share = #"(?:(\d+(?:\.\d+)?%|\d+/\d+) of )?(\#(number))"#
        if let found = groups(#"^\#(ask) the (difference between|sum of|total of) (\d+(?:\.\d+)?%|\d+/\d+) of (\#(number)) and (\d+(?:\.\d+)?%|\d+/\d+) of (\#(number))[.?]?$"#, in: text), let a = portion(found, 2), let b = portion(found, 4) {
            let isGap = has("^diff", found[1]), high = a.value.double >= b.value.double ? a : b, low = a.value.double >= b.value.double ? b : a
            let value = isGap ? high.value - low.value : a.value + b.value
            return finish(value, [Step("Work out each one", ofWay(found[2]), [line(a.said, written(a.value)), line(b.said, written(b.value))]), Step(isGap ? "Take the smaller from the bigger" : "Add them", "", [line(isGap ? "\(written(high.value)) − \(written(low.value))" : "\(written(a.value)) + \(written(b.value))", written(value))])])
        }
        // The first step, then as many more as there are.
        var value: Number, steps: [Step] = [], rest: String
        if let found = groups(#"^(increase|decrease|reduce) (\#(number)) by (\d+(?:\.\d+)?)%(.*)$"#, in: text), let start = size(found[2]), let rate = size(found[3] + "%") {
            guard let multiplier = has("^inc", found[1]) ? Rational(1) + rate : Rational(1) - rate, let after = start * multiplier else { return nil }
            value = .exact(after); rest = found[4]
            steps.append(Step("\(found[1].capitalized) by \(found[3])%", "Multiply by \(written(multiplier)).", [line("\(found[2]) × \(written(multiplier))", written(after))])
                .hinted("\(found[1].capitalized) \(found[2]) by \(found[3])% first", "\(has("^inc", found[1]) ? "Add it to" : "Take it from") 100%, write that as a decimal, and multiply by it."))
        } else if let found = groups(#"^\#(ask) \#(share)(?: ?([×÷+-]) ?(\#(number)))?(.*)$"#, in: text), let first = portion(found, 1) {
            value = first.value; rest = found[5]
            if !found[3].isEmpty {
                guard found[1].isEmpty, let second = size(found[4]), let done = apply(found[3], value, .exact(second)) else { return nil }
                value = done
                steps.append(Step("Do the first part", "", [line("\(found[2]) \(found[3]) \(found[4])", written(value))]).hinted("Work out \(found[2]) \(found[3] == "-" ? "−" : found[3]) \(found[4]) first", "What comes next is done to that answer."))
            } else {
                guard !found[1].isEmpty else { return nil }
                steps.append(Step("Do the first part", "", [line(first.said, written(value))]).hinted("Find \(first.said) first", ofWay(found[1])))
            }
        } else { return nil }
        let joined = #"^(?:\.|,)? ?(?:and )?(?:then )?"#, it = #"(?:your answer|the answer|the result|this|it|that)"#
        var count = 0
        while !rest.trimmingCharacters(in: CharacterSet(charactersIn: " .?")).isEmpty {
            count += 1
            guard count <= 3 else { return nil }
            var next: (String, Number, String)?, title = "", how = "Use the answer you have so far."
            if let found = groups(joined + #"(increase|decrease|reduce) \#(it) by (\d+(?:\.\d+)?)%"#, in: rest) ?? groups(joined + #"(increase|decrease|reduce)(?: it)? by (\d+(?:\.\d+)?)%"#, in: rest), let rate = size(found[2] + "%"), let multiplier = has("^inc", found[1]) ? Rational(1) + rate : Rational(1) - rate {
                next = ("× \(written(multiplier))", value * .exact(multiplier), found[0])
                title = "Now \(found[1].lowercased()) that by \(found[2])%"
                how = "It's a percentage of the new amount. \(has("^inc", found[1]) ? "Add it to" : "Take it from") 100%, and multiply by that."
            } else if let found = groups(joined + #"(add|plus|subtract|minus|take away|multiply by|times|divide by|divided by) (\#(number))(?: (?:to|from) \#(it))?(?![\d.]*\d|%| ?[×÷+/])"#, in: rest) ?? groups(joined + #"(multiply|divide) \#(it) by (\#(number))(?![\d.]*\d|%)"#, in: rest), let by = size(found[2]) {
                let sign = ["add": "+", "plus": "+", "subtract": "-", "minus": "-", "take away": "-", "multiply by": "×", "times": "×", "divide by": "÷", "divided by": "÷", "multiply": "×", "divide": "÷"][found[1].lowercased()]!
                // (Times and divide in words after a sum with no "then": which is done first isn't said.)
                guard has("then|your answer|the answer|the result", found[0]) || "+-".contains(sign), let done = apply(sign, value, .exact(by)) else { return nil }
                next = ("\(sign == "-" ? "−" : sign) \(found[2])", done, found[0])
                title = "Now \(sign == "+" ? "add" : sign == "-" ? "take away" : sign == "×" ? "multiply by" : "divide by") \(found[2])"
            }
            guard let next else { return nil }
            steps.append(Step(count == 1 ? "Then use that answer" : "And again", "", [line("\(written(value)) \(next.0)", written(next.1))]).hinted(title, how))
            value = next.1
            rest = String(rest.dropFirst(next.2.count))
        }
        guard count >= 1 else { return nil }
        return finish(value, steps)
    }

    private static func apply(_ sign: String, _ a: Number, _ b: Number) -> Number? {
        switch sign {
        case "+": return a + b
        case "-": return a - b
        case "×": return a * b
        default: return a / b
        }
    }

    /// "Calculate 7.25² + √50 to 1 decimal place": a sum as it stands, and how the answer is to be rounded.
    private static func roundedSum(_ question: NumberQuestion) -> Problem? {
        var question = question
        question.takeAccuracy()
        guard question.form.isRounded || question.hasTotal, question.form.unit == nil, let found = groups(#"^(?:(?:\#(ask)|evaluate) (?:the value of )?)?([-\d√(][-\d√()\[\].+×÷/^ ]*)[.?]?$"#, in: question.text), has(#"[√^×÷+/]|\d ?- ?\d"#, found[1]), !has(#"\d \d"#, found[1].replacingOccurrences(of: #"(?<![\d./] )(?<![\d./])\d+ (?=\d+/\d)"#, with: "", options: .regularExpression)),
              let sum = Parser.expression(found[1].trimmingCharacters(in: CharacterSet(charactersIn: " ."))), sum.symbols.isEmpty, let value = sum.evaluate(), value.isFinite, abs(value) < 1e12 else { return nil }
        if !question.form.isRounded {
            guard !question.form.isStandard, !question.form.isMixed, !question.form.isPercentage else { return nil }
            return Problem(kind: .evaluate(sum), text: "", usesDecimals: question.form.isDecimal || question.text.contains("."))
        }
        let exact = RoundedNumber.exact(value).map(Number.exact) ?? .real(value)
        var steps = [Step("Work it out", "Keep all the digits until the end.", [MathLine(sum, .symbol(Format.decimal(value)), relation: RoundedNumber.exact(value) == nil ? "≈" : "=")])]
        guard let line = answer(exact, .none, question.form, steps: &steps) else { return nil }
        return told("the sum", line, steps)
    }

    /// "Estimate the value of √(48.7 × 4.1)": round first, and where that doesn't leave a square number, the nearest whole root.
    private static func roughRoot(_ question: NumberQuestion) -> Problem? {
        let number = #"(\d+(?:\.\d+)?)"#
        guard !question.form.isRounded, let found = groups(#"^(?:estimate|(?:work out|find|write down) an estimate (?:for|of))(?: the value of)? √ ?\(\#(number) ?([×x+÷/−-]) ?\#(number)\)[.?]?$"#, in: question.text), let a = Double(found[1]), let b = Double(found[3]), a > 0, b > 0 else { return nil }
        func rounded(_ figures: Int) -> (Double, Double)? { Double(RoundedNumber.text(a, figures: figures)).flatMap { x in Double(RoundedNumber.text(b, figures: figures)).map { (x, $0) } } }
        func joined(_ pair: (Double, Double)) -> Double { found[2] == "+" ? pair.0 + pair.1 : "−-".contains(found[2]) ? pair.0 - pair.1 : "÷/".contains(found[2]) ? pair.0 / pair.1 : pair.0 * pair.1 }
        func isSquare(_ size: Double) -> Bool { size > 0 && size.squareRoot() == size.squareRoot().rounded() }
        // (Where rounding leaves a square number it's worked out as it stands.)
        guard let near = rounded(1), let nearer = rounded(2), !isSquare(joined(near)), !isSquare(joined(nearer)) else { return nil }
        let inside = joined(near), root = inside.squareRoot().rounded()
        guard inside > 1, root >= 2, root < 1000 else { return nil }
        return told("an estimate", MathLine(.symbol(Format.decimal(root))), [Step("Round each number to 1 significant figure", "", [line("√(\(Format.decimal(near.0)) \(found[2]) \(Format.decimal(near.1)))", "√\(Format.decimal(inside))")]),
                                                                          Step("Find the nearest square number", "\(Format.decimal(root))² is \(Format.decimal(root * root)), close to \(Format.decimal(inside)).", []).hinted(nil, "Find the square number closest to what's under the root now, and take its root.")])
    }

    /// "Estimate the value of √52": the square numbers either side, and how far between them it is.
    private static func estimatedRoot(_ question: NumberQuestion) -> Problem? {
        guard let found = groups(#"^(?:estimate|work out an estimate (?:for|of)|find an estimate (?:for|of))(?: the value of)? √ ?\(?(\d+(?:\.\d+)?)\)?(?:,? (?:to|correct to) (?:1|one) (?:decimal place|d\.?p\.?))?[.?]?$"#, in: question.text), let n = Double(found[1]), n > 1, n < 1_000_000,
              question.form.places == nil || question.form.places == 1, question.form.figures == nil else { return roughRoot(question) }
        let low = Int(n.squareRoot()), high = low + 1
        guard Double(low * low) != n else { return nil }
        let near = RoundedNumber.text(n.squareRoot(), places: 1)
        return told("an estimate for √\(found[1])", near, [Step("Find the square numbers either side", "Which two square numbers is \(found[1]) between? Their roots are whole.", [line("√\(low * low)", "\(low)"), line("√\(high * high)", "\(high)")]),
                                                           Step("See which it's nearer", "\(found[1]) is \(Format.decimal(n - Double(low * low))) more than \(low * low) and \(Format.decimal(Double(high * high) - n)) less than \(high * high), so its root is about \(near).").hinted(nil, "The root is closest to the root of the nearer square number. Choose a sensible decimal between the two.")])
    }
}
