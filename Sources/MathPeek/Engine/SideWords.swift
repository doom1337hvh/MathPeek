import Foundation

/// A rectangle, square or triangle whose sides are fractions or surds: its area or its way round,
/// given exactly. (With whole numbers and decimals it's ordinary geometry, and done there.)
enum SideWords {
    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }

    static func problem(_ given: NumberQuestion) -> Problem? {
        guard has(#"√|\d/\d"#, given.text), has(#"\b(?:rectang\w*|squares?|triang\w*)\b"#, given.text), has(#"\b(?:area|perimeter)\b"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        guard !question.form.isRounded, question.form.unit == nil else { return nil }
        var rest = Telling(question.text)
        let isSquare = has(#"\bsquare (?:has|with|of|is)\b|\bsides? of (?:a|the) square\b|\ba square\b"#, rest.text) && !has(#"\brectang"#, rest.text), isTriangle = has(#"\btriang"#, rest.text)
        let size = #"(\((?:[\d√+−\- ]+)\)|\d*√\d+|\d+ \d+/\d+|\d+/\d+|\d+(?:\.\d+)?)"#, unit = #"(mm|cm|m|centimetres?|metres?|units)\b(?![²³^])"#
        // Each side with its name: "length (3 + √2) cm", "the width is 1 1/3 cm", "2√3 cm wide".
        var sides: [String: (text: String, unit: String)] = [:]
        func add(_ name: String, _ text: String, _ unit: String) -> Bool {
            let key = ["breadth": "width", "wide": "width", "long": "length", "high": "height", "side": "side", "sides": "side"][name] ?? name
            guard sides[key] == nil else { return false }
            sides[key] = (text, unit)
            return true
        }
        while let found = rest.take(#"\b(?:(?:the|a|its|with|of|and) )*(length|width|breadth|height|base|sides?)(?: (?:of|for) (?:the|a|this|each|one) (?:rectangle|square|triangle|side))?(?: of length| lengths?)? ?(?:is|of|=|are)? ?\#(size) ?\#(unit)"#) { guard add(found[1].lowercased(), found[2], found[3]) else { return nil } }
        while let found = rest.take(#"(?<![\d√+/)-] )(?<![\d√/(])\#(size) ?\#(unit) (long|wide|high)\b"#) { guard add(found[3].lowercased(), found[1], found[2]) else { return nil } }
        let names = Set(sides.keys)
        guard names == (isSquare ? ["side"] : isTriangle ? ["base", "height"] : ["length", "width"]), let one = sides.first?.value.unit, sides.values.allSatisfy({ $0.unit == one }), sides.values.contains(where: { has("√|/", $0.text) }) else { return nil }
        guard !rest.has(#"[\d√%]"#), let asked = rest.take(#"\#(NumberWords.ask) (?:the |its )?(?:exact )?(area|perimeter)(?: of (?:the|this) (?:rectangle|square|triangle))?(?:,? in cm²)?(?:,? (?:giving|give) your answer (?:as a (?:fraction|mixed number)[a-z ]*|in its simplest form|in the form [a-z] ?\+ ?[a-z]√\d+))?[.?]?$"#), rest.isSpent(allowing: "square") else { return nil }
        let isArea = asked[1].lowercased() == "area"
        guard isArea || !isTriangle else { return nil }
        let name = one.hasPrefix("c") ? "cm" : one.hasPrefix("mm") ? "mm" : one.hasPrefix("u") ? "units" : "m", suffix = isArea ? (name == "units" ? "square units" : name + "²") : name
        let ordered = ["length", "base", "side", "width", "height"].compactMap { sides[$0]?.text }
        let first = ordered[0], second = isSquare ? first : ordered[1]
        let rule = isTriangle ? "The area is half of the base times the height." : isArea ? (isSquare ? "The area is the side times itself." : "The area is the length times the width.") : (isSquare ? "There are four sides, all the same." : "There are two of each side.")
        func bare(_ text: String) -> String { text.trimmingCharacters(in: CharacterSet(charactersIn: "()")) }
        if !(first + second).contains("√") {
            guard let a = NumberWords.size(first), let b = NumberWords.size(second), let all = isArea ? a * b : (a + b).flatMap({ $0 * Rational(2) }), let value = isTriangle ? all / Rational(2) : all else { return nil }
            func top(_ size: Rational) -> String { Format.number(.exact(size)) }
            var steps: [Step] = [Step(isArea ? "Multiply the sides" : "Add the sides", rule + (first.contains(" ") || second.contains(" ") ? " Write each mixed number as one fraction first." : ""), [NumberWords.line(isTriangle ? "1/2 × \(top(a)) × \(top(b))" : isArea ? "\(top(a)) × \(top(b))" : "2 × (\(top(a)) + \(top(b)))", top(value))])]
            var form = question.form
            if !form.isDecimal, !form.isFraction { form.isMixed = true }
            guard let answer = NumberWords.answer(.exact(value), .measure(suffix), form, steps: &steps) else { return nil }
            return NumberWords.told(asked[1].lowercased(), answer, steps)
        }
        let sum = isTriangle ? "1/2 × (\(bare(first))) × (\(bare(second)))" : isArea ? (isSquare ? "(\(bare(first)))^2" : "(\(bare(first))) × (\(bare(second)))") : (isSquare ? "4 × (\(bare(first)))" : "2 × ((\(bare(first))) + (\(bare(second))))")
        guard let expr = Parser.expression(sum), expr.symbols.isEmpty, let worked = Engine.solve(Problem(kind: .evaluate(expr), text: "", usesDecimals: false), angles: .degrees), var answer = worked.answers.first else { return nil }
        answer.suffix = suffix
        if answer.parts.count > 1, let last = answer.parts.last { answer.parts = [last] }
        return NumberWords.told(asked[1].lowercased(), answer, [Step("Write it as a sum", rule, [MathLine(expr)])] + worked.steps)
    }
}
