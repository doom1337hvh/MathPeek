import Foundation

/// A triangle where the angle is known by its sine or cosine, "AB = 6 cm, AC = 5 cm and sin A = 0.8. Find the area", or is to be found
/// from the area: "Triangle ABC has area 15 cm², AB = 6 cm and AC = 10 cm. Angle A is obtuse. Find angle A in radians".
enum TrigTriangles {
    static func read(_ input: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\btriangle\b"#, input), WordedTrig.has(#"\barea\b|\b(?:sin|cos) ?(?:(?:angle |∠) ?)?(?-i:[A-Z]{1,3})\s?="#, input), !WordedTrig.has(#"\b(?:sector|arc|circle|segment|right[ -]angled|isosceles|equilateral)\b"#, input) else { return nil }
        var text = input.replacingOccurrences(of: #"\b(cm|mm|km|m)\s?(?:\^\s?\(?2\)?|2\b)"#, with: "$1²", options: .regularExpression)
        func take(_ pattern: String) -> [String]? {
            guard let (range, parts) = WordedTrig.groups(pattern, in: text) else { return nil }
            text.replaceSubrange(range, with: " , ")
            return parts
        }
        guard let named = WordedTrig.groups(#"\btriangle (?-i:([A-Z])([A-Z])([A-Z]))\b"#, in: text) else { return nil }
        let corners = Array(named.parts[1...3])
        text = text.replacingOccurrences(of: #"\btriangle \#(corners.joined())\b"#, with: "triangle", options: [.regularExpression, .caseInsensitive])
        // The corner of "A" or "BAC".
        func corner(_ name: String) -> String? { let letters = name.map(String.init); return letters.allSatisfy(corners.contains) && (letters.count == 1 || Set(letters).count == 3) ? (letters.count == 1 ? letters[0] : letters[1]) : nil }
        let number = #"(\d+(?:\.\d+)?(?:\s?/\s?\d+)?|\d*√\d+(?:\s?/\s?\d+)?|\(\d*√\d+\)\s?/\s?\d+)"#
        var ratio: (function: MathFunction, corner: String, value: Expr)?, area: Expr?, unit: String?, kind: (corner: String, isObtuse: Bool)?
        if let found = take(#"\b(sin|cos) ?(?:(?:angle |∠) ?)?(?-i:([A-Z]{3}|[A-Z]))\s?=\s?(-\s?)?\#(number)(?![\w.]*\w)"#) {
            guard let place = corner(found[2]), let size = Parser.expression(found[4]), let function = MathFunction(rawValue: found[1].lowercased()), found[3].isEmpty || function == .cos else { return .refused }
            ratio = (function, place, found[3].isEmpty ? size : TrigValues.tidy(-size))
        }
        if let found = take(#"\barea(?: of (?:the )?triangle(?: (?-i:[A-Z]{3}))?)?,?\s?(?:=|is|of|equal to)?\s?\#(number)\s?(cm|mm|km|m)²"#) { area = Parser.expression(found[1]); unit = found[2] }
        // (With an angle given as an angle, and no area, `triangle` has it.)
        guard (ratio == nil) != (area == nil) else { return nil }
        if let found = take(#"(?:\bangle |∠)?(?-i:\b([A-Z]{3}|[A-Z]))\s(?:is|being)\s(?:an? )?(acute|obtuse)(?: angle)?\b"#) { guard let place = corner(found[1]) else { return .refused }; kind = (place, found[2].lowercased() == "obtuse") }
        else if let found = take(#"\b(acute|obtuse) angle (?-i:([A-Z]{3}|[A-Z]))\b"#) { guard let place = corner(found[2]) else { return .refused }; kind = (place, found[1].lowercased() == "obtuse"); text += " find angle \(found[2])" }
        var sides: [String: Expr] = [:]
        while let found = take(#"(?-i:\b([A-Z])([A-Z])|\b([a-z]))\s?(?:=|is)\s?\#(number)\s?(cm|mm|km|m)?(?![\w.²]*\w)"#) {
            let ends = found[3].isEmpty ? [found[1], found[2]] : []
            guard let far = found[3].isEmpty ? corners.first(where: { !ends.contains($0) }) : found[3].uppercased(), corners.contains(far), found[3].isEmpty ? ends.allSatisfy(corners.contains) && ends[0] != ends[1] : true, sides[far] == nil, let size = Parser.expression(found[4]) else { return .refused }
            if !found[5].isEmpty { if let unit, unit != found[5] { return .refused }; unit = found[5] }
            sides[far] = size
        }
        guard sides.count == 2, let at = corners.first(where: { sides[$0] == nil }) else { return .refused }
        let p = sides[corners.first { $0 != at }!]!, q = sides[corners.last { $0 != at }!]!, name = corners.filter { $0 != at }.joined()
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeRounding(&question)
        text = question.text
        let isBoth = take(#"\b(?:the )?(?:two|both)(?: the)? possible (?:values|sizes)(?: of| for)?"#) != nil
        let wantsPi = take(#",?\s*\b(?:(?:in|as)\s+)?(?:terms|multiples?) of (?:π|pi\b)"#) != nil
        let isRadian = take(#",?\s*\bin radians\b"#) != nil || wantsPi
        if take(#",?\s*\bin degrees\b"#) != nil, isRadian { return .refused }
        let wantsArea = take(#"\barea(?: of (?:the )?triangle)?(?: (?-i:[A-Z]{3}))?"#) != nil
        let wantedSide = take(#"\b(?:length (?:of )?)?(?:the )?(?:side )?(?-i:\b(?:\#(name)|\#(String(name.reversed())))\b)"#) != nil
        let wantedAngle = take(#"(?:size of )?(?:the )?(?:\bangle |∠)(?-i:([A-Z]{3}|[A-Z]))\b"#).flatMap { corner($0[1]) }
        let (words, maths) = WordedTrig.split(text)
        guard [wantsArea, wantedSide, wantedAngle != nil].filter({ $0 }).count == 1, maths.allSatisfy({ $0 == "," }), !question.isBroken, words.allSatisfy({ WordedTrig.plain.contains($0) || ["triangle", "has", "have", "length", "know", "side", "sides"].contains($0) }), kind.map({ $0.corner == at }) ?? true else { return .refused }
        func told(_ value: Expr, _ suffix: String?, _ steps: [Step]) -> WordedTrig.Reading? {
            let (shown, close) = WordedRadians.neat(value)
            guard let double = value.evaluate(), double.isFinite, double > 0 else { return .refused }
            if let rounding = question.rounding, abs(double - double.rounded()) > 1e-10 { return WordedTrig.told([MathLine(.symbol(rounding.text(double)), suffix: suffix)], steps) }
            return WordedTrig.told([MathLine(shown, suffix: suffix)], steps, close: close.map { "≈ " + WordedRadians.short($0) })
        }
        return MathSettings.$angles.withValue(isRadian ? .radians : .degrees) {
            if let area {
                // ½ab sin C the other way round.
                guard wantedAngle == at else { return .refused }
                let sine = TrigValues.tidy(.two * area / .multiply([p, q]))
                guard let size = sine.evaluate(), size > 0, size <= 1 + 1e-12 else { return .refused }
                let quarter = isRadian ? Double.pi / 2 : 90, first = asin(min(1, size)) / (.pi / 2) * quarter
                // (An acute angle and an obtuse one have the same sine: the question has to say which.)
                guard (kind != nil) != isBoth || !isBoth && size > 1 - 1e-12 else { return .refused }
                if isBoth {
                    guard size < 1 - 1e-12 else { return .refused }
                    let angles = [first, 2 * quarter - first], mark = isRadian ? "radians" : "°"
                    func line(_ value: Double, _ isRounded: Bool) -> MathLine { MathLine(.symbol(at), isRounded && question.rounding != nil && abs(value - value.rounded()) > 1e-9 && !Format.text(TrigEquations.angle(value)).contains("π") ? .symbol(question.rounding!.text(value)) : TrigEquations.angle(value), suffix: mark) }
                    guard case .answer(var problem)? = Optional(WordedTrig.told(angles.map { line($0, true) }, [Step("Use ½ab sin C", "The area and the two sides either side of the angle are known.", [MathLine(.multiply([.half, p, q, .function(.sin, .symbol(at))]), area), MathLine(.function(.sin, .symbol(at)), sine)]), Step("Find both angles", "An acute angle and \(isRadian ? "π" : "180°") minus it have the same sine.", angles.map { line($0, false) })])) else { return .refused }
                    problem.isTogether = false
                    return .answer(problem)
                }
                let angle = kind?.isObtuse == true ? 2 * quarter - first : first
                let shown = TrigEquations.angle(angle), isNice = isRadian ? Format.text(shown).contains("π") : abs(angle - angle.rounded()) < 1e-9, mark = isRadian ? "radians" : "°"
                if wantsPi, !isNice { return .refused }
                var steps = [Step("Use ½ab sin C", "The area and the two sides either side of the angle are known.", [MathLine(.multiply([.half, p, q, .function(.sin, .symbol(at))]), area), MathLine(.function(.sin, .symbol(at)), sine)])]
                if kind?.isObtuse == true { steps.append(Step("Find the obtuse angle", "The inverse sine gives the acute one. \(isRadian ? "π" : "180°") minus it has the same sine.", [MathLine(.symbol(at), (isRadian ? Expr.pi : .integer(180)) - TrigEquations.angle(first), shown, suffix: mark)])) } else { steps.append(Step("Use the inverse sine", "sin⁻¹ undoes sin, which leaves the angle.", [MathLine(.symbol(at), shown, suffix: mark)])) }
                let written: Expr = if !isNice, let rounding = question.rounding { .symbol(rounding.text(angle)) } else { shown }
                return WordedTrig.told([MathLine(.symbol(at), written, suffix: mark)], steps, close: isNice && !isRadian || question.rounding != nil && !isNice ? nil : "≈ " + (isRadian ? WordedRadians.short(angle) : Format.decimal((angle * 10).rounded() / 10) + "°"))
            }
            guard let ratio, ratio.corner == at, let size = ratio.value.evaluate(), abs(size) < 1 else { return .refused }
            if ratio.function == .cos, let kind, kind.isObtuse != (size < 0) { return .refused }
            let other = TrigRatios.root(TrigValues.tidy(.one - .power(ratio.value, .two))), letter = Expr.symbol(at)
            var steps: [Step] = []
            if wantsArea {
                let sine = ratio.function == .sin ? ratio.value : other
                if ratio.function == .cos { steps.append(Step("Find the sine", "sin²\(at) + cos²\(at) = 1, and the sine of an angle in a triangle is positive.", [MathLine(.function(.sin, letter), sine)])) }
                let value = Expr.multiply([.half, p, q, sine])
                return told(value, unit.map { $0 + "²" }, steps + [Step("Use ½ab sin C", "The two sides are either side of the angle.", [MathLine(.symbol("area"), value, WordedRadians.neat(value).value)])])
            }
            guard wantedSide else { return .refused }
            var cosine = ratio.value
            if ratio.function == .sin {
                guard let kind else { return .refused }
                cosine = kind.isObtuse ? TrigValues.tidy(-other) : other
                steps.append(Step("Find the cosine", "sin²\(at) + cos²\(at) = 1. The angle is \(kind.isObtuse ? "obtuse, so its cosine is negative" : "acute, so its cosine is positive").", [MathLine(.function(.cos, letter), cosine)]))
            }
            let square = TrigValues.tidy(.add([.power(p, .two), .power(q, .two), .multiply([.integer(-2), p, q, cosine])])), value = TrigRatios.root(square)
            return told(value, unit, steps + [Step("Use the cosine rule", "The two sides are either side of the angle.", [MathLine(.symbol("\(name)²"), .add([.power(p, .two), .power(q, .two), .multiply([.integer(-2), p, q, .function(.cos, letter)])]), WordedRadians.neat(square).value)]), Step("Take the square root", "That was \(name)², and it's \(name) that's wanted.", [MathLine(.symbol(name), WordedRadians.neat(value).value)])])
        }
    }
}
