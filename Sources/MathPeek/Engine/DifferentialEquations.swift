import Foundation

/// A curve from its gradient, and differential equations whose variables separate: with a point to fix the constant,
/// or in general. Every answer is differentiated and put back in the equation before it's shown.
enum DifferentialEquations {
    typealias Outcome = CalculusQuestions.Outcome

    private static let words = CalculusQuestions.common.union([
        "curve", "curves", "gradient", "passes", "pass", "passing", "through", "point", "points", "solve", "solving", "solution", "differential", "particular", "general", "satisfies", "satisfied", "satisfying", "satisfy", "boundary", "condition", "conditions",
        "initial", "initially", "integrate", "integrating", "integral", "every", "variables", "separating", "separation", "separable", "coordinates", "lies", "such", "has", "have", "explicitly", "respect", "origin", "general", "modelled", "model", "models", "models", "rate", "change",
        "population", "made", "metres", "metre", "cm³", "m³", "cm²", "m²", "km²", "mm", "leaks", "leak", "flows", "flowing", "flow", "drains", "contains", "containing", "poured", "pumped", "car", "value", "depreciates", "village", "dish", "circular", "circle", "ink", "blot", "stain", "patch", "oil", "full", "tree", "plant", "cells", "algae", "pond", "lake", "balloon", "ice", "bacteria", "temperature", "mass", "height", "depth", "water", "liquid", "tank", "time", "minutes", "hours", "days", "years", "weeks", "seconds", "minute", "hour", "day", "year", "second", "after", "object", "room", "tea", "coffee", "cup", "cooling", "cools", "radioactive", "substance", "grams", "°c", "°", "degrees",
        "cm", "m", "kg", "g", "litres", "sample", "culture", "insects", "fish", "animals", "people", "town", "island", "situation", "container", "leaking", "at", "increasing", "increases", "decays", "decreasing", "starting", "start", "started", "real", "valid", "derivative", "hot", "body", "proportional", "decrease", "increase", "moves", "straight", "line", "particle", "p", "coordinate", "months", "volume", "radius", "concentration", "amount", "size", "number", "acceleration", "velocity", "displacement", "along", "drug", "patient", "liquid's", "air", "surrounding", "surroundings", "satisfied", "above",
    ])

    static func read(_ input: String) -> Outcome? {
        guard !input.contains("∫") else { return nil }
        if input.range(of: #"d²[a-z]/d[a-z]²|d\^?2[a-z]/d[a-z]\^?2|[a-z]''\("#, options: .regularExpression) != nil {
            // d²y/dx² + 4y = 0 with no y given is an equation for a function, which isn't solved here, and never one for a number.
            let isSecondOrder = IntegralReading.groups(#"d(?:²|\^?2)([a-z])/d[a-z](?:²|\^?2) ?(?:[-−+] ?|= ?(?=[^.;,?]*(?<![\w/])\1(?![\w/=(]| ?=)))"#, in: input).map { found in
                input.range(of: "(?<![\\w/'])\(found[1]) ?= ?(?![-−]?[\\d.]+(?: |,|\\.|$))", options: .regularExpression) == nil && input.range(of: #"\b(?:show|verify|prove)\b"#, options: [.regularExpression, .caseInsensitive]) == nil
            } ?? false
            return twice(input) ?? (isSecondOrder ? .nothing : nil)
        }
        guard let text = plainer(input) else { return nil }
        var q = Accounted(text)
        let isEquation = q.has(#"\bdifferential equation\b|\b(?:general|particular) solution\b|\bsolve\b[^.;]*\bd[a-zA-Zθ]/d"#)
        // (f(3) or f(x + 1) from f′(x) can't be worked out by anything that hasn't integrated.)
        let isValue = q.has(#"\bfind (?:the value of )?([fgh]) ?\("#) && q.has(#"(?<![\w'])[fgh]' ?\( ?[a-z] ?\) ?="#) && !q.has(#"(?<![\w'])[fgh] ?\( ?[a-z] ?\) ?= ?(?!f\b)"#)
        let otherwise: Outcome? = isEquation || isValue ? .nothing : nil
        // How fast it's changing then, not what it is.
        if q.has(#"\b(?:find|calculate|determine|work out|what is|estimate|state|give)(?: the| an?| initial| exact| greatest| maximum)* (?:rate|gradient)\b"#) { return otherwise ?? (q.has(#"\brate\b"#) && q.has(#"d[a-zA-Zθ]/d[a-z] ?="#) ? .nothing : nil) }
        if let half = halving(text) { return half }
        var form = CalculusQuestions.form(&q)
        // "in the form y = f(x)" only asks for y by itself.
        // "in the form y² = f(x)": left as that power.
        var power: Int?
        if let shape = form.shape, let found = IntegralReading.groups(#"^([a-zA-Zθ]) ?(²|³|\^\(?[23]\)?) ?= ?[a-z] ?\( ?[a-z] ?\)$"#, in: shape) {
            power = found[2].contains("²") || found[2].contains("2") ? 2 : 3
            form.shape = nil
        }
        if let shape = form.shape {
            guard shape.range(of: #"^(?:[a-zA-Z] ?= ?)?[a-z] ?\( ?[a-z] ?\)$"#, options: .regularExpression) != nil else { return otherwise }
            form.shape = nil
        }
        q.take(#"\b(?:with equation )?y ?= ?f ?\( ?x ?\)"#)
        // The rate: dy/dx = …, x dy/dx = …, dy/dx − 2y = 0, f′(x) = ….
        var y = "y", x = "x", rate: Expr, isFunction = false
        if let found = q.takeMaths(after: #"(?<![\w'])([fgh])'\( ?([a-z]) ?\) ?= ?"#, cased: true) {
            guard let e = IntegralReading.expression(found.written) else { return otherwise }
            (y, x, rate, isFunction) = (found.groups[1], found.groups[2], e, true)
        } else if let found = q.takeMaths(after: #"(?:(?<=^|[ .;,:])(\([^()=]*\)|[a-z](?:\^\d|[²³])?|\d[a-z](?:\^\d|[²³])?|1/[a-z](?:\^\d|[²³])?|e\^?\(?-?\w{1,3}\)?|(?:sin|cos|tan|sec|cosec|cot|ln)(?:\^2|²)? ?\(?\d?[a-zθ]\)?) ?)?(?<![\w/^²³)'+-])d([a-zA-Zθ])/d([a-zθ]) ?= ?"#, cased: true) {
            guard let e = IntegralReading.expression(found.written) else { return otherwise }
            (y, x, rate) = (found.groups[2], found.groups[3], e)
            if !found.groups[1].isEmpty {
                guard found.groups[1] != "a", let times = IntegralReading.expression(found.groups[1]) else { return otherwise }
                rate = rate / times
            }
        } else if let found = q.takeMaths(after: #"(?<![\w/^²³)'+-] )(?<![\w/^²³)'+-])d([a-zA-Zθ])/d([a-zθ])(?= ?[+-])"#, cased: true, then: #"= ?"#), let e = IntegralReading.expression(String(found.written.drop { "+ ".contains($0) })) {
            (y, x) = (found.groups[1], found.groups[2])
            guard let place = q.text.range(of: "§ "), let other = IntegralReading.maths(at: q.text.distance(from: q.text.startIndex, to: place.upperBound) + 0, of: q.c) ?? IntegralReading.maths(at: q.text.distance(from: q.text.startIndex, to: place.upperBound) + 1, of: q.c),
                  let right = IntegralReading.expression(String(q.c[other])) else { return otherwise }
            q.c.replaceSubrange(other, with: Array(" § "))
            rate = right - e
        } else if let found = q.takeMaths(after: #"\bgradient(?: function)?(?: of (?:a|the) curve(?: [A-Z])?)?(?: at (?:the|any|a|each) (?:general )?point (?:[A-Z] ?)?\( ?x ?, ?y ?\)(?: on (?:the|a) curve)?)? is (?:given by )?(?!d[a-z]/)"#) ?? q.takeMaths(after: #"\bgradient function (?:of |given by )?(?!d[a-z]/|is\b)"#) ?? q.takeMaths(after: #"\b(?:has|with) (?:a )?gradient (?:of )?(?!d[a-z]/|function\b|at\b)(?=[-\dx(√])"#, then: #"at (?:the|any|a|each|every) (?:general )?point (?:[A-Z] ?)?\( ?x ?, ?y ?\)"#),
                  let e = IntegralReading.expression(found.written), e.contains("x") {
            rate = e
        } else { return otherwise }
        guard y != x, !rate.symbols.contains("d") else { return otherwise }
        // (dN/dt = 5n: whether n is N can't be told.)
        guard !rate.symbols.contains(where: { $0 != y && $0 != x && $0.lowercased() == y.lowercased() }) else { return .nothing }
        rate = Simplify.run(rate)
        // A stationary point: it's on the curve, and the gradient there is 0, which finds a constant in the gradient.
        var flat: (Expr, Expr)?, constant: MathLine?
        let turning = #"(?:has |with |have )?(?:its |an? )?(?:local )?(?:stationary|turning|maximum|minimum|max|min)(?: (?:turning )?point| value)? (?:at|is|of) (?:the point )?(?:with coordinates )?(?:[A-Z] ?)?\( ?"#
        if q.has(#"\b(?:stationary|turning|maximum|minimum) (?:turning )?point\b"#) {
            guard let (a, b) = q.takePair(#"\b"# + turning, #" ?, ?"#, "", ending: #" ?\)"#), let u = IntegralReading.expression(a), let v = IntegralReading.expression(b), u.symbols.isEmpty, v.symbols.isEmpty, !rate.contains(y) else { return otherwise }
            flat = (u, v)
            let there = Simplify.run(rate.substituting(x, with: u)), letters = rate.symbols.subtracting([x])
            if let k = letters.first {
                guard letters.count == 1, let line = PolynomialForm(there, in: k), line.degree == 1 else { return otherwise }
                let found = Simplify.run(-line.coefficient(0) / line.coefficient(1))
                guard found.symbols.isEmpty, found.evaluate()?.isFinite == true else { return otherwise }
                constant = MathLine(.symbol(k), found)
                rate = Simplify.run(rate.substituting(k, with: found))
            } else { guard let slope = there.evaluate(), abs(slope) < 1e-9 else { return .nothing } }
        }
        // The points it goes through.
        // (T and t are two different letters, however the words around them are written.)
        let Y = "(?-i:\(y))", X = "(?-i:\(x))"
        var known: [(x: Expr, y: Expr)] = []
        func value(_ written: String) -> Expr? { IntegralReading.expression(written).flatMap { $0.symbols.isEmpty ? $0 : nil } }
        let own = "(?<![\\w/'(])\(Y) ?= ?", other = "(?<![\\w/'(])\(X) ?= ?"
        if let one = q.takeMaths(after: #"\binitially,? (?:there (?:are|were|is|was) )?"# + own) ?? q.takeMaths(after: own, then: "initially"), let v = value(one.written) { known.append((.zero, v)) }
        for _ in 0..<3 {
            if let (a, b) = q.takePair(own, #",? ?(?:when|at|where|if|for|and)? ?"#, other), let v = value(a), let u = value(b) { known.append((u, v)); continue }
            if let (a, b) = q.takePair(#"(?:(?:when|at|where|if) )?"# + other, #",? ?(?:and|then|where)? ?"#, own), let u = value(a), let v = value(b) { known.append((u, v)); continue }
            if let (a, b) = q.takePair("(?<![\\w'])(?:\(isFunction ? Y : Y + "|f")) ?\\( ?(?!\(X) ?\\))", #" ?\) ?= ?"#, ""), let u = value(a), let v = value(b) { known.append((u, v)); continue }
            if let (a, b) = q.takePair(#"(?:\bpoint )?(?:with coordinates )?(?<![\w'])[A-Z]? ?\( ?"#, #" ?, ?"#, "", ending: #" ?\)"#), let u = value(a), let v = value(b) { known.append((u, v)); continue }
            break
        }
        if q.take(#"\bthrough the origin\b"#) != nil { known.append((.zero, .zero)) }
        if let flat { known.insert((flat.0, flat.1), at: 0) }
        // The gradient at the point it goes through finds a constant in the gradient in the same way.
        if let found = q.takeMaths(after: #"(?:\b(?:and|where) )?\b(?:the )?(?:gradient|slope) (?:of (?:the |this )?(?:curve|tangent)(?: to the curve)? )?at (?:the point )?(?:[A-Z]|this point|that point) (?:is|=|equals) "#, cased: true) ?? q.takeMaths(after: #"\bhas (?:a )?gradient (?:of )?(?=[-\d])"#, then: #"at (?:the point )?(?:[A-Z]\b|this point|that point)"#) {
            guard flat == nil, known.count == 1, !rate.contains(y), let slope = value(found.written), let k = rate.symbols.subtracting([x]).first, rate.symbols.subtracting([x]).count == 1,
                  let line = PolynomialForm(Simplify.run(rate.substituting(x, with: known[0].x)), in: k), line.degree == 1 else { return otherwise ?? .nothing }
            let size = Simplify.run((slope - line.coefficient(0)) / line.coefficient(1))
            guard size.symbols.isEmpty, size.evaluate()?.isFinite == true else { return .nothing }
            constant = MathLine(.symbol(k), size)
            rate = Simplify.run(rate.substituting(k, with: size))
        }
        // "Find the value of k and …": it's said along with the curve.
        var wantsConstant = false, wantsBoth = false
        if let constant, case .symbol(let k)? = constant.parts.first {
            while q.take("(?:,? ?(?:where|and) )?(?<![\\w])\(k) is an? (?:positive |negative |real )?constant\\b") != nil {}
            let found = q.take("(?:\\b(?:[Ff]ind|[Dd]etermine|[Ww]ork out) )?(?:the )?(?:value of )?(?:the constant )?(?<![\\w])\(k)(?![\\w(])(?: and(?: hence)?)?")
            wantsConstant = found != nil
            wantsBoth = found.map { $0[0].range(of: #"\band\b"#, options: .regularExpression) != nil } ?? false
        }
        var conditions: [CalculusQuestions.Condition] = []
        while let found = q.take("(?:,? ?(?:where|for|given that|given|and|with) )?(?<![\\w)])(\(X)|\(Y)) ?(>|<|≥|≤|≠) ?(-?\\d+(?:\\.\\d+)?)(?![\\w)])") { if let limit = Double(found[3]) { conditions.append(.init(letter: found[1], relation: found[2], value: limit)) } }
        // What for.
        var at: Expr?, whenValue: Expr?
        if let found = q.takeMaths(after: "(?<![\\w/'])\(Y) (?:when|at|where) \(X) ?= ?") { guard let v = value(found.written) else { return otherwise }; at = v }
        else if isFunction, let found = q.takeMaths(after: "\\b(?:value of|find) \(Y) ?\\( ?(?=[-\\d])", then: #"\)"#) { guard let v = value(found.written) else { return otherwise }; at = v }
        else if let found = q.takeMaths(after: "(?<![\\w/'])\(X) (?:when|at which|where|for which) \(Y) ?= ?") { guard let v = value(found.written) else { return otherwise }; whenValue = v }
        let wantsCurve = q.has("\\b(?:find|determine|obtain|express|expression for|write down|work out|state|give|calculate)(?: the| an| expression| for| function| equation| of| curve)* \(Y)(?![\\w'/])")
        // "Find k", from two pairs of values.
        let extras = rate.symbols.subtracting([x, y])
        var wantsRate = false
        if constant == nil, known.count == 2, extras.count == 1, let k = extras.first {
            wantsRate = q.take("\\b(?:find|determine|calculate|work out|show) (?:the )?(?:exact )?(?:value of )?(?:the constant )?\(k)(?![\\w(=])(?: ?and(?: hence)?)?") != nil
        }
        let asks = wantsRate || wantsBoth || at != nil || whenValue != nil || isEquation || q.has(#"\bsolve\b|\bequation of (?:the |this )?(?:curve|[A-Z]\b)|\bits equation\b|\bsolution\b"#)
            || wantsCurve
        guard asks || wantsConstant else { return otherwise }
        if !asks, let constant {
            guard q.isDone(words.union([x])), at == nil, whenValue == nil else { return otherwise }
            return CalculusQuestions.made("the constant in the gradient", [constant], [Step(flat == nil ? "Use the gradient at the point" : "The gradient is 0 at a stationary point", "Put its \(x) into d\(y)∕d\(x) and solve.", [constant])])
        }
        q.take("(?<![\\w/'])\(Y)(?: ?\\( ?\(X) ?\\))?(?: explicitly)?(?: (?:in terms|as a function) of \(X)(?! ?=))?(?![\\w'/])")
        q.take("\\b(?:in terms|as a function) of \(X)\\b(?! ?=)")
        while q.take("(?<![\\w/'])\(Y)(?: ?\\( ?\(X) ?\\)|(?: ?= ?f ?\\( ?\(X) ?\\)))?(?![\\w'/(=]| ?=)") != nil {}
        while q.take(#"(?:,? ?where )?(?<![\w])[kcA] is an? (?:positive |arbitrary )?constant\b"#, cased: true) != nil {}
        // (What there's a number of: "the number of rabbits on an island, N".)
        let things = IntegralReading.groups(#"\b[Nn]umber(?: §)? of (?:the )?([a-z]+)"#, in: q.text)?[1] ?? "number"
        guard q.isDone(words.union([x.lowercased(), y.lowercased(), things])), known.count <= 2 else { return otherwise }

        let decimals = IntegralReading.isDecimal(text)
        let extra = rate.symbols.subtracting([x, y])
        guard extra.count <= 1 else { return otherwise }
        guard let (solved, steps, left) = solve(rate, y, x, known.first, conditions) else { return otherwise ?? .nothing }
        var result = solved, working = steps
        var rateConstant: Expr?
        // A second pair of values finds the constant in the equation.
        if known.count == 2 {
            guard let k = extra.first, left == nil else { return .nothing }
            let there = Integration.spread(Simplify.run(result.substituting(x, with: known[1].x)))
            guard let found = Integration.inverse(there, k, known[1].y, near: 1), found.evaluate()?.isFinite == true else { return .nothing }
            working.append(Step("Use the other values to find \(k)", "", [MathLine(there, known[1].y), MathLine(.symbol(k), found)]))
            result = Integration.tidyLogs(Integration.spread(Simplify.run(result.substituting(k, with: found))))
            rateConstant = found
            guard let check = result.substituting(x, with: known[1].x).evaluate(), let want = known[1].y.evaluate(), abs(check - want) < 1e-6 * max(1, abs(want)) else { return .nothing }
        }
        if wantsRate {
            // (With something else to find as well, both would have to be said.)
            guard let k = extra.first, let rateConstant, at == nil, whenValue == nil, !wantsCurve else { return .nothing }
            return CalculusQuestions.told("\(k), from the values given", rateConstant, form, working, name: k, decimals: decimals) ?? .nothing
        }
        let name = isFunction ? "\(y)(\(x))" : y
        let isPlain = !rate.contains(y)
        let question = isPlain ? (isFunction ? "\(name) from \(y)′(\(x))" : "\(y) from d\(y)/d\(x) = \(Format.text(rate))") : "d\(y)/d\(x) = \(Format.text(rate))"
        func shown(_ e: Expr) -> Expr { decimals ? IntegralReading.decimals(e) : e }
        if let at {
            guard !known.isEmpty, let _ = result.substituting(x, with: at).evaluate() else { return .nothing }
            let value = Integration.tidyLogs(Integration.spread(Simplify.run(result.substituting(x, with: at))))
            working.append(Step("Put in \(x) = \(Format.text(shown(at)))", "Put it in place of every \(x).", [MathLine(.symbol(name), shown(result)), MathLine(.symbol(name), value.symbols.isEmpty && value.number == nil ? shown(value) : value)]))
            return CalculusQuestions.told("\(name) when \(x) = \(Format.text(shown(at)))", value, form, working, name: isFunction ? nil : y, decimals: decimals) ?? .nothing
        }
        if let whenValue {
            guard !known.isEmpty, let value = Integration.inverse(result, x, whenValue, near: 1), let size = value.evaluate(), size.isFinite,
                  let check = result.evaluate([x: size]), let want = whenValue.evaluate(), abs(check - want) < 1e-6 * max(1, abs(want)) else { return .nothing }
            working.append(Step("Put in \(name) = \(Format.text(shown(whenValue))) and solve", "Then find \(x) from it.", [MathLine(shown(result), whenValue), MathLine(.symbol(x), shown(value))]))
            return CalculusQuestions.told("\(x) when \(name) = \(Format.text(shown(whenValue)))", value, form, working, name: x, decimals: decimals) ?? .nothing
        }
        guard !form.isRounded else { return .nothing }
        if let power {
            guard constant == nil, !isFunction else { return .nothing }
            let raised = left ?? .power(.symbol(y), .integer(power)), right = left == nil ? Integration.spread(Simplify.run(Simplify.expand(Simplify.run(.power(result, .integer(power)))))) : result
            guard raised == .power(.symbol(y), .integer(power)) else { return .nothing }
            return CalculusQuestions.made(question, [MathLine(raised, shown(right))], working, note: known.isEmpty ? "\(right.contains("A") ? "A" : "c") is any constant." : nil)
        }
        if let constant { working.insert(Step(flat == nil ? "Use the gradient at the point" : "The gradient is 0 at a stationary point", "Put its \(x) into the gradient and solve.", [constant]), at: 0) }
        let answer = left.map { MathLine(shown($0), shown(result)) } ?? MathLine(.symbol(name), known.isEmpty && isPlain ? Integration.withConstant(shown(result), "C") : shown(result))
        return CalculusQuestions.made(question, wantsConstant ? [constant!, answer] : [answer], working, note: known.isEmpty ? (isPlain ? "C is any constant: differentiating it gives 0." : "\(result.contains("A") ? "A" : "c") is any constant.") : nil)
    }

    /// Times, names and places said in words, written as the letters they stand for: "after 5 minutes" as t = 5, "the
    /// temperature" as θ. Nil where the times are in more than one unit, since t is only in one of them.
    private static func plainer(_ input: String) -> String? {
        var text = input
        func change(_ from: String, _ to: String) { text = text.replacingOccurrences(of: from, with: to, options: .regularExpression) }
        change(#"\b[Tt]he ([a-z])-?co-?ordinate of (?:the|a) point (?:[A-Z] )?(?:on (?:the|this) curve |on C )?(?:where|at which|when|with) (?=[a-z] ?=)"#, "$1 when ")
        change(#"\b[Tt]he ([a-z])-?co-?ordinate (?:where|at which|when) (?=[a-z] ?=)"#, "$1 when ")
        change(#"\b(?:crosses|cuts|meets|intersects) the ([xy])-axis at (?:the point )?(?=(?:[A-Z] ?)?\()"#, "passes through ")
        change(#"\b(?:crosses|cuts|meets|intersects) the y-axis (?:at|where) (?:y ?= ?)?(-?\d+(?:\.\d+)?)(?![\d.]*\d)"#, "passes through (0, $1)")
        change(#"\b(?:crosses|cuts|meets|intersects) the x-axis (?:at|where) (?:x ?= ?)?(-?\d+(?:\.\d+)?)(?![\d.]*\d)"#, "passes through ($1, 0)")
        change(#"(?<![\w])([a-zθ] ?= ?-?\d+(?:\.\d+)?) (?=[a-zA-Zθ] ?=)"#, "$1, ")
        change(#"\b(on|of) C\b(?! ?[=+(])"#, "$1 the curve")
        // A curve called C: the letter is its name, not a constant.
        if let name = IntegralReading.groups(#"\b[Cc]urve ([A-Z])\b(?! ?[=+(])"#, in: text)?[1] {
            change("\\b(curve) \(name)\\b", "$1")
            change("(?<![\\w+−=-] )(?<![\\w+−=(-])\(name)(?= (?:passes|goes|has|is|crosses|cuts|meets|at|where|when|with|and|also)\\b| ?[.,?]| ?$)", "the curve")
            change("\\b(on|of|for|that|to) \(name)\\b(?! ?[=+(])", "$1 the curve")
        }
        // What's in proportion to what, as an equation. (Which way it goes is for the values given to say.)
        change(#"\b[Tt]he gradient (?:of (?:a|the) curve )?at (?:any|each|every|the|a) (?:general )?point (?:[A-Z] ?)?\( ?x ?, ?y ?\)(?: on (?:the|a) curve)?,? is (?:directly )?proportional to ([xy](?:²|³|\^\d)?)(?![\w^(])(?=[.,;]| and\b)"#, "dy/dx = k $1")
let noun = #"(?:[a-z]+ (?:of (?:the |a )?[a-z ]{1,25}?)?,? ?)?"#, same = #"(?: of (?:the |a |an )?[a-z ]{1,25}?)?,? is (?:directly )?proportional to \1(?=[.,;]| and\b)"#
        change(#"\b[Tt]he rate at which (?:the |a |an )?"# + noun + #"([A-Zθa-z])(?: ?°C)?,? (?:grows|increases|is increasing|is growing|changes|decreases|is decreasing|decays|falls|is decaying)"# + same, "d$1/dt = k $1")
        change(#"\b[Tt]he rate of (?:change|increase|decrease|growth|decay) of (?:the |a |an )?"# + noun + #"([A-Zθa-z])(?: with respect to (?:time|t)| with time)?"# + same, "d$1/dt = k $1")
        guard let named = IntegralReading.groups(#"d([a-zA-Zθ])/dt"#, in: text) else { return text }
        let y = named[1]
        let unit = #"(?:seconds?|minutes?|mins?|hours?|days?|weeks?|months?|years?)"#
        var units: Set<String> = [], rest = Substring(text)
        while let found = rest.range(of: #"\b"# + unit + #"\b"#, options: .regularExpression) {
            units.insert(String(rest[found].prefix(3)))
            rest = rest[found.upperBound...]
        }
        guard units.count < 2 else { return nil }
        // £15 000 is 15000, and what £V is worth is V.
        change(#"\bto the nearest (?:pound|£|degree|gram|metre|minute|second|hour|day|cm|litre|kg|centimetre)(?: Celsius)?\b"#, "to the nearest whole number")
        change(#"£ ?(?=\d|"# + y + #"(?![\w'/]))"#, "")
        change(#"(?<![\d.,])(\d{1,3})[ ,](\d{3})(?![\d.,]\d|\d)"#, "$1$2")
        // "Initially there are 200 bacteria", where N is the number of bacteria.
        if let things = IntegralReading.groups(#"\b[Nn]umber(?:,? "# + y + #",?)? of (?:the )?([a-z]+)"#, in: text)?[1] ?? (text.range(of: #"\bpopulation\b"#, options: [.regularExpression, .caseInsensitive]) != nil ? "[a-z]+" : nil) {
            let place = #"(?: "# + things + #")?(?: (?:in|on|at) (?:the|a|an) [a-z]+)?(?= ?[.,;]| and\b| after\b| when\b| at\b| ?$)"#
            change(#"\b[Tt]here (?:are|were|is|was) initially (\d+)"# + place, "initially \(y) = $1")
            change(#"\b[Tt]here (?:are|were|is|was) (\d+)"# + place, "\(y) = $1")
            if things != "[a-z]+" { change(#"\bthe number of "# + things + #"(?: (?:in|on|at) (?:the|a|an) [a-z]+)?(?= (?:after|when|at)\b)"#, y) }
        }
        // "Find how long the tank takes to empty."
        if text.range(of: #"\b(?:volume|height|depth|water|liquid)\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            let empty = #"(?:to empty|to be empty|to become empty|to empty completely|to completely empty)(?= ?[.,;?]| ?$)"#
            change(#"\b[Tt]he time (?:taken |it takes |it will take )?for (?:the [a-z]+|it|all the water) "# + empty, "t when \(y) = 0")
            change(#"\b([Ff]ind|[Cc]alculate|[Ww]ork out|[Dd]etermine) (?:the time|how long) (?:the [a-z]+|it) (?:takes|will take) "# + empty, "$1 t when \(y) = 0")
            change(#"\b[Hh]ow long (?:does it take|will it take|it takes|it will take) for (?:the [a-z]+|it) "# + empty, "find t when \(y) = 0")
            change(#"\b[Hh]ow long (?:does|will) (?:the [a-z]+|it) take "# + empty, "find t when \(y) = 0")
            change(#"\b([Ff]ind|[Cc]alculate|[Ww]ork out|[Dd]etermine) (?:the )?(?:time|value of t) when (?:the [a-z]+|it) is empty(?= ?[.,;?]| ?$)"#, "$1 t when \(y) = 0")
        }
        // "Find N initially."
        change(#"\b([Ff]ind (?:the value of )?"# + y + #") initially\b"#, "$1 when t = 0")
        change(#"\b([Ff])ind the (?:time|value of t) (?:when|at which|for which) (?="# + y + #" ?=)"#, "$1ind t when ")
        change(#"\b[Hh]ow long (?:it takes|does it take|it will take|will it take)(?: for (?:the |it)[a-z ]{0,25}?)? to (?:(?:cool|warm|fall|drop|decay|grow|rise|go)(?: up| down)? to|reach|become) (?=\d)"#, "find t when \(y) = ")
        change(#"\b([Ff]ind|[Cc]alculate|[Ww]ork out|[Dd]etermine) find t when"#, "$1 t when")
        // "the temperature of the tea, θ °C, …": what θ is called from then on.
        if let noun = IntegralReading.groups(#"\b(temperature|population|mass|height|depth|volume|radius|amount|concentration|value|size|number)(?: of (?:the |a )?[a-z ]{1,30}?)?,? \(?(?:is )?"# + y + #"(?![\w'/])"#, in: text)?[1] {
            change(#"\bit (?:is|was) (?=\d)"#, "\(y) = ")
            change(#"\b(?:[Tt]he|[Ii]ts) initial "# + noun + #"(?: of (?:the |a )?[a-z ]{1,30}?)? (?:is|was) (?=\d)"#, "initially \(y) = ")
            change(#"\b(?:[Tt]he|[Ii]ts) "# + noun + #"(?: of (?:the |a )?[a-z]+)?(?= (?:after|when|at|is|was|has|falls|reaches|to)\b)(?! of)"#, y)
        }
        else if ["T", "θ"].contains(y), text.range(of: #"\btemperature\b"#, options: .regularExpression) != nil { change(#"\bthe temperature(?: of (?:the |a )?[a-z]+)?(?= (?:after|when|at) )"#, y) }
        change(#"\b(?:[Aa]fter|[Aa]t time) (\d+(?:\.\d+)?) "# + unit + #"\b,?"#, "when t = $1,")
        change(#"\b(\d+(?:\.\d+)?) "# + unit + #" later\b,?"#, "when t = $1,")
        change(#"\b[Tt]he time (?:taken |it takes )?(?:for|until|when|at which) "# + y + #" (?:to reach|reaches|to fall to|falls to|to drop to|to become|is|to be|has fallen to) (?=\d)"#, "t when \(y) = ")
        change(#"\bhow long (?:it takes|does it take|it will take|will it take) for "# + y + #" to (?:reach|fall to|drop to|become|be) (?=\d)"#, "find t when \(y) = ")
        change("(?<![\\w'/])\(y) (?:is|was) (?=\\d)", "\(y) = ")
        // (With its units: 50 grams, 90 °C.)
        change("((?<![\\w'/])\(y) = \\d+(?:\\.\\d+)?) ?(?:grams|g|kg|°C|°|cm|m|metres|litres|mg)\\b", "$1")
        return text
    }

    /// k where dm/dt = −km and m halves (or doubles) every so long: ln 2 over that time.
    private static func halving(_ text: String) -> Outcome? {
        guard text.range(of: #"d[a-zA-Zθ]/dt ?="#, options: .regularExpression) != nil, text.range(of: #"\bhal(?:f|ves|ve|ved)\b|\bdoubles?\b"#, options: .regularExpression) != nil else { return nil }
        var q = Accounted(text)
        let form = CalculusQuestions.form(&q)
        guard form.shape == nil, let found = q.take(#"(?<![\w/^²³)'+-])d([a-zA-Zθ])/dt ?= ?(-?) ?([kλ]|\d+(?:\.\d+)?) ?\1(?![\w^²³(/])(?! ?[+-])"#, cased: true) else { return .nothing }
        let (y, isFalling, k) = (found[1], found[2] == "-", found[3])
        let noun = "(?:the |its )?(?:\(y)|mass|population|amount|number|size|value|sample|it)(?: of [a-z ]{1,25}?)?"
        let finding = "\\b(?:find|calculate|determine|work out|show) "
        // With the number known, it's the time that's wanted.
        if let rate = IntegralReading.expression(k), rate.symbols.isEmpty {
            let change = isFalling ? "(?:halve|be halved|fall to half (?:of )?its (?:initial|original|starting) value)" : "double"
            guard q.take(finding + "(?:the )?(?:exact )?(?:value of )?(?:the )?time (?:taken |it takes |required |needed )?for \(noun) to \(change)\\b") ?? q.take("\\bhow long (?:does it take|it takes|will it take|it will take) for \(noun) to \(change)\\b") ?? (isFalling ? q.take(finding + "(?:the )?(?:exact )?half-?(?: ?life)(?: of (?:the |this )?[a-z]+(?: [a-z]+)?)?") : nil) != nil,
                  q.isDone(words.union(["where", "t", y.lowercased(), "measured", "in"])) else { return .nothing }
            let value = Simplify.run(.function(.ln, .two) / rate)
            return CalculusQuestions.told("t, when it has \(isFalling ? "halved" : "doubled")", value, form,
                                          [Step("Solve the differential equation", "\(y)₀ is what there is at the start.", [MathLine(.symbol("\(y) = \(y)₀ e^(\(isFalling ? "−" : "")\(k)t)"))]),
                                           Step(isFalling ? "Half is left" : "There's twice as much", "\(y) is \(isFalling ? "½" : "2")\(y)₀, so take logs of both sides.", [MathLine(.symbol("\(k)t"), .function(.ln, .two)), MathLine(.symbol("t"), value)])],
                                          name: "t", decimals: IntegralReading.isDecimal(text)) ?? .nothing
        }
        let time = #" ?(?:is |of |every |after |in |takes )?(\d+(?:\.\d+)?) (?:seconds?|minutes?|hours?|days?|weeks?|months?|years?)\b"#
        guard let period = isFalling
            ? q.take(#"\b(?:the |its |a |has a |with a |with )*half-?(?: ?life)(?: of (?:the |this )?[a-z]+(?: [a-z]+)?)?"# + time) ?? q.take("\\b\(noun) (?:is )?(?:halves|halved|to halve)" + time)
            : q.take("\\b\(noun) (?:is )?(?:doubles|doubled)" + time), let T = IntegralReading.expression(period[1]), let size = T.evaluate(), size > 0 else { return .nothing }
        guard q.take(finding + "(?:the )?(?:exact )?(?:value of )?(?:the )?(?:decay )?(?:constant )?\(k)(?![\\w=])") != nil, q.isDone(words.union(["where", "positive", y.lowercased(), "t", k, "constant"])) else { return .nothing }
        let value = Simplify.run(.function(.ln, .two) / T)
        let grown = Expr.symbol("\(y) = \(y)₀ e^(\(isFalling ? "−" : "")\(k)t)")
        return CalculusQuestions.told("\(k), from the time it takes to \(isFalling ? "halve" : "double")", value, form,
                                      [Step("Solve the differential equation", "\(y)₀ is what there is at the start.", [MathLine(grown)]),
                                       Step(isFalling ? "Half is left" : "There's twice as much", "\(y) is \(isFalling ? "½" : "2")\(y)₀ when t = \(Format.text(T)), so take logs of both sides.", [MathLine(.symbol("\(Format.text(T))\(k)"), .function(.ln, .two)), MathLine(.symbol(k), value)])],
                                      name: k, decimals: IntegralReading.isDecimal(text)) ?? .nothing
    }

    /// d²y/dx² integrated twice, with the gradient somewhere and a point to find the two constants.
    private static func twice(_ text: String) -> Outcome? {
        var q = Accounted(text.replacingOccurrences(of: #"d(?:²|\^?2)([a-z])/d([a-z])(?:²|\^?2)"#, with: "SECOND($1,$2)", options: .regularExpression))
        var y = "y", x = "x", isFunction = false
        let form = CalculusQuestions.form(&q)
        guard form.shape == nil, !form.isRounded else { return nil }
        let found: (groups: [String], written: String)
        if let one = q.takeMaths(after: #"SECOND\(([a-z]),([a-z])\) ?= ?"#, cased: true) { (y, x) = (one.groups[1], one.groups[2]); found = (one.groups, one.written) }
        else if let one = q.takeMaths(after: #"(?<![\w'])([fgh])''\( ?([a-z]) ?\) ?= ?"#, cased: true) { (y, x, isFunction) = (one.groups[1], one.groups[2], true); found = (one.groups, one.written) }
        else { return nil }
        guard let second = IntegralReading.expression(found.written), second.symbols.isSubset(of: [x]) else { return nil }
        func value(_ written: String) -> Expr? { IntegralReading.expression(written).flatMap { $0.symbols.isEmpty ? $0 : nil } }
        let slope = "(?<![\\w/'(])d\(y)/d\(x) ?= ?", own = "(?<![\\w/'(])\(y) ?= ?", other = "(?<![\\w/'(])\(x) ?= ?"
        var gradient: (Expr, Expr)?, point: (Expr, Expr)?
        // Both at one place: "When x = 0, dy/dx = 3 and y = 1".
        if !isFunction, let both = IntegralReading.groups("(?:(?:[Ww]hen|[Aa]t|[Ww]here) )?\(x) ?= ?(\\S+?),? (?:then )?(d\(y)/d\(x)|\(y)) ?= ?(\\S+?),? and (d\(y)/d\(x)|\(y)) ?= ?(\\S+?)(?=[,.;]? |[,.;]?$)", in: q.text), both[2] != both[4],
           let a = value(both[1]), let one = value(both[3]), let two = value(both[5]) {
            (gradient, point) = both[2] == y ? ((a, two), (a, one)) : ((a, one), (a, two))
            q = Accounted(q.text.replacingOccurrences(of: both[0], with: " § "))
        } else if !isFunction, let both = IntegralReading.groups("(d\(y)/d\(x)|(?<![\\w/])\(y)) ?= ?(\\S+?),? and (d\(y)/d\(x)|\(y)) ?= ?(\\S+?),? (?:when|at|where) \(x) ?= ?(\\S+?)(?=[,.;]? |[,.;]?$)", in: q.text), both[1] != both[3],
                  let a = value(both[5]), let one = value(both[2]), let two = value(both[4]) {
            (gradient, point) = both[1] == y ? ((a, two), (a, one)) : ((a, one), (a, two))
            q = Accounted(q.text.replacingOccurrences(of: both[0], with: " § "))
        } else {
            if isFunction {
                if let (a, b) = q.takePair("(?<![\\w'])\(y)'\\( ?(?!\(x) ?\\))", #" ?\) ?= ?"#, ""), let u = value(a), let v = value(b) { gradient = (u, v) }
                if let (a, b) = q.takePair("(?<![\\w'])\(y)\\( ?(?!\(x) ?\\))", #" ?\) ?= ?"#, ""), let u = value(a), let v = value(b) { point = (u, v) }
            } else {
                if let (a, b) = q.takePair(slope, #",? ?(?:when|at|where) "#, other), let v = value(a), let u = value(b) { gradient = (u, v) }
                else if let (a, b) = q.takePair("(?:(?:when|at|where) )?" + other, #",? ?"#, slope), let u = value(a), let v = value(b) { gradient = (u, v) }
                if let (a, b) = q.takePair(own, #",? ?(?:when|at|where) "#, other), let v = value(a), let u = value(b) { point = (u, v) }
                else if let (a, b) = q.takePair("(?:(?:when|at|where) )?" + other, #",? ?"#, own), let u = value(a), let v = value(b) { point = (u, v) }
            }
        }
        guard let gradient, let point, q.has("\\b(?:find|determine|obtain|express|work out)(?: the| an| expression| for| function| equation| of)* (?:\(y)(?![\\w'])|curve)") else { return nil }
        q.take("(?<![\\w/'])\(y)(?: ?\\( ?\(x) ?\\))?(?: (?:in terms|as a function) of \(x))?(?![\\w'/])")
        guard q.isDone(words.union([x, y])) else { return nil }
        func next(_ rate: Expr, _ at: (Expr, Expr), _ name: String) -> (Expr, [Step])? {
            guard let (F, working) = Integration.antiderivative(rate, x), F.substituting(x, with: at.0).evaluate()?.isFinite == true else { return nil }
            let c = Integration.tidyLogs(Integration.spread(Simplify.run(at.1 - F.substituting(x, with: at.0))))
            return (Simplify.add([F, c]), working + [Step("Use \(x) = \(Format.text(at.0)) and \(name) = \(Format.text(at.1)) to find the constant", "", [MathLine(.symbol(name), Integration.withConstant(F, "C")), MathLine(.symbol("C"), c)])])
        }
        let label = isFunction ? "\(y)(\(x))" : y, first = isFunction ? "\(y)′(\(x))" : "d\(y)∕d\(x)"
        guard let (slopes, one) = next(second, gradient, first), let (answer, two) = next(slopes, point, label) else { return nil }
        return CalculusQuestions.made("\(label) from its second derivative", [MathLine(.symbol(label), answer)], one + [Step("That's the gradient", "Integrate it again.", [MathLine(.symbol(first), slopes)])] + two)
    }

    /// y in terms of x (without its + C, for a plain integral with no point given), the working, and what the left
    /// side is where it isn't y by itself (y² in a general solution).
    private static func solve(_ rate: Expr, _ y: String, _ x: String, _ point: (x: Expr, y: Expr)?, _ conditions: [CalculusQuestions.Condition]) -> (Expr, [Step], Expr?)? {
        if !rate.contains(y) {
            guard let (F, working) = Integration.antiderivative(rate, x) else { return nil }
            guard let point else { return (F, working, nil) }
            guard let there = F.substituting(x, with: point.x).evaluate() ?? (F.symbols == [x] ? nil : 0), there.isFinite else { return nil }
            let c = Integration.tidyLogs(Integration.spread(Simplify.run(point.y - F.substituting(x, with: point.x))))
            let answer = Simplify.add([F, c])
            let steps = working + [Step(x == "x" ? "Use the point to find C" : "Use the values given to find C", "Put in \(x) = \(Format.text(point.x)) and \(y) = \(Format.text(point.y)).", [MathLine(.symbol(y), Integration.withConstant(F, "C")), MathLine(.symbol("C"), c)]).hinted(nil, "You're told one \(y) and the \(x) that goes with it. Put them both in, and only C is left to find.")]
            return (answer, steps, nil)
        }
        guard let (g, h) = separated(rate, y, x), let (H, _) = Integration.antiderivative(Simplify.run(.power(h, .minusOne)), y), let (rawG, _) = Integration.antiderivative(g, x) else { return nil }
        // ln|x| is ln x on the side of 0 the point is.
        let G = unbarred(rawG, x, point?.x.evaluate() ?? (conditions.first { $0.letter == x }.map { $0.relation.contains("<") ? $0.value - 1 : $0.value + 1 } ?? 1))
        var steps = [Step("Separate the variables", "All the \(y)s on one side and all the \(x)s on the other, then integrate both.", [MathLine(.symbol("∫ \(Format.text(Simplify.run(.power(h, .minusOne)))) d\(y)"), .symbol("∫ \(Format.text(g)) d\(x)")), MathLine(H, Integration.withConstant(G, "c"))])]
        if let point {
            guard let y0 = point.y.evaluate(), let x0 = point.x.evaluate(), H.substituting(y, with: point.y).evaluate()?.isFinite == true, G.substituting(x, with: point.x).evaluate() != nil || !G.symbols.subtracting([x]).isEmpty else { return nil }
            let c = Integration.tidyLogs(Integration.spread(Simplify.run(H.substituting(y, with: point.y) - G.substituting(x, with: point.x))))
            steps.append(Step("Use the values given to find c", "Put in \(x) = \(Format.text(point.x)) and \(y) = \(Format.text(point.y)).", [MathLine(.symbol("c"), c)]))
            guard let found = Integration.inverse(H, y, Simplify.add([G, c]), near: y0) else { return nil }
            let answer = Integration.upright(Integration.tidyLogs(found))
            guard satisfies(answer, rate, y, x, near: x0), let there = answer.substituting(x, with: point.x).evaluate(Dictionary(uniqueKeysWithValues: answer.symbols.subtracting([x]).map { ($0, 0.7) })), abs(there - y0) < 1e-7 * max(1, abs(y0)) else { return nil }
            steps.append(Step("Make \(y) the subject", "", [MathLine(.symbol(y), answer)]))
            return (answer, steps, nil)
        }
        // In general: ln|y| = G + c is y = A e^G, and anything else keeps its c.
        let (times, rest) = Simplify.splitCoefficient(H)
        if case .function(.ln, let inside) = rest {
            var L = inside
            if case .function(.abs, let bare) = inside { L = bare }
            guard let line = PolynomialForm(L, in: y), line.degree == 1 else { return nil }
            let grown = Integration.tidyLogs(Simplify.run(.power(.constant(.e), Integration.spread(Simplify.run(G / .number(times))))))
            let answer = Simplify.add([Simplify.multiply([.symbol("A"), grown]), Simplify.run(-line.coefficient(0) / line.coefficient(1))])
            guard satisfies(answer, rate, y, x, near: 1) else { return nil }
            steps.append(Step("Make \(y) the subject", "e to the power of both sides, with A standing for e^c (or −e^c).", [MathLine(.symbol(y), answer)]))
            return (answer, steps, nil)
        }
        // (Two logs of y: which side of each 0 it's on isn't known.)
        if case .add(let logs) = H, logs.filter({ $0.contains(y) }).count > 1 { return nil }
        let T = Simplify.add([G, .symbol("c")])
        // y² = x² + c: which root isn't known, so it's left squared.
        let power = Simplify.asPower(rest)
        if power.0 == .symbol(y), let n = power.1.number?.integer, n > 0, n % 2 == 0 {
            let right = Integration.withConstant(Integration.spread(Simplify.run(G / .number(times))), "c")
            guard let positive = Integration.inverse(rest, y, right, near: 1), satisfies(positive, rate, y, x, near: 1) else { return nil }
            return (right, steps + [Step("Tidy it up", "", [MathLine(rest, right)])], rest)
        }
        // (y³ = x² + c: three times a constant is still only a constant.)
        if power.0 == .symbol(y), let n = power.1.number?.integer, n > 0 {
            let right = Integration.withConstant(Integration.spread(Simplify.run(G / .number(times))), "c")
            guard let found = Integration.inverse(rest, y, right, near: 1), satisfies(found, rate, y, x, near: 1) else { return nil }
            return (found, steps + [Step("Make \(y) the subject", "", [MathLine(.symbol(y), found)])], nil)
        }
        guard let found = Integration.inverse(H, y, T, near: 1), satisfies(found, rate, y, x, near: 1) else { return nil }
        return (found, steps + [Step("Make \(y) the subject", "", [MathLine(.symbol(y), found)])], nil)
    }

    /// Whether y = Y(x) makes dy/dx what it should be, near a place.
    private static func satisfies(_ Y: Expr, _ rate: Expr, _ y: String, _ x: String, near: Double) -> Bool {
        let slope = Calculus.derivative(Y, x)
        var agreed = 0
        for constant in [0.7, 1.9] {
            var values = Dictionary(uniqueKeysWithValues: Y.symbols.union(rate.symbols).subtracting([x, y]).map { ($0, constant) })
            for step in [0.03, 0.11, 0.23, 0.6, -0.04, -0.12] {
                values[x] = near + step
                guard let there = Y.evaluate(values), let a = slope.evaluate(values) else { continue }
                values[y] = there
                guard let b = rate.evaluate(values) else { continue }
                guard abs(a - b) < 1e-6 * max(1, abs(a), abs(b)) else { return false }
                agreed += 1
            }
        }
        return agreed >= 4
    }

    /// The rate as something in x times something in y. Nil where it isn't.
    private static func separated(_ rate: Expr, _ y: String, _ x: String) -> (Expr, Expr)? {
        // e^(x − y) is e^x × e^−y.
        func opened(_ e: Expr) -> Expr {
            switch e {
            case .power(let base, .add(let terms)) where !base.contains(x) && !base.contains(y): .multiply(terms.map { .power(base, $0) })
            case .multiply(let parts): .multiply(parts.map(opened))
            default: e
            }
        }
        func shared(_ e: Expr) -> (Expr, Expr)? {
            let parts: [Expr] = if case .multiply(let all) = e { all.flatMap { part -> [Expr] in if case .multiply(let more) = part { more } else { [part] } } } else { [e] }
            guard !parts.contains(where: { $0.contains(x) && $0.contains(y) }) else { return nil }
            return (Simplify.run(.multiply(parts.filter { !$0.contains(y) } + [.one])), Simplify.run(.multiply(parts.filter { $0.contains(y) } + [.one])))
        }
        if let found = shared(opened(rate)) { return found }
        // xy + y: taken at one value of each.
        guard rate.symbols == [x, y] else { return nil }
        for (a, b) in [(1, 1), (2, 1), (1, 2), (0, 1), (2, 3), (0, 0)] {
            guard let here = rate.evaluate([x: Double(a), y: Double(b)]), abs(here) > 1e-9 else { continue }
            let g = Simplify.run(rate.substituting(y, with: .integer(b)) / rate.substituting(x, with: .integer(a)).substituting(y, with: .integer(b))), h = Simplify.run(rate.substituting(x, with: .integer(a)))
            guard Integration.isSame(g * h, rate, x) else { return nil }
            return (g, h)
        }
        return nil
    }

    private static func unbarred(_ e: Expr, _ x: String, _ place: Double) -> Expr {
        switch e {
        case .function(.abs, let inside):
            guard inside.contains(x), let sign = inside.evaluate([x: place]), sign != 0 else { return e }
            return sign > 0 ? inside : Integration.spread(Simplify.run(-inside))
        case .function(let function, let inside): return .function(function, unbarred(inside, x, place))
        case .add(let parts): return .add(parts.map { unbarred($0, x, place) })
        case .multiply(let parts): return .multiply(parts.map { unbarred($0, x, place) })
        case .power(let base, let exponent): return .power(unbarred(base, x, place), unbarred(exponent, x, place))
        default: return e
        }
    }
}

extension Accounted {
    /// Two bits of maths with something between them, "y = 3 when x = 1", taken out together.
    mutating func takePair(_ before: String, _ link: String, _ second: String, ending: String = "") -> (String, String)? {
        let text = self.text
        guard let regex = Patterns.expression(pattern: before, options: []) else { return nil }
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text), let one = IntegralReading.maths(at: text.distance(from: text.startIndex, to: whole.upperBound), of: c) else { continue }
            let rest = String(c[one.upperBound...])
            guard let joined = rest.range(of: "^" + link + second.replacingOccurrences(of: #"(?<![\w/'(])"#, with: ""), options: .regularExpression),
                  let two = IntegralReading.maths(at: one.upperBound + rest.distance(from: rest.startIndex, to: joined.upperBound), of: c) else { continue }
            var end = two.upperBound
            if !ending.isEmpty {
                let after = String(c[end...])
                guard let closed = after.range(of: "^" + ending, options: .regularExpression) else { continue }
                end += after.distance(from: after.startIndex, to: closed.upperBound)
            }
            let found = (String(c[one]), String(c[two]))
            c = Array(c[..<text.distance(from: text.startIndex, to: whole.lowerBound)]) + Array(" § ") + Array(c[end...])
            return found
        }
        return nil
    }
}
