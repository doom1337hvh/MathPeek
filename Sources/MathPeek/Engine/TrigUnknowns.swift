import Foundation

/// Trig questions with a second letter in them: "x = 60° is a solution of 4cos x = k. Find k", "the curve y = a sin x + b passes through
/// (0°, 2) and (90°, 5)"; and what's asked about the solutions once they're found: "The solutions are α and β, where α < β. Find β − α".
enum TrigUnknowns {
    private static let words: Set<String> = ["constant", "constants", "has", "have", "satisfies", "satisfy", "at", "when", "point", "points", "passes", "pass", "through", "goes", "curve", "graph", "coordinates", "lies", "on", "also", "know", "unknown", "positive", "negative"]

    static func read(_ input: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\b(?:solution|root|satisf\w+|passes|pass|goes) |\blies on\b"#, input), input.contains("=") else { return nil }
        let letter = WordedTrig.letter, size = WordedTrig.size
        var text = input.replacingOccurrences(of: "≡", with: "=")
        // "x = 50° is one solution of sin x = k. Find the other solution between 0° and 360°": k comes from the one that's given.
        if WordedTrig.has(#"\b(?:other|another|second)\b"#, text), let (range, parts) = WordedTrig.groups(#"^\W*(?:given that |the angle )?(?-i:(\#(letter)))\s?=\s?(\#(size)) is (?:a|one)(?: of the)? (?:solutions?|roots?) (?:of|to) (?:the equation )?([^.;,=]*?)\s?=\s?(?-i:([a-z]))(?=\W|$)(?!\s?[-+*/(\d])"#, in: text),
           parts[4] != parts[1], let at = WordedTrig.angle(parts[2]), let left = Parser.expression(parts[3]), left.symbols == [parts[1]], TrigEquations.hasAngle(left, parts[1]), let unit = at.unit ?? (input.contains("°") ? .degrees : nil),
           let value = MathSettings.$angles.withValue(unit, operation: { left.substituting(parts[1], with: at.value).evaluate() }), value.isFinite {
            text.replaceSubrange(range, with: "One solution is \(parts[1]) = \(parts[2]). The equation is \(parts[3]) = \(String(format: "%.12f", value))")
            return WordedTrig.has(#"\b\#(parts[4])\b"#, String(text[range.lowerBound...]).replacingOccurrences(of: parts[3], with: "")) ? .refused : WordedTrig.single(text) ?? .refused
        }
        // The letters wanted, "find the value of k", "find the values of a and b".
        guard let asked = WordedTrig.groups(#"\b(?:find|work out|calculate|determine|what is|state|write down)\s+(?:the )?(exact )?(?:(?:possible )?(values?|size) of )?(?:the constants? )?(?-i:([a-zα-ω]))(?:(?:,? and |, )(?:the value of )?(?-i:([a-zα-ω])))?(?=\s*(?:[.,;?]|$|giving|in|to))"#, in: text) else { return nil }
        let wanted = asked.parts[3...4].filter { !$0.isEmpty }
        text.replaceSubrange(asked.range, with: " . ")
        // Points it goes through.
        var points: [(x: Expr, y: Expr)] = []
        while let found = WordedTrig.groups(#"\(\s?(\#(size))\s?,\s?(-?\d+(?:\.\d+)?|-?\s?√?\d+(?:\s?/\s?√?\d+)?)\s?\)"#, in: text) {
            guard let at = WordedTrig.angle(found.parts[1]), let up = Parser.expression(found.parts[2]) else { return nil }
            points.append((at.value, up))
            text.replaceSubrange(found.range, with: at.unit == .degrees ? " ° " : " ")
        }
        let isDegreesSaid = input.contains("°")
        text = text.replacingOccurrences(of: " ° ", with: " ")
        // The solution that's given: the letter that's a number.
        var known: (name: String, value: Expr)?
        if points.isEmpty {
            guard let found = WordedTrig.groups(#"(?<!(?:sin|cos|tan|sec|cot|\d|[²³)+*/=-]) ?)(?<![\w²³)=+*/-])(?-i:(\#(letter)))\s?=\s?(\#(size))(?=\s*(?:[.,;?]|$|is|are|satisfies|and|in|where|to))(?!\s?[+*/-])"#, in: text), let at = WordedTrig.angle(found.parts[2]), !wanted.contains(found.parts[1]) else { return nil }
            known = (found.parts[1], at.value)
            text.replaceSubrange(found.range, with: at.unit == .radians ? " in radians " : " ")
        }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        let (said, maths) = WordedTrig.split(question.text)
        let equations = maths.filter { $0.contains("=") }.compactMap { item -> Equation? in
            let sides = item.components(separatedBy: "=")
            guard sides.count == 2, let left = Parser.expression(sides[0]), let right = Parser.expression(sides[1]) else { return nil }
            return Equation(left: left, right: right)
        }
        guard equations.count == 1, maths.filter({ $0.contains("=") }).count == 1, let equation = equations.first, case let whole = equation.left - equation.right, whole.containsTrig else { return nil }
        guard !question.isBroken, question.kind == nil, maths.allSatisfy({ $0.contains("=") || $0 == "," || $0 == known?.name || wanted.contains($0) || $0 == "°" }), said.allSatisfy({ WordedTrig.plain.contains($0) || words.contains($0) }) else { return .refused }
        let unit = question.unit ?? (isDegreesSaid ? .degrees : .degrees)
        // "where k is a positive constant"
        let sign: Double? = said.contains("positive") ? 1 : (said.contains("negative") ? -1 : nil)
        return MathSettings.$angles.withValue(unit) {
            if let known {
                guard wanted.count == 1, let k = wanted.first, whole.symbols == [known.name, k] else { return .refused }
                if let range = question.range, question.rangeOf == known.name || question.rangeOf == nil, let at = known.value.evaluate(), let low = range.low.evaluate(), let high = range.high.evaluate(), at < low || at > high { return .refused }
                let left = equation.left.substituting(known.name, with: known.value), right = equation.right.substituting(known.name, with: known.value)
                let put = Step("Put \(known.name) = \(Format.text(known.value))\(unit == .degrees ? "°" : "") in", "It's a solution, so the two sides are equal there.", [MathLine(left, right)])
                if TrigEquations.hasAngle(left - right, k) {
                    // The letter's in the angle as well: solved like any other, in the range it's said to be in.
                    guard question.rangeOf == k, let range = question.range else { return .refused }
                    var problem = Problem(kind: .solve([Equation(left: left, right: right)], unknowns: [k]), text: input, usesDecimals: false, angles: unit)
                    problem.trig = TrigAsk(range: range, rounding: question.rounding)
                    problem.lead = [put]
                    guard let solution = Engine.solve(problem, angles: unit), !solution.answers.isEmpty, solution.answers.count == 1 || asked.parts[2].lowercased() == "values" else { return .refused }
                    // (In sin(x + a)° the ° is written already, and a is a plain number.)
                    if WordedTrig.has(#"\)\s?°"#, input), !WordedTrig.has(#"(?-i:\#(k))\s?[<≤]\s?\d+\s?°"#, input) {
                        return WordedTrig.told(solution.answers.map { line in var line = line; line.suffix = nil; return line }, solution.steps, close: solution.approximation?.replacingOccurrences(of: "°", with: ""))
                    }
                    return .answer(problem)
                }
                guard question.rangeOf != k, let form = PolynomialForm(Simplify.expand(left - right), in: k), let c0 = value(form.coefficient(0)), let c1 = value(form.coefficient(1)) else { return .refused }
                var values: [Expr] = []
                if form.degree == 1, !c1.isZero { values = [TrigValues.tidy(-c0 / c1)] } else if form.degree == 2, c1.isZero, let c2 = value(form.coefficient(2)) {
                    let square = TrigValues.tidy(-c0 / c2)
                    guard let double = square.evaluate(), double > 0 else { return .refused }
                    values = [TrigRatios.root(square), TrigValues.tidy(-TrigRatios.root(square))]
                }
                if let sign { values = values.filter { ($0.evaluate() ?? 0) * sign > 0 } }
                guard !values.isEmpty, values.count == 1 || asked.parts[2].lowercased() == "values" else { return .refused }
                return answered(values.map { (k, $0) }, [put], "Work out \(k)", question, together: false)
            }
            // Each point put in makes an equation.
            guard points.count == wanted.count, (1...2).contains(points.count) else { return .refused }
            let others = whole.symbols.subtracting(wanted).subtracting(["y"])
            guard others.count == 1, let x = others.first, whole.symbols.contains("y"), Set(wanted).isSubset(of: whole.symbols), question.range == nil else { return .refused }
            var rows: [[Double]] = [], lines: [MathLine] = []
            for point in points {
                let left = equation.left.substituting(x, with: point.x).substituting("y", with: point.y), right = equation.right.substituting(x, with: point.x).substituting("y", with: point.y)
                if wanted.contains(where: { TrigEquations.hasAngle(left - right, $0) }) { return .refused }
                func at(_ values: [Double]) -> Double? { (left - right).evaluate(Dictionary(uniqueKeysWithValues: zip(wanted, values))) }
                let nought = wanted.map { _ in 0.0 }
                guard let base = at(nought) else { return .refused }
                var row: [Double] = []
                for index in wanted.indices {
                    var one = nought, two = nought
                    (one[index], two[index]) = (1, 2)
                    guard let a = at(one), let b = at(two), abs(b - 2 * a + base) < 1e-9 else { return .refused }
                    row.append(a - base)
                }
                rows.append(row + [-base])
                lines.append(MathLine(TrigValues.exact(left, true) ?? left, right))
            }
            let found: [Double]
            if rows.count == 1 { guard abs(rows[0][0]) > 1e-9 else { return .refused }; found = [rows[0][1] / rows[0][0]] } else {
                let d = rows[0][0] * rows[1][1] - rows[0][1] * rows[1][0]
                guard abs(d) > 1e-9 else { return .refused }
                found = [(rows[0][2] * rows[1][1] - rows[0][1] * rows[1][2]) / d, (rows[0][0] * rows[1][2] - rows[0][2] * rows[1][0]) / d]
            }
            if let sign, found.contains(where: { $0 * sign <= 0 }) { return .refused }
            let values = found.map { TrigEquations.recognised(($0 * 1e10).rounded() / 1e10) }
            return answered(Array(zip(wanted, values)), [Step("Put \(points.count == 1 ? "the point" : "each point") in", "The graph goes through \(points.count == 1 ? "it" : "them"), so the coordinates fit the equation.", lines)], points.count == 1 ? "Work out \(wanted[0])" : "Solve them together", question, together: true)
        }
    }

    /// A number with sines and cosines in it, exactly where it can be.
    private static func value(_ expr: Expr) -> Expr? {
        guard expr.symbols.isEmpty, let double = expr.evaluate(), double.isFinite else { return nil }
        return expr.containsTrig ? TrigValues.exact(expr, true) ?? .number(.real(double)) : TrigValues.tidy(expr)
    }

    private static func answered(_ values: [(name: String, value: Expr)], _ steps: [Step], _ title: String, _ question: WordedTrig.Question, together: Bool) -> WordedTrig.Reading? {
        var answers: [MathLine] = [], close: [String] = []
        for (name, value) in values {
            guard let double = value.evaluate(), double.isFinite else { return .refused }
            let isWhole = value.number?.rational?.isInteger == true
            if question.wantsExact, value.number?.isExact == false { return .refused }
            if let rounding = question.rounding, !isWhole { answers.append(MathLine(.symbol(name), .symbol(rounding.text(double)))); continue }
            answers.append(MathLine(.symbol(name), value))
            if !isWhole, value.number?.isExact != false { close.append(TrigForms.close(double)) }
        }
        guard case .answer(var problem) = WordedTrig.told(answers, steps + [Step(title, title.hasPrefix("Solve") ? "" : "Work out what you can, then get \(Set(values.map(\.name)).count == 1 ? values[0].name : "each letter") on its own.", values.map { MathLine(.symbol($0.name), $0.value) })], close: close.isEmpty ? nil : "≈ " + close.joined(separator: ", ")) else { return nil }
        problem.isTogether = together && answers.count > 1
        return .answer(problem)
    }

    // MARK: About the solutions

    /// "The solutions of cos x = 0.35 for 0° ≤ x ≤ 360° are α and β, where α < β. Find β − α", "Find the difference between the two solutions of …".
    static func fromSolutions(_ question: WordedTrig.Question) -> WordedTrig.Reading? {
        var text = question.text
        let letter = #"[a-zA-Zα-ω]"#
        var names: [String] = [], wanted: Expr?, words = ""
        if let (range, parts) = WordedTrig.groups(#"\b(?:are|solutions?|roots|called|namely|by|has|have)(?: (?:two|the|solutions|roots|called|named|denoted by|are))*[\s,]*\(?(?-i:(\#(letter)))°? and (?-i:(\#(letter)))\b°?\)?(?:[\s,]*(?:\(|where|with|and|such that|given that)?\s*(?-i:(\#(letter)))\s?(<|>)\s?(?-i:(\#(letter)))\)?)?"#, in: text), parts[1] != parts[2] {
            names = [parts[1], parts[2]]
            var isTold = false
            if !parts[3].isEmpty {
                guard Set([parts[3], parts[5]]) == Set(names) else { return .refused }
                names = parts[4] == "<" ? [parts[3], parts[5]] : [parts[5], parts[3]]
                isTold = true
            }
            text.replaceSubrange(range, with: " , ")
            guard let ask = WordedTrig.groups(#"\b(?:find|work out|calculate|determine|what is|write down|state)\s+(?:the )?(?:exact )?(?:values? of )?([^.;?=]*?)(?=\s*(?:[.;?,]|$))"#, in: text), let expr = Parser.expression(ask.parts[1]), Set(names) == expr.symbols, !expr.containsTrig else { return names.contains { text.contains($0) } ? .refused : nil }
            text.replaceSubrange(ask.range, with: " . ")
            // (Not told which is the bigger, it has to come to the same either way round.)
            if !isTold {
                guard let one = expr.evaluate([names[0]: 1.3, names[1]: 2.9]), let two = expr.evaluate([names[0]: 2.9, names[1]: 1.3]), abs(one - two) < 1e-9 else { return .refused }
            }
            wanted = expr
            words = "Work out \(Format.text(expr))"
        } else if text.contains("="), let (range, _) = WordedTrig.groups(#"\b(?:the )?(?:positive )?difference between (?:the )?(?:(?:two|largest|greatest|biggest|smallest|least) )?(?:possible |different )?(?:(?:values?|solutions?|roots?|angles?)(?: of)?)?(?:\s*\b(?:and|from) (?:the )?(?:largest|greatest|biggest|smallest|least) (?:values?|solutions?|roots?|angles?)(?: of)?)?"#, in: text) {
            let isEnds = WordedTrig.has(#"\b(?:largest|greatest|biggest)\b"#, String(text[range]))
            text.replaceSubrange(range, with: " ")
            names = ["a", "b"]
            wanted = Expr.symbol("b") - .symbol("a")
            words = isEnds ? "Take the smallest from the largest" : "Take one from the other"
        }
        guard let wanted else { return nil }
        guard !question.isBroken, let range = question.range, question.kind == nil else { return .refused }
        let isEnds = words.contains("largest")
        let (said, maths) = WordedTrig.split(text.replacingOccurrences(of: "≡", with: "="))
        let extra: Set<String> = ["has", "have", "two", "are", "acute"]
        guard let written = maths.first(where: { WordedTrig.trigEquation($0) != nil }), let (equation, x) = WordedTrig.trigEquation(written), maths.allSatisfy({ $0 == written || $0 == x || $0 == "," }),
              said.allSatisfy({ WordedTrig.plain.contains($0) || extra.contains($0) }), question.rangeOf == nil || question.rangeOf == x else { return .refused }
        let unit = question.unit ?? .degrees
        var problem = Problem(kind: .solve([equation], unknowns: [x]), text: written, usesDecimals: false, angles: unit)
        problem.trig = TrigAsk(range: range)
        return MathSettings.$angles.withValue(unit) {
            guard let solution = Engine.solve(problem, angles: unit) else { return .refused }
            let values = solution.answers.compactMap { $0.parts.last?.evaluate() }.sorted()
            guard values.count == solution.answers.count, values.count == 2 || isEnds && values.count > 2, let low = values.first, let high = values.last, let result = wanted.evaluate([names[0]: low, names[1]: high]) else { return .refused }
            let angle = TrigEquations.angle(result), mark = unit == .degrees ? "°" : nil, isNice = unit == .degrees ? abs(result - result.rounded()) < 1e-9 : Format.text(angle).contains("π") || result == 0
            // (Only a sum or a difference is an angle.)
            guard wanted.evaluate([names[0]: 2, names[1]: 4]).map({ two in wanted.evaluate([names[0]: 1, names[1]: 2]).map { abs(two - 2 * $0) < 1e-9 } ?? false }) == true else { return .refused }
            let shown: Expr = if let rounding = question.rounding, !isNice { .symbol(rounding.text(result)) } else { angle }
            let isNamed = names != ["a", "b"] || !words.hasPrefix("Take")
            let last = Step(words, isNamed ? "\(names[0]) is the smaller one." : "", [isNamed ? MathLine(wanted, angle, suffix: mark) : MathLine(TrigEquations.angle(high) - TrigEquations.angle(low), angle, suffix: mark)])
            return WordedTrig.told([MathLine(shown, suffix: mark)], solution.steps + [last], close: isNice || question.rounding != nil ? nil : "≈ " + (unit == .degrees ? Format.decimal((result * 10).rounded() / 10) + "°" : TrigForms.close(result)))
        }
    }
}
