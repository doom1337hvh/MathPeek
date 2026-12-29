import Foundation

/// A sum's answer in the form its question asks for, where that's another unit ("Give your answer in centimetres"), a percentage, a fraction or an ordinary
/// number, cut short instead of rounded, or to the nearest £10, 10p or kilogram.
enum AnswerForms {
    /// `isRounded`: the accuracy asked for has been seen to already.
    static func given(_ words: String, _ base: Solution, _ angles: AngleUnit) -> (solution: Solution, isRounded: Bool)? {
        guard case .evaluate(let sum) = base.problem.kind, base.answers.count == 1, base.answerSets == nil, base.answers[0].parts.count == 1, sum.symbols.isEmpty,
              cues.contains(where: { words.contains($0) }), let value = sum.evaluate(), value.isFinite else { return nil }
        if let found = truncated(words, base, value, angles) { return (found, true) }
        if let found = nearest(words, base, value, angles) { return (found, true) }
        if let found = unit(words, base, value, angles) ?? percentage(words, base, value, angles) ?? fraction(words, base, value, angles) ?? ordinary(words, base, value, angles) { return (found, false) }
        return nil
    }

    /// Whether the answer is asked for in a way that isn't to be had here, so that the plain one isn't it: in words, or in a unit it can't be changed to.
    static func isBeyond(_ words: String, _ solution: Solution) -> Bool {
        guard case .evaluate = solution.problem.kind, words.contains(" in ") else { return false }
        if groups(#"\b(?:answers?|numbers?|it|this) in words\b"#, words) != nil { return true }
        guard case .measure(let name)? = solution.problem.unit, let wanted = Measure.asked(in: words), let (have, end) = Measure.read(Array(name), at: 0), end == name.count else { return false }
        return !wanted.isLike(have)
    }

    private static let cues = [" in ", "nearest", "significant", "sig", "s.f", " sf", "percentage", "fraction", "mixed number", "ordinary", "normal number", "truncat"]

    private static func groups(_ pattern: String, _ text: String) -> [String]? { Words.groups(pattern, in: text) }

    /// A number written out in full, 0.000000032, with its minus sign.
    private static func written(_ value: Double) -> String {
        let places = value == 0 ? 0 : max(0, RoundedNumber.places(ofFigures: 12, in: value))
        var text = RoundedNumber.text(value, places: min(places, 40))
        if text.contains(".") { while text.hasSuffix("0") { text.removeLast() }; if text.hasSuffix(".") { text.removeLast() } }
        return text
    }

    private static func number(_ value: Double) -> Expr {
        if let exact = RoundedNumber.exact(value), exact.isInteger { return .number(.exact(exact)) }
        return .number(.real(Double(String(format: "%.12g", value)) ?? value))
    }

    /// £8, £1.30, −£2.
    private static func pounds(_ value: Double, _ sign: String) -> String {
        let size = abs(value), isWhole = abs(size - size.rounded()) < 1e-9
        return (value < 0 ? "−" : "") + sign + (isWhole ? String(Int(size.rounded())) : String(format: "%.2f", size))
    }

    // MARK: Units

    /// "Give your answer in kg", "in pence".
    private static func unit(_ words: String, _ base: Solution, _ value: Double, _ angles: AngleUnit) -> Solution? {
        switch base.problem.unit {
        case .money(let sign)?:
            guard sign == "£", groups(#"\bin (?:pence|p)\b"#, words) != nil else { return nil }
            let pence = value * 100
            return Asked.told("\(base.question.text) in pence", [MathLine(number(pence), suffix: "p")], base.steps + [Step("Change to pence", "£1 is 100p, so multiply by 100.", [MathLine(number(value) * .integer(100), number(pence), suffix: "p")])], angles)
        case .measure("p")?:
            guard groups(#"\bin (?:pounds|£)"#, words) != nil else { return nil }
            return Asked.told("\(base.question.text) in pounds", [MathLine(.symbol(pounds(value / 100, "£")))], base.steps + [Step("Change to pounds", "100p is £1, so divide by 100.", [MathLine(.multiply([number(value), .power(.integer(100), .minusOne)]), number(value / 100))])], angles)
        case .measure(let name)?:
            guard let wanted = Measure.asked(in: words), let (have, end) = Measure.read(Array(name), at: 0), end == name.count, wanted.isLike(have), wanted != have, !name.hasPrefix("°") else { return nil }
            return changed(base, value, have, wanted, angles)
        case nil: return nil
        }
    }

    private static func changed(_ base: Solution, _ value: Double, _ have: Measure, _ wanted: Measure, _ angles: AngleUnit) -> Solution? {
        let times = have.size / wanted.size
        // (45 minutes were made hours on the way, a decimal that doesn't stop: 134.9999999999 is 135.)
        let raw = value * times, tidy = (raw * 1e6).rounded() / 1e6, answer = abs(raw - tidy) < 1e-10 * abs(raw) ? tidy : raw
        guard answer.isFinite, times > 0, abs(times - 1) > 1e-12 else { return nil }
        let isUp = times > 1, by = isUp ? times : 1 / times
        // (1000 or 60, not the 0.2777… of a change that takes two.)
        guard let whole = RoundedNumber.exact(by) else { return Asked.told("\(base.question.text) in \(wanted.name)", [MathLine(number(answer), suffix: wanted.name)], base.steps + [Step("Change to \(wanted.name)", "", [MathLine(number(answer), suffix: wanted.name)])], angles) }
        let shown = PlainAnswer.written(whole)
        let line = MathLine(isUp ? .multiply([number(value), number(by)]) : .multiply([number(value), .power(number(by), .minusOne)]), number(answer), suffix: wanted.name)
        return Asked.told("\(base.question.text) in \(wanted.name)", [MathLine(number(answer), suffix: wanted.name)],
                          base.steps + [Step("Change to \(wanted.name)", isUp ? "1 \(have.name) is \(shown) \(wanted.name), so multiply by \(shown)." : "\(shown) \(have.name) is 1 \(wanted.name), so divide by \(shown).", [line])], angles)
    }

    // MARK: Accuracy

    /// "to the nearest £10", "to the nearest 10p", "to the nearest kilogram", "to the nearest 0.5": what isn't a number of places.
    private static func nearest(_ words: String, _ base: Solution, _ value: Double, _ angles: AngleUnit) -> Solution? {
        // (Money to 2 significant figures: £136.50 is £140.)
        if case .money(let sign)? = base.problem.unit, value != 0, let found = groups(#"\bto (\d|one|two|three|four|five) ?(?:significant figures?|sig\.? ?figs?|s\.? ?f\b)"#, words), let count = Words.count(found[1]) {
            let places = RoundedNumber.places(ofFigures: count, in: value)
            guard places <= 2 else { return nil }
            let line = MathLine(.symbol(pounds(NSDecimalNumber(decimal: RoundedNumber.places(value, places)).doubleValue, sign))), described = "\(count) significant figure\(count == 1 ? "" : "s")"
            return Asked.told("\(base.question.text) to \(described)", [line], base.steps + [Step("Round to \(described)", NumberWords.nextDigitDecides, [MathLine(parts: [number(value), line.parts[0]], relation: "≈")])], angles)
        }
        guard words.contains("nearest"), let found = groups(#"to the nearest (£ ?\d[\d,]*(?:\.\d+)?|\d[\d,]*(?:\.\d+)? ?p\b|\d+\.\d+|\d[\d,]*|(?:whole )?[a-z/²³]+)"#, words) else { return nil }
        let told = found[1], figure = Double(told.filter { $0.isNumber || $0 == "." })
        // (A plain number to the nearest whole one.)
        if base.problem.unit == nil, ["whole number", "integer", "whole"].contains(told), value.rounded() != value, abs(value) < 1e12, abs(abs(value - value.rounded(.down)) - 0.5) > 1e-9 {
            let line = MathLine(.integer(Int(value.rounded())))
            return Asked.told("\(base.question.text) to the nearest whole number", [line], base.steps + [Step("Round to the nearest whole number", NumberWords.nextDigitDecides, [MathLine(parts: [number(value), line.parts[0]], relation: "≈")])], angles)
        }
        var step: Double?, sign: String?, shown = told
        if case .money(let mark)? = base.problem.unit {
            sign = mark
            if told.hasSuffix("p"), let figure { step = figure / 100 }
            else if let figure { step = figure }
            else { step = ["pound": 1, "whole": 1, "whole pound": 1, "whole number": 1, "euro": 1, "dollar": 1, "ten": 10, "hundred": 100, "thousand": 1000][told] }
            if groups(#"to the nearest whole"#, words) != nil { step = 1; shown = "pound" }
        } else if let figure, !told.contains("£"), !told.hasSuffix("p"), ![1, 10, 100, 1000].contains(figure) {
            step = figure
        } else if case .measure(let name)? = base.problem.unit, figure == nil, let (wanted, end) = Measure.read(Array(told), at: 0), end == told.count, let (have, last) = Measure.read(Array(name), at: 0), last == name.count, wanted.isLike(have), !name.hasPrefix("°") {
            let size = value * have.size / wanted.size, rounded = RoundedNumber.places(size, 0)
            var steps = base.steps
            if wanted != have, let turned = changed(base, value, have, wanted, angles) { steps = turned.steps }
            let line = MathLine(.symbol(RoundedNumber.text(rounded, places: 0)), suffix: wanted.name)
            return Asked.told("\(base.question.text) to the nearest \(told)", [line], steps + [Step("Round to the nearest \(told)", NumberWords.nextDigitDecides, [MathLine(parts: [number(size), line.parts[0]], relation: "≈", suffix: wanted.name)])], angles)
        }
        guard let step, step > 0 else { return nil }
        // (Half way goes up: 25 to the nearest 10 is 30.)
        let count = NSDecimalNumber(decimal: RoundedNumber.places(value / step, 0)).doubleValue, answer = count * step
        let line: MathLine = sign.map { MathLine(.symbol(pounds(answer, $0))) } ?? MathLine(number(answer), suffix: base.answers[0].suffix)
        guard abs(answer - value) > 1e-9 || sign != nil else { return nil }
        return Asked.told("\(base.question.text) to the nearest \(shown)", [line], base.steps + [Step("Round to the nearest \(shown)", NumberWords.nextDigitDecides, [MathLine(parts: [number(value), line.parts[0]], relation: abs(answer - value) > 1e-9 ? "≈" : "=")])], angles)
    }

    /// "Truncate your answer to 2 decimal places": cut off there, however big the next digit is.
    private static func truncated(_ words: String, _ base: Solution, _ value: Double, _ angles: AngleUnit) -> Solution? {
        guard words.contains("truncat"), let found = groups(#"truncat(?:e|ed|ing)\b[^.]{0,30}? to (?:(\d+|one|two|three|four|five|six) ?(decimal places?|d\.? ?p|significant figures?|s\.? ?f)|the nearest whole number|an? (?:whole number|integer)|the nearest integer)"#, words) else { return nil }
        var places = 0, described = "a whole number"
        if !found[1].isEmpty {
            guard let count = Words.count(found[1]) else { return nil }
            if found[2].hasPrefix("d") { places = count; described = "\(count) decimal place\(count == 1 ? "" : "s")" }
            else {
                guard value != 0, let power = Int(String(format: "%.11e", abs(value)).split(separator: "e").last ?? "") else { return nil }
                places = count - 1 - power
                described = "\(count) significant figure\(count == 1 ? "" : "s")"
            }
        }
        let text = RoundedNumber.text(RoundedNumber.truncated(value, places), places: places)
        return Asked.told("\(base.question.text) truncated to \(described)", [MathLine(.symbol(text), suffix: base.answers[0].suffix)],
                          base.steps + [Step("Cut it off after \(described)", "Truncating leaves off the rest of the digits. Nothing is rounded up.", [MathLine(parts: [number(value), .symbol(text)], relation: "≈")])], angles)
    }

    // MARK: Other ways to write it

    private static func percentage(_ words: String, _ base: Solution, _ value: Double, _ angles: AngleUnit) -> Solution? {
        guard base.problem.unit == nil, groups(#"\b(?:as|into|to) a percentage\b(?! (?:of|increase|decrease|change|profit|loss))"#, words) != nil else { return nil }
        // ("Write 0.125 as a percentage" is worked out as 0.125 × 100 already.)
        if case .evaluate(.multiply(let factors)) = base.problem.kind, factors.last == .integer(100) {
            return Asked.told("\(Format.text(.multiply(Array(factors.dropLast())))) as a percentage", [MathLine(base.answers[0].parts[0], suffix: "%")], base.steps, angles)
        }
        let answer = value * 100
        var shown = number(answer)
        // (One that doesn't stop, as far as a calculator shows it.)
        if RoundedNumber.exact(answer) == nil { shown = .number(.real(Double(String(format: "%.10g", answer)) ?? answer)) }
        return Asked.told("\(base.question.text) as a percentage", [MathLine(shown, suffix: "%")], base.steps + [Step("Write it as a percentage", "Per cent means out of 100, so multiply by 100.", [MathLine(.multiply([base.answers[0].parts[0], .integer(100)]), shown, suffix: "%")]).hinted(isSumFirst(base) ? "Work it out, then write it as a percentage" : nil, nil)], angles)
    }

    /// The sum itself is the first thing to do, and none of its working is told on the card.
    private static func isSumFirst(_ base: Solution) -> Bool {
        base.steps.allSatisfy { ["Powers and roots", "Brackets first", "Multiply and divide", "Add and subtract", "Work it out"].contains($0.title) } && base.question.text.dropFirst().contains { "+−×÷√∛^²³".contains($0) }
    }

    /// 8.4 is 84/10, which is 42/5.
    private static func fraction(_ words: String, _ base: Solution, _ value: Double, _ angles: AngleUnit) -> Solution? {
        guard base.problem.unit == nil, words.contains("fraction") || words.contains("mixed number"), case .number(.real) = base.answers[0].parts[0],
              let asked = groups(#"\b(?:as|into|to|in) an? (?:(?:single|simplified|improper|exact|top-heavy|proper) )*(fraction|mixed number)\b"#, words), let exact = RoundedNumber.exact(value), !exact.isInteger else { return nil }
        let top = Expr.number(.exact(exact)), isNegative = exact.numerator < 0
        let digits = written(abs(value)), places = digits.split(separator: ".").last?.count ?? 0
        guard places <= 9, let over = Int(digits.filter(\.isNumber)) else { return nil }
        let tenths = Int(pow(10, Double(places)))
        var steps = base.steps
        steps.append(Step("Write it as a fraction", "The last figure is \(["tenths", "hundredths", "thousandths"].indices.contains(places - 1) ? ["tenths", "hundredths", "thousandths"][places - 1] : "over \(tenths)"), so write it over \(tenths) and cancel.",
                          [MathLine(.symbol((isNegative ? "−" : "") + "\(over)∕\(tenths)"), top)])
            .hinted(isSumFirst(base) ? "Work it out, then write it as a fraction" : nil, "Count the figures after the point to see if it's tenths, hundredths or thousandths, write it over that, and cancel."))
        guard asked[1] == "mixed number", abs(exact.numerator) > exact.denominator else { return Asked.told("\(base.question.text) as a fraction", [MathLine(top)], steps, angles) }
        let units = abs(exact.numerator) / exact.denominator, left = abs(exact.numerator) % exact.denominator
        steps.append(Step("Write it as a mixed number", "\(abs(exact.numerator)) ÷ \(exact.denominator) is \(units) remainder \(left).").hinted(nil, "See how many whole \(exact.denominator)s go into the top. What's left over stays over \(exact.denominator)."))
        return Asked.told("\(base.question.text) as a mixed number", [MathLine(parts: [.integer(isNegative ? -units : units), .fraction(left, exact.denominator)], relation: "")], steps, angles)
    }

    /// "Give your answer as an ordinary number": every digit, and no fraction or power of 10.
    private static func ordinary(_ words: String, _ base: Solution, _ value: Double, _ angles: AngleUnit) -> Solution? {
        guard groups(#"\b(?:as|in|into|to) an? (?:ordinary|normal) (?:number|decimal|form)\b|\bin (?:ordinary|decimal) form\b"#, words) != nil, RoundedNumber.exact(value) != nil || abs(value) >= 1e10, abs(value) < 1e30 else { return nil }
        let text = written(value)
        guard text != Format.text(base.answers[0].parts[0]) else { return nil }
        return Asked.told("\(base.question.text) as an ordinary number", [MathLine(.symbol(text), suffix: base.answers[0].suffix)], base.steps + [Step("Write it as an ordinary number", "Write out every figure, with no fraction and no power of 10.", [MathLine(base.answers[0].parts[0], .symbol(text))])], angles)
    }
}
