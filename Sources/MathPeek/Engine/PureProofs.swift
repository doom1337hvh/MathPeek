import Foundation

/// Proofs about whole numbers ("Prove that (n + 3)² − (n − 1)² is a multiple of 8"), counterexamples, and expressions that are never negative.
/// Only what's true is ever proved: the statement is checked first, for every whole number at once, and nothing is said if it isn't so.
enum PureProofs {
    private typealias Q = PureQuestion

    static func problem(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 1 else { return nil }
        var ask = q.ask.replacingOccurrences(of: #"["“”‘]|(?<![a-z])'|'(?![a-z])"#, with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard ask.range(of: #"\b(?:prove|show|disprove|counter-? ?examples?)\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        // "Prove that if n is odd then n² is odd", "…is a multiple of 8 when n is odd": said of all odd n.
        let kinds = #" is (?:an? |any )?(?:positive )?(odd|even)(?: positive)?(?: (?:integer|number|whole number))?"#
        if let m = Q.whole(#"((?:prove|show)[^.]*? that) (?:if|when|where|for) ([a-z])"# + kinds + #",? (?:then )?(.+)"#, ask) { ask = "\(m[1]) \(m[4]) for all \(m[3]) integers \(m[2])" }
        else if let m = Q.whole(#"((?:prove|show)[^.]*? that .+?),? (?:if|when|where) ([a-z])"# + kinds, ask) { ask = "\(m[1]) for all \(m[3]) integers \(m[2])" }
        return counterexample(ask, q) ?? notPrime(ask, q) ?? multiple(ask, q) ?? neverNegative(ask, q)
    }

    private static let prove = #"(?:prove|show)(?:,? (?:algebraically|by exhaustion|by deduction|using algebra|by algebra|using proof by exhaustion|by completing the square),?)? that "#
    private static let kind = #"(?:(?:positive|negative|non-zero|non-negative|natural|whole|odd|even) )*"#
    /// "for all positive integer values of n", "for any integer n", "where n is an integer", "for n ∈ ℕ"
    private static let always = #"(?:,? (?:(?:for |where |when |if )?(?:all|any|every|each) "# + kind + #"(?:integers?|numbers?|integer values?|values?)?(?: values?)?(?: of)?(?: ?[a-z]\b)?(?: ?[>≥] ?\d+)?|(?:where|when|if|for) [a-z] (?:is|are) (?:an? |any )?"# + kind + #"(?:integers?|numbers?)|(?:for |where )?(?:all )?[a-z] ?∈ ?(?:ℕ|ℤ|N|Z)(?:\^\(?\+\)?)?))?"#

    // MARK: What's said of a whole number

    /// A multiple of 8 (8, 0), odd (2, 1), one more than a multiple of 4 (4, 1), or not a multiple of 4.
    private struct Claim { var of: Int, rest: Int, isNot: Bool, words: String }

    private static func claim(_ text: String) -> Claim? {
        let never = #"(?:always )?(not |never )?(?:always )?(?:exactly )?"#
        if let m = Q.whole(never + #"(?:divisible by|(?:an? )?(?:integer )?multiples? of) (\d+)"#, text), let k = Int(m[2]), k >= 2, k <= 1000 { return Claim(of: k, rest: 0, isNot: !m[1].isEmpty, words: "a multiple of \(k)") }
        if let m = Q.whole(never + #"(?:an? )?(even|odd)(?: number| integer)?"#, text), m[1].isEmpty { return Claim(of: 2, rest: m[2].lowercased() == "odd" ? 1 : 0, isNot: false, words: m[2].lowercased()) }
        let small = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5]
        if let m = Q.whole(#"(?:always )?(\d+|one|two|three|four|five) (more|less) than (?:an? )?multiple of (\d+)"#, text), let k = Int(m[3]), k >= 2, k <= 1000, let r = small[m[1].lowercased()] ?? Int(m[1]), r < k {
            let isMore = m[2].lowercased() == "more"
            return Claim(of: k, rest: isMore ? r : k - r, isNot: false, words: "\(r) \(isMore ? "more" : "less") than a multiple of \(k)")
        }
        return nil
    }

    /// What it's said about: maths in one letter, or whole numbers described in words.
    private static func subject(_ text: String, _ q: PureQuestion) -> (expr: Expr, lead: [Step])? {
        if let expr = q.exactMaths(text), !expr.symbols.isEmpty, expr.symbols.count <= 2 { return (expr, []) }
        let counts = ["two": 2, "three": 3, "four": 4, "five": 5, "six": 6]
        func count(_ text: String) -> Int? { counts[text.lowercased()] ?? Int(text) }
        let n = Expr.symbol("n"), whole = #"(?:positive )?(even |odd )?(?:positive )?(?:integers|numbers|whole numbers|natural numbers|integer|number|whole number)"#
        func start(_ parity: String) -> (first: Expr, step: Int) {
            switch parity.trimmingCharacters(in: .whitespaces).lowercased() {
            case "even": (.multiply([.two, n]), 2)
            case "odd": (.add([.multiply([.two, n]), .one]), 2)
            default: (n, 1)
            }
        }
        // "the sum of three consecutive even numbers", "the difference between the squares of two consecutive odd numbers"
        if let m = Q.whole(#"(?:the )?(sum|product|difference) (?:of|between) (the squares of )?(?:any )?(\d|two|three|four|five|six) consecutive "# + whole, text), let count = count(m[3]), count >= 2, count <= 6 {
            var (first, step) = start(m[4])
            let isSquared = !m[2].isEmpty
            // (Two odd numbers either side of an even one: 2n − 1 and 2n + 1 come to less.)
            if count == 2, m[4].lowercased().hasPrefix("odd") { first = .add([.multiply([.two, n]), .integer(-1)]) }
            let numbers = (0..<count).map { Simplify.run(.add([first, .integer($0 * step)])) }, parts = numbers.map { isSquared ? Expr.power($0, .two) : $0 }
            let expr: Expr
            switch m[1].lowercased() {
            case "sum": expr = .add(parts)
            case "product": guard count <= 4 else { return nil }; expr = .multiply(parts)
            // (The bigger one less the smaller.)
            default: guard count == 2, isSquared else { return nil }; expr = parts[1] - parts[0]
            }
            return (expr, [Step("Write the numbers with n", m[4].isEmpty ? "Consecutive numbers go up in ones." : (m[4].lowercased().hasPrefix("odd") ? "An odd number is one more than an even one, 2n, and odd numbers go up in twos." : "An even number is 2 times something, and even numbers go up in twos."), [MathLine(.symbol(numbers.map(Format.text).joined(separator: ", ")))]), Step("Write what's said about them", "Put those into the words of the question.", [MathLine(expr)])])
        }
        // "the square of any odd number", "the sum of two odd numbers", "the product of an even number and an odd number"
        func one(_ parity: String, _ letter: String) -> Expr { parity.lowercased().hasPrefix("even") ? .multiply([.two, .symbol(letter)]) : .add([.multiply([.two, .symbol(letter)]), .one]) }
        if let m = Q.whole(#"(?:the )?square of (?:any |an |every )(even|odd) (?:positive )?(?:integer|number)"#, text) {
            let expr = Expr.power(one(m[1], "n"), .two)
            return (expr, [Step("Write any \(m[1].lowercased()) number with n", m[1].lowercased() == "odd" ? "One more than an even number." : "2 times something.", [MathLine(one(m[1], "n"))])])
        }
        var pair: (String, String, String)?
        if let m = Q.whole(#"(?:the )?(sum|product|difference) (?:of|between) (?:any )?(?:two|2) (even|odd) (?:positive )?(?:integers|numbers)"#, text) { pair = (m[1], m[2], m[2]) }
        if let m = Q.whole(#"(?:the )?(sum|product|difference) (?:of|between) (?:any |an )(even|odd) (?:integer |number )?and (?:any |an )(even|odd) (?:integer|number)"#, text) { pair = (m[1], m[2], m[3]) }
        if let (what, a, b) = pair {
            let first = one(a, "m"), second = one(b, "n")
            let expr = what.lowercased() == "sum" ? .add([first, second]) : (what.lowercased() == "product" ? .multiply([first, second]) : first - second)
            return (expr, [Step("Write the two numbers with letters", "Different letters, as they needn't be the same number.", [MathLine(first), MathLine(second)]), Step("Write what's said about them", "Put those into the words of the question.", [MathLine(expr)])])
        }
        return nil
    }

    /// The whole expression as K(…) + r, where every number in it lets it be.
    private static func shared(_ expr: Expr, _ k: Int, _ rest: Int) -> (inside: Expr, text: Expr)? {
        let whole = Simplify.expand(Simplify.run(expr - .integer(rest)))
        if whole.isZero { return nil }
        var inside: [Expr] = []
        for term in whole.isSumOfTerms ?? [whole] {
            // (A plain number is its own coefficient.)
            let (number, letters): (Number, Expr) = if case .number(let plain) = term { (plain, .one) } else { Simplify.splitCoefficient(term) }
            // (Letters to whole powers only: n/2 or √n needn't be whole.)
            guard let size = number.rational, size.isInteger, size.numerator % k == 0, letters.factorList.allSatisfy({ factor in
                let (base, power) = Simplify.asPower(factor)
                if case .symbol = base, let n = power.number?.integer, n >= 0 { return true }
                return factor.isOne
            }) else { return nil }
            inside.append(Simplify.multiply([.integer(size.numerator / k), letters]))
        }
        let left = Simplify.run(inside.count == 1 ? inside[0] : .add(inside))
        let product: Expr = left.isSumOfTerms != nil ? .multiply([.integer(k), left]) : Simplify.multiply([.integer(k), left])
        return (left, rest == 0 ? product : .add([product, .integer(rest)]))
    }

    private static func multiple(_ ask: String, _ q: PureQuestion) -> Problem? {
        guard let m = Q.whole(#"(?:for (?:all|any|every) "# + kind + #"(?:integers?|numbers?|integer values?)?(?: values?)?(?: of)? ?[a-z],? )?"# + prove + #"(?:if [a-z] is (?:an? |any )?"# + kind + #"(?:integer|number),? (?:then )?)?(.+?),? (?:is|are|will be|must be|gives) ((?:always |never |not |even|odd|exactly |divisible|an? |a?multiples? |\d+ |one |two |three |four |five ).*?)"# + always, ask),
              let claim = claim(m[2]), var (expr, lead) = subject(m[1], q) else { return nil }
        // Where n is only ever odd, or even, it's written that way: 2k + 1.
        if lead.isEmpty, let only = Q.groups(#"\b(?:for|of|if|when|where) (?:all |any |every |[a-z] is (?:an? )?)?(?:positive )?(odd|even)\b"#, in: ask) {
            guard expr.symbols.count == 1, let n = expr.symbols.first, n != "k" else { return nil }
            let isOdd = only[1].lowercased() == "odd", put: Expr = isOdd ? .add([.multiply([.two, .symbol("k")]), .one]) : .multiply([.two, .symbol("k")])
            lead = [Step("Write \(n) as \(isOdd ? "2k + 1" : "2k")", isOdd ? "An odd number is one more than an even one." : "An even number is 2 times something.", [MathLine(.symbol(n), put)])]
            expr = expr.substituting(n, with: put)
        }
        let expanded = Simplify.expand(Simplify.run(expr)), title = "a proof that it's \(claim.isNot ? "never " : "")\(claim.words)"
        let opening = expanded == Simplify.run(expr) ? [] : [Step("Multiply out and collect", "Multiply out every bracket, then add up the like terms.", [MathLine(expr, expanded)])]
        if !claim.isNot, let (inside, text) = shared(expanded, claim.of, claim.rest) {
            let ending = claim.rest == 0 ? "\(Format.text(inside)) is a whole number, so \(claim.of) times it is \(claim.words == "even" ? "even" : "a multiple of \(claim.of)")." : "\(claim.of) times a whole number, and \(claim.rest) more: \(claim.words)."
            return Pure.told(title, [MathLine(text)], lead + opening + [Step("Take out the \(claim.of)", ending, [MathLine(expanded, text)]).hinted(nil, claim.rest == 0 ? "That shows it's \(claim.of) times a whole number." : "That shows how much more than a multiple of \(claim.of) it is.")], note: "So it's always \(claim.words).")
        }
        let letters = expanded.symbols
        guard letters.count == 1, let n = letters.first, let form = Polynomial(expanded, in: n), form.degree >= 1, form.coefficients.allSatisfy(\.isInteger) else { return nil }
        // Numbers in a row multiplied together: of two in a row one is even, of three one is a multiple of 3 as well.
        if !claim.isNot, claim.rest == 0, let row = inARow(form, claim.of) {
            let why = row.count == 2 ? "Two whole numbers in a row: one of them is even." : "Three whole numbers in a row: one is a multiple of 3 and at least one is even, so the product is a multiple of 6."
            return Pure.told(title, [MathLine(row.product)], lead + opening + [Step("Factorise it", why, [MathLine(expanded, row.product)]).hinted(nil, "Look for whole numbers in a row multiplied together. What must be true of one of them?")], note: "So it's always \(claim.words).")
        }
        // Every kind of whole number in turn: n = 2k and n = 2k + 1.
        guard claim.of <= 4 else { return nil }
        var lines: [MathLine] = []
        for left in 0..<claim.of {
            let put = Simplify.run(.add([.multiply([.integer(claim.of), .symbol("k")]), .integer(left)]))
            let value = Simplify.expand(Simplify.run(expanded.substituting(n, with: put)))
            guard let constant = Polynomial(value, in: "k")?.coefficient(0), constant.isInteger else { return nil }
            let rest = ((constant.numerator % claim.of) + claim.of) % claim.of
            guard claim.isNot ? rest != 0 : rest == claim.rest else { return nil }
            let written = shared(value, claim.of, rest)?.text ?? value
            lines.append(MathLine(.symbol("\(n) = \(Format.text(put))"), written, relation: "gives"))
        }
        let ending = claim.isNot ? "None of them is a multiple of \(claim.of): there's always something left over." : "Every one of them is \(claim.words)."
        return Pure.told(title, lines, lead + opening + [Step("Try every kind of whole number", "Any whole number is \(claim.of == 2 ? "even, 2k, or odd, 2k + 1" : (0..<claim.of).map { $0 == 0 ? "\(claim.of)k" : "\(claim.of)k + \($0)" }.joined(separator: ", ")).", lines), Step("See what they have in common", ending).hinted(nil, "Look at what's left over each time.")],
                         note: "So it's \(claim.isNot ? "never" : "always") \(claim.words).")
    }

    /// c·n(n + 1) or c·(n − 1)n(n + 1), wherever it starts, where that's enough to be a multiple of `k`.
    private static func inARow(_ form: Polynomial, _ k: Int) -> (product: Expr, count: Int)? {
        guard form.degree == 2 || form.degree == 3, form.leading.isInteger, (form.leading.numerator * (form.degree == 2 ? 2 : 6)) % k == 0 else { return nil }
        let n = Expr.symbol(form.variable)
        for start in -4...4 {
            let factors = (0..<form.degree).map { Simplify.run(.add([n, .integer(start + $0)])) }
            let product = Expr.multiply((form.leading == Rational(1) ? [] : [.number(.exact(form.leading))]) + factors)
            if Polynomial(Simplify.expand(product), in: form.variable) == form { return (product, form.degree) }
        }
        return nil
    }

    // MARK: Counterexamples

    private static func factors(_ value: Int) -> (Int, Int)? {
        guard value >= 4 else { return nil }
        var d = 2
        while d * d <= value { if value % d == 0 { return (d, value / d) }; d += 1 }
        return nil
    }

    private static func isPrime(_ value: Int) -> Bool { value >= 2 && factors(value) == nil }

    /// "Find a counterexample to the statement: n² + n + 1 is prime for all positive integers n"
    private static func counterexample(_ ask: String, _ q: PureQuestion) -> Problem? {
        let counter = #"counter-? ?example"#, said = #"(?:the |this )?(?:following )?(?:statement|claim|conjecture|proposition)?,? ?(?:that )?"#
        var text = ""
        if let m = Q.whole(#"(?:(?:find|give|write down|state|use|provide) )?an? "# + counter + #" (?:(?:to|that|which) (?:show|prove|disprove|shows|proves|disproves)(?: that)?|to|for|of) "# + said + "(.+)", ask) { text = m[1] }
        else if let m = Q.whole(#"disprove "# + said + "(.+?)(?:,? (?:by|using|with) (?:an? )?" + counter + ")?", ask) { text = m[1] }
        else if let m = Q.whole(#"(?:(?:by|using) (?:means of )?(?:an? )?"# + counter + #",? )?(?:prove|show)(?:,? (?:by|using) (?:means of )?(?:an? )?"# + counter + #",?)? that "# + said + #"(.+? (?:is|are) (?:not (?:true|correct|always true)|false|untrue|incorrect))(?:,? (?:by|using|with|by means of) (?:an? )?"# + counter + ")?", ask) { text = m[1] }
        else { return nil }
        text = text.replacingOccurrences(of: #",? (?:is|are) (?:not (?:true|correct|always true)|false|untrue|incorrect)$"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: CharacterSet(charactersIn: " ,."))
        // Which numbers it's said of.
        var from = 1, to = 400, isPrimes = false, isReal = false
        if let m = Q.groups(#",? (?:for|when|where) (?:all )?(?:integers? )?(\d+) ?(<|≤) ?[a-z] ?(<|≤) ?(\d+)$"#, in: text), let a = Int(m[1]), let b = Int(m[4]) {
            from = m[2] == "<" ? a + 1 : a
            to = m[3] == "<" ? b - 1 : b
            text = String(text.dropLast(m[0].count))
        } else if let m = Q.groups(#",? (?:for|where|when|if) (?:(?:all|any|every) )?(prime )?(real )?"# + kind + #"(?:integers?|numbers?|values?|primes?|integer values?)?(?: values?)?(?: of)?(?: ?[a-z]\b)?(?: ?(>|≥) ?(\d+))?$"#, in: text), !m[0].isEmpty {
            isPrimes = !m[1].isEmpty || m[0].lowercased().contains("prime")
            isReal = m[0].range(of: #"integer|natural|whole|prime"#, options: [.regularExpression, .caseInsensitive]) == nil
            if let k = Int(m[4]) { from = m[3] == ">" ? k + 1 : k }
            // ("For all odd numbers": then an even one is no counterexample.)
            if m[0].range(of: #"\b(?:odd|even|negative)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { return nil }
            text = String(text.dropLast(m[0].count))
        } else if let m = Q.groups(#",? (?:where|when|if|for) [a-z] is (?:an? |any )?(prime )?(?:positive |natural |whole )*(?:integer|number|prime)$"#, in: text) {
            isPrimes = m[0].lowercased().contains("prime")
            text = String(text.dropLast(m[0].count))
        } else { isReal = text.range(of: "[<>≤≥]", options: .regularExpression) != nil }
        guard from <= to, to <= 10_000 else { return nil }
        // One side bigger than the other: "x² > x for all x".
        if let m = Q.whole(#"([^<>≤≥=]+?) ?(<|>|≤|≥) ?([^<>≤≥=]+)"#, text) {
            guard isReal, let left = q.exactMaths(m[1]), let right = q.exactMaths(m[3]), left.symbols.union(right.symbols).count == 1, let x = left.symbols.union(right.symbols).first else { return nil }
            for (a, b) in [(0, 1), (1, 1), (-1, 1), (1, 2), (2, 1), (-2, 1), (-1, 2), (3, 1), (-3, 1), (4, 1), (5, 1), (-5, 1), (10, 1), (-10, 1)] {
                guard let value = Rational.make(a, b), !(q.positive.contains(x) && a <= 0) else { continue }
                let put = Expr.number(.exact(value)), l = Simplify.run(left.substituting(x, with: put)), r = Simplify.run(right.substituting(x, with: put))
                guard let p = l.evaluate(), let s = r.evaluate() else { continue }
                let holds = switch m[2] { case "<": p < s - 1e-12; case ">": p > s + 1e-12; case "≤": p <= s + 1e-12; default: p >= s - 1e-12 }
                if !holds {
                    let side = [Step("Try \(x) = \(Format.text(put))", "", [MathLine(left, l), MathLine(right, r)]), Step("Compare them", "\(Format.text(l)) isn't \(m[2] == "<" ? "less than" : (m[2] == ">" ? "greater than" : (m[2] == "≤" ? "less than or equal to" : "greater than or equal to"))) \(Format.text(r)), so the statement isn't true for every \(x).")]
                    return Pure.told("a counterexample", [MathLine(.symbol(x), put)], side, note: "One value that doesn't work is enough.")
                }
            }
            return nil
        }
        guard let m = Q.whole(#"(.+?) (?:is|gives|will be|are) (.+)"#, text), let expr = q.exactMaths(m[1]), expr.symbols.count == 1, let n = expr.symbols.first else { return nil }
        let isAboutPrimes = Q.whole(#"(?:always )?(?:an? )?prime(?: numbers?)?"#, m[2]) != nil, claimed = isAboutPrimes ? nil : claim(m[2])
        guard isAboutPrimes || claimed != nil, !isReal else { return nil }
        var tried: [MathLine] = []
        for k in from...to where !isPrimes || isPrime(k) {
            guard let value = Simplify.run(expr.substituting(n, with: .integer(k))).number?.rational, value.isInteger, value.numerator < 1_000_000_000_000 else { return nil }
            let size = value.numerator
            tried.append(MathLine(.symbol("\(n) = \(k)"), .integer(size), relation: "gives"))
            var why = ""
            if isAboutPrimes {
                if isPrime(size) { continue }
                why = factors(size).map { "\(size) = \($0.0) × \($0.1), so it isn't prime." } ?? "\(size) isn't a prime number."
            } else if let claimed {
                let rest = ((size % claimed.of) + claimed.of) % claimed.of
                if claimed.isNot ? rest != 0 : rest == claimed.rest { continue }
                why = "\(size) \(claimed.isNot ? "is" : "isn't") \(claimed.words)."
            }
            let shown = tried.count <= 6 ? tried : Array(tried.prefix(3)) + Array(tried.suffix(1))
            return Pure.told("a counterexample", [MathLine(.symbol(n), .integer(k))], [Step("Try values of \(n) one after another", tried.count <= 6 ? "" : "They all work until \(n) = \(k).", shown), Step("See the one that doesn't fit", why, [])], note: why)
        }
        return nil
    }

    /// "Show that n² + n + 41 is not prime when n = 41"
    private static func notPrime(_ ask: String, _ q: PureQuestion) -> Problem? {
        guard let m = Q.whole(prove + #"(?:when [a-z] ?= ?\d+,? )?(.+?) is not (?:an? )?prime(?: number)?,? (?:when|for|if) ([a-z]) ?= ?(\d+)(?:,? by (?:working out|finding|calculating|evaluating) .+)?"#, ask),
              let expr = q.exactMaths(m[1]), expr.symbols == [m[2]], let k = Int(m[3]), let value = Simplify.run(expr.substituting(m[2], with: .integer(k))).number?.rational, value.isInteger, let (a, b) = factors(value.numerator) else { return nil }
        // (41 × 43 where 41 is the number put in: the pair that shows why.)
        let pair = value.numerator % k == 0 && k > 1 && value.numerator / k > 1 ? (k, value.numerator / k) : (a, b)
        return Pure.told(Format.text(expr) + " when \(m[2]) = \(k)", [MathLine(.integer(value.numerator))], [Step("Put \(m[2]) = \(k) in", "", [MathLine(expr.substituting(m[2], with: .integer(k)), .integer(value.numerator))]), Step("Find two numbers that multiply to it", "", [MathLine(.integer(value.numerator), .symbol("\(pair.0) × \(pair.1)"))])],
                         note: "\(value.numerator) = \(pair.0) × \(pair.1), so it isn't prime.")
    }

    // MARK: Never negative

    /// "Prove that x² − 6x + 10 > 0 for all values of x", "Show that x² + 4x + 7 is always positive"
    private static func neverNegative(_ ask: String, _ q: PureQuestion) -> Problem? {
        let every = #"(?:,? for (?:all|any|every) (?:real )?(?:values? of |numbers? )?[a-z])?"#
        var left: Expr?, right: Expr = .zero, relation = ">"
        if let m = Q.whole(prove + #"([^<>≤≥=]+?) ?(<|>|≤|≥) ?([^<>≤≥=]+?)"# + every, ask) {
            left = q.exactMaths(m[1])
            guard let other = q.exactMaths(m[3]) else { return nil }
            (right, relation) = (other, m[2])
        } else if let m = Q.whole(prove + #"(.+?) is (?:always )?(positive|negative|never negative|never positive|(?:greater|more) than 0|less than 0)"# + every, ask) {
            left = q.exactMaths(m[1])
            relation = switch m[2].lowercased() { case "positive", "greater than 0", "more than 0": ">"; case "never negative": "≥"; case "never positive": "≤"; default: "<" }
        }
        guard let left, left.symbols.union(right.symbols).count == 1, let x = left.symbols.union(right.symbols).first, q.positive.isEmpty, q.negative.isEmpty, q.nonZero.isEmpty,
              let form = Polynomial(Simplify.expand(Simplify.run(left - right)), in: x), form.degree == 2,
              let half = form.coefficient(1) / (form.leading * Rational(2) ?? Rational(1)), let square = half * half, let taken = square * form.leading, let least = form.coefficient(0) - taken else { return nil }
        // True for every x only if the square's sign and what's left agree with it.
        let isUp = form.leading > Rational(0)
        switch relation {
        case ">": guard isUp, least > Rational(0) else { return nil }
        case "≥": guard isUp, !(least < Rational(0)) else { return nil }
        case "<": guard !isUp, least < Rational(0) else { return nil }
        default: guard !isUp, !(least > Rational(0)) else { return nil }
        }
        let inside: Expr = half.isZero ? .symbol(x) : .add([.symbol(x), .number(.exact(half))]), squared = Expr.power(inside, .two)
        let scaled: Expr = form.leading == Rational(1) ? squared : .multiply([.number(.exact(form.leading)), squared]), whole: Expr = least.isZero ? scaled : .add([scaled, .number(.exact(least))])
        let end = Format.number(.exact(least)), name = right.isZero ? "it" : "the difference"
        let why = isUp ? "A square is never less than 0, so \(name) is never less than \(end)." : "A square is never less than 0, so taking it away leaves \(name) never more than \(end)."
        let first = right.isZero ? [] : [Step("Take one side from the other", "It's true if this is \(relation) 0.", [MathLine(left - right, form.expr)])]
        return Pure.told("a proof for every \(x)", [MathLine(whole)], first + [Step("Complete the square", "Take out any number in front of the squared term. Then half the number in front of \(x) goes in the bracket.", [MathLine(form.expr, whole)]), Step("Look at the square", why, [MathLine(whole, .zero, relation: relation)])], note: why)
    }
}
