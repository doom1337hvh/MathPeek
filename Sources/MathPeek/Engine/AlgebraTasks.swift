import Foundation

/// An algebra question read as what it tells and what it asks, in whatever order they come: equations, inequalities, what sort of number a letter is ("x is an
/// even integer less than 14"), an instruction, and what's wanted ("Write down the larger solution", "How many integers satisfy …", "Work out the coefficient
/// of x²"). Every word has to belong to one of those, so nothing that's said is passed over. The answer is to the last thing asked, and what was asked
/// before it is the way there.
enum AlgebraTasks {
    static func problem(_ question: AlgebraWords.Question) -> Problem? { Told(question)?.answer }

    // MARK: Sorts of number

    /// What a number is said to be: an integer, positive, prime, a multiple of 5, less than 13.
    struct Sort {
        var isWhole = false
        /// "A whole number": whether those go below nought isn't agreed.
        var isCounting = false
        var stretches = [Inequalities.Stretch()]
        var tests: [(Expr) -> Bool] = []
        /// How it's said, for the steps: "prime", "a multiple of 5".
        var said: [String] = []
        var isEmpty: Bool { !isWhole && said.isEmpty }

        static func + (a: Sort, b: Sort) -> Sort {
            Sort(isWhole: a.isWhole || b.isWhole, isCounting: a.isCounting || b.isCounting, stretches: Inequalities.both(a.stretches, b.stretches), tests: a.tests + b.tests, said: a.said + b.said)
        }
        func fits(_ value: Expr) -> Bool {
            guard value.symbols.isEmpty, let size = value.evaluate(), !isWhole || value.number?.integer != nil else { return false }
            let end = Inequalities.End(value: value, size: size, isIn: true)
            return !Inequalities.both(stretches, [Inequalities.Stretch(low: end, high: end)]).isEmpty && tests.allSatisfy { $0(value) }
        }
        static func whole(_ said: String, _ test: @escaping (Int) -> Bool) -> Sort { Sort(isWhole: true, tests: [{ $0.number?.integer.map(test) ?? false }], said: [said]) }
        static func over(_ value: Rational, isIn: Bool, _ said: String) -> Sort { Sort(stretches: [Inequalities.Stretch(low: Inequalities.End(value: .number(.exact(value)), size: value.double, isIn: isIn))], said: [said]) }
        static func under(_ value: Rational, isIn: Bool, _ said: String) -> Sort { Sort(stretches: [Inequalities.Stretch(high: Inequalities.End(value: .number(.exact(value)), size: value.double, isIn: isIn))], said: [said]) }
        static func apart(from value: Rational, _ said: String) -> Sort { Sort(stretches: over(value, isIn: false, "").stretches + under(value, isIn: false, "").stretches, said: [said]) }
    }

    static func isPrime(_ n: Int) -> Bool { n > 1 && !(2..<max(2, n)).prefix(while: { $0 * $0 <= n }).contains { n % $0 == 0 } }
    private static func isPower(_ n: Int, _ k: Int) -> Bool { let root = Int(pow(Double(max(0, n)), 1 / Double(k)).rounded()); return n > 0 && (k == 2 ? root * root : root * root * root) == n }

    // MARK: Reading

    /// What's wanted of the values or the expression.
    private enum Want { case values, largest, smallest, larger, smaller, count, sum, product, difference, mean, coefficient, constant, other }
    private struct Ask {
        var want = Want.values, sort = Sort(), targets: [String] = [], noun = "", isRange = false, isIts = false, many: Int?, isHence = false
    }

    /// The question's words and maths, taken from the front a piece at a time.
    private struct Reader {
        enum Token: Equatable { case word(String), maths(Character, String) }
        var rest: ArraySlice<Token>

        init(_ question: AlgebraWords.Question) {
            var maths = question.maths[...]
            rest = question.words.split(separator: " ").map { word in
                if word.count == 1, let kind = word.first, "EIXNV".contains(kind), let text = maths.popFirst() { return .maths(kind, text) }
                return .word(String(word))
            }[...]
        }

        mutating func take(_ phrase: String) -> Bool {
            let words = phrase.split(separator: " ").map { Token.word(String($0)) }
            guard rest.starts(with: words) else { return false }
            rest = rest.dropFirst(words.count)
            return true
        }
        mutating func take(anyOf words: [String]) -> String? { words.first { take($0) } }
        mutating func skip(_ words: Set<String>) { while case .word(let word)? = rest.first, words.contains(word) { rest = rest.dropFirst() } }
        mutating func maths(_ kinds: String) -> (kind: Character, text: String)? {
            guard case .maths(let kind, let text)? = rest.first, kinds.contains(kind) else { return nil }
            rest = rest.dropFirst()
            return (kind, text)
        }
        mutating func number() -> Rational? {
            if take("zero") || take("nought") { return Rational(0) }
            guard let text = maths("N")?.text else { return nil }
            return SequenceWords.value(text.replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: " ", with: ""))
        }

        private static let compared: [(said: String, sign: String)] = [
            ("less than or equal to", "≤"), ("smaller than or equal to", "≤"), ("greater than or equal to", "≥"), ("more than or equal to", "≥"), ("larger than or equal to", "≥"), ("no more than", "≤"), ("not more than", "≤"),
            ("not greater than", "≤"), ("no less than", "≥"), ("not less than", "≥"), ("less than", "<"), ("smaller than", "<"), ("lower than", "<"), ("fewer than", "<"), ("greater than", ">"), ("more than", ">"), ("bigger than", ">"),
            ("larger than", ">"), ("higher than", ">"), ("at least", "≥"), ("at most", "≤"), ("below", "<"), ("under", "<"), ("above", ">"), ("over", ">")]

        /// One thing said about a number: "an integer", "not prime", "a multiple of 5", "less than 13". Nil, with nothing taken, where it isn't one of those.
        mutating func sort() -> Sort? {
            var r = self
            _ = r.take(anyOf: ["a", "an"])
            guard let found = r.one() else { return nil }
            self = r
            return found
        }
        private mutating func one() -> Sort? {
            for (said, sign) in Self.compared where take(said) {
                guard let value = number() else { return nil }
                let words = "\(said) \(SequenceWords.shown(value))"
                return "<≤".contains(sign) ? .under(value, isIn: sign == "≤", words) : .over(value, isIn: sign == "≥", words)
            }
            if take("between") {
                // (Whether the ends are in it has to be said.)
                guard let low = number(), take("and"), let high = number(), let how = take(anyOf: ["inclusive", "exclusive"]) else { return nil }
                return .over(low, isIn: how == "inclusive", "at least \(SequenceWords.shown(low))") + .under(high, isIn: how == "inclusive", "at most \(SequenceWords.shown(high))")
            }
            if take("not") {
                if let value = number() { return .apart(from: value, "not \(SequenceWords.shown(value))") }
                guard let other = sort() else { return nil }
                return Sort(tests: [{ !other.fits($0) }], said: ["not \(other.said.joined(separator: " "))"])
            }
            if take("nonzero") || take("non zero") { return .apart(from: Rational(0), "not 0") }
            if take("non negative") { return .over(Rational(0), isIn: true, "not negative") }
            if take("positive") { return .over(Rational(0), isIn: false, "positive") }
            if take("negative") { return .under(Rational(0), isIn: false, "negative") }
            if take(anyOf: ["integers", "integer"]) != nil { return Sort(isWhole: true) }
            if take(anyOf: ["whole numbers", "whole number", "whole"]) != nil { return Sort(isWhole: true, isCounting: true) }
            if take(anyOf: ["natural numbers", "natural number"]) != nil { return Sort(isWhole: true) + .over(Rational(0), isIn: false, "positive") }
            if take("even") { return .whole("even") { $0 % 2 == 0 } }
            if take("odd") { return .whole("odd") { $0 % 2 != 0 } }
            if take(anyOf: ["primes", "prime"]) != nil { return .whole("prime", AlgebraTasks.isPrime) }
            if take(anyOf: ["square numbers", "square number", "square integers"]) != nil { return .whole("a square number") { AlgebraTasks.isPower($0, 2) || $0 == 0 } + .apart(from: Rational(0), "not 0") }
            if take(anyOf: ["cube numbers", "cube number"]) != nil { return .whole("a cube number") { AlgebraTasks.isPower($0, 3) } }
            if take(anyOf: ["triangular numbers", "triangular number"]) != nil { return .whole("a triangular number") { n in n > 0 && AlgebraTasks.isPower(8 * n + 1, 2) } }
            if let how = take(anyOf: ["multiples of", "multiple of", "divisible by"]) {
                guard let by = number()?.whole, by > 0 else { return nil }
                return .whole(how == "divisible by" ? "divisible by \(by)" : "a multiple of \(by)") { $0 % by == 0 }
            }
            if take(anyOf: ["factors of", "factor of", "divisors of", "divisor of"]) != nil {
                guard let of = number()?.whole, of > 0 else { return nil }
                return .whole("a factor of \(of)") { $0 > 0 && of % $0 == 0 }
            }
            return nil
        }
        /// Everything that's said about it: "an even integer less than 13", "odd and is less than 9".
        mutating func sorts() -> Sort? {
            guard var all = sort() else { return nil }
            while true {
                skip(["number", "numbers"])
                if let more = sort() { all = all + more; continue }
                var r = self
                r.skip(["and", "but", "that", "which", "is", "are", "also", "both"])
                guard let more = r.sort() else { return all }
                // ("x is an integer and even numbers …": the next sentence's words.)
                all = all + more
                self = r
            }
        }

        private static let verbs = ["find", "work out", "calculate", "determine", "write down", "write", "state", "list", "give", "name", "identify", "what is", "what are", "what", "which", "how many", "evaluate"]
        private static let wants: [(said: [String], want: Want)] = [
            (["number of", "total number of"], .count), (["sum of", "total of"], .sum), (["product of"], .product), (["difference between", "positive difference between"], .difference), (["mean of", "average of"], .mean),
            (["largest", "greatest", "biggest", "highest", "maximum"], .largest), (["smallest", "least", "lowest", "minimum"], .smallest), (["larger", "bigger", "greater", "higher"], .larger), (["smaller", "lower", "lesser"], .smaller),
            (["coefficient of"], .coefficient), (["constant term", "constant"], .constant), (["other"], .other)]

        /// What's asked for: "find all the possible values of x", "how many integers", "state the larger solution". Only what's wanted: what it has to fit comes after.
        mutating func ask() -> Ask? {
            var r = self, ask = Ask()
            guard let verb = r.take(anyOf: Self.verbs) else { return nil }
            if verb == "how many" { ask.want = .count }
            while true {
                r.skip(["the", "all", "possible", "different", "any", "each", "every", "exact", "real", "distinct", "of", "these", "those", "them", "your", "this", "both", "corresponding", "in", "a", "an"])
                if ask.many == nil, let many = r.take(anyOf: ["two", "three", "four", "five"]) { ask.many = ["two": 2, "three": 3, "four": 4, "five": 5][many]; continue }
                if r.take(anyOf: ["solution set", "set of", "range of"]) != nil { ask.isRange = true; ask.noun = "values"; continue }
                if r.take("its") { ask.isIts = true; continue }
                if let more = r.sort() { ask.sort = ask.sort + more; continue }
                if ask.want == .values || (ask.want == .sum && ask.noun.isEmpty), let (_, want) = Self.wants.first(where: { pair in pair.said.contains { r.take($0) } }) {
                    guard ask.want == .values else { return nil }
                    ask.want = want
                    if want == .constant { ask.noun = "term" }
                    continue
                }
                if let noun = r.take(anyOf: ["values", "value", "solutions", "solution", "roots", "root", "answers", "answer", "numbers", "number"]) {
                    guard ask.targets.isEmpty else { break }
                    ask.noun = noun
                    continue
                }
                if let one = r.maths("VX") {
                    ask.targets.append(one.text)
                    // "the value of a and the value of b", "x and y"
                    while true {
                        var ahead = r
                        guard ahead.take("and") || one.kind == "V" else { break }
                        ahead.skip(["the", "value", "values", "of"])
                        guard let next = ahead.maths("V"), one.kind == "V" else { break }
                        // ("Find the values of x and y is prime": what's said of y next.)
                        var after = ahead
                        if after.take(anyOf: ["is", "are"]) != nil, after.sort() != nil { break }
                        ask.targets.append(next.text)
                        r = ahead
                    }
                    break
                }
                break
            }
            guard !ask.targets.isEmpty || !ask.noun.isEmpty || !ask.sort.isEmpty || ask.isIts || ask.want == .constant else { return nil }
            self = r
            return ask
        }
    }

    /// Everything a question says, sorted into what's told, what's to be done and what's asked.
    private struct Told {
        var equations: [Equation] = [], inequalities: [String] = [], expressions: [String] = [], squares: [String] = []
        var sorts: [String: Sort] = [:], loose = Sort(), named = Set<String>()
        /// Each instruction, and how much was told before it.
        var did: [(how: String, equations: Int, inequalities: Int, expressions: Int, isHence: Bool)] = []
        var subject: String?, ask: Ask?, isHence = false
        /// Values said to be solutions.
        var roots: [Equation] = [], isTellingRoots = false
        /// "For all values of x", and an identity's sign.
        var over: String?, isAlways = false
        var rounding: (count: Int, isFigures: Bool)?, isInDecimals = false

        private static let joining: Set<String> = ["and", "then", "so", "also", "if", "when", "where", "given", "that", "such", "for", "which", "satisfies", "satisfy", "satisfying", "satisfied", "by", "the", "this", "these", "those",
                                                   "following", "both", "of", "in", "to", "is", "are", "it", "true", "make", "makes", "use", "using", "your", "answer", "answers", "help", "you", "here", "has", "letter", "letters", "values", "value", "satisfying", "equation", "equations", "inequality", "inequalities",
                                                   "simultaneous", "pair", "quadratic", "linear", "a", "an", "can", "be", "let", "consider", "suppose", "fit", "fits", "simultaneously", "now", "with", "from", "formula", "expression", "result", "solution", "solutions"]
        private static let instructions = [("solve", "solve"), ("expand and simplify", "expand"), ("multiply out and simplify", "expand"), ("multiply out", "expand"), ("expand", "expand"), ("factorise", "factorise"), ("factorize", "factorise"), ("simplify", "simplify"), ("rearrange", "rearrange")]
        /// What may be said of an expression when its coefficients are asked for.
        private static let aboutExpanding: Set<String> = ["expansion", "expanded", "simplified", "multiplied", "out", "product", "brackets"]

        init?(_ question: AlgebraWords.Question) {
            var r = Reader(question), last = ""
            rounding = question.rounding
            isInDecimals = question.maths.contains { $0.range(of: #"\d\.\d"#, options: .regularExpression) != nil }
            while !r.rest.isEmpty {
                if r.take("hence") { isHence = true; continue }
                if let (_, how) = Self.instructions.first(where: { r.take($0.0) }) {
                    did.append((how, equations.count, inequalities.count, expressions.count, isHence))
                    continue
                }
                var ahead = r
                if ahead.take("make"), let letter = ahead.maths("V"), ahead.take("the subject") {
                    guard subject == nil else { return nil }
                    subject = letter.text; r = ahead
                    continue
                }
                if var asked = r.ask() {
                    asked.isHence = isHence
                    // (Two things asked, and not one on the way to the other: both are wanted.)
                    if let before = ask { guard isHence, before.want == .values, before.sort.isEmpty else { return nil } }
                    ask = asked
                    last = ""
                    continue
                }
                if r.take(anyOf: ["is a perfect square", "is a square", "is the square of a linear expression"]) != nil {
                    guard last == "X", let text = expressions.popLast() else { return nil }
                    squares.append(text)
                    continue
                }
                // "x = 2 is a solution of …", "One solution of … is x = 2"
                ahead = r
                ahead.skip(["is", "are", "a", "one", "the", "two", "both", "has"])
                if ahead.rest.count < r.rest.count || last.isEmpty, ahead.take(anyOf: ["solutions of", "solutions to", "solution of", "solution to", "roots of", "root of", "solution", "solutions", "root", "roots"]) != nil, ask == nil {
                    if last == "E", let first = equations.last, value(first) != nil, !isTellingRoots {
                        roots = equations.filter { value($0) != nil }
                        guard roots.count == equations.count else { return nil }
                        equations = []
                    }
                    isTellingRoots = true
                    r = ahead
                    continue
                }
                if let sum = r.maths("E") {
                    guard let equation = AlgebraTasks.equation(sum.text) else { return nil }
                    if sum.text.contains("≡") { isAlways = true }
                    if isTellingRoots, roots.isEmpty || !equations.isEmpty, value(equation) != nil, !equations.isEmpty { roots.append(equation) } else { equations.append(equation) }
                    last = "E"
                    continue
                }
                if let sum = r.maths("I") { inequalities.append(sum.text); last = "I"; continue }
                if let sum = r.maths("X") { expressions.append(sum.text); last = "X"; continue }
                if r.take("for all values of") || r.take("for all") || r.take("for every value of") || r.take("for every") {
                    guard let letter = r.maths("V"), over == nil else { return nil }
                    over = letter.text; isAlways = true
                    continue
                }
                if let first = r.maths("V") {
                    var letters = [first.text]
                    while true { var more = r; _ = more.take("and"); guard let next = more.maths("V") else { break }; letters.append(next.text); r = more }
                    if r.take(anyOf: ["is", "are", "must be", "can only be", "has to be"]) != nil {
                        guard let sort = r.sorts() else { return nil }
                        for letter in letters { sorts[letter, default: Sort()] = sorts[letter, default: Sort()] + sort }
                    } else {
                        // "Solve … for x", "an integer n satisfies …"
                        guard last == "for" || last == "sort" else { return nil }
                        named.formUnion(letters)
                    }
                    last = "V"
                    continue
                }
                // "The integer n satisfies …", "for positive values of x", "… that are prime"
                if let sort = r.sorts() {
                    ahead = r
                    ahead.skip(["value", "values", "of", "number", "numbers"])
                    if let letter = ahead.maths("V") {
                        sorts[letter.text, default: Sort()] = sorts[letter.text, default: Sort()] + sort
                        r = ahead
                    } else if ask != nil { ask!.sort = ask!.sort + sort } else { loose = loose + sort }
                    last = "sort"
                    continue
                }
                guard case .word(let word)? = r.rest.first, Self.joining.contains(word) || (Self.aboutExpanding.contains(word) && [.coefficient, .constant].contains(ask?.want)) else { return nil }
                r.rest = r.rest.dropFirst()
                last = word
            }
            guard ask != nil || !did.isEmpty || subject != nil else { return nil }
        }

        private func value(_ equation: Equation) -> (letter: String, value: Expr)? {
            if case .symbol(let name) = equation.left, equation.right.symbols.isEmpty { return (name, Simplify.run(equation.right)) }
            return nil
        }

        // MARK: Answering

        var answer: Problem? {
            var told = self
            // Two instructions: the second goes on from the first, or they're two questions.
            if let final = did.last, did.count > 1 {
                guard final.isHence || told.isRelated(from: final) else { return nil }
                if final.how == "solve", did.dropLast().contains(where: { $0.how == "solve" }) {
                    told.equations = Array(equations[min(final.equations, equations.count)...]); told.inequalities = Array(inequalities[min(final.inequalities, inequalities.count)...])
                }
            }
            if let ask, [.coefficient, .constant].contains(ask.want) { return told.coefficient(ask) }
            if let ask, !expressions.isEmpty, ask.isIts || (ask.targets.isEmpty && ask.noun == "value" && equations.count >= 1 && ask.want == .values) { return told.itsValue() }
            if equations.isEmpty, inequalities.isEmpty || did.last.map({ $0.how != "solve" }) ?? false, squares.isEmpty { return told.rewritten() }
            // (What was factorised or expanded first is the way to the equation, or it's another question.)
            if !expressions.isEmpty, ask?.isHence != true, !isHence, !told.isRelated(from: nil) { return nil }
            if equations.isEmpty, squares.isEmpty { return told.range() }
            return told.solved()
        }

        /// Whether the expression that was worked on is in what's solved after it.
        private func isRelated(from place: (how: String, equations: Int, inequalities: Int, expressions: Int, isHence: Bool)?) -> Bool {
            guard let text = expressions.first, let expr = Parser.expression(text) else { return false }
            let sides = equations.flatMap { [$0.left, $0.right, $0.left - $0.right] } + inequalities.flatMap { $0.split(whereSeparator: { "<>≤≥".contains($0) }).compactMap { Parser.expression(String($0).trimmingCharacters(in: .whitespaces)) } }
            return sides.contains { Simplify.expand($0 - expr).symbols.isEmpty } || expressions.dropFirst().contains { $0.replacingOccurrences(of: " ", with: "").contains(text.replacingOccurrences(of: " ", with: "")) }
        }

        /// The last of two instructions about expressions, "Factorise x² − 9 and hence simplify (x² − 9)/(x + 3)", or one that says its letters are positive.
        private func rewritten() -> Problem? {
            guard ask == nil, squares.isEmpty, equations.isEmpty, let final = did.last, let text = expressions.last, let expr = Parser.expression(text), !expr.symbols.isEmpty else { return nil }
            guard did.count > 1 ? final.expressions == expressions.count - 1 && expressions.count == did.count && inequalities.isEmpty && sorts.isEmpty : expressions.count == 1 else { return nil }
            // (√(x²) is x where x isn't negative, which is how it's simplified anyway.)
            var positive = Set<String>()
            for text in inequalities { guard let found = Inequalities.solve(text), found.stretches.count == 1, let low = found.stretches[0].low, low.size >= 0 else { return nil }; positive.insert(found.letter) }
            for (letter, sort) in sorts { guard sort.stretches.allSatisfy({ ($0.low?.size ?? -1) >= 0 }), sort.tests.isEmpty else { return nil }; positive.insert(letter) }
            guard positive.isSubset(of: expr.symbols), loose.isEmpty, did.count > 1 || !positive.isEmpty else { return nil }
            switch final.how {
            case "expand": return Problem(kind: .expand(expr), text: "", usesDecimals: isInDecimals)
            case "factorise": return Problem(kind: .factorise(expr), text: "", usesDecimals: isInDecimals)
            case "simplify": return Parser.problem("Simplify " + text)
            default: return nil
            }
        }

        // MARK: Coefficients and values of an expression

        private func coefficient(_ ask: Ask) -> Problem? {
            guard expressions.count == 1, equations.isEmpty, inequalities.isEmpty, sorts.isEmpty, ask.sort.isEmpty, loose.isEmpty, ask.many == nil, let expr = Parser.expression(expressions[0]), expr.symbols.count == 1, let x = expr.symbols.first,
                  let whole = Polynomial(expr, in: x), whole.degree <= 6 else { return nil }
            var power = 0, name = "x⁰"
            if ask.want == .coefficient {
                guard ask.targets.count == 1, let term = Parser.expression(ask.targets[0]), let one = Polynomial(term, in: x), one.degree > 0, one == Polynomial([Rational](repeating: Rational(0), count: one.degree) + [Rational(1)], variable: x) else { return nil }
                (power, name) = (one.degree, Format.text(term))
            } else { guard ask.targets.isEmpty else { return nil } }
            let wanted = MathLine(.number(.exact(whole.coefficient(power))))
            let lead = [Step("Multiply out and collect like terms", "Multiply everything in each bracket by what it's multiplied by, then add up the terms with the same power.", [MathLine(expr, whole.expr)])]
            if ask.want == .constant { return told("the constant term", [wanted], lead + [Step("Take the number on its own", "The constant term is the one with no \(x) in it.", [wanted])]) }
            return told("the coefficient of \(name)", [wanted], lead + [Step("Look at the \(name) term", whole.coefficient(power).isZero ? "There isn't one, so its number is 0." : "The coefficient is the number in front of it, with its sign.", [wanted])])
        }

        /// "Expand 3(x + 2) and find its value when x = 4"
        private func itsValue() -> Problem? {
            guard let ask, ask.want == .values, ask.sort.isEmpty, sorts.isEmpty, loose.isEmpty, inequalities.isEmpty, let expr = expressions.last.flatMap({ Parser.expression($0) }), expressions.count == 1, !expr.symbols.isEmpty else { return nil }
            let values = equations.compactMap(value)
            guard values.count == equations.count, Set(values.map(\.letter)) == expr.symbols, values.count == expr.symbols.count else { return nil }
            let tidy = did.contains { $0.how == "expand" || $0.how == "simplify" } ? Simplify.expand(expr) : expr
            let put = values.reduce(tidy) { $0.substituting($1.letter, with: $1.value) }, result = Simplify.expand(put)
            guard result.symbols.isEmpty, result.evaluate() != nil else { return nil }
            return told(Format.text(expr), [MathLine(shown(result))], (tidy == expr ? [] : [Step("Multiply out and collect like terms", "", [MathLine(expr, tidy)])]) + [Step("Put in \(values.map { "\($0.letter) = \(Format.text($0.value))" }.joined(separator: ", "))", "", [MathLine(tidy, put, result)])])
        }

        // MARK: Inequalities

        private func range() -> Problem? {
            var found: [Inequalities.Found] = []
            for text in inequalities { guard let one = Inequalities.solve(text) else { return nil }; found.append(one) }
            guard let x = found.first?.letter, found.allSatisfy({ $0.letter == x }), found.count <= 3, named.union(sorts.keys).isSubset(of: [x]), roots.isEmpty, over == nil, rounding == nil, subject == nil else { return nil }
            let asked = ask ?? Ask(), sort = (sorts[x] ?? Sort()) + loose + asked.sort
            guard asked.targets.count <= 1, !asked.isIts, ask != nil || did.contains(where: { $0.how == "solve" }), let target = asked.targets.isEmpty ? Expr.symbol(x) : Parser.expression(asked.targets[0]), target.symbols == [x] else { return nil }
            let isLetter = target == .symbol(x), given = inequalities.map { $0.replacingOccurrences(of: "-", with: "−") }
            var stretches = found.dropFirst().reduce(found[0].stretches) { Inequalities.both($0, $1.stretches) }
            func written() -> MathLine { MathLine(.symbol(Inequalities.written(stretches, x))) }
            var steps = found[0].steps
            if found.count > 1 {
                steps = zip(given, found).filter { Inequalities.written($1.stretches, x) != $0 }.map { Step("Solve \($0)", $1.steps.contains { $0.title == "Think of the graph" } ? "Find where it's 0, then think about the shape of its graph." : "Work as you would with an equation, but turn the sign round if you multiply or divide by a negative number.", [MathLine(.symbol(Inequalities.written($1.stretches, x)))]) }
                steps.append(Step("Find what fits \(found.count == 2 ? "both" : "them all")", stretches.isEmpty ? "Nothing does." : "\(x) has to be in \(found.count == 2 ? "both ranges" : "every range").", [written()]))
            }
            let question = given.joined(separator: " and ")
            if stretches.isEmpty { return sort.isEmpty && asked.want == .values ? told(question, [written()], steps) : nil }
            // ("Whole numbers" start at 0, or don't: only answered where it makes no difference.)
            stretches = Inequalities.both(stretches, sort.stretches)
            guard !stretches.isEmpty, !sort.isCounting || stretches.allSatisfy({ ($0.low?.size ?? -1) >= 0.999 || ($0.low.map { $0.size == 0 && !$0.isIn } ?? false) }) else { return nil }
            // ("List the integers with −2 ≤ x < 3": the range is there already.)
            func plain(_ text: String) -> String { text.filter { !$0.isWhitespace }.replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "<=", with: "≤").replacingOccurrences(of: ">=", with: "≥") }
            let isGiven = steps.isEmpty && sort.isWhole && given.contains { plain($0) == plain(written().text) }
            if !isGiven, steps.last?.lines.last?.text != written().text {
                let isOpen = sort.said.isEmpty || sort.stretches.count == 1 && sort.stretches[0].low == nil && sort.stretches[0].high == nil, isApart = sort.said.contains { $0.hasPrefix("not ") } && sort.said.count == 1
                steps.append(isOpen ? Step("Write down the range", "Say which values of \(x) fit. The ends are only in it if the sign in the question was ≤ or ≥.", [written()])
                    : Step("Keep to what \(x) can be", "", [written()]).hinted(isApart ? "Leave out what \(x) can't be" : "Use the other condition", "The question also says that \(x) is \(sort.said.joined(separator: " and ")).\(isApart ? "" : " Which part of the range is left?")"))
            }
            guard sort.isWhole else {
                // A range, or the number at its end where that's in it.
                guard sort.tests.isEmpty, isLetter, asked.many == nil else { return nil }
                if asked.want == .values { return told(question, [written()], steps) }
                guard stretches.count == 1, [.largest, .smallest].contains(asked.want), let end = asked.want == .largest ? stretches[0].high : stretches[0].low, end.isIn else { return nil }
                return told(question, [MathLine(.symbol(x), end.value)], steps + [Step("Take the end of the range", "\(Format.text(end.value)) is in it, because the sign has an equals line.", [MathLine(.symbol(x), end.value)])])
            }
            let kept = sort.tests.isEmpty ? "" : " that \(sort.said.contains { $0.hasPrefix("a ") } ? "fit" : "are \(sort.said.joined(separator: " and "))")"
            func fits(_ n: Int) -> Bool { sort.tests.allSatisfy { $0(.integer(n)) } }
            if isLetter, asked.want == .largest || asked.want == .smallest {
                let isLargest = asked.want == .largest
                var best: Int?
                for stretch in isLargest ? stretches.reversed() : stretches where best == nil {
                    guard let start = isLargest ? Inequalities.last(in: stretch) : Inequalities.first(in: stretch) else { return nil }
                    let end = isLargest ? Inequalities.first(in: stretch) ?? start - 2000 : Inequalities.last(in: stretch) ?? start + 2000
                    best = isLargest ? (end <= start ? stride(from: start, through: max(end, start - 2000), by: -1).first(where: fits) : nil) : (start <= end ? (start...min(end, start + 2000)).first(where: fits) : nil)
                }
                guard let best else { return nil }
                let line = MathLine(.symbol(x), .integer(best))
                return told("the \(isLargest ? "largest" : "smallest") \(x)", [line], steps + [Step("Take the \(isLargest ? "largest" : "smallest") \(sort.tests.isEmpty ? "whole number" : "one that's \(sort.said.filter { !$0.hasPrefix("less") && !$0.hasPrefix("more") }.joined(separator: " and "))")", sort.tests.isEmpty ? "Is the end itself in it? With ≤ or ≥ it is, and with < or > it isn't." : "Start at the end of the range and work along until one fits.", [line])])
            }
            guard let all = Inequalities.wholeNumbers(stretches), !all.isEmpty else { return nil }
            let good = all.filter(fits)
            guard !good.isEmpty, good.count <= (asked.want == .count ? 200 : 30), asked.many == nil || asked.many == good.count else { return nil }
            func line(_ numbers: [Int]) -> MathLine { MathLine(.symbol(numbers.count <= 30 ? numbers.map { Format.number(.integer($0)) }.joined(separator: ", ") : "\(numbers[0]), \(numbers[1]), …, \(numbers[numbers.count - 1])".replacingOccurrences(of: "-", with: "−"))) }
            steps.append(Step("List the whole numbers", "Take care with the ends: < leaves its number out, and ≤ takes it in.", [line(all)]))
            if !sort.tests.isEmpty { steps.append(Step("Keep the ones\(kept)", sort.said.contains { $0.hasPrefix("a ") } ? "Each has to be \(sort.said.joined(separator: " and "))." : "", [line(good)])) }
            var values = good.map { Rational($0) }
            if !isLetter {
                let worked = good.compactMap { Simplify.run(target.substituting(x, with: .integer($0))).number?.rational }
                guard worked.count == good.count else { return nil }
                values = Array(Set(worked)).sorted()
                steps.append(Step("Work out \(Format.text(target)) for each", "Put each one in place of \(x).", [MathLine(.symbol(values.map(SequenceWords.shown).joined(separator: ", ")))]))
            }
            if asked.want == .values { return told("whole-number values of \(Format.text(target))", [MathLine(.symbol(values.map(SequenceWords.shown).joined(separator: ", ")))], steps) }
            guard let (value, step) = made(asked.want, values.map { .number(.exact($0)) }) else { return nil }
            return told(question, [MathLine(value)], steps + [step])
        }

        /// The values added, multiplied, counted, or one picked out of them.
        private func made(_ want: Want, _ values: [Expr]) -> (value: Expr, step: Step)? {
            let sorted = values.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
            guard let first = sorted.first, let last = sorted.last else { return nil }
            func step(_ title: String, _ sum: Expr, _ result: Expr) -> (Expr, Step) { (result, Step(title, "", [sum == result ? MathLine(result) : MathLine(sum, result)])) }
            let total = Simplify.expand(.add(sorted))
            switch want {
            case .count: return (.integer(values.count), Step("Count them", "", [MathLine(.integer(values.count))]))
            case .sum: return values.count > 1 ? step("Add them up", .add(sorted), total) : nil
            case .product: return values.count > 1 ? step("Multiply them", .multiply(sorted), Simplify.expand(sorted.reduce(.one) { $0 * $1 })) : nil
            case .difference: return values.count == 2 ? step("Take one from the other", .add([last, Simplify.run(-first)]), Simplify.expand(last - first)) : nil
            case .mean: return values.count > 1 ? step("Add them up and share it out", .multiply([.add(sorted), .fraction(1, values.count)]), Simplify.expand(total * .fraction(1, values.count))) : nil
            case .largest: return values.count > 1 ? step("Take the largest", last, last) : nil
            case .smallest: return values.count > 1 ? step("Take the smallest", first, first) : nil
            case .larger: return values.count == 2 ? step("Take the larger one", last, last) : nil
            case .smaller: return values.count == 2 ? step("Take the smaller one", first, first) : nil
            default: return nil
            }
        }

        // MARK: Equations

        private typealias Values = [String: Expr]

        private func solved() -> Problem? {
            var letters = equations.reduce(into: Set<String>()) { $0.formUnion($1.left.symbols.union($1.right.symbols)) }
            var steps: [Step] = [], sets: [Values]?, asked = ask ?? Ask(), others: [Expr]?
            let conditions = inequalities.compactMap(Self.sides), inConditions = conditions.reduce(into: Set<String>()) { all, one in one.sides.forEach { all.formUnion($0.symbols) } }
            guard conditions.count == inequalities.count, !asked.isIts, !asked.isRange || inequalities.isEmpty else { return nil }
            var targets = asked.targets.compactMap { Parser.expression($0) }
            guard targets.count == asked.targets.count, targets.allSatisfy({ !$0.symbols.isEmpty }) else { return nil }
            let wanted = targets.reduce(into: Set<String>()) { $0.formUnion($1.symbols) }
            // "Make u the subject of v² = u² + 2as, where u is positive"
            if let subject, ask == nil {
                guard equations.count == 1, letters.contains(subject), Set(sorts.keys).union(inConditions).isSubset(of: letters), roots.isEmpty, loose.isEmpty,
                      sorts.values.allSatisfy({ $0.tests.isEmpty && $0.stretches.allSatisfy { ($0.low?.size ?? -1) >= 0 } }), conditions.allSatisfy({ $0.isPositive }), !sorts.isEmpty || !conditions.isEmpty,
                      let (answer, steps) = Formulas.subject(subject, of: equations[0]), !answer.contains(subject) else { return nil }
                return told(MathLine(equations[0].left, equations[0].right).text, [MathLine(.symbol(subject), answer)], steps)
            }
            if !squares.isEmpty {
                // "x² − bx + 36 is a perfect square": b² = 4ac, so that it has one root twice over.
                guard squares.count == 1, equations.isEmpty, let expr = Parser.expression(squares[0]) else { return nil }
                letters = expr.symbols
                guard let x = variable(letters, wanted.union(sorts.keys).union(inConditions)), letters.count == 2, let form = PolynomialForm(expr, in: x), form.degree == 2 else { return nil }
                let a = form.coefficient(2), b = form.coefficient(1), c = form.coefficient(0), match = Equation(left: Simplify.run(b * b), right: Simplify.expand(.integer(4) * a * c))
                guard let k = letters.subtracting([x]).first, let (values, working) = AlgebraTasks.roots(match, k) else { return nil }
                steps = [Step("Use b² = 4ac", "A perfect square is one bracket twice, so as an equation it has just one root.", [MathLine(match.left, match.right)])] + working
                sets = values.map { [k: $0] }
            } else if !roots.isEmpty {
                guard equations.count == 1, let known = roots.first.flatMap(value), roots.allSatisfy({ value($0)?.letter == known.letter }), letters.contains(known.letter), !isAlways else { return nil }
                let x = known.letter, put = roots.compactMap { value($0)?.value }.map { root in Equation(left: Simplify.run(equations[0].left.substituting(x, with: root)), right: Simplify.run(equations[0].right.substituting(x, with: root))) }
                steps = [Step(put.count == 1 ? "Put \(x) = \(Format.text(known.value)) in" : "Put each solution in", put.count == 1 ? "It's a solution, so it makes the equation true." : "They make the equation true.", put.map { MathLine($0.left, $0.right) })]
                sets = AlgebraTasks.settle(put, &steps)
                if asked.want == .other || !wanted.isEmpty && wanted.isSubset(of: [x]) {
                    // The other solution, once the equation is all numbers.
                    guard put.count == 1, asked.want == .other || asked.sort.isEmpty == false, sets?.count == 1, let set = sets?.first, wanted.isSubset(of: [x]) else { return nil }
                    let full = Equation(left: set.reduce(equations[0].left) { $0.substituting($1.key, with: $1.value) }, right: set.reduce(equations[0].right) { $0.substituting($1.key, with: $1.value) })
                    guard full.left.symbols.union(full.right.symbols) == [x], let (all, working) = AlgebraTasks.roots(full, x), all.count == 2, all.contains(where: { Simplify.run($0 - known.value).isZero }), let other = all.first(where: { !Simplify.run($0 - known.value).isZero }) else { return nil }
                    if !set.isEmpty { steps.append(Step("Put \(set.sorted { $0.key < $1.key }.map { "\($0.key) = \(Format.text($0.value))" }.joined(separator: ", ")) back", "Now \(x) is the only letter left, so it can be solved for both solutions.", [MathLine(full.left, full.right)])) }
                    return told("the other solution", [MathLine(.symbol(x), shown(other))], steps + working)
                }
                letters.remove(x)
            } else if equations.count == 1, letters.count > 1, isAlways || (!targets.isEmpty && targets.allSatisfy { if case .symbol = $0 { true } else { false } }), let found = matched(letters, wanted.union(sorts.keys).union(inConditions)) {
                (sets, steps) = found
            } else {
                guard !isAlways else { return nil }
                sets = AlgebraTasks.settle(equations, &steps)
            }
            guard var sets, !sets.isEmpty, asked.want != .other else { return nil }
            // (Once a letter's been made the subject of a formula, it's a size: the root over nought.)
            if let subject, sets.count == 2, sets.contains(where: { ($0[subject]?.evaluate() ?? 0) < 0 }) { sets = sets.filter { ($0[subject]?.evaluate() ?? 0) > 0 } }
            // "Make x the subject of y = 4 − 3x and use it to work out x when y = −8": the letter on its own first, and then the numbers.
            if let subject, targets == [.symbol(subject)], sets.count == 1, let value = sets[0][subject], let working = AlgebraTasks.made(subject, equations, value) { steps = working }
            // Only the ones that fit what the letters are said to be.
            guard Set(sorts.keys).union(named).union(inConditions).union(wanted).isSubset(of: letters), loose.isEmpty || letters.count == 1 else { return nil }
            var sort = sorts
            if !loose.isEmpty, let x = letters.first { sort[x] = (sort[x] ?? Sort()) + loose }
            let before = sets.count
            // (Below nought, whether it's a "whole number" isn't agreed.)
            guard !sort.contains(where: { letter, sort in sort.isCounting && sets.contains { ($0[letter]?.evaluate() ?? -1) < 0 && $0[letter]?.number?.integer != nil } }) else { return nil }
            sets = sets.filter { set in
                sort.allSatisfy { letter, sort in set[letter].map(sort.fits) ?? false } && conditions.allSatisfy { $0.holds(set) }
            }
            guard !sets.isEmpty else { return nil }
            func written(_ set: Values, _ names: [String]) -> [MathLine] { names.compactMap { name in set[name].map { MathLine(.symbol(name), shown($0)) } } }
            if sets.count < before {
                let names = letters.sorted().filter { sets[0][$0] != nil }
                let reasons = sort.sorted { $0.key < $1.key }.map { letter, sort in "\(letter) is \((sort.isWhole && sort.tests.isEmpty ? ["a whole number"] : []).isEmpty ? sort.said.joined(separator: " and ") : (["a whole number"] + sort.said).joined(separator: " and "))" } + inequalities.map { $0.replacingOccurrences(of: "-", with: "−") }
                steps.append(Step("Keep \(sets.count == 1 ? "the one" : "the ones") that fit\(sets.count == 1 ? "s" : "")", reasons.joined(separator: ", and ") + ".", sets.flatMap { written($0, names) }))
            }
            // What's asked of them.
            if targets.isEmpty {
                guard ask == nil || !asked.noun.isEmpty || !asked.sort.isEmpty || asked.isRange else { return nil }
                targets = letters.sorted().map { .symbol($0) }
            }
            if targets.count > 1 {
                // "The sum of x and y": one of each.
                if [.sum, .product, .difference].contains(asked.want), !asked.targets.isEmpty, sets.count == 1 {
                    let values = targets.map { sets[0].reduce($0) { $0.substituting($1.key, with: $1.value) } }
                    guard values.allSatisfy({ $0.symbols.isEmpty }), asked.sort.isEmpty, let (value, step) = made(asked.want, values) else { return nil }
                    return told(Format.text(targets[0]), [MathLine(shown(value))], steps + [step])
                }
                guard asked.want == .values, asked.sort.isEmpty, rounding == nil, asked.many == nil || asked.many == targets.count else { return nil }
                let names = targets.compactMap { if case .symbol(let name) = $0 { name } else { nil } }
                let lines = sets.map { written($0, names) }
                guard names.count == targets.count, lines.allSatisfy({ $0.count == names.count && $0.allSatisfy { $0.parts[1].symbols.isEmpty } }) else { return nil }
                if lines.count == 1 { return told(names.joined(separator: " and "), [MathLine(.symbol(lines[0].map(\.text).joined(separator: ", ")))], steps) }
                return told(names.joined(separator: " and "), [MathLine(.symbol(lines.map { $0.map(\.text).joined(separator: ", ") }.joined(separator: " or ")))], steps)
            }
            let target = targets[0]
            var values: [Expr] = []
            for set in sets {
                var value = target
                for _ in 0..<2 { value = set.reduce(value) { $0.substituting($1.key, with: $1.value) } }
                let result = Simplify.expand(value)
                guard result.symbols.isEmpty, result.evaluate() != nil else { return nil }
                if !values.contains(where: { Simplify.run($0 - result).isZero }) { values.append(result) }
            }
            var isLetter = false
            if case .symbol = target { isLetter = true }
            if !isLetter { steps.append(Step("Put \(sets.count > 1 ? "each one" : target.symbols.count > 1 ? "them" : "it") into \(Format.text(target))", "\(target.symbols.count > 1 ? "Put each number in place of its letter" : "Put the number in place of \(target.symbols.first ?? "the letter")"), with a bracket round it if it's negative.", values.map { MathLine(target, $0) })) }
            if !asked.sort.isEmpty {
                guard !asked.sort.isCounting else { return nil }
                others = values.filter { !asked.sort.fits($0) }
                values = values.filter(asked.sort.fits)
                guard !values.isEmpty else { return nil }
                if others?.isEmpty == false { steps.append(Step("Keep the one\(values.count == 1 ? " that's" : "s that are") \((asked.sort.isWhole && asked.sort.tests.isEmpty ? ["a whole number"] + asked.sort.said : asked.sort.said).joined(separator: " and "))", "", values.map { MathLine(target, $0) })) }
            }
            guard asked.many == nil || asked.many == values.count else { return nil }
            if asked.want != .values {
                guard let (value, step) = made(asked.want, values) else { return nil }
                let isPicked = [.largest, .smallest, .larger, .smaller].contains(asked.want)
                return finished(target, isPicked && isLetter, [value], steps + [step])
            }
            // (How the values go in, before what they come to.)
            if !isLetter, sets.count == 1, let last = steps.last, last.title.hasPrefix("Put it into") {
                let used = sets[0].filter { target.symbols.contains($0.key) }, name = Format.text(target), brackets = used.count > 1 ? "Put brackets round each value, " : "Put brackets round the value, "
                steps[steps.count - 1] = last.hinted(used.count > 1 ? "Put the values into \(name)" : nil, brackets + (!name.contains("(") && name.contains { "²³⁴⁵⁶".contains($0) }
                    ? "so the power covers all of it. Do the power before you multiply, divide, add or take away." : "so a power or a minus covers all of it."))
            }
            // ("The value of x²", and it comes to two different things.)
            guard isLetter || values.count == 1 || ["values", "solutions"].contains(asked.noun) else { return nil }
            asked.want = .values
            return finished(target, isLetter, values, steps)
        }

        private func finished(_ target: Expr, _ isLetter: Bool, _ values: [Expr], _ steps: [Step]) -> Problem? {
            var steps = steps
            var lines = values.map { isLetter ? MathLine(target, shown($0)) : MathLine(shown($0)) }
            if let rounding {
                let near = values.map { value in value.number?.rational.flatMap { $0.isInteger ? Format.text(value) : nil } ?? value.evaluate().flatMap { AlgebraWords.written($0, rounding) } }.compactMap { $0 }
                guard near.count == values.count else { return nil }
                lines = near.map { isLetter ? MathLine(target, .symbol($0)) : MathLine(.symbol($0)) }
                steps.append(Step("Round to \(rounding.count) \(rounding.isFigures ? "significant figure" : "decimal place")\(rounding.count == 1 ? "" : "s")", "", lines))
            }
            return told(Format.text(target), lines, steps)
        }

        /// The letter the rest is written in: the one that's neither asked for nor said to be anything. x, where there's a choice.
        private func variable(_ letters: Set<String>, _ found: Set<String>) -> String? {
            if let over { return letters.contains(over) && !found.contains(over) ? over : nil }
            let left = letters.subtracting(found)
            return left.count == 1 ? left.first : left.contains("x") ? "x" : nil
        }

        /// Two sides that are the same whatever x is, "(x + 4)² ≡ x² + ax + b": the number in front of each power of x is the same on both.
        private func matched(_ letters: Set<String>, _ wanted: Set<String>) -> (sets: [Values], steps: [Step])? {
            guard let x = variable(letters, wanted), let form = PolynomialForm(equations[0].left - equations[0].right, in: x), let left = PolynomialForm(equations[0].left, in: x), let right = PolynomialForm(equations[0].right, in: x),
                  left.degree > 0, right.degree > 0, form.degree <= 6 else { return nil }
            let powers = (0...max(left.degree, right.degree)).reversed()
            let pairs = powers.map { Equation(left: Simplify.run(left.coefficient($0)), right: Simplify.run(right.coefficient($0))) }.filter { !Simplify.expand($0.left - $0.right).isZero }
            var working: [Step] = []
            guard !pairs.isEmpty, let sets = AlgebraTasks.settle(pairs, &working), !sets.isEmpty, sets.allSatisfy({ set in letters.subtracting([x]).allSatisfy { set[$0]?.symbols.isEmpty ?? false } }) else { return nil }
            // "x² + 7x + 10 = (x + a)(x + b)" is only a quadratic to factorise.
            let sides = [(equations[0].left, equations[0].right), (equations[0].right, equations[0].left)]
            for (plain, product) in sides {
                guard plain.symbols == [x], letters.count == 3, case .multiply(let brackets) = product, brackets.count == 2, let whole = Polynomial(plain, in: x), whole.degree == 2, whole.coefficient(2) == Rational(1) else { continue }
                let names = brackets.compactMap { bracket -> String? in
                    guard case .add(let parts) = bracket, parts.count == 2, parts.contains(.symbol(x)) else { return nil }
                    return parts.compactMap { if case .symbol(let name) = $0, name != x { name } else { nil } }.first
                }
                guard names.count == 2, names[0] != names[1], let a = sets[0][names[0]], let b = sets[0][names[1]], a.number?.integer != nil, b.number?.integer != nil else { continue }
                let found = Expr.multiply([Simplify.run(.symbol(x) + a), Simplify.run(.symbol(x) + b)])
                return (sets, [Step("Factorise", "Find two numbers that multiply to \(Format.number(.exact(whole.coefficient(0)))) and add to \(Format.number(.exact(whole.coefficient(1)))).", [MathLine(plain, found)])])
            }
            let open = [equations[0].left, equations[0].right].filter(Engine.containsBrackets).count
            let steps = [Step(open == 1 ? "Multiply out the brackets" : "Multiply out both sides", "Then the two sides can be compared, one power of \(x) at a time.", [MathLine(Simplify.expand(equations[0].left), Simplify.expand(equations[0].right))]),
                         Step("Match the two sides", "They're the same whatever \(x) is, so the number in front of each power of \(x) is the same on both.", pairs.map { MathLine($0.left, $0.right) })]
            return (sets, steps + working)
        }

        /// "0 < a < 5", "a < b": its sides, and whether values keep to it.
        private struct Condition {
            var sides: [Expr], signs: [Character]
            /// "u > 0"
            var isPositive: Bool {
                guard sides.count == 2, let sign = signs.first else { return false }
                if case .symbol = sides[0], ">≥".contains(sign), let low = sides[1].evaluate() { return low >= 0 }
                if case .symbol = sides[1], "<≤".contains(sign), let low = sides[0].evaluate() { return low >= 0 }
                return false
            }
            func holds(_ set: Values) -> Bool {
                let sizes = sides.compactMap { side in set.reduce(side) { $0.substituting($1.key, with: $1.value) }.evaluate() }
                guard sizes.count == sides.count else { return false }
                return signs.indices.allSatisfy { index in
                    let (a, b) = (sizes[index], sizes[index + 1]), isSame = abs(a - b) < 1e-9 * max(1, abs(a))
                    switch signs[index] { case "<": return a < b && !isSame; case ">": return a > b && !isSame; case "≤": return a < b || isSame; default: return a > b || isSame }
                }
            }
        }
        private static func sides(_ text: String) -> Condition? {
            let signs = text.filter { "<>≤≥".contains($0) }, sides = text.split(whereSeparator: { "<>≤≥".contains($0) }).compactMap { Parser.expression($0.trimmingCharacters(in: .whitespaces)) }
            return sides.count == signs.count + 1 ? Condition(sides: sides, signs: Array(signs)) : nil
        }

        /// In decimals, where the question is.
        private func shown(_ value: Expr) -> Expr { isInDecimals ? IntegralReading.decimals(value) : value }
        private func told(_ question: String, _ answers: [MathLine], _ steps: [Step]) -> Problem {
            var problem = Problem(kind: .worded(question: question, answers: answers), text: "", usesDecimals: false)
            problem.lead = steps
            return problem
        }
    }

    // MARK: Solving

    static func equation(_ text: String) -> Equation? {
        let sides = text.replacingOccurrences(of: "≡", with: "=").split(separator: "=", omittingEmptySubsequences: false)
        guard sides.count == 2, let left = Parser.expression(String(sides[0])), let right = Parser.expression(String(sides[1])) else { return nil }
        return Equation(left: left, right: right)
    }

    /// An equation in one letter solved, where every answer is an exact value of it.
    static func roots(_ equation: Equation, _ x: String) -> (values: [Expr], steps: [Step])? {
        for (one, other) in [(equation.left, equation.right), (equation.right, equation.left)] where one == .symbol(x) && other.symbols.isEmpty { return ([Simplify.run(other)], []) }
        guard let solution = Engine.solve(Problem(kind: .solve([equation], unknowns: [x]), text: "", usesDecimals: false), angles: .degrees), !solution.answers.isEmpty else { return nil }
        let values = solution.answers.compactMap { line in line.relation == "=" && line.parts.count == 2 ? line.parts[1] : nil }
        guard values.count == solution.answers.count, values.allSatisfy({ $0.symbols.isEmpty && $0.evaluate() != nil }) else { return nil }
        return (values, solution.steps.filter { $0.title != "Check" })
    }

    /// One formula and the numbers for its other letters: x made the subject of it, and the numbers put into that. Nil where it isn't as simple as that, or doesn't come to `value`.
    private static func made(_ x: String, _ equations: [Equation], _ value: Expr) -> [Step]? {
        func letters(_ equation: Equation) -> Set<String> { equation.left.symbols.union(equation.right.symbols) }
        let formulas = equations.filter { letters($0).count > 1 }
        guard formulas.count == 1, formulas[0].left != .symbol(x), formulas[0].right != .symbol(x), let (answer, working) = Formulas.subject(x, of: formulas[0]), !working.isEmpty, !answer.contains(x) else { return nil }
        var known: [(letter: String, value: Expr)] = []
        for equation in equations where letters(equation).count < 2 {
            if case .symbol(let name) = equation.left, equation.right.symbols.isEmpty { known.append((name, equation.right)) } else { return nil }
        }
        let put = known.reduce(answer) { $0.substituting($1.letter, with: $1.value) }
        guard !known.isEmpty, answer.symbols.isSubset(of: Set(known.map(\.letter))), put.symbols.isEmpty, Simplify.run(put - value).isZero else { return nil }
        return working + [Step("Put in what's known", known.map { "\($0.letter) = \(Format.text($0.value))" }.joined(separator: ", ") + ".", [MathLine(.symbol(x), value)])]
    }

    /// Every set of values that makes all the equations true. A letter that nothing settles is left in the values of the others. Nil where they can't be solved.
    static func settle(_ equations: [Equation], _ steps: inout [Step]) -> [[String: Expr]]? {
        guard equations.count <= 5 else { return nil }
        var left: [Equation] = []
        for equation in equations {
            let one = Equation(left: Simplify.run(equation.left), right: Simplify.run(equation.right))
            let gap = Simplify.expand(one.left - one.right)
            if gap.symbols.isEmpty { guard let size = gap.evaluate() else { return nil }; if abs(size) > 1e-9 { return [] }; continue }
            left.append(one)
        }
        guard !left.isEmpty else { return [[:]] }
        func letters(_ equation: Equation) -> Set<String> { equation.left.symbols.union(equation.right.symbols) }
        // Two in the same two letters, solved the usual way.
        if left.count == 2, letters(left[0]) == letters(left[1]), letters(left[0]).count == 2, let solution = Engine.solve(Problem(kind: .solve(left, unknowns: []), text: "", usesDecimals: false), angles: .degrees) {
            let sets = (solution.answerSets ?? [solution.answers]).map { set in
                Dictionary(set.compactMap { line -> (String, Expr)? in if line.relation == "=", line.parts.count == 2, case .symbol(let name) = line.parts[0], line.parts[1].symbols.isEmpty { (name, line.parts[1]) } else { nil } }, uniquingKeysWith: { a, _ in a })
            }
            if !sets.isEmpty, sets.allSatisfy({ $0.count == 2 }) { steps += solution.steps.filter { $0.title != "Check" }; return sets }
        }
        // What's told to be a number goes in first, all of it together: "v = 30, u = 10 and a = 4".
        func given(_ equation: Equation) -> (letter: String, value: Expr)? {
            for (one, other) in [(equation.left, equation.right), (equation.right, equation.left)] { if case .symbol(let name) = one, other.symbols.isEmpty { return (name, other) } }
            return nil
        }
        let known = left.compactMap(given)
        if !known.isEmpty {
            guard Set(known.map(\.letter)).count == known.count else { return nil }
            let values = Dictionary(uniqueKeysWithValues: known.map { ($0.letter, $0.value) })
            func put(_ expr: Expr) -> Expr { known.reduce(expr) { $0.substituting($1.letter, with: $1.value) } }
            let others = left.filter { given($0) == nil }, rest = others.map { Equation(left: put($0.left), right: put($0.right)) }
            if zip(others, rest).contains(where: { $0 != $1 }) {
                steps.append(Step("Put in what's known", known.map { "\($0.letter) = \(Format.text($0.value))" }.joined(separator: ", ") + ".", rest.filter { !letters($0).isEmpty }.map { MathLine($0.left, $0.right) }))
            }
            // (One that's left as "v = 12 + 5 × 3" only has to be worked out.)
            if rest.count == 1, let last = given(rest[0]) {
                let value = Simplify.run(last.value)
                guard value.evaluate() != nil else { return nil }
                // (F = ke with k and e told is only that sum.)
                if others.count == 1, given(others[0]) == nil, let step = steps.last, step.title == "Put in what's known", others[0].left == .symbol(last.letter) || others[0].right == .symbol(last.letter) { steps[steps.count - 1] = Step("Put the numbers in", "", step.lines) }
                steps.append(Step("Work it out", "", [MathLine(.symbol(last.letter), value)]))
                return [values.merging([last.letter: value]) { $1 }]
            }
            return settle(rest, &steps)?.map { set in
                set.mapValues { value in Simplify.run(put(value)) }.merging(values) { _, b in b }
            }
        }
        /// The rest with one letter's value put in, and what they come to.
        func rest(without index: Int, _ x: String, _ value: Expr, _ steps: inout [Step], isShown: Bool) -> [[String: Expr]]? {
            var others = left
            others.remove(at: index)
            let changed = others.contains { letters($0).contains(x) }
            others = others.map { Equation(left: $0.left.substituting(x, with: value), right: $0.right.substituting(x, with: value)) }
            let still = others.reduce(into: Set<String>()) { $0.formUnion(letters($1)) }
            var working: [Step] = changed ? [Step("Put \(x) = \(Format.text(value)) in", still.count == 1 ? "That leaves only \(still.first!) to find." : "", others.filter { !letters($0).isEmpty }.map { MathLine($0.left, $0.right) })] : []
            guard let sets = settle(others, &working) else { return nil }
            if isShown { steps += working }
            return sets.map { set in
                var set = set
                set[x] = Simplify.expand(set.reduce(value) { $0.substituting($1.key, with: $1.value) })
                return set
            }
        }
        let single = left.indices.first { letters(left[$0]).count == 1 }
        if let index = single, let x = letters(left[index]).first {
            guard let (values, working) = roots(left[index], x) else { return nil }
            steps += working
            var all: [[String: Expr]] = []
            for (place, value) in values.enumerated() { guard let sets = rest(without: index, x, value, &steps, isShown: place == 0) else { return nil }; all += sets }
            return all
        }
        // One letter in terms of the others.
        for index in left.indices {
            for x in letters(left[index]).sorted() {
                guard let form = PolynomialForm(left[index].left - left[index].right, in: x), form.degree == 1, form.coefficient(1).symbols.isEmpty, !form.coefficient(1).isZero else { continue }
                let value = Simplify.expand(-form.coefficient(0) / form.coefficient(1))
                let front = Simplify.run(form.coefficient(1)), isAlone = front == .one || front == .minusOne
                steps.append(Step("Get \(x) on its own", isAlone ? "Take everything else to the other side." : "Take everything else to the other side, then divide by the number in front of \(x).", [MathLine(.symbol(x), value)]))
                return rest(without: index, x, value, &steps, isShown: true)
            }
        }
        return nil
    }
}

private extension Rational {
    var whole: Int? { isInteger ? Int(exactly: numerator) : nil }
}
