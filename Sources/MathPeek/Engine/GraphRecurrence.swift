import Foundation

/// A rule that makes each term from the one before it ("uₙ₊₁ = 2uₙ − 3, u₁ = 5. Find u₄"), and the two "show that" questions
/// that go with iteration: that an equation has a solution between two numbers, and that it can be rearranged into x = ….
enum GraphRecurrence {
    static func problem(_ text: String) -> Problem? {
        let lower = text.lowercased()
        if lower.contains("show that") || lower.contains("prove that") {
            return lower.contains("between") || lower.contains("interval") ? signChange(text) : lower.contains("arranged") || lower.contains("written") || lower.contains("expressed") ? rearranged(text) : nil
        }
        guard text.contains("ₙ₊₁") || text.contains("ₜ₊₁") || ["n+1", "n + 1", "t+1", "t + 1"].contains(where: lower.contains) else { return nil }
        return terms(text)
    }

    // MARK: Terms

    /// Words that would change what's asked, so the terms alone aren't the answer.
    private static let others = #"\b(?:sum|total|difference|differ|product|ratio|mean|average|limit|converges?|explain|describe|estimate|solutions?|roots?|per ?cent|percentage|increase|decrease|smallest|largest|least|greatest|first|exceeds?|over|more than|less than|below|above|when|which|why|same|equal|times|twice|rearrange|change|expression|formula for)\b"#
    private static let kept = #"\bfirst (?:term|two|three|four|five)\b|\bnumber of times\b"#

    private static func terms(_ input: String) -> Problem? {
        // Whatever way its small letters were written, "next" is ¶, "this one" is § and a numbered one is ‹3›.
        var text = input
        for (index, small) in "₀₁₂₃₄₅₆₇₈₉".enumerated() { text = text.replacingOccurrences(of: String(small), with: "_\(index)") }
        text = text.replacingOccurrences(of: "ₜ", with: "ₙ").replacingOccurrences(of: "ₙ₊_1", with: "_(n+1)").replacingOccurrences(of: "ₙ", with: "_n").replacingOccurrences(of: "₊", with: "+")
        // Counted with t instead of n: "P_(t+1) = 1.01P_t", "at the start of year t".
        if let head = GraphWords.groups(#"(?<![A-Za-z])((?-i:[A-Za-z]))_?\(? ?t ?\+ ?1 ?\)?(?= ?=)"#, in: text), head[1] != "t", !GraphWords.has(#"\bn\b"#, text) {
            text = text.replacingOccurrences(of: head[0], with: "\(head[1])_(n+1)").replacingOccurrences(of: "(?<![A-Za-z])\(head[1])_?\\(?t\\)?(?![A-Za-z])", with: "\(head[1])_n", options: .regularExpression)
                .replacingOccurrences(of: #"(?<![A-Za-z_'])t(?![A-Za-z'])"#, with: "n", options: .regularExpression)
        }
        guard let head = GraphWords.groups(#"(?<![A-Za-z])([A-Za-z])_?\(? ?n ?\+ ?1 ?\)?(?= ?=)"#, in: text), let name = head[1].first, name != "n" else { return nil }
        let letter = "(?-i:\(name))"
        guard GraphWords.every(#"(?<![A-Za-z])[A-Za-z]_?\(? ?n ?\+ ?1 ?\)?(?= ?=)"#, in: text).count == 1 else { return nil }
        text = text.replacingOccurrences(of: head[0], with: "¶")
        text = text.replacingOccurrences(of: "(?<![A-Za-z])" + letter + #"_?(?:\(n\)|n)(?![A-Za-z+(]| ?\+ ?1 ?=)"#, with: "§", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?<![A-Za-z])" + letter + #"_?\(?(\d+)\)?(?!\d|\.\d)"#, with: "‹$1›", options: .regularExpression)
        // (A number in front of the letter, 3u: the one before it can't be a letter, so that's this one's too.)
        guard let rule = GraphWords.groups(#"¶ ?= ?([^,;\n?=A-Za-z¶‹›]*)"#, in: text), rule[1].contains("§") else { return nil }
        let right = rule[1].trimmingCharacters(in: CharacterSet(charactersIn: " .:"))
        guard let step = GraphReader.expression(right.replacingOccurrences(of: "§", with: "(t)")), step.symbols == ["t"] else { return nil }
        text = text.replacingOccurrences(of: rule[0], with: " , ")
        // Where it starts.
        let number = #"(-?\d+(?:\.\d+)?(?:/\d+)?)"#
        let starts = GraphWords.every("‹(\\d+)› ?(?:=|is|of) ?" + number, in: text)
        var start: (Int, Expr)?
        if starts.count == 1, let index = Int(starts[0][1]), let value = GraphReader.expression(starts[0][2]) { start = (index, value); text = text.replacingOccurrences(of: starts[0][0], with: " , ") }
        else if starts.isEmpty, let first = GraphWords.groups(#"\b(?:the )?first term (?:of the sequence )?(?:is|=|of|equal to) "# + number, in: text), let value = GraphReader.expression(first[1]) { start = (1, value); text = text.replacingOccurrences(of: first[0], with: " , ") }
        if start == nil, starts.isEmpty, GraphWords.has(#"\b(?:start|beginning|end) of (?:year|month|week|day) n\b"#, text) {
            // "At the start of 2015 there are 9500 bees", "The number of fish at the start of year 1 is 400."
            let when = #"at the (start|beginning|end) of (?:(?:year|month|week|day) )?(\d{1,4})"#, many = #"(\d{1,3}(?:[ ,]\d{3})+|\d+)(?!\d|\.\d)"#
            func whole(_ text: String) -> Expr? { Int(text.filter(\.isNumber)).map { .integer($0) } }
            if let told = GraphWords.groups("\\b" + when + ",? there (?:are|were|is|was) " + many + #"(?: [a-z]+){1,6}?(?=[.,\n])"#, in: text), let at = Int(told[2]), let size = whole(told[3]) {
                start = (at, size); text = text.replacingOccurrences(of: told[0], with: " , ")
            } else if let told = GraphWords.groups(#"\b(?:the )?(?:number|population)\b[^.,;=\n]{0,60}? "# + when + " (?:is|was) " + many, in: text), let at = Int(told[2]), let size = whole(told[3]) {
                start = (at, size); text = text.replacingOccurrences(of: told[0], with: " , ")
            }
        }
        guard let (first, value) = start else { return nil }
        // How the answer is to be given.
        guard let notes = GraphWords.notes(&text) else { return nil }
        // Which ones are asked for.
        var asked: [Int] = []
        let find = #"\b(?:find|work out|calculate|write down|state|determine|evaluate|give|what (?:is|are)|how many(?= [a-z]+ (?:will|are|were|should)))\b"#
        guard let question = text.range(of: find, options: [.regularExpression, .caseInsensitive]) else { return nil }
        var rest = String(text[question.lowerBound...])
        let marks = GraphWords.every("‹(\\d+)›", in: rest).compactMap { Int($0[1]) }
        if !marks.isEmpty {
            asked = marks
            rest = rest.replacingOccurrences(of: "‹\\d+›", with: " ", options: .regularExpression)
        } else if let after = GraphWords.groups(#"\bafter (\d|one|two|three|four|five) (year|month|week|day|hour|minute)s?\b"#, in: rest), first == 0, GraphWords.has("\\bn \(after[2])s?\\b", text),
                  let count = Int(after[1]) ?? ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5][after[1].lowercased()] {
            asked = [count]
            rest = rest.replacingOccurrences(of: after[0], with: " ")
        } else if let after = GraphWords.groups(#"\b(\d|one|two|three|four|five) (year|month|week|day|hour|minute)s? from (?:now|today)\b"#, in: rest), first == 0, GraphWords.has("\\bn \(after[2])s? from (?:now|today)\\b", text),
                  let count = Int(after[1]) ?? ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5][after[1].lowercased()] {
            asked = [count]
            rest = rest.replacingOccurrences(of: after[0], with: " ")
        } else if let after = GraphWords.groups(#"\bat the (start|beginning|end) of (?:year )?(\d{4})\b"#, in: rest), first > 1000, GraphWords.has("\\b\(after[1]) of year n\\b", text), let index = Int(after[2]) {
            asked = [index]
            rest = rest.replacingOccurrences(of: after[0], with: " ")
        } else if let after = GraphWords.groups(#"\b(?:in|at the (?:start|beginning|end) of|for|during|on) (year|month|week|day|hour) (\d)\b"#, in: rest), GraphWords.has("\\b\(after[1]) n\\b", text), let index = Int(after[2]) {
            // "The number at the start of year n is Pₙ", for year 3.
            asked = [index]
            rest = rest.replacingOccurrences(of: after[0], with: " ")
        } else if let places = GraphWords.groups(#"\b(second|third|fourth|fifth|2nd|3rd|4th|5th)( and (?:the )?(second|third|fourth|fifth|2nd|3rd|4th|5th))? terms?\b"#, in: rest), first == 1 {
            let order = ["second": 2, "2nd": 2, "third": 3, "3rd": 3, "fourth": 4, "4th": 4, "fifth": 5, "5th": 5]
            asked = [places[1], places[3]].compactMap { order[$0.lowercased()] }
            rest = rest.replacingOccurrences(of: places[0], with: " ")
        } else if let many = GraphWords.groups(#"\bfirst (two|three|four|five|2|3|4|5) terms\b"#, in: rest), first == 1, let count = Int(many[1]) ?? ["two": 2, "three": 3, "four": 4, "five": 5][many[1].lowercased()] {
            asked = Array(1...count)
            rest = rest.replacingOccurrences(of: many[0], with: " ")
        }
        // Every number has been used, and nothing else is asked of them.
        let whole = String(text[..<question.lowerBound]) + rest
        guard let last = asked.max(), last > first, last - first <= 12, asked.allSatisfy({ $0 >= first }), Set(asked).count == asked.count, asked.count <= 6,
              !whole.contains(where: { $0.isNumber || "=<>≤≥¶+*/^²³√∛%£".contains($0) }), !GraphWords.has(others, whole.replacingOccurrences(of: kept, with: " ", options: [.regularExpression, .caseInsensitive])),
              GraphWords.every(find, in: rest).count == 1 else { return nil }
        var values = [first: value], lines: [Step] = []
        for index in first..<last {
            let before = values[index]!, filled = step.substituting("t", with: before), next = Simplify.run(filled)
            guard let size = next.evaluate(), size.isFinite, abs(size) < 1e12 else { return nil }
            // Exact while it's a number that can be written out; after that, every digit the calculator has.
            let isShort = next.number?.rational.map { $0.isInteger || $0.denominator <= 10_000 } ?? false
            values[index + 1] = isShort ? next : .number(.real(size))
            lines.append(Step("Find \(small(name, index + 1))", index == first ? "Put \(small(name, first)) into the rule." : "Put \(small(name, index)) into the rule. Keep every digit on the calculator as you go.",
                              [MathLine(parts: [.symbol(small(name, index + 1)), right.isEmpty ? filled : step.substituting("t", with: rounded(before)), rounded(values[index + 1]!)], relation: "=")]))
        }
        if first != last, lines.count == 1 || value.number?.rational != nil && values.values.allSatisfy({ $0.number?.rational?.isInteger ?? false }) {
            for index in lines.indices { lines[index].explanation = lines[index].explanation.replacingOccurrences(of: " Keep every digit on the calculator as you go.", with: "") }
        }
        let reader = GraphReader(notes: notes, functions: [])
        let isRounded = notes.places != nil || notes.figures != nil
        func written(_ index: Int) -> String {
            let value = values[index]!
            if isRounded { return Format.text(reader.shown(value).line) }
            return GraphReader.wordy(rounded(value))
        }
        func isExact(_ value: Expr) -> Bool { value.evaluate().map { abs($0 - (rounded(value).evaluate() ?? 0)) < 1e-9 } ?? false }
        if isRounded { lines.append(Step("Round \(asked.count == 1 ? "it" : "them")", notes.places.map { "To \($0) decimal place\($0 == 1 ? "" : "s")." } ?? "To \(notes.figures ?? 0) significant figure\(notes.figures == 1 ? "" : "s").", [])) }
        // A number of animals or people is a whole number, whatever the sum gives.
        if asked.count == 1, !isRounded, GraphWords.has(#"\b(?:the number of|how many) (?!times|terms|metres|litres|grams|kilo|hours|minutes|pounds)[a-z]+"#, input), let value = values[last], !isExact(value) || value.number?.rational?.isInteger == false, let size = value.evaluate() {
            lines.append(Step("Round to a whole number", "It's a number of things, so it has to be whole.", []))
            return reader.told(small(name, last), [MathLine(.symbol("\(small(name, last)) ≈ \(written(last)), so about \(Int(size.rounded()))"))], lines)
        }
        let answer = asked.map { "\(small(name, $0)) \(isExact(values[$0]!) || isRounded ? "=" : "≈") \(written($0))" }.joined(separator: ", ")
        return reader.told(asked.map { small(name, $0) }.joined(separator: ", "), [MathLine(.symbol(answer))], lines)
    }

    private static func small(_ name: Character, _ index: Int) -> String { "\(name)" + String(String(index).map { Array("₀₁₂₃₄₅₆₇₈₉")[$0.wholeNumberValue ?? 0] }) }

    /// A decimal cut to five places for showing; anything exact as it is.
    private static func rounded(_ value: Expr) -> Expr {
        if let exact = value.number?.rational {
            guard !exact.isInteger else { return value }
            var rest = exact.denominator
            for p in [2, 5] { while rest % p == 0 { rest /= p } }
            if rest == 1 { return .number(.real(exact.double)) }
            // (A calculator's decimal is easier to put back in than 80/73.)
            guard exact.denominator > 20 else { return value }
        }
        guard let size = value.evaluate() else { return value }
        return .number(.real((size * 1e5).rounded() / 1e5))
    }

    // MARK: Show that

    /// "Show that the equation x³ + 4x = 1 has a solution between x = 0 and x = 1."
    private static func signChange(_ text: String) -> Problem? {
        let number = #"(-?\d+(?:\.\d+)?)"#
        guard let found = GraphWords.groups(#"^\s*(?:show|prove) that (?:the )?(?:equation )?([^,;?]+?=[^,;?]+?) has (?:a|one|at least one|exactly one|a real) (?:real )?(?:solution|root),? ?(?:x |for x |α |which (?:is|lies) |lying |in the interval )?(?:between ?(?:x ?= ?)?"# + number + #" and (?:x ?= ?)?"# + number + #"|\(?"# + number + #" ?< ?x ?< ?"# + number + #"\)?|[\[(] ?"# + number + " ?, ?" + number + #" ?[\])])\s*\.?\s*$"#, in: text),
              !found[0].lowercased().contains("exactly") , let equation = GraphReader.equation(found[1]) else { return nil }
        let ends = found[2...].filter { !$0.isEmpty }.compactMap { GraphReader.expression($0) }
        let whole = GraphReader.tidy(equation.left - equation.right)
        guard ends.count == 2, let letter = whole.symbols.first, whole.symbols.count == 1, let polynomial = Polynomial(whole, in: letter), polynomial.degree >= 2,
              let low = ends[0].evaluate(), let high = ends[1].evaluate(), low < high else { return nil }
        let f = equation.right.isZero ? equation.left : whole
        let values = ends.map { GraphReader.tidy(f.substituting(letter, with: $0)) }
        guard let a = values[0].evaluate(), let b = values[1].evaluate(), a * b < 0 else { return nil }
        let reader = GraphReader(notes: GraphWords.Notes(), functions: [])
        let from = ends.map { GraphReader.coordinate($0) }
        var steps: [Step] = []
        if !equation.right.isZero { steps.append(Step("Take everything to one side", "", [MathLine(f, .zero)])) }
        steps.append(Step("Try both ends", "Put \(letter) = \(from[0]) and \(letter) = \(from[1]) into \(GraphReader.wordy(f)).", (0...1).map { MathLine(parts: [.symbol("f(\(from[$0]))"), f.substituting(letter, with: ends[$0]), values[$0]]) }))
        steps.append(Step("Look at the signs", "One is negative and the other is positive. The graph has no gaps, so it crosses 0 somewhere between them.", []))
        return reader.told("Show there's a solution", [MathLine(.symbol("f(\(from[0])) = \(GraphReader.coordinate(values[0])), f(\(from[1])) = \(GraphReader.coordinate(values[1])): the sign changes, so there is a solution between them"))], steps)
    }

    /// "Show that x³ − 5x + 1 = 0 can be rearranged to give x = ∛(5x − 1)."
    /// Worked back from the x = … that's wanted: its root is undone, then what it's divided by, and what's left has to be the equation.
    private static func rearranged(_ text: String) -> Problem? {
        guard let found = GraphWords.groups(#"^\s*(?:show|prove) that (?:the )?(?:equation )?([^,;?]+?=[^,;?]+?),? can be (?:re-?)?(?:arranged|written|expressed)(?: to give| to become| to| as| in| into| to get)? (?:the form |the equation |form )?([a-z]) ?= ?([^=,;?]+?)\s*\.?\s*$"#, in: text),
              let equation = GraphReader.equation(found[1]), let target = GraphReader.expression(found[3]) else { return nil }
        let x = found[2], whole = GraphReader.tidy(equation.left - equation.right), letter = Expr.symbol(x)
        guard whole.symbols == [x], let polynomial = PolynomialForm(whole, in: x), polynomial.degree >= 2, target.contains(x) else { return nil }
        // x = ⁿ√(…) came from xⁿ = ….
        var inside = target, power = 1
        if case .power(let base, let exponent) = target, let root = exponent.number?.rational, root.numerator == 1, (2...5).contains(root.denominator) { inside = base; power = root.denominator }
        guard let (top, bottom) = overOne(inside) else { return nil }
        let raised = power == 1 ? letter : Expr.power(letter, .integer(power)), left = GraphReader.tidy(.multiply([raised, bottom])), right = GraphReader.tidy(top)
        guard let made = PolynomialForm(GraphReader.tidy(left - right), in: x), made.degree == polynomial.degree, let scale = Rational.ratio(made, polynomial) else { return nil }
        let answer = MathLine(letter, target), reader = GraphReader(notes: GraphWords.Notes(), functions: [])
        var steps: [Step] = [], start = MathLine(equation.left, equation.right)
        if abs(scale.numerator) != scale.denominator {
            start = MathLine(GraphReader.tidy(.multiply([.number(.exact(scale)), equation.left])), GraphReader.tidy(.multiply([.number(.exact(scale)), equation.right])))
            steps.append(Step("Multiply both sides by \(GraphReader.wordy(.number(.exact(scale))))", "", [MathLine(equation.left, equation.right), start]))
        }
        let terms = PolynomialForm(left, in: x)?.coefficients.count ?? 1
        let first = MathLine(left, right)
        if first.text != start.text {
            steps.append(Step(terms == 1 ? "Get \(GraphReader.wordy(left)) on its own" : "Move the other terms across", terms == 1 ? "Do the same to both sides to move everything else across." : "Leave the ones that share a factor of \(GraphReader.wordy(raised)) on one side.",
                              steps.isEmpty ? [start, first] : [first]))
        }
        if terms > 1 { steps.append(Step("Take \(GraphReader.wordy(raised)) out as a factor", "", [MathLine(.multiply([raised, bottom]), right)])) }
        if !bottom.isOne {
            steps.append(Step("Divide both sides by \(GraphReader.wordy(bottom))", "", [power == 1 ? answer : MathLine(raised, inside)]))
        }
        if power > 1 { steps.append(Step("Take the \(power == 2 ? "square root" : power == 3 ? "cube root" : "\(power)th root") of both sides", power == 2 ? "The positive one is wanted here." : "", [answer])) }
        guard !steps.isEmpty else { return nil }
        return reader.told("Rearrange it", [answer], steps)
    }

    /// A sum of fractions over the smallest thing they all go into: 3 + 3/x² is (3x² + 3) over x².
    private static func overOne(_ expr: Expr) -> (top: Expr, bottom: Expr)? {
        switch expr {
        case .number(let number):
            guard let value = number.rational else { return nil }
            return (.integer(value.numerator), .integer(value.denominator))
        case .symbol: return (expr, .one)
        case .add(let parts):
            var all: [(Expr, Expr)] = []
            for part in parts { guard let one = overOne(part) else { return nil }; all.append(one) }
            // The numbers they're over, and the one other thing (two different ones aren't seen in these questions).
            var number = 1, other = Expr.one
            func apart(_ bottom: Expr) -> (Int, Expr) {
                if let value = bottom.number?.rational { return (value.numerator, .one) }
                if case .multiply(let parts) = bottom, let value = parts.first?.number?.rational { return (value.numerator, parts.count == 2 ? parts[1] : .multiply(Array(parts.dropFirst()))) }
                return (1, bottom)
            }
            for (_, bottom) in all {
                let (n, rest) = apart(bottom)
                guard n > 0, let shared = Rational.lcm(number, n) else { return nil }
                number = shared
                if !rest.isOne { guard other.isOne || other == rest else { return nil }; other = rest }
            }
            let bottom = Simplify.run(.multiply([.integer(number), other]))
            let top = all.map { top, under -> Expr in
                let (n, rest) = apart(under)
                return .multiply([.integer(number / n), rest.isOne ? other : .one, top])
            }
            return (GraphReader.tidy(.add(top)), bottom)
        case .multiply(let parts):
            var top: [Expr] = [], bottom: [Expr] = []
            for part in parts { guard let one = overOne(part) else { return nil }; top.append(one.0); bottom.append(one.1) }
            return (Simplify.run(.multiply(top)), Simplify.run(.multiply(bottom)))
        case .power(let base, let exponent):
            guard let power = exponent.number?.rational, power.isInteger, abs(power.numerator) <= 6, let (top, bottom) = overOne(base) else { return nil }
            let size = Expr.integer(abs(power.numerator)), up = size.isOne ? top : Simplify.run(.power(top, size)), down = bottom.isOne ? bottom : Simplify.run(.power(bottom, size))
            return power.numerator < 0 ? (down, up) : (up, down)
        default: return nil
        }
    }
}

private extension Rational {
    /// What every number in one polynomial is times the other's, where it's the same all the way through.
    static func ratio(_ one: PolynomialForm, _ other: PolynomialForm) -> Rational? {
        var found: Rational?
        for power in Set(one.coefficients.keys).union(other.coefficients.keys) {
            let a = GraphReader.tidy(one.coefficient(power)), b = GraphReader.tidy(other.coefficient(power))
            if a.isZero, b.isZero { continue }
            guard let p = a.number?.rational, let q = b.number?.rational, !q.isZero, !p.isZero, let times = p / q else { return nil }
            if let found, found != times { return nil }
            found = times
        }
        return found
    }
}
