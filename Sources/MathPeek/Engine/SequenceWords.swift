import Foundation

/// Sequence questions read whole: the next terms, the nth term, the 50th term, which term is 101, a common difference and a first term, a rule from term to
/// term. The terms or the rule are taken out, and every word that's left has to belong to one of the questions known here.
enum SequenceWords {
    private static let found = Memo<Problem?>()

    static func problem(_ input: String) -> Problem? {
        guard input.count <= 420, input.range(of: #"\bterms?\b|\bsequence\b|\bprogression\b|\bpatterns?\b|\barithmetic series\b|\bgeometric series\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        return found.value(for: input) {
            guard let question = read(input), var problem = stepByStep(question) ?? SequenceFacts.problem(question) ?? answer(question) ?? SequenceFacts.fromSum(input.replacingOccurrences(of: "\n", with: " ")) else { return nil }
            problem.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
            if isInDecimals(input), case .worded(let asked, let answers) = problem.kind {
                problem.kind = .worded(question: asked, answers: answers.map(inDecimals))
                problem.lead = problem.lead.map(inDecimals)
            }
            return problem
        }
    }

    // MARK: Decimals

    /// 0.5, 0.8, 1.1 goes on to 1.4 and not 7/5: a sequence written in decimals is answered in them.
    static func isInDecimals(_ text: String) -> Bool { IntegralReading.isDecimal(text) && !text.contains("/") && text.range(of: "fraction", options: .caseInsensitive) == nil }

    static func inDecimals(_ solution: Solution) -> Solution {
        guard isInDecimals(solution.problem.text) else { return solution }
        var solution = solution
        solution.question = inDecimals(solution.question)
        solution.answers = solution.answers.map(inDecimals)
        solution.steps = solution.steps.map(inDecimals)
        solution.note = solution.note.map(inDecimals)
        return solution
    }
    private static func inDecimals(_ step: Step) -> Step {
        var step = step
        step.title = inDecimals(step.title)
        step.explanation = inDecimals(step.explanation)
        step.lines = step.lines.map(inDecimals)
        return step
    }
    private static func inDecimals(_ line: MathLine) -> MathLine {
        MathLine(parts: line.parts.map { if case .symbol(let name) = $0 { .symbol(inDecimals(name)) } else { IntegralReading.decimals($0) } }, relation: line.relation, suffix: line.suffix)
    }
    private static func inDecimals(_ text: String) -> String {
        guard text.contains("/"), let regex = Patterns.expression(pattern: #"(?<![\d./)])(\d+)/(\d+)(?!\d|\.\d|/)"#) else { return text }
        var text = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let whole = Range(match.range, in: text), let part = value(String(text[whole])), case .number(.real(let size)) = IntegralReading.decimals(exact(part)) else { continue }
            text.replaceSubrange(whole, with: Format.decimal(size))
        }
        return text
    }

    /// The question's words, with the row of terms as T and the rule for the nth term as R.
    struct Question {
        var words: String
        /// The row of terms, with nil for a gap in it.
        var terms: [Expr?] = []
        var written: [String] = []
        var rule: Expr?

        /// The terms where they're all there and all plain numbers.
        var numbers: [Rational]? {
            let all = terms.compactMap { $0?.number?.rational }
            return !all.isEmpty && all.count == terms.count ? all : nil
        }
        var row: String { rule.map { "nth term \(Format.text($0))" } ?? terms.map { $0.map(Format.text) ?? "…" }.joined(separator: ", ") }
    }

    /// How a sequence goes on: what each term is, and how to say so.
    struct Sequence {
        var kind: String
        /// The nth term where there's a rule for it.
        var rule: Expr?
        var term: (Int) -> Expr?
        var steps: [Step]
        /// What's added or multiplied by each time.
        var change: Expr?
        func number(_ n: Int) -> Rational? { term(n)?.number?.rational }
    }

    // MARK: Reading

    static let number = #"−?\d+(?:\.\d+)?(?:/\d+)?"#
    static let find = "(?:find|work out|write down|write|calculate|what is|what are|state|give|determine|hence find|hence work out)"
    static let kinds = "(arithmetic|linear|geometric|quadratic|cubic|fibonacci|number)"
    static let noun = "(?:sequence|progression|series|number pattern|pattern)"
    private static let counts = ["two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10]
    private static let places = ["first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10, "twentieth": 20, "hundredth": 100]

    static func groups(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { index in Range(match.range(at: index), in: text).map { String(text[$0]) } ?? "" }
    }
    static func whole(_ pattern: String, _ words: String) -> [String]? { groups("^(?:\(pattern))$", words) }
    static func swap(_ pattern: String, _ text: inout String, _ new: String) {
        text = text.replacingOccurrences(of: pattern, with: new, options: [.regularExpression, .caseInsensitive])
    }

    private static func read(_ input: String) -> Question? {
        var text = AlgebraReading.withoutLabel(input).replacingOccurrences(of: "\n", with: " ")
        for (from, to) in [("–", "−"), ("—", "−"), ("-", "−"), ("…", "..."), ("\u{00A0}", " "), ("’", "'"), ("“", " "), ("”", " "), ("‘", " "), ("ⁿ", "^n")] { text = text.replacingOccurrences(of: from, with: to) }
        swap(#"\bterm−to−term\b"#, &text, "term to term")
        if text.range(of: "pattern", options: .caseInsensitive) != nil { text = asSequence(text) }
        swap(#"\bfibonacci−type\b|\bfibonacci type\b|\bfibonacci style\b"#, &text, "fibonacci")
        swap(#"\bposition[− ]to[− ]term rule(?: for| of)?\b|\b(?:general|n−th) term\b"#, &text, "nth term")
        swap(#"[\[(] ?(?:total )?\d{1,2} ?marks?\.? ?[\])]| \(\d{1,2}\) *$|\[\d{1,2}\] *$|\.{4,}|_{3,}(?! *,| *\d)"#, &text, " ")
        swap(#"^\s*(?:question \d{1,2}[.:)]?|q\d{1,2}[.:)]?|\d{1,2}[.)]|\d{1,2}(?= +(?-i:[A-Z][a-z]{2,})\b))\s"#, &text, "")
        swap(#"^\s*(?:\(?[a-h]\)|\((?:i{1,3}|iv|v)\))\s"#, &text, "")
        let lower = text.lowercased()
        for (word, value) in places where lower.contains(word) { swap("\\b\(word)(?= (?:terms?|triangular)\\b| (?:and|to) (?:\\w+ )?(?:\\w+ )?terms?\\b)", &text, "\(value)th") }
        for (word, value) in counts where lower.contains(word) { swap("\\b\(word)(?= )", &text, "\(value)") }
        swap(#"\b(\d*1)st\b|\b(\d*2)nd\b|\b(\d*3)rd\b"#, &text, "$1$2$3th")
        // (1,000, 2,000, 3,000: commas in the numbers as well as between them.)
        if text.contains(", ") { swap(#"(?<![\d,])(\d{1,3}),(\d{3})(?=, |\.? *$|\. )"#, &text, "$1$2") }
        var question = Question(words: "")
        // The nth term given: "is 3n − 2", "= n² + 1".
        if let rule = groups(#"((?:the )?\bn ?−? ?th term(?: of (?:a|an|the|this)(?: \w+)?(?: sequence| progression| pattern))? ?(?:is given by|is|=|:)|(?:which )?\b(?:has|with|whose)(?: an?| the)? n ?−? ?th term(?: is| of)?) ?([−+\d(n½√][−+*/×÷^().\d n²³½√ⁿ]*?)(?=[.,;?]? *(?:$|(?-i:[A-Z][a-z]))|[.,;?] | (?:that|which|is|are)\b)"#, text), rule[2].contains("n"),
           let expr = Parser.expression(rule[2].trimmingCharacters(in: .whitespaces)), expr.symbols == ["n"], let range = text.range(of: rule[0]) {
            question.rule = expr
            text.replaceSubrange(range, with: " nth term is ℛ ")
        } else {
            let item = "(?:\(number)|_+)"
            let row = "(?<![\\w.^(+*/×−=√])(?:\(item)(?: *, *| +)){2,}(?:and )?\(item)(?: *,? *\\.\\.\\.)?(?![\\w(^/√]| ?[+*/×=]|, ?[√a-z\\d])"
            // (Roots and letters too, where commas come between the terms: √3, 3, 3√3 and k, 2k + 1, 4k − 1.)
            let part = "(?:\\d+(?:\\.\\d+)?(?:√\\d+|(?-i:[a-z])[²³]?)?|√\\d+|(?-i:[a-z])[²³]?)", mixed = "−?\(part)(?: ?[+−] ?\(part))*"
            let letters = "(?<![\\w.^(+*/×−=√])(?:\(mixed) *, *)+(?:and )?\(mixed)(?:(?: *,)? and \(mixed))?(?: *,? *\\.\\.\\.)?(?![\\w(^/√]| ?[+*/×=−])"
            for pattern in [row, letters] {
                guard question.terms.isEmpty, let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]) else { continue }
                let rows = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
                guard rows.count <= 1 else { return nil }
                guard let match = rows.first, let range = Range(match.range, in: text) else { continue }
                let isSpaced = pattern == row
                let run = text[range].replacingOccurrences(of: "...", with: " ").replacingOccurrences(of: "and ", with: isSpaced ? " " : ", ")
                question.written = run.split(whereSeparator: { $0 == "," || (isSpaced && $0 == " ") }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                question.terms = question.written.map { $0.hasPrefix("_") ? nil : value($0).map(exact) ?? Parser.expression($0).map { Simplify.run($0) } }
                guard question.terms.count <= 12, zip(question.terms, question.written).allSatisfy({ $0 != nil || $1.hasPrefix("_") }) else { return nil }
                text.replaceSubrange(range, with: " 𝒯 ")
            }
        }
        swap(#"\b(?:you must |make sure you )?(?:show|showing) (?:all |clear |clearly |your |full |how you (?:get|got|worked out) your answer)+(?:working|method)?(?: out)?\b|\b(?:give|with) (?:a )?reasons?(?: for your answer)?\b|\b(?:explain|justify) your answer\b|,? ?\bin terms of (?-i:n)\b,?|\bplease\b|,? ?\b(?:give|write|leave) your answer (?:as|in) (?:a fraction )?(?:in )?its (?:simplest|lowest) (?:form|terms)|,? ?\bin (?:its|the) simplest form"#, &text, " ")
        swap(#"\bwhat (?:term|number) (?:comes|is) next\b"#, &text, "what is the next term")
        swap(#"\bn ?−? ?th\b"#, &text, "nth")
        swap(#"[,:;?!"]|\.(?!\d)"#, &text, " ")
        question.words = text.lowercased().split(separator: " ").joined(separator: " ").replacingOccurrences(of: "ℛ", with: "R").replacingOccurrences(of: "𝒯", with: "T")
        return question
    }

    /// "Pattern 1 has 4 sticks, pattern 2 has 7 sticks and pattern 3 has 10 sticks. How many sticks are in pattern 10?": the sequence 4, 7, 10, and its 10th term.
    private static func asSequence(_ text: String) -> String {
        let one = #"pattern (?:number )?(\d+) (?:has|uses|needs|is made (?:from|using|with|of)|contains) (\d+)(?: ([a-z]+))?"#
        guard let regex = Patterns.expression(pattern: one, options: [.caseInsensitive]) else { return text }
        let found = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" } }
        guard (3...6).contains(found.count), found.enumerated().allSatisfy({ Int($0.element[1]) == $0.offset + 1 }), let thing = found.map({ $0[3].lowercased() }).first(where: { !$0.isEmpty }), found.allSatisfy({ $0[3].isEmpty || $0[3].lowercased() == thing }) else { return text }
        // Between them there's nothing but the words that join them.
        guard let parts = groups("^(?:(?:here (?:are|is) |this is |these are )?(?:a|the|some|\\w+) (?:sequence of )?patterns?(?: (?:is|are))?(?: made)?(?: (?:from|using|with|of|out of) (?:\(thing)|[a-z]+ \(thing)))?[.] )?\(one)(?:[,.]? (?:and )?\(one))+[.] (.+)$", text), let ask = parts.last?.trimmingCharacters(in: CharacterSet(charactersIn: " ?.")) else { return text }
        let row = "Here is a sequence " + found.map { $0[2] }.joined(separator: ", ") + ". ", number = "pattern (?:number )?"
        if let place = groups("^(?:how many \(thing) (?:are |will be |would be )?(?:there )?(?:are )?(?:needed |used |required )?(?:in|for|to make|does|will be in) \(number)(\\d+|n)(?: (?:have|use|need|contain))?|\(find) (?:an expression(?:,? in terms of n,?)? for )?(?:the )?number of \(thing) (?:needed |used |required )?(?:in|for|to make) \(number)(\\d+|n))$", ask) {
            let k = place[1] + place[2]
            return row + "Find the \(k == "n" ? "nth" : k + "th") term."
        }
        if let size = groups("^(?:which|what) pattern(?: number)? (?:has|uses|needs|is made (?:from|using|with|of)|contains|can be made (?:from|using|with)|will have) (?:exactly )?(\\d+) \(thing)$", ask) { return row + "Which term is \(size[1])?" }
        return text
    }

    /// "The first five terms" with four after it: one was lost in the reading, and there's no telling which.
    static func isMiscounted(_ input: String) -> Bool {
        guard let question = read(input), !question.terms.isEmpty, let said = groups(#"\bfirst (\d+) terms (?:of|in|are|T)"#, question.words), let count = Int(said[1]) else { return false }
        return count != question.terms.count
    }

    /// Whether more is asked than one term: a product, twice a term, the first over 100. The rules that only find a term would leave that out.
    static func wantsMore(_ input: String) -> Bool {
        let text = input.lowercased()
        return groups(#"\b(?:product|ratio|mean|average|twice|double|half|triple|times|sum|total|difference|squared?|greater|less|larger|smaller|bigger|over|under|above|below|more|most|least|exceeds?|largest|smallest|greatest|positive|negative|multiple|factor|prime|even|odd)\b"#, text) != nil
            || groups(#"\d(?:st|nd|rd|th)(?: terms?)?,? (?:and|to|from|plus|minus) (?:the )?(?:\d+(?:st|nd|rd|th)|nth|common)\b"#, text) != nil
    }

    static func value(_ written: String) -> Rational? {
        let isNegative = written.hasPrefix("−"), parts = (isNegative ? String(written.dropFirst()) : written).split(separator: "/").map(String.init)
        guard (1...2).contains(parts.count), let top = Rational.parse(parts[0]) else { return nil }
        var result: Rational? = top
        if parts.count == 2 { result = Rational.parse(parts[1]).flatMap { top / $0 } }
        return isNegative ? result?.negated : result
    }

    static func shown(_ value: Rational) -> String { Format.number(.exact(value)) }
    static func exact(_ value: Rational) -> Expr { .number(.exact(value)) }
    static func ordinal(_ n: Int) -> String {
        let last = n % 10, end = (11...13).contains(n % 100) || !(1...3).contains(last) ? "th" : ["st", "nd", "rd"][last - 1]
        return "\(n)\(end)"
    }
    static func told(_ question: String, _ answers: [MathLine], _ steps: [Step]) -> Problem {
        var problem = Problem(kind: .worded(question: question, answers: answers), text: "", usesDecimals: false)
        problem.lead = steps
        return problem
    }

    // MARK: What the sequence is

    /// The rule a row of terms goes by, of the kind it's said to be. Nil where there's none, or nothing to say which.
    static func sequence(_ given: [Expr?], _ kind: String) -> Sequence? {
        let terms = given.compactMap { $0 }
        guard terms.count == given.count, terms.count >= 2 else { return nil }
        guard terms.allSatisfy({ $0.number?.rational != nil }) else { return withRoots(terms, kind) }
        let values = terms.compactMap { $0.number?.rational }
        return numbered(values, kind)
    }

    private static func numbered(_ terms: [Rational], _ kind: String) -> Sequence? {
        func gaps(_ list: [Rational]) -> [Rational]? {
            let all = zip(list.dropFirst(), list).compactMap { $0 - $1 }
            return all.count == list.count - 1 ? all : nil
        }
        let listed = terms.map(shown).joined(separator: ", ")
        guard let steps = gaps(terms), let step = steps.first else { return nil }
        if ["", "arithmetic", "linear", "number"].contains(kind), Set(steps).count == 1, !step.isZero, terms.count >= 3, let start = terms[0] - step {
            return arithmetic(first: terms[0], step: step, start: start, [Step("Find how it goes up", "\(listed): each term is \(shown(step.numerator < 0 ? step.negated : step)) \(step.numerator < 0 ? "less" : "more") than the one before.").hinted(nil, "Take each term from the next one.")])
        }
        if ["", "geometric", "number"].contains(kind), terms.allSatisfy({ !$0.isZero }) {
            let ratios = zip(terms.dropFirst(), terms).compactMap { $0 / $1 }
            if terms.count >= 3, ratios.count == terms.count - 1, Set(ratios).count == 1, let ratio = ratios.first, ratio != Rational(1) {
                return geometric(first: terms[0], ratio: ratio, [Step("Find how it changes", "\(listed): each term is \(ratio.numerator == 1 ? "the one before divided by \(ratio.denominator)" : "\(shown(ratio)) times the one before").").hinted(nil, "Divide each term by the one before.")])
            }
        }
        if ["", "fibonacci"].contains(kind), kind == "fibonacci" || terms.count >= 5, (2..<max(terms.count, 2)).allSatisfy({ terms[$0 - 2] + terms[$0 - 1] == terms[$0] }) {
            return fibonacci(terms.map(exact))
        }
        if ["", "quadratic", "number"].contains(kind), terms.count >= 4 || (kind == "quadratic" && terms.count >= 3), let second = gaps(steps), Set(second).count == 1, let dd = second.first, !dd.isZero, let a = dd / Rational(2),
           let three = a * Rational(3), let b = step - three, let both = a + b, let c = terms[0] - both {
            let n = Expr.symbol("n")
            let rule = Simplify.run(.add([.multiply([exact(a), .power(n, .two)]), .multiply([exact(b), n]), exact(c)]))
            return Sequence(kind: "quadratic", rule: rule, term: { put($0, into: rule) },
                            steps: [Step("Find how the steps change", "The steps between the terms are \(steps.map(shown).joined(separator: ", ")). They change by \(shown(dd)) each time.").hinted(nil, "Take each term from the next one, then do the same again with the numbers you get.")])
        }
        guard ["", "cubic", "number"].contains(kind) else { return nil }
        if terms.count >= 4, terms.enumerated().allSatisfy({ $0.element == Rational(($0.offset + 1) * ($0.offset + 1) * ($0.offset + 1)) }) {
            let rule = Expr.power(.symbol("n"), .integer(3))
            return Sequence(kind: "cubic", rule: rule, term: { put($0, into: rule) }, steps: [Step("They're the cube numbers", "1³ = 1, 2³ = 8, 3³ = 27: these are the whole numbers cubed.").hinted("Look for numbers you know", "Is each term a square number, a cube number or a power?")])
        }
        guard kind != "cubic" else { return nil }
        // 1, 5, 14, 30: the steps are the square numbers, one after another.
        if steps.count >= 3, steps.allSatisfy(\.isInteger), let from = Rational.exactRoot(max(steps[0].numerator, 0), 2), from > 0, steps.enumerated().allSatisfy({ $0.element == Rational((from + $0.offset) * (from + $0.offset)) }) {
            return Sequence(kind: "steps", rule: nil, term: { n in
                var total: Rational? = terms[0]
                for k in 0..<max(n - 1, 0) { total = total.flatMap { $0 + Rational((from + k) * (from + k)) } }
                return total.map(exact)
            }, steps: [Step("Look at the steps", "The steps between the terms are \(steps.map(shown).joined(separator: ", ")): the square numbers, in order.").hinted(nil, "Take each term from the next one. What kind of numbers do you get?")])
        }
        // 2, 5, 11, 23, 47: the same thing done to each term, twice it and add 1.
        if terms.count >= 5, !step.isZero, let times = steps[1] / step, times.isInteger, abs(times.numerator) > 1, let product = terms[0] * times, let plus = terms[1] - product,
           zip(terms.dropFirst(), terms).allSatisfy({ next, last in (last * times).flatMap { $0 + plus } == next }) {
            return Sequence(kind: "steps", rule: nil, term: { n in
                var value: Rational? = terms[0]
                for _ in 0..<max(n - 1, 0) { value = value.flatMap { $0 * times }.flatMap { $0 + plus } }
                return value.map(exact)
            }, steps: [Step("Find the rule", "Multiply each term by \(shown(times)) and \(plus.numerator < 0 ? "take away \(shown(plus.negated))" : "add \(shown(plus))") to get the next.").hinted(nil, "The same two things are done each time: multiply, then add or take away. Try it on the first few terms.")])
        }
        return nil
    }

    static func put(_ n: Int, into rule: Expr) -> Expr? { Simplify.run(rule.substituting("n", with: .integer(n))) }

    static func arithmetic(first: Rational, step: Rational, start: Rational? = nil, _ steps: [Step]) -> Sequence? {
        guard let start = start ?? first - step else { return nil }
        let rule = Simplify.run(.add([.multiply([exact(step), .symbol("n")]), exact(start)]))
        return Sequence(kind: "arithmetic", rule: rule, term: { n in (step * Rational(n)).flatMap { $0 + start }.map(exact) }, steps: steps, change: exact(step))
    }

    static func geometric(first: Rational, ratio: Rational, _ steps: [Step]) -> Sequence? {
        guard !ratio.isZero, !first.isZero else { return nil }
        let power = Expr.power(exact(ratio), .add([.symbol("n"), .minusOne]))
        return Sequence(kind: "geometric", rule: first == Rational(1) ? power : .multiply([exact(first), power]), term: { n in n < 60 ? ratio.power(n - 1).flatMap { $0 * first }.map(exact) : nil }, steps: steps, change: exact(ratio))
    }

    private static func fibonacci(_ terms: [Expr]) -> Sequence {
        let added = terms.count >= 3 ? [MathLine(.add([terms[terms.count - 3], terms[terms.count - 2]]), terms[terms.count - 1])] : []
        return Sequence(kind: "fibonacci", rule: nil, term: { n in
            guard n > 0, n <= 60 else { return nil }
            var all = terms
            while all.count < n { all.append(Simplify.expand(all[all.count - 1] + all[all.count - 2])) }
            return all[n - 1]
        }, steps: [Step("Find the rule", "Each term is the two before it added together.", added).hinted("Add the two terms before", "Each term is the two before it added together.")])
    }

    /// Terms with roots or letters in them: √3, 2√3, 3√3 goes up by √3, and √2, 2, 2√2 is times √2 each time.
    private static func withRoots(_ terms: [Expr], _ kind: String) -> Sequence? {
        if kind == "fibonacci" { return fibonacci(terms) }
        guard terms.count >= 3 else { return nil }
        let listed = terms.map(Format.text).joined(separator: ", ")
        let steps = zip(terms.dropFirst(), terms).map { Simplify.expand($0 - $1) }
        if ["", "arithmetic", "linear", "number"].contains(kind), let step = steps.first, !step.isZero, steps.allSatisfy({ Simplify.expand($0 - step).isZero }) {
            let rule = Simplify.expand(terms[0] + (.symbol("n") - .one) * step)
            return Sequence(kind: "arithmetic", rule: terms.contains { $0.contains("n") } ? nil : rule, term: { Simplify.expand(terms[0] + .integer($0 - 1) * step) },
                            steps: [Step("Find how it goes up", "\(listed): each term is \(Format.text(step)) more than the one before.").hinted(nil, "Take each term from the next one. Simplify any roots first.")], change: step)
        }
        // Each one's square is a plain number, so the squares show the ratio.
        guard ["", "geometric", "number"].contains(kind), terms.allSatisfy({ $0.symbols.isEmpty && ($0.evaluate() ?? 0) > 0 }) else { return nil }
        let squares = terms.compactMap { Simplify.run(.power($0, .two)).number?.rational }
        guard squares.count == terms.count else { return nil }
        let ratios = zip(squares.dropFirst(), squares).compactMap { $0 / $1 }
        guard ratios.count == terms.count - 1, Set(ratios).count == 1, let q = ratios.first, q != Rational(1) else { return nil }
        let ratio = Simplify.run(.power(exact(q), .half)), n = Expr.symbol("n")
        let rule: Expr = squares[0] == q ? .power(ratio, n) : squares[0] == Rational(1) ? .power(ratio, .add([n, .minusOne])) : .multiply([terms[0], .power(ratio, .add([n, .minusOne]))])
        return Sequence(kind: "geometric", rule: rule, term: { k in k < 30 ? q.power(k - 1).flatMap { $0 * squares[0] }.map { Simplify.run(.power(exact($0), .half)) } : nil },
                        steps: [Step("Find how it changes", "\(listed): each term is \(Format.text(ratio)) times the one before.").hinted(nil, "Divide each term by the one before.")], change: ratio)
    }

    // MARK: What's asked

    /// "of the sequence", "in the arithmetic sequence T", "of the sequence with nth term R": one group, the kind.
    static let at = "(?: (?:of|in|for)(?: (?:the|this|a|an))?(?: \(kinds))?(?: \(noun))?)?(?:(?: (?:which|that))? (?:starts|begins|goes)(?: with)?| with terms)?(?: T| nth term is R)?"

    private static func answer(_ question: Question) -> Problem? {
        var words = question.words
        let hasTerms = !question.terms.isEmpty, hasRule = question.rule != nil
        guard hasTerms != hasRule else { return nil }
        var kind = "", isWrong = false
        /// The sentence that brings the terms in, taken off the front.
        func lead(_ pattern: String) -> Bool {
            guard let found = groups("^(?:\(pattern))(?= |$)", words) else { return false }
            for group in found.dropFirst() where !group.isEmpty {
                // ("the first 5 terms": as many as there are.)
                if let count = Int(group) { if count != question.terms.count { isWrong = true } } else if group != "number" { kind = group }
            }
            words = String(words.dropFirst(found[0].count)).trimmingCharacters(in: .whitespaces)
            return true
        }
        /// "The rule is to add the last two terms": which makes it that kind.
        func fibonacciRule() -> Bool {
            lead("(?:(?:the|a) rule (?:for|of|to continue|for continuing) (?:this|the|a) (?:\(kinds) )?\(noun) is )?(?:(?:each|every|the next) (?:other )?term(?: (?:in|of) (?:the|a|this)(?: \(kinds))? \(noun))?(?: after the 2th term)? is (?:found by |made by |got by )?(?:adding(?: together)?|the sum of)|to (?:get|find) the next term add)(?: together)? the (?:(?:2 )?(?:previous|last)(?: 2)?|2 terms before it|previous 2) ?(?:terms)?(?: together)?")
        }
        let isFirstRule = hasTerms && fibonacciRule()
        if isFirstRule { guard kind.isEmpty || kind == "fibonacci" else { return nil }; kind = "fibonacci" }
        if hasTerms {
            _ = ["(?:here (?:are|is)|these are|this is|below are|below is|look at) (?:the )?(?:(?:first (\\d+) )?(?:terms|numbers) (?:of|in|from) )?(?:(?:a|an|the|this) )?(?:simple |increasing |decreasing )?(?:\(kinds) ?)?\(noun)? ?T",
                 "(?:the )?first (\\d+) terms (?:of|in) (?:a|an|the|this) (?:\(kinds) )?\(noun) (?:are|is) T", "(?:a|an|the|this) (?:\(kinds) )?\(noun) (?:starts|begins|goes|is|has terms)(?: with)? T", "T (?:is|are|form) (?:a|an) (?:\(kinds) )?\(noun)",
                 "T are (?:the )?first (\\d+) terms of (?:a|an) (?:\(kinds) )?\(noun)", "(?:the )?first (\\d+) terms of (?:a|an) (?:\(kinds) )?\(noun) (?:are|is) T(?: respectively)?", "T(?= (?:find|work|write|what|is|which|calculate|state|give) )"].first(where: lead)
            if isFirstRule { guard kind.isEmpty || kind == "fibonacci" else { return nil }; kind = "fibonacci" }
            if fibonacciRule() {
                guard kind.isEmpty || kind == "fibonacci" else { return nil }
                kind = "fibonacci"
            }
            let said = kind
            if lead("(?:the|this) \(noun) is (?:an? )?\(kinds)(?: \(noun))?"), !said.isEmpty, said != kind { return nil }
        } else {
            _ = lead("(?:(?:the|an?|this) )?(?:\(kinds) )?(?:\(noun) )?nth term is R")
        }
        guard !isWrong else { return nil }

        /// The sequence, of the kind said with what's asked or in the sentence before.
        func made(_ given: String = "") -> Sequence? {
            if let rule = question.rule { return Sequence(kind: "", rule: rule, term: { put($0, into: rule) }, steps: []) }
            let kind = given.isEmpty || given == "number" ? kind : given
            return sequence(question.terms, kind == "number" ? "" : kind)
        }
        let row = question.row
        func texts(_ all: [Expr]) -> String { all.map(Format.text).joined(separator: all.count == 2 ? " and " : ", ") }

        if hasTerms, let parts = whole("\(find) (?:down )?(?:the )?next (?:(\\d+) )?(?:terms?|numbers?)\(at)", words) {
            let count = parts[1].isEmpty ? 1 : Int(parts[1]) ?? 1
            guard (1...5).contains(count), count > 1 || parts[0].range(of: "next (?:1 )?(?:term|number)s", options: .regularExpression) == nil, let known = made(parts[2]) else { return nil }
            let next = (1...count).compactMap { known.term(question.terms.count + $0) }
            guard next.count == count else { return nil }
            let answer = count == 1 ? MathLine(next[0]) : MathLine(.symbol(texts(next)))
            return told(row, [answer], known.steps + [Step(count == 1 ? "Find the next term" : "Carry it on", "Do the same again from the last term\(count == 1 ? "" : ", one term at a time").", [answer])])
        }
        if hasTerms, let parts = whole("(?:\(find) )?(?:down )?(?:an? (?:expression|formula|rule) for )?(?:the )?(?:rule for the )?nth term\(at)", words) { return nthTerm(question, made(parts[1])) }
        // "Find the nth term of the sequence 4, 11, 18, 25. Work out the 30th term": the last thing is what's asked, and the nth term is the way to it.
        if hasTerms, let first = groups("^(?:\(find) )?(?:down )?(?:an? (?:expression|formula|rule) for )?(?:the )?(?:rule for the )?nth term\(at)(?: (?:and|then|hence|so|use (?:it|this|your (?:answer|rule|expression)) to))* (?=(?:\(find)|which|how many|is|does|will|explain|show|prove) )", words),
           let known = made(first[1]), let rule = known.rule, rule.symbols == ["n"] {
            var next = question
            (next.terms, next.written, next.rule) = ([], [], rule)
            next.words = String(words.dropFirst(first[0].count)).replacingOccurrences(of: " T", with: "")
            guard var problem = SequenceFacts.problem(next) ?? answer(next) else { return nil }
            problem.lead = known.steps + [Step("Write the nth term", nthTermHow(known), [MathLine(.symbol("nth term"), rule)])] + problem.lead
            return problem
        }
        if hasTerms, let parts = whole("(?:a|the) (?:\(noun) of )?patterns? (?:uses?|has|have|is made from|are made from|is made using|needs?) T ([a-z]+) \(find) an expression for the number of ([a-z]+) (?:in|needed for|used in) pattern (?:number )?n", words), parts[1] == parts[2] { return nthTerm(question, made()) }
        if hasTerms, let parts = whole("\(find) (?:the )?missing (?:term|number)\(at)", words) { return SequenceFacts.missing(question, parts[1].isEmpty ? kind : parts[1]) }
        if let parts = whole("\(find) (?:the )?common (difference|ratio)\(at)", words) {
            guard let known = made(parts[2]) else { return nil }
            if hasRule { guard parts[1] == "difference", let line = known.rule.flatMap({ Polynomial($0, in: "n") }), line.degree == 1 else { return nil }
                return told(row, [MathLine(exact(line.leading))], [Step("Look at the number in front of n", "The nth term goes up by \(shown(line.leading)) each time n goes up by 1.").hinted(nil, "n goes up by 1 each time. How much does that change the term by?")]) }
            guard let change = known.change, known.kind == (parts[1] == "difference" ? "arithmetic" : "geometric"), case .some(let a) = question.terms[0], case .some(let b) = question.terms[1] else { return nil }
            return told(row, [MathLine(change)], [Step(parts[1] == "difference" ? "Take one term from the next" : "Divide one term by the one before", "", [MathLine(parts[1] == "difference" ? .add([b, Simplify.run(-a)]) : b / a, change)])])
        }
        if let problem = SequenceFacts.terms(question, words, made) { return problem }
        return SequenceFacts.search(question, words, made)
    }

    /// How the nth term is made from how the sequence goes.
    static func nthTermHow(_ known: Sequence) -> String {
        switch known.kind {
        case "arithmetic": "Put the change each time in front of n. Then add or take away a number to make the first term right."
        case "geometric": "Start at the first term and multiply by the ratio once for each step after it: n − 1 times."
        case "quadratic": "Half the second difference goes in front of n². Take that from each term, then add the nth term of what's left."
        default: ""
        }
    }

    private static func nthTerm(_ question: Question, _ known: Sequence?) -> Problem? {
        let row = question.row
        // Fractions: the tops are one sequence and the bottoms another.
        if question.written.contains(where: { $0.contains("/") }), known.map({ $0.kind != "arithmetic" && $0.kind != "geometric" }) ?? true {
            let pieces = question.written.map { $0.split(separator: "/").map { value(String($0)) } }
            let tops = pieces.compactMap { $0[0] }, bottoms = pieces.compactMap { $0.count == 2 ? $0[1] : Rational(1) }
            guard tops.count == pieces.count, bottoms.count == pieces.count, tops.count >= 3 else { return nil }
            func rule(_ list: [Rational]) -> Expr? { Set(list).count == 1 ? exact(list[0]) : numbered(list, "").flatMap { $0.kind == "arithmetic" || $0.kind == "quadratic" ? $0.rule : nil } }
            guard let top = rule(tops), let bottom = rule(bottoms) else { return nil }
            let answer = MathLine(.multiply([top, .power(bottom, .minusOne)]))
            return told(row, [answer], [Step("Take the tops on their own", tops.map(shown).joined(separator: ", ") + " has nth term \(Format.text(top)).").hinted(nil, "Find the nth term of just the numbers on top."), Step("Then the bottoms", bottoms.map(shown).joined(separator: ", ") + " has nth term \(Format.text(bottom)).").hinted(nil, "Find the nth term of just the numbers underneath."), Step("Put them together", "The rule for the tops goes over the rule for the bottoms.", [answer])])
        }
        guard let known, let rule = known.rule else { return nil }
        if question.numbers != nil, known.kind != "cubic" { return Problem(kind: .sequence(question.terms.compactMap { $0 }), text: "", usesDecimals: false) }
        return told(row, [MathLine(rule)], known.steps + [Step("Write the nth term", nthTermHow(known), [MathLine(rule)])])
    }

    // MARK: From term to term

    /// "The term to term rule is multiply by 2 then add 1. The first term is 3. Work out the third term."
    private static func stepByStep(_ question: Question) -> Problem? {
        guard question.terms.isEmpty, question.rule == nil, ["rule", "next term", "each term is", "every term is"].contains(where: { question.words.contains($0) }) else { return nil }
        var words = question.words
        let size = "(−?\\d+(?:\\.\\d+)?)"
        let one = "(?:(?:add|subtract|take away|multiply(?: the (?:previous|last) term)?(?: it)? by|times by|divide(?: the (?:previous|last) term)?(?: it)? by|[+−×÷]) ?\\d+(?:\\.\\d+)?(?: (?:to|from) (?:it|the (?:previous|last) term|the term before))?|(?:double|halve|square)(?: it| the (?:previous|last) term)?)"
        let ways = "(\(one)(?:(?: and| then| and then)? \(one)){0,2})"
        let rule = "(?:(?:the |a )?(?:term to term )?rule (?:(?:for|of|to continue|to make) (?:a |an |the |this )?(?:sequence )?|for (?:finding|getting|working out) the next term(?: (?:in|of) (?:a|the|this) sequence)? )?(?:is(?: to)?|of|=)?|to (?:find|get|work out) the next term(?: (?:in|of) (?:a|the|this) sequence)?) ?\(ways)"
        let before = "(?:the (?:previous|last|preceding) term|the (?:one|term) before(?: it)?)", by = "(\\d+(?:\\.\\d+)?)"
        // "Each term is 3 more than the one before", "Each term is half the previous term"
        let link = "(?:each|every|the next)(?: other)? term is (?:(?:found|made|got) by )?(?:\(by) (more|less) than(?: \(before))|(twice|half|double|\(by) times)(?: \(before))|(adding|subtracting) \(by) (?:to|from)(?: \(before))|(multiplying|dividing)(?: \(before)) by \(by))"
        let start = "(?:(?:the )?1th term (?:of (?:a|the|this) sequence )?(?:is )?\(size)|(?:a|the|this) sequence (?:has|with) (?:a |the )?1th term (?:of |is )?\(size)|(?:a|the|this) sequence starts (?:with |at )?\(size))"
        // (Said that way, the rule is written the plain way first: "rule is add 3".)
        if let said = groups(link, words), let range = words.range(of: said[0]) {
            let plain = !said[1].isEmpty ? "\(said[2] == "more" ? "add" : "subtract") \(said[1])" : !said[3].isEmpty ? (said[3] == "half" ? "divide by 2" : "multiply by \(said[4].isEmpty ? "2" : said[4])") : !said[5].isEmpty ? "\(said[5] == "adding" ? "add" : "subtract") \(said[6])" : "\(said[7] == "multiplying" ? "multiply" : "divide") by \(said[8])"
            words.replaceSubrange(range, with: "rule is \(plain)")
        }
        guard let match = groups("^(?:(?:a|the|this) sequence (?:has|with) )?(?:\(start) (?:and )?\(rule)|\(rule) (?:and )?\(start)) \(find) (?:the )?(.+)$", words), let first = value(match[1] + match[2] + match[3] + match[6] + match[7] + match[8]) else { return nil }
        let said = match[4] + match[5], asked = match[9]
        guard let each = Patterns.expression(pattern: one) else { return nil }
        let moves = each.matches(in: said, range: NSRange(said.startIndex..., in: said)).compactMap { Range($0.range, in: said).map { String(said[$0]) } }
        func move(_ value: Rational, _ how: String) -> Rational? {
            if how.hasPrefix("double") { return value * Rational(2) }
            if how.hasPrefix("halve") { return value / Rational(2) }
            if how.hasPrefix("square") { return value * value }
            guard let amount = groups(#"\d+(?:\.\d+)?"#, how).flatMap({ Rational.parse($0[0]) }) else { return nil }
            if how.hasPrefix("add") || how.hasPrefix("+") { return value + amount }
            if how.hasPrefix("subtract") || how.hasPrefix("take") || how.hasPrefix("−") { return value - amount }
            if how.hasPrefix("multiply") || how.hasPrefix("times") || how.hasPrefix("×") { return value * amount }
            return value / amount
        }
        var wanted: [Int] = []
        let of = "(?: (?:of|in) (?:the|this) sequence)?"
        if let found = whole("(\\d+)(?:st|nd|rd|th) term\(of)", asked) { wanted = [Int(found[1]) ?? 0] }
        else if let found = whole("(\\d+)(?:st|nd|rd|th)(?: term)? and (?:the )?(\\d+)(?:st|nd|rd|th) terms?\(of)", asked) { wanted = [Int(found[1]) ?? 0, Int(found[2]) ?? 0] }
        else if let found = whole("next (?:(\\d+) )?terms?\(of)", asked) { wanted = Array(2...(1 + (Int(found[1]) ?? 1))) }
        else if let found = whole("first (\\d+) terms\(of)", asked), let count = Int(found[1]), (2...10).contains(count) { wanted = Array(1...count) }
        guard !wanted.isEmpty, wanted.allSatisfy({ (1...20).contains($0) }) else { return nil }
        var all = [first]
        while all.count < wanted.max()! {
            var next: Rational? = all[all.count - 1]
            for how in moves { next = next.flatMap { move($0, how) } }
            guard let next else { return nil }
            all.append(next)
        }
        let answer = wanted.count == 1 ? MathLine(exact(all[wanted[0] - 1])) : MathLine(.symbol(wanted.map { shown(all[$0 - 1]) }.joined(separator: wanted.count == 2 ? " and " : ", ")))
        return told("sequence from \(shown(first))", [answer], [Step("Use the rule on each term", "Start at \(shown(first)) and \(said) each time.", [MathLine(.symbol(all.map(shown).joined(separator: ", ")))])])
    }
}
