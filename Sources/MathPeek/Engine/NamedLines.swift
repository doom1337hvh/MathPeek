import Foundation

/// A line of working with what it finds in front: "P(red) = 3/10", "P(A ∪ B) = 0.4 + 0.5 − 0.2", "Frequency density = 24 ÷ 5",
/// "mean = Σfx ÷ Σf = 148 ÷ 40". The name says nothing to work out, so the sum after it is what's answered. And a price shared out over an amount,
/// "£1.80 ÷ 250 ml".
enum NamedLines {
    /// What a chance is of: P(A), P(not red), P(A ∩ B'), P(X = 2).
    private static let chance = #"P ?\((?:[^()=]|\([^()]*\)|[A-Z] ?= ?\d+){1,40}\)"#
    private static let names = #"(?:(?:an? )?(?:estimated? |estimate of (?:the )?|the )*(?:mean|median|mode|range|iqr|interquartile range|midpoint)|(?:relative|total|cumulative)? ?frequency|frequency density|class width|probability|(?:average )?speed|time|distance|density|mass|volume|pressure|force|area|total|cost(?: per [a-z]+| of (?:1|one))?|price per [a-z]+)"#
    private static let sum = #"[\d(√][\d\s.+\-−–×*·÷/()²³]*"#

    static func problem(_ line: String) -> Problem? {
        guard line.count <= 140, !line.contains("%"), line.contains(where: { "=÷/".contains($0) }), line.contains(where: \.isNumber) else { return nil }
        let text = line.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).replacingOccurrences(of: #"[.;]$"#, with: "", options: .regularExpression)
        return shared(text, line) ?? named(text, line)
    }

    private static func named(_ text: String, _ line: String) -> Problem? {
        // (Any other few words will do as a name too, unless they ask for something: "Expected number of wins". A single letter needs its rule beside it: "S = D/T = 150/2.5".)
        guard let m = Words.groups("^(?:\\(?[a-h]\\) )?((?:\(chance)(?: ?[+×] ?\(chance))*)|(?i:\(names))|[Σ∑] ?fx ?[÷/] ?[Σ∑] ?f|x̄) ?= ?(.+)$", in: text, exact: true)
            ?? Words.groups(#"^(?!.*\b(?i:find|work|calculate|solve|when|if|given|where|that|value|simplify|evaluate|write|circle|is|are|equation|expand|factorise|volume|area|let|so|then|line|curve|angle)\b)([A-Z][a-z]+(?: [a-z]+){1,6}) ?= ?(.+)$"#, in: text, exact: true)
            ?? Words.groups(#"^([A-Z]) ?= ?([A-Z] ?[÷/×] ?[A-Z] ?= ?.+)$"#, in: text, exact: true) else { return nil }
        let isChance = m[1].range(of: #"^P ?\("#, options: .regularExpression) != nil
        var sides = m[2].split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        // The rule in letters before the numbers go in: "= Σfx ÷ Σf =", "= D/T =", "= P(A) + P(B) =", "= mass ÷ volume =".
        if sides.count >= 2, !sides[0].contains(where: \.isNumber), sides[0].contains(where: \.isLetter), sides[0].contains(where: { "÷/×+−-∑Σ*".contains($0) }) { sides.removeFirst() }
        var isOpen = false
        if let last = sides.last, last.isEmpty || last == "?" { sides.removeLast(); isOpen = true }
        guard (1...2).contains(sides.count), sides[0].range(of: "^\(sum)$", options: .regularExpression) != nil, sides[0].range(of: #"[\d)²³]\s*[+\-−–×*·÷/]\s*[\d(√]|[²³√]"#, options: .regularExpression) != nil,
              let expr = Parser.expression(sides[0]), expr.symbols.isEmpty, let value = expr.evaluate(), value.isFinite else { return nil }
        // (A chance over 1 has gone wrong before it got here.)
        if isChance { guard value >= 0, value <= 1 + 1e-9 else { return nil } }
        let inDecimals = sides[0].range(of: #"\d\.\d"#, options: .regularExpression) != nil
        var problem = Problem(kind: .evaluate(expr), text: line.trimmingCharacters(in: .whitespacesAndNewlines), usesDecimals: inDecimals || (!isChance && sides[0].contains(where: { "÷/".contains($0) })))
        if sides.count == 2 {
            guard !isOpen, let written = Parser.expression(sides[1]), written.symbols.isEmpty else { return nil }
            problem.writtenAnswer = written
        }
        return problem
    }

    /// "£1.80 ÷ 250 ml" is the price of 1 ml.
    private static func shared(_ text: String, _ line: String) -> Problem? {
        guard let m = Words.groups(#"^(£ ?\d+(?:\.\d\d)?|\d+ ?p) ?[÷/] ?(\d+(?:\.\d+)?) ?(ml|cl|l|litres?|g|kg|m|cm|pints?|sheets?|rolls?|tablets?)(?: ?=)?$"#, in: text, exact: true), let price = Words.value(m[1].replacingOccurrences(of: "p", with: "").replacingOccurrences(of: " ", with: "")),
              let amount = Words.value(m[2]), let each = price / amount, each.numerator > 0 else { return nil }
        let unit = m[3].hasSuffix("s") ? String(m[3].dropLast()) : m[3], isPence = m[1].hasSuffix("p")
        let answer = isPence ? "\(PlainAnswer.figures(each))p per \(unit)" : "\(PlainAnswer.money(each)) per \(unit)"
        var found = PlainAnswer.words(line, answer, [Step("Divide the price by the amount", "That's what 1 \(unit) costs.", [MathLine(PlainAnswer.over(PlainAnswer.decimal(price), PlainAnswer.decimal(amount)), PlainAnswer.decimal(each))])])
        found.text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }
}

extension PlainAnswer {
    /// To three figures, where it doesn't come out sooner: 0.0072, 0.523.
    static func figures(_ value: Rational) -> String {
        guard !value.isZero else { return "0" }
        let places = max(0, 2 - Int(floor(log10(abs(value.double)) + 1e-12)))
        var text = String(format: "%.\(places)f", value.double)
        if text.contains(".") { while text.hasSuffix("0") { text.removeLast() }; if text.hasSuffix(".") { text.removeLast() } }
        return text
    }

    /// An amount in pounds as it's written: £7.20, £3, and £0.0072 where it's a part of a penny.
    static func money(_ value: Rational) -> String {
        let pence = value * Rational(100)
        if value.isInteger { return "£\(value.numerator)" }
        if pence?.isInteger == true || value.double >= 0.1 { return "£" + String(format: "%.2f", value.double) }
        return "£" + figures(value)
    }
}
