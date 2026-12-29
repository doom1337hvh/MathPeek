import Foundation

/// The numerical methods of A level: the trapezium rule (and Simpson's and the mid-ordinate rule), Newton–Raphson,
/// iteration, a change of sign, and a root in an interval. Angles are in radians throughout.
enum NumericalMethods {
    typealias Outcome = CalculusQuestions.Outcome

    private static let words = CalculusQuestions.common.union([
        "estimate", "estimates", "estimation", "approximate", "approximation", "approximations", "approx", "numerical", "numerically", "apply", "applying", "applied", "process", "procedure", "radians", "x", "radian", "measured", "decimal", "places",
        "starting", "start", "begin", "beginning", "taking", "first", "second", "third", "better", "further", "near", "close", "closer", "next", "formula", "iteration", "iterations", "iterative", "root", "solution", "solve", "solving", "α", "β", "real", "only", "has", "have", "exactly", "one",
        "solved", "estimated", "initial", "once", "between", "interval", "lies", "used", "i",
    ])

    /// A value as it's written in working: short ones in full, the rest to so many places.
    static func shown(_ value: Double, places: Int = 5) -> (text: String, isExact: Bool) {
        let rounded = (value * pow(10, Double(places))).rounded() / pow(10, Double(places))
        return (Format.decimal(rounded), abs(rounded - value) < 1e-11 * max(1, abs(value)))
    }

    private static func line(_ name: String, _ value: Double, places: Int = 5) -> MathLine {
        let (text, isExact) = shown(value, places: places)
        return MathLine(.symbol(name), .symbol(text), relation: isExact ? "=" : "≈")
    }

    private static func small(_ n: Int) -> String { String(String(n).map { Array("₀₁₂₃₄₅₆₇₈₉")[Int(String($0)) ?? 0] }) }

    // MARK: Slices

    static func slices(_ text: String) -> Outcome? {
        var q = Accounted(text)
        let isSimpson = q.take(#"\bsimpson'?s(?: \d/\d)? rule\b"#) != nil, isMiddle = q.take(#"\bmid-? ?ordinate rule\b"#) != nil
        let isTrapezium = q.take(#"\btrapezi(?:um|al) rule\b|\btrapezoid(?:al)? rule\b"#) != nil
        guard [isSimpson, isMiddle, isTrapezium].filter({ $0 }).count < 2 else { return .nothing }
        // "3 trapeziums of equal width" says the rule without naming it, but not in a question about shapes.
        guard isSimpson || isMiddle || isTrapezium || (q.has(#"\bcurve\b|∫"#) && q.has(#"y ?= ?|∫"#)) else { return nil }
        let form = CalculusQuestions.form(&q)
        // How many.
        var strips: Int?
        let number = #"(\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|twelve)"#
        if let found = q.take(number + #" (?:equal(?:ly)?(?:[- ](?:spaced|sized|width))? |evenly spaced )?(?:strips?|(?:sub-? ?)?intervals?|trapezi(?:a|ums?)|sections?|steps|slices)(?: of (?:equal|the same) (?:width|size|length)s?)?\b"#), let n = CalculusQuestions.count(found[1]) {
            strips = n
        } else if let found = q.take(number + #" (?:equally[- ]spaced |equal |evenly spaced )?ordinates\b"#), let n = CalculusQuestions.count(found[1]) {
            strips = isMiddle ? n : n - 1
        } else if let found = q.take(#"(?<![\w])n ?= ?(\d{1,2})(?!\.?\d)"#), let n = Int(found[1]) { strips = n }
        // "ordinates at x = 0, 1, 2, 3 and 4": the places themselves.
        var places: [Double]?
        if strips == nil, let found = q.take(#"\bordinates (?:at|where|when|with) x ?= ?(-?\d+(?:\.\d+)?(?:(?:,| and|, and) ?-?\d+(?:\.\d+)?){2,})(?!\.?\d)"#) {
            let all = found[1].replacingOccurrences(of: "and", with: ",").split { " ,".contains($0) }.compactMap { Double($0) }
            let gaps = zip(all.dropFirst(), all).map { $0 - $1 }
            guard !isMiddle, let first = gaps.first, first > 0, gaps.allSatisfy({ abs($0 - first) < 1e-9 }) else { return .nothing }
            (strips, places) = (all.count - 1, all)
        }
        var width: Double?
        if let found = q.takeMaths(after: #"\b(?:(?:a )?(?:strip|step|interval) (?:width|length|size)s?(?:,? h)?(?: of| ?=)?|h ?=|(?:each )?(?:of )?width(?: h)?(?: of| ?=)?|§ of width) ?(?=[\dπ.(])"#) {
            guard let h = IntegralReading.expression(found.written)?.evaluate(), h > 0 else { return .nothing }
            width = h
        }
        q.take(#"\bwith all (?:of )?the values(?: of y)? (?:in|from|given in|shown in) (?:the|your) (?:completed )?table\b"#)
        // The table, where there is one.
        let list = #"(-?\d+(?:\.\d+)?(?:(?:,? and |[ |,]+)-?\d+(?:\.\d+)?){2,})"#
        var table: (x: [Double], y: [Double])?
        if let found = q.take(#"(?<![\w])(?:x|t)(?: ?\([^()\d]{1,8}\))? ?[:=|]* ?"# + list + #"[ ;:,.|§]*(?:and )?(?:(?:the )?(?:corresponding )?values? of )?(?:y|v|f ?\( ?x ?\))(?: ?\([^()\d]{1,8}\))? ?(?:are )?[:=|]* ?"# + list) {
            let parts = [found[1], found[2]].map { $0.replacingOccurrences(of: "and", with: " ").split { " |,".contains($0) }.compactMap { Double($0) } }
            guard parts[0].count == parts[1].count, parts[0].count > 2 else { return .nothing }
            table = (parts[0], parts[1])
        }
        q.take(#"\bvalues? (?:of|for) (?:x and )?(?:y|v|f ?\( ?x ?\))(?![\w(])(?! ?=)(?: (?:at|for|when|corresponding to))?(?!\w)"#)
        // What's integrated, and from where to where.
        var f: Expr?, x = "x", name = "", limits: (Expr, Expr)?
        if q.contains("∫") {
            guard let sum = IntegralReading.sum(in: q.c), sum.terms.count == 1, sum.terms[0].times.isOne else { return .nothing }
            let integral = sum.terms[0].integral
            guard let from = integral.from, let to = integral.to else { return .nothing }
            limits = (from, to)
            x = integral.variable
            f = integral.integrand
            if f == nil {
                guard integral.written == "y" || integral.written.range(of: #"^f ?\( ?x ?\)$"#, options: .regularExpression) != nil else { return .nothing }
            }
            q.c = Array(q.c[..<sum.range.lowerBound]) + Array(" § ") + Array(q.c[sum.range.upperBound...])
        }
        while let found = q.takeMaths(after: #"(?<![\w/'])(?:y|f ?\( ?x ?\)) ?= ?"#) {
            guard let one = IntegralReading.expression(found.written) else { return .nothing }
            if let f, !Integration.isSame(f, one, x) { return .nothing }
            f = one
        }
        if limits == nil, let (from, to) = q.takeRange() {
            guard let a = IntegralReading.limit(from), let b = IntegralReading.limit(to) else { return .nothing }
            limits = (a, b)
        } else if limits != nil, let (from, to) = q.takeRange() {
            guard let a = IntegralReading.limit(from)?.evaluate(), let b = IntegralReading.limit(to)?.evaluate(), a == limits?.0.evaluate(), b == limits?.1.evaluate() else { return .nothing }
        }
        if let places, let limits { guard let a = limits.0.evaluate(), let b = limits.1.evaluate(), abs(a - places[0]) < 1e-9, abs(b - places[places.count - 1]) < 1e-9 else { return .nothing } }
        // "State whether it's an overestimate": which way the curve bends says.
        // "Explain how you could make it more accurate": with more strips, whatever the curve.
        let better = q.take(#",? ?\b(?:and )?(?:hence )?(?:state|explain|describe|suggest|say|write down|give)\b[^.;?\d]*\b(?:improved?|better|more accurate|accuracy)\b[^.;?\d]*"#)?[0]
        // (Both can be asked at once: "State whether it's an overestimate and how it could be improved.")
        let wantsSide = better?.range(of: #"\b(?:over|under)-? ?estimat"#, options: .regularExpression) != nil || q.take(#"\bis (?:it|this|your (?:answer|estimate|approximation)) an? (?:over|under)-? ?estimate(?: or an? (?:over|under)-? ?estimate)?\b"#) != nil || q.take(#"(?:,? ?(?:and )?(?:hence )?(?:state|explain|determine|say|deduce|comment)\b[^.;?§]*)\b(?:over|under)-? ?estimat[^.;?§]*"#) != nil
        // (How far something goes is the area under its speed: only in seconds and metres per second, which need no changing.)
        let isDistance = table != nil && q.take(#"\bdistance(?: (?:travelled|covered|moved|run))?\b"#) != nil
        if isDistance {
            // (Named in the table: "v (m/s)".)
            let isLabelled = text.range(of: #"\bv ?\( ?(?:m ?/ ?s|m ?s ?\^?\(?-1\)?|ms⁻¹) ?\)"#, options: .regularExpression) != nil && text.range(of: #"\bt ?\( ?s(?:econds)? ?\)"#, options: .regularExpression) != nil
            if let end = q.take(#"\b(?:in|during|over|for) (?:the |these )?(?:first )?(\d+(?:\.\d+)?) ?(?:seconds|s)\b"#) { guard let table, Double(end[1]) == table.x[table.x.count - 1] - table.x[0] else { return .nothing } }
            guard q.take(#"\bm ?/ ?s\b|\bm ?s ?\^?\(?-1\)?|\bms⁻¹|\bmetres per second\b"#) != nil || isLabelled, !q.has(#"\b(?:minutes?|hours?|km|kilometres?|mph)\b"#) else { return .nothing }
        }
        guard q.isDone(words.union(isDistance ? ["speed", "velocity", "car", "train", "runner", "cyclist", "athlete", "particle", "seconds", "second", "time", "s", "t", "v", "metres", "m", "travels", "during", "first", "object", "its", "taken", "various", "times", "different", "recorded", "intervals", "every"] : []).union(["strips", "equal", "width", "area", "under", "curve", "table", "corresponding", "shows", "shown", "below", "above", "graph", "bounded", "region", "x-axis", "lines", "enclosed", "definite", "integral", "ordinates", "r", "c", "finite", "completed", "complete", "diagram", "sketch", "figure", "part", "trapezium", "trapeziums", "integrals", "data", "gives", "function", "some", "≤", "beneath"])) else { return .nothing }
        var a = 0.0, h = 0.0, ys: [Double] = [], exact: [Expr]?
        var xs: [Double] = []
        if let table {
            (xs, ys) = (table.x, table.y)
            let gaps = zip(xs.dropFirst(), xs).map { $0 - $1 }
            guard let first = gaps.first, first > 0, gaps.allSatisfy({ abs($0 - first) < 1e-3 * first }) else { return .nothing }
            (a, h) = (xs[0], (xs[xs.count - 1] - xs[0]) / Double(xs.count - 1))
            if let limits { guard let low = limits.0.evaluate(), let high = limits.1.evaluate(), abs(low - a) < 2e-3, abs(high - xs[xs.count - 1]) < 2e-3 else { return .nothing } }
            guard !isMiddle, strips == nil || strips == xs.count - 1, width.map({ abs($0 - h) < 2e-3 }) ?? true else { return .nothing }
            // (The table is of the function, to however many places.)
            if let f { guard zip(xs, ys).allSatisfy({ point in f.evaluate([x: point.0]).map { abs($0 - point.1) < 0.06 * max(1, abs($0)) } ?? false }) else { return .nothing } }
        } else {
            guard let f, f.symbols == [x], let limits, let low = limits.0.evaluate(), let high = limits.1.evaluate(), low < high else { return .nothing }
            var n = strips
            if let width {
                let count = ((high - low) / width).rounded()
                guard abs(count * width - (high - low)) < 1e-6, count >= 1, n == nil || n == Int(count) else { return .nothing }
                n = Int(count)
            }
            guard let n, (1...50).contains(n) else { return .nothing }
            (a, h) = (low, (high - low) / Double(n))
            let step = Simplify.run((limits.1 - limits.0) / .integer(n))
            let places: [Expr] = isMiddle ? (0..<n).map { Simplify.run(limits.0 + step * .fraction(2 * $0 + 1, 2)) } : (0...n).map { Simplify.run(limits.0 + step * .integer($0)) }
            xs = places.compactMap { $0.evaluate() }
            let values = places.map { Simplify.run(f.substituting(x, with: $0)) }
            ys = values.compactMap { $0.evaluate() }
            guard xs.count == places.count, ys.count == places.count, ys.allSatisfy(\.isFinite) else { return .nothing }
            if values.allSatisfy({ $0.number?.rational != nil }), step.number?.rational != nil { exact = values + [step] }
        }
        let n = isMiddle ? ys.count : ys.count - 1
        guard !isSimpson || n % 2 == 0 else { return .nothing }
        func total(_ values: [Expr], _ h: Expr) -> Expr {
            if isMiddle { return h * .add(values) }
            let inner = Array(values.dropFirst().dropLast())
            if isSimpson {
                let odd = inner.enumerated().filter { $0.offset % 2 == 0 }.map(\.element), even = inner.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
                return .fraction(1, 3) * h * .add([values[0], values[n], .integer(4) * .add(odd + [.zero]), .two * .add(even + [.zero])])
            }
            return .half * h * .add([values[0], values[n], .two * .add(inner + [.zero])])
        }
        let value: Double
        var whole: Expr?
        if let exact { whole = Simplify.run(total(Array(exact.dropLast()), exact[exact.count - 1])) }
        guard let sum = whole?.evaluate() ?? total(ys.map { .number(.real($0)) }, .number(.real(h))).evaluate() else { return .nothing }
        value = sum
        if whole?.number?.rational == nil { whole = nil }
        // The working.
        name = f.map { Format.text(Simplify.run($0)) } ?? "y"
        let ends = "(\(shown(xs[isMiddle ? 0 : n] + (isMiddle ? Double(n) * h - h / 2 : 0)).text) − \(shown(a).text)) ÷ \(n)"
        var steps = [Step("Find the width of each strip", isMiddle || table != nil ? "" : "\(n) strip\(n == 1 ? "" : "s") need \(n + 1) ordinates.", [MathLine(.symbol("h"), .symbol(ends), .symbol(shown(h).text))])]
        steps.append(Step(table != nil ? "Read the heights from the table" : "Work out the height at each one", f != nil && table == nil ? "Put each value of \(x) into \(name)." : "",
                          zip(xs, ys).map { MathLine(.symbol("\(x) = \(shown($0).text)"), .symbol("y"), .symbol(shown($1).text), relation: shown($1).isExact ? "=" : "≈") }))
        let texts = ys.map { shown($0, places: 4).text }
        func plus(_ list: [String]) -> String { list.joined(separator: " + ") }
        let written: String, rule: String
        if isMiddle {
            (rule, written) = ("Area ≈ h(y₁ + y₂ + …), with the heights at the middles of the strips.", "\(shown(h).text) × (\(plus(texts)))")
        } else if isSimpson {
            let inner = Array(texts.dropFirst().dropLast())
            let odd = inner.enumerated().filter { $0.offset % 2 == 0 }.map(\.element), even = inner.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
            (rule, written) = ("Area ≈ ⅓h{(first + last) + 4(odd ones) + 2(even ones)}.", "⅓ × \(shown(h).text) × {(\(texts[0]) + \(texts[n])) + 4(\(plus(odd)))" + (even.isEmpty ? "}" : " + 2(\(plus(even)))}"))
        } else {
            let inner = Array(texts.dropFirst().dropLast())
            (rule, written) = ("Area ≈ ½h{(first + last) + 2(all the ones between)}.", "½ × \(shown(h).text) × {(\(texts[0]) + \(texts[n]))" + (inner.isEmpty ? "}" : " + 2(\(plus(inner)))}"))
        }
        steps.append(Step("Put them in the rule", rule, [MathLine(.symbol(written), .symbol(shown(value, places: 6).text), relation: "≈")]))
        var note: String?
        if wantsSide {
            guard let f, let side = bend(f, x, xs[0] - (isMiddle ? h / 2 : 0), xs[xs.count - 1] + (isMiddle ? h / 2 : 0)), !isSimpson else { return .nothing }
            note = (side > 0) != isMiddle ? "It's an overestimate: the curve bends upwards (it's convex), so the \(isMiddle ? "rectangles" : "tops of the trapeziums") lie above it." : "It's an underestimate: the curve bends \(isMiddle ? "upwards (it's convex)" : "downwards (it's concave)"), so the \(isMiddle ? "rectangles leave some of it out" : "tops of the trapeziums lie below it")."
            if isMiddle { note = side > 0 ? "It's an underestimate: the curve is convex." : "It's an overestimate: the curve is concave." }
        }
        if better != nil { note = (note.map { $0 + " " } ?? "") + "More strips, each one narrower, would make it more accurate." }
        let question = "the \(isSimpson ? "Simpson's" : (isMiddle ? "mid-ordinate" : "trapezium")) rule with \(n) strip\(n == 1 ? "" : "s")"
        var how = form
        if form.isFraction { guard let whole else { return .nothing }; return CalculusQuestions.told(question, whole, form, steps, note: note) ?? .nothing }
        guard !form.isExact, form.shape == nil else { return .nothing }
        if !how.isRounded {
            // Nothing said about rounding: in full where that's short, else to 4 places.
            if shown(value, places: 4).isExact { return CalculusQuestions.made(question, [MathLine(.symbol(shown(value, places: 4).text), suffix: isDistance ? "m" : nil)], steps, note: note) }
            (how.places, how.said) = (4, "4 decimal places")
        }
        return CalculusQuestions.told(question, .number(.real(value)), how, steps, note: note, suffix: isDistance ? "m" : nil) ?? .nothing
    }

    /// 1 where the curve is convex all the way between two places, −1 where it's concave, nil where it's neither.
    private static func bend(_ f: Expr, _ x: String, _ a: Double, _ b: Double) -> Int? {
        let n = 200, h = (b - a) / Double(n)
        let values = (0...n).map { f.evaluate([x: a + Double($0) * h]) }
        guard values.allSatisfy({ $0 != nil }) else { return nil }
        let bends = (1..<n).map { values[$0 + 1]! - 2 * values[$0]! + values[$0 - 1]! }
        let size = (bends.map(abs).max() ?? 0) * 1e-6
        if bends.allSatisfy({ $0 > -size }), size > 0 { return 1 }
        if bends.allSatisfy({ $0 < size }), size > 0 { return -1 }
        return nil
    }

    // MARK: Newton–Raphson

    /// x_1, x_{1}, x₁ and x1 all as x_1.
    private static func indexed(_ text: String, _ name: String) -> String {
        var text = text
        for (index, digit) in Array("₀₁₂₃₄₅₆₇₈₉").enumerated() { text = text.replacingOccurrences(of: "\(name)\(digit)", with: "\(name)_\(index)") }
        return text.replacingOccurrences(of: "(?<![A-Za-z])\(name)_? ?[{(](\\d)[)}]", with: "\(name)_$1", options: .regularExpression)
            .replacingOccurrences(of: "(?<![A-Za-z\\d])\(name)(\\d)(?![\\w^²³(.])", with: "\(name)_$1", options: .regularExpression)
    }

    static func newton(_ input: String) -> Outcome {
        var text = indexed(input, "x")
        for name in ["α", "a", "r"] where text.contains("\(name)₀") || text.contains("\(name)₁") { text = indexed(text, name).replacingOccurrences(of: "\(name)_", with: "x_") }
        var q = Accounted(text)
        q.take(#"\bnewton'?s?(?:[- ]| and )?raphson(?:'s)?\b"#)
        let form = CalculusQuestions.form(&q)
        guard form.shape == nil, !form.isExact, !form.isFraction, !q.contains("∫") else { return .nothing }
        if asksMore(text.replacingOccurrences(of: "_", with: ""), "x") || asksMore(text, "x") { return .nothing }
        // Where it starts.
        var first: (index: Int, value: Expr)?
        if let found = q.takeMaths(after: #"(?<![\w])x_([01]) ?= ?"#) {
            guard let value = IntegralReading.expression(found.written), value.symbols.isEmpty, let index = Int(found.groups[1]) else { return .nothing }
            first = (index, value)
        } else {
            for pattern in [#"\b(?:first|initial|starting) (?:approximation|estimate|value|guess|point)s?(?: (?:to|for|of) (?:the root|α|a root|this root|x|β|the solution))?(?: ?(?:is|of|as|=|,|to be))* ?(?:x ?= ?)?(?=[-\d.π])"#,
                            #"\b(?:start(?:ing)?|begin(?:ning)?)(?: with| from| at)(?: x)?(?: ?=)? ?(?=[-\d.π])"#, #"\btaking (?=[-\d.π])"#, #"\bnear(?: to)?(?: x ?=)? ?(?=[-\d.π])"#, #"\bclose to(?: x ?=)? ?(?=[-\d.π])"#] {
                guard let found = q.takeMaths(after: pattern) else { continue }
                guard let value = IntegralReading.expression(found.written), value.symbols.isEmpty else { return .nothing }
                first = (0, value)
                q.take(#"\bas (?:a|the|your|an) (?:first|initial) (?:approximation|estimate|value)(?: (?:to|for|of) (?:the root|α|a root|x|β))?"#)
                break
            }
        }
        guard let first, let start = first.value.evaluate() else { return .nothing }
        // (The same start said twice: "a root near 1.7 … first approximation 1.7".)
        while let again = q.takeMaths(after: #"\b(?:near(?: to)?|close to|(?:first|initial) (?:approximation|estimate)(?: of| is| as| ?=)?|starting (?:with|value|at)(?: of)?)(?: x ?=)? ?(?=[-\d.])"#) {
            guard let value = IntegralReading.expression(again.written)?.evaluate(), abs(value - start) < 1e-9 else { return .nothing }
        }
        // What for.
        var function: Expr?
        while let found = q.takeMaths(after: #"(?<![\w/'])(?:f ?\( ?x ?\)|y) ?= ?(?! ?0(?!\.?\d))"#) {
            guard let f = IntegralReading.expression(found.written) else { return .nothing }
            if let function, !Integration.isSame(function, f, "x") { return .nothing }
            function = f
        }
        q.take(#"\bf ?\( ?x ?\) ?= ?0(?!\.?\d)"#)
        while let (left, right) = q.takeEquation(variable: "x") {
            let f = Simplify.run(left - right)
            if let function, !Integration.isSame(function, f, "x"), !Integration.isSame(function, Simplify.run(-f), "x") { return .nothing }
            function = function ?? f
        }
        guard let f = function.map(Simplify.run), f.symbols == ["x"] else { return .nothing }
        if q.has(#"\bbetween\b|\binterval\b|≤"#) { guard let (from, to) = q.takeRange(), let a = IntegralReading.limit(from)?.evaluate(), let b = IntegralReading.limit(to)?.evaluate(), a <= start, start <= b else { return .nothing } }
        // How far.
        var times: Int?, wanted: [Int] = []
        while let found = q.take(#"(?<![\w])x_(\d)(?![\d=])"#) { if let n = Int(found[1]), !wanted.contains(n) { wanted.append(n) } }
        wanted.removeAll { $0 == first.index }
        if q.take(#"\bonce\b|\b(?:a single|one|1) (?:iteration|application|step)s?(?: of)?\b|\ba single time\b|\bone time\b"#) != nil { times = 1 }
        else if q.take(#"\btwice\b|\b(?:two|2) (?:iterations|applications|times|steps)(?: of)?\b"#) != nil { times = 2 }
        else if let found = q.take(#"\b(\d|three|four|five|six) (?:iterations|applications|times|steps)(?: of)?\b"#) { times = CalculusQuestions.count(found[1]) }
        if let found = q.take(#"\b(second|third|fourth) (?:approximation|estimate)"#) {
            let n = ["second": 1, "third": 2, "fourth": 3][found[1].lowercased()] ?? 1
            guard times == nil || times == n else { return .nothing }
            times = n
        }
        let isRoot = q.has(#"\broots?\b|\bsolution\b|\bsolve\b"#)
        if times == nil, wanted.isEmpty, q.has(#"\b(?:better|further|closer|next|improved) (?:approximation|estimate)"#) { times = 1 }
        guard q.isDone(words.union(["improved", "f(x)", "f", "to", "point", "do", "carry", "perform", "obtaining", "again"])) else { return .nothing }
        if let last = wanted.max(), last > first.index { guard times == nil || times == last - first.index else { return .nothing }; times = last - first.index }
        // "to 3 decimal places" with no number of goes: on until it settles.
        let settles = times == nil
        guard !settles || (form.isRounded && isRoot) else { return .nothing }
        let slope = Calculus.tidy(Calculus.derivative(f, "x"))
        var value = start, exact: Expr? = first.value.number?.rational != nil ? first.value : nil
        var lines: [MathLine] = [], values = [first.index: start]
        for go in 1...(times ?? 60) {
            guard let top = f.evaluate(["x": value]), let bottom = slope.evaluate(["x": value]), abs(bottom) > 1e-9 else { return .nothing }
            let next = value - top / bottom
            guard next.isFinite else { return .nothing }
            if let known = exact {
                let step = Simplify.run(known - f.substituting("x", with: known) / slope.substituting("x", with: known))
                exact = step.number?.rational.map { $0.denominator < 100_000 ? step : nil } ?? nil
            }
            let (from, to) = ("x\(small(first.index + go - 1))", "x\(small(first.index + go))")
            func figure(_ v: Double) -> String { let s = shown(v).text; return s.hasPrefix("−") ? "(\(s))" : s }
            lines.append(MathLine(.symbol(to), .symbol("\(shown(value).text) − \(figure(top)) ÷ \(figure(bottom))"), .symbol(shown(next, places: 6).text), relation: shown(next, places: 6).isExact ? "=" : "≈"))
            _ = from
            values[first.index + go] = next
            if settles, let a = form.rounded(value), let b = form.rounded(next), a == b, abs(next - value) < 1e-9 { value = next; break }
            value = next
            if settles, go == 60 { return .nothing }
        }
        if settles, abs(f.evaluate(["x": value]) ?? 1) > 1e-6 { return .nothing }
        let last = first.index + (times ?? 0)
        let steps = [Step("Differentiate f", "", [MathLine(.symbol("f(x)"), f), MathLine(.symbol("f′(x)"), slope)]),
                     Step("Use x − f(x) ÷ f′(x)", "Newton–Raphson: each new value is the last one take away f of it over f′ of it.", settles ? Array(lines.prefix(4)) : lines)]
        let asked = settles ? [] : (wanted.count > 1 ? wanted.sorted() : [last])
        func answer(_ name: String, _ value: Double) -> MathLine {
            if form.isRounded, let shown = form.rounded(value) { return MathLine(.symbol(name), .symbol(shown), relation: "≈") }
            return line(name, value, places: 4)
        }
        let answers = settles ? [answer("x", value)] : asked.compactMap { index in values[index].map { answer("x\(small(index))", $0) } }
        guard !answers.isEmpty else { return .nothing }
        var approximation: String?
        if !settles, asked.count == 1, !form.isRounded, let exact, let text = Optional(Format.text(exact)), text.contains("/"), !shown(value, places: 4).isExact { approximation = "exactly \(text)" }
        return CalculusQuestions.made("Newton–Raphson for \(Format.text(f)) = 0 from \(shown(start).text)", answers, steps, approximation: approximation)
    }

    // MARK: Iteration

    /// One term taken from another, or "Hence write down the root", asked for beside the terms themselves.
    private static func asksMore(_ input: String, _ name: String) -> Bool {
        let term = name + #" ?(?:[₀-₉]|_? ?[({]?\d[)}]?)"#
        return input.range(of: term + " ?[−–-] ?" + term, options: .regularExpression) != nil
            || input.range(of: #"(?i)\bhence\b[^.]*\b(?:roots?|solutions?)\b"#, options: .regularExpression) != nil
    }

    static func iteration(_ input: String) -> Outcome? {
        guard let found = IntegralReading.groups(#"(?<![A-Za-z])([a-zA-Z]) ?(?:ₙ₊₁|_? ?[({] ?n ?\+ ?1 ?[)}]|_n ?\+ ?1) ?="#, in: input) else { return nil }
        let name = found[1]
        // ("Find the value of x₃ − x₂", or a root from what the terms come to: more is asked than the terms.)
        if asksMore(input, name) { return .nothing }
        // ("Work out x₁, x₂ and x,": which one the last is wasn't read.)
        if input.range(of: "(?:_\\d|[₁-₉]) ?,? (?:and )?\(name) ?(?:[.,;?]|$)", options: .regularExpression) != nil { return .nothing }
        var text = indexed(input, name)
        text = text.replacingOccurrences(of: "(?<![A-Za-z])\(name) ?(?:ₙ₊₁|_? ?[({] ?n ?\\+ ?1 ?[)}]|_n ?\\+ ?1) ?= ?", with: " NEXT ", options: .regularExpression)
            .replacingOccurrences(of: "(?<=[^A-Za-z]|sin|cos|tan|ln)\(name)(?:ₙ|_? ?[{(] ?n ?[)}]|_n)", with: name, options: .regularExpression)
        var q = Accounted(text)
        guard let formula = q.takeMaths(after: "NEXT ", cased: true), let g = IntegralReading.expression(formula.written), g.symbols == [name] else { return nil }
        // (Without the angles, someone else's rules may still answer it; with a sine in it, they'd use degrees.)
        let otherwise: Outcome? = g.containsTrig ? .nothing : nil
        var form = CalculusQuestions.form(&q)
        // "can be written in the form x = ∛(3x + 5)" is the formula again, not a form for the answer.
        if let shape = form.shape, shape.contains("=") { q.c += Array(" ; " + shape); form.shape = nil }
        guard form.shape == nil, !form.isExact, !form.isFraction, let start = q.takeMaths(after: "(?<![\\w])\(name)_(\\d) ?= ?", cased: true), let value = IntegralReading.expression(start.written)?.evaluate(), let first = Int(start.groups[1]),
              !q.has("(?<![\\w])\(name)_\\d ?=") else { return otherwise }
        // (The equation it's for, and the same one rearranged: a value it settles on has to fit them all.)
        var equations: [Expr] = []
        while let (left, right) = q.takeEquation(variable: name) { equations.append(left - right) }
        // ("a root between 1 and 2": where it settles has to be in there.)
        let within = q.takeRange().flatMap { ends in IntegralReading.limit(ends.0)?.evaluate().flatMap { a in IntegralReading.limit(ends.1)?.evaluate().map { b in (a, b) } } }
        q.take(#"\bwhere x is (?:measured )?in radians\b|\bx is (?:measured )?in radians\b|\bx in radians\b"#)
        var wanted: [Int] = []
        while let found = q.take("(?<![\\w])\(name)_(\\d)(?!\\d)", cased: true) { if let n = Int(found[1]), n != first, !wanted.contains(n) { wanted.append(n) } }
        // ("x₁, x₂ and x": one whose number wasn't read, so what's wanted isn't all known.)
        guard wanted.isEmpty || !q.has("(?:\\band|,) ?\(name)(?![\\w=(])") else { return .nothing }
        var times: Int?
        if q.take(#"\bonce\b"#) != nil { times = 1 } else if q.take(#"\btwice\b"#) != nil { times = 2 }
        else if let found = q.take(#"\b(?:the )?(?:first )?(\d|one|two|three|four|five|six) (?:times|iterations|approximations)\b"#) { times = CalculusQuestions.count(found[1]) }
        let settles = q.has(#"\b(?:root|solution)\b"#) && wanted.isEmpty && times == nil
        guard q.isDone(words.union(["them", "sequence", "is", "generated", "until", "these", "can", "written", "rearranged", "expressed", "as", "values", "value", "nearest", "successive"])) else { return otherwise }
        guard !settles || form.isRounded else { return otherwise }
        guard let last = wanted.max() ?? times.map({ first + $0 }) ?? (settles ? first + 200 : nil), last > first, times == nil || wanted.isEmpty || last == first + (times ?? 0) else { return otherwise }
        var values = [first: value], now = value, end = last
        for index in (first + 1)...last {
            guard let next = g.evaluate([name: now]), next.isFinite else { return otherwise }
            values[index] = next
            if settles, abs(next - now) < 1e-10 { end = index; now = next; break }
            now = next
        }
        if settles { guard end < last else { return otherwise } }
        if settles { guard equations.allSatisfy({ $0.evaluate([name: now]).map { abs($0) < 1e-5 } ?? false }) else { return .nothing } }
        if settles, let within { guard now > within.0, now < within.1 else { return .nothing } }
        func answer(_ label: String, _ value: Double) -> MathLine {
            if form.isRounded, let shown = form.rounded(value) { return MathLine(.symbol(label), .symbol(shown), relation: "≈") }
            return line(label, value)
        }
        let count = min(end - first, 8)
        let lines = (1...count).compactMap { step in values[first + step].map { line("\(name)\(small(first + step))", $0, places: 6) } }
        // (3, 5, 11, 29: whole numbers have nothing to round.)
        let isWhole = values.values.allSatisfy { $0 == $0.rounded() }
        let steps = [Step("Put each value into the formula to get the next", "Start with \(name)\(small(first)) = \(shown(value).text)\(g.containsTrig ? ", with the calculator in radians" : "").\(isWhole ? (count > 1 ? " Each answer goes back in to get the next one." : "") : " Keep all the figures on your calculator and round only at the end.")", lines)]
        let answers = settles ? [answer(name, now)] : (wanted.isEmpty ? [last] : wanted.sorted()).compactMap { index in values[index].map { answer("\(name)\(small(index))", $0) } }
        guard !answers.isEmpty else { return otherwise }
        return CalculusQuestions.made("\(name)ₙ₊₁ = \(formula.written) from \(name)\(small(first)) = \(shown(value).text)".replacingOccurrences(of: "-", with: "−"), answers, steps)
    }

    // MARK: Roots

    static func root(_ text: String) -> Outcome? {
        guard !text.contains("°"), !text.contains("∫") else { return nil }
        var q = Accounted(text)
        // "Show that α = 0.202 correct to 3 decimal places": a change of sign between 0.2015 and 0.2025.
        var shownRoot: (value: Double, half: Double, said: String)?
        if let found = q.take(#"\b(?:show|verify|prove)(?: that)? (?:(?:the )?value of )?(?:α|β|x|(?:the|this|its) (?:real )?root(?: α| of the equation)?) ?(?:=|≈|is|is equal to|equals) ?([-−]?\d+\.(\d+)),? (?:correct |accurate |rounded )?to (\d|one|two|three|four|five|six) (decimal places?|d\.?p\b\.?|significant figures|s\.?f\b\.?)"#) {
            guard let value = Double(found[1].replacingOccurrences(of: "−", with: "-")), !q.has(#"\b(?:show|verify|prove)\b"#) else { return .nothing }
            // (0.202 to 3 decimal places has 3 of them; figures are counted from the first that isn't 0.)
            let figures = found[1].filter(\.isNumber).drop { $0 == "0" }.count
            guard CalculusQuestions.count(found[3]) == (found[4].hasPrefix("d") ? found[2].count : figures) else { return .nothing }
            shownRoot = (value, 0.5 * pow(10, -Double(found[2].count)), found[1])
        }
        var form = CalculusQuestions.form(&q)
        if let shape = form.shape, shape.contains("=") { q.c += Array(" ; " + shape); form.shape = nil }
        var function: Expr?, name = "f"
        if let found = q.takeMaths(after: #"(?<![\w/'])([fgh]) ?\( ?x ?\) ?= ?(?! ?0(?!\.?\d))"#) { function = IntegralReading.expression(found.written); name = found.groups[1]; guard function != nil else { return nil } }
        q.take(#"\b[fgh] ?\( ?x ?\) ?= ?0(?!\.?\d)"#)
        var range = q.takeRange() ?? q.take(#"\b(?:in|between) ?[\[(] ?(-?[\d.]+) ?, ?(-?[\d.]+) ?[\])]"#).map { ($0[1], $0[2]) }
        // The equation, and the same one rearranged: "can be written as x = ∛(3x + 7)".
        var others: [Expr] = []
        while let (left, right) = q.takeEquation(variable: "x") {
            let f = Simplify.run(left - right)
            if let known = function { if !Integration.isSame(known, f, "x") { others.append(f) } } else { function = f }
        }
        guard let f = function, f.symbols == ["x"] else { return nil }
        let isInRadians = q.take(#"(?:,? ?where )?\bx is (?:measured )?in radians\b|\bx in radians\b|\bin radians\b"#) != nil
        let isShown = shownRoot != nil || q.take(#"\bshow that\b|\bverify that\b|\bprove that\b"#) != nil
        q.take(#"\b(?:by )?(?:considering|using|use) a change of sign\b|\bchange of sign\b|\bsign change\b"#)
        let isPositive = q.take(#"(?:,? ?(?:for|where|given that|given) )?x ?(?:>|≥) ?0(?!\.?\d)|\bpositive (?=(?:real )?(?:root|solution))"#) != nil
        guard q.isDone(words.union(["at", "least", "there", "must", "exists", "lying", "called", "method", "named", "this", "such", "can", "written", "rearranged", "expressed", "choosing", "suitable", "considering"])) else { return shownRoot == nil ? nil : .nothing }
        if let shownRoot {
            // (The interval said to have it in has to be round it.)
            if let range, let a = IntegralReading.limit(range.0)?.evaluate(), let b = IntegralReading.limit(range.1)?.evaluate(), !(a < shownRoot.value && shownRoot.value < b) { return .nothing }
            range = (String(format: "%.9g", shownRoot.value - shownRoot.half), String(format: "%.9g", shownRoot.value + shownRoot.half))
        }
        let isWanted = q.has(#"\b(?:find|solve|calculate|determine|work out)\b"#)
        let shownF = Simplify.run(f)
        if range == nil {
            // With no interval given there has to be only the one root to be found.
            guard isWanted, form.isRounded, !f.containsTrig || isInRadians else { return nil }
            if isPositive {
                guard let zeros = Integration.zeros(of: shownF, "x", in: 1e-6...60), zeros.count == 1, let one = zeros[0].evaluate(), one > 1e-3 else { return nil }
                range = ("0", String(Int(one.rounded(.up)) + 1))
            } else {
                guard let polynomial = Polynomial(shownF, in: "x"), polynomial.degree > 1, polynomial.realRoots.count == 1, let one = polynomial.realRoots.first else { return nil }
                range = (String(Int(one.rounded(.down)) - 1), String(Int(one.rounded(.up)) + 1))
            }
        }
        guard let range, let a = IntegralReading.limit(range.0)?.evaluate(), let b = IntegralReading.limit(range.1)?.evaluate(), a < b else { return nil }
        let gaps = Integration.gaps(in: f, "x", a, b)
        guard gaps.places.isEmpty, !gaps.isUndefined, let low = f.evaluate(["x": a]), let high = f.evaluate(["x": b]) else { return isShown ? .nothing : nil }
        guard low * high < 0 || (isPositive && isWanted) else { return isShown ? .nothing : nil }
        if isShown, !isWanted {
            guard form.said.isEmpty, others.isEmpty else { return .nothing }
            // In full where that's short, else to 4 figures: only the signs matter.
            func side(_ x: Double, _ y: Double) -> MathLine {
                // (Close to a root it's small: two figures of it at least.)
                let value = shown(y, places: max(4, abs(y) > 1e-12 ? 1 - Int(floor(log10(abs(y)))) : 4))
                return MathLine(.symbol("\(name)(\(shown(x).text))"), .symbol(value.text), relation: value.isExact ? "=" : "≈")
            }
            return CalculusQuestions.made("a change of sign between \(shown(a).text) and \(shown(b).text)", [side(a, low), side(b, high)],
                                          [Step("Put everything on one side", "", [MathLine(.symbol("\(name)(x)"), shownF)]), Step("Work out each end", "One is negative and the other is positive.", [side(a, low), side(b, high)])],
                                          note: "The sign changes and \(name)(x) is continuous, so there's a root between \(shown(a).text) and \(shown(b).text)" + (shownRoot.map { ", and everything between them rounds to \($0.said)." } ?? "."))
        }
        guard isWanted, form.isRounded, let zeros = Integration.zeros(of: shownF, "x", in: max(a, isPositive ? 1e-6 : a)...b), zeros.count == 1, let value = zeros[0].evaluate(), let said = form.rounded(value),
              others.allSatisfy({ $0.evaluate(["x": value]).map { abs($0) < 1e-6 } ?? false }) else { return isShown ? .nothing : nil }
        // The interval that proves it: half a place either side.
        var lines: [MathLine] = []
        if let places = form.places, let centre = Double(said.replacingOccurrences(of: "−", with: "-")) {
            for x in [centre - 0.5 * pow(10, -Double(places)), centre + 0.5 * pow(10, -Double(places))] {
                if let y = f.evaluate(["x": x]) { lines.append(MathLine(.symbol("f(\(shown(x, places: places + 1).text))"), .symbol(shown(y, places: 6).text), relation: "≈")) }
            }
        }
        return CalculusQuestions.made("the root of \(Format.text(shownF)) = 0", [MathLine(.symbol("x"), .symbol(said), relation: "≈")],
                                      [Step("Home in on it", "Find where the sign changes, closer and closer.", [MathLine(.symbol("x"), .symbol(shown(value, places: 6).text), relation: "≈")]),
                                       Step("Round it", "To \(form.said)." + (lines.isEmpty ? "" : " The sign changes between these two, and both round to it."), lines)])
    }
}

extension Accounted {
    /// An equation in one letter, wherever it is in the sentence: "x³ + x − 7 = 0". Its two sides, taken out.
    mutating func takeEquation(variable x: String) -> (Expr, Expr)? {
        for (index, character) in c.enumerated() where character == "=" {
            // Back to the first word, sign of another kind or gap.
            var starts: [Int] = []
            var i = index
            while i > 0 {
                i -= 1
                if ",;:?=§<>≤≥".contains(c[i]) || (c[i] == "." && (i + 1 >= c.count || !c[i + 1].isNumber)) { break }
                if i == 0 || c[i - 1] == " " || c[i - 1] == "." { starts.append(i) }
            }
            // (The longest stretch that reads as maths all the way to the =.)
            for start in starts.sorted() {
                guard let span = IntegralReading.maths(at: start, of: c), c[span.upperBound..<index].allSatisfy({ $0 == " " }) else { continue }
                guard let left = IntegralReading.expression(String(c[span])) else { continue }
                var after = index + 1
                while after < c.count, c[after] == " " { after += 1 }
                guard let other = IntegralReading.maths(at: after, of: c), let right = IntegralReading.expression(String(c[other])) else { break }
                guard left.symbols.union(right.symbols) == [x], left != .symbol(x) || right.contains(x) else { break }
                c = Array(c[..<start]) + Array(" § ") + Array(c[other.upperBound...])
                return (left, right)
            }
        }
        return nil
    }
}
