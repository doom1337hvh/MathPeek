import Foundation

/// Inequalities asked for in words that aren't straight lines or quadratics: "Solve |2x + 1| ≥ 7", "Find the least integer n for which 1.05ⁿ > 2".
enum PureRanges {
    private typealias Q = PureQuestion

    static func solve(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count <= 2 else { return nil }
        var ask = q.ask, inSets = false
        // "0.7ⁿ < 0.05. Find the smallest value of n."
        if q.sentences.count == 2, ask.range(of: "[<>≤≥=]", options: .regularExpression) == nil { ask += " for which " + q.given[0] } else if q.sentences.count == 2 { return nil }
        guard ask.range(of: "[<>≤≥]", options: .regularExpression) != nil else { return nil }
        if let range = ask.range(of: #",? ?(?:(?:giving|give|write|writing|expressing|express) (?:your |the )?(?:answer|solution)s? )?(?:in|using) set notation"#, options: [.regularExpression, .caseInsensitive]) { ask.removeSubrange(range); inSets = true }
        let find = #"(?:solve|find|work out|determine|state|write down|calculate)"#, that = #"(?:for which|such that|that satisf(?:y|ies)|which satisf(?:y|ies)|satisfying|so that|where|if|to)"#
        var text = "", end: String?, name: String?
        if let m = Q.whole(find + #" (?:the )?(least|smallest|minimum|lowest|greatest|largest|maximum|highest|biggest) (?:possible )?(?:(positive |whole |natural )?(?:integer|number)(?: value)?|value)(?: of)?(?: the integer)?(?: ([a-zA-Z]))?,? "# + that + " (.+)", ask) {
            // (The least value of x with x > 2 isn't there: it has to be a whole number.)
            guard ask.range(of: "integer|whole number|natural number", options: [.regularExpression, .caseInsensitive]) != nil || q.whole.contains(m[3]) || m[3] == "n" else { return nil }
            (end, name, text) = (["least", "smallest", "minimum", "lowest"].contains(m[1].lowercased()) ? "least" : "greatest", m[3].isEmpty ? nil : m[3], m[4])
        } else if let m = Q.whole(find + #" (?:the )?(?:set of |range of |possible |complete )*(?:values?|solutions?)(?: set)?(?: of)?(?: (?:the )?(?:real )?(?:values? of )?([a-zA-Z]))?,? (?:"# + that + #" )?(?:the )?(?:inequality |inequalities )?(.+)"#, ask) {
            (name, text) = (m[1].isEmpty ? nil : m[1], m[2])
        } else if let m = Q.whole(#"(?:solve )?(?:the )?(?:inequality )?(.+?)(?: for ([a-z]))?"#, ask) { (text, name) = (m[1], m[2].isEmpty ? nil : m[2]) }
        // One sign: which of two would be meant is for the reader of straight lines.
        let signs = text.filter { "<>≤≥".contains($0) }
        guard signs.count == 1, let sign = signs.first, let split = text.firstIndex(of: sign),
              let left = q.exactMaths(String(text[..<split])), let right = q.exactMaths(String(text[text.index(after: split)...])) else { return nil }
        let letters = left.symbols.union(right.symbols)
        guard letters.count == 1, let x = letters.first, name == nil || name == x else { return nil }
        // Straight lines and quadratics have working of their own.
        if end == nil, !inSets, let plain = Polynomial(Simplify.expand(left - right), in: x), plain.degree <= 2, !ExactEquations.hasModulus(left, x), !ExactEquations.hasModulus(right, x) { return nil }
        guard var found = PureInequalities.solve([.init(left: left, relation: String(sign), right: right)], x) else { return nil }
        let question = "\(Format.text(Logs.shown(left))) \(sign) \(Format.text(Logs.shown(right)))"
        guard let end else {
            if found.lines.isEmpty { return Pure.told(question, [], found.steps, note: found.note) }
            // (Both ends of a stretch rounded is more than what rounds an answer can do.)
            if q.isRounded, found.lines.contains(where: { $0.parts.count != 2 }) { return nil }
            let lines = inSets ? [PureInequalities.inSetNotation(found.lines, x)] : found.lines
            return Pure.told(question, lines, found.steps, approximation: inSets ? nil : near(found, x))
        }
        // The whole number at the end of the one stretch that has such an end.
        guard found.stretches.count == 1, let stretch = found.stretches.first else { return nil }
        let bound = end == "least" ? stretch.from : stretch.to, isIn = end == "least" ? stretch.isFromIn : stretch.isToIn
        guard let bound, let edge = bound.evaluate(), abs(edge) < 1e9 else { return nil }
        let near = edge.rounded(), isWhole = abs(edge - near) < 1e-9
        let value = isWhole ? (isIn ? Int(near) : Int(near) + (end == "least" ? 1 : -1)) : Int(end == "least" ? edge.rounded(.up) : edge.rounded(.down))
        // (It has to fit, and be past the other end too.)
        func fits(_ n: Int) -> Bool {
            guard let l = left.evaluate([x: Double(n)]), let r = right.evaluate([x: Double(n)]) else { return false }
            return ["<": l < r, ">": l > r, "≤": l <= r + 1e-12 * abs(r), "≥": l >= r - 1e-12 * abs(r)][String(sign)]!
        }
        guard fits(value), !fits(value + (end == "least" ? -1 : 1)) else { return nil }
        // (A straight line is worked like an equation, with no numbers to try.)
        if letters.count == 1, let plain = Polynomial(Simplify.expand(left - right), in: x), plain.degree == 1, let worked = Inequalities.solve(question), worked.letter == x, worked.stretches.count == 1,
           let reached = end == "least" ? worked.stretches[0].low : worked.stretches[0].high, abs(reached.size - edge) < 1e-9, reached.isIn == isIn {
            found.steps = worked.steps
        }
        let last = Step("Take the \(end == "least" ? "first" : "last") whole number", isWhole ? "Is the end itself in it? With ≤ or ≥ it is, and with < or > it isn't." : "\(x) \(end == "least" ? ">" : "<") \(Format.decimal(edge)), so it's the whole number just \(end == "least" ? "above" : "below").", [MathLine(.symbol(x), .integer(value))])
        return Pure.told("the \(end) whole number with \(question)", [MathLine(.symbol(x), .integer(value))], found.steps + [last])
    }

    /// "x > 6.6438561898", for ends that don't come out neat.
    private static func near(_ found: PureInequalities.Answer, _ x: String) -> String? {
        let ends = found.stretches.flatMap { [$0.from, $0.to] }.compactMap { $0 }
        guard ends.contains(where: { $0.number?.rational == nil }) else { return nil }
        func decimal(_ end: Expr?) -> Expr? { end.map { $0.number?.rational?.isInteger == true ? $0 : .number(.real($0.evaluate() ?? 0)) } }
        return found.stretches.map { PureInequalities.line(x, from: decimal($0.from), isFromIn: $0.isFromIn, to: decimal($0.to), isToIn: $0.isToIn).text }.joined(separator: " or ")
    }
}
