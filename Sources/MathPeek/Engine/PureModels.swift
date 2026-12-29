import Foundation

/// Growth and decay given by a formula: "The value of a car, £V, after t years is V = 18000e^(−0.15t). Find its value after 4 years."
enum PureModels {
    private typealias Q = PureQuestion

    /// What the formula says, in words and letters.
    private struct Model {
        var amount: String, rule: Expr, time: String
        /// Words the amount is described by: value, car.
        var words: Set<String>
        /// "years", as the question says it; what goes round the amount: £, g, °C.
        var unit: String?, before = "", after = ""
        /// What the time is counted from: picked, introduced.
        var event: Set<String> = []
    }

    private static let units = "seconds?|minutes?|hours?|days?|weeks?|months?|years?"
    private static let filler: Set<String> = ["the", "of", "a", "an", "is", "in", "at", "its", "it", "and", "after", "by", "given", "modelled", "model", "formula", "equation", "using", "that", "with", "time", "this", "where", "are", "there", "will", "how", "many", "much", "can", "be", "for", "on", "from", "was", "has", "to"]

    static func problem(_ q: PureQuestion) -> Problem? {
        let all = q.sentences.joined(separator: " . ")
        guard all.contains("^"), all.contains("="), q.sentences.count <= 4, let model = model(q) else { return nil }
        let asks = q.sentences.filter { !$0.contains("=") || Q.groups("^" + PureQuestion.verb, in: $0) != nil }
        guard asks.count == 1, let ask = asks.first, ask == q.sentences.last else { return nil }
        return initial(ask, model, q) ?? value(ask, model, q) ?? time(ask, model, q)
    }

    /// The formula and what its letters are, with every word of what's given accounted for.
    private static func model(_ q: PureQuestion) -> Model? {
        // (All but what's asked.)
        guard q.sentences.count >= 2 else { return nil }
        var given = q.given.joined(separator: " , ")
        // The formula: a letter, =, and everything up to the next word.
        guard let m = Q.groups(#"(?<![A-Za-z])([A-Za-z]) ?= ?((?:[-+×÷/*^().\d ]|(?<![A-Za-z])[A-Za-z](?![A-Za-z])|e(?=\^))+)"#, in: given), let range = given.range(of: m[0]) else { return nil }
        let body = m[2].trimmingCharacters(in: CharacterSet(charactersIn: " ,."))
        guard let rule = q.exactMaths(body), rule.symbols.count == 1, let time = rule.symbols.first, time != m[1], !rule.containsTrig, isRaised(rule, time) else { return nil }
        given.replaceSubrange(range, with: " ¤ ")
        guard Q.groups(#"[=<>≤≥]"#, in: given.replacingOccurrences(of: time + #" ?≥ ?0"#, with: "", options: .regularExpression)) == nil else { return nil }
        given = given.replacingOccurrences(of: time + #" ?≥ ?0"#, with: "", options: .regularExpression)
        var model = Model(amount: m[1], rule: rule, time: time, words: [])
        // "after t years", "where t is the time in hours", "t minutes after it's poured"
        if let u = Q.groups(#"(?<![A-Za-z])"# + time + #" (?:complete |full )?("# + units + #")\b|(?<![A-Za-z])"# + time + #" is (?:the )?(?:time|number of)(?:,?(?: taken| elapsed| passed| measured)?,? in)? ("# + units + #")\b|time (?:taken )?in ("# + units + ")", in: given) { model.unit = u[1...3].first { !$0.isEmpty }.map { $0.hasSuffix("s") ? $0 : $0 + "s" } }
        model.event = event(in: given)
        // "£V", "m grams", "T °C", "N"
        if given.range(of: "£" + model.amount + "(?![A-Za-z])", options: .regularExpression) != nil { model.before = "£" }
        else if let u = Q.groups("(?<![A-Za-z])" + model.amount + #",? ?(?:is (?:the )?[a-z ]{0,30}in )?(°C|°F|°|grams?|g|kilograms?|kg|mg|milligrams?|mg/l|cm|metres|m|litres|ml)(?![A-Za-z])"#, in: given) { model.after = ["gram": "g", "grams": "g", "kilogram": "kg", "kilograms": "kg", "milligram": "mg", "milligrams": "mg", "metres": "m"][u[1], default: u[1]] }
        // No other numbers: something else would be given that this doesn't use.
        guard given.range(of: #"\d"#, options: .regularExpression) == nil else { return nil }
        model.words = Set(words(given)).subtracting(filler)
        return model
    }

    private static func words(_ text: String) -> [String] { text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 1 } }

    private static func isRaised(_ expr: Expr, _ x: String) -> Bool {
        switch expr {
        case .number, .symbol, .constant: false
        case .add(let parts), .multiply(let parts): parts.contains { isRaised($0, x) }
        case .power(let base, let exponent): exponent.contains(x) || isRaised(base, x)
        case .function(_, let argument): isRaised(argument, x)
        }
    }

    /// Whether these words are the amount's own: "value of the car", "it", "V".
    private static func isAmount(_ text: String, _ model: Model) -> Bool {
        if Q.whole("(?:(?:the )?value of )?" + model.amount, text) != nil { return true }
        let said = words(text).filter { !filler.contains($0) }
        // (Another amount, or a change in this one, isn't what the formula gives.)
        guard !said.contains(where: { ["rate", "increase", "decrease", "change", "percentage", "loss", "lost", "gain", "fall", "rise", "average", "limiting", "maximum", "minimum", "difference", "gradient"].contains($0) }) else { return false }
        return !said.isEmpty && said.allSatisfy { word in model.words.contains(word) || model.words.contains(word + "s") || (word.hasSuffix("s") && model.words.contains(String(word.dropLast()))) }
    }

    private static let find = #"(?:find|work out|calculate|determine|state|write down|give|what (?:is|was|will be)|estimate|use (?:the|this) (?:model|formula|equation) to (?:find|estimate|calculate|predict|work out)|predict)"#

    private static func shown(_ value: Expr, _ model: Model, _ q: PureQuestion) -> (line: MathLine, near: String?) {
        let exact = value.number?.rational
        if exact?.isInteger != true, let size = value.evaluate(), let text = q.rounded(size) { return (MathLine(.symbol(model.before + text + unitText(model))), nil) }
        if let exact, exact.isInteger { return (MathLine(.symbol(model.before + Format.text(value) + unitText(model))), nil) }
        let decimal = value.evaluate() ?? 0
        return (MathLine(value), "≈ " + model.before + Format.decimal(decimal) + unitText(model))
    }

    private static func unitText(_ model: Model) -> String { model.after.isEmpty ? "" : (model.after.hasPrefix("°") ? "" : " ") + model.after }

    /// "Find the initial value", "Find the mass when t = 0", "the value of the car when it was new"
    private static func initial(_ ask: String, _ model: Model, _ q: PureQuestion) -> Problem? {
        // "the number of rabbits that were introduced to the island", "the number of atoms when the substance started to decay"
        if let m = Q.whole(find + #" (?:the )?(.+?) (?:when|that|which|at the time) ([^\d]+)"#, ask), isAmount(m[1], model), isStart(m[2], model) { return at(.zero, model, q, "At the start \(model.time) = 0.") }
        guard let m = Q.whole(find + #" (?:the )?(?:initial |original |starting )(.+)"#, ask) ?? Q.whole(find + #" (?:the )?(.+?) (?:when (?:it|the \w+) (?:was|is) (?:new|first (?:bought|measured|made|recorded))|at the start(?: of the \w+)?|initially|at the beginning)"#, ask), isAmount(m[1], model) else { return nil }
        return at(.zero, model, q, "At the start \(model.time) = 0.")
    }

    private static func at(_ when: Expr, _ model: Model, _ q: PureQuestion, _ why: String) -> Problem? {
        let put = model.rule.substituting(model.time, with: when), value = Simplify.run(put)
        guard value.symbols.isEmpty, value.evaluate() != nil else { return nil }
        let (line, near) = shown(value, model, q)
        return Pure.told(model.amount + " = " + Format.text(model.rule), [line], [Step("Put \(model.time) = \(Format.text(when)) into the formula", why, [MathLine(.symbol(model.amount), put)] + (value.number?.rational != nil ? [MathLine(.symbol(model.amount), value)] : [MathLine(.symbol(model.amount), .number(.real(value.evaluate()!)), relation: "≈")]))], approximation: near)
    }

    /// "Find the value of the car after 4 years", "Find N when t = 6", "the temperature 10 minutes later"
    private static func value(_ ask: String, _ model: Model, _ q: PureQuestion) -> Problem? {
        let number = #"(\d+(?:\.\d+)?)"#, after = #"(?:after|at the end of|in the first) "# + number + " (" + units + #")(?: (?:has|have) (?:passed|elapsed))?"#
        var what = "", size = "", unit = ""
        if let m = Q.whole(find + #" (?:the )?(.+?),? (?:when|at|if) (?:the time )?"# + model.time + " ?= ?" + number, ask) { (what, size) = (m[1], m[2]) }
        else if let m = Q.whole(find + #" (?:the )?(.+?),? "# + after, ask) { (what, size, unit) = (m[1], m[2], m[3]) }
        else if let m = Q.whole(#"(?:"# + find + #"|how (?:many|much) (?:is|are|will be)?) ?(?:the )?(.+?),? "# + number + " (" + units + #") (?:later|after (?:it|the) .+)"#, ask) { (what, size, unit) = (m[1], m[2], m[3]) }
        else { return nil }
        guard isAmount(what, model), let when = q.rational(size) else { return nil }
        // (In months where the formula goes by years: which to turn into which is a step of its own.)
        if !unit.isEmpty { guard let own = model.unit, own.hasPrefix(unit.lowercased().replacingOccurrences(of: #"s$"#, with: "", options: .regularExpression)) else { return nil } }
        return at(.number(.exact(when)), model, q, unit.isEmpty ? "" : "\(model.time) is counted in \(model.unit ?? unit).")
    }

    /// "Find the time taken for the mass to halve", "After how many years is the value £5000?", "Find t when N = 500"
    private static func time(_ ask: String, _ model: Model, _ q: PureQuestion) -> Problem? {
        let how = #"(?:"# + find + #" (?:when|how long (?:it takes|it will take)?|(?:the )?(?:time|number of (?:"# + units + #"))(?: taken| it takes| that it takes| it (?:would|will) take)?|the value of "# + model.time + "|" + model.time + #")|how long (?:does it take|will it take|is it|before|until)?|after how many (?:"# + units + #")|when (?:is|does|will))"#
        let start = Simplify.run(model.rule.substituting(model.time, with: .zero))
        var target: Expr?, why = ""
        if let m = Q.whole(how + #" ?(?:for |until |when |before |is |does |will )?(?:the )?(.+?) (?:to |takes to |has |have |is |be |will )?(halve|halved|double|doubled|treble|trebled|triple|tripled|(?:fall|falls|drop|drops|reduce|reduces|decrease|decreases|be reduced|reach|reaches|become|becomes)? ?(?:to )?(?:half|a half) (?:of )?its (?:initial|original|starting) (?:value|mass|amount|size|temperature|level))"#, ask), isAmount(m[1], model) || m[1].lowercased() == "it" {
            let word = m[2].lowercased(), times: Rational = word.contains("hal") ? .make(1, 2)! : (word.hasPrefix("doubl") ? Rational(2) : Rational(3))
            target = Simplify.run(.multiply([.number(.exact(times)), start]))
            why = "It starts at \(Format.text(start)), so it has to come to \(Format.text(target!))."
        } else if let m = Q.whole(how + #" ?(?:for |until |when |before |at which |for which |after which |is |does |will |it takes |that )?(?:the )?(.+?) (?:to (?:(?:first )?(?:reach|exceed|pass)|fall to|drop to|be|become|grow to|rise to|increase to|decrease to|cool to|decay to)|is|are|will be|reaches|reach|falls to|fall to|drops to|has fallen to|has reached|be|cool to|cools to|becomes|equals|=) £?(\d+(?:\.\d+)?) ?(\S+)?"#, ask), isAmount(m[1], model), let size = q.rational(m[2]) {
            let unit = m[3].trimmingCharacters(in: CharacterSet(charactersIn: "."))
            guard unit.isEmpty || unit == model.after || ["grams": "g", "gram": "g", "degrees": "°C", "kilograms": "kg"][unit] == model.after || model.words.contains(unit.lowercased()) else { return nil }
            target = .number(.exact(size))
        }
        guard let target, let (found, inner) = ExactEquations.exact(Equation(left: model.rule, right: target), model.time) else { return nil }
        let kept = found.filter { ($0.evaluate() ?? -1) >= 0 }
        guard kept.count == 1, found.count == 1, let size = kept[0].evaluate() else { return nil }
        let value = kept[0], unit = model.unit.map { " " + $0 } ?? ""
        let steps = [Step("Write an equation for \(model.time)", why, [MathLine(model.rule, target)])] + inner
        // ("After how many years" wants the time as a number of them, and whether to go up to a whole one is for the question to say.)
        if value.number?.rational?.isInteger == true { return Pure.told("the time", [MathLine(.symbol(model.time), .symbol(Format.text(value) + unit))], steps) }
        return Pure.told("the time", [MathLine(.symbol(model.time), value)], steps, approximation: "\(model.time) ≈ " + Format.decimal(size) + unit)
    }

    // MARK: The numbers in the formula, from what it goes through

    /// "The curve y = kaˣ passes through (1, 6) and (3, 24). Find k and a", "P = ab^t. When t = 0, P = 100 and when t = 2, P = 144", "y = axⁿ"
    static func fitted(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count >= 2, q.sentences.count <= 4, let wanted = q.names(in: q.ask), wanted.count <= 2 else { return nil }
        var given = q.given.joined(separator: " , ")
        guard let m = Q.groups(#"(?<![A-Za-z])([A-Za-z]) ?= ?((?:[×*^().\d ]|(?<![A-Za-z])[A-Za-z]{1,2}(?![A-Za-z]))+)"#, in: given), let range = given.range(of: m[0]), let rule = q.exactMaths(m[2].replacingOccurrences(of: #" (?:is|in|at|as|to|of|by|an).*$"#, with: "", options: .regularExpression)) else { return nil }
        given.replaceSubrange(range, with: " ")
        let y = m[1], factors = rule.factorList
        // A number to find in front, and a letter to a letter's power.
        guard factors.count == 2, let front = factors.compactMap({ factor -> String? in if case .symbol(let name) = factor { name } else { nil } }).first,
              let (base, power) = factors.compactMap({ factor -> (Expr, Expr)? in if case .power(let base, let power) = factor { (base, power) } else { nil } }).first, case .symbol(let b) = base, case .symbol(let p) = power, Set([front, b, p, y]).count == 4 else { return nil }
        let number = #"(-?\d+(?:\.\d+)?(?:/\d+)?)"#
        var points: [(Rational, Rational)] = []
        func add(_ a: String, _ c: String) -> Bool { guard let a = q.rational(a), let c = q.rational(c) else { return false }; points.append((a, c)); return true }
        let isRaised = wanted.contains(b), x = isRaised ? p : b, other = isRaised ? b : p
        guard Set(wanted).isSubset(of: [front, other]) else { return nil }
        for pattern in [#"\(?"# + #"\("# + number + ", ?" + number + #"\)"#] { while let m = Q.groups(pattern, in: given), let range = given.range(of: m[0]) { guard add(m[1], m[2]) else { return nil }; given.replaceSubrange(range, with: " ") } }
        // ("When x = 1, y = 6, when x = 4, y = 48", or "y = 6 when x = 1 and …": whichever is said first is said first each time.)
        let isFlipped = (Q.groups("(?<![A-Za-z])" + x + " ?= ?" + number, in: given).flatMap { given.range(of: $0[0])?.lowerBound } ?? given.endIndex) > (Q.groups("(?<![A-Za-z])" + y + " ?= ?" + number, in: given).flatMap { given.range(of: $0[0])?.lowerBound } ?? given.endIndex)
        do {
            let pattern = isFlipped ? y + " ?= ?" + number + ",? (?:when|if|at|where) " + x + " ?= ?" + number : "(?:when |if )?" + x + " ?= ?" + number + ",? (?:and )?(?:then )?" + y + " ?= ?" + number
            while let m = Q.groups("(?<![A-Za-z])" + pattern, in: given), let range = given.range(of: m[0]) { guard isFlipped ? add(m[2], m[1]) : add(m[1], m[2]) else { return nil }; given.replaceSubrange(range, with: " ") }
        }
        guard points.count == 2, given.range(of: #"^(?:[ ,.]|\b(?:the|a|an|curve|graph|with|equation|of|passes|goes|through|points?|and|both|that|it|has|where|are|is|constants?|positive|when|"# + [front, other, x, y].joined(separator: "|") + #")\b|> ?0)*$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        let (x1, y1) = points[0], (x2, y2) = points[1]
        guard x1 != x2, y1 > Rational(0), y2 > Rational(0), let ratio = y2 / y1 else { return nil }
        func n(_ value: Rational) -> String { Format.number(.exact(value)) }
        var found: Rational?, steps: [Step] = []
        func put(_ a: Rational, _ c: Rational) -> MathLine { MathLine(.number(.exact(c)), rule.substituting(x, with: .number(.exact(a)))) }
        steps.append(Step("Put each point into the equation", "", [put(x1, y1), put(x2, y2)]))
        if isRaised {
            // Dividing leaves a to the difference between the powers. (A growth curve's a is positive.)
            guard let gap = x2 - x1, gap.isInteger, gap.numerator != 0, abs(gap.numerator) <= 12 else { return nil }
            let size = abs(gap.numerator), over = gap.numerator > 0 ? ratio : (Rational(1) / ratio ?? ratio)
            guard let top = Rational.exactRoot(over.numerator, size), let bottom = Rational.exactRoot(over.denominator, size), let value = Rational.make(top, bottom) else { return nil }
            found = value
            steps.append(Step("Divide one by the other", "The \(front) goes, and the powers take away." + (size % 2 == 0 ? " \(other) is positive, so only the positive root." : ""), (size == 1 ? [] : [MathLine(.power(.symbol(other), .integer(size)), .number(.exact(over)))]) + [MathLine(.symbol(other), .number(.exact(value)))]))
        } else {
            guard x1 > Rational(0), x2 > Rational(0), let across = x2 / x1, let value = ExactEquations.exactLog(ratio, base: across) else { return nil }
            found = value
            steps.append(Step("Divide one by the other", "The \(front) goes.", [MathLine(.power(.number(.exact(across)), .symbol(other)), .number(.exact(ratio))), MathLine(.symbol(other), .number(.exact(value)))]))
        }
        guard let found else { return nil }
        let raised = isRaised ? Expr.power(.number(.exact(found)), .number(.exact(x1))) : Expr.power(.number(.exact(x1)), .number(.exact(found)))
        guard let times = Simplify.run(raised).number?.rational, let start = y1 / times else { return nil }
        steps.append(Step("Put it back in to find \(front)", "", [MathLine(.symbol(front), .number(.exact(start)))]))
        func shown(_ value: Rational) -> Expr { Pure.number(value, decimals: q.usesDecimals) }
        let lines = wanted.map { MathLine(.symbol($0), shown($0 == front ? start : found)) }
        return Pure.told(wanted.joined(separator: " and "), Pure.together(lines), steps)
    }

    // MARK: The numbers in the formula, from what's said happened

    /// "N = Ae^{kt}. Initially there are 500 bacteria. After 3 hours there are 1500. Find the value of A and the exact value of k", and then
    /// how many there are later, or how long until there are so many. Every number has to be a time or an amount that's been understood.
    static func grown(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count >= 2, q.sentences.count <= 10, q.given.contains(where: { $0.contains("^") }) else { return nil }
        // (An earlier part's question is answered on the way: "Find the value of A.")
        var before: [String] = [], said: [String] = []
        for sentence in q.given {
            if Q.groups("^" + PureQuestion.verb + #"\b"#, in: sentence) == nil { said.append(sentence) } else if let names = q.names(in: sentence) { before += names } else { return nil }
        }
        var given = said.joined(separator: " . ").replacingOccurrences(of: #"(?<=\d),(?=\d{3}(?!\d))"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #",? ?(?:where |for )?(?:0 ?[≤<] ?t(?: ?[≤<] ?[A-Z])?|(?<![A-Za-z])t ?[≥>] ?0)(?![\d.])"#, with: " ", options: .regularExpression)
        for (index, word) in ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"].enumerated() { given = given.replacingOccurrences(of: #"(?i)\b"# + word + #" (?=(?:"# + units + #")\b)"#, with: "\(index + 1) ", options: .regularExpression) }
        let letter = "(?<![A-Za-z])[A-Za-z]", part = #"(?:\d+(?:\.\d+)?|"# + letter + "(?![A-Za-z]))"
        guard let m = Q.groups(#"(?<![A-Za-z])([A-Za-zθ]) ?= ?((?:"# + part + #" ?[-+] ?)?(?:[×*().\d ]|"# + letter + #"_\(?0\)?|(?<![A-Za-z])[A-Zabcdkpr](?![A-Za-z])|(?<![A-Za-z])[A-Zabcdkpr]{2}(?=\^)|"# + letter + #"?(?=e ?\^))+(?:e ?)?\^ ?(?:\([-\d.a-zA-Zλ×* /]+\)|[a-z])(?: ?[-+] ?"# + part + #"(?![\d.]))?)"#, in: given), let range = given.range(of: m[0]) else { return nil }
        // (m₀ is one letter: what there was at first.)
        guard let rule = q.exactMaths(m[2].replacingOccurrences(of: #"[A-Za-z]_\(?0\)?"#, with: " Ω", options: .regularExpression)), rule.symbols.contains("t"), !rule.containsTrig else { return nil }
        given.replaceSubrange(range, with: " ¤ ")
        let y = m[1]
        // c + A·e^(kt), or A·bᵗ: what each part is, a number or a letter.
        func summed(_ expr: Expr) -> [Expr] { expr.isSumOfTerms.map { $0.flatMap(summed) } ?? [expr] }
        func times(_ expr: Expr) -> [Expr] { if case .multiply(let parts) = expr { parts.flatMap(times) } else { [expr] } }
        /// A number, or so many of a letter.
        func amount(_ expr: Expr) -> (number: Rational, name: String?)? {
            let tidy = Simplify.run(expr)
            if let number = tidy.number?.rational { return (number, nil) }
            guard case (let size, .symbol(let name)) = Simplify.splitCoefficient(tidy), let number = size.rational, !number.isZero else { return nil }
            return (number, name)
        }
        let terms = summed(rule), raised = terms.filter { $0.contains("t") }
        guard raised.count == 1, let level = amount(.add(terms.filter { !$0.contains("t") } + [.zero])), level.name == nil || level.number == Rational(1),
              let (base, exponent) = times(raised[0]).compactMap({ factor -> (Expr, Expr)? in if case .power(let base, let power) = factor, power.contains("t") { (base, power) } else { nil } }).first,
              let front = amount(.multiply(times(raised[0]).filter { !$0.contains("t") } + [.one])), let speed = amount(exponent / .symbol("t")), !speed.number.isZero || speed.name != nil else { return nil }
        let isE = base == .constant(.e)
        var rateName = speed.name
        if !isE { guard speed.name == nil, speed.number == Rational(1), case .symbol(let b) = base else { return nil }; rateName = b }
        let letters = [level.name, front.name, rateName].compactMap { $0 }
        guard Set(letters).count == letters.count, !letters.contains(y), !letters.contains("t") else { return nil }
        // "after t hours", "t is the time in hours", and what it's counted from: "t days after it has been picked".
        var model = Model(amount: y, rule: rule, time: "t", words: [])
        if let u = Q.groups(#"(?<![A-Za-z])t,? (?:complete |full )?("# + units + #")\b|(?<![A-Za-z])t is (?:the )?(?:time|age|number of)(?:[a-z ,]{0,30}? in)? ("# + units + #")\b|(?:time|(?<![A-Za-z])t),? (?:t,? )?(?:is )?(?:taken |measured )?in ("# + units + ")", in: given) { model.unit = u[1...3].first { !$0.isEmpty }.map { $0.hasSuffix("s") ? $0 : $0 + "s" } }
        model.event = event(in: given)
        if given.contains("£") { model.before = "£" }
        // (Hours in one place and minutes in another: turning one into the other is a step this doesn't take.)
        let everything = (given + " " + q.ask).lowercased()
        guard ["second", "minute", "hour", "day", "week", "month", "year"].filter({ everything.range(of: #"\b"# + $0 + #"s?\b"#, options: .regularExpression) != nil }).count <= 1,
              everything.range(of: #"\b(?:another|instead|refined|different|new model|percent|per ?cent)\b|%"#, options: .regularExpression) == nil else { return nil }
        // What's said about it, a clause at a time: every one with a number in it has to be a time and an amount.
        let number = #"£?(\d+(?:\.\d+)?)"#, words = #"(?:(?!(?:by|rate|more|less|than|another|each|every|percent|per|times|about|over|first|between|extra|increases?|decreases?|loses?|gains?|takes?)\b)[a-zA-Z°/-]+,? )*?"#, other = #"(?!(?:by|per|each|every|more|less|fewer|than|times|extra|another|lots|percent|further|additional|as|of|after|when|later|initially)\b)"#, tail = "((?: ?" + other + "[a-zA-Z°/-]+(?: " + other + "[a-zA-Z°/-]+)*)?)"
        let becomes = #"(?:is |are |was |were |will be |had |has |have |contains? |(?:has |had |have )?(?:fallen|dropped|decreased|risen|increased|grown|cooled|decayed|reduced|been reduced|reached|fell|rose|grew|became)(?: to)? |= ?)?"#, stretch = #"(\d+(?:\.\d+)?) ("# + units + ")"
        var facts: [(when: Rational, value: Rational)] = [], ratio: (Rational, Rational)?, fall: (from: Rational, to: Rational, gap: Rational)?, measures: Set<String> = [], dose: Rational?
        func isOwnUnit(_ unit: String) -> Bool { model.unit.map { $0.hasPrefix(unit.lowercased().replacingOccurrences(of: #"s$"#, with: "", options: .regularExpression)) } ?? true }
        /// The amount's own unit, the same every time: grams, not grams and then kilograms.
        func isSameMeasure(_ text: String) -> Bool {
            let known = ["g": "g", "gram": "g", "grams": "g", "kg": "kg", "kilograms": "kg", "mg": "mg", "milligrams": "mg", "°c": "°C", "°f": "°F", "degrees": "°C", "thousand": "thousand", "million": "million", "hundred": "hundred", "billion": "billion", "pence": "pence", "p": "pence"]
            if let first = text.lowercased().split(separator: " ").first, let unit = known[String(first)] { measures.insert(unit) }
            return measures.isSubset(of: measures.count == 1 ? measures.subtracting(["thousand", "million", "hundred", "billion", "pence"]) : [])
        }
        if let own = Q.groups("(?<![A-Za-z])" + y + #",? ?(grams|kilograms|milligrams|g|kg|mg|°C|°F)(?![A-Za-z])"#, in: given) { guard isSameMeasure(own[1]) else { return nil } }
        let clauses = given.replacingOccurrences(of: #",? and (?=(?:that )?(?:after |when |initially|at |\d+ (?:"# + units + #") later|£?\d[\d.]*(?: ?[a-zA-Z°]+)? (?:after |when |at |\d+ (?:"# + units + #") later)|(?:it|its|the|there) .*?\d))"#, with: " . ", options: .regularExpression)
            .components(separatedBy: " . ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ,.")).replacingOccurrences(of: #"^(?:given that|and|it is (?:given|known|found) that|that|so that)\b,? ?"#, with: "", options: [.regularExpression, .caseInsensitive]) }
        let start = #"(?:initially|at first|originally|at the (?:start|beginning)(?: of the \w+)?|when t ?= ?0|at time t ?= ?0|at t ?= ?0)"#, later = "(?:after|at the end of) " + stretch
        for clause in clauses where !clause.isEmpty {
            guard clause.range(of: #"\d|\b(?:doubl\w+|halv\w+|trebl\w+|tripl\w+|twice|half)\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { continue }
            var when = "", size = "", unit = "", measure = ""
            if let f = Q.whole(start + ",? " + words + becomes + number + tail, clause) ?? Q.whole("(?:the |its )?(?:initial|original|starting) " + words + becomes + number + tail, clause)
                ?? Q.whole(words + becomes + "(?:initially |originally )" + number + tail, clause) ?? Q.whole(words + becomes + number + tail + ",? " + start, clause) { (when, size, measure) = ("0", f[1], f[2]) }
            else if let f = Q.whole(#"when ([^\d,]+),? "# + words + becomes + number + tail, clause), isStart(f[1], model) { (when, size, measure) = ("0", f[2], f[3]) }
            else if let f = Q.whole(words + becomes + number + tail + #",? when ([^\d]+)"#, clause), isStart(f[3], model) { (when, size, measure) = ("0", f[1], f[2]) }
            else if let f = Q.whole(#"(?:when |at |at time )t ?= ?(\d+(?:\.\d+)?),? (?:then )?"# + words + becomes + number + tail, clause) { (when, size, measure) = (f[1], f[2], f[3]) }
            else if let f = Q.whole(words + becomes + number + tail + #",? (?:when|at)(?: time)? t ?= ?(\d+(?:\.\d+)?)"#, clause) { (when, size, measure) = (f[3], f[1], f[2]) }
            else if let f = Q.whole(later + ",? " + words + becomes + number + tail, clause) { (when, unit, size, measure) = (f[1], f[2], f[3], f[4]) }
            else if let f = Q.whole(words + becomes + number + tail + ",? " + later, clause) { (size, measure, when, unit) = (f[1], f[2], f[3], f[4]) }
            else if let f = Q.whole(stretch + " later,? " + words + becomes + number + tail, clause), facts.count == 1, facts[0].when.isZero { (when, unit, size, measure) = (f[1], f[2], f[3], f[4]) }
            else if let f = Q.whole(words + becomes + number + tail + ",? " + stretch + " later", clause), facts.count == 1, facts[0].when.isZero { (size, measure, when, unit) = (f[1], f[2], f[3], f[4]) }
            // How many times bigger in so long.
            else if ratio == nil, let f = Q.whole(#"(?:the |its )?half-?life(?: of "# + words + #"\w+)? is "# + stretch, clause) ?? Q.whole("(?:it )?takes " + stretch + #" for (?:one )?half (?:of )?"# + words + #"to (?:decay|disappear|be lost|break down)"#, clause)
                ?? Q.whole("(?:it )?takes " + stretch + " for " + words + #"to (?:fall|drop|decrease|reduce|decay|be reduced) to (?:a )?half (?:of )?(?:its|the) (?:original|initial|starting) \w+"#, clause), isOwnUnit(f[2]), let gap = q.rational(f[1]) { ratio = (Rational.make(1, 2)!, gap); continue }
            else if ratio == nil, let f = Q.whole("(?:after|in) " + stretch + ",? " + words + "(?:has |have |had )(doubled|halved|trebled|tripled)", clause) ?? Q.whole(words + #"(doubles|halves|trebles|triples) (?:in size )?(?:every|in|after) "# + stretch, clause).map({ [$0[0], $0[2], $0[3], $0[1]] })
                ?? Q.whole("(?:it |" + words + ")takes " + stretch + #" (?:for .+? )?to (double|halve|treble|triple)"#, clause), isOwnUnit(f[2]), let gap = q.rational(f[1]) {
                ratio = (f[3].lowercased().hasPrefix("hal") ? Rational.make(1, 2)! : (f[3].lowercased().hasPrefix("doubl") ? Rational(2) : Rational(3)), gap)
                continue
            // "The tea takes 5 minutes to decrease in temperature from 90 °C to 55 °C"
            } else if fall == nil, let f = Q.whole(words + "takes " + stretch + #" (?:for "# + words + #")?to (?:decrease|fall|drop|cool|rise|increase|warm(?: up)?|heat up|grow|reduce|decay)(?: in [a-z]+)? from "# + number + tail + " to " + number + tail, clause), isOwnUnit(f[2]), let gap = q.rational(f[1]), let from = q.rational(f[3]), let to = q.rational(f[5]), isSameMeasure(f[4]), isSameMeasure(f[6]) { fall = (from, to, gap); continue }
            // "D is the dose given in milligrams", "A dose of 10 mg is given"
            else if dose == nil, let name = front.name, let f = Q.whole(#"(?:an? |the )?([a-z]+) (?:of|is|was) "# + number + #" ?([a-zA-Z]+)?(?: of the [a-z]+)?(?: (?:is|was) (?:given|taken|administered|used))?"#, clause), Q.groups("(?<![A-Za-z])" + name + " is (?:the )?" + f[1] + #"\b"#, in: given) != nil, level.name == nil, level.number.isZero, let size = q.rational(f[2]), isSameMeasure(f[3]) { dose = size; continue }
            else { return nil }
            guard isOwnUnit(unit), isSameMeasure(measure), let a = q.rational(when), let b = q.rational(size), facts.count < 2, !facts.contains(where: { $0.when == a }) else { return nil }
            facts.append((a, b))
        }
        if let dose { guard facts.isEmpty else { return nil }; facts.append((Rational(0), dose)) }
        // The number in front where it's known already is what there is at the start.
        if front.name == nil, level.name == nil, let first = front.number + level.number {
            if let given = facts.first(where: { $0.when.isZero }) { guard given.value == first else { return nil } } else { guard facts.count < 2 else { return nil }; facts.append((Rational(0), first)) }
        }
        facts.sort { $0.when < $1.when }
        model.words = Set(Self.words(given.lowercased())).subtracting(filler).subtracting(["there", "initially", "initial", "constants", "constant", "positive", "hours", "days", "years", "minutes"])
        func n(_ value: Rational) -> Expr { .number(.exact(value)) }
        var steps: [Step] = [], values: [String: Expr] = [:], size = front.name == nil ? front.number : nil, offset = level.name == nil ? level.number : nil
        let atStart = facts.first.flatMap { $0.when.isZero ? $0 : nil }
        if let atStart {
            let zero = isE ? "e⁰ is 1." : "\(rateName ?? "")⁰ is 1."
            let shape = Simplify.run(rule.substituting("t", with: .zero))
            if let name = front.name, let known = offset, let left = atStart.value - known, let value = left / front.number {
                (values[name], size) = (n(value), left)
                steps.append(Step("Put t = 0 in to find \(name)", zero, [MathLine(shape, n(atStart.value))] + (shape == .symbol(name) ? [] : [MathLine(.symbol(name), n(value))])))
            } else if let name = level.name, let known = size, let value = atStart.value - known {
                (values[name], offset) = (n(value), value)
                steps.append(Step("Put t = 0 in to find \(name)", zero, [MathLine(shape, n(atStart.value)), MathLine(.symbol(name), n(value))]))
            }
        }
        // How many times bigger what's raised to the power gets, and in how long.
        var change: (ratio: Rational, gap: Rational)?
        if let rateName {
            func growth(_ gap: Rational) -> Expr { isE ? .power(.constant(.e), Simplify.multiply([n(speed.number), n(gap), .symbol(rateName)])) : .power(.symbol(rateName), n(gap)) }
            if let offset {
                let known: Expr? = offset.isZero ? nil : n(offset)
                if facts.count == 2 {
                    guard ratio == nil, fall == nil, let low = facts[0].value - offset, let high = facts[1].value - offset, !low.isZero, let r = high / low, r > Rational(0), r != Rational(1), let gap = facts[1].when - facts[0].when else { return nil }
                    change = (r, gap)
                    if facts[0].when.isZero {
                        let line = Expr.multiply([n(low), growth(gap)])
                        steps.append(Step("Put t = \(Format.text(n(gap))) in", "", [MathLine(known.map { .add([$0, line]) } ?? line, n(facts[1].value)), MathLine(growth(gap), n(r))]))
                    } else { steps.append(Step("Divide one by the other", "The number in front goes, and the powers take away.", [MathLine(growth(gap), n(r))])) }
                } else if let ratio, fall == nil, offset.isZero, facts.allSatisfy({ $0.when.isZero }) {
                    change = ratio
                    steps.append(Step("Write how much it changes by", "In \(Format.text(n(ratio.1))) \(model.unit ?? "units") it's multiplied by \(Format.text(n(ratio.0))).", [MathLine(growth(ratio.1), n(ratio.0))]))
                } else if let fall, ratio == nil, facts.allSatisfy({ $0.when.isZero }), let from = fall.from - offset, let to = fall.to - offset, !from.isZero, let r = to / from, r > Rational(0), r != Rational(1) {
                    change = (r, fall.gap)
                    steps.append(Step("Write how much it changes by", offset.isZero ? "" : "It's what's above \(Format.text(n(offset))) that's multiplied: \(Format.text(n(from))) becomes \(Format.text(n(to))).", [MathLine(growth(fall.gap), n(r))]))
                }
            }
            guard change != nil || (ratio == nil && fall == nil && facts.allSatisfy { $0.when.isZero }) else { return nil }
            if let change {
                guard change.gap > Rational(0), let one = Rational(1) / change.gap else { return nil }
                if isE {
                    guard let k = one / speed.number else { return nil }
                    values[rateName] = ExactEquations.neat(Simplify.run(.multiply([n(k), .function(.ln, n(change.ratio))])))
                    steps.append(Step("Take ln of both sides", "", [MathLine(.symbol(rateName), values[rateName]!)]))
                } else {
                    values[rateName] = Simplify.run(.power(n(change.ratio), n(one)))
                    steps.append(Step("Take the root", "", [MathLine(.symbol(rateName), values[rateName]!)]))
                }
                guard let rateValue = values[rateName]?.evaluate(), !(q.positive.contains(rateName) && rateValue <= 0) else { return nil }
                if let name = front.name, values[name] == nil, facts.count == 2, let offset, let low = facts[0].value - offset, let back = (facts[0].when / change.gap)?.negated {
                    values[name] = Simplify.run(.multiply([n(low), .power(n(change.ratio), n(back)), .power(n(front.number), .minusOne)]))
                    steps.append(Step("Put it back in to find \(name)", "", [MathLine(.symbol(name), values[name]!)]))
                }
            }
        } else { guard ratio == nil, fall == nil, facts.allSatisfy({ $0.when.isZero }) else { return nil } }
        guard before.allSatisfy({ values[$0] != nil }) else { return nil }
        let found = before.compactMap { name in values[name].map { "\(name) = \(Format.text($0))" } }, note = found.isEmpty ? nil : found.joined(separator: ", ") + "."
        // "Show that k = ln(2/√3)"
        if let m = Q.whole(#"(?:show|prove) that ([A-Za-zλ]) ?= ?(.+)"#, q.ask) {
            guard let value = values[m[1]], let claim = q.exactMaths(m[2]), claim.symbols.isEmpty, let a = value.evaluate(), let b = claim.evaluate(), abs(a - b) <= 1e-9 * max(1, abs(a)) else { return nil }
            return Pure.told(m[1], [MathLine(.symbol(m[1]), claim)], steps, note: note)
        }
        // The letters themselves.
        if let wanted = q.names(in: q.ask) {
            guard wanted.count <= 2, wanted.allSatisfy({ values[$0] != nil }) else { return nil }
            var near: [String] = []
            let lines = wanted.map { name -> MathLine in
                let value = values[name]!
                if value.number?.rational?.isInteger == true || q.wantsExact { return MathLine(.symbol(name), value) }
                if let size = value.evaluate(), let text = q.rounded(size) { return MathLine(.symbol(name), .symbol(text)) }
                near.append("\(name) ≈ " + Format.decimal(value.evaluate() ?? 0))
                return MathLine(.symbol(name), value)
            }
            return Pure.told(wanted.joined(separator: " and "), Pure.together(lines), steps, approximation: near.isEmpty ? nil : near.joined(separator: ", "), note: note)
        }
        // Or what the formula then gives.
        guard steps.isEmpty == false || change != nil || values.isEmpty else { return nil }
        if let change, let offset, let start = size ?? front.name.flatMap({ values[$0]?.number?.rational }).flatMap({ $0 * front.number }), let one = Rational(1) / change.gap {
            // (Written with the numbers it was worked out from: 500 × 3^(t/3).)
            model.rule = Simplify.run(.add([n(offset), .multiply([n(start), .power(n(change.ratio), .multiply([n(one), .symbol("t")]))])]))
        } else {
            model.rule = values.reduce(rule) { $0.substituting($1.key, with: $1.value) }
            // (With a letter still to find, only what there is at the start can be said.)
            if model.rule.symbols != ["t"] { return initial(q.ask, model, q) ?? (Q.whole(find + #" (?:the )?(?:value of )?"# + y + #" (?:when|at) t ?= ?0"#, q.ask) != nil ? at(.zero, model, q, "") : nil) }
        }
        guard !steps.isEmpty || rateName == nil, var answer = initial(q.ask, model, q) ?? value(q.ask, model, q) ?? time(q.ask, model, q), case .worded(let title, let lines) = answer.kind, lines.count == 1, let last = lines[0].parts.last else { return nil }
        answer.lead = steps + (steps.isEmpty ? [] : [Step("So the formula is", "", [MathLine(.symbol(y), model.rule)])]) + answer.lead
        // (An amount that isn't whole is only as good as the numbers it came from.)
        if q.rounding == nil, last.number?.rational?.isInteger != true, last.symbols.isEmpty, let value = last.evaluate(), lines[0].parts.count == 1 {
            answer.kind = .worded(question: title, answers: [MathLine(.symbol(model.before + RoundedNumber.text(value, figures: 3)))])
            answer.approximation = nil
            // (37.5 is just what it is.)
            if last.number?.rational == nil || abs((Double(RoundedNumber.text(value, figures: 3)) ?? .infinity) - value) > 1e-9 { answer.note = "Rounded to 3 significant figures." }
        }
        return answer
    }

    /// What the time is counted from, by its verbs: "t days after it has been picked from a tree" is picked.
    private static func event(in text: String) -> Set<String> {
        guard let m = Q.groups(#"(?<![A-Za-z])t (?:"# + units + #") (?:after|from when|from the time) ([^,.¤]+)"#, in: text) else { return [] }
        return happenings(m[1])
    }

    private static func happenings(_ text: String) -> Set<String> {
        Set(words(text).filter { $0.hasSuffix("ed") || ["taken", "given", "bought", "made", "left", "set", "put", "begun", "born", "built", "sold", "placed"].contains($0) }).subtracting(["modelled", "represented", "described", "defined", "used"])
    }

    /// Whether this is when the time starts: "it was new", "the leaf is picked from the tree".
    private static func isStart(_ text: String, _ model: Model) -> Bool {
        let said = words(text)
        guard !said.contains(where: { ["not", "never", "last", "fully", "completely", "half", "finished", "stopped", "again"].contains($0) }) else { return false }
        return said.contains { ["new", "started", "starts", "start", "begins", "began", "beginning", "first"].contains($0) } || !happenings(text).isDisjoint(with: model.event)
    }
}
