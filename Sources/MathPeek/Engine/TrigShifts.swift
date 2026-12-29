import Foundation

/// How one sine, cosine or tangent graph is turned into another: "Describe the transformation that maps the graph of y = sin x
/// onto the graph of y = sin(x + 40°)". Both are read as a T(bx + c) + d, and what has changed says what was done.
enum TrigShifts {
    /// a T(bx + c) + d.
    private struct Wave { var function: MathFunction, a: Expr, b: Expr, c: Expr, d: Expr }

    static func read(_ text: String) -> WordedTrig.Reading? { moved(text) ?? told(text) }

    /// "The graph of y = cos x is stretched parallel to the y-axis, scale factor 3. Write down the equation of the new graph."
    private static func moved(_ text: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\b(?:translat|stretch|reflect)\w*"#, text), WordedTrig.has(#"\bequation\b"#, text),
              let (range, parts) = WordedTrig.groups(#"\b(?-i:y|[fg]\s?\(\s?[a-zθ]\s?\))\s?=\s?((?:(?!\s(?:is|undergoes|has|after|by|under|when|and|then)\b)[^=.,;?]|\.(?=\d))+)"#, in: text),
              let expr = Parser.expression(parts[1].trimmingCharacters(in: .whitespaces)), expr.containsTrig, expr.symbols.count == 1, let x = expr.symbols.first else { return nil }
        let isRadians = text.contains("π") || WordedTrig.has(#"\bradians?\b"#, text), isDegrees = text.contains("°") || WordedTrig.has(#"\bdegrees?\b"#, text)
        guard !(isRadians && isDegrees), var wave = wave(expr, x) else { return .refused }
        // What was done, in the order it's told.
        var rest = String(text[text.startIndex..<range.lowerBound]) + " " + String(text[range.upperBound...]), steps: [Step] = []
        let number = #"([−-]?\s?[\dπ](?:[\dπ/]|\.(?=\d))*)°?"#, by = #"(?:\s?,)?\s?(?:by |of |with )?(?:a |an )?"#
        let kinds = [
            #"translat(?:ed|ion)\#(by)(?:the )?(?:vector |column vector )?\(\s?\#(number)\s?,?\s\#(number)\s?\)"#,
            #"translat(?:ed|ion)\#(by)(?:units? )?\#(number)(?: units?| degrees| radians)? (?:to the |in the )?(right|left|up|down|upwards|downwards|positive x[- ]direction|negative x[- ]direction|positive y[- ]direction|negative y[- ]direction)"#,
            #"stretch(?:ed)?\#(by)(?:scale )?factor (?:of )?\#(number)(?: and)?(?:,)? ?(?:parallel to|in|along) the ([xy])[- ](?:axis|direction)"#,
            #"stretch(?:ed)?(?:\s?,)? (?:parallel to|in|along) the ([xy])[- ](?:axis|direction)(?:\s?,)? ?(?:by |with |of )?(?:a )?(?:scale )?factor (?:of )?\#(number)"#,
            #"reflect(?:ed|ion) in the ([xy])[- ]axis"#,
        ]
        func value(_ text: String) -> Expr? { Parser.expression(text.replacingOccurrences(of: " ", with: "")).flatMap { $0.symbols.isEmpty ? Simplify.expand($0) : nil } }
        while true {
            let found = kinds.enumerated().compactMap { kind, pattern in WordedTrig.groups(pattern, in: rest).map { (kind, $0.range, $0.parts) } }
            guard let (kind, place, parts) = found.min(by: { $0.1.lowerBound < $1.1.lowerBound }) else { break }
            switch kind {
            case 0, 1:
                var right = Expr.zero, up = Expr.zero
                guard let first = value(parts[1]) else { return .refused }
                if kind == 0 { guard let second = value(parts[2]) else { return .refused }; (right, up) = (first, second) } else {
                    let way = parts[2].lowercased()
                    if way == "right" || way.hasPrefix("positive x") { right = first } else if way == "left" || way.hasPrefix("negative x") { right = Simplify.expand(-first) }
                    else if way.hasPrefix("up") || way.hasPrefix("positive y") { up = first } else { up = Simplify.expand(-first) }
                }
                if !right.isZero {
                    wave.c = Simplify.expand(wave.c - wave.b * right)
                    steps.append(Step("Move it sideways", "Put \(x) \((right.evaluate() ?? 0) < 0 ? "+" : "−") \(Format.text(Simplify.expand((right.evaluate() ?? 0) < 0 ? -right : right)))\(isDegrees ? "°" : "") in place of \(x).", [MathLine(.symbol("y"), .symbol(written(wave, x, isDegrees)))]))
                }
                if !up.isZero {
                    wave.d = Simplify.expand(wave.d + up)
                    steps.append(Step("Move it \((up.evaluate() ?? 0) < 0 ? "down" : "up")", "\((up.evaluate() ?? 0) < 0 ? "Take \(Format.text(Simplify.expand(-up))) from" : "Add \(Format.text(up)) to") the whole of it.", [MathLine(.symbol("y"), .symbol(written(wave, x, isDegrees)))]))
                }
            case 2, 3:
                guard let factor = value(parts[kind == 2 ? 1 : 2]), let size = factor.evaluate(), size > 0 else { return .refused }
                if parts[kind == 2 ? 2 : 1].lowercased() == "x" {
                    wave.b = Simplify.expand(wave.b / factor)
                    steps.append(Step("Stretch it sideways", "Divide \(x) by \(Format.text(factor)): inside the bracket things work the opposite way round.", [MathLine(.symbol("y"), .symbol(written(wave, x, isDegrees)))]))
                } else {
                    (wave.a, wave.d) = (Simplify.expand(wave.a * factor), Simplify.expand(wave.d * factor))
                    steps.append(Step("Stretch it upwards", "Multiply the whole of it by \(Format.text(factor)).", [MathLine(.symbol("y"), .symbol(written(wave, x, isDegrees)))]))
                }
            default:
                // (cos(−A) is cos A, so a cosine that's reflected sideways is written with x still in front.)
                let isEven = wave.function == .cos && parts[1].lowercased() == "y"
                if parts[1].lowercased() == "x" { (wave.a, wave.d) = (Simplify.expand(-wave.a), Simplify.expand(-wave.d)) } else if isEven { wave.c = Simplify.expand(-wave.c) } else { wave.b = Simplify.expand(-wave.b) }
                steps.append(Step("Reflect it", parts[1].lowercased() == "x" ? "Up and down swap over, so the whole of it changes sign." : "Left and right swap over, so \(x) changes sign." + (isEven ? " cos(−A) is the same as cos A." : ""), [MathLine(.symbol("y"), .symbol(written(wave, x, isDegrees)))]))
            }
            rest.replaceSubrange(place, with: " ")
        }
        let known: Set<String> = ["graph", "curve", "new", "resulting", "transformed", "image", "after", "followed", "translated", "translation", "transformation", "transformations", "be", "first", "undergoes", "under", "result", "curve's", "will"]
        let left = WordedTrig.split(rest)
        guard !steps.isEmpty, left.words.allSatisfy({ WordedTrig.plain.contains($0) || known.contains($0) }), left.maths.allSatisfy({ $0 == "," || $0 == "y" || $0 == x }) else { return .refused }
        return WordedTrig.told([MathLine(.symbol("y"), .symbol(written(wave, x, isDegrees)))], steps)
    }

    /// The wave as it's written: 3 cos(2x − 30°) + 1.
    private static func written(_ wave: Wave, _ x: String, _ isDegrees: Bool) -> String {
        let plain = Expr.function(wave.function, .symbol("x")), name = Format.text(plain)
        let slope = Format.text(Simplify.expand(wave.b * .symbol(x))), shift = wave.c.evaluate() ?? 0
        let inside = abs(shift) < 1e-9 ? slope : "\(slope) \(shift < 0 ? "−" : "+") \(Format.text(Simplify.expand(shift < 0 ? -wave.c : wave.c)))\(isDegrees ? "°" : "")"
        let short = name.replacingOccurrences(of: "x", with: "") + slope
        return Format.text(wave.d.isZero ? wave.a * plain : wave.a * plain + wave.d).replacingOccurrences(of: name, with: inside == slope && !slope.contains("/") && !slope.contains("−") ? short : name.trimmingCharacters(in: ["x", " "]) + "(\(inside))")
    }

    private static func told(_ text: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\btransformations?\b"#, text), WordedTrig.has(#"\b(?:describe|state|name|what|which|identify)\b"#, text) else { return nil }
        // The two graphs, and which of them comes first.
        let graph = #"\b(?-i:y|[fg]\s?\(\s?[a-zθ]\s?\))\s?=\s?((?:(?!\s(?:is|onto|into|to|from|by|can|describe|state|with|and|has|for|where)\b)[^=.,;?]|\.(?=\d))+)"#
        guard let regex = Patterns.expression(pattern: graph, options: [.caseInsensitive]) else { return nil }
        let found = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match -> (range: Range<String.Index>, expr: Expr)? in
            guard let range = Range(match.range, in: text), let inside = Range(match.range(at: 1), in: text), let expr = Parser.expression(String(text[inside]).trimmingCharacters(in: .whitespaces)) else { return nil }
            return (range, expr)
        }
        guard found.count == 2, found.contains(where: { $0.expr.containsTrig }) else { return nil }
        let before = String(text[..<found[0].range.lowerBound]), between = String(text[found[0].range.upperBound..<found[1].range.lowerBound]), after = String(text[found[1].range.upperBound...])
        let isForward = WordedTrig.has(#"\b(?:onto|into|to|becomes)\b"#, between), isBackward = WordedTrig.has(#"\bfrom\b"#, between)
        guard isForward != isBackward else { return .refused }
        // (Every other word is one of these, or something's been asked that isn't answered here.)
        let known: Set<String> = [
            "describe", "transformation", "transformations", "geometrical", "geometric", "single", "sequence", "series", "two", "pair", "maps", "map", "mapped", "mapping", "transforms", "transform", "transformed", "takes", "turns",
            "changes", "becomes", "onto", "into", "graph", "graphs", "curve", "curves", "name", "identify", "can", "be", "will", "would", "detail", "full", "radians", "degrees", "measured", "gives", "produces", "order", "applied",
        ]
        let rest = WordedTrig.split(before + " " + between + " " + after)
        let letters = found[0].expr.symbols.union(found[1].expr.symbols)
        guard letters.count == 1, let x = letters.first, rest.words.allSatisfy({ WordedTrig.plain.contains($0) || known.contains($0) }), rest.maths.allSatisfy({ $0 == x || $0 == "," }) else { return .refused }
        let isRadians = text.contains("π") || WordedTrig.has(#"\bradians?\b"#, text), isDegrees = text.contains("°") || WordedTrig.has(#"\bdegrees?\b"#, text)
        guard !(isRadians && isDegrees) else { return .refused }
        return MathSettings.$angles.withValue(isRadians ? .radians : .degrees) {
            guard let start = wave(found[isForward ? 0 : 1].expr, x), var end = wave(found[isForward ? 1 : 0].expr, x) else { return .refused }
            return described(start, &end, x, mark: isDegrees ? "°" : "", quarter: isRadians ? .pi / .integer(2) : .integer(90), isSingle: WordedTrig.has(#"\bsingle\b|\btransformation\b"#, text), count: WordedTrig.has(#"\b(?:two|pair of) (?:geometric(?:al)? )?transformations\b"#, text) ? 2 : nil, isKnownUnit: isRadians || isDegrees)
        }
    }

    private static func wave(_ expr: Expr, _ x: String) -> Wave? {
        var a = Expr.one, d = Expr.zero, core = Simplify.expand(expr)
        if case .add(let parts) = core {
            let waves = parts.filter(\.containsTrig)
            guard waves.count == 1 else { return nil }
            d = Simplify.expand(.add(parts.filter { !$0.containsTrig }))
            core = waves[0]
        }
        if case .multiply(let parts) = core {
            let waves = parts.filter(\.containsTrig)
            guard waves.count == 1 else { return nil }
            a = Simplify.expand(.multiply(parts.filter { !$0.containsTrig }))
            core = waves[0]
        }
        guard case .function(let function, let inside) = core, [.sin, .cos, .tan].contains(function), a.symbols.isEmpty, d.symbols.isEmpty else { return nil }
        let c = Simplify.expand(inside.substituting(x, with: .zero)), b = Simplify.expand(inside.substituting(x, with: .one) - c)
        // (Only a straight line inside: sin x² isn't sin x moved or stretched.)
        guard b.symbols.isEmpty, c.symbols.isEmpty, let slope = b.evaluate(), abs(slope) > 1e-9, let far = inside.substituting(x, with: .integer(7)).evaluate(), let near = c.evaluate(), abs(far - near - 7 * slope) < 1e-9 else { return nil }
        return Wave(function: function, a: a, b: b, c: c, d: d)
    }

    private static func described(_ start: Wave, _ end: inout Wave, _ x: String, mark: String, quarter: Expr, isSingle: Bool, count: Int?, isKnownUnit: Bool) -> WordedTrig.Reading {
        func differs(_ one: Expr, _ other: Expr) -> Bool { abs((one.evaluate() ?? .nan) - (other.evaluate() ?? .nan)) > 1e-9 }
        func text(_ value: Expr) -> String { Format.text(value) }
        var steps: [Step] = [], mark = mark
        // cos x is sin(x + 90°), and sin x is cos(x − 90°).
        if start.function != end.function {
            guard start.function != .tan, end.function != .tan else { return .refused }
            end.c = Simplify.expand(start.function == .sin ? end.c + quarter : end.c - quarter)
            if !isKnownUnit { mark = "°" }
            let shift = quarter.evaluate() == 90 ? "90°" : "π/2"
            steps.append(Step("Write them both as \(start.function == .sin ? "sines" : "cosines")", start.function == .sin ? "The cosine graph is the sine graph \(shift) further left: cos A = sin(A + \(shift))." : "The sine graph is the cosine graph \(shift) further right: sin A = cos(A − \(shift))."))
        }
        let slides = differs(start.c, end.c), squeezes = differs(start.b, end.b), stretches = differs(start.a, end.a), lifts = differs(start.d, end.d)
        guard slides || squeezes || stretches || lifts else { return .refused }
        // A stretch moves what has already been slid or lifted, so those start from a graph that hasn't been.
        if squeezes, differs(start.c, .zero) { return .refused }
        if stretches, differs(start.d, .zero) { return .refused }
        let across = slides ? Simplify.expand((start.c - end.c) / start.b) : .zero, up = lifts ? Simplify.expand(end.d - start.d) : .zero
        var answers: [String] = []
        func vector(_ right: Expr, _ top: Expr) -> String { "Translation by the vector (\(text(right))\(right.isZero ? "" : mark), \(text(top)))" }
        if slides {
            let isPlus = (across.evaluate() ?? 0) < 0
            let isInside = differs(start.b, .one) && !squeezes
            steps.append(Step("Look inside the bracket", (isInside ? "Take out the \(text(start.b)) first: \(text(Simplify.expand(start.b * .symbol(x)))) + \(text(end.c))\(mark) is \(text(start.b))(\(x) + \(text(Simplify.expand(end.c / start.b)))\(mark)). ".replacingOccurrences(of: "+ −", with: "− ") : "") + "Adding to \(x) moves the graph left and taking away moves it right, so this goes \(text(Simplify.expand(isPlus ? -across : across)))\(mark) to the \(isPlus ? "left" : "right").")
                .hinted(nil, (isInside ? "Take out the number in front of \(x) first. " : "") + "Adding to \(x) moves the graph left and taking away moves it right."))
        }
        // Moved both ways and not stretched: that's one translation.
        if slides { answers.append(vector(across, squeezes || stretches ? .zero : up)) }
        if squeezes {
            let factor = Simplify.expand(start.b / end.b)
            guard let size = factor.evaluate() else { return .refused }
            if abs(size + 1) < 1e-9 {
                answers.append("Reflection in the y-axis")
                steps.append(Step("Look at the number in front of \(x)", "\(x) has changed sign, so left and right swap over.")
                    .hinted(nil, "\(x) has changed sign. Think what that does to the left and right of the graph."))
            } else {
                guard size > 0 else { return .refused }
                answers.append("Stretch parallel to the x-axis, scale factor \(text(factor))")
                steps.append(Step("Look at the number in front of \(x)", "\(x) is multiplied by \(text(Simplify.expand(end.b / start.b))). Inside the bracket things work the opposite way round, so every x-coordinate is multiplied by \(text(factor)).")
                    .hinted(nil, "It changes every x-coordinate. Inside the bracket things work the opposite way round: a bigger number squashes the graph in."))
            }
        }
        if stretches {
            let factor = Simplify.expand(end.a / start.a)
            guard let size = factor.evaluate() else { return .refused }
            if abs(size + 1) < 1e-9 {
                answers.append("Reflection in the x-axis")
                steps.append(Step("Look at the number in front", "Every y-coordinate changes sign, so the graph turns upside down.")
                    .hinted(nil, "Every y-coordinate changes sign. Think which line the graph flips over in."))
            } else {
                guard size > 0 else { return .refused }
                answers.append("Stretch parallel to the y-axis, scale factor \(text(factor))")
                steps.append(Step("Look at the number in front", "Every y-coordinate is multiplied by \(text(factor)).")
                    .hinted(nil, "It multiplies every y-coordinate. Say which way that stretches the graph, and by how much."))
            }
        }
        if lifts {
            if !slides || squeezes || stretches { answers.append(vector(.zero, up)) }
            steps.append(Step("Look at what's added on", "Every y-coordinate goes \((up.evaluate() ?? 0) < 0 ? "down" : "up") by \(text(Simplify.expand((up.evaluate() ?? 0) < 0 ? -up : up))).")
                .hinted(nil, "It changes every y-coordinate by the same amount. Say which way that moves the graph, and by how much."))
        }
        guard answers.count == 1 || !isSingle, count == nil || count == answers.count else { return .refused }
        if answers.count > 1, slides || lifts { steps.append(Step("Put them in order", "Go sideways first, then stretch, then go up or down. In another order the numbers would be different.")) }
        return WordedTrig.told([MathLine(.symbol(answers.enumerated().map { $0.offset == 0 ? $0.element : "then " + $0.element.prefix(1).lowercased() + $0.element.dropFirst() }.joined(separator: ", ")))], steps)
    }
}
