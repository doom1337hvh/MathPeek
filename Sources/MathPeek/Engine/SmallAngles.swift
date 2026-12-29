import Foundation

/// The small-angle approximations, sin θ ≈ θ, tan θ ≈ θ and cos θ ≈ 1 − θ²/2: an estimate of any sum of sines, cosines and tangents
/// of small angles, how far off it is, and what an expression in a small θ comes to nearly.
enum SmallAngles {
    private static let words: Set<String> = [
        "small", "small-angle", "approximation", "approximations", "approximate", "approximately", "approximated", "estimate", "estimates", "estimated", "estimation", "can", "be", "limit", "lim", "constants", "constant", "sufficiently", "very",
        "written", "expression", "radians", "degrees", "measured", "approx", "standard", "show", "shown", "that", "her", "his", "their", "uses", "used", "make", "makes", "actual", "true", "terms", "term", "up", "including", "far", "ignoring", "ignored",
        "neglecting", "neglected", "higher", "powers", "power", "may", "should", "expand", "express", "write", "series", "gives", "comes", "it's", "ascending", "calculator", "first", "result", "found", "determined", "formula", "formulae", "suitable", "without", "simplify", "about",
    ]

    /// The approximations for a hint. (The cosine's is in words: a sentence with a number in it that's in the answer is left out.)
    private static let usual = "For small angles in radians, sin θ ≈ θ and tan θ ≈ θ. For cos θ, take half of θ squared away from one."

    /// What's asked about an estimate.
    private enum Ask { case estimate, error, percentage }

    static func read(_ input: String) -> WordedTrig.Reading? {
        // "The error when θ is used to approximate sin θ" is about these as well, with no word of small angles.
        let isSaid = WordedTrig.has(#"\bsmall\b|\bsmall-angle\b|≈|\blimit\b|\blim\b|\btends? to\b|→"#, input)
        guard WordedTrig.has(#"sin|cos|tan"#, input), isSaid || WordedTrig.has(#"\berror\b[^.;?]*\b(?:approximat|estimat|replac|used|using)"#, input) else { return nil }
        let letter = WordedTrig.letter
        var text = input
        func take(_ pattern: String, with: String = " ") -> [String]? {
            guard let (range, parts) = WordedTrig.groups(pattern, in: text) else { return nil }
            text.replaceSubrange(range, with: with)
            return parts
        }
        // The approximations themselves, given to be used, and what they're for.
        let one = #"(?-i:(\#(letter)))"#
        func whole(_ n: Int) -> String { #"(?:1\s?-\s?(?:\(?\\#(n)(?:²|\^2|\^\(2\))\)?\s?/\s?2|(?:½|\(?1/2\)?)\s?\\#(n)(?:²|\^2|\^\(2\)))|\\#(n))(?![\w²³^])"# }
        while take(#"(?:(?:using|use|given|that|the|approximations?|and|,|with)\s+)*(?<![\d+*/=)-] ?)\b(?:sin|cos|tan)\s?\(?\#(one)\)?\s?≈\s?\#(whole(1))"#) != nil {}
        while take(#"\b(?:(?:for|of) )(?:sin|cos|tan)(?: ?\(?\#(letter)\)?)?(?:(?:,| and) (?:sin|cos|tan)(?: ?\(?\#(letter)\)?)?)*(?= (?:to|and) (?:find|estimate|approximate|show|obtain|write))"#) != nil {}
        // "1 − θ²/2 is used to approximate cos θ", "using θ for sin θ", "replacing sin θ by θ"
        let sine = #"((?:sin|cos|tan)\s?\(?\#(one)\)?)"#
        let other = #"(?:the )?(?:(?:approximation|expression|value|formula) )?(?:1\s?-\s?(?:\(?\#(letter)(?:²|\^2|\^\(2\))\)?\s?/\s?2|(?:½|\(?1/2\)?)\s?\#(letter)(?:²|\^2|\^\(2\)))|(?-i:\#(letter)))"#
        while let found = take(#"\b(?:(?:using|taking|with|when|if|that|by) )*\#(other) (?:(?:is|as|being) )?(?:(?:used|taken) )?(?:to (?:approximate|estimate)|for|as (?:an? |the )?(?:approximation|estimate) (?:to|for|of)|instead of) \#(sine)"#, with: " ⟂ ") {
            text = text.replacingOccurrences(of: "⟂", with: "when is used to estimate \(found[1])")
        }
        while let found = take(#"\b(?:replacing|approximating|estimating|replaced|replace) \#(sine) (?:by|with|as|using) \#(other)"#, with: " ⟂ ") {
            text = text.replacingOccurrences(of: "⟂", with: "when is used to estimate \(found[1])")
        }
        let isNamed = text != input
        // "… for θ = 0.5": the angle, where the sum has a letter for it.
        var given: (letter: String, value: Expr)?
        if let found = WordedTrig.groups(#",?\s*\b(?:(?:for|when|where|if|at|with|by|and|putting|taking|setting|letting)\s+)+(?-i:(\#(letter)))\s?=\s?(\d+(?:\.\d+)?|π\s?/\s?\d+|\d+\s?/\s?\d+)(?: radians?| rad)?(?![\w.]*\w)"#, in: text), let value = Parser.expression(found.parts[2]) {
            given = (found.parts[1], value)
            text.replaceSubrange(found.range, with: " ")
        }
        let isLimit = take(#"\b(?:as\s+)?(\#(letter))\s?(?:tends to|approaches|→|->)\s?(?:0|zero)\b"#) != nil
        // How far to go: "ignoring terms in θ³ and higher powers", "up to the term in x²".
        var furthest: Int?
        let power = #"\#(letter)(?:²|³|⁴|\^\(?[2-5]\)?)"#
        func size(_ written: String) -> Int? { written.contains("²") || written.contains("2") ? 2 : (written.contains("³") || written.contains("3") ? 3 : (written.contains("⁴") || written.contains("4") ? 4 : nil)) }
        if let found = take(#"\(?,?\s*\b(?:(?:where|when|if|and|so that)\s+)?(?:(?:ignoring|neglecting|ignore|neglect)\s+)?(?:the )?(?:any |all )?(?:terms? (?:in|involving|of)|powers? of|terms? of order)?\s*(\#(power))\s*(?:,? (?:and|or) (?:any |all )?(?:higher|above|beyond)(?: powers| terms| order)*(?: of \#(letter)\b)?)(?:\s*(?:are|is|can be|may be|should be)\s*(?:small enough to be |to be )?(?:ignored|neglected))?\)?"#) {
            furthest = size(found[1]).map { $0 - 1 }
            if furthest == nil { return .refused }
        } else if let found = take(#",?\s*\b(?:as far as|up to(?: and including)?|to)\s+(?:the )?(?:terms? (?:in|of) )(\#(power))"#) { furthest = size(found[1]) }
        // (The three approximations are only good as far as θ².)
        if let furthest, furthest > 2 { return .refused }
        if furthest == nil, WordedTrig.has(#"\b(?:ignor|neglect)"#, text) { return .refused }

        // "Priya uses … to estimate cos 0.4. Find the percentage error in her estimate."
        var asks: [Ask] = []
        if let found = take(#"\b(?:find|calculate|work out|determine|what is|state|and)\s+(?:the )?(?:size of (?:the )?)?((?:percentage|percent|per cent|%|absolute|relative)\s)?errors?\b(?: (?:in|made(?: by)?|of|from|when|caused by|that (?:is|results)(?: from)?)\b(?: using)?(?: (?:this|the|his|her|their|your|its)(?: \w+)? (?:approximation|estimate|answer|value|result)s?)?)*"#, with: " . ") {
            if found[1].lowercased().hasPrefix("relative") { return .refused }
            asks = [found[1].isEmpty || found[1].lowercased().hasPrefix("abs") ? .error : .percentage]
        }
        if WordedTrig.has(#"\berrors?\b|\bdifference\b"#, text) { return asks.isEmpty && !WordedTrig.has(#"\bsmall[ -]angle|approximat"#, text) ? nil : .refused }
        // (Names of people say nothing.)
        text = text.replacingOccurrences(of: #"(?<![a-z] )(?-i:\b[A-Z][a-z]+) (?=(?:uses|used|makes|made|estimates|wants|needs|writes)\b)"#, with: " ", options: .regularExpression)
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeConditions(&question)
        // "Find the values of a, b and c": the letters of the form.
        if input.contains("≈"), let (range, _) = WordedTrig.groups(#"\b(?:find|state|determine|calculate|work out|where|write down) (?:the )?(?:values? of )?(?:the )?(?:constants? |integers? |numbers? )?(?-i:[a-zA-Z])(?:(?:, and | and |, )(?-i:[a-zA-Z]))+(?: are (?:constants|numbers|integers|rational numbers)(?: to be (?:found|determined))?)?(?=\W|$)"#, in: question.text) { question.text.replaceSubrange(range, with: " ") }
        let (words, maths) = WordedTrig.split(question.text)
        let isAboutThese = isLimit || isNamed || isSaid && text != input || isSaid && words.contains { $0.hasPrefix("small") || $0.hasPrefix("approx") }
        guard isAboutThese else { return nil }
        // (From here on the words say it's these approximations: an answer by them, or none.)
        guard words.allSatisfy({ WordedTrig.plain.contains($0) || self.words.contains($0) }), !question.isBroken || question.wantsPi && question.unit == .degrees || isMixedOfPi(question, input), question.range == nil, question.kind == nil else { return isLimit || WordedTrig.has(#"\bsmall\b|small-angle"#, input) ? .refused : nil }
        if asks.isEmpty || WordedTrig.has(#"(?:^|\. ?)\s*(?:hence )?(?:use|using|find|estimate|obtain|calculate|work out)\b[^.]*\b(?:sin|cos|tan)"#, question.text) && !WordedTrig.has(#"\bis used\b|\bare used\b"#, question.text) { asks.insert(.estimate, at: 0) }
        var wanted: Expr?, form: Expr?, claimed: Expr?, name: String?
        for item in maths where item != "," {
            var sides = item.components(separatedBy: "≈")
            if sides.count == 1, asks == [.estimate], WordedTrig.has(#"\bapprox"#, input) { sides = item.components(separatedBy: "=") }
            guard sides.count <= 2, !sides.contains(where: { $0.contains("=") }), let expr = Parser.expression(sides[0]) else { return .refused }
            if sides.count == 2 {
                guard let right = Parser.expression(sides[1]) else { return .refused }
                // ("≈ k, where k is a constant to be found")
                if case .symbol(let one) = right, !expr.symbols.contains(one) { name = one } else if right.symbols.count > 1 { form = right } else { claimed = right }
            }
            if case .symbol = expr { continue }
            if expr.containsTrig { guard wanted == nil else { return .refused }; wanted = expr } else if expr.symbols.count > 1, form == nil { form = expr } else { return .refused }
        }
        guard var wanted else { return nil }
        if let given {
            guard wanted.symbols == [given.letter] else { return .refused }
            wanted = wanted.substituting(given.letter, with: given.value)
        }
        let isDegrees = WordedTrig.has(#"\d\s?°|\bdegrees\b"#, input)
        return MathSettings.$angles.withValue(.radians) {
            if wanted.symbols.isEmpty { return form == nil && !isLimit && claimed == nil ? number(wanted, asks, isDegrees, question) : .refused }
            guard asks == [.estimate] else { return .refused }
            return expression(wanted, isDegrees, isLimit, furthest, form, claimed, name, question)
        }
    }

    /// (Degrees in the question and an answer in terms of π: two units, and no contradiction.)
    private static func isMixedOfPi(_ question: WordedTrig.Question, _ input: String) -> Bool { question.wantsPi && input.contains("°") && question.rounding == nil }

    // MARK: Numbers

    private static func number(_ wanted: Expr, _ asks: [Ask], _ isDegrees: Bool, _ question: WordedTrig.Question) -> WordedTrig.Reading? {
        var isSmall = true, changed: [MathLine] = [], lines: [MathLine] = [], truth: Double?
        func estimated(_ expr: Expr) -> Expr? {
            switch expr {
            case .number, .constant: return expr
            case .symbol: return nil
            case .add(let parts): let done = parts.compactMap(estimated); return done.count == parts.count ? .add(done) : nil
            case .multiply(let parts): let done = parts.compactMap(estimated); return done.count == parts.count ? .multiply(done) : nil
            case .power(let base, let exponent): return estimated(base).map { .power($0, exponent) }
            case .function(let function, let inside):
                guard function.takesAngle || function == .ln || function == .abs else { return nil }
                guard function.takesAngle else { return estimated(inside).map { .function(function, $0) } }
                var angle = inside
                if isDegrees {
                    angle = Simplify.run(.multiply([inside, .pi, .fraction(1, 180)]))
                    let line = MathLine(.symbol(Format.text(inside) + "°"), angle, suffix: "radians")
                    if !changed.contains(line) { changed.append(line) }
                }
                guard let size = angle.evaluate() else { return nil }
                if abs(size) > 0.6 { isSmall = false }
                let made: Expr
                switch function {
                case .sin, .tan: made = angle
                case .cos: made = .one - .multiply([.half, .power(angle, .two)])
                default: return nil
                }
                let line = MathLine(isDegrees ? .symbol("\(Format.functionName(function)) \(Format.text(inside))°") : expr, made, relation: "≈")
                if !lines.contains(line) { lines.append(line) }
                return made
            }
        }
        guard let put = estimated(wanted), isSmall, let value = put.evaluate(), value.isFinite else { return .refused }
        // The sum itself, for how far off the estimate is.
        truth = MathSettings.$angles.withValue(isDegrees ? .degrees : .radians) { wanted.evaluate() }
        guard let truth, abs(value - truth) < 0.1 * max(abs(truth), 0.05) else { return .refused }
        var steps: [Step] = []
        if !changed.isEmpty { steps.append(Step("Change \(changed.count == 1 ? "the angle" : "the angles") to radians", "The approximations only work in radians.", changed)) }
        steps.append(Step("Use the small-angle approximations", "For small angles in radians, sin θ ≈ θ, tan θ ≈ θ and cos θ ≈ 1 − θ²/2.", lines).hinted(nil, usual))
        let tidy = (value * 1e12).rounded() / 1e12, isAlone = asks == [.estimate]
        let exact = Simplify.expand(put), hasPi = Format.text(exact).contains("π")
        if question.wantsPi, !hasPi { return .refused }
        // (An estimate asked for in terms of π, or as a fraction, is that; otherwise it's a decimal.)
        let shown: Expr = question.wantsPi || question.wantsExact ? exact : .number(.real(tidy))
        if case .function = wanted {} else { steps.append(Step("Put them in", "Put each approximation in place of its sine, cosine or tangent.", [MathLine(wanted, put, shown, relation: "≈")])) }
        var answers: [MathLine] = [], close: String?
        func written(_ value: Double) -> Expr { question.rounding.map { .symbol($0.text(value)) } ?? .number(.real((value * 1e10).rounded() / 1e10)) }
        for ask in asks {
            switch ask {
            case .estimate:
                let line = question.wantsPi || question.wantsExact ? shown : (isAlone ? question.rounding.map { .symbol($0.text(value)) } ?? .number(.real(tidy)) : .number(.real(tidy)))
                answers.append(isAlone ? MathLine(line) : MathLine(.symbol("estimate"), line))
                if question.wantsPi { close = "≈ " + Format.decimal((value * 1e6).rounded() / 1e6) }
            case .error, .percentage:
                let error = abs(value - truth)
                steps.append(Step("Find the error", "Take the smaller of the estimate and the calculator's value from the bigger, with the calculator in \(isDegrees ? "degrees" : "radians").", [MathLine(.symbol("calculator's value"), .number(.real(truth)), relation: "≈"), MathLine(.symbol("error"), .number(.real(error)), relation: "≈")]))
                if ask == .percentage {
                    let percent = error / abs(truth) * 100
                    steps.append(Step("Make it a percentage", "Divide by the calculator's value and multiply by 100.", [MathLine(.symbol("error"), .number(.real(percent)), relation: "≈", suffix: "%")]))
                    answers.append(asks.count == 1 ? MathLine(written(percent), suffix: "%") : MathLine(.symbol("percentage error"), written(percent), suffix: "%"))
                } else { answers.append(asks.count == 1 ? MathLine(written(error)) : MathLine(.symbol("error"), written(error))) }
            }
        }
        return WordedTrig.told(answers, steps, close: close)
    }

    // MARK: An expression in a small angle

    private static func expression(_ wanted: Expr, _ isDegrees: Bool, _ isLimit: Bool, _ furthest: Int?, _ form: Expr?, _ claimed: Expr?, _ name: String?, _ question: WordedTrig.Question) -> WordedTrig.Reading? {
        guard wanted.symbols.count == 1, let x = wanted.symbols.first else { return .refused }
        var lines: [MathLine] = []
        func plain(_ expr: Expr) -> Expr? {
            switch expr {
            case .number, .constant, .symbol: return expr
            case .add(let parts): let done = parts.compactMap(plain); return done.count == parts.count ? .add(done) : nil
            case .multiply(let parts): let done = parts.compactMap(plain); return done.count == parts.count ? .multiply(done) : nil
            case .power(let base, let exponent): return plain(base).map { .power($0, exponent) }
            case .function(let function, let inside):
                guard let form = PolynomialForm(inside, in: x), form.degree == 1, form.coefficient(0).isZero else { return nil }
                // (θ degrees is πθ/180 radians.)
                let angle = isDegrees ? Simplify.run(.multiply([inside, .pi, .fraction(1, 180)])) : inside
                let made: Expr
                switch function {
                case .sin, .tan: made = angle
                case .cos: made = .one - .multiply([.half, .power(angle, .two)])
                default: return nil
                }
                let line = MathLine(isDegrees ? .symbol("\(Format.functionName(function)) \(Format.text(inside))°") : expr, made, relation: "≈")
                if !lines.contains(line) { lines.append(line) }
                return made
            }
        }
        guard let replaced = plain(wanted) else { return .refused }
        let (top, bottom) = Simplify.numeratorAndDenominator(Simplify.together(Simplify.expand(replaced)))
        guard let above = PolynomialForm(Simplify.expand(top), in: x), let below = PolynomialForm(Simplify.expand(bottom), in: x) else { return .refused }
        func lowest(_ form: PolynomialForm) -> Int { (0...max(form.degree, 0)).first { !form.coefficient($0).isZero } ?? 0 }
        let shared = min(lowest(above), lowest(below))
        func built(_ form: PolynomialForm, _ most: Int) -> Expr { Simplify.add((shared...max(most, shared)).map { Simplify.multiply([form.coefficient($0), Simplify.power(.symbol(x), .integer($0 - shared))]) }) }
        var answer: Expr, isCut = false
        if above.degree == shared, below.degree == shared { answer = TrigValues.tidy(above.coefficient(shared) / below.coefficient(shared)) }
        else if isLimit {
            guard lowest(below) <= lowest(above) else { return .refused }
            answer = lowest(above) > lowest(below) ? .zero : TrigValues.tidy(above.coefficient(shared) / below.coefficient(shared))
        } else if below.degree == shared {
            // (Three terms are as far as the approximations are good for.)
            let most = min(above.degree - shared, furthest ?? above.degree - shared)
            guard most <= 2 else { return .refused }
            isCut = most < above.degree - shared
            answer = Simplify.expand(built(above, shared + most) / below.coefficient(shared))
        } else { return .refused }
        // (What's above and what's below, each tidied, so that what cancels can be seen.)
        let (over, under) = Simplify.numeratorAndDenominator(replaced)
        let middle = under == .one ? Simplify.expand(replaced) : Simplify.expand(over) / Simplify.expand(under)
        // (Where it's only cos θ that's asked for, the approximation is the answer.)
        let isBare: Bool = if case .function(_, .symbol) = wanted { !isDegrees } else { false }
        let how = isBare ? "It's one of the three to know, for a small angle in radians. Think what the graph looks like close to zero." : isDegrees ? "They only work in radians, so change the angle first. Then sin θ ≈ θ and tan θ ≈ θ, and for cos θ take half of θ squared away from one." : usual
        var steps = [Step("Use the small-angle approximations", isDegrees ? "They only work in radians, and θ° is πθ/180 radians. Then sin θ ≈ θ, tan θ ≈ θ and cos θ ≈ 1 − θ²/2." : "For small angles in radians, sin θ ≈ θ, tan θ ≈ θ and cos θ ≈ 1 − θ²/2.", lines).hinted(nil, how)]
        if case .function = wanted, !isDegrees || lines.count == 1 {} else { steps.append(Step(answer.symbols.isEmpty ? "Put them in and cancel" : "Put them in", "Put each approximation in, then collect what's the same\(under == .one ? "" : " and cancel")." + (isCut ? " Leave out powers of \(x) above \(x)\(furthest == 1 ? "" : "²")." : ""), [MathLine(wanted, middle, answer, relation: "≈")])) }
        if let form {
            // a + bx + cx², matched up.
            let letters = form.symbols.subtracting([x]).sorted()
            guard let asked = PolynomialForm(form, in: x), let got = PolynomialForm(answer, in: x), got.degree <= asked.degree, letters.count == asked.coefficients.count else { return .refused }
            var answers: [MathLine] = []
            for power in 0...asked.degree {
                let one = asked.coefficient(power)
                guard case .symbol(let name) = one else { if one.isZero, got.coefficient(power).isZero { continue }; return .refused }
                answers.append(MathLine(.symbol(name), got.coefficient(power)))
            }
            steps.append(Step("Match it with \(Format.text(form))", "Compare the two a term at a time: what multiplies each power of \(x) has to be the same.", answers))
            return WordedTrig.told(answers, steps)
        }
        if let claimed, !TrigForms.isSame(claimed, answer) { return .refused }
        if name != nil, !answer.symbols.isEmpty { return .refused }
        let isWhole = answer.number?.rational?.isInteger == true, double = answer.evaluate()
        if let rounding = question.rounding, let double, !isWhole { answer = .symbol(rounding.text(double)) }
        return WordedTrig.told([name.map { MathLine(.symbol($0), answer) } ?? MathLine(answer)], steps, close: double.flatMap { isWhole || question.rounding != nil ? nil : "≈ " + Format.decimal(($0 * 1e4).rounded() / 1e4) })
    }
}
