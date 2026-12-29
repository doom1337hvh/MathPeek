import Foundation

/// A line of science working on its own: "Mr of H₂SO₄ = (2 × 1) + 32 + (4 × 16) =", "P = I²R = 5² × 8 =",
/// "36 = I × 12". The name in front, however it's written, and the formula it comes from are left as they are,
/// and what's worked out is the sum in numbers at the end of the line.
enum ScienceLines {
    static func problem(_ input: String) -> Problem? {
        let lines = input.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.count == 1, let whole = lines.first, whole.count <= 160, whole.contains("="), whole.contains(where: \.isNumber) else { return nil }
        let line = whole.replacingOccurrences(of: #"\s*(?:\(\d\)|[\[(]\d{1,2} marks?[\])])\s*$|^\s*\(?[a-h]\)\s+"#, with: "", options: .regularExpression)
        // (Compared, listed or explained: not a line of working.)
        guard !line.contains(where: { "<>≤≥;?:→∝".contains($0) }) || line.hasSuffix("?"), line.range(of: #"[,.](?:\s|$)"#, options: .regularExpression) == nil else { return nil }
        return named(line) ?? unknown(line)
    }

    // MARK: A name, and a sum in numbers

    private static func named(_ line: String) -> Problem? {
        var sides = line.components(separatedBy: "=").map { $0.trimmingCharacters(in: .whitespaces) }
        var isOpen = false
        if let last = sides.last, last.isEmpty || last == "?" || last.range(of: #"^(?:_+|\.{2,}|…+)$"#, options: .regularExpression) != nil { sides.removeLast(); isOpen = true }
        guard sides.count >= 1, !sides.contains("") else { return nil }
        // "4.5 mol of electrons × 96500 =": nothing named, and words in the sum.
        if sides.count == 1 { return isOpen ? counted(sides[0]) : nil }
        // ("f = 1/T = 1/0.02": with its formula between, a letter by itself is a name too.)
        guard isName(sides[0]) || (sides.count >= 3 && sides[0].count == 1 && sides[0].first!.isLetter && sides[1].contains(where: \.isLetter)) else { return nil }
        // From the back: an answer already written, then the sum, then only formulas in letters.
        var place = sides.count - 1, written: (value: Double, text: String)?
        if !isOpen, place >= 2, let answer = Quantities.amount(sides[place]), sum(sides[place - 1]) != nil { written = (answer.value, answer.text); if answer.measure != nil { return nil }; place -= 1 }
        guard place >= 1, let value = sum(sides[place]) else { return nil }
        guard sides[1..<place].allSatisfy({ $0.contains(where: \.isLetter) && $0.range(of: #"^[^=]*[A-Za-zθλρωμΔ][^=]*$"#, options: .regularExpression) != nil && $0.range(of: #"\d{2}|\d\.\d"#, options: .regularExpression) == nil }) else { return nil }
        // A fraction by itself is an answer, not a sum: "P(A) = 3/10". ("Moles = 12 / 24" is set out as a division.)
        if !isOpen, written == nil, sides[place].range(of: #"^\d+/\d+$"#, options: .regularExpression) != nil { return nil }
        // (With π or a root, or where a fraction's as good, it's exact first.)
        let isExact = line.contains("π") || line.contains("√") || line.range(of: #"(?i)\b(?:gradient|probability|fraction|slope|ratio)\b"#, options: .regularExpression) != nil
        var problem = Problem(kind: .evaluate(value), text: line, usesDecimals: !isExact || line.range(of: #"\d\.\d"#, options: .regularExpression) != nil)
        if let written { problem.writtenAnswer = .number(.real(written.value)); problem.writtenText = written.text }
        return problem
    }

    /// Whether the front of a line is what something's called: "Mr of H₂SO₄", "Energy (J)", "n(HCl)", "[H⁺]", "F₁", "90 km/h".
    private static func isName(_ text: String) -> Bool {
        guard text.count <= 60 else { return false }
        if let amount = Quantities.amount(text) { return amount.measure != nil }
        guard let first = text.first, first.isLetter || "%[Δ".contains(first) else { return false }
        // A letter with a power or a trig ratio is something still to be found, and a sum of letters isn't a name.
        guard text.range(of: #"(?i)^(?:a?(?:sin|cos|tan)|sec|cosec|cot|ln|log|lim|dy|d²y|√|∫|∑)|[²³^√×÷*<>∫|]|\s[-+−]\s"#, options: .regularExpression) == nil else { return false }
        // (A single letter alone is an equation the engine reads already.)
        if text.count == 1 { return "θλρω".contains(text) || "PEFVQWMI".contains(text) }
        // f(3), P(A), y(2): only a chemical formula in the bracket makes it a name.
        if let bracket = text.range(of: #"^[A-Za-z]{1,2} ?\([^()]*(?:\([^()]*\)[₀-₉0-9]*)?\)$"#, options: .regularExpression) { return bracket.upperBound == text.endIndex && text.range(of: #"\((?:(?:[A-Z][a-z]?[₀-₉0-9]*|\([A-Za-z₀-₉0-9]+\)[₀-₉0-9]*){2,}|[A-Z][a-z]|[A-Z][a-z]?[₂₃])[⁺⁻²³]*\)$"#, options: .regularExpression) != nil }
        if text.hasPrefix("[") { return text.range(of: #"^\[[A-Z][A-Za-z₀-₉0-9]*[⁺⁻+\-²³]*\]$"#, options: .regularExpression) != nil }
        if text.range(of: #"^[A-Za-zθλρωΔ][A-Za-z]{0,2}[₀-₉ₐ-ₜₖₚₛ]+$"#, options: .regularExpression) != nil { return true }
        // Words: at least one of three letters or more, or a known short name with what it's of.
        guard text.range(of: #"^[A-Za-z%ΔθλρΩ₀-₉⁺⁻0-9()\[\]/ .,'-]+$"#, options: .regularExpression) != nil else { return false }
        let words = text.split(separator: " ")
        return words.contains { $0.filter(\.isLetter).count >= 3 } || ["Mr", "Ar", "Ek", "Ep", "Ee", "KE", "PE", "Rf", "%"].contains(String(words[0]))
    }

    /// A sum in numbers alone, with something in it to work out.
    private static func sum(_ text: String) -> Expr? {
        guard !text.contains(where: { $0.isLetter && !"xXπ".contains($0) }), text.contains(where: \.isNumber),
              text.range(of: #"[\d)²³½¼¾%]\s*[×*xX·÷/+]\s*[\d(√½¼¾.]|\d\s*[-−–]\s*[\d(]|[\d)][²³⁻⁰¹⁴⁵⁶⁷⁸⁹^]|√|\)\s*\("#, options: .regularExpression) != nil,
              let expr = Parser.expression(text.replacingOccurrences(of: "{", with: "(").replacingOccurrences(of: "}", with: ")")), expr.symbols.isEmpty, expr.evaluate()?.isFinite == true else { return nil }
        return expr
    }

    /// "4.5 mol of electrons × 96500 =": what each amount is of doesn't change the sum.
    private static func counted(_ text: String) -> Problem? {
        guard text.range(of: #"^\d[\d.]* ?(?:mol|g|kg|cm³|dm³) of [a-z]+ ?[×÷/*]"#, options: .regularExpression) != nil else { return nil }
        let plain = text.replacingOccurrences(of: #"(?<=\d) ?(?:mol|g|kg|cm³|dm³) of (?:[a-z]+ ?){1,3}(?=[×÷/*])"#, with: " ", options: .regularExpression)
        return sum(plain).map { Problem(kind: .evaluate($0), text: text, usesDecimals: true) }
    }

    // MARK: Numbers, and one letter to find

    /// "36 = I × 12", "9 = 0.5 × 200 × e²", "42000 = 0.5 × 4200 × ΔT", "20² − 0² = 2 × a × 50": the letters and noughts of science that the
    /// ordinary reader takes for something else.
    private static func unknown(_ line: String) -> Problem? {
        guard line.components(separatedBy: "=").count == 2, line.range(of: #"(?<![A-Za-z])(?:I|e|Δ[A-Za-zθ]|[A-Za-zθλ][₀-₉])(?![A-Za-z])|(?<![\d.])0²"#, options: .regularExpression) != nil,
              line.range(of: #"×|÷|/|\*"#, options: .regularExpression) != nil else { return nil }
        let names = ScienceReading.matches(#"(Δ?[A-Za-zθλ][₀-₉]?)"#, line).map { $0[1] }.filter { $0 != "x" || !line.contains("×") && false }
        guard Set(names).count == 1, let name = names.first, line.range(of: #"[A-Za-z]{2}"#, options: .regularExpression) == nil || name.count > 1, !["x", "y", "z"].contains(name) else { return nil }
        let plain = line.replacingOccurrences(of: name, with: "w").components(separatedBy: "=")
        guard let left = Parser.expression(plain[0]), let right = Parser.expression(plain[1]), left.symbols.union(right.symbols) == ["w"] else { return nil }
        // (Something with a letter and nothing multiplying it is left to the ordinary way.)
        var problem = Problem(kind: .solve([Equation(left: left.substituting("w", with: .symbol(name)), right: right.substituting("w", with: .symbol(name)))], unknowns: [name]), text: line, usesDecimals: true)
        guard let solution = Engine.solve(problem, angles: .degrees), !solution.answers.isEmpty else { return nil }
        let numbers = solution.answers.compactMap { $0.parts.last?.evaluate() }
        if numbers.count == 2, solution.answers.count == 2, abs(numbers[0] + numbers[1]) < 1e-9 * max(1, abs(numbers[0])) {
            problem.kind = .worded(question: line, answers: [MathLine(.symbol(name), Science.plain(abs(numbers[0])))])
            problem.lead = solution.steps + [Step("Take the positive root", "\(name) is a size here, so it's the positive one.")]
        } else if numbers.count != 1 { return nil }
        return problem
    }
}
