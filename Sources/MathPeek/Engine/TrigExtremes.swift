import Foundation

/// The greatest and least values of an expression in sines and cosines, and where they are, when it's more than one wave over a whole
/// turn: a square of one, "4 − cos²x", only part of the graph ("for 0° ≤ x ≤ 30°"), the angle asked for by itself, or the coordinates
/// of the highest or lowest point. The graph itself is gone over, and what it comes to is written exactly where it can be.
enum TrigExtremes {
    private static let most = ["maximum", "greatest", "largest", "highest", "max", "biggest"], least = ["minimum", "least", "smallest", "lowest", "min"]
    private static let words: Set<String> = [
        "takes", "take", "taken", "has", "have", "reaches", "reach", "attains", "attained", "reached", "its", "occurs", "occur", "happens", "does", "function", "curve", "graph", "point", "points", "coordinates", "co-ordinates", "coordinate", "varies", "expression",
        "at", "first", "can", "be", "will", "state", "turning",
    ]

    static func read(_ input: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\b(?:maximum|minimum|greatest|least|largest|smallest|highest|lowest|biggest|max|min)\b"#, input), !input.contains("R sin"), !input.contains("R cos") else { return nil }
        var question = WordedTrig.Question(text: TrigForms.filled(input))
        WordedTrig.takeConditions(&question)
        var text = question.text
        func take(_ pattern: String, with: String = " , ") -> (at: Int, parts: [String])? {
            guard let (range, parts) = WordedTrig.groups(pattern, in: text) else { return nil }
            let at = text.distance(from: text.startIndex, to: range.lowerBound)
            text.replaceSubrange(range, with: with)
            return (at, parts)
        }
        let kinds = (most + least).joined(separator: "|"), letter = WordedTrig.letter
        // Where it is: "the smallest positive value of x for which …", "the angle at which … is greatest".
        let place = take(#"\b(?:(smallest|least|lowest|first) (?:possible )?)?(positive )?(?:(?:values?|sizes?) of (?:the angle )?(?-i:(\#(letter)))|angles?(?: (?-i:(\#(letter))))?|(?<=find )(?-i:(\#(letter))))[\s,]*(?:at which|for which|where|when|that (?:gives?|makes?))\b"#)
        // What of it: the words for greatest and least, in order.
        var asks: [(at: Int, isMost: Bool)] = []
        while let found = take(#"\b(?:at its |at a |an? )?(\#(kinds))\b(?: possible)?"#, with: " ") { asks.append((found.at, most.contains(found.parts[1].lowercased()))) }
        guard (1...2).contains(asks.count) else { return nil }
        let isPoint = WordedTrig.has(#"\bco-?ordinates?\b"#, text) && WordedTrig.has(#"\bpoints?\b"#, text)
        let (said, maths) = WordedTrig.split(text)
        let items = maths.map { $0.replacingOccurrences(of: #"^(?:y|[fgh]\s?\(\s?[a-zθ]\s?\))\s?=\s?"#, with: "", options: .regularExpression) }.filter { $0 != "," && $0 != "y" }
        guard let written = items.first(where: { Parser.expression($0)?.containsTrig == true }), let expr = Parser.expression(written), expr.symbols.count == 1, let x = expr.symbols.first, TrigEquations.hasAngle(expr, x) else { return nil }
        // From here on it's this kind of question: an answer to all of it, or none.
        guard !question.isBroken, items.allSatisfy({ $0 == written || $0 == x }), said.allSatisfy({ WordedTrig.plain.contains($0) || words.contains($0) }), question.rangeOf == nil || question.rangeOf == x else { return .refused }
        let named = place.map { [$0.parts[3], $0.parts[4], $0.parts[5]].first { !$0.isEmpty } ?? "" } ?? ""
        guard named.isEmpty || named == x else { return .refused }
        let isFirst = place.map { !$0.parts[1].isEmpty } ?? false, isPositive = place.map { !$0.parts[2].isEmpty } ?? false
        // (Asked for only the angle where the greatest value is spoken of after it.)
        let wantsValue = place.map { place in asks.contains { $0.at < place.at } } ?? !isPoint
        // (An angle with nothing to say which: there's one in every turn.)
        if place != nil || isPoint, question.range == nil, !(isFirst && isPositive) { return .refused }
        if WordedTrig.has(#"\bcoordinates?\b"#, text), !isPoint { return .refused }

        let unit = question.unit ?? .degrees
        return MathSettings.$angles.withValue(unit) {
            let turn = unit == .degrees ? 360.0 : 2 * .pi
            // As far as the graph goes before it starts again.
            var span = turn
            if question.range == nil {
                let slopes = TrigEquations.angles(in: expr, x).compactMap { TrigEquations.linear($0, x)?.slope }
                guard let turns = (1...12).first(where: { n in slopes.allSatisfy { abs($0 * Double(n) - ($0 * Double(n)).rounded()) < 1e-9 } }) else { return .refused }
                span *= Double(turns)
            }
            let low = question.range?.low.evaluate() ?? 0, high = question.range?.high.evaluate() ?? span
            guard low < high, high - low <= turn * 12 else { return .refused }
            let f = TrigEquations.compiled(expr, x)
            var answers: [MathLine] = [], steps: [Step] = [], close: [String] = []
            let mark = unit == .degrees ? "°" : nil
            let limits = question.range.map { "for \($0.text(x))" } ?? "over a whole turn"
            for ask in asks {
                guard let (value, places) = best(f, from: low, to: high, turn, isMost: ask.isMost, question.range) else { return .refused }
                let exact = whole(value, expr, x, places), word = ask.isMost ? "maximum" : "minimum"
                let isWhole = exact.number?.rational?.isInteger == true
                let shown = places.filter { !isPositive || $0 > 1e-9 }
                guard let start = shown.first else { return .refused }
                steps += working(expr, x, start, exact, ask.isMost, limits, isWhole: question.range == nil)
                if wantsValue {
                    if let rounding = question.rounding, place == nil, !isWhole { answers.append(MathLine(.symbol(word), .symbol(rounding.text(value)))) } else {
                        answers.append(MathLine(.symbol(word), exact))
                        if !isWhole, exact.number?.isExact != false { close.append(TrigForms.close(value)) }
                    }
                }
                let chosen = isFirst ? [start] : shown
                if place != nil || isPoint, chosen.count > 6 { return .refused }
                if isPoint {
                    for at in chosen {
                        let angle = TrigEquations.angle(at), isNice = unit == .degrees ? abs(at - at.rounded()) < 1e-9 : at == 0 || Format.text(angle).contains("π")
                        guard isNice || question.rounding != nil, isWhole || exact.number?.isExact != false || question.rounding != nil else { return .refused }
                        answers.append(MathLine(.symbol("(\(isNice ? Format.text(angle) : question.rounding!.text(at))\(mark ?? ""), \(exact.number?.isExact == false ? question.rounding!.text(value) : Format.text(exact)))")))
                    }
                } else if place != nil {
                    for at in chosen {
                        let angle = TrigEquations.angle(at), isNice = unit == .degrees ? abs(at - at.rounded()) < 1e-9 : Format.text(angle).contains("π")
                        if let rounding = question.rounding, !isNice { answers.append(MathLine(.symbol(x), .symbol(rounding.text(at)), suffix: mark)) } else {
                            answers.append(MathLine(.symbol(x), angle, suffix: mark))
                            if !isNice { close.append("\(x) ≈ \(unit == .degrees ? Format.decimal((at * 10).rounded() / 10) + "°" : TrigForms.close(at))") }
                        }
                    }
                }
            }
            guard !answers.isEmpty else { return .refused }
            return WordedTrig.told(answers, steps, close: close.isEmpty ? nil : (close[0].contains("≈") ? "" : "≈ ") + close.joined(separator: ", "))
        }
    }

    /// The most (or least) the graph gets to and every place it does, or nil where it goes on for ever or only nears it.
    private static func best(_ f: @escaping (Double) -> Double, from low: Double, to high: Double, _ turn: Double, isMost: Bool, _ range: AngleRange?) -> (Double, [Double])? {
        let count = max(1440, Int((high - low) / turn * 1440)), width = (high - low) / Double(count), sign = isMost ? 1.0 : -1
        let g = { (t: Double) in sign * f(t) }
        // (Half a step off, clear of the places where a tangent has no value: it's large on both sides of one all the same.)
        let samples = (0..<count).map { g(low + (Double($0) + 0.5) * width) }
        guard samples.allSatisfy(\.isFinite) else { return nil }
        guard let peak = samples.max(), let bottom = samples.min(), peak - bottom > 1e-9 else { return nil }
        func snapped(_ at: Double) -> Double {
            let size = turn / 360
            for parts in [1.0, 2, 7, 11, 60] { let near = (at / size * parts).rounded() / parts * size; if abs(near - at) < 3e-4 * size, g(near) >= g(at) - 1e-13 * max(1, abs(g(at))) { return near } }
            return at
        }
        var places: [Double] = []
        for i in 0..<count where samples[i] >= (i > 0 ? samples[i - 1] : -.infinity) && samples[i] >= (i + 1 < count ? samples[i + 1] : -.infinity) {
            // The top between its neighbours: where the slope is nought.
            var a = max(low, low + (Double(i) - 0.5) * width), b = min(high, low + (Double(i) + 1.5) * width)
            let hair = turn * 1e-6
            func slope(_ t: Double) -> Double { g(min(t + hair, high)) - g(max(t - hair, low)) }
            for _ in 0..<60 { let middle = (a + b) / 2; if slope(middle) > 0 { a = middle } else { b = middle } }
            places.append(snapped((a + b) / 2))
        }
        // (At an end of the range the top may be the end itself.)
        for end in [low, high] where !places.contains(where: { abs($0 - end) < turn * 1e-7 }) { places.append(end) }
        // (tan x and 1/sin x climb without end: far more between two steps than along all the rest of the graph.)
        guard let value = places.map(g).max(), value.isFinite, value >= peak - 1e-9 * max(1, abs(peak)), value - peak < 0.02 * spread(samples) + 1e-9, peak - samples.sorted()[count / 2] < 200 * (1 + spread(samples)) else { return nil }
        let all = TrigEquations.distinct(places.filter { g($0) >= value - 1e-9 * max(1, abs(value)) }.map(snapped), turn * 1e-6)
        let kept = all.filter { at in
            if abs(at - low) < turn * 1e-7 { return range?.includesLow ?? true }
            if abs(at - high) < turn * 1e-7 { return range?.includesHigh ?? true }
            return true
        }
        return kept.isEmpty ? nil : (sign * value, kept)
    }

    /// How far apart the middle half of the heights are.
    private static func spread(_ samples: [Double]) -> Double {
        let ordered = samples.sorted()
        return ordered[ordered.count * 3 / 4] - ordered[ordered.count / 4]
    }

    /// The value written exactly: from the angle itself, or as a fraction, a root, or a number and a root.
    private static func whole(_ value: Double, _ expr: Expr, _ x: String, _ places: [Double]) -> Expr {
        if let at = places.first, let exact = TrigValues.exact(expr.substituting(x, with: TrigEquations.angle(at)), true), abs((exact.evaluate() ?? .nan) - value) < 1e-9 * max(1, abs(value)) { return exact }
        let plain = TrigEquations.recognised((value * 1e11).rounded() / 1e11)
        if plain.number?.isExact != false { return plain }
        for halves in (-200...200).sorted(by: { abs($0) < abs($1) }) {
            let rest = value - Double(halves) / 2, square = rest * rest, top = (square * 4).rounded()
            guard top > 0, top < 20_000, abs(square * 4 - top) < 1e-9 * max(1, top), let under = Rational.make(Int(top), 4) else { continue }
            let root = TrigRatios.root(.number(.exact(under)))
            return TrigValues.tidy(.fraction(halves, 2) + (rest < 0 ? -root : root))
        }
        return .number(.real(value))
    }

    private static func working(_ expr: Expr, _ x: String, _ at: Double, _ value: Expr, _ isMost: Bool, _ limits: String, isWhole: Bool) -> [Step] {
        let word = isMost ? "greatest" : "least"
        // A square of one wave: from nought to the square of its height.
        let terms: [Expr] = if case .add(let parts) = Simplify.run(expr) { parts } else { [Simplify.run(expr)] }
        let moving = terms.filter { !$0.symbols.isEmpty }
        if isWhole, moving.count == 1 {
            let factors: [Expr] = if case .multiply(let parts) = moving[0] { parts } else { [moving[0]] }
            if let power = factors.first(where: { !$0.symbols.isEmpty }), case .power(let base, .number(let n)) = power, n.integer == 2, let wave = TrigForms.wave(of: base), wave.k.isZero {
                let R = TrigForms.reach(wave), square = TrigValues.tidy(.power(R, .two))
                var steps: [Step] = []
                if !wave.a.isZero, !wave.b.isZero { steps.append(Step("Write it as one wave", "a sin x + b cos x is R sin(x + α), where R is √(a² + b²).", [MathLine(.symbol("R"), .power(.add([.power(wave.a, .two), .power(wave.b, .two)]), .half), R)])) }
                steps.append(Step("Think what the square can be", "The wave goes from \(Format.text(TrigValues.tidy(-R))) to \(Format.text(R)). A square is never negative, so its square goes from 0 to \(Format.text(square)).", []).hinted(nil, "Find the most and the least the wave can be. Then square: a square is never negative."))
                steps.append(Step("Find the \(word) value", "Put each end of that in for the square, and see which makes the whole thing \(word).", [MathLine(.symbol(word), value)]))
                return steps
            }
        }
        let angle = TrigEquations.angle(at), sign = MathSettings.angles == .degrees ? "°" : nil
        // (Two parts of a wave over a whole turn: one wave first.)
        if isWhole, let wave = TrigForms.wave(of: expr), !wave.a.isZero, !wave.b.isZero, let a = wave.a.evaluate(), let b = wave.b.evaluate(), Simplify.expand(wave.angle) == .symbol(x) {
            let shift = TrigEquations.angle(atan2(b, a) / .pi * (MathSettings.angles == .degrees ? 180 : .pi)), α = x == "α" ? "β" : "α"
            return [Step("Write it as one wave, R sin(\(x) + \(α))", "That's R sin \(x) cos \(α) + R cos \(x) sin \(α). Match it with what you have to find \(α).", [MathLine(.symbol("R cos \(α)"), wave.a), MathLine(.symbol("R sin \(α)"), wave.b), MathLine(.symbol(α), shift, suffix: sign)]),
                    Step("Find where it's \(word)", "That's where sin(\(x) + \(α)) is \(isMost ? "1" : "−1"), so \(x) + \(α) is \(sign == nil ? (isMost ? "π/2" : "3π/2") : (isMost ? "90°" : "270°")) or a whole turn from it.", [MathLine(.symbol(x), angle, suffix: sign)]),
                    Step("Work out its value there", "Put that \(x) in.", [MathLine(expr.substituting(x, with: angle), value, relation: value.number?.isExact == false ? "≈" : "=")])]
        }
        return [Step("Find where it's \(word)", "Sketch the graph \(limits), or see where the sine or cosine is \(isMost ? "biggest" : "smallest"). It's \(isMost ? "highest" : "lowest") here.", [MathLine(.symbol(x), angle, suffix: sign)])
                    .hinted(nil, "Sketch the graph \(limits) and look for its \(isMost ? "highest" : "lowest") point. Sine and cosine are never more than 1 or less than −1."),
                Step("Work out its value there", "Put that \(x) in.", [MathLine(expr.substituting(x, with: angle), value, relation: value.number?.isExact == false ? "≈" : "=")])]
    }
}
