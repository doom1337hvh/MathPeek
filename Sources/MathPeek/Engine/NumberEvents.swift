import Foundation

/// What's said about a whole number, "an even number", "a multiple of 3", "greater than 2 and less than 5", "not a 6", as a test it passes or fails.
/// Every word of the phrase has to be understood: nil otherwise.
enum NumberEvents {
    struct Event {
        var words: String
        var holds: (Int) -> Bool
    }

    /// `among`: the numbers there are. Where "between 3 and 8" could mean two things that differ among them, there's no answer.
    static func read(_ phrase: String, among: [Int]) -> Event? {
        var text = Words.numbered(phrase.lowercased()).replacingOccurrences(of: #"[.,;:?!]+$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        text = text.replacingOccurrences(of: #"\bone\b"#, with: "1", options: .regularExpression).replacingOccurrences(of: #"\bsixes\b"#, with: "6", options: .regularExpression)
        guard !text.isEmpty, text.count < 160 else { return nil }
        var reader = Reader(rest: text[...], among: among)
        guard let holds = reader.either(), reader.isDone else { return nil }
        return Event(words: text, holds: holds)
    }

    static func isPrime(_ n: Int) -> Bool { n > 1 && !(2..<max(n, 2)).prefix(while: { $0 * $0 <= n }).contains { n % $0 == 0 } }
    static func isSquare(_ n: Int) -> Bool { n > 0 && Rational.exactRoot(n, 2) != nil }
    static func isCube(_ n: Int) -> Bool { n > 0 && Rational.exactRoot(n, 3) != nil }
    static func isTriangular(_ n: Int) -> Bool { n > 0 && Rational.exactRoot(8 * n + 1, 2) != nil }

    private struct Reader {
        var rest: Substring
        let among: [Int]

        var isDone: Bool { rest.allSatisfy { " .".contains($0) } }

        private mutating func take(_ pattern: String) -> [String]? {
            let text = String(rest)
            guard let regex = Patterns.expression(pattern: "^ ?(?:\(pattern))(?![\\w])", options: []),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let range = Range(match.range, in: text) else { return nil }
            rest = text[range.upperBound...]
            return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }

        /// "A or B", "either A or B"
        mutating func either() -> ((Int) -> Bool)? {
            _ = take("either")
            guard var so = both() else { return nil }
            while take(",? ?or|,(?=[^.;]* or )") != nil {
                guard let next = both() else { return nil }
                let before = so
                so = { before($0) || next($0) }
            }
            return so
        }

        /// "A and B", "A but not B"
        private mutating func both() -> ((Int) -> Bool)? {
            guard var so = one() else { return nil }
            while take(",? ?(?:and(?: also)?|but(?: also)?|that is(?: also)?)") != nil {
                guard let next = one() else { return nil }
                let before = so
                so = { before($0) && next($0) }
            }
            return so
        }

        private mutating func one() -> ((Int) -> Bool)? {
            while take("(?:a|an|the|is|are|it|it's|that|which)(?= )") != nil {}
            if take("not(?: (?:a|an))?|isn't(?: (?:a|an))?") != nil { guard let inside = one() else { return nil }; return { !inside($0) } }
            if take("neither") != nil {
                guard let first = one(), take("nor(?: (?:a|an))?") != nil, let second = one() else { return nil }
                return { !first($0) && !second($0) }
            }
            _ = take("(?:number|numbers|score|value|total|integer|integers|whole number)(?: (?:that is|that are|which is|of|that's))?(?= )")
            if take("not(?: (?:a|an))?") != nil { guard let inside = one() else { return nil }; return { !inside($0) } }
            // Comparisons.
            let n = #"(\d+)"#
            if let m = take("(?:greater|more|higher|larger|bigger|less|fewer|lower|smaller) than or equal to \(n)") { let k = Int(m[1])!; return m[0].contains("less") || m[0].contains("fewer") || m[0].contains("lower") || m[0].contains("smaller") ? { $0 <= k } : { $0 >= k } }
            if let m = take("(?:greater than|more than|higher than|larger than|bigger than|over|above|>) ?\(n)") { let k = Int(m[1])!; return { $0 > k } }
            if let m = take("(?:less than|fewer than|lower than|smaller than|under|below|<) ?\(n)") { let k = Int(m[1])!; return { $0 < k } }
            if let m = take("(?:at least|no less than|not less than|no fewer than|≥) ?\(n)") { let k = Int(m[1])!; return { $0 >= k } }
            if let m = take("(?:at most|no more than|not more than|no greater than|up to|≤) ?\(n)") { let k = Int(m[1])!; return { $0 <= k } }
            if let m = take("\(n) or (?:more|higher|greater|above|over|bigger|larger)") { let k = Int(m[1])!; return { $0 >= k } }
            if let m = take("\(n) or (?:less|lower|fewer|below|under|smaller)") { let k = Int(m[1])!; return { $0 <= k } }
            if let m = take("(?:from|between) \(n) (?:and|to) \(n)(,? inclusive| \\(inclusive\\))?") {
                guard let a = Int(m[1]), let b = Int(m[2]), a < b else { return nil }
                if !m[3].isEmpty || m[0].contains("from") { return { $0 >= a && $0 <= b } }
                // With the ends or without: only where neither end is there.
                return among.contains(a) || among.contains(b) ? nil : { $0 > a && $0 < b }
            }
            if let m = take("(?:(?:a|an) )?(?:common )?(multiple|factor)s? of (?:both )?\(n)(?: and(?: of)?(?: (?:a|an) (?:multiple|factor) of)? \(n))?") {
                let isMultiple = m[1] == "multiple"
                let of = [m[2], m[3]].compactMap { Int($0) }.filter { $0 > 0 }
                guard !of.isEmpty else { return nil }
                // "A multiple of 3 or 5" is a multiple of either, not a multiple of 3 or the number 5.
                if m[3].isEmpty, let next = take("or(?: of)? \(n)(?! or)"), let other = Int(next[1]), other > 0 { return { k in k > 0 && (isMultiple ? k % of[0] == 0 || k % other == 0 : of[0] % k == 0 || other % k == 0) } }
                return { k in k > 0 && of.allSatisfy { isMultiple ? k % $0 == 0 : $0 % k == 0 } }
            }
            if let m = take("(?:divisible by|in the) \(n)(?: times table)?") { guard let k = Int(m[1]), k > 0 else { return nil }; return { $0 % k == 0 } }
            // Kinds of number, one or two of them: "an odd prime number".
            var kinds: [(Int) -> Bool] = []
            while let m = take("(even|odd|prime|square|cube|triangular|triangle|\(n)[- ]digit|(?:1|single)[- ]digit)(?: and(?= (?:even|odd|prime|square|cube)))?") {
                switch m[1] {
                case "even": kinds.append { $0 % 2 == 0 }
                case "odd": kinds.append { $0 % 2 != 0 }
                case "prime": kinds.append(NumberEvents.isPrime)
                case "square": kinds.append(NumberEvents.isSquare)
                case "cube": kinds.append(NumberEvents.isCube)
                case "triangular", "triangle": kinds.append(NumberEvents.isTriangular)
                default:
                    let digits = m[1].hasPrefix("single") ? 1 : Int(m[1].prefix(while: \.isNumber)) ?? 0
                    guard digits >= 1 else { return nil }
                    kinds.append { String($0).count == digits }
                }
            }
            if !kinds.isEmpty {
                _ = take("(?:number|numbers|score|value|total|integer|integers)")
                let all = kinds
                return { k in all.allSatisfy { $0(k) } }
            }
            // One number: "a 6", "exactly 7", "equal to 4", "6s".
            if let m = take("(?:exactly |equal to |number )?\(n)(?:'?s)?") { let k = Int(m[1])!; return { $0 == k } }
            return nil
        }
    }
}
