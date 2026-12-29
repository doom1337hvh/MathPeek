import Foundation

/// Trig expressions written another way: simplified, in terms of one function, expanded, factorised, as R sin(x + α); and
/// what their graphs are like: greatest and least values, period, amplitude. Whatever comes out is checked against
/// the expression it came from at a spread of angles.
enum TrigForms {
    static func read(_ input: String) -> WordedTrig.Reading? {
        let text = input
        if let reading = harmonic(text) { return reading }
        // "Find a and b if 3 sin²x + 5 cos²x ≡ a + b cos²x": the same as writing it in that form.
        if text.contains("≡"), !text.contains("form"), let (range, parts) = WordedTrig.groups(#"([^.;,≡]*(?:sin|cos|tan)[^.;,≡]*?)\s?≡\s?([^.;,≡]*?(?-i:[a-zA-Z])[^.;,≡]*?)(?=\s*(?:[.;,]|$|\bwhere\b|\bfor all\b))"#, in: text) {
            let left = parts[1].replacingOccurrences(of: #"^.*\b(?:if|that|which|where)\s+"#, with: "", options: [.regularExpression, .caseInsensitive]), rest = String(text[..<range.lowerBound]) + String(parts[1].dropLast(left.count)) + " " + String(text[range.upperBound...])
            if let named = WordedTrig.groups(#"\b(?:find|determine|work out|state|calculate|write down) (?:the )?(?:values? of )?(?:the )?(?:constants? |integers? )?((?-i:[a-zA-Z])(?:(?:, and| and|,) (?-i:[a-zA-Z]))*)(?=\W|$)"#, in: rest),
               let form = Parser.expression(parts[2]), let whole = Parser.expression(left), Set(named.parts[1].replacingOccurrences(of: " and ", with: " ").split(whereSeparator: { " ,".contains($0) }).map(String.init)) == form.symbols.subtracting(whole.symbols),
               WordedTrig.split(rest).words.allSatisfy({ WordedTrig.plain.contains($0) || ["constants", "constant", "integers", "identity", "holds"].contains($0) }) {
                return matched("Express \(left) in the form \(parts[2])") ?? .refused
            }
        }
        // (What a plain wave can't do, a square of one or only part of the graph, the graph itself is gone over for.)
        let first = extreme(text)
        if case .answer? = first { return first }
        return TrigExtremes.read(text) ?? first ?? span(text) ?? wave(text) ?? rewritten(text)
    }

    // MARK: Definitions

    /// "f(x) = 3 cos x + 4 sin x. Express f(x) …", "y = 4 sin 2x. State the amplitude of y": what f(x) or y is, put where it's named.
    static func filled(_ text: String) -> String {
        let letter = WordedTrig.letter
        guard let (range, parts) = WordedTrig.groups(#"(?:(?:it is given that|given that|given|the (?:function|curve|graph)(?: [a-zA-Z])?(?: is defined by| is given by| has equation| with equation| of)?|let)\s+)?(?-i:(\b[fgh]\s?\(\s?(\#(letter))\s?\)|\by))\s?=\s?((?:(?!\s(?:where|for|find|state|write|express|hence|work|calculate|show|and|has|in the)\b)[^=.,;?]|\.(?=\d))+)[.,;]?"#, in: text) else { return text }
        guard let body = Parser.expression(parts[3].trimmingCharacters(in: .whitespaces)), body.containsTrig, body.symbols.count == 1, parts[2].isEmpty || body.symbols == [parts[2]] else { return text }
        var rest = text
        rest.replaceSubrange(range, with: " ")
        let name = parts[1]
        let pattern = name == "y" ? #"\by\b(?!\s?=)"# : NSRegularExpression.escapedPattern(for: name)
        let filled = rest.replacingOccurrences(of: pattern, with: "(" + parts[3].trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\", with: "") + ")", options: .regularExpression)
        // (Nothing asks about it by name: it's the only thing to ask about.)
        return filled == rest ? text : filled.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// a sin u + b cos u + k.
    struct Wave { var a: Expr; var b: Expr; var k: Expr; var angle: Expr }

    static func wave(of expr: Expr) -> Wave? {
        let terms: [Expr] = if case .add(let parts) = Simplify.run(expr) { parts } else { [Simplify.run(expr)] }
        var a = Expr.zero, b = Expr.zero, k = Expr.zero, angle: Expr?
        for term in terms {
            if term.symbols.isEmpty { k = TrigValues.tidy(k + term); continue }
            let factors: [Expr] = if case .multiply(let parts) = term { parts } else { [term] }
            let inside = factors.filter { !$0.symbols.isEmpty }
            guard inside.count == 1, case .function(let function, let argument) = inside[0], function == .sin || function == .cos else { return nil }
            let run = Simplify.expand(argument)
            if let already = angle, already != run { return nil }
            angle = run
            let amount = TrigValues.tidy(.multiply(factors.filter { $0.symbols.isEmpty }.isEmpty ? [.one] : factors.filter { $0.symbols.isEmpty }))
            if function == .sin { a = TrigValues.tidy(a + amount) } else { b = TrigValues.tidy(b + amount) }
        }
        guard let angle, angle.symbols.count == 1 else { return nil }
        return Wave(a: a, b: b, k: k, angle: angle)
    }

    private static func size(_ wave: Wave) -> Expr {
        if wave.b.isZero { return (wave.a.evaluate() ?? 0) < 0 ? TrigValues.tidy(-wave.a) : wave.a }
        if wave.a.isZero { return (wave.b.evaluate() ?? 0) < 0 ? TrigValues.tidy(-wave.b) : wave.b }
        return TrigRatios.root(.power(wave.a, .two) + .power(wave.b, .two))
    }

    private static func problem(_ answers: [MathLine], _ steps: [Step], close: String? = nil, note: String? = nil) -> WordedTrig.Reading {
        var problem = Problem(kind: .worded(question: "", answers: answers), text: "", usesDecimals: false, angles: MathSettings.angles)
        problem.lead = steps
        problem.approximation = close
        problem.note = note
        problem.isTogether = answers.count > 1
        return .answer(problem)
    }

    static func close(_ value: Double) -> String { Format.decimal((value * 1e4).rounded() / 1e4) }

    // MARK: R sin(x + α)

    private static let formWords: Set<String> = ["express", "write", "form", "constants", "constant", "positive", "is", "acute", "expressed", "written", "can", "be", "state", "places"]

    /// "Express 3 cos x + 4 sin x in the form R cos(x − α), where R > 0 and 0° < α < 90°."
    private static func harmonic(_ input: String) -> WordedTrig.Reading? {
        guard input.contains("R"), WordedTrig.has(#"(?-i:R)\s?(?:sin|cos)\s?\("#, input) else { return nil }
        // "3 sin x + 4 cos x ≡ R sin(x + α)" says the same as "in the form".
        var text = filled(input).replacingOccurrences(of: #"\s?[≡=]\s?(?=R\s?(?:sin|cos)\s?\()"#, with: " in the form ", options: .regularExpression)
        let letter = WordedTrig.letter
        guard let (range, parts) = WordedTrig.groups(#"(?:in|as|into)\s+(?:the form\s+)?(?-i:R)\s?(sin|cos)\s?\(\s?([^()]*?)\s?([+±-])\s?(α|alpha|a|β|φ|ε)\s?\)"#, in: text) else { return .refused }
        text.replaceSubrange(range, with: " , ")
        let greek = parts[4] == "alpha" ? "α" : parts[4], end = greek == "a" ? "a" : greek
        // Where R and α are to be: only the usual way is known, R more than 0 and α in the first quarter.
        _ = WordedTrig.groups(#"(?-i:R)\s?>\s?0"#, in: text).map { text.replaceSubrange($0.range, with: " ") }
        for pattern in [#"\b(?:where|with|giving|and) (?:the )?(?:exact )?(?:values? of )?(?-i:R)(?: and (?:the )?(?:values? of )?(?:α|alpha|\#(end)))?\b"#, #"\b(?:where|with|giving|and) (?:the )?(?:values? of )?(?:α|alpha)(?= )"#, #"\b(?:find|state|determine|calculate|work out) (?:the )?(?:exact )?(?:values? of )?(?-i:R) and (?:the )?(?:values? of )?(?:α|alpha|\#(end))"#] {
            while let found = WordedTrig.groups(pattern, in: text) { text.replaceSubrange(found.range, with: " , ") }
        }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        let (words, maths) = WordedTrig.split(question.text)
        let left = maths.filter { !["R", greek, "alpha", "R,"].contains($0) }
        guard !question.isBroken, left.count == 1, words.allSatisfy({ WordedTrig.plain.contains($0) || formWords.contains($0) }),
              question.rangeOf == nil || question.rangeOf == greek else { return .refused }
        let unit = question.unit ?? .degrees
        return MathSettings.$angles.withValue(unit) {
            if let range = question.range, question.kind != "acute" {
                guard let low = range.low.evaluate(), let high = range.high.evaluate(), low == 0, abs(high - (unit == .degrees ? 90 : .pi / 2)) < 1e-9 else { return .refused }
            }
            guard let expr = Parser.expression(left[0]), let wave = wave(of: expr), wave.k.isZero, !wave.a.isZero, !wave.b.isZero,
                  let inside = Parser.expression(parts[2]), Simplify.expand(inside) == wave.angle, let a = wave.a.evaluate(), let b = wave.b.evaluate() else { return .refused }
            let isSine = parts[1].lowercased() == "sin"
            // R cos α and R sin α, from the rule for two angles.
            let (across, up): (Expr, Expr), (x, y): (Double, Double)
            let signs: [Double] = parts[3] == "±" ? [1, -1] : [parts[3] == "+" ? 1 : -1]
            guard let sign = signs.first(where: { isSine ? a > 0 && b * $0 > 0 : b > 0 && a * $0 < 0 }) else { return .refused }
            func turned(_ expr: Expr, _ sign: Double) -> Expr { sign < 0 ? TrigValues.tidy(-expr) : expr }
            if isSine { (across, up) = (wave.a, turned(wave.b, sign)); (x, y) = (a, b * sign) } else { (across, up) = (wave.b, turned(wave.a, -sign)); (x, y) = (b, -a * sign) }
            let R = size(wave), alpha = atan2(y, x) * (unit == .degrees ? 180 / .pi : 1), degreeSign = unit == .degrees ? "°" : nil
            var angle = TrigEquations.angle(alpha)
            if let rounding = question.rounding, unit == .radians ? !Format.text(angle).contains("π") : abs(alpha - alpha.rounded()) > 1e-9 { angle = .symbol(rounding.text(alpha)) }
            let u = Format.text(wave.angle), mark = sign > 0 ? "+" : "−", other = sign > 0 ? "−" : "+", name = isSine ? "sin" : "cos"
            let U = u.count == 1 ? u : "(\(u))"
            let opened = isSine ? "R sin \(U) cos \(greek) \(mark) R cos \(U) sin \(greek)" : "R cos \(U) cos \(greek) \(other) R sin \(U) sin \(greek)"
            let whole = "\(name)(\(u) \(mark) "
            let steps = [
                Step("Expand R \(whole)\(greek))", isSine ? "sin(A \(mark) B) = sin A cos B \(mark) cos A sin B." : "cos(A \(mark) B) = cos A cos B \(other) sin A sin B.", [MathLine(.symbol("R \(whole)\(greek))"), .symbol(opened))]),
                Step("Match it with \(Format.text(expr))", "Compare what multiplies sin \(U), then what multiplies cos \(U).", [MathLine(.symbol("R cos \(greek)"), across), MathLine(.symbol("R sin \(greek)"), up)]),
                Step("Find R", "Square and add: cos²\(greek) + sin²\(greek) = 1.", [MathLine(.symbol("R"), .power(.add([.power(across, .two), .power(up, .two)]), .half), R)]),
                Step("Find \(greek)", "Divide: tan \(greek) is sin \(greek) over cos \(greek).", [MathLine(.symbol("tan \(greek)"), TrigValues.tidy(up / across)), MathLine(.symbol(greek), TrigEquations.angle(alpha), suffix: degreeSign)]),
                Step("Write it out", "Put R and \(greek) into R \(whole)\(greek)).", [MathLine(expr, .symbol("\(R == .one ? "" : Format.text(R) + " ")\(whole)\(Format.text(angle))\(degreeSign ?? ""))"))]),
            ]
            let exact = Format.text(R).contains("√"), isNice = unit == .degrees ? abs(alpha - alpha.rounded()) < 1e-9 : Format.text(angle).contains("π")
            var approximations: [String] = []
            if exact { approximations.append("R ≈ \(close(R.evaluate() ?? 0))") }
            if !isNice, question.rounding == nil { approximations.append("\(greek) ≈ \(unit == .degrees ? Format.decimal((alpha * 100).rounded() / 100) + "°" : close(alpha))") }
            return problem([MathLine(.symbol("R"), R), MathLine(.symbol(greek), angle, suffix: degreeSign)], steps, close: approximations.isEmpty ? nil : approximations.joined(separator: ", "),
                           note: "So it's \(R == .one ? "" : Format.text(R) + " ")\(whole)\(isNice || question.rounding != nil ? Format.text(angle) : Format.decimal((alpha * 100).rounded() / 100))\(degreeSign ?? "")).")
        }
    }

    // MARK: The range of a function

    /// "f(x) = 3 cos x − 2. State the range of f": from its least value to its greatest.
    private static func span(_ input: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\brange of\b"#, input), let (range, parts) = WordedTrig.groups(#"(?-i:\b([fgh]))\s?\(\s?(\#(WordedTrig.letter))\s?\)\s?=\s?((?:(?!\s(?:where|for|find|state|write|give|determine)\b)[^=,;?.]|\.(?=\d))+)"#, in: input),
              let expr = Parser.expression(parts[3].trimmingCharacters(in: .whitespaces)), expr.containsTrig, expr.symbols == [parts[2]] else { return nil }
        let name = parts[1], x = parts[2]
        var text = input
        text.replaceSubrange(range, with: " , ")
        guard let (asked, _) = WordedTrig.groups(#"\b(?:find|state|write down|give|determine|what is|calculate|work out)\s+(?:the )?(?:exact )?range of(?: values of)?(?: the function)?(?-i:\s+\#(name)\b(?:\s?\(\s?\#(x)\s?\))?|(?=\s*,))"#, in: text) else { return .refused }
        text.replaceSubrange(asked, with: " ")
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        let (words, maths) = WordedTrig.split(question.text)
        guard !question.isBroken, question.kind == nil, question.rounding == nil, maths.allSatisfy({ $0 == x || $0 == name }), words.allSatisfy({ WordedTrig.plain.contains($0) || ["function", "defined"].contains($0) }) else { return .refused }
        return MathSettings.$angles.withValue(question.unit ?? .degrees) {
            guard let wave = Self.wave(of: expr) ?? simplified(expr).flatMap({ Self.wave(of: $0.0) }), let (slope, _) = TrigEquations.linear(wave.angle, x), abs(slope) > 1e-9 else { return .refused }
            let turn = (question.unit ?? .degrees) == .degrees ? 360.0 : 2 * .pi
            // (Only some of the wave, x from 0° to 90°: it mightn't get to the top or the bottom.)
            if let given = question.range {
                guard let low = given.low.evaluate(), let high = given.high.evaluate(), (high - low) * abs(slope) >= turn - 1e-9, given.includesLow || given.includesHigh, question.rangeOf == nil || question.rangeOf == x else { return .refused }
            }
            let R = size(wave), high = TrigValues.tidy(wave.k + R), low = TrigValues.tidy(wave.k - R)
            let f = TrigEquations.compiled(expr, x), samples = (0...2000).map { f(Double($0) / 2000 * turn / abs(slope)) }
            guard let h = high.evaluate(), let l = low.evaluate(), let most = samples.max(), let least = samples.min(), abs(most - h) < 1e-4 * max(1, abs(h)), abs(least - l) < 1e-4 * max(1, abs(l)) else { return .refused }
            let answer = MathLine(.symbol("\(Format.text(low)) ≤ \(name)(\(x)) ≤ \(Format.text(high))"))
            var steps: [Step] = []
            if !wave.a.isZero, !wave.b.isZero { steps.append(Step("Write it as one wave", "a sin x + b cos x is R sin(x + α), where R is √(a² + b²).", [MathLine(.symbol("R"), R)])) }
            steps.append(Step("Use the greatest and least of the wave", "Sine and cosine go from −1 to 1, so that part goes from \(Format.text(TrigValues.tidy(-R))) to \(Format.text(R)).", [MathLine(.symbol("least"), low), MathLine(.symbol("greatest"), high)]).hinted(nil, reaching(wave)))
            return problem([answer], steps)
        }
    }

    // MARK: Greatest and least values

    /// "Find the maximum value of 8 cos x + 15 sin x (and the smallest positive value of x at which it occurs)."
    private static func extreme(_ input: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\b(?:maximum|minimum|greatest|least|largest|smallest|max|min)\b"#, input), !input.contains("R sin"), !input.contains("R cos") else { return nil }
        var text = filled(input)
        func take(_ pattern: String) -> [String]? {
            guard let (range, parts) = WordedTrig.groups(pattern, in: text) else { return nil }
            text.replaceSubrange(range, with: " , ")
            return parts
        }
        // Where it is.
        let place = take(#",? ?\b(?:and |find |state |also )*(?:the )?(?:(smallest|least|first) )?(positive )?values? of (\#(WordedTrig.letter)),?(?: (?:in (radians|degrees),?|correct to [^,.]*?|to \d+ [a-z. ]*?|between 0°? and (?:360°?|2π)|(0°? ?[≤<] ?\#(WordedTrig.letter) ?[≤<] ?(?:360°?|2π)),?))* ?(?:at which|for which|where|when) (?:it|this|the|that)(?: (?:maximum|minimum|greatest|least|value|first))* (?:occurs|happens|is reached|is attained)"#)
        // (The least angle that works, or the one value in a turn: anything else would need more than one.)
        if let place, place[1].isEmpty || (place[2].isEmpty && place[5].isEmpty) { return .refused }
        guard let ask = take(#"\b(?:the )?(maximum|minimum|greatest|least|largest|smallest|max|min)(?: and (?:the )?(maximum|minimum|greatest|least|largest|smallest))?(?: possible)? values?(?: of)?"#) else { return nil }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        let (words, maths) = WordedTrig.split(question.text)
        let extra: Set<String> = ["state", "takes", "take", "can", "attained", "reached", "it", "function", "expression", "varies", "curve", "graph"]
        guard words.allSatisfy({ WordedTrig.plain.contains($0) || extra.contains($0) }) else { return maths.contains { Parser.expression($0)?.containsTrig == true } ? .refused : nil }
        guard maths.count == 1, let expr = Parser.expression(maths[0].replacingOccurrences(of: #"^(?:y|[fgh]\s?\(\s?[a-zθ]\s?\))\s?=\s?"#, with: "", options: .regularExpression)), expr.containsTrig, expr.symbols.count == 1, let x = expr.symbols.first else { return nil }
        guard !question.isBroken, question.range == nil else { return .refused }
        var unit = question.unit
        if let named = place?[4], !named.isEmpty { unit = named.lowercased() == "radians" ? .radians : .degrees }
        return MathSettings.$angles.withValue(unit ?? .degrees) {
            // A wave, or a number over one that's never nought.
            var top = Expr.one, wave: Wave, isOver = false
            if let plain = Self.wave(of: expr) ?? simplified(expr).flatMap({ Self.wave(of: $0.0) }) { wave = plain } else {
                let factors: [Expr] = if case .multiply(let parts) = expr { parts } else { [expr] }
                guard let bottom = factors.compactMap({ factor -> Expr? in if case .power(let base, .minusOne) = factor, !base.symbols.isEmpty { base } else { nil } }).first,
                      factors.filter({ !$0.symbols.isEmpty }).count == 1, let under = Self.wave(of: bottom) else { return .refused }
                top = TrigValues.tidy(.multiply([.one] + factors.filter { $0.symbols.isEmpty }))
                (wave, isOver) = (under, true)
            }
            let R = size(wave), k = wave.k, high = TrigValues.tidy(k + R), low = TrigValues.tidy(k - R)
            guard let h = high.evaluate(), let l = low.evaluate(), let n = top.evaluate() else { return .refused }
            if isOver, h * l <= 1e-12 { return .refused }
            var steps: [Step] = []
            if !wave.a.isZero, !wave.b.isZero {
                steps.append(Step("Write it as one wave", "a sin x + b cos x is R sin(x + α), where R is √(a² + b²).", [MathLine(.symbol("R"), .power(.add([.power(wave.a, .two), .power(wave.b, .two)]), .half), R)]))
            }
            let least = TrigValues.tidy(-R)
            steps.append(Step("Use the greatest and least of the wave", "Sine and cosine go from −1 to 1, so that part goes from \(Format.text(least)) to \(Format.text(R)).",
                              k.isZero ? [] : [MathLine(.symbol(isOver ? "greatest on the bottom" : "greatest"), .add([k, R]), high), MathLine(.symbol(isOver ? "least on the bottom" : "least"), .add([k, least]), low)]).hinted(nil, reaching(wave)))
            var answers: [MathLine] = [], close: [String] = []
            for word in [ask[1], ask[2]] where !word.isEmpty {
                let isMost = ["maximum", "greatest", "largest", "max"].contains(word.lowercased())
                // (1 over something is greatest where the something is least.)
                let atTop = isOver ? isMost == (h * n < 0) : isMost
                let edge = atTop ? high : low, value = isOver ? TrigValues.tidy(top / edge) : edge
                guard let double = value.evaluate() else { return .refused }
                // (A check on all of it: nothing on the graph beats it.)
                let f = TrigEquations.compiled(expr, x), turn = (unit ?? .degrees) == .degrees ? 360.0 : 2 * .pi, slope = abs(TrigEquations.linear(wave.angle, x)?.slope ?? 1)
                let samples = (0...2000).map { f(Double($0) / 2000 * turn / slope) }
                guard let best = isMost ? samples.max() : samples.min(), abs(best - double) < 1e-4 * max(1, abs(double)) else { return .refused }
                if isOver { steps.append(Step("Divide", "A number over something is \(isMost ? "greatest" : "least") when the bottom is \(atTop ? "greatest" : "least").", [MathLine(.symbol(isMost ? "maximum" : "minimum"), .multiply([top]) / edge, value)])) }
                let name = Expr.symbol(isMost ? "maximum" : "minimum")
                if let rounding = question.rounding, place == nil, value.number?.rational?.isInteger != true { answers.append(MathLine(name, .symbol(rounding.text(double)))) } else {
                    answers.append(MathLine(name, value))
                    if value.number?.rational?.isInteger != true { close.append(Self.close(double)) }
                }
                if let place {
                    guard ask[2].isEmpty, place[3] == x, let (slope, start) = TrigEquations.linear(wave.angle, x), slope > 0, let a = wave.a.evaluate(), let b = wave.b.evaluate() else { return .refused }
                    let half = turn / 2
                    // The wave is at its top where the angle is the angle of (b, a).
                    var angle = atan2(a, b) / .pi * half + (atTop ? 0 : half)
                    while (angle - start) / slope > 1e-9 { angle -= turn }
                    while (angle - start) / slope <= 1e-9 { angle += turn }
                    let at = (angle - start) / slope
                    guard abs(f(at) - double) < 1e-9 * max(1, abs(double)) else { return .refused }
                    let sign = (unit ?? .degrees) == .degrees ? "°" : nil, exact = TrigEquations.angle(at)
                    let u = Format.text(wave.angle), its = isOver ? "The bottom is" : "It's", most = atTop ? "greatest" : "least", why: String
                    if wave.a.isZero || wave.b.isZero {
                        // (6 − 5 cos x is at its greatest where cos x is −1.)
                        let isTurned = (wave.a.isZero ? b : a) < 0, one = Format.text(.function(wave.a.isZero ? .cos : .sin, wave.angle))
                        why = "\(isTurned ? "The number in front of \(one) is negative. " : "")\(its) \(most) where \(one) is \(atTop != isTurned ? "1" : "−1"). Then find \(x)."
                    } else {
                        let shift = TrigEquations.angle(atan2(b, a) / .pi * half), α = x == "α" ? "β" : "α", whole = u.count == 1 ? u : "(\(u))"
                        steps.append(Step("Find \(α)", "Match R sin \(whole) cos \(α) + R cos \(whole) sin \(α) with it: R cos \(α) is \(Format.text(wave.a)) and R sin \(α) is \(Format.text(wave.b)).", [MathLine(.symbol(α), shift, suffix: sign)]))
                        why = "\(its) \(most) where sin(\(u) + \(α)) is \(atTop ? "1" : "−1"), which is where \(u) + \(α) is \(sign == nil ? (atTop ? "π/2" : "3π/2") : (atTop ? "90°" : "270°")). Then find \(x)."
                    }
                    steps.append(Step("Find where it is", why, [MathLine(.symbol(x), exact, suffix: sign)]))
                    let isNice = sign == nil ? Format.text(exact).contains("π") : abs(at - at.rounded()) < 1e-9
                    if let rounding = question.rounding, !isNice { answers.append(MathLine(.symbol(x), .symbol(rounding.text(at)), suffix: sign)) } else {
                        answers.append(MathLine(.symbol(x), exact, suffix: sign))
                        if !isNice { close.append("\(x) ≈ \(sign == nil ? Self.close(at) : Format.decimal((at * 10).rounded() / 10) + "°")") }
                    }
                }
            }
            return problem(answers, steps, close: close.isEmpty ? nil : (close[0].contains("≈") ? "" : "≈ ") + close.joined(separator: ", "))
        }
    }

    // MARK: Period and amplitude

    /// "State the period of y = sin 3x in degrees", "the amplitude of y = 4 sin 2x".
    private static func wave(_ input: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\b(?:period|amplitude)\b"#, input) else { return nil }
        var question = WordedTrig.Question(text: input)
        WordedTrig.takeConditions(&question)
        let text = question.text.replacingOccurrences(of: #"\b(?:y|[fgh]\s?\(\s?[a-zθ]\s?\))\s?="#, with: " ", options: .regularExpression)
        let (words, maths) = WordedTrig.split(text)
        let extra: Set<String> = ["period", "amplitude", "state", "graph", "curve", "function", "wave", "fundamental", "its"]
        guard words.allSatisfy({ WordedTrig.plain.contains($0) || extra.contains($0) }), maths.count == 1, let expr = Parser.expression(maths[0]), expr.symbols.count == 1, let x = expr.symbols.first,
              !question.isBroken, question.range == nil else { return .refused }
        var answers: [MathLine] = [], steps: [Step] = [], close: String?
        let wantsAmplitude = words.contains("amplitude"), wantsPeriod = words.contains("period")
        let angles = TrigEquations.angles(in: expr, x)
        guard angles.count == 1 || wave(of: expr) != nil, let slope = PolynomialForm(angles[0], in: x)?.coefficient(1), let size = slope.evaluate(), size != 0 else { return .refused }
        // (Only one function, by itself or with numbers.)
        let simple = Simplify.run(expr), parts: [Expr] = if case .add(let terms) = simple { terms } else { [simple] }
        let shapes = parts.flatMap { term -> [MathFunction] in
            let factors: [Expr] = if case .multiply(let all) = term { all } else { [term] }
            return factors.compactMap { if case .function(let function, _) = $0 { function } else { nil } }
        }
        guard !shapes.isEmpty, Set(shapes.map { $0 == .tan || $0 == .cot }).count == 1, shapes.count == angles.count else { return .refused }
        if wantsPeriod {
            // (An x in degrees or in radians: whichever is asked for, or what the angle is written in.)
            let isRadian = question.unit == .radians || (question.unit == nil && Format.text(slope).contains("π"))
            let turns = shapes[0] == .tan || shapes[0] == .cot ? 180 : 360, steepness = size < 0 ? TrigValues.tidy(-slope) : slope
            let degrees = Simplify.run(.integer(turns) / steepness), radians = Simplify.run(.multiply([.integer(turns / 180), .pi]) / steepness)
            guard !Format.text(slope).contains("π") || isRadian else { return .refused }
            let name = Format.functionName(shapes[0]), whole = isRadian ? (turns == 180 ? "π" : "2π") : "\(turns)°"
            steps.append(Step("Divide by the number in front of \(x)", "\(name.capitalized) repeats every \(whole). Multiplying \(x) by \(Format.text(steepness)) squashes the graph by that much.",
                              [MathLine(.symbol("period"), isRadian ? (turns == 180 ? .pi : .multiply([.two, .pi])) / steepness : .integer(turns) / steepness, isRadian ? radians : degrees, suffix: isRadian ? nil : "°")]))
            answers.append(MathLine(.symbol("period"), isRadian ? radians : degrees, suffix: isRadian ? nil : "°"))
            if question.unit == nil, !isRadian { close = "\(Format.text(radians)) in radians" }
        }
        if wantsAmplitude {
            guard let wave = wave(of: expr) else { return .refused }
            let R = reach(wave)
            steps.append(Step("Find how far it goes from its middle", wave.a.isZero || wave.b.isZero ? "It's the number the sine or cosine is multiplied by, without its sign." : "It's R when it's written as one wave: √(a² + b²).", [MathLine(.symbol("amplitude"), R)]))
            answers.append(MathLine(.symbol("amplitude"), R))
        }
        return problem(answers, steps, close: close)
    }

    /// How the greatest and least of a wave are found, for whoever's doing it.
    static func reaching(_ wave: Wave) -> String {
        let isOne = wave.a.isZero || wave.b.isZero, one = Format.text(.function(wave.a.isZero ? .cos : .sin, wave.angle))
        return "Sine and cosine are never more than 1 or less than −1. Multiply those by \(isOne ? "the number in front of \(one)" : "R")\(wave.k.isZero ? "" : ", then put in the number by itself")."
    }

    /// How far the wave goes either side of its middle.
    static func reach(_ wave: Wave) -> Expr { size(wave) }

    // MARK: Simplify, express in terms of, expand, factorise

    private static func rewritten(_ input: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\b(?:simplify|express|write(?! down)|rewrite|expand|factori[sz]e)\b"#, input) else { return nil }
        // "Write … in its simplest form" is to simplify it, and an answer "as a trigonometric ratio" isn't one worked out.
        var input = input.replacingOccurrences(of: #"\b(?:write|express|rewrite) ([^.;?]*?),? (?:in|as) (?:its|the|their) simplest(?: possible)?(?: trigonometric)? form\b"#, with: "simplify $1", options: [.regularExpression, .caseInsensitive])
        input = input.replacingOccurrences(of: #",?\s*\b(?:leaving|giving|leave|give|write) (?:your |the )?answer (?=(?:as|in terms of) (?:an? )?(?:single )?(?:trig|sin|cos|tan))"#, with: " ", options: [.regularExpression, .caseInsensitive])
        input = input.replacingOccurrences(of: #"\bas an? (?=trig(?:onometric)? (?:ratio|function)\b)"#, with: "as a single ", options: [.regularExpression, .caseInsensitive])
        // "Expand cos(x + π/3), giving your answer in the form a cos x + b sin x": that's how it comes out.
        if WordedTrig.has(#"\bexpand\b"#, input), !WordedTrig.has(#"\b(?:find|where|state|values?)\b"#, input) {
            input = input.replacingOccurrences(of: #",?\s*\b(?:(?:giving|give|leaving|write|writing) (?:your |the )?answers? )?in the form (?:a|p|A|P) ?(?:sin|cos) ?[a-zθ] ?[+±-] ?(?:b|q|B|Q) ?(?:sin|cos) ?[a-zθ](?![\w²])"#, with: " ", options: .regularExpression)
        }
        var text = input
        var target: [Expr] = []
        if let (range, parts) = WordedTrig.groups(#",?\s*\b(?:(?:only )?in terms of|using only|as a function of|as an expression in)(?: only)?\s+((?-i:[A-Za-z0-9 ²³⁴^θαβφ°()/+-])+?)(?: only| alone)?(?=[.,;]|$)"#, in: text), !WordedTrig.has(#"^\s*(?:π|pi)\b"#, parts[1]) {
            for name in parts[1].components(separatedBy: " and ") {
                guard let one = Parser.expression(name) else { return .refused }
                target.append(one)
            }
            text.replaceSubrange(range, with: " ")
        }
        if let reading = matched(input) { return reading }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        let (words, maths) = WordedTrig.split(question.text)
        let verbs = words.filter { ["simplify", "express", "write", "rewrite", "expand", "factorise", "factorize"].contains($0) }
        // "in the form sin k°", "as a single trigonometric ratio": numbers for angles, the rule for two angles the other way round.
        if let sum = maths.first.flatMap(Parser.expression), sum.containsTrig, maths.count <= 2, maths.count == 2 || sum.symbols.isEmpty && words.contains("single") && !words.contains("fraction") {
            let form = maths.count == 2 ? Parser.expression(maths[1].replacingOccurrences(of: "°", with: "")) : nil
            guard maths.count == 1 || form != nil, !question.isBroken, words.allSatisfy({ WordedTrig.plain.contains($0) || ["express", "rewrite", "single", "trigonometric", "function", "ratio", "trig", "constant", "state", "integer", "term"].contains($0) }) else { return maths.count == 1 ? .refused : nil }
            return MathSettings.$angles.withValue(question.unit ?? .degrees) {
                guard let (single, scale, rule) = TrigValues.collapsed(sum), scale == .one, case .function(let function, let inside) = single else { return .refused }
                let step = Step("Spot the rule", "Use \(rule).", [MathLine(sum, single)]).hinted(nil, TrigValues.spotting(rule))
                // "… as a single ratio and find its exact value": both of them.
                if form == nil, words.contains("value") || words.contains("evaluate") {
                    guard let value = TrigValues.exact(single, true), let double = value.evaluate() else { return .refused }
                    return problem([MathLine(parts: [single, value])], [step, Step("Put in the exact value", "", [MathLine(single, value)]).hinted(nil, TrigValues.recalling([single]))], close: value.number?.rational?.isInteger == true ? nil : "≈ " + Self.close(double))
                }
                guard let form else { return problem([MathLine(single)] , [step]) }
                guard case .function(let wanted, let place) = form, wanted == function else { return .refused }
                if case .symbol(let k) = place, inside.symbols.isEmpty { return problem([MathLine(.symbol(k), inside)], [step], note: "So it's \(Format.text(single)).") }
                return .refused
            }
        }
        guard maths.count == 1, let expr = Parser.expression(maths[0]), expr.containsTrig, !expr.symbols.isEmpty else { return nil }
        let extra: Set<String> = ["express", "rewrite", "expand", "factorise", "factorize", "single", "trigonometric", "function", "ratio", "term", "trig", "completely", "possible", "identity", "identities"]
        guard question.range == nil, !question.isBroken, question.rounding == nil, !words.contains("value"), words.allSatisfy({ WordedTrig.plain.contains($0) || extra.contains($0) }), let verb = verbs.first else { return .refused }
        // (A sum of plain angles is the calculator's, a rearrangement isn't one of these.)
        return MathSettings.$angles.withValue(question.unit ?? .degrees) {
            let found: (Expr, [Step])?
            if !target.isEmpty { found = inTerms(expr, of: target) }
            else if verb.hasPrefix("factor") { found = factorised(expr) }
            else if verb == "expand" { found = expanded(expr) ?? (words.contains("simplify") ? simplified(expr) : nil) ?? opened(expr) }
            else if verb == "simplify" || words.contains("single") { found = simplified(expr) }
            else { return .refused }
            guard let (answer, steps) = found, isSame(answer, expr) else { return .refused }
            return problem([MathLine(answer)], steps)
        }
    }

    /// "Write 5 − 2 sin²x in the form a + b cos²x", "Express … in the form p sin 2x + q cos 2x + r": the letters found.
    private static func matched(_ input: String) -> WordedTrig.Reading? {
        var text = filled(input)
        guard let (range, parts) = WordedTrig.groups(#",?\s*\b(?:in|as|into) the form\s+([^,.;?]+?)(?=\s+(?:where|and find|and state|stating|giving|for)\b|,|\.|;|\?|$)"#, in: text), !parts[1].contains("=") else { return nil }
        guard let form = Parser.expression(parts[1]), form.containsTrig else { return nil }
        text.replaceSubrange(range, with: " , ")
        _ = WordedTrig.groups(#",?\s*\b(?:(?:where|and|stating|giving|state|find)\s+)+(?:the )?(?:values? of )?(?:(?:the )?(?:constants?|integers?|numbers?) )?(?-i:[a-zA-Z])(?:(?:,| and|, and) (?-i:[a-zA-Z]))*(?: (?:are|is)(?: an?)?(?: (?:constants?|integers?|numbers?|rational numbers?|to be (?:found|determined|stated)))+)?"#, in: text).map { text.replaceSubrange($0.range, with: " , ") }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        let (words, maths) = WordedTrig.split(question.text)
        guard let item = maths.first, let expr = Parser.expression(item), expr.containsTrig, expr.symbols.count == 1, let x = expr.symbols.first, form.symbols.contains(x) else { return nil }
        let letters = form.symbols.subtracting([x]).sorted()
        let extra: Set<String> = ["express", "rewrite", "show", "can", "be", "written", "expressed", "constants", "constant", "integers", "integer", "state", "stated", "found"]
        guard (1...4).contains(letters.count), maths.dropFirst().allSatisfy({ letters.contains($0) }), !question.isBroken, question.range == nil, question.rounding == nil, words.allSatisfy({ WordedTrig.plain.contains($0) || extra.contains($0) }) else { return .refused }
        return MathSettings.$angles.withValue(question.unit ?? .degrees) {
            // Each letter has to be there once by itself: a + b cos²x, not R cos(x + α).
            let zero = Dictionary(uniqueKeysWithValues: letters.map { ($0, 0.0) }), scale = MathSettings.angles == .degrees ? 180 / Double.pi : 1
            let points = [0.37, 0.91, 1.23, 1.94, 2.71, 3.62, 4.33, 5.17, 5.91].map { $0 * scale }
            func at(_ values: [String: Double], _ point: Double) -> Double? { form.evaluate(values.merging([x: point]) { $1 }) }
            var rows: [[Double]] = []
            for point in points {
                guard let base = at(zero, point), let value = expr.evaluate([x: point]), base.isFinite, value.isFinite else { continue }
                var row: [Double] = []
                for letter in letters {
                    guard let one = at(zero.merging([letter: 1]) { $1 }, point), let two = at(zero.merging([letter: 2]) { $1 }, point), abs(two - 2 * one + base) < 1e-9 else { return .refused }
                    row.append(one - base)
                }
                rows.append(row + [value - base])
            }
            let n = letters.count
            guard rows.count >= n + 3 else { return .refused }
            for column in 0..<n {
                guard let best = (column..<rows.count).max(by: { abs(rows[$0][column]) < abs(rows[$1][column]) }), abs(rows[best][column]) > 1e-9 else { return .refused }
                rows.swapAt(column, best)
                for row in rows.indices where row != column { let k = rows[row][column] / rows[column][column]; for j in column...n { rows[row][j] -= k * rows[column][j] } }
            }
            // (Every other angle has to agree.)
            guard rows.dropFirst(n).allSatisfy({ abs($0[n]) < 1e-8 }) else { return .refused }
            let values = (0..<n).map { TrigEquations.recognised((rows[$0][n] / rows[$0][$0] * 1e9).rounded() / 1e9) }
            guard values.allSatisfy({ $0.number?.isExact != false }) else { return .refused }
            let answers = zip(letters, values).map { MathLine(.symbol($0), $1) }
            let whole = Simplify.run(zip(letters, values).reduce(form) { $0.substituting($1.0, with: $1.1) })
            guard isSame(whole, expr) else { return .refused }
            return problem(answers, reasons(expr, whole, x).suffix(1).map { Step("Write it that way", $0.explanation, [MathLine(expr, whole)]) } + [Step("Match it with \(Format.text(form))", "Compare the two a term at a time: what multiplies each one has to be the same.", answers)])
        }
    }

    /// Whether two expressions come to the same at a spread of angles.
    static func isSame(_ a: Expr, _ b: Expr) -> Bool {
        let letters = a.symbols.union(b.symbols).sorted(), unit = MathSettings.angles == .degrees ? 180 / Double.pi : 1
        var tried = 0
        for seed in [0.37, 0.91, 1.23, 1.94, 2.71, 3.62, 4.33, 5.17, 5.91] {
            var values: [String: Double] = [:]
            for (index, letter) in letters.enumerated() { values[letter] = (seed * (1 + 0.37 * Double(index)) + 0.11 * Double(index)) * unit }
            guard let one = a.evaluate(values), let two = b.evaluate(values), one.isFinite, two.isFinite else { continue }
            guard abs(one - two) < 1e-8 * max(1, abs(one)) else { return false }
            tried += 1
        }
        return tried >= 4
    }

    /// The same, for expressions in a letter that stands for a sine, cosine or tangent: from 0 to 1.
    static func isSame(_ a: Expr, _ b: Expr, at name: String) -> Bool {
        [0.17, 0.35, 0.62, 0.81].allSatisfy { value in
            guard let one = a.evaluate([name: value]), let two = b.evaluate([name: value]) else { return false }
            return abs(one - two) < 1e-9 * max(1, abs(one))
        }
    }

    /// How much there is to read in an expression.
    private static func weight(_ expr: Expr) -> Int {
        switch expr {
        case .number(let number): number.rational?.isInteger == true ? 1 : 2
        case .constant, .symbol: 1
        case .add(let parts), .multiply(let parts): parts.reduce(parts.count - 1) { $0 + weight($1) }
        case .power(let base, let exponent): weight(base) + (exponent == .minusOne ? 1 : weight(exponent))
        case .function(_, let inside): 2 + weight(inside)
        }
    }

    /// The simplest thing an expression in one angle is the same as.
    static func simplified(_ expr: Expr) -> (Expr, [Step])? {
        if let (single, scale, rule) = TrigValues.collapsed(expr) {
            let answer = Simplify.run(scale * single)
            return (answer, [Step("Spot the rule", "Use \(rule).", [MathLine(expr, answer)]).hinted(nil, TrigValues.spotting(rule))])
        }
        guard expr.symbols.count == 1, let x = expr.symbols.first else { return nil }
        let present = TrigEquations.angles(in: expr, x).compactMap { angle in PolynomialForm(Simplify.expand(angle), in: x).flatMap { $0.degree == 1 ? $0.coefficient(1).number?.rational : nil } }
        guard !present.isEmpty, let least = present.map({ abs($0.double) }).min(), let base = present.first(where: { abs($0.double) == least }) else { return nil }
        let unit = MathSettings.angles == .degrees ? 180 / Double.pi : 1
        let f = TrigEquations.compiled(expr, x)
        let points = [0.37, 0.91, 1.23, 1.94, 2.71, 3.62, 4.33, 5.17, 5.91].map { $0 * unit }.filter { f($0).isFinite }
        guard points.count >= 6 else { return nil }
        let values = points.map(f)
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 * max(1, abs(a)) }
        var found: Expr?
        if values.allSatisfy({ near($0, values[0]) }) { found = TrigEquations.recognised(values[0]) }
        // k f(x), k f²(x), then c + k f(x), for each function of the angle, twice it and half it.
        var shapes: [Expr] = []
        let sizes = [Rational(1), Rational(2), Rational.make(1, 2) ?? Rational(1), Rational(4)]
        for size in sizes {
            guard let times = (base.numerator < 0 ? base.negated : base) * size else { continue }
            let angle = Simplify.multiply([.number(.exact(times)), .symbol(x)])
            for function in [MathFunction.sin, .cos, .tan, .sec, .csc, .cot] { shapes.append(.function(function, angle)) }
        }
        func fit(_ shape: Expr, shifted: Bool) -> Expr? {
            let g = TrigEquations.compiled(shape, x), others = points.map(g)
            guard others.allSatisfy(\.isFinite) else { return nil }
            var k: Double, c = 0.0
            if shifted {
                guard abs(others[0] - others[1]) > 1e-6 else { return nil }
                k = (values[0] - values[1]) / (others[0] - others[1])
                c = values[0] - k * others[0]
            } else {
                guard abs(others[0]) > 1e-9 else { return nil }
                k = values[0] / others[0]
            }
            guard abs(k) > 1e-9, zip(values, others).allSatisfy({ near($0, c + k * $1) }) else { return nil }
            let scale = TrigEquations.recognised(k), start = TrigEquations.recognised(c)
            guard scale.number?.isExact != false, start.number?.isExact != false else { return nil }
            return Simplify.add([start, Simplify.multiply([scale, shape])])
        }
        let squares = shapes.map { Expr.power($0, .two) }
        var products: [Expr] = []
        for (a, b) in [(0, 2), (3, 2), (4, 5), (1, 5), (3, 4), (0, 1)] where shapes.count > 5 { products.append(.multiply([shapes[a], shapes[b]])) }
        if found == nil {
            for (shape, shifted) in shapes.map({ ($0, false) }) + squares.prefix(12).map({ ($0, false) }) + shapes.map({ (Expr.function(.abs, $0), false) }) + shapes.map({ ($0, true) }) + products.map({ ($0, false) }) + squares.prefix(6).map({ ($0, true) }) {
                if let one = fit(shape, shifted: shifted), found.map({ weight(one) < weight($0) }) ?? true { found = one; if !shifted { break } }
            }
        }
        guard let answer = found, isShorter(answer, than: expr) else { return nil }
        return (answer, reasons(expr, answer, x))
    }

    /// (One product instead of a sum is simpler, though it's as long: tan x + cot x is 2 cosec 2x.)
    private static func isShorter(_ answer: Expr, than expr: Expr) -> Bool {
        let before = max(weight(expr), weight(Simplify.run(expr)))
        if case .add = expr { if case .add = answer { return weight(answer) < before }; return weight(answer) <= before }
        return weight(answer) < before
    }

    /// The rules that get from one to the other, said by name.
    private static func reasons(_ expr: Expr, _ answer: Expr, _ x: String) -> [Step] {
        var steps: [Step] = []
        let all = TrigValues.functions(in: expr)
        func uses(_ functions: [MathFunction]) -> Bool { all.contains { if case .function(let function, _) = $0 { functions.contains(function) } else { false } } }
        func hasSquare(_ expr: Expr, of functions: [MathFunction]) -> Bool {
            switch expr {
            case .power(.function(let function, _), let n): functions.contains(function) && (n.number?.integer ?? 0) % 2 == 0
            case .power(let base, _): hasSquare(base, of: functions)
            case .add(let parts), .multiply(let parts): parts.contains { hasSquare($0, of: functions) }
            default: false
            }
        }
        let angles = Set(TrigEquations.angles(in: expr, x).map { Simplify.expand($0) }), after = Set(TrigEquations.angles(in: answer, x).map { Simplify.expand($0) })
        let isShifted = angles.contains { !($0.substituting(x, with: .zero).evaluate() ?? 0).isZero }
        if isShifted {
            let isTurned = angles.allSatisfy { angle in
                guard let start = angle.substituting(x, with: .zero).evaluate() else { return false }
                let quarters = start / (MathSettings.angles == .degrees ? 90 : .pi / 2)
                return abs(quarters - quarters.rounded()) < 1e-9
            }
            if !isTurned, uses([.sin, .cos]), !uses([.tan, .sec, .csc, .cot]) {
                // cos(x + 60°) + cos(x − 60°)
                let starts = angles.compactMap { $0.substituting(x, with: .zero).evaluate() }
                var rules: [String] = []
                for (isMinus, sign, other) in [(false, "+", "−"), (true, "−", "+")] where starts.contains(where: { isMinus ? $0 < -1e-9 : $0 > 1e-9 }) {
                    if uses([.sin]) { rules.append("sin(A \(sign) B) = sin A cos B \(sign) cos A sin B") }
                    if uses([.cos]) { rules.append("cos(A \(sign) B) = cos A cos B \(other) sin A sin B") }
                }
                steps.append(Step("Expand with the rules for two angles", "Use \(rules.joined(separator: ", and ")). Then collect what's the same.", [MathLine(expr, answer)]))
                return steps
            }
            steps.append(Step("Use the symmetry of the graphs", "Turn the angle round or shift it along and the same sine or cosine comes back, sometimes with its sign changed.", [MathLine(expr, answer)]))
            return steps
        }
        var rules: [String] = []
        let A = "A"
        let squaresOfTan = hasSquare(expr, of: [.tan, .sec]), squaresOfCot = hasSquare(expr, of: [.cot, .csc])
        if squaresOfTan, !uses([.sin, .cos]) { rules.append("1 + tan²A = sec²A") }
        if squaresOfCot, !uses([.sin, .cos]) { rules.append("1 + cot²A = cosec²A") }
        if !squaresOfTan || uses([.sin, .cos]) {
            if uses([.tan]) || after.isEmpty == false && TrigValues.functions(in: answer).contains(where: { if case .function(.tan, _) = $0 { true } else { false } }) { rules.append("tan A = sin A/cos A") }
            if uses([.sec]) { rules.append("sec A = 1/cos A") }
        }
        if !squaresOfCot || uses([.sin, .cos]) {
            if uses([.csc]) { rules.append("cosec A = 1/sin A") }
            if uses([.cot]) { rules.append("cot A = cos A/sin A") }
        }
        var choice = ""
        if hasSquare(expr, of: [.sin, .cos]) || hasSquare(Simplify.expand(expr), of: [.sin, .cos]) || (angles.count == 1 && Simplify.expand(expr) != Simplify.run(expr) && uses([.sin, .cos])) { rules.append("sin²A + cos²A = 1") }
        if angles != after, !after.isEmpty || angles.count > 1 {
            // Only the ones that are wanted: 1 − cos 2x goes best with cos 2A = 1 − 2 sin²A, which takes the 1 away.
            let doubled = (all + TrigValues.functions(in: answer)).compactMap { part -> MathFunction? in
                guard case .function(let function, let inside) = part, angles.union(after).contains(where: { Simplify.expand(.multiply([.two, $0])) == Simplify.expand(inside) }) else { return nil }
                return function
            }
            var own: [String] = []
            if let form = fitting(expr, x) {
                own.append(form)
                choice = " That form of cos 2A gets rid of the number by itself."
                if !hasSquare(expr, of: [.sin, .cos]) { rules.removeAll { $0.hasPrefix("sin²A") } }
            } else if doubled.contains(where: { [.cos, .sec, .tan, .cot].contains($0) }) { own.append("cos 2A = 2cos²A − 1 = 1 − 2 sin²A") }
            if doubled.contains(where: { [.sin, .csc, .tan, .cot].contains($0) }) { own.append("sin 2A = 2 sin A cos A") }
            rules = own.isEmpty ? rules + ["the double angle rules sin 2A = 2 sin A cos A and cos 2A = 2cos²A − 1 = 1 − 2 sin²A"] : own + rules
        }
        _ = A
        // 1 − sin²θ on the top of a fraction is cos²θ, and then it cancels.
        if let (swapped, rule) = swapped(expr, x), isSame(swapped, expr) {
            steps.append(Step("Swap it with the identity", "sin²A + cos²A = 1\(rule.hasPrefix("1 − ") || rule.hasPrefix("sin") ? "" : ", divided through,") \(rule.hasPrefix("sin") ? "for any angle A." : "gives \(rule).")", [MathLine(expr, swapped)]))
            if Simplify.run(swapped) != answer {
                let hasTan = (TrigValues.functions(in: swapped) + TrigValues.functions(in: answer)).contains { if case .function(.tan, _) = $0 { true } else { false } }
                let left = Set(rules.filter { !$0.hasPrefix("sin²A") && !$0.hasPrefix("1 + ") && (hasTan || !$0.hasPrefix("tan A")) })
                let isSize = TrigValues.hasSize(answer) && !TrigValues.hasSize(expr)
                steps.append(Step("Simplify", isSize ? "The square root of a² is |a|: a root is never negative, whatever a is." : left.isEmpty ? "Cancel what's on the top and the bottom." : "Use \(TrigValues.listed(rules.filter(left.contains))), then cancel.", [MathLine(swapped, answer)]))
            }
            return steps
        }
        let opened = Simplify.expand(expr)
        // (Brackets to multiply out, not a fraction to split up.)
        if opened != Simplify.run(expr), !Engine.hasSymbolicDenominator(expr), weight(opened) < 32, isSame(opened, expr) { steps.append(Step("Multiply out", "Then collect what's the same.", [MathLine(expr, opened)])) }
        steps.append(Step("Simplify", rules.isEmpty ? "Collect what's the same." : "Use \(TrigValues.listed(rules)).\(choice)", [MathLine(expr, answer)]))
        return steps
    }

    /// The form of cos 2A that goes with a 1 beside it: 1 − cos 2x and 1 + cos 2x each lose their 1.
    private static func fitting(_ expr: Expr, _ x: String) -> String? {
        var found: Set<String> = []
        func walk(_ expr: Expr) {
            switch expr {
            case .add(let parts):
                parts.forEach(walk)
                guard parts.count == 2, let number = parts.first(where: { !$0.contains(x) })?.evaluate(), let term = parts.first(where: { $0.contains(x) }) else { return }
                let factors: [Expr] = if case .multiply(let all) = term { all } else { [term] }
                guard factors.filter({ $0.contains(x) }).count == 1, case .function(.cos, _)? = factors.first(where: { $0.contains(x) }), let amount = Expr.multiply([.one] + factors.filter { !$0.contains(x) }).evaluate() else { return }
                if abs(number + amount) < 1e-12 { found.insert("cos 2A = 1 − 2 sin²A") } else if abs(number - amount) < 1e-12 { found.insert("cos 2A = 2cos²A − 1") } else { found.insert("") }
            case .multiply(let parts): parts.forEach(walk)
            case .power(let base, _): walk(base)
            default: break
            }
        }
        walk(expr)
        return found.count == 1 ? found.first.flatMap { $0.isEmpty ? nil : $0 } : nil
    }

    /// The expression with 1 − sin²A, sec²A − 1 and their like each put as the one square they are, and the rule for it.
    private static func swapped(_ expr: Expr, _ x: String) -> (Expr, String)? {
        var rule: String?
        let angles = TrigEquations.angles(in: expr, x)
        func square(_ function: MathFunction, _ angle: Expr) -> Expr { .power(.function(function, angle), .two) }
        func walk(_ expr: Expr) -> Expr {
            switch expr {
            case .add(let parts) where parts.count == 2:
                let own = Simplify.run(expr)
                for angle in angles {
                    let pairs: [(Expr, Expr, String)] = [
                        (.one - square(.sin, angle), square(.cos, angle), "1 − sin²A = cos²A"), (.one - square(.cos, angle), square(.sin, angle), "1 − cos²A = sin²A"), (square(.sin, angle) + square(.cos, angle), .one, "sin²A + cos²A = 1"),
                        (.one + square(.tan, angle), square(.sec, angle), "1 + tan²A = sec²A"), (square(.sec, angle) - .one, square(.tan, angle), "sec²A − 1 = tan²A"),
                        (.one + square(.cot, angle), square(.csc, angle), "1 + cot²A = cosec²A"), (square(.csc, angle) - .one, square(.cot, angle), "cosec²A − 1 = cot²A"),
                    ]
                    if let found = pairs.first(where: { Simplify.run($0.0) == own }) { if rule == nil || rule == found.2 { rule = found.2; return found.1 } }
                }
                return .add(parts.map(walk))
            case .add(let parts): return .add(parts.map(walk))
            case .multiply(let parts): return .multiply(parts.map(walk))
            case .power(let base, let exponent): return .power(walk(base), exponent)
            default: return expr
            }
        }
        let done = walk(expr)
        return rule.map { (done, $0) }
    }

    /// Written with only the functions named: cos 2x in terms of sin x is 1 − 2 sin²x.
    private static func inTerms(_ expr: Expr, of targets: [Expr]) -> (Expr, [Step])? {
        guard expr.symbols.count == 1, let x = expr.symbols.first, targets.allSatisfy({ $0.symbols == [x] && $0.containsTrig }) else { return nil }
        if targets.count == 2 {
            guard let (written, used) = TrigEquations.inSineAndCosine(expr, x, base: targets[0].angleInside), Set(TrigValues.functions(in: written)).isSubset(of: Set(targets)) else { return nil }
            return (written, [Step("Write each part in \(targets.map(Format.text).joined(separator: " and "))", used.isEmpty ? "" : "Use \(TrigValues.listed(used)).", [MathLine(expr, written)])])
        }
        guard targets.count == 1, case .function(let function, let inner) = targets[0] else { return nil }
        let unit = MathSettings.angles == .degrees ? 180 / Double.pi : 1
        let f = TrigEquations.compiled(expr, x), g = TrigEquations.compiled(targets[0], x)
        let points = [0.37, 0.91, 1.23, 1.94, 2.71, 3.62, 4.33, 5.17, 5.91, 0.55, 2.2].map { $0 * unit }.filter { f($0).isFinite && g($0).isFinite }
        guard points.count >= 9 else { return nil }
        /// The polynomial in the target that `values` are, if they are one.
        func polynomial(_ values: [Double]) -> [Int: Expr]? {
            for degree in 0...4 {
                let n = degree + 1
                var rows = (0..<n).map { i in (0..<n).map { pow(g(points[i]), Double($0)) } + [values[i]] }
                for column in 0..<n {
                    guard let best = (column..<n).max(by: { abs(rows[$0][column]) < abs(rows[$1][column]) }), abs(rows[best][column]) > 1e-9 else { return nil }
                    rows.swapAt(column, best)
                    for row in 0..<n where row != column { let k = rows[row][column] / rows[column][column]; for j in column...n { rows[row][j] -= k * rows[column][j] } }
                }
                let amounts = (0..<n).map { rows[$0][n] / rows[$0][$0] }
                let isRight = zip(points, values).allSatisfy { point, value in abs(value - (0..<n).reduce(0) { $0 + amounts[$1] * pow(g(point), Double($1)) }) < 1e-7 * max(1, abs(value)) }
                guard isRight else { continue }
                var result: [Int: Expr] = [:]
                for (power, amount) in amounts.enumerated() where abs(amount) > 1e-7 {
                    let exact = TrigEquations.recognised((amount * 1e8).rounded() / 1e8)
                    guard exact.number?.isExact != false else { return nil }
                    result[power] = exact
                }
                return result
            }
            return nil
        }
        func built(_ parts: [Int: Expr]) -> Expr { Simplify.add(parts.keys.sorted().map { Simplify.multiply([parts[$0]!, Simplify.power(targets[0], .integer($0))]) }) }
        let values = points.map(f), square = Expr.power(targets[0], .two)
        var answer: Expr?
        if let whole = polynomial(values) { answer = built(whole) }
        for bottom in [targets[0], square, .one - square, .one + square, square - .one] where answer == nil {
            let under = TrigEquations.compiled(bottom, x)
            if let top = polynomial(zip(points, values).map { $1 * under($0) }), !top.isEmpty {
                // (sin²x over 1 − sin²x, both the simplest they can be.)
                answer = built(top) / bottom
            }
        }
        guard let answer else { return nil }
        _ = (function, inner)
        let angles = TrigEquations.angles(in: expr, x).map { Simplify.expand($0) }, isDouble = angles.contains { $0 != Simplify.expand(inner) }
        // cos 3θ in cos θ: 3θ is 2θ and θ.
        if case .function(let own, let whole) = Simplify.run(expr), own == .sin || own == .cos, function == own, Simplify.expand(whole) == Simplify.expand(.multiply([.integer(3), inner])) {
            let twice = Simplify.expand(.multiply([.two, inner])), mark = own == .sin ? "+" : "−"
            let split = own == .sin ? Expr.function(.sin, twice) * .function(.cos, inner) + .function(.cos, twice) * .function(.sin, inner) : Expr.function(.cos, twice) * .function(.cos, inner) - .function(.sin, twice) * .function(.sin, inner)
            if isSame(split, expr) {
                let one = Format.text(inner), two = Format.text(twice)
                return (answer, [Step("Split \(Format.text(whole)) into \(two) + \(one)", own == .sin ? "sin(A \(mark) B) = sin A cos B \(mark) cos A sin B." : "cos(A + B) = cos A cos B \(mark) sin A sin B.", [MathLine(expr, split)]),
                                 Step("Write it all in \(Format.text(targets[0]))", "Use the double angle rules, then sin²A + cos²A = 1, to leave only \(Format.text(targets[0])).", [MathLine(expr, answer)])])
            }
        }
        let used = TrigValues.functions(in: expr).compactMap { part -> MathFunction? in if case .function(let one, let inside) = part, Simplify.expand(inside) != Simplify.expand(inner) { one } else { nil } }
        let isHalved = !angles.isEmpty && angles.allSatisfy { Simplify.expand(.multiply([.two, $0])) == Simplify.expand(inner) }, isTwice = angles.allSatisfy { $0 == Simplify.expand(inner) || $0 == Simplify.expand(.multiply([.two, inner])) }
        let rule: String = if isHalved, function == .cos {
            // cos²x in cos 2x: the rule turned round.
            Set(used) == [.sin] ? "Turn cos 2A = 1 − 2 sin²A round to get sin²A by itself." : Set(used) == [.cos] ? "Turn cos 2A = 2 cos²A − 1 round to get cos²A by itself." : "Turn cos 2A = 1 − 2 sin²A and cos 2A = 2 cos²A − 1 round to get each square by itself."
        } else if isTwice, isDouble, Set(used) == [.cos], [.sin, .cos].contains(function) {
            "Start from cos 2A = cos²A − sin²A. Then sin²A + cos²A = 1 gets rid of the \(function == .sin ? "cos²A" : "sin²A")."
        } else if isDouble { "Use the double angle rules, cos 2A = 1 − 2 sin²A = 2 cos²A − 1 and the ones like them." } else {
            switch function {
            case .sin, .cos: "Use sin²A + cos²A = 1."
            case .tan, .sec: "Use 1 + tan²A = sec²A."
            default: "Use 1 + cot²A = cosec²A."
            }
        }
        return (answer, [Step("Write it in \(Format.text(targets[0]))", rule, [MathLine(expr, answer)])])
    }

    /// (1 + sin x)(2 − sin x) with its brackets multiplied out.
    private static func opened(_ expr: Expr) -> (Expr, [Step])? {
        let open = Simplify.expand(expr)
        guard open != Simplify.run(expr) else { return nil }
        return (open, [Step("Multiply out the brackets", "Every term in a bracket is multiplied by everything outside it. Then collect what's the same.", [MathLine(expr, open)])])
    }

    /// sin(x + 60°) as sin x cos 60° + cos x sin 60°.
    private static func expanded(_ expr: Expr) -> (Expr, [Step])? {
        let run = Simplify.run(expr), factors: [Expr] = if case .multiply(let parts) = run { parts } else { [run] }
        let scale = factors.filter { $0.symbols.isEmpty }, inside = factors.filter { !$0.symbols.isEmpty }
        guard inside.count == 1, case .function(let function, let argument) = inside[0], case .add(let parts) = argument, parts.count == 2, [.sin, .cos, .tan].contains(function) else { return nil }
        let k = scale.isEmpty ? Expr.one : TrigValues.tidy(.multiply(scale))
        // The letter first, and the sign between them.
        let order = parts.sorted { !$0.symbols.isEmpty && $1.symbols.isEmpty }
        let isMinus: Bool = if case .multiply(let factors) = order[1] { factors[0].number?.isNegative == true } else { order[1].number?.isNegative == true }
        let P = order[0], Q = isMinus ? Simplify.run(-order[1]) : order[1]
        func made(_ function: MathFunction, _ angle: Expr) -> Expr? {
            if !angle.symbols.isEmpty { return .function(function, angle) }
            return TrigValues.exact(.function(function, angle), true)
        }
        let sign = isMinus ? "−" : "+", other = isMinus ? "+" : "−", minus = isMinus ? Expr.minusOne : .one, against = isMinus ? Expr.one : .minusOne
        func plain(_ function: MathFunction, _ angle: Expr) -> Expr { .function(function, angle) }
        let rule: String, line: Expr, answer: Expr
        if function == .tan {
            guard let p = made(.tan, P), let q = made(.tan, Q) else { return nil }
            rule = "tan(P \(sign) Q) = (tan P \(sign) tan Q)/(1 \(other) tan P tan Q)"
            line = (plain(.tan, P) + minus * plain(.tan, Q)) / (.one + against * plain(.tan, P) * plain(.tan, Q))
            answer = Simplify.multiply([k, Simplify.add([p, Simplify.multiply([minus, q])])]) / Simplify.add([.one, Simplify.multiply([against, q, p])])
        } else {
            guard let sp = made(.sin, P), let cp = made(.cos, P), let sq = made(.sin, Q), let cq = made(.cos, Q) else { return nil }
            if function == .sin {
                rule = "sin(P \(sign) Q) = sin P cos Q \(sign) cos P sin Q"
                line = .add([.multiply([plain(.sin, P), plain(.cos, Q)]), .multiply((isMinus ? [.minusOne] : []) + [plain(.cos, P), plain(.sin, Q)])])
                answer = Simplify.add([Simplify.multiply([k, cq, sp]), Simplify.multiply([k, minus, sq, cp])])
            } else {
                rule = "cos(P \(sign) Q) = cos P cos Q \(other) sin P sin Q"
                line = .add([.multiply([plain(.cos, P), plain(.cos, Q)]), .multiply((isMinus ? [] : [.minusOne]) + [plain(.sin, P), plain(.sin, Q)])])
                answer = Simplify.add([Simplify.multiply([k, cq, cp]), Simplify.multiply([k, against, sq, sp])])
            }
        }
        var steps = [Step("Use the rule for two angles", "\(rule).", [MathLine(expr, k == .one ? line : .multiply([k, line]))])]
        // (With two letters it's left in the order it's taught: sin A cos B + cos A sin B.)
        if !Q.symbols.isEmpty, k == .one { return (line, steps) }
        if Q.symbols.isEmpty { steps.append(Step("Put in the exact values", "", [MathLine(expr, answer)]).hinted(nil, TrigValues.recalling([plain(.sin, Q), plain(.cos, Q)]))) }
        return (answer, steps)
    }

    /// 2sin²x + sin x − 1 as (2 sin x − 1)(sin x + 1): the functions taken as letters.
    private static func factorised(_ expr: Expr) -> (Expr, [Step])? {
        let parts = TrigValues.functions(in: expr)
        guard (1...2).contains(parts.count) else { return nil }
        let letters = ["u", "v"].filter { !expr.symbols.contains($0) }
        guard letters.count >= parts.count else { return nil }
        func swapped(_ expr: Expr) -> Expr {
            if let index = parts.firstIndex(of: expr) { return .symbol(letters[index]) }
            switch expr {
            case .add(let all): return .add(all.map(swapped))
            case .multiply(let all): return .multiply(all.map(swapped))
            case .power(let base, let exponent): return .power(swapped(base), exponent)
            default: return expr
            }
        }
        let plain = swapped(expr)
        guard plain.symbols.isSubset(of: Set(letters)), let solution = Engine.solve(Problem(kind: .factorise(plain), text: "", usesDecimals: false), angles: MathSettings.angles), solution.answers.count == 1, let found = solution.answers[0].parts.last else { return nil }
        func back(_ expr: Expr) -> Expr { zip(letters, parts).reduce(expr) { $0.substituting($1.0, with: $1.1) } }
        func isProduct(_ expr: Expr) -> Bool { if case .multiply(let all) = expr { all.contains { if case .add = $0 { true } else if case .power(.add, _) = $0 { true } else { false } } } else if case .power(.add, _) = expr { true } else { false } }
        guard isProduct(found) else { return nil }
        return (back(found), [Step("Think of \(parts.map(Format.text).joined(separator: " and ")) as one letter", "Then it's ordinary algebra, with nothing to do with angles.", [MathLine(.symbol(letters[0]), parts[0])] + (parts.count > 1 ? [MathLine(.symbol(letters[1]), parts[1])] : [])),
                              Step("Factorise", "Do it as you would any expression in \(parts.count > 1 ? "\(letters[0]) and \(letters[1])" : letters[0]).", [MathLine(plain, found)]), Step("Put \(parts.map(Format.text).joined(separator: " and ")) back", "In place of the letter\(parts.count > 1 ? "s" : "") you used.", [MathLine(expr, back(found))])])
    }
}

private extension Expr {
    /// The x of sin x.
    var angleInside: Expr? { if case .function(_, let inside) = self { inside } else { nil } }
}

private extension Double { var isZero: Bool { abs(self) < 1e-12 } }
