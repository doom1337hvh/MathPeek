import Foundation

/// The instructions algebra is set with, in the many ways papers put them: "Multiply out 4x(3x + 2)", "Make t the subject of
/// v = u + at", "Find the integer values of n for which 3 < 2n − 1 < 11". The maths is taken out of the sentence, and what's left has
/// to be, from its first word to its last, one of the sentences known here. A word, a number or a condition that isn't accounted
/// for means no answer.
enum AlgebraWords {
    private static let found = Memo<Problem?>()

    static func problem(_ input: String) -> Problem? {
        guard input.count <= 420, isWorthReading(input) else { return nil }
        return found.value(for: input) {
            // (An e here is a letter like any other, unless it's to a power with a letter in it.)
            MathSettings.$eIsLetter.withValue(MathSettings.eIsLetter || input.range(of: #"e ?\^ ?\(?[^()=+]{0,6}[a-zA-Z]|e[ˣⁿ⁻]"#, options: .regularExpression) == nil) {
                guard let question = Question(input).map(withoutIntroduction), var problem = answer(question) else { return nil }
                problem.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
                return problem
            }
        }
    }

    private static let starts = ["solve", "expand", "multipl", "factor", "simplif", "collect", "single", "subject", "rearrange", "express", "write", "square", "integer", "whole number", "value",
                                 "find", "work out", "in terms of", "bracket", "satisf", "subtract", "take", "added", "how many"]
    private static func isWorthReading(_ text: String) -> Bool {
        let lower = text.lowercased()
        return starts.contains { lower.contains($0) }
    }

    // MARK: Reading the question

    /// A question with its maths taken out: "make V the subject of E", and what V and E are.
    struct Question {
        /// The words in small letters, with a capital for each piece of maths: E an equation, I an inequality, X an expression, N a number, V a
        /// letter on its own.
        var words: String
        var maths: [String]
        /// "Give your answers to 2 decimal places": how many, and whether they're significant figures.
        var rounding: (count: Int, isFigures: Bool)?
        /// "Leave your answers in surd form", "in the form a ± √b".
        var wantsExact = false
        var wantsSimplest = false
        /// What each piece of maths is, in order.
        var kinds: [Character] { words.kinds }
    }

    // MARK: The kinds

    private static func answer(_ question: Question) -> Problem? {
        if question.rounding != nil { return solving(question) ?? AlgebraTasks.problem(question) }
        return manipulating(question) ?? combining(question) ?? formula(question) ?? completing(question) ?? shaped(question) ?? solving(question) ?? AlgebraTasks.problem(question)
    }

    /// "The volume, V, of a cone is given by V = ⅓πr²h": the formula, without what it's for.
    private static func withoutIntroduction(_ question: Question) -> Question {
        guard let found = matches("((?:the|a|an) [a-zV' ]+? (?:is|are|can be) (?:given|found|worked out|calculated|modelled) (?:by|using|with) (?:the |this )?(?:formula |equation )?)E(?: .*)?", question.words) else { return question }
        let letters = found[1].kinds.count
        guard let formula = question.maths.dropFirst(letters).first.flatMap(equation), question.maths.prefix(letters).allSatisfy({ self.letters(formula).contains($0) }) else { return question }
        var question = question
        question.words = String(question.words.dropFirst(found[1].count))
        question.maths.removeFirst(letters)
        return question
    }

    private static func matches(_ pattern: String, _ words: String) -> [String]? {
        guard let regex = Patterns.expression(pattern: "^(?:\(pattern))$"), let match = regex.firstMatch(in: words, range: NSRange(words.startIndex..., in: words)) else { return nil }
        return (0..<match.numberOfRanges).map { index in Range(match.range(at: index), in: words).map { String(words[$0]) } ?? "" }
    }
    private static func isMatch(_ pattern: String, _ words: String) -> Bool { matches(pattern, words) != nil }

    private static func told(_ question: String, _ answers: [MathLine], _ lead: [Step]) -> Problem {
        var problem = Problem(kind: .worded(question: question, answers: answers), text: "", usesDecimals: false)
        problem.lead = lead
        return problem
    }

    private static func expression(_ text: String) -> Expr? { Parser.expression(text) }

    private static func equation(_ text: String) -> Equation? {
        let sides = text.split(separator: "=", omittingEmptySubsequences: false)
        guard sides.count == 2, let left = expression(String(sides[0])), let right = expression(String(sides[1])) else { return nil }
        return Equation(left: left, right: right)
    }

    private static func letters(_ equation: Equation) -> Set<String> { equation.left.symbols.union(equation.right.symbols) }

    private static let this = "(?:the |this |these |each of |of |following |given |algebraic |quadratic |linear |cubic )*"
    private static let find = "(?:find|work out|calculate|determine|write down|state|give|what is|what are|hence find|hence work out)"

    // MARK: Expanding, factorising, simplifying

    private static func manipulating(_ question: Question) -> Problem? {
        // "Simplify a × a × a and b + b + b + b": one answer for each.
        if question.maths.count == 2, !question.wantsExact, let how = matches("(simplify|expand|factorise) X(?: and)? X", question.words)?[1] {
            let parts = question.maths.compactMap(expression), solutions = parts.compactMap { Engine.solve(Problem(kind: how == "simplify" ? .simplify($0) : how == "expand" ? .expand($0) : .factorise($0), text: "", usesDecimals: false), angles: .degrees) }
            guard solutions.count == 2, solutions.allSatisfy({ $0.answers.count == 1 && $0.answers[0].parts.count == 1 }) else { return nil }
            return told(question.maths.joined(separator: " and "), [MathLine(.symbol(solutions.map(\.answerText).joined(separator: " and ")))], solutions.flatMap(\.steps))
        }
        guard question.maths.count == 1 || question.words.contains("solve"), !question.wantsExact, let first = question.maths.first else { return nil }
        let words = question.words
        func made(_ kind: (Expr) -> ProblemKind) -> Problem? {
            guard question.maths.count == 1, let expr = expression(first), !expr.symbols.isEmpty else { return nil }
            return Problem(kind: kind(expr), text: "", usesDecimals: first.range(of: #"\d\.\d"#, options: .regularExpression) != nil)
        }
        if isMatch("(?:expand|multiply out|remove|expand out)(?: and (?:then )?simplify)?(?: \(this)(?:brackets?|expressions?|products?))?(?: (?:in|of|for|from))? \(this)(?:expression )?X(?: and simplify| and collect like terms)?|(?:write|express) X without (?:the )?brackets", words) {
            return made { .expand($0) }
        }
        if isMatch("factori[sz]e \(this)(?:expressions? )?X|(?:take|bring) out (?:the|a|any) (?:highest )?common factors?(?: (?:of|from|in))? X|(?:write|express) X as (?:the|a) product of (?:its |two |linear )?factors", words) {
            // (A fraction with a letter under it is factorised so that it cancels.)
            return made { Engine.hasSymbolicDenominator($0) ? .simplify($0) : .factorise($0) }
        }
        // "Factorise x² + x − 56 and hence solve x² + x − 56 = 0"
        if question.maths.count == 2, isMatch("factori[sz]e \(this)(?:expression )?X (?:and )?(?:hence |then |use your answer to |so )*solve \(this)(?:equation )?E", words),
           let expr = expression(first), let equation = equation(question.maths[1]), equation.right.isZero, Simplify.expand(expr - equation.left).isZero, expr.symbols.count == 1 {
            return Problem(kind: .solve([equation], unknowns: []), text: "", usesDecimals: false)
        }
        if isMatch("(?:simplify|collect (?:the |any )?like terms(?: (?:in|of|for|to simplify))?|simplify by collecting (?:the )?like terms|(?:write|express) as a single (?:algebraic )?fraction|cancel(?: down)?) \(this)(?:expressions?|fractions?)? ?X", words)
            || isMatch("(?:write|express|simplify) (?:this |the expression )?X as (?:a|one) (?:single )?(?:algebraic )?fraction|X (?:write|express) (?:this |it )?as a single fraction", words)
            || (question.wantsSimplest && isMatch("(?:write|express)(?: (?:the expression|the fraction))? X", words)) {
            // (Nothing to add up or cancel, and it would only be the question again.)
            guard let expr = expression(first), !isRooted(expr), let problem = made({ .simplify($0) }), let answer = Engine.solve(problem, angles: .degrees)?.answers.first?.text,
                  answer.filter({ !" ()".contains($0) }) != first.replacingOccurrences(of: "-", with: "−").filter({ !" ()".contains($0) }) else { return nil }
            return problem
        }
        return nil
    }

    /// "Subtract 3x − 4 from 5x + 1", "What must be added to 3x − 2 to give 8x + 5?"
    private static func combining(_ question: Question) -> Problem? {
        guard question.maths.count == 2, question.words.kinds.allSatisfy({ "XNV".contains($0) }), question.words.kinds.contains("X"), !question.wantsExact, let a = expression(question.maths[0]), let b = expression(question.maths[1]) else { return nil }
        let one = "[XNV]", what = "(?:what|\\w+ expression|which expression) (?:must|should|needs to|has to|do you|can) (?:be )?"
        let ways: [(String, Expr)] = [
            ("(?:subtract|take(?: away)?) \(one) (?:away )?from \(one)", b - a), ("add(?: together)? \(one) (?:and|to) \(one)|\(find) the sum of \(one) and \(one)", a + b),
            ("\(what)(?:added|add) to \(one) to (?:give|get|make) \(one)", b - a), ("\(what)(?:subtracted|subtract|taken away|taken|take away) from \(one) to (?:give|get|make|leave) \(one)", a - b),
            ("multiply \(one) by \(one)|\(find) the product of \(one) and \(one)", a * b)]
        guard let (_, sum) = ways.first(where: { isMatch($0.0, question.words) }) else { return nil }
        let answer = Simplify.expand(sum), isTaken = sum == a - b || sum == b - a
        let step: Step
        if isTaken {
            let taken = sum == a - b ? b : a, from = sum == a - b ? a : b, away = "Take \(Format.text(taken)) away from \(Format.text(from))"
            step = Step(away.count <= 45 ? away : "Take one away from the other", taken.isSumOfTerms != nil ? "Put \(Format.text(taken)) in a bracket, because all of it is taken away. The minus in front changes every sign inside it." : "Only the terms that match can be put together.",
                        [MathLine(.symbol("\(Format.text(from)) − (\(Format.text(taken)))"), answer)])
        } else if sum == a * b { step = Step("Multiply them together", "Multiply each term in one by each term in the other, then add up the terms that match.", [MathLine(answer)]) }
        else { step = Step("Collect like terms", "Add up the terms that have the same letters and powers.", [MathLine(answer)]) }
        return told(Format.text(sum), [MathLine(answer)], [step])
    }

    /// "Show that (3x − 1)(x + 5)(4x − 3) can be written in the form ax³ + bx² + cx + d where a, b, c and d are integers": multiplied out, if that has the shape asked for.
    private static func shaped(_ question: Question) -> Problem? {
        let named = "(?: where V(?: V)*(?: and V)? (?:are|is) (?:an? )?(?:all )?(integers?|constants?|whole numbers?|numbers)(?: to be found)?)?", asks = "(?: \(find) (?:the )?(?:values? )?(?:of )?V(?: V)*(?: and (?:the value of )?V)*)?"
        guard question.maths.count >= 2, let parts = matches("(?:(?:show|prove) that |given that )?X can be (?:written|expressed|simplified) (?:in the form|as) X\(named)(\(asks))|(?:write|express|expand|expand and simplify|multiply out|show) X (?:giving your answer |give your answer |writing your answer )?in the form X\(named)(\(asks))", question.words),
              let expr = expression(question.maths[0]), let form = expression(question.maths[1]), let x = expr.symbols.first, expr.symbols.count == 1, form.contains(x), let shape = PolynomialForm(form, in: x), let made = Polynomial(expr, in: x), made.degree == shape.degree, made.degree > 0 else { return nil }
        var values: [String: Rational] = [:]
        for power in 0...made.degree {
            let front = shape.coefficient(power), size = made.coefficient(power)
            if case .symbol(let name) = front { guard values[name] == nil else { return nil }; values[name] = size } else { guard front.number?.rational == size || (front.isZero && size.isZero) else { return nil } }
        }
        let others = question.maths.dropFirst(2), kind = parts[1] + parts[3], asked = parts[2] + parts[4]
        guard !values.isEmpty, others.allSatisfy({ values[$0] != nil }), !(kind.hasPrefix("integer") || kind.hasPrefix("whole")) || values.values.allSatisfy(\.isInteger), expr != made.expr else { return nil }
        let working = Step("Multiply out and collect like terms", "Do two brackets at a time, then add up the terms with the same power of \(x).", [MathLine(expr, made.expr)])
        guard !asked.isEmpty else { return told(question.maths[0], [MathLine(made.expr)], [working]) }
        let line = MathLine(.symbol(others.suffix(asked.kinds.count).map { "\($0) = \(SequenceWords.shown(values[$0]!))" }.joined(separator: ", ")))
        return told(question.maths[0], [line], [working, Step("Match it with \(Format.text(form))", "", [line])])
    }

    /// Whether there's a root or a function in it: simplified by rules of their own.
    private static func isRooted(_ expr: Expr) -> Bool {
        switch expr {
        case .number, .symbol, .constant: false
        case .function: true
        case .add(let parts), .multiply(let parts): parts.contains(where: isRooted)
        case .power(let base, let exponent): exponent.number?.integer == nil || isRooted(base)
        }
    }

    // MARK: The subject of a formula

    private static func formula(_ question: Question) -> Problem? {
        guard question.maths.contains(where: { $0.contains("=") }), !question.wantsExact else { return nil }
        let words = question.words, which = "\(this)(?:formula|equation|relationship)? ?"
        // Where in the maths the letter is, where the formula is, and the letters it's to be in terms of.
        var places: (letter: Int, formula: Int, others: Range<Int>?)?
        let make = "(?:make|rearrange (?:it |this )?to make|rearrange \(which)to make)"
        if isMatch("\(make) V the subject(?: (?:of|in|for))? ?\(which)E", words) { places = (0, 1, nil) }
        else if isMatch("(?:(?:here is|consider) (?:a|the|this) formula )?E (?:\(make)|rearrange \(which)so that|by rearranging \(which)make) V (?:is )?the subject(?: of \(which))?", words.trimmed) { places = (1, 0, nil) }
        else if isMatch("(?:rearrange|change|transform|manipulate) \(which)E (?:to make|so that|such that|making) V (?:is |becomes )?the subject(?: of the formula)?|(?:rearrange|solve) \(which)E (?:for|to find|to give|to get|to isolate|in terms of) V|change the subject of \(which)E to V", words) { places = (1, 0, nil) }
        else if let count = matches("(?:express|write|find|give|rearrange to give|rearrange to express) (?:a formula for |an expression for )?V in terms of (V(?: V)*(?: and V)?)(?: (?:when|where|if|given that|given|from|for|using))? ?\(which)E", words)?[1].filter({ $0 == "V" }).count { places = (0, count + 1, 1..<(count + 1)) }
        else if let count = matches("(?:given that |given |if |when )?E (?:(?:express|write|find|give) (?:a formula for |an expression for )?V|rearrange \(which)to (?:give|find|express|write) V|find V) in terms of (V(?: V)*(?: and V)?)|rearrange \(which)E to (?:give|find|express|write) V in terms of (V(?: V)*(?: and V)?)", words)
            .map({ ($0[1] + $0[2]).filter { $0 == "V" }.count }) { places = (1, 0, 2..<(count + 2)) }
        // (½at and ½mv with nothing after them have lost the square off the end: s = ½at², E = ½mv².)
        guard let places, question.maths.indices.contains(places.formula), question.maths[places.formula].range(of: #"(?:½|1 ?/ ?2\)?) ?[a-zA-Z] ?[tvxVI]$"#, options: .regularExpression) == nil else { return nil }
        guard question.maths.indices.contains(places.letter), question.maths.indices.contains(places.formula), let equation = equation(question.maths[places.formula]) else { return nil }
        let x = question.maths[places.letter], inIt = letters(equation)
        guard inIt.contains(x), inIt.count > 1 else { return nil }
        if let others = places.others, Set(question.maths[others]) != inIt.subtracting([x]) { return nil }
        guard let (answer, steps) = Formulas.subject(x, of: equation), !answer.contains(x) else { return nil }
        return told(question.maths[places.formula], [MathLine(.symbol(x), answer)], steps)
    }

    // MARK: Completing the square

    private static func completing(_ question: Question) -> Problem? {
        var words = question.words, question = question
        let asksLetters = "\(find) (?:the )?(?:values? )?(?:of )?V(?: V)*(?: and (?:the value of )?V)*"
        // "Given that x² + 6x + 13 = (x + a)² + b, find a and b": the same as writing it in that form.
        if isMatch("(?:given that |given |if )?E(?: for all (?:values of )?V)? \(asksLetters)|\(asksLetters) (?:such that|if|given that|so that|when|in the identity|where) E", words), let place = words.kinds.firstIndex(of: "E") {
            let sides = question.maths[place].split(whereSeparator: { "=≡".contains($0) }).map { String($0).trimmed }
            guard sides.count == 2, let expr = expression(sides[0]), let square = Formulas.square(expr), let form = Form(sides[1], square) else { return nil }
            var named = question.maths
            named.remove(at: place)
            named.removeAll { $0 == square.x }
            guard Set(named) == Set(form.values.keys), !named.isEmpty else { return nil }
            let values = named.map { "\($0) = \(Format.text(.number(.exact(form.values[$0]!))))" }.joined(separator: ", ")
            return told(sides[0], [MathLine(.symbol(values))], square.steps + [Step("Compare it with \(form.written)", "Match what's in the bracket and what's outside it.", [MathLine(.symbol(values))])])
        }
        // "Write x² + 6x + 1 in the form (x + a)² + b. Hence solve x² + 6x + 1 = 0", "… find the minimum value of x² + 6x + 1": the last thing is
        // what's asked, and the square is the way to it.
        let shape = "(?:hence )?(?:write|express|put|by (?:first )?(?:writing|expressing)) X in (?:the form X(?: where V(?: V)*(?: and V)? are (?:constants|integers|numbers))?|\(this)completed square form) (?:and )?(?:hence )?(?:use (?:this|your answer) to )?"
        if matches("\(shape)solve \(this)(?:equation )?E", words) != nil, let place = words.kinds.firstIndex(of: "E"), let asked = equation(question.maths[place]), let expr = expression(question.maths[0]), let square = Formulas.square(expr) {
            guard asked.right.isZero, Simplify.expand(asked.left - expr).isZero else { return nil }
            return squareRooted(asked, square, question.wantsExact)
        }
        if let parts = matches("\(shape)(\(find) the (?:minimum|maximum|least|greatest|smallest|largest|lowest|highest) (?:possible )?value of \(this)(?:expression )?X)", words), let last = question.maths.last,
           let one = expression(question.maths[0]), let other = expression(last), Simplify.expand(one - other).isZero {
            words = parts[1]
            question.maths = [last]
        }
        guard ["square", "form", "minimum", "maximum", "least", "greatest", "smallest", "largest", "lowest", "highest"].contains(where: { words.contains($0) }), let index = words.kinds.firstIndex(where: { $0 == "X" }),
              let expr = expression(question.maths[index]), let square = Formulas.square(expr) else { return nil }
        let shown = question.maths[index]
        if isMatch("complete the square(?: (?:for|of|on|in|to simplify))? \(this)(?:expression )?X|(?:write|express|put) \(this)(?:expression )?X in \(this)completed square form|by completing the square (?:write|express|simplify) X", words) {
            return told(shown, [MathLine(.symbol(square.text(numberFirst: square.a.numerator < 0)))], square.steps)
        }
        // "Find the minimum value of x² + 4x + 9"
        if let found = matches("(?:by completing the square )?(?:hence )?\(find)? ?the (minimum|maximum|least|greatest|smallest|largest|lowest|highest) (?:possible )?value of \(this)(?:expression )?X", words) {
            let wantsLeast = ["minimum", "least", "smallest", "lowest"].contains(found[1])
            guard wantsLeast == (square.a.numerator > 0) else { return nil }
            return told(shown, [MathLine(.number(.exact(square.q)))], square.steps + [Step("See when the bracket is nought", "A square is never less than 0, so \(square.text(numberFirst: square.a.numerator < 0)) is \(found[1]) when the bracket is 0, and then it's \(Format.text(.number(.exact(square.q)))).")
                .hinted(nil, "A square is never less than 0, so the \(found[1]) is where the bracket is 0. What's left then?")])
        }
        // "Write x² + 6x − 1 in the form (x + a)² + b", with or without asking for a and b.
        guard question.maths.count >= 2, question.maths.indices.contains(index + 1) else { return nil }
        let constants = "(?: where V(?: V)*(?: and V)? are (?:all )?(?:constants|integers|numbers|positive integers|rational numbers|constants to be found|integers to be found))?"
        let asks = "(?: \(find) (?:the )?(?:values? )?(?:of )?V(?: V)*(?: and (?:the value of )?V)*)?"
        guard let parts = matches("(?:the expression )?(?:(?:write|express|rewrite|put) )?\(this)(?:expression )?X (?:can be (?:written|expressed) |is written |written )?in the form X(\(constants))(\(asks))", words), let form = Form(question.maths[index + 1], square) else { return nil }
        // (The letters asked for, or said to be whole numbers, are the ones in the form.)
        let named = question.maths[(index + 2)...]
        guard named.allSatisfy({ form.values[$0] != nil }) else { return nil }
        if words.contains("integers"), !form.values.values.allSatisfy(\.isInteger) { return nil }
        if words.contains("positive integers"), !form.values.values.allSatisfy({ $0.numerator > 0 }) { return nil }
        guard !parts[2].isEmpty else {
            guard words.hasPrefix("write") || words.hasPrefix("express") || words.hasPrefix("rewrite") || words.hasPrefix("put") else { return nil }
            return told(shown, [MathLine(.symbol(form.text))], square.steps)
        }
        let asked = parts[2].filter { $0 == "V" }.count
        let wanted = Array(named.suffix(asked))
        let values = wanted.map { "\($0) = \(Format.text(.number(.exact(form.values[$0]!))))" }.joined(separator: ", ")
        // ("Write it in the form … State the values of p and q" asks for both.)
        let isWritten = ["write", "express", "rewrite", "put"].contains { words.hasPrefix($0) }
        return told(shown, [MathLine(.symbol(isWritten ? "\(form.text), so \(values)" : values))], square.steps + [Step("Compare it with \(form.written)", "Match what's in the bracket and what's outside it.", [MathLine(.symbol(values))])])
    }

    /// A quadratic equation solved from its completed square: (x + 3)² = 8, so x = −3 ± 2√2.
    private static func squareRooted(_ equation: Equation, _ square: Formulas.Square, _ wantsExact: Bool) -> Problem? {
        let base = Problem(kind: .solve([equation], unknowns: [square.x]), text: "", usesDecimals: false)
        guard let solution = Engine.solve(base, angles: .degrees), let right = square.q.negated / square.a else { return nil }
        let bracket = Formulas.Square(x: square.x, a: Rational(1), p: square.p, q: Rational(0), steps: []).text()
        let alone = MathLine(.symbol(bracket), .number(.exact(right)))
        let how = "Take the number outside it to the other side" + (square.a == Rational(1) ? "." : ", then divide both sides by the number in front.")
        if right.numerator < 0 {
            return told(solution.question.text, [MathLine(.symbol("No real solutions"))], square.steps + [Step("Get the bracket on its own", "A square is never negative, so nothing works.", [alone]).hinted(nil, how + " Can a square come to that?")])
        }
        guard !solution.answers.isEmpty else { return nil }
        return told(solution.question.text, solution.answers, square.steps + [Step("Get the bracket on its own", how, [alone]), Step("Take the square root of both sides", "It can be positive or negative. Then get \(square.x) on its own.", solution.answers)])
    }

    /// (x + a)² + b, p(x − q)² + r, a − (x + b)²: the shape a square is to be put in, with what its letters come to.
    private struct Form {
        var written: String
        var values: [String: Rational] = [:]
        var text: String

        init?(_ written: String, _ square: Formulas.Square) {
            let plain = written.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "^2", with: "²")
            self.written = plain.replacingOccurrences(of: #"(?<=[\w)²])([+−])"#, with: " $1 ", options: .regularExpression)
            func parts(_ pattern: String) -> [String]? {
                guard let regex = Patterns.expression(pattern: "^\(pattern)$"), let match = regex.firstMatch(in: plain, range: NSRange(plain.startIndex..., in: plain)) else { return nil }
                return (0..<match.numberOfRanges).map { index in Range(match.range(at: index), in: plain).map { String(plain[$0]) } ?? "" }
            }
            func signed(_ value: Rational, _ sign: String) -> Rational { sign == "−" ? value.negated : value }
            if let found = parts(#"([a-zA-Z]|\d+)?\(([a-z])([+−])([a-zA-Z])\)²(?:([+−])([a-zA-Z]))?"#), found[2] == square.x {
                // What's in front is a letter to find, or the number itself.
                if found[1].isEmpty { guard square.a == Rational(1) else { return nil } }
                else if let number = Int(found[1]) { guard square.a == Rational(number) else { return nil } }
                else { values[found[1]] = square.a }
                values[found[4]] = signed(square.p, found[3])
                if found[6].isEmpty { guard square.q.isZero else { return nil } } else { values[found[6]] = signed(square.q, found[5]) }
                text = square.text()
                guard values.count == [found[1], found[4], found[6]].filter({ !$0.isEmpty && Int($0) == nil }).count else { return nil }
            } else if let found = parts(#"\(([a-zA-Z]|\d+)([a-z])([+−])([a-zA-Z])\)²(?:([+−])([a-zA-Z]))?"#), found[2] == square.x, square.a.numerator > 0,
                      let up = Rational.exactRoot(square.a.numerator, 2), let down = Rational.exactRoot(square.a.denominator, 2), let front = Rational.make(up, down), let inside = square.p * front {
                // 4x² + 12x + 1 = (2x + 3)² − 8: the number in front goes into the bracket as its square root.
                if let number = Int(found[1]) { guard front == Rational(number) else { return nil } } else { values[found[1]] = front }
                values[found[4]] = signed(inside, found[3])
                if found[6].isEmpty { guard square.q.isZero else { return nil } } else { values[found[6]] = signed(square.q, found[5]) }
                func number(_ value: Rational) -> String { Format.text(.number(.exact(value))) }
                text = "(\(front == Rational(1) ? "" : number(front))\(square.x) \(inside.numerator < 0 ? "−" : "+") \(number(inside.numerator < 0 ? inside.negated : inside)))²" + (square.q.isZero ? "" : " \(square.q.numerator < 0 ? "−" : "+") \(number(square.q.numerator < 0 ? square.q.negated : square.q))")
                guard values.count == [found[1], found[4], found[6]].filter({ !$0.isEmpty && Int($0) == nil }).count else { return nil }
            } else if let found = parts(#"([a-zA-Z])−([a-zA-Z]|\d+)?\(([a-z])([+−])([a-zA-Z])\)²"#), found[3] == square.x {
                let front = square.a.negated
                if found[2].isEmpty { guard front == Rational(1) else { return nil } }
                else if let number = Int(found[2]) { guard front == Rational(number) else { return nil } }
                else { values[found[2]] = front }
                values[found[1]] = square.q
                values[found[5]] = signed(square.p, found[4])
                text = square.text(numberFirst: true)
                guard values.count == [found[1], found[2], found[5]].filter({ !$0.isEmpty && Int($0) == nil }).count else { return nil }
            } else { return nil }
            guard values[square.x] == nil else { return nil }
        }
    }

    // MARK: Equations

    private static func solving(_ question: Question) -> Problem? {
        let words = question.words, kinds = words.kinds
        let equations = zip(kinds, question.maths).filter { $0.0 == "E" }.compactMap { equation($0.1) }
        guard (1...2).contains(equations.count), equations.count == kinds.filter({ $0 == "E" }).count, !kinds.contains("I"), !kinds.contains("N") else { return nil }
        let named = zip(kinds, question.maths).filter { $0.0 == "V" }.map(\.1), wanted = zip(kinds, question.maths).filter { $0.0 == "X" }.map(\.1)
        let inThem = equations.reduce(into: Set<String>()) { $0.formUnion(letters($1)) }
        guard Set(named).isSubset(of: inThem), wanted.count <= 1 else { return nil }
        let usesDecimals = question.maths.contains { $0.range(of: #"\d\.\d"#, options: .regularExpression) != nil }
        let value = "(?:the )?(?:exact )?(?:possible |two |both )?(?:values?|solutions?|roots?)"
        let which = "\(this)(?:equation )?"
        let given = "(?:when|if|given that|given|for which|such that|where|that satisf(?:y|ies)|in|from)"

        if equations.count == 1 {
            guard inThem.count == 1, let x = inThem.first else { return nil }
            let equation = equations[0]
            let whole = "solve \(which)E(?: for V| to find (?:\(value) of )?V)?|solve for V E|\(find) (?:\(value) of )?V (?:\(given) )?\(which)E|\(find) \(value) (?:of|to|for) \(which)E|(?:if|given that|given|when) \(which)E (?:then )?(?:\(find)|solve (?:to find|for)) (?:\(value) of )?V|E (?:solve(?: \(this)equation)?(?: for V| to find V)?|\(find) (?:\(value) of )?V)|worked example(?: \\w+)? solve \(which)E|\(find) (?:\(value) of )?V E"
            let base = Problem(kind: .solve([equation], unknowns: [x]), text: "", usesDecimals: usesDecimals)
            if wanted.isEmpty, isMatch(whole, words) {
                guard let rounding = question.rounding else {
                    // (An exact answer is wanted, so not one found by trying numbers.)
                    if question.wantsExact, let solution = Engine.solve(base, angles: .degrees), solution.answers.contains(where: { $0.relation != "=" }) { return nil }
                    return base
                }
                return rounded(base, rounding)
            }
            return nil
        }
        // Two equations with two letters in them.
        guard inThem.count == 2, equations.allSatisfy({ letters($0).count >= 1 }) else { return nil }
        let pair = "\(this)(?:pair of )?(?:simultaneous )?(?:equations? )?E(?: and)? E"
        let two = "(?:\(value) of )?V and (?:the value of )?V"
        let base = Problem(kind: .solve(equations, unknowns: []), text: "", usesDecimals: usesDecimals)
        let start = "(?:if|given that|given|when)"
        if wanted.isEmpty, isMatch("solve (?:simultaneously )?\(pair)(?: simultaneously| for V and V)?|\(pair) solve \(this)(?:pair of )?(?:simultaneous )?equations|\(find) \(two) (?:\(given) )?(?:both )?\(pair)|(?:\(start) )?\(pair) (?:then )?(?:solve (?:to find|for) |\(find) )\(two)|\(find) (?:the )?solutions? (?:of|to) \(pair)", words), named.isEmpty || Set(named) == inThem {
            guard let rounding = question.rounding else { return base }
            return rounded(base, rounding)
        }
        return nil
    }

    // MARK: Rounding

    /// 8.41 to 2 decimal places, 0.595 to 3 significant figures.
    static func written(_ size: Double, _ rounding: (count: Int, isFigures: Bool)) -> String? {
        guard size.isFinite else { return nil }
        let places = rounding.isFigures ? (size == 0 ? 0 : rounding.count - 1 - Int(log10(abs(size)).rounded(.down))) : rounding.count
        guard (0...8).contains(places) else { return nil }
        let scale = pow(10, Double(places)), near = (size * scale).rounded() / scale
        return String(format: "%.\(places)f", near == 0 ? 0 : near).replacingOccurrences(of: "-", with: "−")
    }

    /// The same problem with its answers rounded the way the question says. Whole numbers and short decimals stay as they are.
    private static func rounded(_ base: Problem, _ rounding: (count: Int, isFigures: Bool)) -> Problem? {
        guard let solution = Engine.solve(base, angles: .degrees), !solution.answers.isEmpty else { return nil }
        let described = "\(rounding.count) \(rounding.isFigures ? "significant figure" : "decimal place")\(rounding.count == 1 ? "" : "s")"
        var changed = false
        func round(_ line: MathLine) -> MathLine? {
            guard line.parts.count == 2, let size = line.parts[1].evaluate(), let text = written(size, rounding) else { return nil }
            if let exact = line.parts[1].number?.rational, let shown = Double(text.replacingOccurrences(of: "−", with: "-")), abs(shown - exact.double) < 1e-12 { return line }
            changed = true
            return MathLine(line.parts[0], .symbol(text))
        }
        let step = "Round to \(described)"
        if let sets = solution.answerSets {
            var lines: [String] = []
            for set in sets {
                let near = set.compactMap(round)
                guard near.count == set.count else { return nil }
                lines.append(near.map(\.text).joined(separator: ", "))
            }
            guard changed, !lines.isEmpty else { return nil }
            let answer = MathLine(.symbol(lines.joined(separator: " or ")))
            return told(solution.question.text, [answer], solution.steps + [Step(step, "", [answer])])
        }
        let lines = solution.answers.compactMap(round)
        guard lines.count == solution.answers.count, changed else { return nil }
        return told(solution.question.text, lines, solution.steps.filter { $0.title != "Check" } + [Step(step, "", lines)])
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespaces) }
    /// The letters that stand for the maths, in order: "make V the subject of E" is V, E.
    var kinds: [Character] { filter { "EIXNV".contains($0) }.map { $0 } }
}
