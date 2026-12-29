import Foundation

/// Dividing polynomials, the remainder and factor theorems, partial fractions, and what the discriminant says.
enum PurePolynomials {
    private typealias Q = PureQuestion

    // MARK: Division

    /// "Divide 2x³ − 3x² + 4x − 5 by (x − 1)", "Find the quotient and remainder when …"
    static func division(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 1 || (q.sentences.count == 2 && q.given[0].contains("divided by")) else { return nil }
        // "Given that x⁴ + 5x² − 6 is divided by x² + 2, find the quotient and the remainder": said the other way round.
        var ask = q.ask
        let told = q.sentences.count == 2 ? q.given[0] + ", " + q.ask : ask
        if let turned = Q.whole(#"(?:given that |when |if )?(.+ is divided by .+?),? ((?:find|work out|calculate|determine|state|write down) the quotient(?:,? and (?:the )?remainder)?)"#, told) { ask = turned[2] + " when " + turned[1] } else if q.sentences.count == 2 { return nil }
        var isFraction = false, wantsQuotient = true, wantsRemainder = true
        let sides: (String, String)
        if let found = Q.whole(#"(?:use (?:algebraic |long |polynomial )*division to )?divide (.+) by (.+?)(?:,? (?:using|by) (?:algebraic |long |polynomial )*division)?"#, ask) {
            sides = (found[1], found[2])
        } else if let found = Q.whole(#"(?:find|work out|calculate|determine|state|what (?:is|are)) the quotient(,? and (?:the )?remainder)?,? when (.+) is divided by (.+)"#, ask) {
            sides = (found[2], found[3])
            wantsRemainder = !found[1].isEmpty
        } else if let found = Q.whole(#"(?:work out |calculate |simplify |find )?([^÷]+)÷([^÷]+)"#, ask) {
            sides = (found[1], found[2])
        } else if let found = Q.whole(#"(?:simplify|write) (\(.+\)) ?/ ?(\([^()]+\))(?: as a (?:mixed fraction|polynomial and a (?:proper )?fraction))?"#, ask) {
            sides = (found[1], found[2])
            isFraction = true
        } else { return nil }
        guard let top = q.polynomial(sides.0), let bottom = q.polynomial(sides.1), top.x == bottom.x, let a = Polynomial(top.expr, in: top.x), let b = Polynomial(bottom.expr, in: top.x),
              b.degree >= 1, a.degree >= b.degree, b.coefficients.filter({ !$0.isZero }).count > 1, let (quotient, remainder) = a.divided(by: b) else { return nil }
        // (Where top and bottom share a factor it's a fraction to cancel, which is done elsewhere.)
        if isFraction, Polynomial.gcd(a, b).degree > 0 { return nil }
        wantsQuotient = true
        let steps = working(a, b, quotient)
        let whole = quotient.expr
        let question = "(\(Format.text(a.expr))) ÷ (\(Format.text(b.expr)))"
        if remainder.isZero || !wantsRemainder { return Pure.told(question, [MathLine(whole)], steps, note: remainder.isZero ? "It divides exactly." : nil) }
        let rest = Step("Read off the remainder", "What's left, \(Format.text(remainder.expr)), has no \(Format.text(Simplify.power(.symbol(top.x), .integer(b.degree)))) in it, so it can't be divided any further.",
                        [MathLine(a.expr, .add([.multiply([b.expr, whole]), remainder.expr]))]).hinted(nil, "Stop when the highest power left is smaller than the one you're dividing by.")
        if isFraction { return Pure.told(question, [MathLine(mixed(quotient, remainder, b))], steps + [rest]) }
        return Pure.told(question, [MathLine(.symbol("\(Format.text(whole)) remainder \(Format.text(remainder.expr))"))], steps + [rest])
    }

    /// 2x² − x + 3 − 2/(x − 1)
    private static func mixed(_ quotient: Polynomial, _ remainder: Polynomial, _ divisor: Polynomial) -> Expr {
        let over: Expr = remainder.degree == 0 ? .multiply([.number(.exact(remainder.leading)), .power(divisor.expr, .minusOne)]) : .multiply([remainder.expr, .power(divisor.expr, .minusOne)])
        let parts: [Expr] = if case .add(let terms) = quotient.expr { terms } else { [quotient.expr] }
        return .add(parts + [over])
    }

    /// Long division a term at a time: what the first terms divide to, and what that leaves.
    private static func working(_ top: Polynomial, _ bottom: Polynomial, _ quotient: Polynomial) -> [Step] {
        var left = top, steps: [Step] = []
        let x = top.variable
        func term(_ c: Rational, _ k: Int) -> Expr { Simplify.multiply([.number(.exact(c)), Simplify.power(.symbol(x), .integer(k))]) }
        for k in stride(from: quotient.degree, through: 0, by: -1) where !quotient.coefficient(k).isZero {
            let piece = term(quotient.coefficient(k), k)
            let taken = Simplify.expand(.multiply([piece, bottom.expr]))
            guard let next = Polynomial(Simplify.expand(left.expr - taken), in: x) else { break }
            steps.append(Step("\(Format.text(term(left.leading, left.degree))) ÷ \(Format.text(term(bottom.leading, bottom.degree))) = \(Format.text(piece))",
                              "Multiply \(Format.text(bottom.expr)) by \(Format.text(piece)) and take it away.", [MathLine(.symbol("(\(Format.text(left.expr))) − (\(Format.text(taken)))"), next.expr)])
                .hinted("Work out \(Format.text(term(left.leading, left.degree))) ÷ \(Format.text(term(bottom.leading, bottom.degree)))", "That's the next part of the answer. Multiply the whole of what you're dividing by by it, and take that away."))
            left = next
        }
        return steps
    }

    // MARK: The remainder and factor theorems

    /// What makes a linear divisor zero: 1/2 for 2x − 1.
    private static func root(of divisor: (expr: Expr, x: String)) -> Rational? {
        guard let line = Polynomial(divisor.expr, in: divisor.x), line.degree == 1 else { return nil }
        return line.coefficient(0).negated / line.leading
    }

    /// The working for f(2).
    private static func substitution(_ expr: Expr, _ x: String, _ value: Rational, _ name: String = "f") -> MathLine {
        let put = expr.substituting(x, with: .number(.exact(value)))
        return MathLine(.symbol("\(name)(\(Format.number(.exact(value))))"), .symbol(written(expr, x, value)), Simplify.run(put))
    }

    /// 2(3)³ − 5(3) + 1: the sum with the number written in.
    private static func written(_ expr: Expr, _ x: String, _ value: Rational) -> String {
        guard let form = PolynomialForm(expr, in: x) else { return Format.text(expr) }
        let number = "(\(Format.number(.exact(value))))", digits = Array("⁰¹²³⁴⁵⁶⁷⁸⁹")
        var result = ""
        for k in stride(from: form.degree, through: 0, by: -1) {
            let c = Simplify.run(form.coefficient(k))
            if c.isZero { continue }
            let isNegative = c.number?.isNegative == true || { if case .multiply(let parts) = c { parts.first?.number?.isNegative == true } else { false } }()
            let size = isNegative ? Simplify.run(-c) : c
            let raised = k == 0 ? "" : number + (k == 1 ? "" : String(String(k).compactMap { $0.wholeNumberValue.map { digits[$0] } }))
            var piece = size.isOne && k > 0 ? raised : Format.text(size)
            if !(size.isOne && k > 0) { if case .add = size, k > 0 { piece = "(\(piece))" }; piece += raised }
            result += result.isEmpty ? (isNegative ? "−" : "") + piece : (isNegative ? " − " : " + ") + piece
        }
        return result
    }

    /// One thing said about a polynomial: that it comes to `value` where the divisor is zero.
    private struct Fact { var expr: Expr, x: String, at: Rational, value: Expr, divisor: Expr, isFactor: Bool }

    /// "(x − 3) is a factor of x³ + ax² − 5x + 6", "When f(x) is divided by (x − 1) the remainder is 4", "f(2) = 5"
    private static func facts(in sentence: String, _ q: PureQuestion) -> [Fact]? {
        func fact(_ divisor: String, _ of: String, _ value: String?) -> Fact? {
            guard let line = q.polynomial(divisor), line.expr.symbols == [line.x], let at = root(of: line), let whole = q.polynomial(of), whole.x == line.x, whole.expr != line.expr else { return nil }
            var result = Expr.zero
            if let value { guard let number = q.exactMaths(value), !number.contains(line.x) else { return nil }; result = Simplify.run(number) }
            return Fact(expr: whole.expr, x: line.x, at: at, value: result, divisor: line.expr, isFactor: value == nil)
        }
        func all(_ facts: [Fact?]) -> [Fact]? { let found = facts.compactMap { $0 }; return found.count == facts.count ? found : nil }
        let sentence = sentence.replacingOccurrences(of: #"\b(?:there is|(?:it )?leaves|it has) no remainder\b"#, with: "the remainder is 0", options: [.regularExpression, .caseInsensitive])
        // "(2x − 1) is a factor of f(x) and that when f(x) is divided by (x + 2) the remainder is 0": two things in one sentence.
        if let m = Q.whole("(.+?),? and (?:that )?((?:when .+ is divided by|the remainder when|.+ is (?:also )?a factor of|.+ is divisible by) .+|[a-zA-Z]\\(-?[0-9/]+\\) ?= ?[^=]+)", sentence), let one = facts(in: m[1], q), let two = facts(in: m[2].replacingOccurrences(of: " is also ", with: " is "), q) { return one + two }
        let of = #"(?:the (?:polynomial|expression|function|cubic|cubic polynomial) )?"#
        if let m = Q.whole(#"(.+?) and (.+?) are (?:both |the |two )?(?:linear )?factors of "# + of + "(.+)", sentence) { return all([fact(m[1], m[3], nil), fact(m[2], m[3], nil)]) }
        if let m = Q.whole(#"(.+?) is a (?:linear )?factor of "# + of + "(.+)", sentence) { return all([fact(m[1], m[2], nil)]) }
        let leaves = #"(?:,? (?:and )?(?:the remainder is|leaves (?:a |the )?remainder(?: of)?|gives (?:a |the )?remainder(?: of)?|has (?:a |the )?remainder(?: of)?|there is a remainder of|it leaves (?:a )?remainder(?: of)?)) "#
        if let m = Q.whole(of + #"(.+?) (?:is divisible by|has a factor(?: of)?) (.+?) and"# + leaves.replacingOccurrences(of: "(?:,? (?:and )?(?:", with: " (?:(?:") + #"(.+?) (?:when|on being|if) divided by (.+)"#, sentence) {
            return all([fact(m[2], m[1], nil), fact(m[4], m[1], m[3])])
        }
        if let m = Q.whole(of + "(.+?)" + leaves.replacingOccurrences(of: "(?:,? (?:and )?(?:", with: " (?:(?:") + #"(.+?) when (?:it is )?divided by (.+?) and is divisible by (.+)"#, sentence) {
            return all([fact(m[3], m[1], m[2]), fact(m[4], m[1], nil)])
        }
        if let m = Q.whole(of + #"(.+?) (?:has (?:linear |two |the )*factors?(?: of)?|is (?:exactly )?divisible by(?: both)?|can be divided exactly by) (\S.*?\)|[^()]+?)(?: and (?:by )?(\S.+))?"#, sentence) {
            return all([fact(m[2], m[1], nil)] + (m[3].isEmpty ? [] : [fact(m[3], m[1], nil)]))
        }
        if let m = Q.whole("(?:when )?" + of + #"(.+?) is divided by (.+?)"# + leaves + #"(.+?)(?:,? and when (?:it|f\(x\)|p\(x\)) is divided by (.+?)"# + leaves + "(.+))?", sentence) {
            return all([fact(m[2], m[1], m[3])] + (m[4].isEmpty ? [] : [fact(m[4], m[1], m[5])]))
        }
        if let m = Q.whole(#"the remainder when "# + of + #"(.+?) is divided by (.+?) is (.+)"#, sentence) { return all([fact(m[2], m[1], m[3])]) }
        if let m = Q.whole(of + #"(.+?) has (?:a )?remainder (?:of )?(.+?) when (?:it is )?divided by (.+)"#, sentence) { return all([fact(m[3], m[1], m[2])]) }
        if let m = Q.whole(#"([a-zA-Z])\((-?\d+(?:/\d+)?)\) ?= ?(.+)"#, sentence), let function = q.functions[m[1]], let at = q.rational(m[2]), let value = q.exactMaths(m[3]) {
            return [Fact(expr: Simplify.expand(Simplify.run(function.rule)), x: function.letter, at: at, value: value, divisor: .symbol(m[1]), isFactor: false)]
        }
        if let m = Q.whole(#"([a-z]) ?= ?(-?\d+(?:/\d+)?) is a (?:root|solution) of (?:the equation )?(.+?) ?= ?0"#, sentence), let at = q.rational(m[2]), let whole = q.polynomial(m[3]), whole.x == m[1] {
            return [Fact(expr: whole.expr, x: m[1], at: at, value: .zero, divisor: Simplify.run(.symbol(m[1]) - .number(.exact(at))), isFactor: true)]
        }
        return nil
    }

    static func remainder(_ q: PureQuestion) -> Problem? {
        let text = q.sentences.joined(separator: " ").lowercased()
        guard text.contains("remainder") || text.contains("factor") || text.contains("divisible") || text.contains("divided") || (!q.functions.isEmpty && q.sentences.count > 1) || text.contains("root of") else { return nil }
        // "Find the remainder when x³ − 4x² + 3x + 7 is divided by (x − 2)"
        if q.sentences.count == 1, let m = Q.whole(#"(?:find|work out|calculate|determine|state|write down|what is) the remainder(?: obtained)? when (?:the (?:polynomial|expression|function|cubic) )?(.+?) is divided by (.+)"#, q.ask),
           let whole = q.polynomial(m[1]), let by = q.polynomial(m[2]), whole.x == by.x, whole.expr.symbols == [whole.x], by.expr.symbols == [by.x] {
            guard let at = root(of: by) else {
                guard let a = Polynomial(whole.expr, in: whole.x), let b = Polynomial(by.expr, in: whole.x), a.degree >= b.degree, let (quotient, rest) = a.divided(by: b) else { return nil }
                return Pure.told("the remainder", [MathLine(rest.expr)], working(a, b, quotient))
            }
            guard let value = Simplify.run(whole.expr.substituting(whole.x, with: .number(.exact(at)))).number?.rational else { return nil }
            return Pure.told("the remainder when \(Format.text(whole.expr)) is divided by \(Format.text(by.expr))", nil, value,
                             [Step("Find where the divisor is zero", "Put what you're dividing by equal to 0 and solve it.", [MathLine(by.expr, .zero), MathLine(.symbol(whole.x), .number(.exact(at)))]),
                              Step("Put that value in", "What comes out is the remainder. By the remainder theorem, dividing f(\(whole.x)) by \(Format.text(by.expr)) leaves f(\(Format.number(.exact(at)))).", [substitution(whole.expr, whole.x, at)])])
        }
        // "Show that (x + 2) is not a factor of x³ − 3x + 1"
        if q.sentences.count == 1, let m = Q.whole(#"(?:show|prove|verify) that (.+?) is not (a factor of .+)"#, q.ask), let found = facts(in: m[1] + " is " + m[2], q), found.count == 1, found[0].expr.symbols == [found[0].x] {
            let fact = found[0], name = functionName(q)
            guard let value = Simplify.run(fact.expr.substituting(fact.x, with: .number(.exact(fact.at)))).number, !value.isZero else { return nil }
            return Pure.told("(\(Format.text(fact.divisor))) as a factor", [MathLine(.symbol("\(name)(\(Format.number(.exact(fact.at))))"), .number(value), suffix: "so (\(Format.text(fact.divisor))) isn't a factor")],
                             [Step("Put in the value that makes \(Format.text(fact.divisor)) zero", "By the factor theorem, it's only a factor if this comes to 0.", [substitution(fact.expr, fact.x, fact.at, name)])])
        }
        // "Show that (x + 2) is a factor of x³ + 4x² + x − 6"
        if q.sentences.count == 1, let m = Q.whole(#"(?:show|prove|verify) that (.+)"#, q.ask), let found = facts(in: m[1], q), found.allSatisfy({ $0.isFactor && $0.expr.symbols == [$0.x] }) {
            var steps: [Step] = [], names: [String] = []
            for fact in found {
                guard Simplify.run(fact.expr.substituting(fact.x, with: .number(.exact(fact.at)))).isZero else { return nil }
                steps.append(Step("Put in the value that makes \(Format.text(fact.divisor)) zero", "By the factor theorem, it's a factor if this comes to 0.", [substitution(fact.expr, fact.x, fact.at, functionName(q))]))
                names.append("(\(Format.text(fact.divisor)))")
            }
            let first = found[0]
            return Pure.told(names.joined(separator: " and ") + " as a factor", [MathLine(.symbol("\(functionName(q))(\(Format.number(.exact(first.at))))"), .zero, suffix: found.count == 1 ? "so \(names[0]) is a factor" : "and \(functionName(q))(\(Format.number(.exact(found[1].at)))) = 0, so both are factors")], steps)
        }
        // The rest have something given first.
        // ("Show that (x − 2) is a factor of f(x). Hence factorise f(x) completely", or both in one sentence: shown first, then used.)
        var known: [Fact] = [], shown: [Step] = [], given = q.given, ask = q.ask
        if q.sentences.count == 1, let m = Q.whole(#"((?:show|prove|verify) that .+?),? and (?:hence |then |so )?((?:fully |completely )?(?:factori[sz]e|solve|express|write|find) .+)"#, ask) { (given, ask) = ([m[1]], m[2]) }
        for sentence in given {
            let claim = Q.whole(#"(?:show|prove|verify) that (.+)"#, sentence)
            guard let more = facts(in: claim?[1] ?? sentence, q) else { return nil }
            known += more
            for fact in more where claim != nil {
                guard fact.isFactor, fact.expr.symbols == [fact.x] else { return nil }
                shown.append(Step("Put in the value that makes \(Format.text(fact.divisor)) zero", "By the factor theorem, it's a factor if this comes to 0.", [substitution(fact.expr, fact.x, fact.at, functionName(q))]))
            }
        }
        guard !known.isEmpty else { return nil }
        let letters = known.reduce(into: Set<String>()) { $0.formUnion($1.expr.symbols.subtracting([$1.x]).union($1.value.symbols)) }
        if letters.isEmpty {
            // What's given is only a help ("Given that (x − 2) is a factor of f(x), solve f(x) = 0"), as long as it's true.
            guard known.allSatisfy({ fact in Simplify.run(fact.expr.substituting(fact.x, with: .number(.exact(fact.at))) - fact.value).isZero }) else { return nil }
            guard var found = askedOf(ask, q) else { return nil }
            found.lead = shown + found.lead
            return found
        }
        guard shown.isEmpty else { return nil }
        // "Show that a + b = 7", where one thing is known about two letters.
        if known.count == 1, letters.count == 2, let m = Q.whole(#"(?:show|prove) that (.+)"#, q.ask), let claim = q.equation(m[1]), claim.left.symbols.union(claim.right.symbols) == letters {
            let fact = known[0], put = Simplify.expand(Simplify.run(fact.expr.substituting(fact.x, with: .number(.exact(fact.at)))))
            let side = Simplify.expand(Simplify.run(put - fact.value)), other = Simplify.expand(Simplify.run(claim.left - claim.right))
            guard let first = letters.sorted().first, let a = PolynomialForm(side, in: first), let b = PolynomialForm(other, in: first), a.degree == 1, b.degree == 1, let top = Simplify.run(a.coefficient(1)).number?.rational, let bottom = Simplify.run(b.coefficient(1)).number?.rational,
                  let times = top / bottom, Simplify.expand(Simplify.run(side - Simplify.multiply([.number(.exact(times)), other]))).isZero else { return nil }
            let name = "\(functionName(q))(\(Format.number(.exact(fact.at))))"
            return Pure.told("what a factor or a remainder says", [MathLine(claim.left, claim.right)], [
                Step("Use \(name) = \(Format.text(fact.value))", "Put \(fact.x) = \(Format.number(.exact(fact.at))) in.", [MathLine(.symbol(written(fact.expr, fact.x, fact.at)), fact.value), MathLine(put, fact.value)]),
                Step("Tidy it up", "Get it into the form you're asked to show.", [MathLine(claim.left, claim.right)])])
        }
        guard letters.count <= 2, let wanted = q.names(in: q.ask) ?? shownNames(q.ask), Set(wanted) == letters else { return nil }
        let names = letters.sorted()
        var steps: [Step] = [], equations: [Equation] = [], rows: [[Rational]] = []
        for (index, fact) in known.enumerated() {
            let put = Simplify.expand(Simplify.run(fact.expr.substituting(fact.x, with: .number(.exact(fact.at)))))
            let name = "\(functionName(q))(\(Format.number(.exact(fact.at))))"
            steps.append(Step(fact.isFactor ? "\(Format.text(fact.divisor)) is a factor, so \(name) = 0" : "Use \(name) = \(Format.text(fact.value))",
                              "Put \(fact.x) = \(Format.number(.exact(fact.at))) in.", [MathLine(.symbol(written(fact.expr, fact.x, fact.at)), fact.value), MathLine(put, fact.value)])
                .hinted(index > 0 ? "Do the same with the other thing you're told" : fact.isFactor ? "Use the factor theorem" : "Use the remainder theorem",
                        "Put in the \(fact.x) that makes the divisor zero. " + (fact.isFactor ? "For a factor, that gives 0." : "That gives the remainder.")))
            let equation = Equation(left: put, right: fact.value), side = Simplify.expand(Simplify.run(put - fact.value))
            equations.append(equation)
            var row: [Rational] = [], rest = side
            for name in names {
                guard let line = PolynomialForm(side, in: name), line.degree <= 1, let number = Simplify.run(line.coefficient(1)).number?.rational else { row = []; break }
                row.append(number)
                rest = Simplify.run(rest.substituting(name, with: .zero))
            }
            if !row.isEmpty, let constant = rest.number?.rational { rows.append(row + [constant.negated]) }
        }
        if rows.count == known.count, let values = Pure.solved(rows) {
            let answers = zip(names, values).map { MathLine(.symbol($0), .number(.exact($1))) }
            steps.append(Step(names.count == 1 ? "Solve for \(names[0])" : "Solve the two equations together", names.count == 1 ? "Get \(names[0]) on its own." : "Make one letter match in both, then add or subtract the equations to get rid of it.", answers))
            guard zip(names, values).allSatisfy({ !q.allowed([.number(.exact($1))], for: $0).isEmpty }) else { return nil }
            return Pure.told(names.joined(separator: " and "), Pure.together(wanted.compactMap { name in answers.first { $0.parts[0] == .symbol(name) } }), steps)
        }
        // One letter squared, or worse: solved like any equation.
        guard names.count == 1, equations.count == 1, let (values, inner) = ExactEquations.exact(equations[0], names[0]), !values.isEmpty else { return nil }
        let kept = q.allowed(values, for: names[0])
        guard !kept.isEmpty else { return nil }
        return Pure.told(names[0], kept.map { MathLine(.symbol(names[0]), $0) }, steps + inner)
    }

    /// What the question calls its function: g, or f where it hasn't got a name.
    private static func functionName(_ q: PureQuestion) -> String { q.functions.count == 1 ? q.functions.keys.first ?? "f" : "f" }

    /// "Show that a = 3": the letter it's about, for the working to end on.
    private static func shownNames(_ ask: String) -> [String]? {
        Q.whole(#"show that ([a-zA-Z]) ?= ?-?[\d/]+"#, ask).map { [$0[1]] }
    }

    /// "factorise f(x) completely", "solve the equation f(x) = 0": the ordinary question, with f(x) put in.
    private static func askedOf(_ ask: String, _ q: PureQuestion) -> Problem? {
        if let m = Q.whole(#"(?:fully |completely )?factori[sz]e (.+?)(?: fully| completely| as far as possible)?"#, ask) ?? Q.whole(#"(?:express|write) (.+?) as (?:a |the )?product of (?:\w+ )?(?:linear |real )?factors"#, ask), let whole = q.polynomial(m[1]), whole.expr.symbols.count == 1 {
            return Problem(kind: .factorise(whole.expr), text: "Factorise " + Format.text(whole.expr), usesDecimals: false)
        }
        if let m = Q.whole(#"(?:solve|find (?:all )?(?:the )?(?:exact )?(?:real )?(?:roots|solutions) (?:of|to)) (?:the equation )?(.+)"#, ask), let equation = q.equation(m[1]), equation.left.symbols.union(equation.right.symbols).count == 1 {
            return Problem(kind: .solve([equation], unknowns: []), text: "", usesDecimals: false)
        }
        return nil
    }

    /// "Express x³ + x² − 10x + 8 as a product of three linear factors"
    static func factors(_ q: PureQuestion) -> Problem? {
        // "Factorise f(x) completely", where the question says what f(x) is.
        if q.sentences.count == 1, !q.functions.isEmpty, let m = Q.whole(#"(?:fully |completely )?factori[sz]e (?:fully |completely )?([a-zA-Z]\([a-z]\))(?: completely| fully)?(?:,? as (?:a |the )?product of (?:\w+ )?(?:linear )?factors)?|(?:express|write) ([a-zA-Z]\([a-z]\)) as (?:a |the )?product of (?:its |two |three |four |\d )?(?:linear |real )?factors"#, q.ask),
           let whole = q.polynomial(m[1] + m[2]) {
            return Problem(kind: .factorise(whole.expr), text: "Factorise " + Format.text(whole.expr), usesDecimals: false)
        }
        guard q.sentences.count == 1, let m = Q.whole(#"(?:express|write) (.+?) as (?:a |the )?product of (?:its |two |three |four |\d )?(?:linear |real )?factors"#, q.ask), let whole = q.polynomial(m[1]), whole.expr.symbols.count == 1 else { return nil }
        return Problem(kind: .factorise(whole.expr), text: "Factorise " + Format.text(whole.expr), usesDecimals: false)
    }

    // MARK: Partial fractions and other identities

    /// "Express … in partial fractions": what's to be split.
    static func askedInPartialFractions(_ ask: String, _ q: PureQuestion) -> Expr? {
        guard let m = Q.whole(#"(?:express|write|split|resolve|decompose|give|find) (?:the (?:fraction|expression|function) )?(.+?)(?:,)? (?:in|as|into|in terms of|as a sum of|as the sum of) (?:its |a sum of |the sum of |two |three )?partial fractions"#, ask) ?? Q.whole(#"(?:find|write down) the partial fractions? (?:of|for|decomposition of) (.+)"#, ask) else { return nil }
        return q.exactMaths(m[1])
    }

    /// "Express (3 − 4√x)²/√x in the form 9x^(−1/2) + Ax^(1/2) + B", "… can be written in the form 2x^p − x^q. Find p and q": powers of x matched one by one.
    static func inPowers(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count <= 2 else { return nil }
        let text = q.sentences.count == 1 ? q.ask : q.given[0]
        guard let m = Q.whole(#"(?:(?:express|write|show that|given that) )?(.+?) (?:can be (?:written|expressed) )?(?:in the form|as) (.+)"#, text), let left = q.exactMaths(m[1]).map(PureBinomial.powersTidied), let right = q.exactMaths(m[2]).map(PureBinomial.powersTidied), left.symbols.count == 1, let x = left.symbols.first, right.contains(x) else { return nil }
        let unknown = right.symbols.subtracting([x])
        if q.sentences.count == 2 { guard let names = q.names(in: q.ask), Set(names).isSubset(of: unknown) else { return nil } }
        guard !unknown.isEmpty, !left.containsFunction, !right.containsFunction, let all = PureBinomial.series(left, x, upTo: Rational(40)), all.upTo == nil, all.terms.count >= 2, all.terms.keys.contains(where: { !$0.isInteger || $0 < Rational(0) }) else { return nil }
        var rest: [(Rational, Rational)] = []
        for (power, times) in all.terms { guard let size = times.number?.rational else { return nil }; rest.append((power, size)) }
        rest.sort { $1.0 < $0.0 }
        let multiplied = rest
        // Each part of the form: what's in front, and the power.
        var values: [String: Rational] = [:], waiting: [(Expr, Expr)] = [], written: [(Expr, Expr)] = []
        func parts(_ expr: Expr) -> [Expr] { expr.isSumOfTerms.map { $0.flatMap(parts) } ?? [expr] }
        for part in parts(right) {
            var front: [Expr] = [], power = Expr.zero
            func factors(_ expr: Expr) -> [Expr] { if case .multiply(let inside) = expr { inside.flatMap(factors) } else { [expr] } }
            for factor in factors(part) {
                if factor == .symbol(x) { power = Simplify.run(power + .one) } else if case .power(let base, let raised) = factor, base == .symbol(x) { power = Simplify.run(power + raised) } else { guard !factor.contains(x) else { return nil }; front.append(factor) }
            }
            written.append((Simplify.run(.multiply(front + [.one])), power))
        }
        guard written.count == rest.count else { return nil }
        func settle(_ expr: Expr, _ value: Rational) -> Bool {
            if let number = expr.number?.rational { return number == value }
            guard expr.symbols.count == 1, let name = expr.symbols.first, let form = Polynomial(Simplify.expand(expr), in: name), form.degree == 1, let found = (value - form.coefficient(0)).flatMap({ $0 / form.leading }), values[name] == nil || values[name] == found else { return false }
            values[name] = found
            return true
        }
        // Powers that are numbers first, then a power that's a letter by the number in front, then what's left over.
        for (front, power) in written {
            guard let raised = power.number?.rational else { waiting.append((front, power)); continue }
            guard let index = rest.firstIndex(where: { $0.0 == raised }), settle(front, rest[index].1) else { return nil }
            rest.remove(at: index)
        }
        var last: [(Expr, Expr)] = []
        for (front, power) in waiting {
            guard let number = front.number?.rational else { last.append((front, power)); continue }
            let fits = rest.indices.filter { rest[$0].1 == number }
            guard fits.count == 1, settle(power, rest[fits[0]].0) else { return nil }
            rest.remove(at: fits[0])
        }
        if let (front, power) = last.first { guard last.count == 1, rest.count == 1, settle(front, rest[0].1), settle(power, rest[0].0) else { return nil }; rest = [] }
        guard rest.isEmpty, Set(values.keys) == unknown else { return nil }
        // (Written as powers, as the form is: 9x^(−1/2), not 9/√x.)
        func shown(_ power: Rational, _ size: Rational) -> Expr {
            if power < Rational(0), power.isInteger, m[2].contains("/" + x) { return .multiply([.number(.exact(size)), .power(.symbol(x), .number(.exact(power)))]) }
            let raised = power == Rational(1) ? x : "\(x)^(\(Format.number(.exact(power))))"
            let letter = Expr.symbol(power.isInteger && power > Rational(1) ? Format.text(.power(.symbol(x), .number(.exact(power)))) : raised)
            return power.isZero ? .number(.exact(size)) : (size == Rational(1) ? letter : .multiply([.number(.exact(size)), letter]))
        }
        let steps = [Step("Multiply out and divide each part", "√\(x) is \(x) to the power ½, and dividing takes the powers away.", [MathLine(left, .add(multiplied.map { shown($0.0, $0.1) }))])]
        let letters = values.sorted { $0.key < $1.key }.map { MathLine(.symbol($0.key), .number(.exact($0.value))) }
        if q.sentences.count == 2 { let names = q.names(in: q.ask) ?? []; return Pure.told(names.joined(separator: " and "), Pure.together(letters.filter { line in names.contains { line.parts[0] == .symbol($0) } }), steps + [Step("Match it with the form", "Compare the powers, and the numbers in front.", letters)]) }
        let put = values.reduce(right) { $0.substituting($1.key, with: .number(.exact($1.value))) }
        let terms = written.compactMap { front, power -> Expr? in
            guard let size = values.reduce(front, { $0.substituting($1.key, with: .number(.exact($1.value))) }).evaluate(), let raised = Simplify.run(values.reduce(power) { $0.substituting($1.key, with: .number(.exact($1.value))) }).number?.rational,
                  let term = multiplied.first(where: { $0.0 == raised }), abs(term.1.double - size) < 1e-9 else { return nil }
            return shown(raised, term.1)
        }
        guard terms.count == written.count, !put.isZero else { return nil }
        return Pure.told(Format.text(left), [MathLine(terms.count == 1 ? terms[0] : .add(terms))], steps + [Step("Match it with the form", "Compare the powers, and the numbers in front.", letters)], note: letters.map { Format.text($0.parts[0]) + " = " + Format.text($0.parts[1]) }.joined(separator: ", ") + ".")
    }

    static func identity(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count <= 2 else { return nil }
        if q.sentences.count == 1, let whole = askedInPartialFractions(q.ask, q) { return partial(whole) }
        // "(3x + 5)/((x + 1)(x + 2)) = A/(x + 1) + B/(x + 2)", with letters to find.
        var stated: Equation?, isForm = false, wanted: [String] = [], claim: (name: String, value: Rational)?
        // (An e that's asked for is a letter like the others, not 2.718…: it's worked out under another name.)
        func freed(_ text: String) -> String { wanted.contains("e") && !text.contains("E") ? text.replacingOccurrences(of: #"(?<![A-Za-z])e(?![A-Za-z^]| \^)"#, with: "E", options: .regularExpression) : text }
        // "find the values of B and C and show that A = 0"
        var ask = q.ask
        if let m = Q.whole(#"(.+?),? and (?:show|prove|verify) that ([A-Za-z]) ?= ?([-−]?\d+)"#, ask), let value = q.rational(m[3]) { (ask, claim) = (m[1], (m[2], value)) }
        if q.sentences.count == 2, let names = q.names(in: ask), case () = (wanted = names + (claim.map { [$0.name] } ?? [])), let equation = q.equation(PureQuestion.withoutDecimals(freed(q.given[0]))) {
            stated = equation
        } else if q.sentences.count == 2, let names = q.names(in: ask), let m = Q.whole(#"(?:given that )?(.+?) (?:can be|is|may be) (?:written|expressed) (?:in the form|as) (.+)"#, q.given[0]), case () = (wanted = names + (claim.map { [$0.name] } ?? [])),
                  let left = q.exactMaths(freed(m[1])), let right = q.exactMaths(freed(m[2])), right.symbols.subtracting(left.symbols) == Set(wanted.map { $0 == "e" ? "E" : $0 }) {
            stated = Equation(left: left, right: right)
        // "Find the values of A, B, C and D when … is written in the form …"
        } else if q.sentences.count == 1, let m = Q.whole(#"(.+?),? (?:when|if|given that) (.+?) (?:can be|is|may be) (?:written|expressed) (?:in the form|as) (.+)"#, ask), let names = q.names(in: m[1]), case () = (wanted = names),
                  let left = q.exactMaths(freed(m[2])), let right = q.exactMaths(freed(m[3])), right.symbols.subtracting(left.symbols) == Set(wanted.map { $0 == "e" ? "E" : $0 }) {
            stated = Equation(left: left, right: right)
        } else if q.sentences.count == 1, let m = Q.whole(#"(?:find|work out|determine|calculate) (?:the )?(?:values? of )?(?:the )?(?:constants? )?((?:[A-Za-z], )*[A-Za-z](?:,? and [A-Za-z])?) (?:such that|so that|if|for which|given that|in the identity|where) (.+)"#, q.ask), let equation = q.equation(PureQuestion.withoutDecimals(m[2])) {
            stated = equation
            wanted = m[1].replacingOccurrences(of: "and", with: ",").split(whereSeparator: { ", ".contains($0) }).map(String.init)
        } else if let m = Q.whole(#"(?:express|write|show that) (.+?) (?:can be (?:written|expressed) )?in the form (.+)"#, q.sentences.count == 1 ? q.ask : q.given[0]) {
            guard let left = q.exactMaths(m[1]), let right = q.exactMaths(m[2]) else { return nil }
            let unknown = right.symbols.subtracting(left.symbols)
            if q.sentences.count == 2 { guard let names = q.names(in: q.ask), Set(names) == unknown else { return nil } }
            stated = Equation(left: left, right: right)
            isForm = true
            wanted = unknown.sorted()
        }
        guard let stated, !wanted.isEmpty, Set(wanted).count == wanted.count, claim == nil || wanted.last == claim?.name else { return nil }
        let isFreed = wanted.contains("e") && stated.right.contains("E")
        if isFreed { wanted = wanted.map { $0 == "e" ? "E" : $0 } }
        let letters = stated.left.symbols.union(stated.right.symbols), others = letters.subtracting(wanted)
        if claim == nil, !isFreed, let found = tried(stated, wanted, others, isForm) { return found }
        // (Only fractions here: brackets to multiply out and match, and the square to complete, have their own ways.)
        guard others.count == 1, let x = others.first, Set(wanted).isSubset(of: letters), stated.left.contains(x), stated.right.contains(x),
              wanted.allSatisfy({ $0.first?.isUppercase == true }) && !isForm || Engine.hasSymbolicDenominator(Simplify.run(stated.left)) || Engine.hasSymbolicDenominator(Simplify.run(stated.right)) else { return nil }
        guard let (values, steps) = matched(stated, wanted, x) else { return nil }
        // (What was to be shown has to be what comes out.)
        if let claim { guard values.last == claim.value else { return nil } }
        let answers = zip(wanted, values).map { MathLine(.symbol(isFreed && $0 == "E" ? "e" : $0), .number(.exact($1))) }
        guard !isForm else {
            // The form with the numbers in.
            let terms: [Expr] = if case .add(let parts) = stated.right { parts } else { [stated.right] }
            let put = terms.map { term in Simplify.run(zip(wanted, values).reduce(term) { $0.substituting($1.0, with: .number(.exact($1.1))) }) }.filter { !$0.isZero }
            return Pure.told(Format.text(stated.left), [MathLine(put.count == 1 ? put[0] : .add(put))], steps)
        }
        return Pure.told(answers.map { Format.text($0.parts[0]) }.joined(separator: ", "), Pure.together(answers), isFreed ? steps.map(named) : steps)
    }

    /// The steps with E called e again, as the question has it.
    private static func named(_ step: Step) -> Step {
        var step = step
        step.lines = step.lines.map { line in
            var line = line
            line.parts = line.parts.map { $0.substituting("E", with: .symbol("e")) }
            return line
        }
        return step
    }

    /// 4x³ − 12x² − 15x + 50 as (x + 2)(ax + b)²: a bracket that comes more than once, found by trying whole numbers.
    private static func tried(_ stated: Equation, _ wanted: [String], _ others: Set<String>, _ isForm: Bool) -> Problem? {
        guard others.count == 1, let x = others.first, wanted.count <= 2, let whole = Polynomial(Simplify.expand(Simplify.run(stated.left)), in: x), whole.degree == 3 || whole.degree == 4,
              case .multiply(let factors) = stated.right, factors.count >= 2, factors.contains(where: { factor in
                  if case .power(let base, .number(let n)) = factor { return n.integer ?? 0 >= 2 && base.isSumOfTerms != nil && base.contains(x) && wanted.allSatisfy { base.contains($0) } }
                  return false
              }) else { return nil }
        let points = [0.0, 1, -1, 2, 3, -3], left = points.compactMap { whole.expr.evaluate([x: $0]) }
        guard left.count == points.count else { return nil }
        // (What x is multiplied by is taken as positive: (2x − 5)² is (5 − 2x)² too.)
        let isTimes = wanted.map { name in factors.contains { if case .power(let base, _) = $0 { PolynomialForm(base, in: x)?.coefficient(1).contains(name) == true } else { false } } }
        let ranges = isTimes.map { $0 ? Array(1...12) : Array(-40...40) }
        var found: [[Int]] = []
        for a in ranges[0] {
            for b in ranges.count > 1 ? ranges[1] : [0] {
                var values = [wanted[0]: Double(a)]
                if ranges.count > 1 { values[wanted[1]] = Double(b) }
                let fits = zip(points, left).allSatisfy { point, value in
                    values[x] = point
                    return stated.right.evaluate(values).map { abs($0 - value) < 1e-6 } ?? false
                }
                if fits { found.append(ranges.count > 1 ? [a, b] : [a]) }
            }
        }
        guard found.count == 1 else { return nil }
        let answers = zip(wanted, found[0]).map { MathLine(.symbol($0), .integer($1)) }
        let put = Expr.multiply(factors.map { factor in
            guard case .power(let base, let n) = factor else { return Simplify.run(zip(wanted, found[0]).reduce(factor) { $0.substituting($1.0, with: .integer($1.1)) }) }
            return .power(Simplify.run(zip(wanted, found[0]).reduce(base) { $0.substituting($1.0, with: .integer($1.1)) }), n)
        })
        let steps = [Step("Factorise it", "Divide by the bracket you know, then factorise what's left.", [MathLine(whole.expr, put)])]
        return Pure.told(Format.text(whole.expr), isForm ? [MathLine(put)] : Pure.together(answers), steps, note: isForm ? answers.map(\.text).joined(separator: ", ") : nil)
    }

    /// The letters that make both sides the same for every x: multiplied through by what's under the line, then matched power by power.
    private static func matched(_ equation: Equation, _ unknowns: [String], _ x: String) -> ([Rational], [Step])? {
        func bottoms(_ expr: Expr) -> [Expr] {
            let terms: [Expr] = if case .add(let parts) = Simplify.run(expr) { parts } else { [Simplify.run(expr)] }
            return terms.map { Simplify.numeratorAndDenominator($0).1 }.filter { $0.contains(x) }
        }
        let all = bottoms(equation.left) + bottoms(equation.right)
        // The least that every bottom goes into.
        var common = Polynomial([Rational(1)], variable: x)
        for bottom in all {
            guard let next = Polynomial(Simplify.expand(bottom), in: x) else { return nil }
            let shared = Polynomial.gcd(common, next)
            guard let (rest, zero) = next.divided(by: shared), zero.isZero, let product = Polynomial(Simplify.expand(.multiply([common.expr, rest.expr])), in: x) else { return nil }
            common = product
        }
        /// A side times the common bottom, multiplied out term by term.
        func cleared(_ side: Expr) -> (whole: Expr, parts: [Expr])? {
            let terms: [Expr] = if case .add(let parts) = Simplify.run(side) { parts } else { [Simplify.run(side)] }
            var parts: [Expr] = []
            for term in terms {
                let (top, bottom) = Simplify.numeratorAndDenominator(term)
                guard let under = Polynomial(Simplify.expand(bottom), in: x), let (times, zero) = common.divided(by: under), zero.isZero else { return nil }
                parts.append(times.degree == 0 && times.leading == Rational(1) ? top : .multiply([top, factorised(times)]))
            }
            return (Simplify.expand(Simplify.add(parts.map { Simplify.expand($0) })), parts)
        }
        guard let left = cleared(equation.left), let right = cleared(equation.right), let form = PolynomialForm(Simplify.expand(left.whole - right.whole), in: x) else { return nil }
        var rows: [[Rational]] = []
        for k in 0...form.degree {
            let part = Simplify.expand(Simplify.run(form.coefficient(k)))
            if part.isZero { continue }
            var row: [Rational] = [], rest = part
            for name in unknowns {
                guard let line = PolynomialForm(part, in: name), line.degree <= 1, let number = Simplify.run(line.coefficient(1)).number?.rational else { return nil }
                row.append(number)
                rest = Simplify.run(rest.substituting(name, with: .zero))
            }
            guard let constant = rest.number?.rational else { return nil }
            rows.append(row + [constant.negated])
        }
        guard let values = Pure.solved(rows) else { return nil }
        var steps = [Step("Multiply both sides by \(Format.text(factorised(common)))", "That clears the fractions.", [MathLine(left.parts.count == 1 ? Simplify.expand(left.parts[0]) : left.whole, right.parts.count == 1 ? right.parts[0] : .add(right.parts))]).hinted("Multiply both sides by the whole bottom", "That clears the fractions. Each letter is left with the brackets it didn't have under it.")]
        // A value of x that makes a bracket zero leaves one letter at a time.
        var lines: [MathLine] = []
        for root in common.rationalRoots {
            let l = Simplify.run(left.whole.substituting(x, with: .number(.exact(root)))), r = Simplify.run(right.whole.substituting(x, with: .number(.exact(root))))
            if r.symbols.count == 1 || l.symbols.count + r.symbols.count == 1 { lines.append(MathLine(l, r, suffix: "when \(x) = \(Format.number(.exact(root)))")) }
        }
        if !lines.isEmpty { steps.append(Step("Put in the values that make a bracket zero", "Each one leaves only one letter.", lines)) }
        if lines.count < unknowns.count { steps.append(Step("Match the powers of \(x)", "The two sides are the same for every \(x), so there's the same number of each power on both.", [MathLine(left.whole, collected(right.whole, x))])) }
        steps.append(Step("Work out each letter", "Solve the equations you have now.", zip(unknowns, values).map { MathLine(.symbol($0), .number(.exact($1))) }))
        return (values, steps)
    }

    /// (A + B)x + (2A − B)
    private static func collected(_ expr: Expr, _ x: String) -> Expr {
        guard let form = PolynomialForm(expr, in: x) else { return expr }
        let parts = stride(from: form.degree, through: 0, by: -1).compactMap { k -> Expr? in
            let c = Simplify.run(form.coefficient(k))
            if c.isZero { return nil }
            return k == 0 ? c : .multiply([c, Simplify.power(.symbol(x), .integer(k))])
        }
        return parts.count == 1 ? parts[0] : .add(parts)
    }

    /// The brackets of a polynomial with nothing done to its size: (x + 1)²(x − 1).
    private static func factorised(_ polynomial: Polynomial) -> Expr {
        let (factors, remaining, _) = Engine.factorPolynomial(polynomial)
        guard !factors.isEmpty else { return polynomial.expr }
        var counts: [(Expr, Int)] = []
        for factor in factors { if let index = counts.firstIndex(where: { $0.0 == factor }) { counts[index].1 += 1 } else { counts.append((factor, 1)) } }
        var parts = counts.map { $0.1 == 1 ? $0.0 : Expr.power($0.0, .integer($0.1)) }
        if remaining.degree > 0 || remaining.leading != Rational(1) { parts.insert(remaining.expr, at: 0) }
        // (Whatever came out, it has to be the same thing.)
        let product: Expr = parts.count == 1 ? parts[0] : .multiply(parts)
        return Simplify.expand(product - polynomial.expr).isZero ? product : polynomial.expr
    }

    static func partial(_ whole: Expr) -> Problem? {
        guard whole.symbols.count == 1, let x = whole.symbols.first else { return nil }
        let (rawTop, rawBottom) = Simplify.numeratorAndDenominator(Simplify.run(whole))
        guard let top = Polynomial(Simplify.expand(rawTop), in: x), let bottom = Polynomial(Simplify.expand(rawBottom), in: x), bottom.degree >= 2, !top.isZero, Polynomial.gcd(top, bottom).degree == 0 else { return nil }
        // The factors of the bottom: as they're written, taken further where they go further.
        var factors: [(Polynomial, Int)] = [], number = Rational(1)
        func add(_ polynomial: Polynomial, _ times: Int) -> Bool {
            var left = polynomial
            for root in polynomial.rationalRoots {
                guard let line = Polynomial([root.negated * Rational(root.denominator) ?? Rational(0), Rational(root.denominator)] as [Rational], variable: x) as Polynomial? else { return false }
                while let (rest, zero) = left.divided(by: line), zero.isZero, left.degree > 0 {
                    if let index = factors.firstIndex(where: { $0.0 == line }) { factors[index].1 += times } else { factors.append((line, times)) }
                    left = rest
                }
            }
            if left.degree == 0 { guard let scale = left.leading.power(times), let next = number * scale else { return false }; number = next; return true }
            guard left.degree == 2 else { return false }
            if let index = factors.firstIndex(where: { $0.0 == left }) { factors[index].1 += times } else { factors.append((left, times)) }
            return true
        }
        let written: [Expr] = if case .multiply(let parts) = rawBottom { parts } else { [rawBottom] }
        for part in written {
            let (base, exponent) = Simplify.asPower(part)
            if let value = part.number?.rational { guard let next = number * value else { return nil }; number = next; continue }
            guard let polynomial = Polynomial(Simplify.expand(base), in: x), let times = exponent.number?.integer, times > 0, add(polynomial, times) else { return nil }
        }
        guard factors.reduce(0, { $0 + $1.1 }) >= 2, factors.reduce(0, { $0 + $1.0.degree * $1.1 }) <= 5 else { return nil }
        // The top over the brackets, once the number under the line has gone into it.
        guard let scale = Rational(1) / number, let over = Polynomial(Simplify.expand(.multiply([.number(.exact(scale)), top.expr])), in: x) else { return nil }
        var steps: [Step] = [], whole: Polynomial?, proper = over
        if over.degree >= bottom.degree {
            guard let under = Polynomial(Simplify.expand(.multiply(factors.map { .power($0.0.expr, .integer($0.1)) })), in: x), let (quotient, rest) = over.divided(by: under) else { return nil }
            (whole, proper) = (quotient, rest)
            steps.append(Step("Divide first", "The top's highest power is as big as the bottom's, so there's a whole part to take out.", [MathLine(.multiply([over.expr, .power(under.expr, .minusOne)]), mixed(quotient, rest, under))]))
        }
        guard !proper.isZero else { return nil }
        // A over each bracket, one for each power of it, and Ax + B over a quadratic.
        var names = ["A", "B", "C", "D", "E", "F"][...], unknowns: [String] = [], parts: [(String, Expr, Expr)] = []
        for (factor, times) in factors {
            for power in 1...times {
                let under = power == 1 ? factor.expr : Expr.power(factor.expr, .integer(power))
                for k in stride(from: factor.degree - 1, through: 0, by: -1) {
                    guard let name = names.popFirst() else { return nil }
                    unknowns.append(name)
                    parts.append((name, Simplify.power(.symbol(x), .integer(k)), under))
                }
            }
        }
        func sum(_ value: (String) -> Expr) -> [Expr] {
            var result: [Expr] = [], index = 0
            while index < parts.count {
                let under = parts[index].2
                var tops: [Expr] = []
                while index < parts.count, parts[index].2 == under {
                    let part = Simplify.multiply([value(parts[index].0), parts[index].1])
                    if !part.isZero { tops.append(part) }
                    index += 1
                }
                if tops.isEmpty { continue }
                let top = tops.count == 1 ? tops[0] : Expr.add(tops)
                if let number = top.number { result.append(.multiply([.number(number), .power(under, .minusOne)])) } else { result.append(.multiply([top, .power(under, .minusOne)])) }
            }
            return result
        }
        let form = sum { .symbol($0) }
        let fraction = Expr.multiply([proper.expr, .power(.multiply(factors.map { $0.1 == 1 ? $0.0.expr : .power($0.0.expr, .integer($0.1)) }), .minusOne)])
        steps.append(Step("Write it with a letter over each bracket", factors.contains { $0.1 > 1 } ? "A bracket that's squared needs one over it and one over its square." : "Each bracket goes under a letter of its own, and the letters are found next.", [MathLine(fraction, .add(form))]))
        guard let (values, working) = matched(Equation(left: fraction, right: .add(form)), unknowns, x) else { return nil }
        steps += working
        let known = Dictionary(uniqueKeysWithValues: zip(unknowns, values))
        var answer = sum { .number(.exact(known[$0]!)) }
        if let whole, !whole.isZero { answer = (whole.expr.isSumOfTerms ?? [whole.expr]) + answer }
        // It has to be the same as the question, wherever it's tried.
        let result: Expr = answer.count == 1 ? answer[0] : .add(answer)
        guard [0.37, 5.3, -7.9].allSatisfy({ t in
            guard let a = rawTop.evaluate([x: t]), let b = rawBottom.evaluate([x: t]), let c = result.evaluate([x: t]) else { return false }
            return abs(a / b - c) < 1e-7 * max(1, abs(c))
        }) else { return nil }
        return Pure.told(Format.text(.multiply([rawTop, .power(rawBottom, .minusOne)])) + " in partial fractions", [MathLine(result)], steps)
    }

    // MARK: The discriminant

    /// The discriminant itself, how many roots there are, and what a letter must be for the roots to be equal, real or not there.
    private static let discriminantHow = "The discriminant is b squared, minus four times a times c."

    static func discriminant(_ q: PureQuestion) -> Problem? {
        let lower = q.sentences.joined(separator: " ").lowercased()
        guard lower.contains("discriminant") || lower.contains("4ac") || lower.contains("root") || lower.contains("solution") || lower.contains("tangent") || lower.contains("intersect") || lower.contains("meet") else { return nil }
        let equation = #"(?:the )?(?:quadratic )?(?:equation |expression |function |quadratic )?"#
        // The number itself.
        if q.sentences.count == 1, let m = Q.whole(#"(?:find|work out|calculate|state|write down|evaluate|what is) (?:the value of )?(?:the discriminant|b\^\(2\) ?- ?4ac)(?: of| for)? "# + equation + "(.+)", q.ask) {
            guard let (a, b, c, x) = quadratic(m[1], q), let value = Simplify.run(b * b - .integer(4) * a * c).number?.rational else { return nil }
            return Pure.told("the discriminant of \(Format.text(standard(a, b, c, x)))", nil, value, [parts(a, b, c), Step("Work out b² − 4ac", "", [MathLine(.symbol(sum(a, b, c)), .number(.exact(value)))]).hinted("Work out the discriminant", discriminantHow)])
        }
        let real = #"(?:distinct |different |real |separate )*"#
        if q.sentences.count == 1, let m = Q.whole(#"(?:how many|(?:find|state|write down|determine|work out|what is) the number of) ("# + real + #")(?:roots|solutions) (?:does |do |of |to |are there (?:to|of) |has )?"# + equation + #"(.+?)(?: have| has)?"#, q.ask) {
            guard let (a, b, c, x) = quadratic(m[2], q), let value = Simplify.run(b * b - .integer(4) * a * c).number?.rational else { return nil }
            let working = [parts(a, b, c), Step("Work out b² − 4ac", "", [MathLine(.symbol(sum(a, b, c)), .number(.exact(value)))]).hinted("Work out the discriminant", discriminantHow)]
            let answer = value.isZero ? "1" : (value < Rational(0) ? "0" : "2")
            let why = value.isZero ? "It's zero, so there's one repeated root." : (value < Rational(0) ? "It's negative, so there are no real roots." : "It's positive, so there are two different real roots.")
            return Pure.told("the number of real roots of \(Format.text(standard(a, b, c, x))) = 0", [MathLine(.integer(Int(answer)!))], working + [Step("See what that says", why).hinted("Decide how many real roots that means", "More than 0 means two different ones. Exactly 0 means one, repeated. Less than 0 means none.")], note: value.isZero ? "One repeated root (equal roots)." : (value < Rational(0) ? "No real roots." : "Two distinct real roots."))
        }
        // What a letter has to be.
        guard let (asked, condition) = letterAsked(q), let (left, isQuadratic, kind) = condition else { return nil }
        let letters = left.symbols
        guard letters.contains(asked), letters.count == 2, let x = letters.subtracting([asked]).first, let form = PolynomialForm(Simplify.expand(Simplify.run(left)), in: x), form.degree == 2 else { return nil }
        let a = Simplify.run(form.coefficient(2)), b = Simplify.run(form.coefficient(1)), c = Simplify.run(form.coefficient(0))
        let d = Simplify.expand(Simplify.run(b * b - .integer(4) * a * c))
        guard d.symbols == [asked] else { return nil }
        var steps = [parts(a, b, c)]
        let relation = switch kind { case .equal: "="; case .distinct: ">"; case .real: "≥"; case .none: "<" }
        let why = switch kind { case .equal: "Equal roots mean the discriminant is zero."; case .distinct: "Two different real roots mean the discriminant is more than zero."; case .real: "Real roots mean the discriminant isn't negative."; case .none: "No real roots means the discriminant is less than zero." }
        steps.append(Step("Say what b² − 4ac must be", why, [MathLine(.symbol(sum(a, b, c)), .zero, relation: relation), MathLine(d, .zero, relation: relation)]).hinted("Say what the discriminant has to be", why + " " + discriminantHow))
        // Where the x² goes, it isn't a quadratic any more.
        var flat: [Expr] = []
        if a.contains(asked) { guard let (zeros, _) = ExactEquations.exact(Equation(left: a, right: .zero), asked) else { return nil }; flat = zeros }
        if kind == .equal {
            guard let (values, inner) = ExactEquations.exact(Equation(left: d, right: .zero), asked) else { return nil }
            steps += inner
            var kept = values.filter { value in !flat.contains { abs(($0.evaluate() ?? 0) - (value.evaluate() ?? 1)) < 1e-12 } }
            if kept.count < values.count { steps.append(Step("Leave out what takes the \(x)² away", "With \(asked) = \(flat.map(Format.text).joined(separator: ", ")) it isn't a quadratic.", kept.map { MathLine(.symbol(asked), $0) })) }
            kept = q.allowed(kept, for: asked)
            guard !kept.isEmpty else { return nil }
            return Pure.told(asked, kept.map { MathLine(.symbol(asked), $0) }, steps, approximation: decimals(kept, asked))
        }
        guard let found = PureInequalities.solve([.init(left: d, relation: relation, right: .zero)], asked), !found.lines.isEmpty else { return nil }
        steps += found.steps
        var ends = found.lines, note: String?
        for value in flat {
            guard let v = value.evaluate(), let isIn = d.evaluate([asked: v]).map({ kind == .none ? $0 < -1e-12 : (kind == .real ? $0 >= -1e-12 : $0 > 1e-12) }) else { return nil }
            // What's left without the x²: a straight line has one root, unless its x has gone as well.
            let slope = b.evaluate([asked: v]) ?? 0, constant = c.evaluate([asked: v]) ?? 0
            let text = Format.text(value)
            if kind == .none, abs(slope) < 1e-12, abs(constant) > 1e-12, !isIn, !isQuadratic {
                // kx² + 4kx + 3 = 0 has no roots when k = 0 either: 3 = 0 never holds.
                guard let index = ends.firstIndex(where: { touches($0, value, asked) }) else { return nil }
                ends[index] = including(ends[index], value, asked)
                steps.append(Step("Try \(asked) = \(text) on its own", "Then there's no \(x) left, and \(Format.text(Simplify.run(c.substituting(asked, with: value)))) = 0 is never true: no roots there either.", [ends[index]]))
            } else if isIn, kind == .distinct || (kind == .real && isQuadratic) {
                note = "\(asked) can't be \(text), or it isn't a quadratic."
                // (Said with the answer, on the stretch it's in.)
                if ends.count == 1 { ends[0].suffix = "(\(asked) ≠ \(text))" } else { ends = [MathLine(.symbol(ends.map(\.text).joined(separator: " or ")), suffix: "(\(asked) ≠ \(text))")] }
            }
        }
        if !q.positive.isEmpty || !q.negative.isEmpty || !q.whole.isEmpty || !q.nonZero.isEmpty { return nil }
        return Pure.told("the values of \(asked)", ends, steps, note: note)
    }

    private enum Roots { case equal, distinct, real, none }

    /// Which letter is to be found, and what's said about the roots of which equation.
    private static func letterAsked(_ q: PureQuestion) -> (String, (Expr, Bool, Roots)?)? {
        let ask = #"(?:find|work out|determine|state|calculate|obtain|what (?:is|are)) (?:the )?(?:set of |range of |exact |two |possible )*(?:possible )?(?:values? )?(?:of )?(?:the constant )?([a-zA-Z])"#
        func condition(_ text: String) -> (Expr, Bool, Roots)? {
            let has = #",? (?:has|have|having) "#
            let ending: [(String, Roots)] = [(#"(?:two )?(?:equal|repeated|coincident)(?: real)? (?:roots?|solutions?)|(?:exactly |only )?one (?:real |repeated |distinct )*(?:root|solution)|a (?:repeated|double) (?:real )?root|two equal(?: real)? roots"#, .equal),
                                             (#"no real (?:roots?|solutions?)|no (?:roots|solutions)"#, .none), (#"(?:two |2 )?(?:distinct |different )(?:real )?(?:roots|solutions)|two (?:real )?(?:distinct |different )(?:real )?(?:roots|solutions)|two real (?:roots|solutions)"#, .distinct),
                                             (#"real (?:roots|solutions)|at least one real (?:root|solution)"#, .real)]
            for (words, kind) in ending {
                if let m = Q.whole(#"(?:the )?(quadratic )?(?:equation )?(.+?)"# + has + "(?:" + words + ")(?: (?:for|in) [a-z])?", text), let equation = q.equation(m[2]) {
                    return (equation.left - equation.right, !m[1].isEmpty, kind)
                }
            }
            // A line and a curve, put equal to each other.
            let line = #"(?:the )?(?:straight )?(?:line|curve)(?: [a-zA-Z])?(?: with equation|:)? y ?= ?(.+?)"#
            let meets: [(String, Roots)] = [(#" (?:is a tangent to|touches|is tangent to|meets|intersects)"#, .equal), (#" (?:does not (?:meet|intersect|cross|touch)|never (?:meets|intersects|crosses))"#, .none), (#" (?:intersects|meets|crosses|cuts)"#, .distinct)]
            for (words, kind) in meets {
                let tail = kind == .equal ? "(?: at (?:exactly |only )?one point)?" : (kind == .distinct ? " (?:at|in) two (?:distinct |different )?points" : "")
                if let m = Q.whole(line + words + #" (?:the )?(?:curve|parabola|line)?(?: [a-zA-Z])?(?: with equation|:)? ?y ?= ?(.+?)"# + tail, text), let a = q.maths(m[1]), let b = q.maths(m[2]) {
                    // ("meets" on its own says nothing about how often.)
                    if kind == .equal, words.contains("meets"), text.lowercased().contains("meets") || text.lowercased().contains("intersects"), !text.lowercased().contains("one point") { continue }
                    return (b - a, true, kind)
                }
            }
            return nil
        }
        if q.sentences.count == 1, let m = Q.whole(ask + #" (?:for which|such that|so that|if|given that|when) (.+)"#, q.ask) { return (m[1], condition(m[2])) }
        if q.sentences.count == 2, let m = Q.whole(ask, q.ask) { return (m[1], condition(q.given[0])) }
        return nil
    }

    private static func touches(_ line: MathLine, _ value: Expr, _ name: String) -> Bool { line.text.contains(Format.text(value)) }

    /// The same stretch with one of its ends taken in.
    private static func including(_ line: MathLine, _ value: Expr, _ name: String) -> MathLine {
        var line = line
        if line.parts.count == 2 { line.relation = line.relation == "<" ? "≤" : (line.relation == ">" ? "≥" : line.relation); return line }
        let end = Format.text(value), text = line.text
        if text.hasPrefix(end + " <") { return MathLine(.symbol(end + " ≤" + text.dropFirst(end.count + 2))) }
        if text.hasSuffix("< " + end) { return MathLine(.symbol(text.dropLast(end.count + 2) + "≤ " + end)) }
        return line
    }

    private static func quadratic(_ text: String, _ q: PureQuestion) -> (Expr, Expr, Expr, String)? {
        let side: Expr
        if text.contains("=") { guard let equation = q.equation(PureQuestion.withoutDecimals(text)) else { return nil }; side = equation.left - equation.right } else { guard let expr = q.exactMaths(text) else { return nil }; side = expr }
        let tidy = Simplify.expand(Simplify.run(side))
        guard tidy.symbols.count == 1, let x = tidy.symbols.first, let form = PolynomialForm(tidy, in: x), form.degree == 2 else { return nil }
        return (form.coefficient(2), form.coefficient(1), form.coefficient(0), x)
    }

    private static func standard(_ a: Expr, _ b: Expr, _ c: Expr, _ x: String) -> Expr {
        Simplify.add([Simplify.multiply([a, Simplify.power(.symbol(x), .two)]), Simplify.multiply([b, .symbol(x)]), c])
    }

    private static func parts(_ a: Expr, _ b: Expr, _ c: Expr) -> Step {
        Step("Read off a, b and c", "From ax² + bx + c = 0.", [MathLine(.symbol("a"), a), MathLine(.symbol("b"), b), MathLine(.symbol("c"), c)])
    }

    /// (−5)² − 4 × 2 × 4
    private static func sum(_ a: Expr, _ b: Expr, _ c: Expr) -> String {
        func bracketed(_ expr: Expr) -> String { Format.isAtomic(expr) ? Format.text(expr) : "(\(Format.text(expr)))" }
        return "\(bracketed(b))² − 4 × \(bracketed(a)) × \(bracketed(c))"
    }

    private static func decimals(_ values: [Expr], _ name: String) -> String? {
        let shown = values.compactMap { value in value.number?.rational?.isInteger == true ? nil : value.evaluate().map { "\(name) ≈ " + Format.decimal($0) } }
        return shown.isEmpty ? nil : shown.joined(separator: " or ")
    }
}

extension Expr {
    /// The terms of a sum, or nil if it's one thing.
    var isSumOfTerms: [Expr]? { if case .add(let parts) = self { parts } else { nil } }
    /// The things multiplied together, or just itself.
    var factorList: [Expr] { if case .multiply(let parts) = self { parts } else { [self] } }
}
