import Foundation

/// Whole lines that are sums but not of the plain kind: percentages added up, a number to find in a gap ("8 + □ = 15"),
/// and the same amount written several ways ("6 × 15 = 6 × 10 + 6 × 5 =").
enum SumLines {
    static func problem(_ line: String) -> Problem? {
        guard line.contains(where: { "%=°÷/℃".contains($0) }) else { return nil }
        if line.contains("remainder") || line.contains("="), let found = remainder(line) { return found }
        guard line.contains(where: { "%=°℃".contains($0) }) else { return nil }
        let sum = bare(line)
        if line.contains("°") || line.contains("℃"), var found = degrees(sum) {
            found.text = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return found
        }
        if line.contains("%"), var found = percentages(sum) {
            found.text = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return found
        }
        if line.contains("="), var found = gap(sum) ?? equalSides(sum) {
            found.text = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return found
        }
        return nil
    }

    private static func isFound(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Percentages

    /// "100% − 35%" is 65%: percentages of the same thing are added and taken away as they stand. (A percentage after a
    /// plain number, "50 + 10%", is that much of the number.) "18/60 × 100%" is 30%.
    private static func percentages(_ line: String) -> Problem? {
        let sides = line.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard sides.count <= 2 else { return nil }
        let left = sides[0]
        var written: String?
        if sides.count == 2, !sides[1].isEmpty, sides[1] != "?" {
            guard isFound(#"^[-−]?\d+(?:\.\d+)?\s?%\.?$"#, sides[1]) else { return nil }
            written = sides[1].trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        }
        let number = #"(?:\d+(?:\.\d+)?(?: ?[½⅓⅔¼¾])?|[½⅓⅔¼¾])\s?%"#
        let sum: String
        if isFound(#"^[(\s]*[-−–]?\s*\#(number)(?:[)\s]*[+\-−–][(\s]*\#(number))+[)\s]*$"#, left) {
            sum = left.replacingOccurrences(of: "%", with: "")
        } else if let times = left.range(of: #"\s*[×xX*·]\s*100\s?%$"#, options: .regularExpression), !left[..<times.lowerBound].contains("%"),
                  !isFound(#"[A-Za-z£$€]|[+\-−–](?![^(]*\))"#, String(left[..<times.lowerBound])) {
            sum = left[..<times.lowerBound] + " × 100"
        } else { return nil }
        guard let expr = Parser.expression(sum), expr.symbols.isEmpty else { return nil }
        var problem = Problem(kind: .evaluate(expr), text: line.trimmingCharacters(in: .whitespacesAndNewlines), usesDecimals: true)
        problem.unit = .measure("%")
        if let written, let value = Parser.expression(written.replacingOccurrences(of: "%", with: "")) {
            problem.writtenAnswer = value
            problem.writtenText = written
        }
        return problem
    }

    // MARK: Degrees

    /// "180° − 2 × 48°" is an angle and "−4°C + 10°C" a temperature, so the answer is one too.
    private static func degrees(_ line: String) -> Problem? {
        let line = line.replacingOccurrences(of: "℃", with: "°C").replacingOccurrences(of: "–", with: "−")
        let sides = line.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard sides.count <= 2, let regex = Patterns.expression(pattern: #"(\d+(?:\.\d+)?)\s?°\s?([CF]?)(?![A-Za-z])"#) else { return nil }
        let left = sides[0], found = regex.matches(in: left, range: NSRange(left.startIndex..., in: left))
        let kinds = Set(found.compactMap { Range($0.range(at: 2), in: left).map { String(left[$0]) } })
        guard let kind = kinds.first, kinds.count == 1, isFound(#"[\dCF°)]\s*[+\-−×÷*/x]\s*[\d(−-]"#, left) else { return nil }
        // Doubling every angle doubles the answer if it's an angle, and leaves it alone if it's how many times one goes into another.
        func sum(_ size: String) -> Expr? {
            var text = left
            for match in found.reversed() {
                guard let whole = Range(match.range, in: text), let number = Range(match.range(at: 1), in: text) else { return nil }
                text.replaceSubrange(whole, with: size.isEmpty ? String(text[number]) : "(\(text[number])*\(size))")
            }
            guard !text.contains(where: { $0.isLetter && $0 != "x" }), !text.contains("°") else { return nil }
            return Parser.expression(text.replacingOccurrences(of: " x ", with: " × ")).flatMap { $0.symbols.isEmpty ? $0 : nil }
        }
        guard let expr = sum(""), let once = expr.evaluate(), let twice = sum("2")?.evaluate(), let thrice = sum("3")?.evaluate(),
              abs(twice - 2 * once) < 1e-9 * max(1, abs(once)), abs(thrice - 3 * once) < 1e-9 * max(1, abs(once)) else { return nil }
        var problem = Problem(kind: .evaluate(expr), text: line, usesDecimals: isFound(#"\d\.\d"#, left))
        problem.unit = .measure("°" + kind)
        if sides.count == 2, !sides[1].isEmpty, sides[1] != "?" {
            guard isFound(#"^[-−]?\d+(?:\.\d+)?\s?(?:°\s?[CF]?)?$"#, sides[1]), let written = Parser.expression(sides[1].filter { !"°CF ".contains($0) }) else { return nil }
            problem.writtenAnswer = written
            problem.writtenText = sides[1]
        }
        return problem
    }

    // MARK: Remainders

    /// "17 ÷ 5 = 3 r 2" with its answer to check, and "Work out 17 ÷ 5. Give your answer with a remainder."
    static func remainder(_ line: String) -> Problem? {
        guard let regex = Patterns.expression(pattern: #"^\W*(?:\(?[a-h]\)\s*|\d{1,2}[.)]\s+)?(?:(?:work out|calculate|find|what is)\s+)?(\d{1,9}) ?[÷/] ?(\d{1,6})(?: ?= ?(\d{1,9}) ?(?:r|rem\.?|remainder) ?(\d{1,6})\W*$|[ .,?]+(?:\(?(?:give|write|leave|state|show|find)\b[^.\d]*\b)?(?:with a |the |as a )?remainder[^.\d]*\)?\W*(?:[\[(]\d(?: marks?)?[\])])?$)"#, options: .caseInsensitive),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { return nil }
        func number(_ place: Int) -> Int? { Range(match.range(at: place), in: line).flatMap { Int(line[$0]) } }
        guard let whole = number(1), let by = number(2), by > 1 else { return nil }
        let times = whole / by, left = whole % by
        let answer = left == 0 ? "\(times)" : "\(times) remainder \(left)"
        var problem = Problem(kind: .worded(question: "\(whole) ÷ \(by)", answers: [MathLine(.symbol(answer))]), text: line.trimmingCharacters(in: .whitespacesAndNewlines), usesDecimals: false)
        problem.lead = [Step("Find how many \(by)s fit into \(whole)", "\(times) of them make \(times * by), and one more would be too many.").hinted(nil, "Count up in \(by)s until one more would be too many."),
                        Step("Find what's left over", left == 0 ? "Nothing is left over." : "\(whole) − \(times * by) = \(left)").hinted(nil, "Take what those come to away from \(whole).")]
        if left > 0 { problem.approximation = "≈ " + Format.decimal(Double(whole) / Double(by)) }
        if let written = number(3), let over = number(4) {
            problem.note = written == times && over == left ? "It says = \(written) remainder \(over): that's right." : "It says = \(written) remainder \(over), but the answer is \(answer)."
        }
        return problem
    }

    // MARK: Numbers by themselves

    /// 0⁰, which has no value agreed on.
    static func hasNoughtToNought(_ expr: Expr) -> Bool {
        switch expr {
        case .power(let base, let index): (Simplify.run(base).isZero && Simplify.run(index).isZero) || hasNoughtToNought(base)
        case .add(let parts), .multiply(let parts): parts.contains(where: hasNoughtToNought)
        case .function(_, let inside): hasNoughtToNought(inside)
        default: false
        }
    }

    /// "6.02 × 10²³" with nothing to do to it: written out in full, which is all there is to work out.
    static func writtenOut(_ expr: Expr) -> (digits: String, places: Int)? {
        guard case .multiply(let factors) = expr, factors.count == 2, let front = factors[0].number?.double, case .power(let base, let index) = factors[1], base == .integer(10),
              let places = index.number?.integer, (15...30).contains(places), front >= 1, front < 10 else { return nil }
        let written = Format.decimal(front).split(separator: ".")
        let after = written.count > 1 ? String(written[1]) : ""
        guard after.count <= places else { return nil }
        return (written[0] + after + String(repeating: "0", count: places - after.count), places)
    }

    // MARK: A number to find

    private static let gaps = #"[?□▢☐◻⬜]|_{2,}"#

    /// Whether a line has a gap for a number inside its sum: "8 + □ = 15", "3/5 = ?/20". (Not "8 + 7 = ?", where it's the answer that goes there.)
    static func hasGap(_ line: String) -> Bool {
        guard line.contains("="), line.contains(where: { "?□▢☐◻⬜_".contains($0) }) else { return false }
        let line = line.replacingOccurrences(of: " x ", with: " × ")
        return isFound(#"(?:^|[=+\-−–×÷*/:(√]|[.?]\s|\d% of|\d/\d+ of)\s*(?:\#(gaps))\s*[+\-−–×÷*/:)=%]|[+\-−–×÷*/:(]\s*(?:\#(gaps))\s*(?:$|[=).])"#, line)
    }

    /// The line without its question's number and marks, or the words that ask for it to be worked out or for what goes in the gap.
    private static func bare(_ whole: String) -> String {
        var line = whole
        // "Fill in the missing number.", "What number goes in the box?" (Not where there's something more the number has to be.)
        if let asked = line.range(of: #"^[^\d□▢☐◻⬜_=+×÷√]*\b(?:missing|gap|box|blank|complete|fill|correct|true)\b[^\d□▢☐◻⬜_=+×÷√]*[:.?]\s+(?=[-−\d(□▢☐◻⬜_√?])"#, options: [.regularExpression, .caseInsensitive]),
           !isFound(#"\b(?:greatest|largest|biggest|highest|smallest|least|lowest|prime|integer|whole|even|odd|square|cube|multiple|factor|digits?|estimate|round|sign|symbol|negative|same)\b"#, String(line[asked])) { line.removeSubrange(asked) }
        return line.replacingOccurrences(of: #"^\s*(?:Q?\d{1,2}[.)]|\(?[a-h]\)|\((?:i{1,3}|iv|v)\)|\d{1,2}(?=\s+[A-Z][a-z]))\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^\s*(?:please )?(?:work out|calculate|evaluate|find|what is|what's)(?: the value of)?\s*:?\s+(?=[-−–\d(√?□▢☐◻⬜_½¼¾⅓⅔])"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"^\s*(?:(?:find|work out|fill in|write in|write down|complete|what is|what's)(?: the)? )?(?:(?:missing (?:numbers?|values?)|gap|box|blank|number)(?: that goes)?(?: in(?: the)?(?: (?:gap|box|sum|calculation))?)?|calculation|sum|this|complete)\s*[:.?]?\s*(?=[\d(?□▢☐◻⬜_£√-])"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s*(?:[\[(]\s*\d{1,2}(?:\s*marks?)?\s*[\])])\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"(?<=[\d%)])\s*[.?]\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func gap(_ line: String) -> Problem? {
        guard hasGap(line) else { return nil }
        let text = line
        // (With a line for the number, "____", and a dot after it.)
        guard let regex = Patterns.expression(pattern: gaps) else { return nil }
        let found = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        guard found.count == 1, let place = Range(found[0].range, in: text),
              isFound(#"^(?:[\d\s.,+\-−–×÷*/·:()=%²³√?□▢☐◻⬜_½¼¾⅓⅔]|(?<=[\d_%?□▢☐◻⬜½¼¾⅓⅔]) of (?=[\d(_?□▢☐◻⬜])| x )+$"#, text),
              text.filter({ $0 == "=" }).count == 1, !isFound(#"[\d.]\s*(?:\#(gaps))|(?:\#(gaps))\s*[\d.]"#, text) else { return nil }
        // (Any letter would do to work with: what's shown is the box.)
        var sum = text.replacingCharacters(in: place, with: "(n)").replacingOccurrences(of: " x ", with: " × ")
        // 3 : 5 = □ : 20 is 3/5 = □/20.
        if sum.contains(":") {
            let part = #"\s*(\d+(?:\.\d+)?|\(n\))\s*"#
            guard isFound("^" + part + ":" + part + "=" + part + ":" + part + "$", sum) else { return nil }
            sum = sum.replacingOccurrences(of: ":", with: "/")
        }
        let sides = sum.split(separator: "=", omittingEmptySubsequences: false).map(String.init)
        guard sides.count == 2, sides.filter({ $0.contains(":") }).count != 1, let left = Parser.expression(sides[0]), let right = Parser.expression(sides[1]), left.symbols.union(right.symbols) == ["n"] else { return nil }
        let box = Expr.symbol("□")
        let equation = Equation(left: left.substituting("n", with: box), right: right.substituting("n", with: box))
        var problem = Problem(kind: .solve([equation], unknowns: ["□"]), text: line.trimmingCharacters(in: .whitespacesAndNewlines), usesDecimals: isFound(#"\d\.\d"#, text))
        problem.lead = [Step("Find the number in the gap", "Whatever goes in the gap has to make both sides equal. Work back to it by doing the opposite.")]
        return problem
    }

    // MARK: The same amount several ways

    /// "24 × 5 = 12 × 10 =", "8² + 15² = 289 = 17²", "42 = 6 × 7". Only where every side comes to the same: in
    /// "2 + 3 = 5 × 4 = 20" each = means "and then", and there's no one sum to answer.
    private static func equalSides(_ line: String) -> Problem? {
        var sides = line.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }, isOpen = false
        if let last = sides.last, last.isEmpty || last == "?" { sides.removeLast(); isOpen = true }
        guard sides.count >= 2, sides.allSatisfy({ !$0.isEmpty && isFound(#"^[\d\s.,+\-−–×÷*/·()²³⁴^√π½¼¾]+$|^(?:[\d\s.,+\-−–×÷*/·()²³⁴^√π½¼¾]| x )+$"#, $0) }) else { return nil }
        func hasWork(_ side: String) -> Bool { isFound(#"[\d)²³π]\s*[+\-−–×÷*·]\s*[\d(√π]|\d x \d|[²³⁴^√]"#, side) }
        // (With a sum on the left and one answer it's checked as usual.)
        guard sides.count > 2 || isOpen || !hasWork(sides[0]), let sum = sides.first(where: hasWork), let expr = Parser.expression(sum), let value = expr.evaluate() else { return nil }
        let values = sides.map { Parser.expression($0).flatMap { $0.symbols.isEmpty ? $0.evaluate() : nil } }
        guard values.allSatisfy({ $0.map { abs($0 - value) < 1e-9 * max(1, abs(value)) } ?? false }) else { return nil }
        var problem = Problem(kind: .evaluate(expr), text: line.trimmingCharacters(in: .whitespacesAndNewlines), usesDecimals: isFound(#"\d\.\d"#, line))
        if let plain = sides.first(where: { !hasWork($0) }) { problem.writtenAnswer = Parser.expression(plain) }
        return problem
    }
}
