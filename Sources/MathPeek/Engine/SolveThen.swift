import Foundation

/// What maths worked out as it stands leaves out of a question. "Solve x² − 2x − 8 = 0. Find the sum of the solutions" isn't answered by the solutions.
enum SolveThen {
    private static func letters(_ equation: Equation) -> Set<String> { equation.left.symbols.union(equation.right.symbols) }

    /// Whether the words ask for something that maths worked out as it stands isn't: the sum of the solutions, the value of x² + 1 once x is known, the
    /// solution that's over nought, what comes after "hence". Every place that asks for something has to be asking for what the solution gives.
    static func leavesOut(_ words: String, _ solution: Solution) -> Bool {
        let text = words.lowercased().replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "\n", with: " ⏎ ")
            // ("Give your answe", cut off at the edge of what was looked at, is only how the answer's to be written.)
            .replacingOccurrences(of: #"\b(?:give|write|leave|round) (?:your|you|yo)(?: (?:final )?a?n?s?w?e?r?s?)?(?= ⏎|\s*$)"#, with: " ", options: .regularExpression)
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        switch solution.problem.kind {
        case .solve(let equations, let unknowns):
            let names = Set(unknowns).union(equations.reduce(into: Set<String>()) { $0.formUnion(letters($1)) })
            if asks(in: text).contains(where: { !isAnswered($0, names) }) { return true }
            guard solution.answers.count > 1 else { return false }
            // ("where x is prime", "where x > 0", with a solution that doesn't fit it.)
            if has(#"\b[a-z] (?:is|must be) (?:an? |the |also )*(?:even|odd|prime|square|cube|multiple|factor|divisible|less|greater|more|at least|at most|between|not)\b"#) { return true }
            let isWhole = has(#"\b[a-z] is (?:a |an )?(?:positive |negative )?(?:integer|whole)"#), isPositive = has(#"\b[a-z] is (?:a |an )?positive"#), isNegative = has(#"\b[a-z] is (?:a |an )?negative"#)
            if solution.answers.contains(where: { line in
                guard let last = line.parts.last, let size = last.evaluate() else { return isWhole || isPositive || isNegative }
                return (isWhole && last.number?.integer == nil) || (isPositive && size <= 0) || (isNegative && size >= 0)
            }) { return true }
            guard equations.count == 1, let regex = Patterns.expression(pattern: #"\b(?:where|given(?: that)?|for|and|if|when|such that),? ([a-z]) ?([<>]) ?(−?\d+)(?![\d.a-z]| ?[<>≤≥+−])"#),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let name = Range(match.range(at: 1), in: text), let sign = Range(match.range(at: 2), in: text), let end = Range(match.range(at: 3), in: text),
                  let limit = Double(text[end].replacingOccurrences(of: "−", with: "-")) else { return false }
            return solution.answers.contains { line in
                guard line.parts.count >= 2, case .symbol(let letter) = line.parts[0], letter == text[name], let size = line.parts[line.parts.count - 1].evaluate() else { return false }
                return text[sign] == "<" ? size >= limit : size <= limit
            }
        case .factorise, .simplify, .expand:
            // (Another sum to do beside it, "Work out 3a × 2a", is its own question. "Hence", or words after the asking, go on from this one.)
            return has(#"\b(?:factori[sz]e|expand|simplify|multiply|write|express|show|solve|find)\b.*\bhence\b(?!,? or otherwise)"#) || asks(in: text).contains { $0.range(of: #"^(?:(?:the|its|a|an|all|both|possible|two|down|of|for|which) )*(?:values?|coefficients?|constant|numbers?|largest|smallest|solutions?|roots?|integers?|minimum|maximum|terms?)\b(?! of −?(?:\d|\()[^a-z]*$)"#, options: .regularExpression) != nil }
                || has(#"\b(?:use (?:it|this|your answer) to|and (?:then )?solve|then solve)\b"#)
        case .sequence: return has(#"nth term\b.*\b(?:find|work out|calculate|write down|which|how many|hence|is \d+)\b"#)
        default: return false
        }
    }

    /// What comes after each word that asks for something, up to the next one or the end of the sentence.
    private static func asks(in text: String) -> [String] {
        let verb = #"\b(?:find|work out|calculate|determine|write down|write|state|list|give|what (?:is|are)|which|how many|show that|prove that|hence|use)\b"#
        guard let regex = Patterns.expression(pattern: "\(verb),?\\s*(.*?)(?=\(verb)|[.?](?=\\s|$)|;|$)") else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range(at: 1), in: text).map { text[$0].trimmingCharacters(in: CharacterSet(charactersIn: " ,:⏎")) } }
    }

    /// Whether an equation's solutions are what's asked for: "the value of x", "both solutions", "x and y", or how to write them.
    private static func isAnswered(_ ask: String, _ names: Set<String>) -> Bool {
        let letter = "[\(names.filter { $0.count == 1 }.sorted().joined())\(names.isEmpty ? "x" : "")]"
        let list = "\(letter)(?:(?:,? and| or|,) (?:the value of )?\(letter))*(?! ?[+−×/^²³*(]|[a-z\\d])"
        let first = "(?:(?:the|all|both|each|exact|possible|two|three|real|correct|approximate|algebraically|to|and|then|also|full|complete|of|this|these|your|simultaneous|or|otherwise|it) )*"
        return ask.isEmpty || ask.range(of: "^\(first)(?:$|\(list)|(?:values?|solutions?|roots?|answers?|pairs? of values|solution set)(?:$|[,;:⏎]| (?!of|for|to|in|that|which|where)| (?:of|for|to|in) (?!the (?:sum|product)|\(letter)|[−(\\d])|(?: (?:of|for|to|in))? \(list))|(?:working|method|algebra|the quadratic formula|quadratic formula|a reason|reasons|factorisation|factorising|a calculator|calculator|figures|equations?|graphs?|formula|substitution|elimination|completing)\\b)", options: .regularExpression) != nil
    }
}
