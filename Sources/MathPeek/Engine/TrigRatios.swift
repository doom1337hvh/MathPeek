import Foundation

/// One ratio given and another wanted: "sin A = 3/5 and A is obtuse. Find the exact value of cos 2A". Each angle is held
/// as its exact sine and cosine, and the rules for two angles make the angle that's asked about out of the ones given.
enum TrigRatios {
    /// An angle's sine and cosine.
    struct Pair {
        var s: Expr
        var c: Expr
        /// Made from a tangent that's a letter.
        var isFromTan = false

        static func known(_ degrees: Rational) -> Pair? {
            let angle: Expr = MathSettings.angles == .degrees ? .number(.exact(degrees)) : Simplify.run(.multiply([.number(.exact(degrees)), .fraction(1, 180), .pi]))
            guard let s = TrigValues.exact(.function(.sin, angle), true), let c = TrigValues.exact(.function(.cos, angle), true) else { return nil }
            return Pair(s: s, c: c)
        }

        func plus(_ other: Pair) -> Pair {
            Pair(s: TrigValues.tidy(s * other.c + c * other.s), c: TrigValues.tidy(c * other.c - s * other.s))
        }

        func times(_ n: Int) -> Pair {
            var result = Pair(s: .zero, c: .one)
            for _ in 0..<abs(n) { result = result.plus(self) }
            return n < 0 ? Pair(s: TrigValues.tidy(-result.s), c: result.c) : result
        }

        func value(_ function: MathFunction) -> Expr? {
            func over(_ a: Expr, _ b: Expr) -> Expr? { b.symbols.isEmpty && abs(b.evaluate() ?? 0) < 1e-12 ? nil : TrigValues.tidy(a / b) }
            return switch function {
            case .sin: s
            case .cos: c
            case .tan: over(s, c)
            case .cot: over(c, s)
            case .sec: over(.one, c)
            case .csc: over(.one, s)
            default: nil
            }
        }

        /// The angle, from −180° to 180°.
        var degrees: Double { atan2(s.evaluate() ?? 0, c.evaluate() ?? 1) * 180 / .pi }
    }

    static func root(_ expr: Expr) -> Expr { TrigValues.tidy(Simplify.power(TrigValues.tidy(expr), .half)) }

    /// The angle in the first quadrant (or the one an inverse function gives) with this ratio.
    static func principal(_ function: MathFunction, _ value: Expr) -> Pair? {
        guard let size = value.evaluate() else { return nil }
        switch function {
        case .sin: return abs(size) > 1 ? nil : Pair(s: value, c: root(.one - .power(value, .two)))
        case .cos: return abs(size) > 1 ? nil : Pair(s: root(.one - .power(value, .two)), c: value)
        case .tan:
            let c = TrigValues.tidy(.one / root(.one + .power(value, .two)))
            return Pair(s: TrigValues.tidy(value * c), c: c)
        default: return nil
        }
    }

    // MARK: Angles as sums of other angles

    /// 2A − B + 30°: how many of each letter, and the number of degrees.
    struct Mix: Equatable {
        var letters: [String: Rational] = [:]
        var degrees = Rational(0)
    }

    static func mix(_ inside: Expr) -> Mix? {
        var rest = Simplify.expand(inside)
        var result = Mix()
        for letter in rest.symbols {
            guard let form = PolynomialForm(rest, in: letter), form.degree == 1, let amount = form.coefficient(1).number?.rational else { return nil }
            result.letters[letter] = amount
            rest = form.coefficient(0)
        }
        guard rest.isZero || rest.symbols.isEmpty else { return nil }
        if !rest.isZero {
            guard let degrees = TrigValues.degrees(rest) else { return nil }
            result.degrees = degrees
        }
        return result
    }

    /// The angle wanted as so many of each angle given, and a number of degrees.
    static func made(_ wanted: Mix, from given: [Mix]) -> (counts: [Int], degrees: Rational)? {
        func total(_ counts: [Int]) -> Mix? {
            var result = Mix()
            for (count, one) in zip(counts, given) {
                for (letter, amount) in one.letters {
                    guard let more = amount * Rational(count), let sum = (result.letters[letter] ?? Rational(0)) + more else { return nil }
                    result.letters[letter] = sum.isZero ? nil : sum
                }
                guard let more = one.degrees * Rational(count), let sum = result.degrees + more else { return nil }
                result.degrees = sum
            }
            return result
        }
        let tries = [0, 1, -1, 2, -2, 3, -3, 4, -4]
        let choices: [[Int]] = given.count == 1 ? tries.map { [$0] } : (given.count == 2 ? tries.flatMap { a in tries.map { [a, $0] } }.sorted { abs($0[0]) + abs($0[1]) < abs($1[0]) + abs($1[1]) } : [])
        for counts in choices {
            guard let sum = total(counts), sum.letters == wanted.letters, let extra = wanted.degrees - sum.degrees else { continue }
            return (counts, extra)
        }
        return nil
    }

    /// The sine and cosine of an angle written with inverse functions: 2 arcsin(1/3), arctan 2 + arctan 3.
    static func inverse(_ inside: Expr) -> Pair? {
        switch Simplify.run(inside) {
        case .function(let function, let argument):
            guard function.givesAngle, argument.symbols.isEmpty, !argument.containsTrig else { return nil }
            let plain: MathFunction = function == .asin ? .sin : (function == .acos ? .cos : .tan)
            return principal(plain, TrigValues.tidy(argument))
        case .multiply(let parts):
            guard parts.count == 2, let n = parts[0].number?.integer, abs(n) <= 4 else { return nil }
            return inverse(parts[1])?.times(n)
        case .add(let parts):
            var result = Pair(s: .zero, c: .one)
            for part in parts {
                guard let one = part.symbols.isEmpty ? (inverse(part) ?? TrigValues.degrees(part).flatMap(Pair.known)) : nil else { return nil }
                result = result.plus(one)
            }
            return result
        default: return nil
        }
    }

    // MARK: The question

    private static let words: Set<String> = ["possible", "two", "ratio", "ratios", "trigonometric", "know", "also", "respectively", "respective", "its", "without", "finding"]

    /// Which way the letter's angle can go: from and to, in degrees, both ends left out.
    private struct Limits { var low: Double; var high: Double; var words: String }
    /// "cos θ < 0".
    private struct Sign { var function: MathFunction; var letter: String; var isMore: Bool; var words: String }

    static func read(_ input: String) -> WordedTrig.Reading? {
        guard input.contains("=") else { return nil }
        if let reading = lettered(input) { return reading }
        var text = input
        var limits: [String: Limits] = [:]
        var isBroken = false
        let letter = WordedTrig.letter
        func set(_ name: String, _ low: Double, _ high: Double, _ words: String) {
            guard !name.isEmpty else { return }
            if let already = limits[name] {
                // (Said twice over: both have to hold.)
                let both = Limits(low: max(already.low, low), high: min(already.high, high), words: already.words)
                if both.low >= both.high { isBroken = true }
                limits[name] = both
            } else { limits[name] = Limits(low: low, high: high, words: words) }
        }
        func take(_ pattern: String) -> [String]? {
            guard let (range, parts) = WordedTrig.groups(pattern, in: text) else { return nil }
            text.replaceSubrange(range, with: " , ")
            return parts
        }
        let kinds = ["acute": (0.0, 90.0), "obtuse": (90, 180), "reflex": (180, 360), "first": (0, 90), "second": (90, 180), "third": (180, 270), "fourth": (270, 360),
                     "1st": (0, 90), "2nd": (90, 180), "3rd": (180, 270), "4th": (270, 360)]
        let lead = #"(?:(?:,|and|where|with|when|if|such that|that|both|given)\s+)*"#
        let size = WordedTrig.size
        while let found = take(lead + #"(\#(size))\s?(?:≤|<)\s?(\#(letter))\s?°?\s?(?:≤|<)\s?(\#(size))(?![\w(])"#) {
            guard let low = WordedTrig.angle(found[1]), let high = WordedTrig.angle(found[3]), var a = low.value.evaluate(), var b = high.value.evaluate(), a < b else { isBroken = true; break }
            let unit = low.unit ?? high.unit ?? (max(abs(a), abs(b)) >= 45 ? .degrees : .radians)
            if let one = low.unit, let two = high.unit, one != two { isBroken = true }
            if unit == .radians { (a, b) = (a * 180 / .pi, b * 180 / .pi) }
            set(found[2], a, b, "\(found[1].trimmingCharacters(in: .whitespaces)) < \(found[2]) < \(found[3])".replacingOccurrences(of: "-", with: "−"))
        }
        while let found = take(lead + #"(?:the )?(?:angles? )?(?<!(?:sin|cos|tan|sec|cot|csc) |²|\d|= |/ |\+ |- )(?-i:(\#(letter)))(?:,? (?:and|&) (?:angle )?(?-i:(\#(letter))))? (?:is|are|be)(?: both| each)?(?: an?)? (acute|obtuse|reflex)(?: angles?)?\b"#)
                ?? take(lead + #"(?:the |an? |)(?-i:()())(?<=\b)(acute|obtuse|reflex) angles? (?-i:(\#(letter)))\b(?:,? (?:and|&) (?-i:(\#(letter)))\b)?"#)
                ?? take(lead + #"(?-i:(\#(letter)))(?:,? and (?-i:(\#(letter))))? (?:is|are|lies?)(?: both| each)? in the (first|second|third|fourth|1st|2nd|3rd|4th) quadrant"#) {
            guard let (low, high) = kinds[found[3].lowercased()] else { return nil }
            let names = Array(found[1...2]) + found.dropFirst(4)
            for name in names where !name.isEmpty { set(name, low, high, ["acute", "obtuse", "reflex"].contains(found[3].lowercased()) ? "\(name) is \(found[3].lowercased())" : "\(name) is in the \(found[3].lowercased()) quadrant") }
        }
        // "and cos θ < 0", "where tan θ is negative": the quadrant, told by a sign.
        var signs: [Sign] = []
        while let found = take(lead + #"(?<![=+*/-])(?<![=+*/-] )(sin|cos|tan)\s?\(?(?-i:(\#(letter)))\)?\s?(?:(<|>)\s?0(?![.\d])|is (positive|negative)\b)"#) {
            guard let function = MathFunction(rawValue: found[1].lowercased()) else { return .refused }
            let isMore = found[3] == ">" || found[4].lowercased() == "positive"
            signs.append(Sign(function: function, letter: found[2], isMore: isMore, words: "\(found[1].lowercased()) \(found[2]) is \(isMore ? "positive" : "negative")"))
        }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        var (words, maths) = WordedTrig.split(question.text)
        // (An answer asked for as a fraction, from sin x = 0.6: that's 3/5 from the start.)
        if question.wantsExact || words.contains(where: { ["fraction", "fractions", "surd", "surds", "simplest"].contains($0) }) {
            words.removeAll { $0 == "fractions" }
            maths = maths.map { item in
                var item = item
                while let found = item.range(of: #"(?<![\d.])\d+\.\d{1,6}(?![\d.])"#, options: .regularExpression) {
                    let parts = item[found].split(separator: ".")
                    item.replaceSubrange(found, with: "(\(parts[0])\(parts[1])/1\(String(repeating: "0", count: parts[1].count)))")
                }
                return item
            }
        }
        // The ratios given, and what's wanted from them.
        var givens: [(equation: Equation, text: String)] = []
        var wanted: [Expr] = []
        for item in maths {
            if item.contains("=") {
                let sides = item.components(separatedBy: "=")
                guard sides.count == 2, let left = Parser.expression(sides[0]), let right = Parser.expression(sides[1]) else { return nil }
                let equation = Equation(left: left, right: right)
                guard left.containsTrig || right.containsTrig, !equation.left.symbols.union(right.symbols).isEmpty else { return nil }
                givens.append((equation, item))
            } else if let expr = Parser.expression(item) {
                if case .symbol(let name) = expr, limits[name] != nil || maths.count > 2 { continue }
                guard expr.containsTrig, !expr.symbols.isEmpty else { return nil }
                wanted.append(expr)
            } else { return nil }
        }
        guard (1...2).contains(givens.count), (1...3).contains(wanted.count) else { return nil }
        // From here it is one of these questions: an answer, or nothing at all.
        // (Not "find tan x and hence solve …": that's a second question.)
        guard !isBroken, !question.isBroken, question.range == nil, question.kind == nil, !words.contains("solve"), words.allSatisfy({ WordedTrig.plain.contains($0) || Self.words.contains($0) }) else { return .refused }
        // ("Find the exact values of cos x", of one thing: both of them.)
        let wantsAll = words.contains("values") && (words.contains("possible") || wanted.count == 1 && givens.count == 1)
        let isDecimal = givens.contains { $0.text.contains(".") }
        let unit = question.unit ?? .degrees
        guard let problem = MathSettings.$angles.withValue(unit, operation: { solve(givens.map(\.equation), wanted, limits, signs, wantsAll, isDecimal, question.rounding) }) else { return .refused }
        return .answer(problem)
    }

    private static func solve(_ givens: [Equation], _ wanted: [Expr], _ limits: [String: Limits], _ signs: [Sign], _ wantsAll: Bool, _ isDecimal: Bool, _ rounding: AnswerRounding?) -> Problem? {
        struct Known { var function: MathFunction; var angle: Expr; var value: Expr; var mix: Mix; var pairs: [Pair]; var limits: Limits? }
        var steps: [Step] = []
        var known: [Known] = []
        for equation in givens {
            var basics: [TrigEquations.Basic] = []
            let letters = equation.left.symbols.union(equation.right.symbols)
            if letters.count == 1, let x = letters.first, let plan = TrigEquations.plan(for: equation, x) {
                basics = plan.basics
                steps += plan.steps
            } else if case .function(let function, let angle) = equation.left, equation.right.symbols.isEmpty, [.sin, .cos, .tan].contains(function) {
                basics = [TrigEquations.Basic(function: function, angle: angle, value: TrigEquations.tidied(equation.right))]
            }
            guard basics.count == 1, let basic = basics.first, let mix = mix(basic.angle), !mix.letters.isEmpty else { return nil }
            guard let first = principal(basic.function, basic.value) else { return nil }
            var pairs = [first]
            func negative(_ expr: Expr) -> Expr { TrigValues.tidy(-expr) }
            switch basic.function {
            case .sin: pairs.append(Pair(s: first.s, c: negative(first.c)))
            case .cos: pairs.append(Pair(s: negative(first.s), c: first.c))
            default: pairs.append(Pair(s: negative(first.s), c: negative(first.c)))
            }
            // The ones that can be, with the letter where it's said to be.
            var limit: Limits?
            if mix.letters.count == 1, let (name, amount) = mix.letters.first, let said = limits[name] {
                limit = said
                let ends = [said.low * amount.double + mix.degrees.double, said.high * amount.double + mix.degrees.double].sorted()
                pairs = pairs.filter { pair in (-6...6).contains { let at = pair.degrees + 360 * Double($0); return at > ends[0] + 1e-9 && at < ends[1] - 1e-9 } }
            }
            for sign in signs where mix.letters.keys.contains(sign.letter) {
                // (About the angle itself, not about half or twice it.)
                guard mix.letters.count == 1, mix.letters[sign.letter] == Rational(1), mix.degrees.isZero else { return nil }
                pairs = pairs.filter { pair in
                    guard let s = pair.s.evaluate(), let c = pair.c.evaluate() else { return false }
                    let value = sign.function == .sin ? s : (sign.function == .cos ? c : s * c)
                    return sign.isMore ? value > 1e-9 : value < -1e-9
                }
            }
            guard !pairs.isEmpty else { return nil }
            known.append(Known(function: basic.function, angle: basic.angle, value: basic.value, mix: mix, pairs: pairs, limits: limit))
        }
        guard signs.allSatisfy({ sign in known.contains { $0.mix.letters.keys.contains(sign.letter) } }) else { return nil }
        let combinations: [[Pair]] = known.count == 1 ? known[0].pairs.map { [$0] } : known[0].pairs.flatMap { a in known[1].pairs.map { [a, $0] } }

        /// One move of the working: the rule it uses, or a title and a reason of its own.
        struct Work { var rule: String?; var title: String?; var why: String?; var line: MathLine }
        func named(_ mix: Mix) -> String {
            let sign = MathSettings.angles == .degrees ? "°" : "", letters = Format.text(Simplify.add(mix.letters.sorted { $0.key < $1.key }.map { .multiply([.number(.exact($0.value)), .symbol($0.key)]) }))
            guard !mix.degrees.isZero else { return letters }
            let size = mix.degrees.numerator < 0 ? mix.degrees.negated : mix.degrees
            let number = (MathSettings.angles == .degrees ? Format.text(.number(.exact(size))) : Format.text(Simplify.run(.multiply([.number(.exact(size)), .fraction(1, 180), .pi])))) + sign
            if letters.hasPrefix("−"), mix.degrees.numerator > 0, mix.letters.count == 1 { return "\(number) − \(letters.dropFirst())" }
            return "\(letters) \(mix.degrees.numerator < 0 ? "−" : "+") \(number)"
        }
        /// A wanted expression with every ratio in it worked out.
        func value(_ expr: Expr, _ pairs: [Pair], _ lines: inout [Work]) -> Expr? {
            switch expr {
            case .number, .constant: return expr
            case .symbol: return nil
            case .add(let parts):
                var done: [Expr] = []
                for part in parts { guard let one = value(part, pairs, &lines) else { return nil }; done.append(one) }
                return .add(done)
            case .multiply(let parts):
                var done: [Expr] = []
                for part in parts { guard let one = value(part, pairs, &lines) else { return nil }; done.append(one) }
                return .multiply(done)
            case .power(let base, let exponent):
                guard exponent.symbols.isEmpty, let under = value(base, pairs, &lines) else { return nil }
                return .power(under, exponent)
            case .function(let function, let inside):
                guard function.takesAngle, let mix = mix(inside) else { return nil }
                guard let (counts, degrees) = made(mix, from: known.map(\.mix)) else {
                    // Half an angle: cos 2A given, sin A wanted.
                    guard known.count == 1, let doubled = known[0].mix.letters.first, mix.letters.count == 1, mix.degrees.isZero, known[0].mix.degrees.isZero,
                          let half = mix.letters[doubled.key], half * Rational(2) == doubled.value, let limit = known[0].limits else { return nil }
                    let c = pairs[0].c, angle = pairs[0].degrees / 2
                    let ends = [limit.low * half.double, limit.high * half.double].sorted()
                    let fits = [angle, angle + 180, angle - 180, angle + 360].filter { $0 > ends[0] + 1e-9 && $0 < ends[1] - 1e-9 }
                    guard fits.count == 1 else { return nil }
                    let s2 = root((.one - c) / .two), c2 = root((.one + c) / .two)
                    let pair = Pair(s: sin(fits[0] * .pi / 180) < 0 ? TrigValues.tidy(-s2) : s2, c: cos(fits[0] * .pi / 180) < 0 ? TrigValues.tidy(-c2) : c2)
                    guard let found = pair.value(function) else { return nil }
                    let A = Format.text(inside), whole = Format.text(known[0].angle)
                    lines.append(Work(rule: "cos \(whole) = 2 cos²\(isPlain(inside) ? A : "(\(A))") − 1 and cos \(whole) = 1 − 2 sin²\(isPlain(inside) ? A : "(\(A))")", line: MathLine(expr, found)))
                    return found
                }
                var parts: [(pair: Pair, angle: Expr)] = []
                for (index, count) in counts.enumerated() where count != 0 { parts.append((pairs[index].times(count), Simplify.expand(.multiply([.integer(count), known[index].angle])))) }
                if !degrees.isZero { guard let more = Pair.known(degrees) else { return nil }; parts.append((more, .symbol(MathSettings.angles == .degrees ? "\(Format.text(.number(.exact(degrees))))°" : Format.text(Simplify.run(.multiply([.number(.exact(degrees)), .fraction(1, 180), .pi])))))) }
                guard var pair = parts.first?.pair else { return nil }
                for part in parts.dropFirst() { pair = pair.plus(part.pair) }
                guard let found = pair.value(function) else { return nil }
                // The rule used, with the numbers in it.
                let nonzero = counts.filter { $0 != 0 }
                if parts.count == 1, nonzero.count == 1 {
                    let index = counts.firstIndex { $0 != 0 }!, one = pairs[index], n = nonzero[0], A = known[index].angle
                    if n == 1 {
                        if function != known[index].function { lines.append(Work(line: MathLine(expr, found))) }
                    } else if n == 2 {
                        let t = one.value(.tan)
                        if function == .tan, let t, known[index].function != .tan { lines.append(Work(title: "Work out \(Format.text(.function(.tan, A)))", why: "Tan is sin divided by cos.", line: MathLine(.function(.tan, A), t))) }
                        switch function {
                        case .sin: lines.append(Work(rule: "sin 2A = 2 sin A cos A", line: MathLine(expr, .multiply([.two, one.s, one.c]), found)))
                        case .cos where known[index].function == .sin: lines.append(Work(rule: "cos 2A = 1 − 2 sin²A", line: MathLine(expr, .add([.one, .multiply([.integer(-2), .power(one.s, .two)])]), found)))
                        case .cos: lines.append(Work(rule: "cos 2A = 2 cos²A − 1", line: MathLine(expr, .add([.multiply([.two, .power(one.c, .two)]), .minusOne]), found)))
                        case .tan where t != nil: lines.append(Work(rule: "tan 2A = 2 tan A/(1 − tan²A)", line: MathLine(expr, .multiply([.two, t!]) / (.one - .power(t!, .two)), found)))
                        default: lines.append(Work(rule: "the double angle rules", line: MathLine(expr, found)))
                        }
                    } else if n == 4, function == .cos, known[index].function != .tan {
                        // cos 4A: twice 2A.
                        let twice = one.times(2).c, name = Expr.function(.cos, Simplify.expand(.multiply([.two, A]))), isSine = known[index].function == .sin
                        lines.append(Work(title: "Work out \(Format.text(name)) first", why: isSine ? "Use cos 2A = 1 − 2 sin²A." : "Use cos 2A = 2 cos²A − 1.",
                                          line: MathLine(name, isSine ? .add([.one, .multiply([.integer(-2), .power(one.s, .two)])]) : .add([.multiply([.two, .power(one.c, .two)]), .minusOne]), twice)))
                        lines.append(Work(title: "Double the angle again", why: "Use cos 2A = 2 cos²A − 1, with A as \(Format.text(Simplify.expand(.multiply([.two, A])))) this time.", line: MathLine(expr, .add([.multiply([.two, .power(twice, .two)]), .minusOne]), found)))
                    } else { lines.append(Work(rule: "the rules for adding angles", line: MathLine(expr, found))) }
                } else if parts.count == 2 {
                    let a = parts[0].pair, isMinus: Bool = if case .multiply(let factors) = parts[1].angle, factors.first?.number?.isNegative == true { true } else { parts[1].angle.number?.isNegative == true || degrees.numerator < 0 && counts.filter { $0 != 0 }.count == 1 }
                    let b = isMinus ? parts[1].pair.times(-1) : parts[1].pair
                    let sign = isMinus ? "−" : "+", other = isMinus ? "+" : "−"
                    // cos(180° − θ): the same size as cos θ, or as sin θ after an odd number of right angles.
                    if let index = counts.firstIndex(where: { $0 != 0 }), counts.filter({ $0 != 0 }).count == 1, abs(counts[index]) == 1, [.sin, .cos].contains(function), let quarters = degrees * (Rational.make(1, 90) ?? Rational(1)), quarters.isInteger {
                        let own: MathFunction = quarters.numerator % 2 == 0 ? function : (function == .sin ? .cos : .sin), like = Expr.function(own, known[index].angle)
                        if let size = pairs[index].value(own), let one = size.evaluate(), let two = found.evaluate(), abs(abs(one) - abs(two)) < 1e-9 {
                            let graph = function == .sin ? "sine" : "cosine"
                            lines.append(Work(title: "Use the symmetry of the \(own == function ? graph : "sine and cosine") graph\(own == function ? "" : "s")",
                                              why: "\(function.rawValue)(\(named(mix))) is the same size as \(Format.text(like)). Sketch the \(graph) graph to see whether the sign changes.",
                                              line: MathLine(expr, one * two < 0 ? .multiply([.minusOne, like]) : like, found)))
                            return found
                        }
                    }
                    // θ from θ + 45°: it's that angle with 45° taken away.
                    if let index = counts.firstIndex(where: { $0 != 0 }), counts.filter({ $0 != 0 }).count == 1, counts[index] == 1, !known[index].mix.degrees.isZero, !degrees.isZero {
                        var back = Mix(); back.degrees = degrees
                        let size = named(back).dropFirst(2)
                        lines.append(Work(title: "Write \(named(mix)) using \(named(known[index].mix))", why: "Then it's two angles you know about, with a rule for putting them together.", line: MathLine(.symbol(named(mix)), .symbol("(\(named(known[index].mix))) \(size)"))))
                    }
                    if function == .tan {
                        for (index, count) in counts.enumerated() where abs(count) == 1 && known[index].function != .tan {
                            if let t = pairs[index].value(.tan) { lines.append(Work(title: "Work out \(Format.text(.function(.tan, known[index].angle)))", why: "Tan is sin divided by cos.", line: MathLine(.function(.tan, known[index].angle), t))) }
                        }
                    }
                    switch function {
                    case .sin: lines.append(Work(rule: "sin(P \(sign) Q) = sin P cos Q \(sign) cos P sin Q", line: MathLine(expr, .add([.multiply([a.s, b.c]), .multiply((isMinus ? [.minusOne] : []) + [a.c, b.s])]), found)))
                    case .cos: lines.append(Work(rule: "cos(P \(sign) Q) = cos P cos Q \(other) sin P sin Q", line: MathLine(expr, .add([.multiply([a.c, b.c]), .multiply((isMinus ? [] : [.minusOne]) + [a.s, b.s])]), found)))
                    case .tan:
                        guard let ta = a.value(.tan), let tb = b.value(.tan) else { lines.append(Work(rule: "the rules for two angles", line: MathLine(expr, found))); break }
                        lines.append(Work(rule: "tan(P \(sign) Q) = (tan P \(sign) tan Q)/(1 \(other) tan P tan Q)", line: MathLine(expr, .add([ta, .multiply((isMinus ? [.minusOne] : []) + [tb])]) / .add([.one, .multiply((isMinus ? [] : [.minusOne]) + [ta, tb])]), found)))
                    default: lines.append(Work(rule: "the rules for two angles", line: MathLine(expr, found)))
                    }
                } else { lines.append(Work(rule: "the rules for adding angles", line: MathLine(expr, found))) }
                return found
            }
        }

        // The other ratios of the angles given, where they're needed.
        func needsOther(_ index: Int) -> Bool {
            wanted.contains { expr in
                TrigValues.functions(in: expr).contains { part in
                    guard case .function(let function, let inside) = part, let mix = mix(inside) else { return true }
                    guard let (counts, degrees) = made(mix, from: known.map(\.mix)) else { return false }
                    guard counts[index] != 0 else { return false }
                    if function == known[index].function, abs(counts[index]) == 1, degrees.isZero, counts.filter({ $0 != 0 }).count == 1 { return false }
                    // (tan 2A from tan A, and cos 2A from either, straight off.)
                    if known.allSatisfy({ $0.function == .tan }), function == .tan { return false }
                    if function == .cos, [2, 4].contains(counts[index]), degrees.isZero, known[index].function != .tan, counts.filter({ $0 != 0 }).count == 1 { return false }
                    // (cos(180° − θ) from cos θ, by the symmetry.)
                    if abs(counts[index]) == 1, counts.filter({ $0 != 0 }).count == 1, let quarters = degrees * (Rational.make(1, 90) ?? Rational(1)), quarters.isInteger, [.sin, .cos].contains(function),
                       (quarters.numerator % 2 == 0) == (function == known[index].function), known[index].function != .tan { return false }
                    if [.sec, .csc, .cot].contains(function), abs(counts[index]) == 1, known[index].function == (function == .sec ? .cos : (function == .csc ? .sin : .tan)) { return false }
                    return true
                }
            }
        }
        for (index, one) in known.enumerated() where needsOther(index) {
            let pair = one.pairs[0], other: MathFunction = one.function == .cos ? .sin : .cos
            let isKnown = one.pairs.count == 1
            let found = other == .sin ? pair.s : pair.c, size = found.evaluate() ?? 0
            let square = TrigValues.tidy(.power(found, .two))
            let told = one.limits?.words ?? signs.first { one.mix.letters.keys.contains($0.letter) }?.words
                let isSame = told.map { $0.hasPrefix(Format.text(.function(other, one.angle)) + " is") } ?? false
                let why = told.map { isSame ? " \($0)." : " \($0), so \(Format.text(.function(other, one.angle))) is \(size < 0 ? "negative" : "positive")." } ?? ""
            var lines: [MathLine] = [], more: Step?
            // (cos θ is all that's wanted, or its double: sin θ can wait.)
            let isCosine = wanted.allSatisfy { TrigValues.functions(in: $0).allSatisfy { part in
                guard case .function(let function, let inside) = part, known.count == 1, function == .cos || function == .sec else { return false }
                return Simplify.expand(inside) == Simplify.expand(one.angle) || function == .cos && Simplify.expand(inside) == Simplify.expand(.multiply([.two, one.angle]))
            } }
            if one.function == .tan {
                lines.append(MathLine(.power(.function(.sec, one.angle), .two), .add([.one, .power(one.value, .two)]), TrigValues.tidy(.one / square)))
                lines.append(MathLine(.power(.function(.cos, one.angle), .two), square))
            } else {
                lines.append(MathLine(.power(.function(other, one.angle), .two), .add([.one, .multiply([.minusOne, .power(one.value, .two)])]), square))
            }
            if isKnown {
                lines.append(MathLine(.function(other, one.angle), found))
                if one.function == .tan, !isCosine {
                    let sine = Expr.function(.sin, one.angle), tangent = Expr.function(.tan, one.angle), cosine = Expr.function(.cos, one.angle)
                    more = Step("Find \(Format.text(sine))", "Tan is sin divided by cos, so \(Format.text(sine)) = \(Format.text(tangent)) × \(Format.text(cosine)).", [MathLine(sine, .multiply([tangent, cosine]), pair.s)])
                }
            }
            func squared(_ function: MathFunction) -> String { Format.text(.power(.function(function, one.angle), .two)) }
            steps.append(Step("Find \(Format.text(.function(other, one.angle)))", (one.function == .tan ? "Use 1 + \(squared(.tan)) = \(squared(.sec)). \(Format.text(.function(.cos, one.angle))) is 1 divided by \(Format.text(.function(.sec, one.angle)))." : "Use \(squared(.sin)) + \(squared(.cos)) = 1.") + (isKnown ? why : ""), lines))
            if let more { steps.append(more) }
        }

        var answers: [MathLine] = []
        var close: [String] = []
        for expr in wanted {
            var values: [Expr] = []
            var working: [Work] = []
            for pairs in combinations {
                var lines: [Work] = []
                guard let raw = value(expr, pairs, &lines) else { return nil }
                let found = TrigValues.tidy(Simplify.expand(raw))
                guard let double = found.evaluate(), double.isFinite else { return nil }
                if !values.contains(where: { abs(($0.evaluate() ?? 0) - double) < 1e-10 }) { values.append(found) }
                if working.isEmpty { working = lines }
            }
            // (Which sign it has can't be told: no answer rather than half of one.)
            guard values.count == 1 || (wantsAll && values.count == 2) else { return nil }
            let isWhole: Bool = if case .function = expr { true } else { false }
            /// The cosine where the sine was given, or the other way round: its square has just been found.
            func isOther(_ part: Expr?) -> Bool {
                guard case .function(let function, let inside)? = part else { return false }
                return known.contains { $0.angle == inside && ($0.function == .sin && function == .cos || $0.function == .cos && function == .sin) }
            }
            for work in working {
                steps.append(Step(work.title ?? (work.rule == nil ? "Work out \(work.line.parts.first.map(Format.text) ?? "")" : "Put the values in"), work.why ?? work.rule.map { "Use \($0)." } ?? (values.count == 2 && isOther(work.line.parts.first) ? "Take the square root. It can be positive or negative." : reason(work.line.parts.first ?? expr)), [work.line]))
            }
            if !isWhole || working.isEmpty { steps.append(Step("Work it out", isWhole ? reason(expr) : "", values.map { MathLine(expr, $0) })) }
            for found in values {
                let double = found.evaluate() ?? 0
                if let rounding { answers.append(MathLine(expr, .symbol(rounding.text(double)))); continue }
                if isDecimal { answers.append(MathLine(expr, .number(.real((double * 1e10).rounded() / 1e10)))); continue }
                // (Something with roots inside roots is given as a decimal.)
                if Format.text(found).filter({ $0 == "√" }).count > 3 { answers.append(MathLine(expr, .number(.real(double)))); continue }
                answers.append(MathLine(expr, found))
                if found.number?.rational?.isInteger != true { close.append(Format.decimal((double * 1e6).rounded() / 1e6)) }
            }
        }
        if let squaring = squaring(givens, wanted, answers) { steps = squaring }
        var problem = Problem(kind: .worded(question: "", answers: answers), text: "", usesDecimals: isDecimal, angles: MathSettings.angles)
        problem.lead = steps
        problem.isTogether = wanted.count > 1
        problem.approximation = close.isEmpty ? nil : "≈ " + close.joined(separator: ", ")
        return problem
    }

    /// sin θ + cos θ = 7/5 given and sin 2θ wanted: both sides squared.
    private static func squaring(_ givens: [Equation], _ wanted: [Expr], _ answers: [MathLine]) -> [Step]? {
        guard givens.count == 1, wanted.count == 1, answers.count == 1, case .function(.sin, let double) = wanted[0], let wave = TrigForms.wave(of: givens[0].left - givens[0].right), !wave.a.isZero, !wave.b.isZero,
              let a = wave.a.evaluate(), let b = wave.b.evaluate(), abs(abs(a) - 1) < 1e-12, abs(abs(b) - 1) < 1e-12, Simplify.expand(double) == Simplify.expand(.multiply([.two, wave.angle])) else { return nil }
        let square = TrigValues.tidy(.power(wave.k, .two)), adds = a * b > 0, found = TrigValues.tidy(adds ? square - .one : .one - square)
        guard let one = found.evaluate(), let answer = answers[0].parts.last?.evaluate(), abs(one - answer) < 1e-9 else { return nil }
        let s = Format.text(.function(.sin, wave.angle)), c = Format.text(.function(.cos, wave.angle))
        let sum = Simplify.add([.multiply([wave.a, .function(.sin, wave.angle)]), .multiply([wave.b, .function(.cos, wave.angle)])])
        return [Step("Square both sides", "\(Format.text(.power(.function(.sin, wave.angle), .two))) + \(Format.text(.power(.function(.cos, wave.angle), .two))) = 1, and 2 \(s) \(c) = \(Format.text(wanted[0])).", [MathLine(.power(sum, .two), .add([.one, .multiply([adds ? .one : .minusOne, wanted[0]])])), MathLine(.add([.one, .multiply([adds ? .one : .minusOne, wanted[0]])]), square)]),
                Step("Get \(Format.text(wanted[0])) on its own", "Move the 1 to the other side.", [MathLine(wanted[0], found)])]
    }

    // MARK: A ratio given as a letter

    /// "Given that sin 20° = p, find cos 20° in terms of p", "tan θ = t. Express sin 2θ in terms of t".
    private static func lettered(_ input: String) -> WordedTrig.Reading? {
        guard let told = WordedTrig.groups(#"\b(sin|cos|tan)\s?\(?\s?(\#(WordedTrig.size)|(?-i:[θαβxyA-D]))\s?\)?\s?=\s?(?-i:([a-z]))\b(?!\s?[(\d+*/^-])"#, in: input), told.parts[2] != told.parts[3] else { return nil }
        let name = told.parts[3]
        var text = input
        text.replaceSubrange(told.range, with: " , ")
        guard let asked = WordedTrig.groups(#",?\s*(?:giving (?:your |each )?answers? )?\bin terms of (?-i:\#(name))\b"#, in: text) else { return nil }
        text.replaceSubrange(asked.range, with: " , ")
        var isAcute = false
        if let acute = WordedTrig.groups(#"(?:(?:,|and|where|with)\s+)*(?-i:\#(WordedTrig.letter)) is (?:an )?acute(?: angle)?|\bacute angle\b"#, in: text) { text.replaceSubrange(acute.range, with: " , "); isAcute = true }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        let (words, maths) = WordedTrig.split(question.text)
        let extra: Set<String> = ["express", "write", "expression", "expressions"]
        guard maths.count == 1, !question.isBroken, question.range == nil, question.kind == nil, question.rounding == nil, words.allSatisfy({ WordedTrig.plain.contains($0) || extra.contains($0) }),
              let wanted = Parser.expression(maths[0]), wanted.containsTrig, let function = MathFunction(rawValue: told.parts[1].lowercased()) else { return .refused }
        let unit = question.unit ?? .degrees
        return MathSettings.$angles.withValue(unit) {
            let inside: Expr
            if let number = WordedTrig.angle(told.parts[2]) { inside = number.value } else if let letter = Parser.expression(told.parts[2]) { inside = letter } else { return .refused }
            let P = Expr.symbol(name), turn = unit == .degrees ? 1.0 : 180 / Double.pi
            func pair(_ sign: Expr) -> Pair {
                switch function {
                case .sin: return Pair(s: P, c: .multiply([sign, .power(.one - .power(P, .two), .half)]))
                case .cos: return Pair(s: .multiply([sign, .power(.one - .power(P, .two), .half)]), c: P)
                default: let c = Expr.multiply([sign, .power(.one + .power(P, .two), .fraction(-1, 2))]); return Pair(s: P * c, c: c, isFromTan: true)
                }
            }
            func value(_ expr: Expr, _ own: Pair) -> Expr? {
                switch expr {
                case .number: return expr
                case .constant, .symbol: return nil
                case .add(let parts): let done = parts.compactMap { value($0, own) }; return done.count == parts.count ? .add(done) : nil
                case .multiply(let parts): let done = parts.compactMap { value($0, own) }; return done.count == parts.count ? .multiply(done) : nil
                case .power(let base, let exponent): return value(base, own).map { .power($0, exponent) }
                case .function(let function, let angle):
                    // So many of the angle given, and a number of right angles.
                    for n in [1, -1, 2, -2, 3] {
                        let rest = Simplify.expand(angle - .multiply([.integer(n), inside]))
                        guard rest.symbols.isEmpty, let size = rest.evaluate(), case let degrees = size * turn, abs((degrees / 30).rounded() * 30 - degrees) < 1e-9 || abs((degrees / 45).rounded() * 45 - degrees) < 1e-9,
                              let more = Pair.known(Rational(Int(degrees.rounded()))) else { continue }
                        // (Tan from tan, by its own rule: the roots never come into it.)
                        if function == .tan, own.isFromTan, n > 0, n < 3, abs(more.c.evaluate() ?? 0) > 1e-9 {
                            let one = n == 1 ? P : .multiply([.two, P]) / (.one - .power(P, .two))
                            guard let extra = more.value(.tan) else { return nil }
                            if extra.isZero { return one }
                            if n == 1 { return (P + extra) / (.one - Simplify.run(P * extra)) }
                        }
                        return own.times(n).plus(more).value(function)
                    }
                    return nil
                }
            }
            var found: [Expr] = []
            // (An angle that's a number has the sign it has; a letter's is only known if it's acute.)
            let signs: [Expr]
            if let size = inside.evaluate() {
                let other = function == .cos ? Expr.apply(.sin, size) : Expr.apply(.cos, size)
                signs = [other < 0 ? .minusOne : .one]
            } else { signs = isAcute ? [.one] : [.one, .minusOne] }
            for sign in signs {
                guard let raw = value(wanted, pair(sign)) else { return .refused }
                let done = Simplify.run(Simplify.expand(raw))
                if !found.contains(where: { TrigForms.isSame($0, done, at: name) }) { found.append(done) }
            }
            guard found.count == 1, let answer = found.first, Format.text(answer).count < 40 else { return .refused }
            // The answer tried with a real angle.
            for trial in inside.symbols.isEmpty ? [inside.evaluate() ?? 0] : [0.4 / (turn == 1 ? .pi / 180 : 1), 0.7 / (turn == 1 ? .pi / 180 : 1)] {
                let p = Expr.apply(function, trial), letter = inside.symbols.first ?? ""
                guard let one = answer.evaluate([name: p]), let two = wanted.evaluate([letter: trial]), abs(one - two) < 1e-9 * max(1, abs(two)) else { return .refused }
            }
            let own = pair(signs[0]), other: MathFunction = function == .cos ? .sin : .cos
            var problem = Problem(kind: .worded(question: "", answers: [MathLine(wanted, answer)]), text: "", usesDecimals: false, angles: unit)
            problem.lead = [Step("Find \(Format.text(.function(other, inside)))", function == .tan ? "Use 1 + tan²A = sec²A." : "Use sin²A + cos²A = 1.", [MathLine(.power(.function(other, inside), .two), Simplify.run(.power(other == .sin ? own.s : own.c, .two)))]),
                            Step("Write what's asked for with these", "Use the symmetry of the graphs and the rules for two angles.", [MathLine(wanted, answer)])]
            return .answer(problem)
        }
    }

    private static func isPlain(_ expr: Expr) -> Bool { if case .symbol = expr { true } else { false } }

    private static func reason(_ expr: Expr) -> String {
        guard case .function(let function, _) = expr else { return "" }
        return switch function {
        case .tan: "Tan is sin divided by cos."
        case .sec: "Sec is 1 divided by cos."
        case .csc: "Cosec is 1 divided by sin."
        case .cot: "Cot is 1 divided by tan, so it's cos divided by sin."
        default: ""
        }
    }
}
