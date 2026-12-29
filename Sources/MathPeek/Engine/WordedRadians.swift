import Foundation

/// Radians in words: changing to and from degrees, arcs, sectors and segments, triangles with an angle in radians,
/// and values of a formula with a sine or cosine in it.
enum WordedRadians {
    static func read(_ text: String) -> WordedTrig.Reading? {
        conversion(text) ?? circle(text) ?? triangle(text) ?? formula(text)
    }

    private static func groups(_ pattern: String, in text: String) -> (range: Range<String.Index>, parts: [String])? { WordedTrig.groups(pattern, in: text) }
    private static func has(_ pattern: String, _ text: String) -> Bool { WordedTrig.has(pattern, text) }

    private static func take(_ pattern: String, from text: inout String, with: String = " ") -> [String]? {
        guard let (range, parts) = groups(pattern, in: text) else { return nil }
        text.replaceSubrange(range, with: with)
        return parts
    }

    private static func told(_ answers: [MathLine], _ steps: [Step], close: String? = nil, note: String? = nil) -> WordedTrig.Reading {
        var problem = Problem(kind: .worded(question: "", answers: answers), text: "", usesDecimals: false, angles: MathSettings.angles)
        problem.lead = steps
        problem.approximation = close
        problem.note = note
        problem.isTogether = answers.count > 1
        return .answer(problem)
    }

    /// A number as it's best written: 12, 14.4, 9/7, 4π, or a decimal where nothing exact is short.
    static func neat(_ expr: Expr) -> (value: Expr, close: Double?) {
        let done = TrigValues.tidy(Simplify.expand(expr)), double = done.evaluate() ?? .nan
        let text = Format.text(done)
        // (Not half exact and half not, 36π − 9.0450902411.)
        if text.contains("π") || text.contains("√") { return text.range(of: #"\.\d{5}"#, options: .regularExpression) != nil || text.contains("sin") || text.contains("cos") || text.count > 26 ? (.number(.real(double)), nil) : (done, double) }
        if let exact = done.number?.rational {
            var bottom = exact.denominator
            while bottom % 2 == 0 { bottom /= 2 }
            while bottom % 5 == 0 { bottom /= 5 }
            if bottom == 1, exact.denominator <= 100_000 { return (exact.denominator == 1 ? done : .number(.real(double)), nil) }
            return exact.denominator < 100 ? (done, double) : (.number(.real(double)), nil)
        }
        return (.number(.real(double)), nil)
    }

    static func short(_ value: Double) -> String { Double(AnswerRounding(figures: 4, words: "").text(value).replacingOccurrences(of: "−", with: "-")).map { Format.decimal($0) } ?? Format.decimal(value) }

    // MARK: Degrees and radians

    /// "Convert 135° to radians", "How many degrees is 4π/9 radians?", "Write 72° in radians, in terms of π".
    private static func conversion(_ input: String) -> WordedTrig.Reading? {
        guard has(#"radian|\brads?\b|ᶜ|π|\bpi\b"#, input), has(#"radian|\brads?\b|degree|ᶜ"#, input), !has(#"\b(?:sin|cos|tan|sector|arc|segment|triangle|circle|solve|speed|turns?)\b"#, input) else { return nil }
        var text = input
        let wantsPi = take(#",?\s*\b(?:(?:in|as)\s+)?(?:an?\s+)?(?:exact\s+)?(?:terms|multiples?|fractions?) of (?:π|pi\b)"#, from: &text) != nil
        let isExact = has(#"\bexact(?:ly)?\b"#, text)
        var target: AngleUnit?
        func unit(_ word: String) -> AngleUnit { word.lowercased().hasPrefix("deg") ? .degrees : .radians }
        if let found = take(#"\bfrom (radians|degrees) (?:to|into) (radians|degrees)\b"#, from: &text) { target = unit(found[2]); if unit(found[1]) == target { return .refused } }
        while let found = take(#"\bhow many (radians|degrees)\b"#, from: &text) ?? take(#"\b(?:to|into|in|as|using)\s+(?:an? )?(?:angles? in )?(?:exact )?(radians?|degrees?|rads?)(?: measure)?\b"#, from: &text) {
            if let target, target != unit(found[1]) { return .refused }
            target = unit(found[1])
        }
        guard let target else { return nil }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeRounding(&question)
        text = question.text
        var angles: [Expr] = []
        while let found = take(#"(?<![\w.])(\#(WordedTrig.size))(?![\w.]*\w)"#, from: &text) {
            guard let angle = WordedTrig.angle(found[1]) else { return nil }
            // (An angle in neither: "Convert 50 to radians" is in degrees, as it has to be in the other.)
            if let own = angle.unit, own == target { return .refused }
            angles.append(angle.value)
        }
        let words = WordedTrig.split(text).words, maths = WordedTrig.split(text).maths
        let extra: Set<String> = ["convert", "change", "express", "write", "angles", "measure", "equivalent", "following", "rewrite", "same", "many", "how", "measurement", "equal", "there", "radians", "degrees", "radian", "degree"]
        guard (1...6).contains(angles.count) else { return nil }
        guard maths.isEmpty, !question.isBroken, words.allSatisfy({ WordedTrig.plain.contains($0) || extra.contains($0) }) else { return nil }
        var answers: [MathLine] = [], steps: [Step] = [], close: [String] = []
        for angle in angles {
            guard let size = angle.evaluate() else { return nil }
            // (22.5 is 45/2, for an answer in terms of π.)
            let angle = angle.number?.isExact == false ? Rational.parse(String(format: "%.6g", size)).map { .number(.exact($0)) } ?? angle : angle
            if target == .radians {
                let exact = Simplify.run(.multiply([angle, .pi, .fraction(1, 180)])), value = size * .pi / 180
                let isLong = Format.text(exact).count > 7
                steps.append(Step("Multiply by π/180", "180° is π radians, so 1° is π/180 radians.", [MathLine(.multiply([angle, .pi / .integer(180)]), exact)]))
                if let rounding = question.rounding, !wantsPi, !isExact { answers.append(MathLine(.symbol(rounding.text(value)))) } else {
                    answers.append(MathLine(isLong && !wantsPi ? .number(.real(value)) : exact))
                    if !isLong || wantsPi { close.append(short(value)) }
                }
            } else {
                let exact = Simplify.run(.multiply([angle, .integer(180), .power(.pi, .minusOne)])), value = size * 180 / .pi
                let isWhole = abs(value * 1000 - (value * 1000).rounded()) < 1e-8
                let shown: Expr = exact.number != nil && isWhole ? exact : .number(.real(value))
                steps.append(Step("Multiply by 180/π", "π radians is 180°, so 1 radian is 180/π degrees.", [MathLine(.multiply([angle, .integer(180) / .pi]), shown, relation: isWhole ? "=" : "≈", suffix: "°")]))
                if let rounding = question.rounding, !isWhole || abs(value - value.rounded()) > 1e-9 { answers.append(MathLine(.symbol(rounding.text(value)), suffix: "°")) } else {
                    answers.append(MathLine(shown.number?.rational?.isInteger == false ? .number(.real(value)) : shown, suffix: "°"))
                    if !isWhole { close.append(Format.decimal((value * 10).rounded() / 10) + "°") }
                }
            }
        }
        return told(answers, steps, close: close.isEmpty ? nil : "≈ " + close.joined(separator: ", "))
    }

    // MARK: Arcs, sectors and segments

    private static let lengths = "millimetres?|centimetres?|kilometres?|metres?|mm|cm|km|m"

    /// A unit of length as its short name, and how many millimetres long it is.
    private static func length(_ word: String) -> (scale: Int, name: String)? {
        switch word.lowercased() {
        case "mm", "millimetre", "millimetres": (1, "mm")
        case "cm", "centimetre", "centimetres": (10, "cm")
        case "m", "metre", "metres": (1000, "m")
        case "km", "kilometre", "kilometres": (1_000_000, "km")
        default: nil
        }
    }

    private enum Part: String { case radius, diameter, angle, arc, area, perimeter, chord, segment, triangle, segmentPerimeter }

    private static let circleWords: Set<String> = [
        "sector", "sectors", "circle", "centre", "center", "arc", "length", "radius", "diameter", "chord", "angle", "subtends", "subtended", "subtending", "subtend", "at", "area", "perimeter", "minor", "segment", "contains", "contained", "containing",
        "has", "have", "having", "cut", "off", "whose", "diagram", "shows", "shown", "figure", "bounded", "formed", "radii", "points", "point", "circumference", "measure", "measured", "radians", "radian", "rad", "use", "formula", "triangle", "lie", "its", "size",
        "two", "enclosed", "between", "be", "makes", "make", "state", "centimetres", "metres", "respectively", "joining", "long", "also", "you", "by",
    ]

    private static func circle(_ input: String) -> WordedTrig.Reading? {
        guard has(#"\b(?:sector|arc|segment|chord)\b|rθ|r²θ|r\^2 ?θ|\bcircle\b.*\btriangle\b|\btriangle\b.*\bcircle\b"#, input) else { return nil }
        if has(#"radian|\brads?\b|ᶜ|rθ|r²θ|r\^2 ?θ|\bangle (?:(?:of|is|θ|(?-i:[A-Z]{3})) ?)*(?:= ?)?[\d.]* ?π(?! ?°)"#, input) { return measured(input) }
        // (An angle in degrees that no other reader made out: the arc, the area or the perimeter from it and the radius.)
        if has(#"\d\s?(?:°|degrees\b)"#, input), case .answer(let problem)? = measured(input) { return .answer(problem) }
        // (Nothing about radians: only where they don't come into it, two of the arc, the area and the perimeter giving the radius.)
        guard [#"\barc\b"#, #"\barea\b"#, #"\bperimeter\b"#, #"\bchord\b"#, #"\bmajor\b"#].filter({ has($0, input) }).count >= 2, !input.contains("°"), !has("degree|angle", input), case .answer(let problem)? = measured(input) else { return nil }
        return .answer(problem)
    }

    /// "A sector has radius 9 cm and angle 1.2 radians. Work out the perimeter": from any two of the measurements.
    private static func measured(_ input: String) -> WordedTrig.Reading? {
        var input = input.replacingOccurrences(of: #"\bshaded (?=segment\b)"#, with: "", options: .regularExpression)
        // "Find, in radians, the angle": the words in another order.
        input = input.replacingOccurrences(of: #"(\b(?:find|calculate|work out|determine|write down|state)),? (?:in|giving your answer in) (radians|\#(lengths)),? (the [^.;?]*)"#, with: "$1 $3 in $2", options: [.regularExpression, .caseInsensitive])
        // A wire bent into a sector goes all the way round it.
        input = input.replacingOccurrences(of: #"\b(?:an? |the )?(?:piece of |length of |thin |straight )*(?:wire|string|rope|fencing|ribbon|metal|cable)\b,?(?: (?:of|has|is|with|which|that|a|total|length))* (\d+(?:\.\d+)? ?(?:\#(lengths)))(?: long| in length)?,?(?: (?:is|and|it|which|can|be))* (?:bent|used|shaped|formed|made)(?: (?:in|into|to|form|make|the|a|shape|of|enclose|complete|whole|entire|perimeter|boundary|outline))* (?=sector\b)"#, with: "The perimeter is $1 for a ", options: [.regularExpression, .caseInsensitive])
        // The chord and the arc are what go round a segment.
        input = input.replacingOccurrences(of: #",? (?:which is |that is )?(?:bounded|enclosed|formed) (?:by|between) (?:the )?(?:(?:minor )?arc|chord)(?: (?-i:[A-Z]{2}))? and (?:the )?(?:(?:minor )?arc|chord)(?: (?-i:[A-Z]{2}))?"#, with: "", options: [.regularExpression, .caseInsensitive])
        // "Find the area of the major sector": the same rules, with what's left of the full turn for the angle.
        let major = #"\bmajor (?=(?:sector|arc|segment)\b)"#
        let isMajor = has(major, input)
        var isOfMinor = false
        if isMajor {
            // (Every part it speaks of the major one, or it isn't clear which each number belongs to.)
            // (The minor arc's angle is the one that's given. An arc or an area as well, and it's turned down further on.)
            // "The area of the minor sector is 20 cm². Find the area of the major sector": all that's given is about the minor one.
            let ask = input.range(of: #"\b(?:find|calculate|work out|determine|what is|write down|state)\b"#, options: [.regularExpression, .caseInsensitive])?.lowerBound ?? input.startIndex
            isOfMinor = has(#"\bminor (?:arc|sector)\b"#, String(input[..<ask])) && !has(#"\bmajor\b"#, String(input[..<ask]))
            if isOfMinor { input = input[..<ask].replacingOccurrences(of: #"\bminor (?=(?:arc|sector)\b)"#, with: "", options: .regularExpression) + input[ask...] }
            guard !has(#"\bminor (?:sector|arc|segment)"#, input), isOfMinor || !has(#"(?<!major )\b(?:sector|segment)\b"#, input.replacingOccurrences(of: #"\b(?:angle of|in) the (?:minor )?sector\b"#, with: "", options: .regularExpression)) else { return .refused }
            input = input.replacingOccurrences(of: major, with: "", options: .regularExpression).replacingOccurrences(of: #"\bminor (?=angle\b)"#, with: "", options: .regularExpression)
        }
        // "A chord AB … Find the length of AB."
        if let chord = groups(#"\bchord (?-i:([A-Z]{2}))\b"#, in: input)?.parts[1] {
            input = input.replacingOccurrences(of: #"\blength (?:of )?(?:the )?(?:straight )?(?:line )?\#(chord)\b"#, with: "length of the chord", options: .regularExpression)
        }
        // (An angle at the circumference is half the one at the centre, which is the one all these rules are about.)
        guard !has(#"\bat (?:a |any |the |another )?(?:point )?(?:[A-Z] )?(?:on )?(?:the )?(?:major |minor )?(?:circumference|edge)\b|\binscribed\b"#, input) else { return .refused }
        // (Angle ACB, with C on the circle, isn't either: the middle letter is the centre, O where no other is named, or it's the angle of a sector called by those letters.)
        let centre = groups(#"\bcent(?:re|er)(?: of the circle)?(?: is|,)? (?:at )?(?-i:([A-Z]))\b"#, in: input)?.parts[1] ?? "O"
        if let angles = Patterns.expression(pattern: #"(?:\b[Aa]ngle |∠ ?)([A-Z]{3})\b|\b([A-Z]{3})(?= ?=)"#) {
            for match in angles.matches(in: input, range: NSRange(input.startIndex..., in: input)) {
                guard let range = Range(match.range(at: 1), in: input) ?? Range(match.range(at: 2), in: input) else { continue }
                let name = Array(input[range]).map(String.init)
                let isOfSector = groups(#"\bsector (?-i:([A-Z]{3}))\b"#, in: input).map { $0.parts[1].sorted() == input[range].sorted() } ?? false
                guard name[1] == centre || isOfSector && !input.contains("O") && !has(#"\bcent(?:re|er)(?: is|,)? [A-Z]\b"#, input) else { return .refused }
            }
        }
        guard !has(#"\b(?:major|semicircle|cone|shaded|tangent|speed|per cent|cost|ratio)\b|%"#, input) else { return .refused }
        var text = input.replacingOccurrences(of: #"\b(cm|mm|km|m)\s?(?:\^\s?\(?2\)?|2\b)"#, with: "$1²", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\bsquare (cm|mm|m|km)\b"#, with: "$1²", options: .regularExpression)
        // The unit the answer's to be in, "giving your answer in cm", "the area in mm²": in words, with no number before it.
        var askedUnit: (scale: Int, isArea: Bool, name: String)?
        while let found = take(#",?\s*\b(?:(?:give|giving|leave|leaving|write|express|with)\s+)?(?:(?:your |the )?answers?\s+)?(?:(?:is |measured |be )?(?:to be )?)in (square )?(\#(lengths))(²)?(?![\w²])"#, from: &text) {
            // ("where the radius is in cm and": a unit for what's given, which has its own.)
            guard let own = Self.length(found[2]), askedUnit == nil else { return .refused }
            askedUnit = (own.scale, !found[1].isEmpty || !found[3].isEmpty, own.name)
        }
        while take(#"\b(?:(?:using|use|the|formula|formulae)\s+)*(?:s|l|A)\s?=\s?(?:(?:½|1/2|\(1/2\))\s?r(?:²|\^2|\^\(2\))\s?θ|rθ|r θ)"#, from: &text) != nil {}
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeRounding(&question)
        text = question.text
        let wantsPi = take(#",?\s*\b(?:(?:in|as)\s+)?(?:terms|multiples?) of (?:π|pi\b)"#, from: &text) != nil
        let isExact = wantsPi || has(#"\bexact\b"#, text)
        _ = take(#",?\s*\b(?:give|giving|leave|leaving) (?:your |the )?(?:answers?|angle|θ) in radians"#, from: &text)

        // What's asked for, after each "find".
        var wanted: [Part] = []
        let area = #"area of (?:the |a |this |minor )*(sector|segment|triangle)(?: ?(?-i:[A-Z]{2,4}))?"#, arc = #"(?:length of (?:the |an |this |minor )*arc|arc length|arc)(?: ?(?-i:[A-Z]{2,3}))?(?: of the sector)?"#
        let edge = #"perimeter(?: of (?:the |a |this |minor )*(sector|segment))?(?: ?(?-i:[A-Z]{2,4}))?"#
        let turn = #"(?:size of )?(?:the )?angle(?: of the sector| at the centre(?: of the (?:circle|sector))?| (?-i:[A-Z]{3})|(?: subtended)(?: at the centre)?)?(?: ?θ)?(?:,? in radians)?|θ(?:,? in radians)?"#
        let target = #"(?:the |its |exact |two |both |possible |value of |values of |size of )*(?:(\#(area))|(\#(edge))|(\#(arc))|((?:length of (?:the )?)?chord(?: ?(?-i:[A-Z]{2}))?)|((?:radius|radii)(?: of the (?:circle|sector))?|(?-i:r)\b)|(diameter(?: of the circle)?)|(\#(turn))|(area)|((?-i:s)\b)|((?-i:A)\b))"#
        func part(_ found: [String]) -> Part? {
            // (Group by group: area of a named shape, perimeter, arc, chord, radius, diameter, angle, area, s, A.)
            if !found[1].isEmpty { return ["sector": .area, "segment": .segment, "triangle": .triangle][found[2].lowercased()] }
            if !found[3].isEmpty { return found[4].lowercased() == "segment" ? .segmentPerimeter : .perimeter }
            if !found[5].isEmpty { return .arc }
            if !found[6].isEmpty { return .chord }
            if !found[7].isEmpty { return .radius }
            if !found[8].isEmpty { return .diameter }
            if !found[9].isEmpty { return .angle }
            if !found[10].isEmpty { return .area }
            if !found[11].isEmpty { return .arc }
            return found[12].isEmpty ? nil : .area
        }
        while let found = take(#"\b(?:find|calculate|work out|determine|what is|write down|state)\s+(?:\([a-z]+\)\s?)?\#(target)(?=[\s.,?;]|$)"#, from: &text, with: " ⟂ ") {
            guard let one = part(found) else { return .refused }
            wanted.append(one)
            while let more = take(#"⟂\s*(?:,\s*and|,|and)\s+(?:\([a-z]+\)\s?)?\#(target)(?=[\s.,?;]|$)(?! ?(?:=|is\b|of \d))"#, from: &text, with: " ⟂ ") { guard let one = part(more) else { return .refused }; wanted.append(one) }
            _ = take("⟂", from: &text, with: " . ")
        }
        guard !wanted.isEmpty, Set(wanted.map(\.rawValue)).count == wanted.count else { return .refused }

        // The measurements given: each number belongs to the last thing named before it that it could be.
        var known: [Part: Expr] = [:], lengthUnit: String?, isDegrees = false, isMixed = false
        let labels: [(String, Part)] = [(#"\bradius\b|\bradii\b|(?-i:\br|\b\#(centre)[A-Z]|\b[A-Z]\#(centre))(?=\s?=)"#, .radius), (#"\bdiameter\b"#, .diameter), (#"\bangle\b|\bsubtend(?:s|ing)\b(?! (?:an? |the )?angle)|θ(?=\s?=)|(?-i:\b[A-Z]{3})(?=\s?=)"#, .angle), (#"\barc\b|(?-i:\bs)(?=\s?=)"#, .arc), (#"\barea\b|(?-i:\bA)(?=\s?=)"#, .area),
                                        (#"\bperimeter\b"#, .perimeter), (#"\bchord\b"#, .chord)]
        guard let amount = Patterns.expression(pattern: #"(?<![\w.])(-?(?:\d+(?:\.\d+)?\s?)?(?:π|pi)(?:\s?/\s?\d+)?|\d+(?:\.\d+)?(?:\s?/\s?\d+\s?(?:π|pi)?)?|√\d+|\d+√\d+)\s?((?:cm|mm|km|m)²|cm|mm|km|m|metres?|centimetres?|millimetres?|kilometres?|radians?|rads?|ᶜ|°|degrees)?(?![\w²])"#, options: [.caseInsensitive]) else { return nil }
        let numbers = amount.matches(in: text, range: NSRange(text.startIndex..., in: text))
        var gapStart = text.startIndex, waiting: [Part] = []
        for match in numbers {
            guard let whole = Range(match.range, in: text), let numberRange = Range(match.range(at: 1), in: text), let read = Parser.expression(String(text[numberRange])) else { return .refused }
            let unit = Range(match.range(at: 2), in: text).map { String(text[$0]).lowercased() } ?? ""
            let gap = String(text[gapStart..<whole.lowerBound])
            var named: [(at: Int, part: Part)] = []
            for (pattern, part) in labels {
                guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]) else { continue }
                named += regex.matches(in: gap, range: NSRange(gap.startIndex..., in: gap)).map { ($0.range.location, part) }
            }
            named.sort { $0.at < $1.at }
            waiting += named.map(\.part)
            func fits(_ part: Part) -> Bool {
                switch part {
                case .angle: unit.isEmpty || unit.hasPrefix("rad") || unit == "ᶜ" || unit == "°" || unit == "degrees"
                case .area: unit.isEmpty || unit.hasSuffix("²")
                default: unit.isEmpty || (!unit.hasSuffix("²") && !unit.hasPrefix("rad") && !["ᶜ", "°", "degrees"].contains(unit))
                }
            }
            // ("The area of the segment is", "the area of triangle AOB is": an area that isn't the sector's.)
            if has(#"\barea of (?:the |a |this |minor )*(?:segment|triangle)\b"#, gap) { return .refused }
            guard let index = waiting.lastIndex(where: fits) else { return .refused }
            let part = waiting[index]
            // (A number with no unit has to be right beside its name.)
            if unit.isEmpty, !named.contains(where: { $0.part == part }) { return .refused }
            waiting.remove(at: index)
            var value = read
            if part == .angle, unit == "°" || unit == "degrees" { isDegrees = true }
            if !unit.isEmpty, part != .angle {
                guard let own = Self.length(unit.replacingOccurrences(of: "²", with: "")) else { return .refused }
                // (Metres and centimetres in one question: all of them in the first.)
                if let already = lengthUnit, already != own.name, let first = Self.length(already) {
                    let scale = Expr.fraction(own.scale, first.scale)
                    value = Simplify.run(.multiply([value, part == .area ? .power(scale, .two) : scale]))
                    isMixed = true
                } else { lengthUnit = own.name }
            }
            if let already = known[part], already != value { return .refused }
            known[part] = value
            gapStart = whole.upperBound
        }
        // Every word one that belongs in a question like this, and no other letters standing for anything.
        let rest = text.replacingOccurrences(of: amount.pattern, with: " ", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #"(?-i:\b[A-Z]{1,4}\b)|\b[rs]\b|\b(?:cm|mm|km|m)²?(?![\w])|θ|=|[.,;:?()⟂]"#, with: " ", options: .regularExpression)
        guard rest.split(separator: " ").allSatisfy({ let word = $0.lowercased(); return ["a", "o", "'s"].contains(word) || WordedTrig.plain.contains(word) || circleWords.contains(word) }), !question.isBroken else { return .refused }
        if let across = known.removeValue(forKey: .diameter) { guard known[.radius] == nil else { return .refused }; known[.radius] = Simplify.run(across / .two) }
        guard known.count == 2, isOfMinor || !wanted.contains(where: { known[$0] != nil }) else { return .refused }
        // Two units and nothing to say which for the answer; or an area asked for in cm.
        if isMixed, askedUnit == nil, wanted != [.angle] { return .refused }
        let areas: Set<Part> = [.area, .segment, .triangle]
        if let askedUnit { guard wanted.contains(where: { $0 != .angle && areas.contains($0) == askedUnit.isArea }), let lengthUnit, Self.length(lengthUnit) != nil else { return .refused } }

        return MathSettings.$angles.withValue(.radians) {
            var steps: [Step] = []
            let turn = known[.angle], isPlain = isDegrees && Set(known.keys) == [.radius, .angle] && wanted.allSatisfy { [.arc, .area, .perimeter].contains($0) } && !has(#"radian"#, input)
            if isPlain, let angle = turn {
                // (Worked in degrees, as the question is: so much of a whole circle.)
                guard let size = angle.evaluate(), size > 0, size < 360 else { return .refused }
                known[.angle] = Simplify.run(.multiply([angle, .pi, .fraction(1, 180)]))
            } else if isDegrees, let angle = known[.angle] {
                let turned = Simplify.run(.multiply([angle, .pi, .fraction(1, 180)]))
                steps.append(Step("Change the angle to radians", "180° is π radians.", [MathLine(.symbol("θ"), .multiply([angle, .pi / .integer(180)]), turned)]))
                known[.angle] = turned
            }
            let R = Expr.symbol("r"), T = Expr.symbol("θ")
            func line(_ parts: Expr...) -> MathLine { MathLine(parts: parts) }
            func done(_ expr: Expr) -> Expr { neat(expr).value }
            func size(_ part: Part) -> Double { known[part]?.evaluate() ?? 0 }
            var r = known[.radius], theta = known[.angle]
            // The radius and the angle first, from whatever's given.
            if let radius = r, theta == nil {
                if let s = known[.arc] {
                    theta = TrigValues.tidy(s / radius)
                    steps.append(Step("Find the angle", "Arc length is rθ, so θ is the arc divided by the radius.", [line(T, s / radius, done(theta!))]))
                } else if let area = known[.area] {
                    theta = TrigValues.tidy(.two * area / .power(radius, .two))
                    steps.append(Step("Find the angle", "The area of a sector is ½r²θ. Put in what you know, then solve it for θ.", [line(.multiply([.half, .power(radius, .two), T]), area), line(T, done(theta!))]))
                } else if let round = known[.perimeter] {
                    theta = TrigValues.tidy((round - .two * radius) / radius)
                    steps.append(Step("Find the angle", "The perimeter is two radii and the arc: 2r + rθ. Put in what you know, then solve it for θ.", [line(.add([.multiply([.two, radius]), .multiply([radius, T])]), round), line(.multiply([radius, T]), done(round - .two * radius)), line(T, done(theta!))]))
                } else if known[.chord] != nil {
                    let half = size(.chord) / (2 * size(.radius))
                    guard half <= 1 else { return .refused }
                    theta = TrigEquations.angle(2 * asin(half))
                    steps.append(Step("Find the angle", "Half the chord and the radius make a right-angled triangle, so sin(θ/2) is half the chord over the radius.", [line(.function(.sin, T / .two), done(known[.chord]! / (.two * radius))), line(T, done(theta!))]))
                }
            } else if let angle = theta, r == nil {
                if let s = known[.arc] {
                    r = TrigValues.tidy(s / angle)
                    steps.append(Step("Find the radius", "Arc length is rθ, so r is the arc divided by the angle.", [line(R, s / angle, done(r!))]))
                } else if let area = known[.area] {
                    let square = TrigValues.tidy(.two * area / angle)
                    r = TrigRatios.root(square)
                    steps.append(Step("Find the radius", "The area of a sector is ½r²θ. Put in what you know, then solve it for r.", [line(.multiply([.half, .power(R, .two), angle]), area), line(.power(R, .two), done(square)), line(R, done(r!))]))
                } else if let round = known[.perimeter] {
                    r = TrigValues.tidy(round / (.two + angle))
                    steps.append(Step("Find the radius", "The perimeter is two radii and the arc: 2r + rθ. Put in what you know, then solve it for r.", [line(.multiply([R, .add([.two, angle])]), round), line(R, done(r!))]))
                } else if let across = known[.chord] {
                    guard let s = TrigValues.exact(.function(.sin, Simplify.run(angle / .two)), true) ?? .function(.sin, Simplify.run(angle / .two)).evaluate().map({ .number(.real($0)) }) else { return .refused }
                    r = TrigValues.tidy(across / (.two * s))
                    steps.append(Step("Find the radius", "Half the chord is r sin(θ/2).", [line(R, done(r!))]))
                }
            } else if r == nil, let s = known[.arc], let area = known[.area] {
                r = TrigValues.tidy(.two * area / s)
                theta = TrigValues.tidy(s / r!)
                steps.append(Step("Find the radius", "Arc length is s = rθ and area is ½r²θ, so the area is ½rs. Put in what you know, then solve it for r.", [line(.multiply([.half, R, s]), area), line(R, done(r!))]))
                if wanted != [.radius] { steps.append(Step("Find the angle", "θ is the arc divided by the radius.", [line(T, s / r!, done(theta!))])) }
            } else if r == nil, let s = known[.arc], let round = known[.perimeter] {
                r = TrigValues.tidy((round - s) / .two)
                guard (r?.evaluate() ?? 0) > 0 else { return .refused }
                theta = TrigValues.tidy(s / r!)
                steps.append(Step("Find the radius", "The perimeter is two radii and the arc. Put in what you know, then solve it for r.", [line(.add([.multiply([.two, R]), s]), round), line(R, done(r!))]))
                if wanted != [.radius] { steps.append(Step("Find the angle", "θ is the arc divided by the radius.", [line(T, s / r!, done(theta!))])) }
            }
            // The perimeter and the area: a quadratic for the radius, and both of its answers can make a sector.
            if r == nil, let round = known[.perimeter], let area = known[.area], let P = round.evaluate(), let A = area.evaluate() {
                let under = TrigValues.tidy(.power(round, .two) - .multiply([.integer(16), area]))
                guard let inside = under.evaluate(), inside >= -1e-12, P > 0, A > 0 else { return .refused }
                let root = TrigRatios.root(under)
                let radii = (inside < 1e-12 ? [round / .integer(4)] : [(round - root) / .integer(4), (round + root) / .integer(4)]).map { TrigValues.tidy($0) }
                let sectors = radii.map { (r: $0, theta: TrigValues.tidy(.two * area / .power($0, .two))) }.filter { ($0.r.evaluate() ?? 0) > 0 && ($0.theta.evaluate() ?? 9) < 2 * .pi }
                steps.append(Step("Make an equation for the radius", "The perimeter is 2r + rθ and the area is ½r²θ. Put rθ = \(Format.text(round)) − 2r into the area.", [line(.multiply([.half, R, round - .multiply([.two, R])]), area)] + sectors.map { line(R, done($0.r)) }))
                guard let first = sectors.first else { return .refused }
                if sectors.count == 1 { (r, theta) = (first.r, first.theta) } else {
                    // (Two of them: only where the question says it wants both.)
                    guard askedUnit == nil || askedUnit?.name == lengthUnit, wanted == [.radius] || wanted == [.angle], has(#"\b(?:possible|radii|values|both)\b"#, input) else { return .refused }
                    let isAngle = wanted == [.angle]
                    if isAngle { steps.append(Step("Find each angle", "The area is ½r²θ, so θ is twice the area over r².", sectors.map { line(T, done($0.theta)) })) }
                    let answers = sectors.map { sector -> MathLine in
                        let value = isAngle ? sector.theta : sector.r, double = value.evaluate() ?? .nan
                        let shown: Expr = if let rounding = question.rounding, abs(double - double.rounded()) > 1e-10 { .symbol(rounding.text(double)) } else { done(value) }
                        return MathLine(isAngle ? T : R, shown, suffix: isAngle ? "radians" : lengthUnit)
                    }
                    guard case .answer(var problem) = told(answers, steps) else { return .refused }
                    problem.isTogether = false
                    return .answer(problem)
                }
            }
            if isMajor {
                // (Only from the radius and the smaller angle: an arc or an area that's given might be either one.)
                guard Set(known.keys) == [.radius, .angle] || isOfMinor && known[.radius] != nil && (known[.arc] != nil || known[.area] != nil), let minor = theta, (minor.evaluate() ?? 9) < .pi, wanted.allSatisfy({ [.arc, .area, .segment, .perimeter].contains($0) }) else { return .refused }
                let left = TrigValues.tidy(.multiply([.two, .pi]) - minor)
                steps.append(Step("Find the bigger angle", "All the way round is 2π radians.", [line(T, done(left))]))
                theta = left
            }
            guard let r, let theta, let radius = r.evaluate(), let angle = theta.evaluate(), radius > 0, angle > 0, angle < 2 * .pi else { return .refused }
            // (A segment or a chord is the smaller one, across less than half the circle.)
            if wanted.contains(where: { [.segment, .chord, .triangle, .segmentPerimeter].contains($0) }), angle >= .pi, !isMajor { return .refused }
            let sine: Expr = TrigValues.exact(.function(.sin, theta), true) ?? .number(.real(sin(angle)))
            let halfSine: Expr = TrigValues.exact(.function(.sin, Simplify.run(theta / .two)), true) ?? .number(.real(sin(angle / 2)))
            var answers: [MathLine] = [], close: [String] = []
            for part in wanted {
                var value: Expr, unit: String?
                switch part {
                case .radius: (value, unit) = (r, lengthUnit)
                case .diameter: (value, unit) = (.two * r, lengthUnit)
                case .angle: (value, unit) = (theta, "radians")
                case .arc:
                    (value, unit) = (r * theta, lengthUnit)
                    if isPlain, let turn { steps.append(Step("Find the arc", "It's \(Format.text(turn))/360 of the whole way round, 2πr.", [line(.symbol("arc"), .symbol("\(Format.text(turn))/360 × 2 × π × \(Format.text(r))"), done(value))])) } else { steps.append(Step("Find the arc", "Arc length is rθ, with θ in radians.", [line(.multiply([R, T]), .multiply([r, theta]), done(value))])) }
                case .area:
                    (value, unit) = (.multiply([.half, .power(r, .two), theta]), lengthUnit.map { $0 + "²" })
                    if isPlain, let turn { steps.append(Step("Find the area of the sector", "It's \(Format.text(turn))/360 of the whole circle, πr².", [line(.symbol("area"), .symbol("\(Format.text(turn))/360 × π × \(Format.text(r))²"), done(value))])) } else { steps.append(Step("Find the area of the sector", "It's ½r²θ, with θ in radians.", [line(.multiply([.half, .power(R, .two), T]), .multiply([.half, .power(r, .two), theta]), done(value))])) }
                case .perimeter:
                    (value, unit) = (.add([.multiply([.two, r]), .multiply([r, theta])]), lengthUnit)
                    if isPlain, let turn { steps.append(Step("Find the perimeter", "Two radii and the arc, which is \(Format.text(turn))/360 of the whole way round.", [line(.symbol("arc"), .symbol("\(Format.text(turn))/360 × 2 × π × \(Format.text(r))"), done(.multiply([r, theta]))), line(.symbol("perimeter"), .add([.multiply([.two, r]), done(.multiply([r, theta]))]), done(value))])) } else { steps.append(Step("Find the perimeter", "Two radii and the arc: 2r + rθ.", [line(.symbol("2r + rθ"), .add([.multiply([.two, r]), .multiply([r, theta])]), done(value))])) }
                case .chord:
                    (value, unit) = (.multiply([.two, r, halfSine]), lengthUnit)
                    steps.append(Step("Find the chord", "Half of it is r sin(θ/2), from the right-angled triangle made by halving the angle.", [line(.symbol("2r sin(θ/2)"), done(value))]))
                case .triangle:
                    (value, unit) = (.multiply([.half, .power(r, .two), sine]), lengthUnit.map { $0 + "²" })
                    steps.append(Step("Find the area of the triangle", "Two sides are radii, so it's ½r² sin θ.", [line(.symbol("½r² sin θ"), done(value))]))
                case .segment:
                    (value, unit) = (.multiply([.half, .power(r, .two), .add([theta, .multiply([.minusOne, sine])])]), lengthUnit.map { $0 + "²" })
                    steps.append(Step("Find the area of the segment", isMajor ? "The sector and the triangle together. ½r²θ − ½r² sin θ adds it on, as sin θ is negative here." : "The sector take away the triangle: ½r²θ − ½r² sin θ.", [line(.multiply([.half, .power(r, .two), theta]), done(.multiply([.half, .power(r, .two), theta]))),
                                                                                                                    line(.multiply([.half, .power(r, .two), .function(.sin, theta)]), done(.multiply([.half, .power(r, .two), sine]))), line(.symbol("segment"), done(value))]))
                case .segmentPerimeter:
                    (value, unit) = (.add([.multiply([r, theta]), .multiply([.two, r, halfSine])]), lengthUnit)
                    steps.append(Step("Find the perimeter of the segment", "The arc and the chord: rθ + 2r sin(θ/2).", [line(.symbol("rθ + 2r sin(θ/2)"), done(value))]))
                }
                if part != .angle, let askedUnit, let lengthUnit, let own = Self.length(lengthUnit), own.name != askedUnit.name {
                    let isArea = areas.contains(part), square = isArea ? "²" : "", (big, small) = own.scale > askedUnit.scale ? (own, (scale: askedUnit.scale, name: askedUnit.name)) : ((scale: askedUnit.scale, name: askedUnit.name), own)
                    let step = big.scale / small.scale, scale = isArea ? step * step : step
                    value = own.scale > askedUnit.scale ? .multiply([value, .integer(scale)]) : value / .integer(scale)
                    unit = askedUnit.name + square
                    steps.append(Step("Change it to \(unit ?? "")", "There are \(Format.text(.integer(step))) \(small.name) in 1 \(big.name)\(isArea ? ", so \(Format.text(.integer(scale))) \(small.name)² in 1 \(big.name)²" : "").", [MathLine(neat(value).value, suffix: unit)]))
                }
                let (shown, decimal) = neat(value), double = value.evaluate() ?? .nan
                guard double.isFinite else { return .refused }
                let isWhole = abs(double - double.rounded()) < 1e-10
                var answer = shown
                if let rounding = question.rounding, !isExact, !isWhole { answer = .symbol(rounding.text(double)) } else if let decimal { close.append(short(decimal) + (unit.map { " " + $0 } ?? "")) }
                let names: [Part: String] = [.area: "area", .arc: "arc length", .segment: "segment area", .triangle: "triangle area", .segmentPerimeter: "perimeter"]
                answers.append(wanted.count > 1 ? MathLine(.symbol(names[part] ?? part.rawValue), answer, suffix: unit) : MathLine(answer, suffix: unit))
            }
            return told(answers, steps, close: close.isEmpty ? nil : "≈ " + close.joined(separator: ", "))
        }
    }

    // MARK: Triangles with an angle in radians

    /// "In triangle ABC, AB = 7 cm, AC = 5 cm and angle BAC = 0.9 radians. Find the area of the triangle."
    private static func triangle(_ input: String) -> WordedTrig.Reading? {
        guard has(#"\btriangle\b"#, input), has(#"radian|\brads?\b|ᶜ"#, input), !has(#"\b(?:sector|arc|circle|segment)\b"#, input) else { return nil }
        var question = WordedTrig.Question(text: input)
        WordedTrig.takeRounding(&question)
        var text = question.text
        guard let named = take(#"\btriangle (?-i:([A-Z])([A-Z])([A-Z]))\b"#, from: &text) else { return .refused }
        let corners = Array(named[1...3])
        /// A side by the corner it's opposite.
        func opposite(_ a: String, _ b: String) -> String? { corners.contains(a) && corners.contains(b) && a != b ? corners.first { $0 != a && $0 != b } : nil }
        var sides: [String: Expr] = [:], angles: [String: Expr] = [:], unit: String?
        let number = #"(\d+(?:\.\d+)?|\d*√\d+)\s?(cm|mm|km|m)?(?![\w.]*\w)"#
        while let found = take(#"(?-i:\b([A-Z])([A-Z]))\s?(?:=|is)\s?\#(number)"#, from: &text) {
            guard let corner = opposite(found[1], found[2]), sides[corner] == nil, let value = Parser.expression(found[3]) else { return .refused }
            if !found[4].isEmpty { if let unit, unit != found[4] { return .refused }; unit = found[4] }
            sides[corner] = value
        }
        while let found = take(#"(?-i:\b([a-z]))\s?=\s?\#(number)"#, from: &text) {
            let corner = found[1].uppercased()
            guard corners.contains(corner), sides[corner] == nil, let value = Parser.expression(found[2]) else { return .refused }
            if !found[3].isEmpty { if let unit, unit != found[3] { return .refused }; unit = found[3] }
            sides[corner] = value
        }
        while let found = take(#"(?:\bangle |∠)(?-i:([A-Z])([A-Z])([A-Z])|([A-Z]))\s?(?:=|is)\s?((?:\d+(?:\.\d+)?)?\s?(?:π|pi)?(?:\s?/\s?\d+)?)\s?(?:radians?|rads?|ᶜ)(?![a-z])"#, from: &text) {
            let corner = found[4].isEmpty ? found[2] : found[4]
            guard corners.contains(corner), angles[corner] == nil, let value = Parser.expression(found[5]) else { return .refused }
            angles[corner] = value
        }
        let isTwo = take(#"\b(?:the )?(?:two|both) possible (?:values|sizes) (?:of|for) "#, from: &text, with: " ") != nil
        var wantedSide: String?, wantedAngle: String?, wantsArea = false
        if take(#"\barea(?: of (?:the )?triangle)?(?: (?-i:[A-Z]{3}))?"#, from: &text) != nil { wantsArea = true }
        if let found = take(#"(?:length (?:of )?)?(?:the )?(?:side )?(?-i:\b([A-Z])([A-Z])\b)"#, from: &text) { wantedSide = opposite(found[1], found[2]); if wantedSide == nil { return .refused } }
        if let found = take(#"(?:size of )?(?:the )?(?:\bangle |∠)(?-i:([A-Z])([A-Z])([A-Z])|([A-Z]))\b(?:,? in radians)?"#, from: &text) { wantedAngle = found[4].isEmpty ? found[2] : found[4] }
        let words = WordedTrig.split(text)
        let extra: Set<String> = ["triangle", "length", "radians", "size", "sizes"]
        guard [wantsArea, wantedSide != nil, wantedAngle != nil].filter({ $0 }).count == 1, words.maths.isEmpty, words.words.allSatisfy({ WordedTrig.plain.contains($0) || extra.contains($0) }), sides.count == 2, angles.count == 1, !question.isBroken,
              let (corner, turn) = angles.first, let theta = turn.evaluate(), theta > 0, theta < .pi else { return .refused }
        return MathSettings.$angles.withValue(.radians) {
            func told(_ value: Expr, _ suffix: String?, _ steps: [Step]) -> WordedTrig.Reading {
                let (shown, decimal) = neat(value), double = value.evaluate() ?? 0
                if let rounding = question.rounding, abs(double - double.rounded()) > 1e-10 { return Self.told([MathLine(.symbol(rounding.text(double)), suffix: suffix)], steps) }
                return Self.told([MathLine(shown, suffix: suffix)], steps, close: decimal.map { "≈ " + short($0) })
            }
            let exactSine = TrigValues.exact(.function(.sin, turn), true) ?? .number(.real(sin(theta)))
            let exactCosine = TrigValues.exact(.function(.cos, turn), true) ?? .number(.real(cos(theta)))
            let others = corners.filter { $0 != corner }
            if let p = sides[others[0]], let q = sides[others[1]] {
                // Two sides and the angle between them.
                if wantsArea {
                    let value = Expr.multiply([.half, p, q, exactSine])
                    return told(value, unit.map { $0 + "²" }, [Step("Use ½ab sin C", "Two sides and the angle between them. The angle is in radians.", [MathLine(.symbol("area"), .multiply([.half, p, q, .function(.sin, turn)]), neat(value).value)])])
                }
                guard wantedSide == corner else { return .refused }
                let square = TrigValues.tidy(.add([.power(p, .two), .power(q, .two), .multiply([.integer(-2), p, q, exactCosine])])), value = TrigRatios.root(square)
                let name = others.joined()
                return told(value, unit, [Step("Use the cosine rule", "Two sides and the angle between them. The angle is in radians.", [MathLine(.symbol("\(name)²"), .add([.power(p, .two), .power(q, .two), .multiply([.integer(-2), p, q, .function(.cos, turn)])]), neat(square).value)]),
                                          Step("Take the square root", "That was \(name)², and it's \(name) that's wanted.", [MathLine(.symbol(name), neat(value).value)])])
            }
            // A side and the angle opposite: the sine rule for another angle.
            guard let a = sides[corner], let find = wantedAngle, find != corner, let b = sides[find], let above = b.evaluate(), let below = a.evaluate() else { return .refused }
            let ratio = above * sin(theta) / below
            guard ratio <= 1 else { return .refused }
            let first = asin(ratio), second = .pi - first, hasTwo = second + theta < .pi - 1e-9 && ratio < 1 - 1e-12
            // (Two triangles fit and only one is asked for: there's no telling which.)
            guard hasTwo == isTwo else { return .refused }
            let values = hasTwo ? [first, second] : [first]
            let lines = values.map { MathLine(.symbol(find), TrigEquations.angle($0)) }
            let steps = [Step("Use the sine rule", "a/sin A = b/sin B: each side over the sine of the angle opposite it comes to the same.", [MathLine(.symbol("sin \(find)"), .multiply([b, .function(.sin, turn)]) / a, .number(.real(ratio)))]),
                         Step("Find the angle", hasTwo ? "π minus the angle has the same sine, and it leaves room for the third angle." : "sin⁻¹ undoes sin. Have the calculator in radians.", lines)]
            let answers = values.map { value in MathLine(.symbol(find), question.rounding.map { .symbol($0.text(value)) } ?? TrigEquations.angle(value)) }
            var problem = Problem(kind: .worded(question: "", answers: answers), text: "", usesDecimals: false, angles: .radians)
            problem.lead = steps
            return .answer(problem)
        }
    }

    // MARK: Values of a formula

    /// "f(x) = 2 sin x + cos 2x, x in radians. Find f(1.4)", "y = 3 sin 2x. Find y when x = 15°", "the depth is d = 6 + 2.5 sin(30t)°, where t is
    /// the time in hours after midnight. Find the depth at 2 am", "Find the maximum height".
    private static func formula(_ input: String) -> WordedTrig.Reading? {
        let letter = WordedTrig.letter
        guard let (range, parts) = groups(#"(?-i:\b([fgh])\s?\(\s?(\#(letter))\s?\)|\b([A-Za-z]))\s?=\s?((?:(?!\s(?:where|for|find|state|when|and|calculate|work|m|cm|metres)\b)[^=,;?.]|\.(?=\d))+)"#, in: input),
              let expr = Parser.expression(parts[4].trimmingCharacters(in: .whitespaces)), expr.containsTrig, expr.symbols.count == 1, let x = expr.symbols.first, TrigEquations.hasAngle(expr, x), parts[2].isEmpty || parts[2] == x else { return nil }
        let name = parts[1].isEmpty ? parts[3] : parts[1]
        var text = input
        text.replaceSubrange(range, with: " ⟂ ")
        var unit: AngleUnit?
        if parts[4].contains("°") { unit = .degrees } else if has(#"π|\bpi\b"#, parts[4]) { unit = .radians }
        if let found = take(#"\(?,?\s*\b(?:(?:where|with|and)\s+)?(?:(?:the\s+)?(?:angles?|\#(letter)|calculator)\s+)?(?:(?:is|are)\s+)?(?:measured\s+)?in (radians|degrees)\)?(?: mode)?"#, from: &text) {
            let said: AngleUnit = found[1].lowercased() == "radians" ? .radians : .degrees
            if let unit, unit != said { return .refused }
            unit = said
        }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeRounding(&question)
        text = question.text
        func value(_ at: Expr, _ measure: String?, _ steps: [Step]) -> WordedTrig.Reading? {
            guard let unit else { return .refused }
            return MathSettings.$angles.withValue(unit) {
                let put = expr.substituting(x, with: at)
                guard let double = put.evaluate(), double.isFinite else { return .refused }
                let label: Expr = parts[1].isEmpty ? .symbol(name) : .symbol("\(name)(\(Format.text(at))\(unit == .degrees ? "°" : ""))")
                let step = Step("Put \(x) = \(Format.text(at)) in", unit == .radians ? "The angle is in radians." : "The angle is in degrees.", [MathLine(label, put)])
                if measure != nil || at.number?.isExact == false || question.rounding != nil {
                    let text = question.rounding?.text(double) ?? Format.decimal((double * 1e6).rounded() / 1e6)
                    return told([MathLine(label, .symbol(text), suffix: measure)], steps + [step, Step("Work it out", "Use a calculator, set to \(unit == .radians ? "radians" : "degrees").", [MathLine(label, .number(.real(double)), relation: "≈")])])
                }
                let exact = TrigValues.exact(put, true)
                return told([MathLine(label, exact ?? .number(.real(double)))], steps + [step, Step("Work it out", "", [MathLine(label, exact ?? .number(.real(double)))])], close: exact.flatMap { $0.number?.rational?.isInteger == true ? nil : "≈ " + short(double) })
            }
        }
        // f(1.4)
        if !parts[1].isEmpty {
            guard let found = take(#"(?-i:\b\#(name))\s?\(\s?(\#(WordedTrig.size))\s?\)"#, from: &text), let at = WordedTrig.angle(found[1]) else { return nil }
            if let own = at.unit { if let unit, unit != own { return .refused }; unit = own }
            let (words, maths) = WordedTrig.split(text.replacingOccurrences(of: "⟂", with: " "))
            guard maths.isEmpty, !question.isBroken, words.allSatisfy({ WordedTrig.plain.contains($0) || ["function", "defined", "evaluate"].contains($0) }) else { return .refused }
            return value(at.value, nil, [])
        }
        // y when x = 15°
        if let found = groups(#"^\W*(?:(?:given|that|if|a|the|curve|has|equation|graph|of|function|is)\s+)*⟂[\s,.]*(?:and\s+)?(?:find|work out|calculate|what is|evaluate)\s+(?:the )?(?:exact )?(?:value of )?(?-i:\#(name))\s+(?:when|if|where|for|at)\s+(?-i:\#(x))\s?=\s?(\#(WordedTrig.size))[\s.?]*(?:give your answer)?[\s.]*$"#, in: text), let at = WordedTrig.angle(found.parts[1]) {
            if let own = at.unit { if let unit, unit != own { return .refused }; unit = own }
            // (With no unit at all, 15 or more is degrees; a small number could be either.)
            if unit == nil, let size = at.value.evaluate(), abs(size) >= 15 { unit = .degrees }
            return question.isBroken ? .refused : value(at.value, nil, [])
        }
        // A story: tides, wheels, temperatures. One thing asked, and no number or condition left over.
        guard !question.isBroken, let unit, let ask = groups(#"\b(?:find|calculate|work out|determine|what is|state|write down)\s+(?:the )?([^.?]*)"#, in: text) else { return nil }
        var asked = ask.parts[1]
        let story = String(text[..<ask.range.lowerBound]), after = String(text[ask.range.upperBound...])
        guard !has(#"[a-z]{3}"#, after), !has(#"\d|[≤<>]|\b(?:show|hence|given that|if)\b"#, story.replacingOccurrences(of: #"\b(?:0|zero)\s?≤\s?\w\s?≤\s?(?:24|12)\b"#, with: "", options: .regularExpression)) else { return nil }
        let measures = ["metres": "m", "meters": "m", "m": "m", "cm": "cm", "centimetres": "cm", "mm": "mm", "km": "km", "°c": "°C", "degrees celsius": "°C"]
        let measure = groups(#"\b(?-i:\#(name))\s?(metres|meters|centimetres|cm|mm|km|m|°C|degrees Celsius)\b|\b(?:in )(metres|centimetres|cm|°C)\b"#, in: story + " ").flatMap { measures[($0.parts[1].isEmpty ? $0.parts[2] : $0.parts[1]).lowercased()] }
        let things = #"(depth|height|temperature|value|displacement|distance|length|level|voltage|current|number|population|\#(NSRegularExpression.escapedPattern(for: name)))"#
        if let found = groups(#"^(?:possible )?(maximum|minimum|greatest|least|largest|smallest|highest|lowest)\s+(?:possible )?\#(things)\b(?: of (?:the )?[a-z ]+?)?(?: (?:in|above) the [a-z ]+)?\s*$"#, in: asked.trimmingCharacters(in: .whitespaces)) {
            guard found.parts[2].count == 1 || has(#"\b\#(found.parts[2])\b"#, story) else { return .refused }
            return MathSettings.$angles.withValue(unit) {
                guard let wave = TrigForms.wave(of: expr), let R = TrigForms.reach(wave) as Expr?, !has(#"[≤<]"#, story) else { return .refused }
                let isMost = ["maximum", "greatest", "largest", "highest"].contains(found.parts[1].lowercased())
                let edge = TrigValues.tidy(isMost ? wave.k + R : wave.k - R)
                let (shown, decimal) = neat(edge)
                let step = Step("Use the \(isMost ? "greatest" : "least") value of the wave", "Sine and cosine go from −1 to 1, so that part is \(isMost ? "at most \(Format.text(R))" : "at least \(Format.text(TrigValues.tidy(-R)))").", [MathLine(.symbol(name), isMost ? .add([wave.k, R]) : .add([wave.k, TrigValues.tidy(-R)]), shown)]).hinted(nil, TrigForms.reaching(wave))
                return told([MathLine(shown, suffix: measure)], [step], close: decimal.map { "≈ " + short($0) })
            }
        }
        // At a time: "when t = 3", "after 5 minutes", "at 2 am", "at midnight".
        let clock = has(#"\bhours? (?:after|since|past) midnight\b|\bafter midnight\b"#, story) && has(#"\bhours?\b"#, story)
        var at: Double?
        func pick(_ pattern: String) -> [String]? {
            guard let (range, parts) = groups(pattern, in: asked) else { return nil }
            asked.replaceSubrange(range, with: " ")
            return parts
        }
        if let found = pick(#"\b(?:when|at|if|at time) (?-i:\#(x))\s?=\s?(\d+(?:\.\d+)?)(?: (hours?|minutes?|seconds?|days?))?"#) { at = Double(found[1]) }
        else if let found = pick(#"\bafter (\d+(?:\.\d+)?) (hour|minute|second|day)s?\b"#) {
            guard has(#"\b\#(found[2])s?\b"#, story) else { return .refused }
            at = Double(found[1])
        } else if clock, let found = pick(#"\bat (\d{1,2})(?:[:.](\d\d))?\s?(am|pm|a\.m\.?|p\.m\.?)(?=\W|$)"#), let hour = Double(found[1]), (1...12).contains(hour) {
            at = (hour == 12 ? 0 : hour) + (Double(found[2]) ?? 0) / 60 + (found[3].lowercased().hasPrefix("p") ? 12 : 0)
        } else if clock, let found = pick(#"\bat (\d\d)[:.]?(\d\d)\b"#), let hour = Double(found[1]), let minute = Double(found[2]), hour < 24, minute < 60 { at = hour + minute / 60 }
        else if clock, pick(#"\bat (?:midday|noon)\b"#) != nil { at = 12 } else if clock, pick(#"\bat midnight\b"#) != nil { at = 0 }
        else if pick(#"^\s*initial "#) != nil { at = 0 }
        guard let at, let thing = groups(#"^\s*\#(things)\b(?: of (?:the )?[a-z ]+?)?(?: (?:in|above|below) the [a-z ]+)?\s*$"#, in: asked.trimmingCharacters(in: .whitespaces)), thing.parts[1].count == 1 || has(#"\b\#(thing.parts[1])\b"#, story) else { return .refused }
        let exact = Rational.parse(String(format: "%.6g", at)).map { Expr.number(.exact($0)) } ?? .number(.real(at))
        return value(exact, measure ?? "", [])
    }
}
