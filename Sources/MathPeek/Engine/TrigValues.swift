import Foundation

/// Sums with sines, cosines and tangents of known angles, kept exact where they come out exactly:
/// cos 30° sin 60° is 3/4, sin 75° is (√6 + √2)/4, sin 80° cos 20° − cos 80° sin 20° is sin 60°.
enum TrigValues {
    /// The exact value and the working, or nil where the ordinary way of working a sum out does as well.
    static func solution(_ expr: Expr, _ problem: Problem) -> Solution? {
        guard expr.symbols.isEmpty, expr.containsTrig, let double = expr.evaluate(), double.isFinite else { return nil }
        let asked = problem.trig?.wantsExact == true
        func told(_ answer: Expr, _ steps: [Step]) -> Solution {
            var steps = steps
            var shown = answer
            var approximation: String?
            if let rounding = problem.trig?.rounding, answer.number?.rational?.isInteger != true {
                shown = .symbol(rounding.text(double))
                steps.append(Step("Round to \(rounding.words)", "", [MathLine(answer, shown, relation: "≈")]))
            } else if answer.number?.rational?.isInteger != true, answer.number?.isExact ?? true {
                approximation = "≈ " + Format.decimal(double)
            }
            var note: String?
            if let written = problem.writtenAnswer, let expected = written.evaluate() {
                note = abs(expected - double) < 1e-9 * max(1, abs(double)) ? "It says = \(Format.text(written)): that's right."
                    : "It says = \(Format.text(written)), but the answer is \(Format.text(shown))."
            }
            return Solution(problem: problem, question: MathLine(expr), task: "Work out", answers: [MathLine(shown, suffix: isAngle(expr) && MathSettings.angles == .degrees ? "°" : nil)], approximation: approximation, steps: steps, note: note)
        }
        // One of the rules for two angles, or for double an angle, the other way round.
        if let (single, scale, rule) = collapsed(expr) {
            let whole = scale == .one ? single : Expr.multiply([scale, single])
            // (tan 15° isn't a value to know, and tan 60° and tan 45° are: the sum as it is does better.)
            let isKnown = { (part: Expr) -> Bool in Self.exact(part, false) != nil }
            if case .number = single {} else if !isKnown(single), functions(in: expr).allSatisfy(isKnown), let value = exact(whole, true) { return told(value, putting(expr, value)) }
            let step = Step("Use \(rule)", "", [MathLine(expr, whole)]).hinted(rule.hasPrefix("sin²") ? "Look for sin² and cos² of the same angle" : "Spot the rule", spotting(rule))
            if case .number = single { return told(tidy(whole), [step]) }
            if let value = exact(whole, true) { return told(value, [step, Step("Use the exact value", "", [MathLine(whole, value)]).hinted(nil, recalling([single]))]) }
            if !asked { return told(.number(.real(double)), [step, Step("Work it out", "", [MathLine(whole, .number(.real(double)), relation: "≈")])]) }
        }
        // (How a calculator is used isn't changed: 10 sin 75° is wanted as a number, sin 75° by itself or "exactly" isn't.)
        let isAlone: Bool = if case .function = expr { true } else { false }
        guard !problem.usesDecimals || asked, let value = exact(expr, asked || isAlone || problem.angles == .radians) else {
            guard problem.trig?.rounding != nil else { return nil }
            return told(.number(.real(double)), [])
        }
        guard let check = value.evaluate(), abs(check - double) < 1e-9 * max(1, abs(double)) else { return nil }
        if isAlone, let working = working(expr) { return told(value, working) }
        return told(value, putting(expr, value))
    }

    /// Each value looked up, then all of them put in.
    private static func putting(_ expr: Expr, _ value: Expr) -> [Step] {
        var lines: [MathLine] = [], steps: [Step] = []
        for part in functions(in: expr) {
            guard let one = exact(part, true) else { continue }
            let line = MathLine(part, one)
            if !lines.contains(line) { lines.append(line) }
        }
        if !lines.isEmpty {
            let step = Step(lines.count == 1 ? "Use the exact value" : "Use the exact values", "", lines), parts = lines.compactMap(\.parts.first)
            if lines.count == 1, let (title, how) = undone(parts[0]) { steps.append(step.hinted(title, how)) } else { steps.append(step.hinted(nil, recalling(parts))) }
        }
        if case .function = expr {} else { steps.append(Step("Put \(lines.count == 1 ? "it" : "them") in", "Then tidy it up, keeping any roots exact.", [MathLine(expr, value)])) }
        return steps
    }

    // MARK: How a value is found, without saying what it is

    /// What to look for in a sum that one of the rules makes shorter.
    static func spotting(_ rule: String) -> String {
        rule.hasPrefix("sin²") ? "Added together, the two squares come to the same number whatever the angle is." : "It's one side of a rule you know, so swap it for the other side. The rule is \(rule)."
    }

    /// Rules one after another: "a, b and c".
    static func listed(_ rules: [String]) -> String { rules.count < 2 ? rules.joined() : rules.dropLast().joined(separator: ", ") + " and " + rules[rules.count - 1] }

    /// sin(arccos(3/5)): a triangle with that cosine.
    private static func undone(_ expr: Expr) -> (title: String?, how: String)? {
        guard case .function(let function, let inside) = expr, case .function(let inverse, let value) = inside, inverse.givesAngle, let size = value.evaluate() else { return nil }
        let given: MathFunction = inverse == .asin ? .sin : (inverse == .acos ? .cos : .tan), name = Format.functionName(function), own = Format.text(value)
        if given == function { return (nil, "\(name) undoes \(Format.functionName(inverse)), so it leaves what's inside.") }
        return size > 0 ? ("Call the angle A and draw its triangle", "\(given.rawValue) A = \(own) gives two sides of a right-angled triangle. Find the third with Pythagoras, then read off \(name) A.")
            : ("Call the angle inside A", "\(given.rawValue) A = \(own). Use sin²A + cos²A = 1, and think about which sign the answer has.")
    }

    /// Where the values to know come from: half an equilateral triangle, half a square and the graphs.
    static func recalling(_ parts: [Expr]) -> String {
        let usual = "It's one of the values to know: they come from half an equilateral triangle, half a square and the graphs."
        let several = "Find each one by itself. The values to know come from half an equilateral triangle, half a square and the graphs."
        var sizes: Set<Int> = [], isPast = false, turned: Set<MathFunction> = [], plain: Set<MathFunction> = [], hasPi = false
        for part in parts {
            guard case .function(let function, let inside) = part, let whole = degrees(inside) else { return parts.count == 1 ? usual : several }
            guard whole.isInteger else { return parts.count == 1 ? "It's half of an angle you know, so use one of the double angle rules." : several }
            let at = ((whole.numerator % 180) + 180) % 180, near = min(at, 180 - at)
            guard [0, 30, 45, 60, 90].contains(near) else { return parts.count > 1 ? several : near % 15 == 0 ? "It isn't one to learn. Split the angle into two you know, then use the rule for two angles." : usual }
            sizes.insert(near)
            if ![0, 90].contains(near), whole.numerator != near { isPast = true }
            if [.sec, .csc, .cot].contains(function) { turned.insert(function) } else { plain.insert(function) }
            if Format.text(inside).contains("π") { hasPi = true }
        }
        var words: [String] = []
        if let one = turned.first, turned.count == 1 { words.append(one == .cot ? "Cot is cos divided by sin." : "\(one == .sec ? "Sec" : "Cosec") is 1 divided by \(one == .sec ? "cos" : "sin"), so find that first.") }
        if parts.count == 1, turned.isEmpty, let function = plain.first, let near = sizes.first {
            if [0, 90].contains(near) { return "Sketch the \(function.rawValue) graph and read it off at that angle." }
            let ratio = function == .sin ? "opposite over hypotenuse" : (function == .cos ? "adjacent over hypotenuse" : "opposite over adjacent"), shape = near == 45 ? "half a square" : "half an equilateral triangle"
            if isPast, case .function(_, let inside) = parts[0] {
                if hasPi { words.append("\(Format.text(inside)) radians is \(Format.text(.number(.exact(degrees(inside)!))))°.") }
                return (words + ["It's the same size as \(function.rawValue) \(near)°, which is in \(shape). The \(function.rawValue) graph gives its sign."]).joined(separator: " ")
            }
            return "\(hasPi ? "That's \(near)°. " : "")Draw \(shape), which has that angle in it. Find the missing side with Pythagoras, then use \(ratio)."
        }
        let shapes = [sizes.contains(30) || sizes.contains(60) ? "half an equilateral triangle for 30° and 60°" : nil, sizes.contains(45) ? "half a square for 45°" : nil, sizes.contains(0) || sizes.contains(90) ? "the graphs for multiples of 90°" : nil].compactMap { $0 }
        words.append("\(hasPi ? "π radians is 180°. " : "")Use \(shapes.count > 1 ? shapes.dropLast().joined(separator: ", ") + " and " + shapes.last! : shapes.first ?? "the graphs").")
        if isPast { words.append("Past 90°, the graph gives the sign.") }
        return words.joined(separator: " ")
    }

    /// Whether there's a size in it, |sin x|.
    static func hasSize(_ expr: Expr) -> Bool {
        switch expr {
        case .number, .constant, .symbol: false
        case .add(let parts), .multiply(let parts): parts.contains(where: hasSize)
        case .power(let base, let exponent): hasSize(base) || hasSize(exponent)
        case .function(let function, let inside): function == .abs || hasSize(inside)
        }
    }

    /// arccos(−1/2), arctan 1 + arctan √3: each angle by itself, where they're ones to know. Worked in whichever unit's in use.
    static func inverses(_ expr: Expr) -> [Step]? {
        // arcsin(sin(2π/3)): the inside first.
        if case .function(let function, let value) = expr, function.givesAngle, case .function(let inner, _) = value, inner.takesAngle, let size = exact(value, false), let last = inverses(.function(function, size)) {
            return [Step("Work out \(Format.text(value))", "", [MathLine(value, size)]).hinted("Work out the inside first", recalling([value]))] + last
        }
        // cosec 74°: few calculators have a key for it.
        if case .function(let function, let inside) = expr, [.sec, .csc, .cot].contains(function), inside.symbols.isEmpty, exact(expr, true) == nil {
            let plain: MathFunction = function == .sec ? .cos : (function == .csc ? .sin : .tan), name = Format.functionName(function)
            return [Step("Turn \(name) into \(plain.rawValue)", "Most calculators have no \(name) key. \(name.prefix(1).uppercased() + name.dropFirst()) is 1 divided by \(plain.rawValue).", [MathLine(expr, .one / .function(plain, inside))])]
        }
        func walk(_ expr: Expr) -> [Expr]? {
            switch expr {
            case .number: return []
            case .function(let function, let value): return function.givesAngle && value.symbols.isEmpty && !value.containsTrig ? [expr] : nil
            case .add(let parts), .multiply(let parts):
                var all: [Expr] = []
                for part in parts { guard let some = walk(part) else { return nil }; all += some }
                return all
            default: return nil
            }
        }
        guard let parts = walk(expr), !parts.isEmpty else { return nil }
        let half = MathSettings.angles == .degrees ? 180 : Double.pi
        var lines: [MathLine] = []
        for part in parts {
            guard let angle = part.evaluate(), case let twelfths = angle / half * 12, abs(twelfths - twelfths.rounded()) < 1e-9, [0, 2, 3, 4, 6, 8, 9, 10, 12].contains(Int(abs(twelfths).rounded())) else { return nil }
            let line = MathLine(part, TrigEquations.angle(angle), suffix: MathSettings.angles == .degrees ? "°" : nil)
            if !lines.contains(line) { lines.append(line) }
        }
        guard case .function(let function, let value) = parts[0] else { return nil }
        let name = function == .asin ? "sin" : (function == .acos ? "cos" : "tan"), radians = MathSettings.angles == .degrees ? "" : " Give it in radians."
        if lines.count > 1 {
            let isMixed = parts.contains { if case .function(let one, _) = $0 { one != function } else { false } }
            return [Step("Find each angle", "", lines).hinted(nil, "\(isMixed ? "Each of these asks which angle has that value" : "\(name)⁻¹ asks which angle has that \(name)"). Think of the values you know\(radians.isEmpty ? "" : ", and give each one in radians").")]
        }
        let ends = function == .acos ? "It gives angles from 0° to 180°." : "It gives angles from −90° to 90°."
        return [Step("Find the angle", "", lines).hinted("Find the angle whose \(name) is \(Format.text(TrigEquations.tidied(value)))", "Think of the values you know. \(ends)\(radians)")]
    }

    /// Whether it comes to an angle: arccos 0 + arcsin 1, 2 arctan 3.
    static func isAngle(_ expr: Expr) -> Bool {
        switch expr {
        case .function(let function, _): function.givesAngle
        case .add(let parts): parts.allSatisfy(isAngle)
        case .multiply(let parts): parts.filter(isAngle).count == 1 && parts.allSatisfy { isAngle($0) || $0.number != nil }
        default: false
        }
    }

    /// Fractions and roots collected, with none on the bottom.
    static func tidy(_ expr: Expr) -> Expr { Surd(expr)?.expr ?? Simplify.run(expr) }

    /// Each sine, cosine and so on in a sum, once.
    static func functions(in expr: Expr) -> [Expr] {
        switch expr {
        case .number, .constant, .symbol: []
        case .add(let parts), .multiply(let parts): parts.flatMap { functions(in: $0) }.reduce(into: [Expr]()) { if !$0.contains($1) { $0.append($1) } }
        case .power(let base, let exponent): functions(in: base) + functions(in: exponent)
        case .function(let function, let inside): function.takesAngle ? [expr] : functions(in: inside)
        }
    }

    /// The exact value of a sum in which every angle is a multiple of 30° or 45° (or, `everywhere`, of 15° or 22.5°).
    static func exact(_ expr: Expr, _ everywhere: Bool) -> Expr? {
        func value(_ expr: Expr) -> Expr? {
            switch expr {
            case .number(let number): return number.isExact ? expr : Rational.parse(String(format: "%.6g", number.double)).flatMap { $0.double == number.double ? .number(.exact($0)) : nil }
            case .constant, .symbol: return nil
            case .add(let parts):
                let done = parts.compactMap(value)
                return done.count == parts.count ? tidy(Simplify.expand(.add(done))) : nil
            case .multiply(let parts):
                let done = parts.compactMap(value)
                return done.count == parts.count ? tidy(.multiply(done)) : nil
            case .power(let base, let exponent):
                guard exponent.number?.rational != nil, let under = value(base) else { return nil }
                let made = Expr.power(under, exponent)
                return Surd(made)?.expr ?? Simplify.expand(Simplify.run(made))
            case .function(let function, let inside):
                guard function.takesAngle else { return nil }
                if everywhere, inside.containsTrig { return TrigRatios.inverse(inside)?.value(function) }
                guard let degrees = degrees(inside) else { return nil }
                return table(function, degrees, everywhere)
            }
        }
        guard let found = value(expr), let double = found.evaluate(), let real = expr.evaluate(), abs(double - real) < 1e-9 * max(1, abs(real)) else { return nil }
        // (A pile of roots inside roots isn't a neater way to write a number.)
        return Format.text(found).count <= 24 ? found : nil
    }

    /// An angle in degrees, exactly.
    static func degrees(_ inside: Expr) -> Rational? {
        let run = Simplify.run(inside)
        if let exact = Simplify.angleInDegrees(run) { return exact }
        // (22.5° is held as a decimal.)
        if MathSettings.angles == .degrees, let value = run.number?.double, let found = Rational.parse(String(format: "%.4f", abs(value))), found.double == abs(value) { return value < 0 ? found.negated : found }
        return nil
    }

    private static func table(_ function: MathFunction, _ degrees: Rational, _ everywhere: Bool) -> Expr? {
        guard let doubled = degrees * Rational(2), doubled.isInteger else { return nil }
        var half = doubled.numerator % 720
        if half < 0 { half += 720 }
        let root2 = Expr.power(.two, .half), root6 = Expr.power(.integer(6), .half), quarter = Expr.fraction(1, 4)
        func sine(_ halves: Int) -> Expr? {
            let at = halves % 720
            if at > 360 { return sine(at - 360).map { tidy(-$0) } }
            let near = at > 180 ? 360 - at : at
            switch near {
            case 0: return .zero
            case 60: return .half
            case 90: return .multiply([.half, root2])
            case 120: return .multiply([.half, .power(.integer(3), .half)])
            case 180: return .one
            case 30 where everywhere: return .multiply([quarter, root6 - root2])
            case 150 where everywhere: return .multiply([quarter, root6 + root2])
            case 45 where everywhere: return .multiply([.half, .power(.two - root2, .half)])
            case 135 where everywhere: return .multiply([.half, .power(.two + root2, .half)])
            default: return nil
            }
        }
        guard let s = sine(half), let c = sine(half + 180) else { return nil }
        // (√2 − 1 for tan 22.5°, not one root inside another over the same.)
        let near = half % 360
        if [45, 135, 225, 315].contains(near), [.tan, .cot].contains(function) {
            let isSmall = (near == 45 || near == 315) == (function == .tan), isNegative = near > 180
            let size = isSmall ? tidy(root2 - .one) : tidy(root2 + .one)
            return isNegative ? tidy(-size) : size
        }
        switch function {
        case .sin: return tidy(s)
        case .cos: return tidy(c)
        case .tan: return isNought(c) ? nil : tidy(s / c)
        case .cot: return isNought(s) ? nil : tidy(c / s)
        case .sec: return isNought(c) ? nil : tidy(.one / c)
        case .csc: return isNought(s) ? nil : tidy(.one / s)
        default: return nil
        }
    }

    private static func isNought(_ expr: Expr) -> Bool { abs(expr.evaluate() ?? 1) < 1e-12 }

    /// sin 75° is sin(45° + 30°), with the rule for two angles; sin 210° is minus sin 30°.
    private static func working(_ expr: Expr) -> [Step]? {
        guard case .function(let function, let inside) = expr, let whole = degrees(inside), whole.isInteger, let value = exact(expr, true) else { return nil }
        func size(_ n: Int) -> Expr { MathSettings.angles == .degrees ? .integer(n) : Simplify.run(.multiply([.fraction(n, 180), .pi])) }
        func plain(_ n: Int) -> String { MathSettings.angles == .degrees ? "\(n)°" : Format.text(size(n)) }
        let turned = ((whole.numerator % 360) + 360) % 360
        if turned % 30 != 0, turned % 45 != 0, turned % 15 == 0, [.sin, .cos, .tan].contains(function) {
            // Two angles that are known, making this one.
            let known = [30, 45, 60, 90, 120, 135, 150, 180]
            for b in [45, 30, 60] { for a in known where a + b == turned || a - b == turned {
                let adds = a + b == turned, sign = adds ? "+" : "−", other = adds ? "−" : "+"
                let A = Expr.function(function, size(a)), B = Expr.function(function, size(b))
                let split = "\(function.rawValue)(\(plain(a)) \(sign) \(plain(b)))"
                var lines = [MathLine(expr, .symbol(split))]
                let sa = Expr.function(.sin, size(a)), ca = Expr.function(.cos, size(a)), sb = Expr.function(.sin, size(b)), cb = Expr.function(.cos, size(b))
                let rule: String
                switch function {
                case .sin: rule = "sin(A \(sign) B) = sin A cos B \(sign) cos A sin B"; lines.append(MathLine(expr, adds ? sa * cb + ca * sb : sa * cb - ca * sb))
                case .cos: rule = "cos(A \(sign) B) = cos A cos B \(other) sin A sin B"; lines.append(MathLine(expr, adds ? ca * cb - sa * sb : ca * cb + sa * sb))
                default:
                    guard a != 90 else { continue }
                    rule = "tan(A \(sign) B) = (tan A \(sign) tan B)/(1 \(other) tan A tan B)"
                    lines.append(MathLine(expr, adds ? (A + B) / (.one - A * B) : (A - B) / (.one + A * B)))
                }
                return [Step("Split it into two angles you know", "Use \(rule).", lines), Step("Put in the exact values", "", [MathLine(expr, value)]).hinted(nil, recalling([sa, ca, sb, cb]))]
            } }
        }
        return [Step("Use the exact value", "It's one of the values to know: they come from half an equilateral triangle, half a square and the graphs.", [MathLine(expr, value)]).hinted(nil, recalling([expr]))]
    }

    // MARK: The rules the other way round

    /// A product as a number, and the sines, cosines and tangents multiplied on the top.
    private static func product(_ expr: Expr) -> (scale: Expr, parts: [(MathFunction, Expr)])? {
        switch expr {
        case .multiply(let factors):
            var scale = Expr.one, parts: [(MathFunction, Expr)] = []
            for factor in factors {
                guard let (more, others) = product(factor) else { return nil }
                scale = Simplify.run(scale * more)
                parts += others
            }
            return (scale, parts)
        case .power(let base, let exponent):
            if exponent.number?.integer == 2, let (scale, parts) = product(base), !parts.isEmpty { return (Simplify.run(scale * scale), parts + parts) }
            return expr.containsTrig || expr.symbols.count > 0 ? nil : (Simplify.run(expr), [])
        case .function(let function, let inside) where [.sin, .cos, .tan].contains(function): return (.one, [(function, Simplify.run(inside))])
        case .number: return (expr, [])
        default: return expr.containsTrig || !expr.symbols.isEmpty ? nil : (Simplify.run(expr), [])
        }
    }

    private static func terms(_ expr: Expr) -> [Expr] {
        switch expr {
        case .add(let parts): return parts.flatMap(terms)
        // −1 × (a + b) isn't split: nobody writes one of these rules so.
        default: return [expr]
        }
    }

    /// sin A cos B + cos A sin B and its relations, as one function of one angle, times a number. (Letters in the angles are fine.)
    static func collapsed(_ expr: Expr) -> (single: Expr, scale: Expr, rule: String)? {
        func same(_ a: Expr, _ b: Expr) -> Bool { Simplify.expand(a - b).isZero }
        func size(_ expr: Expr) -> Expr { Simplify.expand(expr) }
        let parts = terms(expr)
        if parts.count == 1 {
            if case .multiply(let factors) = expr, let index = factors.firstIndex(where: { if case .power(.add, .minusOne) = $0 { true } else { false } }), case .power(let bottom, _) = factors[index] {
                // (tan A ± tan B)/(1 ∓ tan A tan B), 2tan A/(1 − tan²A)
                var rest = factors
                rest.remove(at: index)
                let above = rest.count == 1 ? terms(rest[0]).compactMap(product) : [product(.multiply(rest))].compactMap { $0 }, below = terms(bottom).compactMap(product)
                guard below.count == 2, let one = below.first(where: { $0.parts.isEmpty }), let two = below.first(where: { $0.parts.count == 2 && $0.parts.allSatisfy { $0.0 == .tan } }), one.scale == .one else { return nil }
                let A = two.parts[0].1, B = two.parts[1].1
                if above.count == 1, above[0].parts.count == 1, above[0].parts[0].0 == .tan, same(A, B), same(above[0].parts[0].1, A), two.scale == .minusOne {
                    let scale = Simplify.run(above[0].scale / .two)
                    return (.function(.tan, size(.two * A)), scale, "tan 2A = 2 tan A/(1 − tan²A)")
                }
                if above.count == 2, above.allSatisfy({ $0.parts.count == 1 && $0.parts[0].0 == .tan }), above[0].scale == .one, abs(above[1].scale.evaluate() ?? 0) == 1, two.scale == Simplify.run(-above[1].scale) {
                    let first = above[0].parts[0].1, second = above[1].parts[0].1
                    guard (same(first, A) && same(second, B)) || (same(first, B) && same(second, A)) else { return nil }
                    let adds = above[1].scale == .one
                    return (.function(.tan, size(adds ? first + second : first - second)), .one, adds ? "tan(A + B) = (tan A + tan B)/(1 − tan A tan B)" : "tan(A − B) = (tan A − tan B)/(1 + tan A tan B)")
                }
                return nil
            }
            // 2 sin A cos A
            guard let (scale, found) = product(expr), found.count == 2, Set(found.map(\.0)) == [.sin, .cos], same(found[0].1, found[1].1) else { return nil }
            return (.function(.sin, size(.two * found[0].1)), Simplify.run(scale / .two), "sin 2A = 2 sin A cos A")
        }
        guard parts.count == 2, let first = product(parts[0]), let second = product(parts[1]) else { return nil }
        // 1 − 2 sin²A, 2 cos²A − 1
        for (number, square) in [(first, second), (second, first)] where number.parts.isEmpty && square.parts.count == 2 && square.parts[0].0 == square.parts[1].0 && same(square.parts[0].1, square.parts[1].1) {
            let A = square.parts[0].1
            if square.parts[0].0 == .sin, same(square.scale, .multiply([.integer(-2), number.scale])) { return (.function(.cos, size(.two * A)), number.scale, "cos 2A = 1 − 2 sin²A") }
            if square.parts[0].0 == .cos, same(square.scale, .multiply([.integer(-2), number.scale])) { return (.function(.cos, size(.two * A)), Simplify.run(-number.scale), "cos 2A = 2 cos²A − 1") }
        }
        guard first.parts.count == 2, second.parts.count == 2, let one = first.scale.evaluate(), let two = second.scale.evaluate(), abs(abs(one) - abs(two)) < 1e-12 else { return nil }
        let adds = one * two > 0
        func inside(_ product: (scale: Expr, parts: [(MathFunction, Expr)]), _ function: MathFunction) -> [Expr] { product.parts.filter { $0.0 == function }.map(\.1) }
        let sines = (inside(first, .sin), inside(second, .sin)), cosines = (inside(first, .cos), inside(second, .cos))
        if sines.0.count == 1, sines.1.count == 1, cosines.0.count == 1, cosines.1.count == 1 {
            // sin A cos B ± cos A sin B
            guard same(sines.0[0], cosines.1[0]), same(cosines.0[0], sines.1[0]) else { return nil }
            let A = sines.0[0], B = cosines.0[0]
            return (.function(.sin, size(adds ? A + B : A - B)), first.scale, adds ? "sin(A + B) = sin A cos B + cos A sin B" : "sin(A − B) = sin A cos B − cos A sin B")
        }
        // cos A cos B ∓ sin A sin B, whichever comes first
        let isCosineFirst = cosines.0.count == 2 && sines.1.count == 2
        guard isCosineFirst || (sines.0.count == 2 && cosines.1.count == 2) else { return nil }
        let (c, s) = isCosineFirst ? (cosines.0, sines.1) : (cosines.1, sines.0)
        guard (same(c[0], s[0]) && same(c[1], s[1])) || (same(c[0], s[1]) && same(c[1], s[0])) else { return nil }
        let scale = isCosineFirst ? first.scale : second.scale
        if same(c[0], c[1]) {
            return adds ? (.one, scale, "sin²A + cos²A = 1") : (.function(.cos, size(.two * c[0])), scale, "cos 2A = cos²A − sin²A")
        }
        return (.function(.cos, size(adds ? c[0] - c[1] : c[0] + c[1])), scale, adds ? "cos(A − B) = cos A cos B + sin A sin B" : "cos(A + B) = cos A cos B − sin A sin B")
    }
}
