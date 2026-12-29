import Foundation

/// "2x = 6. Work out x + 5", "Given that √x = 4, find x + 1": an equation, then a sum with its letter in it.
enum ThenWork {
    static func problem(_ input: String) -> Problem? {
        guard input.contains("="), input.count < 200 else { return nil }
        let text = WordedTrig.cleaned(input)
        guard let parts = WordedTrig.groups(#"^(?:given that|given|if|when|solve)?\s*([^=,.;?]*?(?:\d\.\d[^=,.;?]*?)*)=((?:[^=,.;?]|\.(?=\d))+?)[,.;]?\s+(?:then\s+)?(?:find|work out|calculate|what is|evaluate)\s+(?:the )?(?:value of )?((?:[^=,.;?]|\.(?=\d))+?)[.?]?$"#, in: text)?.parts,
              let left = Parser.expression(parts[1]), let right = Parser.expression(parts[2]), let wanted = Parser.expression(parts[3]) else { return nil }
        let letters = left.symbols.union(right.symbols)
        guard letters.count == 1, let x = letters.first, wanted.symbols == [x], !(left - right).containsTrig, !wanted.containsTrig else { return nil }
        if case .symbol = wanted { return nil }
        // (x = 3 by itself is only a value to put in, which is another rule's.)
        if case .symbol = left, right.symbols.isEmpty { return nil }
        let equation = Problem(kind: .solve([Equation(left: left, right: right)], unknowns: [x]), text: text, usesDecimals: text.contains("."))
        guard let solution = Engine.solve(equation, angles: .degrees), !solution.answers.isEmpty, solution.answers.count <= 3 else { return nil }
        let roots = solution.answers.compactMap(\.parts.last)
        guard roots.allSatisfy({ $0.symbols.isEmpty && $0 != .symbol(x) }) else { return nil }
        let values = roots.map { Simplify.run(wanted.substituting(x, with: $0)) }
        // (Two values of x can make two answers, or one: x² = 9 and x² + 1.)
        var distinct: [(root: Expr, value: Expr)] = []
        for (root, value) in zip(roots, values) {
            guard let double = value.evaluate(), double.isFinite else { return nil }
            if !distinct.contains(where: { abs(($0.value.evaluate() ?? .nan) - double) < 1e-9 }) { distinct.append((root, value)) }
        }
        var problem = Problem(kind: .worded(question: input, answers: distinct.map { MathLine($0.value) }), text: input, usesDecimals: equation.usesDecimals)
        problem.lead = solution.steps + [Step("Put \(distinct.map { "\(x) = " + Format.text($0.root) }.joined(separator: " and ")) in", "", distinct.map { MathLine(wanted, wanted.substituting(x, with: $0.root), $0.value) })]
        if distinct.count == 1, let value = distinct.first?.value, let double = value.evaluate(), value.number?.isExact != false, value.number?.rational?.isInteger != true { problem.approximation = "≈ " + Format.decimal(double) }
        return problem
    }
}
