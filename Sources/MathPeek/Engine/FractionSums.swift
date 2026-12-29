import Foundation

/// Fractions of plain numbers added, taken away, multiplied and divided, with the working done by hand. (Fractions with letters in them
/// are `Engine.fractionSteps`.)
enum FractionSums {
    /// `text`: the sum as it's written, which says whether 2 + 1/2 is a mixed number.
    static func worked(_ expr: Expr, _ text: String) -> (steps: [Step], result: Expr)? {
        guard expr.symbols.isEmpty, let value = Simplify.run(expr).number?.rational, let steps = added(expr, text) ?? multiplied(expr, text, value) ?? cancelled(expr, text) else { return nil }
        return (steps, .number(.exact(value)))
    }

    /// How p × q or p ÷ q is done by hand when both are told in standard form.
    static func standardWay(_ sum: Expr, _ values: [Expr]) -> String? {
        guard values.count == 2, values.allSatisfy({ Format.text($0).contains(" × 10") }), case .multiply(let parts) = sum, parts.count == 2 else { return nil }
        var divided = 0
        for part in parts {
            if case .symbol = part { continue }
            guard case .power(.symbol, let index) = part, index.number?.integer == -1 else { return nil }
            divided += 1
        }
        return divided == 0 ? "Multiply the numbers in front, and add the powers."
            : divided == 1 ? "Divide the numbers in front, then take the power you're dividing by away from the other one." : nil
    }

    /// What to do first with a sum of numbers in standard form, as it's written: (3 × 10⁴) × (6 × 10⁵), 7.2 × 10⁴ + 8.5 × 10³, (5 × 10³)².
    static func standardStart(_ sum: String) -> Step? {
        var s = ""
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-"]
        var isRaised = false
        for c in sum where c != " " {
            if let digit = raised[c] { s += (isRaised ? "" : "^") + String(digit); isRaised = true; continue }
            isRaised = false
            s.append(["x": "×", "*": "×", "/": "÷", "−": "-", "–": "-"][c] ?? c)
        }
        let n = #"\d+(?:\.\d+)?×10\^(?:-?\d+|\(-?\d+\))"#, one = #"(?:\(\#(n)\)|\#(n))"#
        func has(_ pattern: String) -> Bool { s.range(of: "^\(pattern)$", options: .regularExpression) != nil }
        if has("\(one)(?:×\(one))+") { return Step("Multiply the numbers in front", "Then do the powers: to multiply powers of the same number, add them.") }
        // (Without brackets, only the first number of the second one is divided by.)
        if has(#"\#(one)÷\(\#(n)\)"#) { return Step("Divide the numbers in front", "Then do the powers: to divide powers of the same number, take the second from the first.") }
        if has(#"\(\#(n)\)\^[2-9]"#), let power = s.last {
            return Step(power == "2" ? "Square the number in front" : power == "3" ? "Cube the number in front" : "Raise the number in front to the power \(power)", "Then do the power: a power of a power multiplies.")
        }
        for (sign, title) in [("\\+", "Add"), ("-", "Take away")] where has("\(one)(?:\(sign)\(one))+") {
            var powers: [Int] = [], rest = Substring(s.filter { !"()".contains($0) })
            while let found = rest.range(of: #"\^-?\d+"#, options: .regularExpression) { powers.append(Int(rest[found].dropFirst()) ?? 0); rest = rest[found.upperBound...] }
            if Set(powers).count == 1 { return Step("\(title) the numbers in front", "The powers are the same, so that part stays as it is.") }
            return powers.allSatisfy { (-6...9).contains($0) } ? Step("Write each number out in full first", "The powers are different, so the numbers in front can't be put together yet. Line up the points, then \(title.lowercased()).")
                : Step("Give them the same power first", "Move the point in one of them, and change its power to match. Then \(title.lowercased()) the numbers in front.")
        }
        return nil
    }

    /// A fraction with the numbers it's written with, 8/12.
    private struct Part {
        var top: Int, bottom: Int
        /// It's written with a whole number in front.
        var mixed: (whole: Int, top: Int)?
        var isWhole: Bool { bottom == 1 }
        var expr: Expr { FractionSums.fraction(top, bottom) }
        /// 2 1/2, for a line of working.
        var written: Expr { mixed.map { .symbol("\($0.whole) \($0.top)∕\(bottom)") } ?? expr }
    }

    private static func fraction(_ top: Int, _ bottom: Int) -> Expr {
        if bottom == 1 { return .integer(top) }
        let over = Expr.multiply([.integer(abs(top)), .power(.integer(bottom), .minusOne)])
        return top < 0 ? .multiply([.minusOne, over]) : over
    }

    private static let mixedNumber = #"(?<![\d./^])\d+(?:\s+\d+\s*[/∕⁄]\s*\d+|\s?[½⅓⅔¼¾⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞])"#
    private static let anyFraction = #"\d+\s*[/∕⁄]\s*\d+|[½⅓⅔¼¾⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞]"#
    private static func count(_ pattern: String, in text: String) -> Int {
        Patterns.expression(pattern: pattern)?.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) ?? 0
    }

    /// 3, −3, 8/12, −8/12, as they're written.
    private static func plain(_ expr: Expr) -> Part? {
        switch expr {
        case .number(let number): return number.rational.map { Part(top: $0.numerator, bottom: $0.denominator) }
        case .multiply(let factors):
            var top: Int?, bottom: Int?, sign = 1
            func take(_ factor: Expr) -> Bool {
                switch factor {
                case .number(let number):
                    guard let n = number.integer else { return false }
                    if n == -1, top == nil { sign = -sign; return true }
                    guard top == nil, bottom == nil else { return false }
                    top = n
                    return true
                case .power(.number(let number), let index) where index == .minusOne:
                    guard let n = number.integer, n > 1, bottom == nil, top != nil else { return false }
                    bottom = n
                    return true
                case .multiply(let inner): return inner.allSatisfy(take)
                default: return false
                }
            }
            guard factors.allSatisfy(take) else { return nil }
            return Part(top: sign * (top ?? 1), bottom: bottom ?? 1)
        default: return nil
        }
    }

    /// 2 + 1/2, which is how 2 1/2 is kept.
    private static func mixed(_ expr: Expr) -> Part? {
        guard case .add(let parts) = expr, parts.count == 2, let whole = plain(parts[0]), whole.isWhole, whole.top > 0, let rest = plain(parts[1]), rest.top > 0, rest.top < rest.bottom,
              let times = Rational.multiply(whole.top, rest.bottom), let top = Rational.add(times, rest.top) else { return nil }
        return Part(top: top, bottom: rest.bottom, mixed: (whole.top, rest.top))
    }

    private static func single(_ parts: [Part]) -> Step {
        Step(parts.count == 1 ? "Write the mixed number as a single fraction" : "Write the mixed numbers as single fractions",
             "Multiply the whole number by the bottom, then add the top. The bottom stays the same.", parts.map { MathLine($0.written, $0.expr) })
    }

    private static func simplified(_ top: Int, _ bottom: Int) -> Step? {
        let shared = Rational.gcd(abs(top), bottom)
        guard shared > 1, top != 0, let value = Rational.make(top, bottom) else { return nil }
        let line = MathLine(fraction(top, bottom), .number(.exact(value)))
        if value.isInteger { return Step("Simplify", "Divide the top by the bottom.", [line]).hinted("Divide the top by the bottom", "The line in a fraction means divide.") }
        return Step("Simplify", "Divide the top and bottom by \(shared).", [line]).hinted(nil, "Find the biggest number that goes into the top and the bottom, and divide both by it.")
    }

    // MARK: Adding and taking away

    private static func added(_ expr: Expr, _ text: String) -> [Step]? {
        guard case .add(let written) = expr else { return nil }
        let mixedCount = count(mixedNumber, in: text)
        // 3 1/2 by itself.
        if mixedCount > 0, text.range(of: #"\+|\d\s*[-−–]\s*\d"#, options: .regularExpression) == nil, let part = mixed(expr) {
            return [Step("Write it as a single fraction", "Multiply the whole number by the bottom, then add the top. The bottom stays the same.", [MathLine(part.written, part.expr)])]
        }
        // 1/3 + 1/4 + 1/5 is kept as a sum added to a number: all the terms side by side.
        var terms: [(sign: Int, expr: Expr)] = []
        func take(_ expr: Expr, _ sign: Int) {
            if case .add(let parts) = expr, mixedCount == 0 || mixed(expr) == nil { parts.forEach { take($0, sign) } }
            else if case .multiply(let factors) = expr, factors.count == 2, factors[0] == .minusOne { terms.append((-sign, factors[1])) }
            else { terms.append((sign, expr)) }
        }
        written.forEach { take($0, 1) }
        guard terms.count >= 2 else { return nil }
        var parts: [(sign: Int, part: Part)] = [], turned: [Part] = [], worked: [MathLine] = [], areBrackets = true
        for term in terms {
            var part: Part
            if let found = plain(term.expr) { part = found }
            else if mixedCount > 0, let found = mixed(term.expr) { part = found; turned.append(found) }
            else {
                guard let value = Simplify.run(term.expr).number?.rational else { return nil }
                part = Part(top: value.numerator, bottom: value.denominator)
                if case .add = term.expr {} else { areBrackets = false }
                // (2/3 × 3/4 with its fractions kept whole, not 2/3 × 3 ÷ 4.)
                let shown = factors(of: term.expr).map { product($0.map { $0.isDivided ? nil : $0.part }) } ?? nil
                worked.append(MathLine(shown ?? term.expr, .number(.exact(value))))
            }
            let sign = part.top < 0 ? -term.sign : term.sign
            part.top = abs(part.top)
            parts.append((sign, part))
        }
        guard parts.contains(where: { !$0.part.isWhole }) else { return nil }
        var common = 1
        for found in parts {
            guard let next = Rational.lcm(common, found.part.bottom), next < 1_000_000 else { return nil }
            common = next
        }
        var steps: [Step] = []
        if !worked.isEmpty {
            steps.append(areBrackets ? Step("Work out the bracket first", "Then use what it comes to in the rest of the sum.", worked)
                : Step("Work out each part by itself first", "Powers and roots come first, then × and ÷. Adding and taking away come last.", worked))
        }
        if !turned.isEmpty { steps.append(single(turned)) }
        // Each one over the same bottom.
        let tops = parts.map { $0.part.top * (common / $0.part.bottom) }
        var changed: [(from: Part, line: MathLine)] = []
        for (index, found) in parts.enumerated() where found.part.bottom != common {
            let sign = index == 0 ? found.sign : 1
            let line = MathLine(fraction(sign * found.part.top, found.part.bottom), fraction(sign * tops[index], common))
            if !changed.contains(where: { $0.line == line }) { changed.append((found.part, line)) }
        }
        let bottoms = parts.map(\.part.bottom).filter { $0 > 1 }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }
        if bottoms.count > 1 {
            let isBoth = bottoms.count == 2, list = bottoms.dropLast().map(String.init).joined(separator: ", ") + " and \(bottoms.last!)"
            if changed.count == 1, !changed[0].from.isWhole {
                let one = Format.text(changed[0].line.parts[0])
                steps.append(Step("Rewrite each fraction over \(common)", "\(changed[0].from.bottom) goes into \(common), so only \(one) has to change.", [changed[0].line])
                    .hinted("Change \(one) so its bottom is \(common) too", "\(changed[0].from.bottom) goes into \(common). Whatever you multiply the bottom by, multiply the top by as well."))
            } else {
                steps.append(Step("Find a common denominator", "The lowest common multiple of \(list) is \(common).").hinted(nil, "Look for the smallest number that \(isBoth ? "both bottoms go" : "all the bottoms go") into."))
                steps.append(Step("Rewrite each fraction over \(common)", "Whatever you multiply the bottom by, multiply the top by as well.", changed.map(\.line)))
            }
        } else if !changed.isEmpty {
            steps.append(Step(changed.count == 1 ? "Write \(changed[0].from.top) as a fraction over \(common)" : "Write the whole numbers as fractions over \(common)",
                              changed.count == 1 && changed[0].from.top == 1 ? "One whole has the same number on the top and the bottom." : "Multiply by \(common) for the top, so it's still worth the same.", changed.map(\.line)))
        }
        // Then the tops.
        let signs = parts.map(\.sign), top = zip(signs, tops).reduce(0) { $0 + $1.0 * $1.1 }
        let sum = Expr.add(zip(signs, tops).map { fraction($0 * $1, common) })
        let isTaken = signs[0] > 0 && signs.dropFirst().allSatisfy { $0 < 0 }
        let together = Step("Add the numerators", "The denominator stays the same.", [MathLine(sum, fraction(top, common))])
        steps.append(signs.allSatisfy { $0 > 0 } ? together
            : isTaken ? together.hinted(signs.count == 2 ? "Take the second numerator from the first" : "Take the other numerators from the first", "The denominator stays the same.")
            : together.hinted("Put the numerators together", "Keep the sign in front of each one. The denominator stays the same."))
        if let last = simplified(top, common) { steps.append(last) }
        return steps
    }

    // MARK: Multiplying and dividing

    /// The numbers of a product in the order they're written, each multiplied or divided by: 3/4 ÷ 2/5, 6 × 1 1/2.
    private static func factors(of expr: Expr) -> [(isDivided: Bool, part: Part)]? {
        var parts: [(isDivided: Bool, part: Part)] = []
        func take(_ expr: Expr) -> Bool {
            switch expr {
            case .number(let number):
                guard let n = number.integer, n > 0 else { return false }
                parts.append((false, Part(top: n, bottom: 1)))
            case .multiply(let factors): return factors.allSatisfy(take)
            case .add:
                guard let found = mixed(expr) else { return false }
                parts.append((false, found))
            case .power(let base, let index) where index == .minusOne:
                if let n = base.number?.integer {
                    guard n > 1 else { return false }
                    // (3 and then ÷ 4 is 3/4, unless it's a fraction already.)
                    if let last = parts.last, last.part.isWhole, !last.isDivided { parts[parts.count - 1].part.bottom = n } else { parts.append((true, Part(top: n, bottom: 1))) }
                } else {
                    guard let found = mixed(base) ?? plain(base), found.top > 0 else { return false }
                    parts.append((true, found))
                }
            default: return false
            }
            return true
        }
        guard case .multiply = expr, take(expr) else { return nil }
        return parts
    }

    /// Fractions multiplied, as text, so that each one is seen: 2∕3 × 3∕4. Nil where one is missing.
    private static func product(_ parts: [Part?]) -> Expr? {
        let written = parts.compactMap { $0.map { Format.text($0.expr).replacingOccurrences(of: "/", with: "∕") } }
        return written.count == parts.count && written.count > 1 ? .symbol(written.joined(separator: " × ")) : nil
    }

    private static func multiplied(_ expr: Expr, _ text: String, _ value: Rational) -> [Step]? {
        guard case .multiply = expr, value.numerator > 0, let parts = factors(of: expr), parts.count >= 2, parts.count <= 4 else { return nil }
        let fractions = parts.filter { !$0.part.isWhole }
        // (As many as are written as fractions: 12 × 3 ÷ 4 has none.)
        guard !fractions.isEmpty, count(anyFraction, in: text) == fractions.count else { return nil }
        var steps: [Step] = []
        let turned = fractions.map(\.part).filter { $0.mixed != nil }
        if !turned.isEmpty { steps.append(single(turned)) }
        let divided = parts.filter(\.isDivided)
        if divided.isEmpty, parts.count == 2, turned.isEmpty, let whole = parts.first(where: { $0.part.isWhole })?.part.top, let of = fractions.first?.part {
            // 3/5 × 20
            if whole % of.bottom == 0 {
                let share = whole / of.bottom
                steps.append(Step("Divide \(whole) by \(of.bottom)", "The bottom of the fraction says how many equal parts to split it into.", [MathLine(.multiply([.integer(whole), .power(.integer(of.bottom), .minusOne)]), .integer(share))]))
                if of.top > 1 { steps.append(Step("Multiply by \(of.top)", "The top of the fraction says how many of those parts you want.", [MathLine(.multiply([.integer(of.top), .integer(share)]), .number(.exact(value)))])) }
                return steps
            }
            guard let top = Rational.multiply(whole, of.top) else { return nil }
            steps.append(Step("Multiply the top by the whole number", "\(whole) is \(whole)/1, so the bottom stays as it is.", [MathLine(fraction(top, of.bottom))]))
            if let last = simplified(top, of.bottom) { steps.append(last) }
            return steps
        }
        if !divided.isEmpty {
            let isWhole = divided.count == 1 && divided[0].part.isWhole, name = divided.count > 1 ? "what you divide by" : isWhole ? "the \(divided[0].part.top)" : Format.text(divided[0].part.expr)
            let flipped = parts.map { $0.isDivided ? Part(top: $0.part.bottom, bottom: $0.part.top) : $0.part }
            steps.append(Step("Turn \(name) upside down and multiply", isWhole ? "\(divided[0].part.top) is \(divided[0].part.top)/1. Dividing by it is the same as multiplying by it turned upside down." : "Dividing by a fraction is the same as multiplying by it turned upside down.",
                              [MathLine(product(flipped) ?? expr)]))
        }
        var top = 1, bottom = 1
        for found in parts {
            guard let up = Rational.multiply(top, found.isDivided ? found.part.bottom : found.part.top), let down = Rational.multiply(bottom, found.isDivided ? found.part.top : found.part.bottom) else { return nil }
            top = up; bottom = down
        }
        guard Rational.make(top, bottom) == value else { return nil }
        steps.append(Step("Multiply the tops, and multiply the bottoms", parts.contains { $0.part.isWhole && !$0.isDivided } ? "Write a whole number over 1. You can cancel first if a top and a bottom share a factor." : "You can cancel first if a top and a bottom share a factor.", [MathLine(fraction(top, bottom))]))
        if let last = simplified(top, bottom) { steps.append(last) }
        return steps
    }

    // MARK: Cancelling

    /// 12/18 by itself.
    private static func cancelled(_ expr: Expr, _ text: String) -> [Step]? {
        guard count(anyFraction, in: text) == 1, !text.contains("÷"), let part = plain(expr), part.top > 0, part.bottom > 1, part.top % part.bottom != 0, Rational.gcd(part.top, part.bottom) > 1 else { return nil }
        return simplified(part.top, part.bottom).map { [$0] }
    }
}
