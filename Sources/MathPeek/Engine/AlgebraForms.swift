import Foundation

/// Algebraic fractions put in their lowest terms, and factorising with more than one letter, each with its working.
enum AlgebraForms {
    // MARK: Fractions with letters

    /// (x² − 16)/(x² + 7x + 12) ÷ (x − 4)/(2x + 6), 4/(x + 3) − 1/(x − 2): one fraction with everything cancelled. Nil where there's
    /// no letter on the bottom of anything, or something in it isn't made of powers of letters.
    static func fraction(_ expr: Expr) -> (answer: Expr, steps: [Step])? {
        guard hasLetterBelow(expr), let (top, bottom) = ManyLetters.fraction(expr), let (newTop, newBottom) = ManyLetters.lowest(top, bottom), !newTop.letters.contains("π"), !newBottom.letters.contains("π") else { return nil }
        if case .add(let terms) = expr, terms.count > 1 { return sum(terms, newTop, newBottom) }
        let answer = written(newTop, over: newBottom, multiplied: false)
        var steps: [Step] = []
        // What's multiplied and what it's divided by, each with its own top and bottom.
        var pieces: [(top: ManyLetters, bottom: ManyLetters)] = []
        var isTurned = false
        func look(_ expr: Expr, up: Bool) {
            if case .multiply(let factors) = expr { factors.forEach { look($0, up: up) }; return }
            if case .power(let base, let exponent) = expr, exponent == .minusOne {
                if up, hasLetterBelow(base) || hasNumberBelow(base) { isTurned = true }
                look(base, up: !up)
                return
            }
            guard let (a, b) = ManyLetters.fraction(expr) else { return }
            pieces.append(up ? (a, b) : (b, a))
        }
        look(expr, up: true)
        if isTurned {
            steps.append(Step("Turn the second fraction upside down and multiply", "Dividing by a fraction is the same as multiplying by it turned over.", []))
        }
        func isPlain(_ part: ManyLetters) -> Bool { part.terms.count == 1 }
        if pieces.allSatisfy({ isPlain($0.top) && isPlain($0.bottom) }) {
            // x⁻³, (2x)⁻²: the minus in the power is all there is to it.
            if case .power(let base, let exponent) = expr, exponent.number?.isNegative == true {
                return (answer, [Step("Deal with the minus in the power", hasLetterBelow(base) || hasNumberBelow(base) ? "A negative power turns the fraction upside down, and the power becomes positive." : "A negative power means 1 over it: a⁻ⁿ = 1/aⁿ.", [MathLine(answer)])])
            }
            var first = Step("Write it as one fraction", "Multiply the tops, and multiply the bottoms.", [MathLine(written(top, over: bottom, multiplied: false, tidied: false))])
            // One thing over another, with something to do on the top or the bottom first: (x³ × x⁵) ÷ x².
            if case .multiply(let factors) = expr, factors.count == 2, case .power(let below, .minusOne) = factors[1], !hasLetterBelow(factors[0]), !hasLetterBelow(below), !hasNumberBelow(factors[0]), !hasNumberBelow(below) {
                let ways = [law(factors[0], ""), law(below, "")]
                if let way = ways[0] ?? ways[1] { first = Step(ways[0] == nil ? "Work out the bottom first" : ways[1] == nil ? "Work out the top first" : "Work out the top and the bottom first", way.how, first.lines) }
            }
            steps.append(first)
            let letters = (ManyLetters.common(top, bottom)?.letters.isEmpty ?? true) ? "" : "For a letter on the top and the bottom, take the smaller power from the bigger."
            let numbers = Rational.gcd(abs(top.commonNumber.numerator), abs(bottom.commonNumber.numerator)) > 1 ? "Divide the numbers by what goes into both." : ""
            steps.append(Step("Cancel", letters.isEmpty && numbers.isEmpty ? "Divide the top and the bottom by what goes into both." : [numbers, letters].filter { !$0.isEmpty }.joined(separator: " "), [MathLine(answer)]))
            if steps.count > 1, let line = steps[steps.count - 2].lines.first, line.text == Format.text(expr) || line.text == Format.text(answer) { steps.remove(at: steps.count - 2) }
            return (answer, steps)
        }
        var above = ManyLetters.one, below = ManyLetters.one
        for piece in pieces { above = above.times(piece.top) ?? above; below = below.times(piece.bottom) ?? below }
        // (Each on its own, so that nothing's multiplied out only to be factorised again.)
        func product(_ parts: [ManyLetters]) -> Expr {
            var number = Rational(1), brackets: [ManyLetters] = []
            for part in parts {
                guard let (n, factors) = part.factors else { brackets.append(part); continue }
                number = (number * n) ?? number
                brackets += factors
            }
            return factorised(number, brackets)
        }
        let whole = MathLine(quotient(product(pieces.map(\.top)), product(pieces.map(\.bottom))))
        let written = Format.text(expr), isInBrackets = pieces.allSatisfy { piece in [piece.top, piece.bottom].allSatisfy { part in
            isPlain(part) || (part.factors.map { found in found.number == Rational(1) && found.parts.allSatisfy { isPlain($0) || written.contains("(\(Format.text($0.expr)))") } } ?? true)
        } }
        // (x − 5)/(5 − x): one is the other with its signs changed.
        for part in pieces.flatMap({ [$0.top, $0.bottom] }) where part.terms.count == 2 {
            guard let (n, parts) = part.factors, n == Rational(-1), parts.count == 1, ManyLetters.common(top, bottom)?.factors?.parts.contains(parts[0]) == true else { continue }
            steps.append(Step("Take −1 out of \(Format.text(part.expr))", "That changes both of its signs, so it matches the other bracket.", [MathLine(part.expr, .multiply([.minusOne, parts[0].expr]))]))
        }
        if whole.text != written {
            steps.append(isInBrackets ? Step("Write it as one fraction", "Multiply the tops, and multiply the bottoms. Leave the brackets as they are, so that what's the same shows.", [whole])
                         : Step("Factorise the tops and the bottoms", "Anything that can be put in brackets, so that what's the same shows.", [whole]))
        }
        let shared = ManyLetters.common(top, bottom)?.factors?.parts.map { Format.text($0.expr) } ?? []
        let named = shared.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.map { $0.contains(" ") ? "(\($0))" : $0 }
        if !named.isEmpty || whole.text != Format.text(answer) {
            steps.append(Step("Cancel", named.isEmpty ? "Divide the top and the bottom by what goes into both." : "\(named.joined(separator: " and ")) \(named.count == 1 ? "is" : "are") on the top and the bottom.", [MathLine(answer)])
                .hinted(nil, answer.symbols.isEmpty && named.contains(where: { $0.contains(Format.text(answer)) }) ? "Cross out each bracket or letter that's on both the top and the bottom." : nil))
        }
        return (answer, steps)
    }

    private static func sum(_ terms: [Expr], _ newTop: ManyLetters, _ newBottom: ManyLetters) -> (answer: Expr, steps: [Step])? {
        var parts: [(top: ManyLetters, bottom: ManyLetters)] = []
        for term in terms {
            guard let (a, b) = ManyLetters.fraction(term), let low = ManyLetters.lowest(a, b) else { return nil }
            parts.append(low)
        }
        // The smallest thing every bottom goes into.
        var common = ManyLetters.one
        for part in parts {
            guard let shared = ManyLetters.common(common, part.bottom), let extra = part.bottom.divided(by: shared), let next = common.times(extra) else { return nil }
            // (With the numbers: 2x and 4 both go into 4x.)
            let m = Rational.lcm(abs(common.commonNumber.numerator), abs(part.bottom.commonNumber.numerator)) ?? 1
            guard let whole = next.plain.scaled(by: Rational(m)) else { return nil }
            common = whole
        }
        var tops: [Expr] = [], total = ManyLetters.zero
        for part in parts {
            guard let times = common.divided(by: part.bottom), let share = part.top.times(times), let next = total.plus(share) else { return nil }
            total = next
            tops.append(times == .one ? part.top.expr : Simplify.multiply([times.isNumberOrLetter ? times.expr : factorised(times), part.top.expr]))
        }
        guard let (number, factors) = common.factors else { return nil }
        let below = factorised(number, factors)
        let answer = written(newTop, over: newBottom, multiplied: true)
        let onTop = MathLine(quotient(.add(tops), below))
        var steps = [Step("Find a common denominator", "The smallest thing that every bottom goes into.", [MathLine(below)]),
                     Step("Write it all over that", "Multiply each top by what its bottom was multiplied by.", [onTop])]
        if onTop.text != Format.text(quotient(total.expr, below)) {
            let hasMinus = tops.dropFirst().contains { $0.number?.isNegative == true || Simplify.splitCoefficient($0).0.isNegative }
            steps.append(Step("Multiply out the top and collect like terms", hasMinus ? "A minus in front of a bracket changes every sign in it." : "Multiply every term in a bracket by what's in front of it.", [MathLine(quotient(total.expr, below))]))
        }
        if Format.text(answer) != Format.text(quotient(total.expr, below)) {
            steps.append(Step("Simplify", "Cancel what goes into the top and the bottom.", [MathLine(answer)]))
        }
        return (answer, steps)
    }

    /// Whether a letter is on the bottom of a fraction anywhere in it.
    static func hasLetterBelow(_ expr: Expr) -> Bool {
        switch expr {
        case .number, .symbol, .constant, .function: false
        case .add(let parts), .multiply(let parts): parts.contains(where: hasLetterBelow)
        case .power(let base, let exponent): (exponent.number?.isNegative == true && !base.symbols.isEmpty) || hasLetterBelow(base)
        }
    }

    private static func hasNumberBelow(_ expr: Expr) -> Bool {
        switch expr {
        case .number(let value): value.rational?.isInteger == false
        case .symbol, .constant, .function: false
        case .add(let parts), .multiply(let parts): parts.contains(where: hasNumberBelow)
        case .power(let base, let exponent): exponent.number?.isNegative == true || hasNumberBelow(base)
        }
    }

    /// One thing over another as it's to be read: the brackets of a bottom with two or more kept, anything shorter multiplied out.
    static func written(_ top: ManyLetters, over bottom: ManyLetters, multiplied: Bool, tidied: Bool = true) -> Expr {
        func brackets(_ part: ManyLetters) -> Expr {
            guard tidied, part.terms.count > 1, let (number, factors) = part.factors, factors.filter({ $0.terms.count > 1 }).count > 1 || (factors.count > 1 && factors.contains { $0.terms.count > 1 }) else { return part.expr }
            return factorised(number, factors)
        }
        if bottom == .one { return multiplied ? top.expr : brackets(top) }
        return quotient(multiplied ? top.expr : brackets(top), brackets(bottom))
    }

    static func quotient(_ top: Expr, _ bottom: Expr) -> Expr {
        if bottom.isOne { return top }
        func factors(_ expr: Expr) -> [Expr] { if case .multiply(let parts) = expr { parts } else { [expr] } }
        // (Written straight, so nothing is cancelled that the working hasn't cancelled yet.)
        var number: Expr?, letters: [Expr] = []
        for factor in factors(bottom) { if factor.number != nil { number = factor } else { letters.append(.power(factor, .minusOne)) } }
        var above = factors(top)
        if above == [.one] { above = [] }
        let isSum: Bool = if case .add = top { true } else { false }
        if let number, let size = number.number?.integer {
            if let front = above.first?.number?.integer, let whole = Rational.make(front, size), whole.denominator == size, !isSum { above[0] = .number(.exact(whole)) }
            else if above.first?.number == nil { above.insert(.fraction(1, size), at: 0) }
            else { return .multiply([top, .power(bottom, .minusOne)]) }
        }
        let all = above + letters.map { factor in
            // ((x + 1)² below: one power, not a power of a power.)
            if case .power(.power(let base, let inner), _) = factor, let n = inner.number { return .power(base, .number(n.negated)) }
            return factor
        }
        return all.count == 1 ? all[0] : .multiply(all)
    }

    // MARK: The laws of indices

    /// The move or two in 3a² × 4ab, (2x³)⁴, √(16x⁸), (5x²)⁰ and 18t ÷ 6, each said as the rule it uses. `text`: the question as it's
    /// written. Empty for anything else.
    static func laws(_ expr: Expr, _ result: Expr, _ text: String) -> [Step] {
        guard !expr.symbols.isEmpty, Format.text(expr) != Format.text(result) else { return [] }
        // 3x × 4x + 2x: the multiplying comes first.
        if case .add(let terms) = expr {
            let done = Expr.add(terms.map(Simplify.run))
            guard terms.contains(where: { law($0, text) != nil }), terms.allSatisfy({ law($0, text) != nil || pieces($0) != nil }), Format.text(done) != Format.text(expr) else { return [] }
            let first = Step("Multiply first", "× and ÷ come before + and −. Do each of those, then see what can be collected.", [MathLine(done)])
            return Format.text(done) == Format.text(result) || Set(terms.map { Format.text(Simplify.run($0)) }) == Set((result.isSumOfTerms ?? [result]).map(Format.text)) ? [Step(first.title, first.explanation, [MathLine(result)])]
                : [first, Step("Collect like terms", "Add up the terms with the same letters and powers. Each term keeps the sign in front of it.", [MathLine(result)])]
        }
        // (2x)⁻²/³: the minus, then the root.
        if case .power(let base, let exponent) = expr, let power = Simplify.run(exponent).number?.rational, power.numerator < 0, !power.isInteger {
            let positive = Expr.power(base, .number(.exact(power.negated)))
            guard let way = law(positive, text), isWorkedOut(Simplify.run(positive)) else { return [] }
            return [Step("Deal with the minus in the power", "A negative power means 1 over it: a⁻ⁿ = 1/aⁿ.", [MathLine(.power(positive, .minusOne))]), Step(way.title, way.how, [MathLine(result)])]
        }
        if let way = law(expr, text), isWorkedOut(result) { return [Step(way.title, way.how, [MathLine(result)])] }
        guard case .multiply = expr else { return [] }
        // 2x/5 ÷ 4/15
        if case .multiply(let parts) = expr, parts.count == 2, case .power(let second, .minusOne) = parts[1], hasNumberBelow(second), !hasLetterBelow(second),
           let (up, down) = ManyLetters.fraction(second), let (top, bottom) = ManyLetters.fraction(parts[0]), up.terms.count == 1, top.terms.count == 1, up.letters.isEmpty {
            let turned = Format.text(quotient(down.expr, up.expr)), one = Format.text(quotient(top.expr, bottom.expr))
            return [Step("Turn the second fraction upside down and multiply", "Dividing by a fraction is the same as multiplying by it turned over.", [MathLine(.symbol("\(one) × \(turned)"))]),
                    Step("Multiply the tops, and multiply the bottoms", "Then cancel anything that goes into both.", [MathLine(result)])]
        }
        // (m³)² × m⁴: the brackets, then the multiplying.
        let factors = flat(expr)
        guard factors.contains(where: { law($0, text) != nil }), factors.allSatisfy({ law($0, text) != nil || pieces($0) != nil }) else { return [] }
        let done = Expr.multiply(factors.map(Simplify.run))
        guard isWorkedOut(result), let next = law(done, text), Format.text(done) != Format.text(result), let way = factors.lazy.compactMap({ law($0, text) }).first else { return [] }
        return [Step("Deal with the bracket first", way.how, [MathLine(.symbol(factors.map { Format.text(Simplify.run($0)) }.joined(separator: " × ")))]), Step(next.title, next.how, [MathLine(result)])]
    }

    private static func flat(_ expr: Expr) -> [Expr] { if case .multiply(let parts) = expr { parts.flatMap(flat) } else { [expr] } }

    /// Whether every power left in a term is a whole one.
    private static func isWorkedOut(_ expr: Expr) -> Bool {
        guard let all = pieces(expr) else { return false }
        return all.letters.allSatisfy { $0.power.isInteger } && !all.hasRoot
    }

    /// The numbers and the powers of letters multiplied together in a term. Nil where there's anything else in it.
    private static func pieces(_ expr: Expr) -> (numbers: [Rational], letters: [(name: String, power: Rational)], hasRoot: Bool)? {
        switch expr {
        case .number(let value): return value.rational.map { ([$0], [], false) }
        case .symbol(let name): return ([], [(name, Rational(1))], false)
        case .multiply(let parts):
            var all: (numbers: [Rational], letters: [(name: String, power: Rational)], hasRoot: Bool) = ([], [], false)
            for part in parts {
                guard let one = pieces(part) else { return nil }
                all = (all.numbers + one.numbers, all.letters + one.letters, all.hasRoot || one.hasRoot)
            }
            return all
        case .power(let base, let exponent):
            guard let power = Simplify.run(exponent).number?.rational else { return nil }
            if case .symbol(let name) = base { return ([], [(name, power)], false) }
            guard base.number?.rational != nil else { return nil }
            return Simplify.run(expr).number?.rational.map { ([$0], [], false) } ?? ([], [], true)
        default: return nil
        }
    }

    /// What to do with one term, and the rule. Nil where there's nothing to do, or more than one thing.
    private static func law(_ expr: Expr, _ text: String) -> (title: String, how: String)? {
        if case .power(let base, let exponent) = expr {
            guard let power = Simplify.run(exponent).number?.rational, let inside = pieces(base), !inside.letters.isEmpty, !inside.hasRoot else { return nil }
            if case .symbol = base, power.isInteger { return nil }
            if power.isZero { return ("Look at the power outside", "Anything except 0, to the power 0, always comes to the same number.") }
            guard power.numerator > 0 else { return nil }
            let sizes = inside.numbers.filter { $0 != Rational(1) }, several = inside.letters.count > 1
            let each = several ? "each letter's power" : "the letter's power"
            if power.isInteger {
                guard sizes.isEmpty ? true : inside.letters.allSatisfy({ $0.power.isInteger }) else { return nil }
                let n = power.numerator
                if sizes.isEmpty, !several { return ("Multiply the powers", "A power of a power: (aᵐ)ⁿ means n lots of aᵐ multiplied together, so the powers multiply.") }
                let title = n == 2 ? "Square every part of the bracket" : n == 3 ? "Cube every part of the bracket" : "Raise every part to the power \(n)"
                if inside.letters.allSatisfy({ $0.power == Rational(1) }) { return (title, "The power is on everything in the bracket: " + (sizes.isEmpty ? "each letter." : "the number and \(several ? "each letter" : "the letter")." + (sizes.contains { $0.numerator < 0 } ? " The minus goes with the number." : ""))) }
                return (title, (sizes.isEmpty ? "" : "The number gets the power too. ") + "Multiply \(each) by \(n)." + (sizes.contains { $0.numerator < 0 } ? " The minus goes with the number." : ""))
            }
            guard inside.numbers.allSatisfy({ $0.numerator > 0 }) else { return nil }
            let k = power.denominator, root = k == 2 ? "square root" : k == 3 ? "cube root" : "\(k)th root"
            if power.numerator == 1 {
                let meaning = text.contains("√") || text.contains("∛") ? "" : "A power of 1/\(k) means the \(root). "
                return ("Take the \(root) of every part", meaning + (sizes.isEmpty ? k == 2 ? "Halve \(each)." : "Divide \(each) by \(k)." : "Take the \(root) of the number, and \(k == 2 ? "halve \(each)." : "divide \(each) by \(k).")"))
            }
            return ("Take the \(root), then the power", "In the power \(power.numerator)/\(k), the \(k) means the \(root) and the \(power.numerator) is an ordinary power. Do both to every part.")
        }
        guard case .multiply(let parts) = expr else { return nil }
        // 18t ÷ 6
        if parts.count == 2, case .power(.number(let by), .minusOne) = parts[1], let size = by.integer, let top = pieces(parts[0]), !top.letters.isEmpty, top.numbers.count == 1, let front = top.numbers[0].isInteger ? top.numbers[0].numerator : nil, Set(top.letters.map(\.name)).count == top.letters.count {
            guard Rational.gcd(abs(front), abs(size)) > 1 else { return nil }
            return front % size == 0 ? ("Divide the number in front by \(Format.text(.number(by)))", "The letters stay as they are.") : ("Cancel the numbers", "Divide the top and the bottom by what goes into both. The letters stay as they are.")
        }
        let factors = flat(expr)
        guard let all = pieces(expr), !all.letters.isEmpty, !all.hasRoot, !all.letters.contains(where: { $0.power.isZero }), !factors.contains(where: { if case .power(.number, _) = $0 { true } else { false } }), all.numbers.allSatisfy(\.isInteger) else { return nil }
        let sizes = all.numbers.filter { abs($0.numerator) != 1 }, minuses = all.numbers.filter { $0.numerator < 0 }.count
        let names = Set(all.letters.map(\.name)), isRepeated = names.count < all.letters.count
        // (2ab is a term as it stands, and so is −x.)
        guard isRepeated || all.numbers.count > 1 || text.contains("×") else { return nil }
        let signs = minuses == 0 ? "" : minuses > 1 ? " A minus times a minus makes a plus." : " Keep the minus."
        // 3√x × 2√x
        if all.letters.contains(where: { !$0.power.isInteger }) {
            guard names.count == 1, all.letters.count == 2, all.letters.allSatisfy({ $0.power == Rational(1) / Rational(2) }), let x = names.first else { return nil }
            return (sizes.count > 1 ? "Multiply the numbers, then the roots" : "Multiply the roots", "√\(x) × √\(x) is \(x), because squaring undoes a square root." + signs)
        }
        let hasPowers = all.letters.contains { $0.power != Rational(1) }
        let adding = "To multiply powers of the same letter, add them." + (all.letters.contains { $0.power == Rational(1) } ? " A letter on its own has a power of 1." : "")
        if sizes.count > 1 {
            if !isRepeated { return ("Multiply the numbers together", "Then write the letters after the number, without the × signs." + signs) }
            return ("Multiply the numbers, then the letters", (hasPowers ? adding : "A letter multiplied by itself is that letter squared, and so on.") + signs)
        }
        if isRepeated {
            if hasPowers { return ("Add the powers", (names.count > 1 ? "Do one letter at a time. " : "") + adding + (all.letters.contains { $0.power.numerator < 0 } ? " Take care with the negative power." : "") + signs) }
            return names.count == 1 && all.numbers.isEmpty ? ("Write it as a power", "The power says how many of that letter are multiplied together.")
                : ("Write it without the × signs", "Put any number first. A letter that's there more than once is written as a power." + signs)
        }
        return ("Write it without the × sign", (sizes.isEmpty ? "Letters next to each other are multiplied." : "Put the number first. A number next to a letter means multiply.") + signs)
    }

    // MARK: Brackets

    static func factorised(_ whole: ManyLetters) -> Expr {
        guard let (number, parts) = whole.factors else { return whole.expr }
        return factorised(number, parts)
    }

    /// The factors multiplied: the number and single letters in front, then the brackets, with one that's there twice squared. A minus in
    /// front goes into a bracket that can take it, (x − 1)(4 − y).
    static func factorised(_ number: Rational, _ parts: [ManyLetters]) -> Expr {
        var number = number, order: [ManyLetters] = [], times: [Int] = []
        for part in parts {
            if let place = order.firstIndex(of: part) { times[place] += 1 } else { order.append(part); times.append(1) }
        }
        if number.numerator < 0, let place = order.lastIndex(where: { $0.terms.count > 1 && $0.terms.values.contains { $0.numerator < 0 } }), times[place] % 2 == 1 {
            order[place] = order[place].negated
            number = number.negated
        }
        let letters = zip(order, times).filter { $0.0.terms.count == 1 }.map { Simplify.power($0.expr, .integer($1)) }
        var brackets = zip(order, times).filter { $0.0.terms.count > 1 }.map { $1 == 1 ? $0.expr : Expr.power($0.expr, .integer($1)) }
        brackets.sort { Format.text($0).count < Format.text($1).count }
        var all: [Expr] = (number == Rational(1) && !(letters.isEmpty && brackets.isEmpty) ? [] : [.number(.exact(number))]) + Simplify.sortedFactors(letters) + brackets
        if all.isEmpty { all = [.one] }
        return all.count == 1 ? all[0] : .multiply(all)
    }

    /// −2y(3x − 2) as 2y(2 − 3x), and −(2x + 3)(2x − 3) as (2x + 3)(3 − 2x): nil where there's no minus in front, or no bracket that would be
    /// plainer with its signs changed.
    static func withoutMinusInFront(_ factors: [Expr]) -> [Expr]? {
        guard let first = factors.first(where: { if case .add = $0 { false } else { Simplify.splitCoefficient($0).0.isNegative || $0.number?.isNegative == true } }), let place = factors.firstIndex(of: first),
              let bracket = factors.lastIndex(where: { factor in
                  guard case .add(let terms) = factor else { return false }
                  return terms.contains { $0.number?.isNegative == true || Simplify.splitCoefficient($0).0.isNegative }
              }) else { return nil }
        var changed = factors
        changed[place] = Simplify.run(-first)
        changed[bracket] = Simplify.expand(-factors[bracket])
        return changed.filter { !$0.isOne }
    }

    static let squaresWay = "a² − b² = (a + b)(a − b). Find what is squared to make each term."

    /// How to find what goes into every term, without saying what it is.
    static func commonWay(_ common: Expr) -> String {
        if common == .minusOne { return "It makes the first term in the bracket positive, and it changes the sign of every term." }
        // (A bare number isn't split: 5 is 1 × 5.)
        let number = common.number?.integer ?? Simplify.splitCoefficient(common).0.integer ?? 1, isLettered = !common.symbols.isEmpty
        return (abs(number) == 1 ? "Look for letters that are in every term, and take the smallest power of each."
            : isLettered ? "Find the biggest number that goes into every term, then any letters that are in all of them." : "Find the biggest number that goes into every term.")
            + (number < 0 ? " Take out a minus too, so the first term is positive." : "")
    }

    /// x² + 7xy + 12y², ab + ac + 2b + 2c, (2x − 1)² − 9y²: more than one letter, into brackets. Nil where it doesn't go into two.
    static func factorise(_ expr: Expr) -> (answer: Expr, steps: [Step])? {
        guard let whole = ManyLetters(expr), whole.letters.count > 1, !whole.letters.contains("π"), whole.terms.count > 1, let (number, parts) = whole.factors,
              parts.filter({ $0.terms.count > 1 }).count > 1 else { return nil }
        let answer = factorised(number, parts)
        var steps: [Step] = []
        // What goes into every term first.
        let outside = parts.filter { $0.terms.count == 1 }
        var inside = whole
        if number != Rational(1) || !outside.isEmpty {
            var front = ManyLetters(number: number)
            for part in outside { front = front.times(part) ?? front }
            // (A minus on its own is only the signs of the brackets.)
            if front != ManyLetters(number: Rational(-1)), let rest = whole.divided(by: front) {
                inside = rest
                steps.append(Step("Take out the common factor", "Every term is a multiple of \(Format.text(front.expr)).", [MathLine(.multiply([front.expr, rest.expr]))]).hinted(nil, commonWay(front.expr)))
            }
        }
        let brackets = parts.filter { $0.terms.count > 1 }
        if let (a, b) = inside.squares {
            steps.append(Step("Difference of two squares", "a² − b² = (a + b)(a − b), with a = \(Format.text(a.expr)) and b = \(Format.text(b.expr)).", [MathLine(answer)]).hinted(nil, squaresWay))
        } else if case .add(let written) = expr, let shared = brackets.first(where: { bracket in written.allSatisfy { term in
            if case .multiply(let factors) = term { return factors.contains { ManyLetters($0).map { $0 == bracket || $0 == bracket.negated } ?? false } }
            return ManyLetters(term).map { $0 == bracket || $0 == bracket.negated } ?? false
        } }) {
            steps.append(Step("Take out the bracket", "Both parts have (\(Format.text(shared.expr))) in them.", [MathLine(answer)]))
        } else if let pairs = pairs(inside, brackets) {
            steps.append(Step("Factorise in pairs", "Take out what's common to each pair, so that the same bracket is left in both.", [MathLine(pairs.line)]))
            steps.append(Step("Take out the bracket", "(\(Format.text(pairs.shared.expr))) is in both parts.", [MathLine(answer)]))
        } else if case .add(let written) = expr, written.count == 2, brackets.count == 2, written.contains(where: { if case .power(.add, .two) = $0 { true } else { false } }) {
            steps.append(Step("Difference of two squares", "a² − b² = (a + b)(a − b), with a whole bracket for one of them.", [MathLine(answer)]))
        } else if let (letter, other) = trinomial(inside), let a = inside.coefficients(in: letter)[2]?.number, let b = inside.coefficients(in: letter)[1]?.commonNumber,
                  let bSign = inside.coefficients(in: letter)[1]?.terms.values.first, let c = inside.coefficients(in: letter)[0]?.terms.values.first, let ac = a * c {
            let middle = bSign.numerator < 0 ? b.negated : b
            // (Only with x² on its own at the front are they the numbers in the brackets.)
            steps.append(Step("Factorise", "Find two numbers that multiply to \(Format.number(.exact(ac))) and add to \(Format.number(.exact(middle))). "
                              + (a == Rational(1) ? "They go in front of the \(other)s." : "Split the \(letter)\(other) term into those two, then factorise in pairs."), [MathLine(answer)]))
        } else {
            steps.append(Step("Put it in brackets", "Multiplying them out gives the same terms back.", [MathLine(answer)]))
        }
        return (answer, steps)
    }

    /// x² + 7xy + 12y²: the letters x and y.
    private static func trinomial(_ whole: ManyLetters) -> (String, String)? {
        let letters = whole.letters.sorted()
        guard letters.count == 2, whole.terms.count == 3, whole.terms.keys.allSatisfy({ $0.values.reduce(0, +) == 2 }) else { return nil }
        return (letters[0], letters[1])
    }

    /// a(b + c) + 2(b + c), from ab + ac + 2b + 2c.
    private static func pairs(_ whole: ManyLetters, _ brackets: [ManyLetters]) -> (line: Expr, shared: ManyLetters)? {
        guard whole.terms.count == 4, brackets.count == 2, brackets.allSatisfy({ $0.terms.count == 2 }) else { return nil }
        // (The bracket kept is the one whose partner's terms go in front.)
        let shared = brackets[1], other = brackets[0]
        guard let product = shared.times(other), product == whole || product == whole.negated else { return nil }
        let sign = product == whole ? 1 : -1
        let fronts = other.terms.map { ManyLetters(terms: [$0.key: sign < 0 ? $0.value.negated : $0.value]).expr }.sorted { Format.text($0) < Format.text($1) }
        let ordered = Simplify.sortedTerms(fronts.filter { !$0.symbols.isEmpty }) + fronts.filter { $0.symbols.isEmpty }
        return (.add(ordered.map { $0.isOne ? shared.expr : .multiply([$0, shared.expr]) }), shared)
    }
}

private extension ManyLetters {
    var isNumberOrLetter: Bool { terms.count == 1 }
}
