import Foundation

/// Arithmetic and geometric series, sums written with ∑, and sequences where each term comes from the one before.
enum PureSeries {
    private typealias Q = PureQuestion

    private static let value = #"(-?£?\d+(?:\.\d+)?(?:/\d+)?|-?\(\d+/\d+\))(?![\d/(a-zA-Z^])"#
    private static let find = #"(?:hence )?(?:find|work out|calculate|determine|what is|state|write down|give|evaluate)(?: the (?:exact )?value of)?"#

    /// "third" and "first" as 3rd and 1st, "three terms" as 3 terms.
    static func numbered(_ text: String) -> String {
        var text = text
        for (index, word) in ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "eleventh", "twelfth", "thirteenth", "fourteenth", "fifteenth", "sixteenth", "seventeenth", "eighteenth", "nineteenth", "twentieth"].enumerated() where text.lowercased().contains(word) {
            let n = index + 1, ending = n == 1 ? "st" : (n == 2 ? "nd" : (n == 3 ? "rd" : "th"))
            text = text.replacingOccurrences(of: #"\b"# + word + #"(?=(?:,? (?:and|\w+,|\w+ and) (?:the )?\w+)? terms?\b)(?! (?:\d+|two|three|four|five|six|seven|eight|nine|ten) )"#, with: "\(n)\(ending)", options: [.regularExpression, .caseInsensitive])
        }
        for (index, word) in ["two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"].enumerated() where text.lowercased().contains(word) {
            text = text.replacingOccurrences(of: #"\b"# + word + #"(?= terms\b)"#, with: "\(index + 2)", options: [.regularExpression, .caseInsensitive])
        }
        return text
    }

    // MARK: ∑

    /// "∑_{r=1}^{10} (2r + 1)", "∑ from n = 1 to 8 of 3n", "Show that ∑ … = 131798"
    static func sigma(_ q: PureQuestion) -> Problem? {
        guard q.sentences.count == 1 else { return nil }
        var text = q.ask, claimed: Rational?
        guard text.contains("∑") || text.range(of: #"from [a-z] ?= ?\d+ to"#, options: .regularExpression) != nil else { return nil }
        if let m = Q.whole(#"(?:show|prove|verify) that (.+) ?= ?"# + value, text) { guard let number = q.rational(m[2]) else { return nil }; (text, claimed) = (m[1], number) }
        else { text = text.replacingOccurrences(of: "^" + find + " ", with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #" ?=? ?\??$"#, with: "", options: .regularExpression) }
        guard let (body, letter, from, to) = summed(text), let rule = q.exactMaths(body), rule.symbols.isSubset(of: [letter]), !rule.containsTrig else { return nil }
        // (Whether the 1 of "∑ r² + 1" is added every time can't be told.)
        if rule.isSumOfTerms != nil, Q.whole(#"\(.*\)|\[.*\]"#, body.trimmingCharacters(in: .whitespaces)) == nil { return nil }
        func term(_ r: Int) -> Rational? { Simplify.run(rule.substituting(letter, with: .integer(r))).number?.rational }
        let question = "∑ \(Format.text(rule)) from \(letter) = \(from) to \(to.map(String.init) ?? "∞")"
        let shown = rule.isSumOfTerms == nil ? question : "∑ (\(Format.text(rule))) from \(letter) = \(from) to \(to.map(String.init) ?? "∞")"
        guard let first = term(from), let second = term(from + 1), let third = term(from + 2) else { return nil }
        guard let to else {
            // For ever: only where each term is the same fraction of the last.
            guard let ratio = second / first, ratio * second == third, let fourth = term(from + 3), ratio * third == fourth, abs(ratio.double) < 1, let less = Rational(1) - ratio, let total = first / less else { return nil }
            return Pure.told(shown, nil, total, [Step("Write out the first few terms", "Put in the first few values of \(letter).", [MathLine(.symbol([first, second, third].map { Format.number(.exact($0)) }.joined(separator: " + ") + " + …"))]),
                                                Step("It's geometric, with a = \(Format.number(.exact(first))) and r = \(Format.number(.exact(ratio)))", "The sum to infinity is a/(1 − r), as r is between −1 and 1.", [MathLine(.symbol("\(Format.number(.exact(first))) ÷ (1 − \(bracketed(ratio)))"), .number(.exact(total)))])
                                                    .hinted("Use the sum to infinity, a/(1 − r)", "a is the first term. Divide any term by the one before to get r.")])
        }
        guard to >= from, to - from <= 5000 else { return nil }
        var total = Rational(0), terms: [Rational] = []
        for r in from...to { guard let value = term(r), let sum = total + value else { return nil }; total = sum; terms.append(value) }
        if let claimed, claimed != total { return nil }
        let count = terms.count
        var steps: [Step] = []
        if count <= 10 {
            steps = [Step("Put in each value of \(letter)", "From \(letter) = \(from) to \(letter) = \(to).", [MathLine(.symbol(joined(terms)), .number(.exact(total)))])]
        } else if let step = second - first, let next = third - second, step == next, let last = terms.last, PolynomialForm(Simplify.expand(rule), in: letter)?.degree ?? 9 <= 1 {
            steps = [Step("Write out the first few terms", "It's arithmetic: it goes up by \(Format.number(.exact(step))) each time.", [MathLine(.symbol(joined(Array(terms.prefix(3))) + " + … + " + Format.number(.exact(last))))])
                        .hinted(nil, "Put in the first few values of \(letter), then the last. How does it go up?"),
                     Step("Use S = n/2 (a + l)", "There are \(count) terms, from a = \(Format.number(.exact(first))) to l = \(Format.number(.exact(last))).", [MathLine(.symbol("\(count)/2 × (\(Format.number(.exact(first))) + \(bracketed(last)))"), .number(.exact(total)))])
                        .hinted(nil, "It goes up evenly, so it's half the number of terms, times the first and last added together.")]
        } else if let ratio = second / first, ratio * second == third, ratio != Rational(1), ratio * third == terms[3] {
            steps = [Step("Write out the first few terms", "It's geometric: each term is \(Format.number(.exact(ratio))) times the last.", [MathLine(.symbol(joined(Array(terms.prefix(3))) + " + …"))])
                        .hinted(nil, "Put in the first few values of \(letter). What is each term multiplied by to get the next?"),
                     Step("Use S = a(rⁿ − 1)/(r − 1)", "With a = \(Format.number(.exact(first))), r = \(Format.number(.exact(ratio))) and n = \(count).", [MathLine(.symbol("\(Format.number(.exact(first))) × (\(bracketed(ratio))^\(count) − 1)/(\(Format.number(.exact(ratio))) − 1)"), .number(.exact(total)))])
                        .hinted(nil, "a is the first term, r is what each term is multiplied by, and n is how many terms there are.")]
        } else {
            steps = [Step("Split it up", "Each part of \(Format.text(rule)) can be added up on its own, all \(count) terms of it.", (rule.isSumOfTerms ?? [rule]).compactMap { part in
                var sum = Rational(0)
                for r in from...to { guard let value = Simplify.run(part.substituting(letter, with: .integer(r))).number?.rational, let next = sum + value else { return nil }; sum = next }
                return MathLine(.symbol("∑ \(Format.text(part))"), .number(.exact(sum)))
            }), Step("Add them together", "", [MathLine(.number(.exact(total)))])]
        }
        return Pure.told(shown, nil, total, steps, note: claimed == nil ? nil : "It comes to what the question says.")
    }

    /// What's added, the letter that counts, and where it starts and stops (nil for ∞).
    private static func summed(_ text: String) -> (String, String, Int, Int?)? {
        let end = #"(\d+|∞|infinity)"#
        func ended(_ text: String) -> Int?? { ["∞", "infinity"].contains(text.lowercased()) ? .some(nil) : Int(text).map { .some($0) } }
        if let m = Q.whole(#"∑ ?_? ?\(?([a-z]) ?= ?(-?\d+)\)? ?\^ ?\(?"# + end + #"\)? ?(.+)"#, text), let from = Int(m[2]), let to = ended(m[3]) { return (m[4], m[1], from, to) }
        if let m = Q.whole(#"(?:∑|the sum),? ?(?:of (?:all )?)?(.+?),? (?:from|for) ([a-z]) ?= ?(-?\d+) to (?:[a-z] ?= ?)?"# + end, text), let from = Int(m[3]), let to = ended(m[4]) { return (m[1], m[2], from, to) }
        if let m = Q.whole(#"(?:∑|the sum) ?(?:from )?\(?([a-z]) ?= ?(-?\d+) to (?:[a-z] ?= ?)?"# + end + #"\)?(?: of)? (.+)"#, text), let from = Int(m[2]), let to = ended(m[3]) { return (m[4], m[1], from, to) }
        return nil
    }

    private static func joined(_ terms: [Rational]) -> String {
        terms.enumerated().map { index, term in
            let text = Format.number(.exact(term))
            return index == 0 ? text : (term < Rational(0) ? " − " + Format.number(.exact(term.negated)) : " + " + text)
        }.joined()
    }

    private static func bracketed(_ value: Rational) -> String {
        let text = Format.number(.exact(value))
        return value.isInteger && value.numerator >= 0 ? text : "(\(text))"
    }

    // MARK: Each term from the one before

    /// "u₁ = 3 and uₙ₊₁ = 2uₙ − 1. Find u₅."
    static func recurrence(_ q: PureQuestion) -> Problem? {
        let ask = numbered(q.ask), given = q.given.joined(separator: " , ")
        guard given.contains("_"), let m = Q.groups(#"([a-zA-Z])_\(n ?\+ ?1\) ?= ?([^=]+?)(?=,? (?:where|for|with|and|when)\b| ?, ?|$)"#, in: given) else { return nil }
        let name = m[1]
        let once = m[2].replacingOccurrences(of: name + #"_\(?n\)?(?![\w+])"#, with: "Φ", options: .regularExpression)
        guard !once.contains("_"), let rule = q.exactMaths(once), rule.contains("Φ"), rule.symbols.isSubset(of: ["Φ", "n"]) else { return nil }
        guard let start = Q.groups("(?<![A-Za-z])" + name + #"_\(?([01])\)? ?= ?"# + value, in: given), let begin = Int(start[1]), let first = q.rational(start[2]) else { return nil }
        // Nothing else said about it.
        var rest = given
        for piece in [m[0], start[0]] { guard let range = rest.range(of: piece) else { return nil }; rest.removeSubrange(range) }
        rest = rest.replacingOccurrences(of: name + #"_\(?\d\)?, "# + name + #"_\(?\d\)?, (?:"# + name + #"_\(?\d\)?, )?\.\.\."#, with: "", options: .regularExpression).replacingOccurrences(of: #"\(?n ?(?:≥|>) ?[01]\)?|n ?∈ ?[ℕN]"#, with: "", options: .regularExpression)
        guard rest.range(of: #"^(?:[ ,.]|\b(?:an?|the|sequence|sequences|of|numbers|positive|integers?|is|are|defined|given|generated|by|recurrence|relation|formula|rule|and|where|for|with|terms?|all|that|satisf(?:y|ies)|has|n)\b)*$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        /// The terms up to the kth.
        func terms(_ last: Int) -> [Rational]? {
            guard last >= begin, last - begin <= 2000 else { return nil }
            var all = [first]
            while begin + all.count - 1 < last {
                let index = begin + all.count - 1
                guard let next = Simplify.run(rule.substituting("Φ", with: .number(.exact(all.last!))).substituting("n", with: .integer(index))).number?.rational else { return nil }
                all.append(next)
            }
            return all
        }
        let digits = Array("₀₁₂₃₄₅₆₇₈₉")
        func lowered(_ n: Int) -> String { name + String(String(n).compactMap { $0.wholeNumberValue.map { digits[$0] } }) }
        func working(_ all: [Rational]) -> Step {
            let lines = all.enumerated().dropFirst().prefix(8).map { index, value -> MathLine in
                let put = Format.text(rule.substituting("Φ", with: .symbol("Φ"))).replacingOccurrences(of: "Φ", with: "(" + Format.number(.exact(all[index - 1])) + ")").replacingOccurrences(of: "n", with: "(\(begin + index - 1))")
                return MathLine(.symbol(lowered(begin + index)), .symbol(put), .number(.exact(value)))
            }
            return Step("Work out the terms one at a time", "Each one goes into the rule to give the next, starting from \(lowered(begin)) = \(Format.number(.exact(first))).", lines)
        }
        if let a = Q.whole(find + #" "# + name + #"_\(?(\d+)\)?"#, ask), let k = Int(a[1]), k <= 60, let all = terms(k), let last = all.last {
            return Pure.told(lowered(k), lowered(k), last, decimals: q.usesDecimals, [working(all)])
        }
        if begin == 1, let a = Q.whole(find + #" the (\d+)(?:st|nd|rd|th) term(?: of (?:the|this) sequence)?"#, ask), let k = Int(a[1]), k <= 60, let all = terms(k), let last = all.last {
            return Pure.told("the \(k)th term", nil, last, decimals: q.usesDecimals, [working(all)])
        }
        // "∑_{r=1}^{5} uᵣ", "the sum of the first 5 terms"
        var end: Int?
        if let a = Q.whole(find + #" (?:the )?∑ ?_?\(?([a-z]) ?= ?1\)? ?\^ ?\(?(\d+)\)? ?"# + name + #"_\(?([a-z])\)?"#, ask), a[1] == a[3] { end = Int(a[2]) }
        else if begin == 1, let a = Q.whole(find + #" the sum of (?:the )?first (\d+) terms(?: of (?:the|this) sequence)?"#, ask) { end = Int(a[1]) }
        if let end, begin == 1, let all = terms(end) {
            var total = Rational(0)
            for value in all { guard let sum = total + value else { return nil }; total = sum }
            let isShort = all.count <= 10
            // (Over and over: the same few terms again and again.)
            let cycle = (1...4).first { size in all.count > 2 * size && all.indices.dropFirst(size).allSatisfy { all[$0] == all[$0 - size] } }
            guard isShort || cycle != nil else { return nil }
            var steps = [working(isShort ? all : Array(all.prefix(6)))]
            if !isShort, let cycle { steps.append(Step("Spot the pattern", "The terms repeat every \(cycle): there are \(all.count / cycle) whole \(all.count / cycle == 1 ? "set" : "sets")\(all.count % cycle == 0 ? "" : " and \(all.count % cycle) more").", []).hinted(nil, "See how many terms there are before they repeat, then how many whole sets fit.")) }
            steps.append(Step("Add them up", "", [MathLine(.symbol(isShort ? joined(all) : "the total"), .number(.exact(total)))]))
            return Pure.told("the sum of the first \(end) terms", nil, total, decimals: q.usesDecimals, steps)
        }
        return nil
    }

    /// "u₁ = k and uₙ₊₁ = 2uₙ + 3. Find u₃ in terms of k", or k from what a term or a sum comes to.
    static func letteredRecurrence(_ q: PureQuestion) -> Problem? {
        let all = q.sentences.map(numbered)
        guard let ask = all.last, all.count >= 2, let rule = Q.groups(#"([a-zA-Z])_\(n ?\+ ?1\) ?= ?([^=]+?)(?=,? (?:where|for|with|and|when)\b| ?, ?|$)"#, in: all.dropLast().joined(separator: " , ")) else { return nil }
        var given = all.dropLast().joined(separator: " , ")
        let name = rule[1], once = rule[2].replacingOccurrences(of: name + #"_\(?n\)?(?![\w+])"#, with: "Φ", options: .regularExpression)
        guard !once.contains("_"), let next = q.exactMaths(once), next.contains("Φ"), let start = Q.groups("(?<![A-Za-z])" + name + #"_\(?1\)? ?= ?([^=,]+?)(?=,? (?:where|for|with|and|when)\b| ?, ?|$)"#, in: given), let first = q.exactMaths(start[1]) else { return nil }
        let letters = next.symbols.union(first.symbols).subtracting(["Φ", "n"])
        guard letters.count == 1, let k = letters.first else { return nil }
        for piece in [rule[0], start[0]] { guard let range = given.range(of: piece) else { return nil }; given.removeSubrange(range) }
        var terms = [first]
        func upTo(_ count: Int) -> [Expr]? {
            guard count >= 1, count <= 8 else { return nil }
            while terms.count < count { terms.append(Simplify.expand(Simplify.run(next.substituting("Φ", with: terms.last!).substituting("n", with: .integer(terms.count))))) }
            return Array(terms.prefix(count))
        }
        let digits = Array("₀₁₂₃₄₅₆₇₈₉")
        /// "u₃", "the third term", "∑_{r=1}^{4} uᵣ", "the sum of the first 4 terms": what it comes to, and what to call it.
        func amount(_ text: String) -> (value: Expr, name: String, count: Int, isSum: Bool)? {
            let text = text.trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
            if let m = Q.whole(name + #"_\(?(\d)\)?|(?:the )?(\d)(?:st|nd|rd|th) term(?: of (?:the|this) sequence)?"#, text), let count = Int(m[1] + m[2]), let all = upTo(count) { return (all[count - 1], name + String(digits[count]), count, false) }
            if let m = Q.whole(#"(?:the )?∑ ?_?\(?([a-z]) ?= ?1\)? ?\^ ?\(?(\d)\)? ?"# + name + #"_\(?([a-z])\)?"#, text), m[1] == m[3], let count = Int(m[2]), let all = upTo(count) { return (Simplify.expand(Simplify.add(all)), "the sum of the first \(count) terms", count, true) }
            if let m = Q.whole(#"(?:the )?sum of (?:the )?first (\d) terms(?: of (?:the|this) sequence)?"#, text), let count = Int(m[1]), let all = upTo(count) { return (Simplify.expand(Simplify.add(all)), "the sum of the first \(count) terms", count, true) }
            return nil
        }
        /// Something else said about it: "u₃ = 15", "the sum of the first 3 terms is 0".
        var condition: (left: (value: Expr, name: String, count: Int, isSum: Bool), right: Expr)?
        let equals = #"(.+?) ?(?:=|\bis equal to\b|\bis\b|\bequals\b) ?([^=]+)"#
        func takeCondition(_ text: String) -> Bool {
            guard condition == nil, let m = Q.whole(#"(?:given (?:also )?that |and )?"# + equals, text), let left = amount(m[1]), let right = q.exactMaths(m[2]), right.symbols.isEmpty else { return false }
            condition = (left, right)
            return true
        }
        var rest: [String] = []
        for piece in given.components(separatedBy: " , ") where !piece.trimmingCharacters(in: CharacterSet(charactersIn: " ,.")).isEmpty { if !takeCondition(piece.trimmingCharacters(in: CharacterSet(charactersIn: " ,."))) { rest.append(piece) } }
        let words = rest.joined(separator: " ").replacingOccurrences(of: name + #"_\(?\d\)?, "# + name + #"_\(?\d\)?, (?:"# + name + #"_\(?\d\)?, )?\.\.\."#, with: "", options: .regularExpression).replacingOccurrences(of: #"\(?n ?(?:≥|>) ?[01]\)?|n ?∈ ?[ℕN]"#, with: "", options: .regularExpression)
        guard words.range(of: #"^(?:[ ,.]|\b(?:an?|the|sequence|sequences|of|numbers|positive|integers?|is|are|defined|given|generated|by|recurrence|relation|formula|rule|and|where|for|with|terms?|all|that|satisf(?:y|ies)|has|n|constant|"# + k + #")\b)*$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        func working(_ count: Int) -> Step {
            Step("Work out the terms one at a time", "Each one goes into the rule to give the next.", terms.prefix(count).enumerated().map { MathLine(.symbol(name + String(digits[$0 + 1])), $1) })
        }
        if condition == nil {
            var wanted = "", claim: Expr?
            if let m = Q.whole(find + #" (?:an expression for )?(.+?)(?:,? (?:giving your answer )?in terms of "# + k + #")?(?:,? (?:in|as) (?:its|their) simplest form)?"#, ask) { wanted = m[1] }
            else if let m = Q.whole(#"(?:show|prove) that "# + equals, ask) { wanted = m[1]; claim = q.exactMaths(m[2]); guard claim != nil else { return nil } }
            guard !wanted.isEmpty, let found = amount(wanted), found.value.contains(k) else { return nil }
            if let claim { guard Simplify.expand(Simplify.run(claim - found.value)).isZero else { return nil } }
            return Pure.told(found.name, [found.isSum ? MathLine(found.value) : MathLine(.symbol(found.name), found.value)], [working(found.count)] + (found.isSum ? [Step("Add them up", "", [MathLine(found.value)])] : []))
        }
        guard let condition, let names = q.names(in: ask), names == [k], let (values, steps) = ExactEquations.exact(Equation(left: condition.left.value, right: condition.right), k) else { return nil }
        let kept = q.allowed(values, for: k)
        guard !kept.isEmpty else { return nil }
        return Pure.told(k, kept.map { MathLine(.symbol(k), $0) }, [working(condition.left.count), Step("Write an equation for \(k)", "What \(condition.left.name) comes to is \(Format.text(condition.right)).", [MathLine(condition.left.value, condition.right)])] + steps)
    }

    // MARK: Arithmetic and geometric

    private enum Kind { case arithmetic, geometric }

    private struct Facts {
        var kind: Kind?
        var first: Rational?, step: Rational?
        var terms: [(Int, Rational)] = [], sums: [(Int, Rational)] = [], infinity: Rational?
        var list: [Rational] = [], last: Rational?, goesOn = false
        var isPositive = false
    }

    private enum Ask { case term(Int), sum(Int), infinity, firstAndStep, first, step, count, total, rule, least(Rational, Bool, isSum: Bool) }

    static func progression(_ q: PureQuestion) -> Problem? {
        var text = numbered(q.sentences.joined(separator: " . "))
        // "Given that the sum to k terms is greater than 24.95, find the smallest possible value of k"
        text = text.replacingOccurrences(of: #"(?i)(?:the )?sum (?:to|of (?:the )?(?:first|1st)) ([a-zA-Z]) terms(?: of (?:the|this) (?:arithmetic |geometric )?(?:series|sequence|progression))? ((?:is )?(?:greater than|more than|larger than|at least|over)|exceeds) (£?[\d.,]*\d),? ?\.? find (?:the )?(?:least|smallest|minimum)(?: possible)?(?: integer)? value of \1(?![A-Za-z])"#, with: "find the least value of n for which the sum of the first n terms of the series $2 $3", options: .regularExpression)
        let lower = text.lowercased()
        guard lower.contains("arithmetic") || lower.contains("geometric") || lower.contains("series") || lower.contains("sequence") || lower.contains("progression") || text.contains("...") || lower.contains("sum of") else { return nil }
        if let answer = wholeNumbers(q, text) ?? fromRule(q, text) ?? letterTerms(q, text) { return answer }
        var facts = Facts()
        /// Takes a pattern out wherever it comes, giving what was in it.
        func take(_ pattern: String, leaving new: String = " ") -> [[String]] {
            var found: [[String]] = []
            while let m = Q.groups(pattern, in: text), !m[0].isEmpty, let range = text.range(of: m[0]) { text.replaceSubrange(range, with: new); found.append(m); if found.count > 8 { break } }
            return found
        }
        let kinds = Set(take(#"\b(?:(?:(?:infinite|finite|convergent) )?(arithmetic|geometric) (?:series|sequence|progression)|(AP|GP))\b"#, leaving: "series").map { $0[1].lowercased() == "arithmetic" || $0[2] == "AP" })
        guard kinds.count <= 1 else { return nil }
        facts.kind = kinds.first.map { $0 ? .arithmetic : .geometric }
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        // The terms set out: 5, 8, 11, 14, … or 2 + 5 + 8 + … + 62
        let number = #"-?£?\d+(?:\.\d+)?(?:/\d+)?"#
        let listed = "(?<![\\w)/.])" + number + "(?: ?(?:,|\\+|-) ?" + number + ")+(?:(?: ?,)? and " + number + ")?(?: ?(?:,|\\+|-)? ?\\.\\.\\.(?: ?(?:,|\\+|-)? ?" + number + ")?)?(?![\\d/(a-zA-Z^])"
        if let whole = Q.groups(listed, in: text)?[0] {
            guard let range = text.range(of: whole), let (list, last, goesOn) = read(whole, q) else { return nil }
            text.replaceSubrange(range, with: " ¤ ")
            text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            facts.list = list
            facts.last = last
            facts.goesOn = goesOn
            guard Q.groups(listed, in: text) == nil else { return nil }
        }
        // "How many terms are needed for the sum to exceed 200?"
        text = text.replacingOccurrences(of: #"\bhow many terms(?: of (?:the |this )?(?:series|sequence))?(?: ?¤)? (?:are needed|are required|must be (?:added|taken)|need to be added|do you need)(?: together)? (?:for|before|so that|to make) (?:the |their )?(?:sum|total) (?:is |to be )?(?:to )?(?=exceed|(?:greater|more|bigger|larger) than|over|at least)"#, with: "find the least number of terms for which the sum of the first n terms ", options: [.regularExpression, .caseInsensitive])
        // What's asked: one thing.
        let of = #"(?: ?,? ?(?:of|in|for) (?:the |this |that |an? |its )?(?:series|sequence|progression)?)?"#
        var asks: [Ask] = [], wantsPlace = false
        let over = #"(?:(?:is )?(?:greater|more|larger|bigger) than|exceeds?|(?:is )?over|>)"#
        let least = find + #" (?:the )?(?:least|smallest|minimum) (?:possible )?(?:value of (?:the integer )?n|number of terms(?:,? n,?)?|integer n)(?: for which| such that| so that| needed for| required for)? "#
        for m in take(least + #"(?:the sum of (?:the )?first n terms(?: of (?:the |this |an? )?(?:series|sequence|progression)(?: ?¤)?)?|S_n)(?: to)? (?:"# + over + #"|(at least|≥|is at least|to be at least)) "# + value) { guard let v = q.rational(m[2]) else { return nil }; asks.append(.least(v, !m[1].isEmpty, isSum: true)) }
        for m in take(least + #"(?:the nth term(?: of (?:the |this )?(?:series|sequence|progression))?|u_n) (?:"# + over + #"|(is at least|≥)) "# + value) { guard let v = q.rational(m[2]) else { return nil }; asks.append(.least(v, !m[1].isEmpty, isSum: false)) }
        for m in take(find + #" (?:the )?(?:sum of (?:the |its )?first (\d+) terms|sum to (\d+) terms|S_\(?(\d+)\)?)"#) { guard let n = Int(m[1] + m[2] + m[3]) else { return nil }; asks.append(.sum(n)) }
        if !take(find + #" (?:the |its )?(?:sum to infinity|S_?∞|S_\(∞\)|infinite sum)(?:,? S_?∞?,?)?(?: of (?:the |this )?(?:series)?)?"#).isEmpty { asks.append(.infinity) }
        if !take(find + #" (?:the |its )?(?:1st term(?:,? a,?)? and (?:the |its )?common (?:difference|ratio)(?:,? [dr],?)?|common (?:difference|ratio)(?:,? [dr],?)? and (?:the |its )?1st term(?:,? a,?)?|values? of a and (?:the value of )?[dr]\b|a and [dr]\b)"#).isEmpty { asks.append(.firstAndStep) }
        for m in take(find + #" (?:the |its )?(?:(\d+)(?:st|nd|rd|th) term|[uaT]_\(?(\d+)\)?)"#) { guard let n = Int(m[1] + m[2]), n >= 1 else { return nil }; asks.append(n == 1 && facts.list.isEmpty ? .first : .term(n)) }
        // (Shown rather than found: it has to come to what the question says.)
        var claimed: Rational?
        for m in take(#"(?:show|prove|verify) that (?:the |its )?(1st term|common (?:difference|ratio)|sum to infinity)(?:,? [adr]\b,?)?(?: of (?:the |this )?series)? (?:is|=|equals|must be) (?:[adr] ?= ?)?"# + value) {
            guard let v = q.rational(m[2]), claimed == nil else { return nil }
            claimed = v
            asks.append(m[1].hasPrefix("1") ? .first : (m[1].lowercased().hasPrefix("sum") ? .infinity : .step))
        }
        if !take(find + #" (?:the |its |an? )?(?:2 |two )?(?:possible )?(?:values? of )?(?:the )?common (?:difference|ratio)s?(?:,? [dr]\b,?)?"#).isEmpty { asks.append(.step) }
        if !take(find + #" (?:the value of )?a(?= ?(?:\.|$))"#).isEmpty { asks.append(.first) }
        if !take(find + #" (?:the (?:two |2 )?(?:possible )?values? of )?[dr](?= ?(?:\.|$))"#).isEmpty { asks.append(.step) }
        if !take("(?:" + find + #" (?:the )?number of terms|how many terms (?:are (?:there )?in|does|are there in|has))"#).isEmpty { asks.append(.count) }
        // "Which term is equal to 62?"
        for m in take(#"(?:which term"# + of + #" (?:is equal to|is|equals|has (?:the |a )?value(?: of)?)|"# + find + #" (?:the )?(?:value of )?n (?:for which|such that|given that|when|if) (?:the nth term"# + of + #"|[uaT]_n) ?(?:is equal to|is|=|equals)) ?"# + value) {
            guard facts.last == nil, let v = q.rational(m[1]) else { return nil }
            facts.last = v
            asks.append(.count)
            wantsPlace = true
        }
        if !take(find + #" (?:an? |the )?(?:expression for |formula for )?(?:the )?nth term(?: in terms of n)?"#).isEmpty { asks.append(.rule) }
        if !take(find + #" (?:the )?(?:sum|total) of (?:all )?(?:the |this )?(?:terms (?:of|in) (?:the |this )?)?(?:infinite |finite )?(?:series|sequence|progression)?(?= ?¤| ?\.| ?$)"#).isEmpty { asks.append(.total) }
        if asks.isEmpty, facts.last != nil, text.trimmingCharacters(in: CharacterSet(charactersIn: " ¤=?")).isEmpty, isWrittenAsSum(q.ask) { asks.append(.total) }
        guard asks.count == 1, let ask = asks.first else { return nil }
        // "…has first term a and common difference d", "the common ratio is r": what they're called, with no value said. (Once what's
        // asked has been taken out: "find the common ratio r" is that.)
        _ = take(#"(?:1st term|common (?:difference|ratio))"# + of + #"(?: is|,)? [adr]\b(?:,? and (?:the |its |a )?(?:1st term|common (?:difference|ratio))"# + of + #"(?: is|,)? [adr]\b)?(?! ?(?:=|is\b|\d|-|,? ?(?:where|and)? ?[adr] ?[=<>]))"#)
        // (Only a geometric series has a sum to infinity.)
        if case .infinity = ask, facts.kind == nil { facts.kind = .geometric }
        // What's given.
        let said = #" ?(?:is equal to|is|=|of|equals|,)? ?"#
        for m in take(#"(\d+)(?:st|nd|rd|th) (?:term )?and (?:the )?(\d+)(?:st|nd|rd|th) terms?"# + of + #" are "# + value + " and " + value + "(?: respectively)?") {
            guard let a = Int(m[1]), let b = Int(m[2]), let v = q.rational(m[3]), let w = q.rational(m[4]) else { return nil }
            facts.terms += [(a, v), (b, w)]
        }
        for m in take(#"(\d+)(?:st|nd|rd|th) term(?:,? [a-z],?)?"# + of + #"(?: is equal to| is| ?=| of| equals)?(?: a ?=)? ?"# + value) { guard let n = Int(m[1]), n >= 1, let v = q.rational(m[2]) else { return nil }; facts.terms.append((n, v)) }
        for m in take(#"1st term(?: a ?=)? "# + value) { guard let v = q.rational(m[1]) else { return nil }; facts.terms.append((1, v)) }
        for m in take(#"\b[uaT]_\(?(\d+)\)? ?= ?"# + value) { guard let n = Int(m[1]), n >= 1, let v = q.rational(m[2]) else { return nil }; facts.terms.append((n, v)) }
        for m in take(#"(?<![A-Za-z_])a ?= ?"# + value) { guard let v = q.rational(m[1]) else { return nil }; facts.terms.append((1, v)) }
        var isRatio: Bool?
        for m in take(#"(?:common (difference|ratio)(?:,? [dr],?)?"# + said + #"(?:[dr] ?= ?)?|(?<![A-Za-z_])([dr]) ?= ?)"# + value) {
            guard let v = q.rational(m[3]), facts.step == nil else { return nil }
            facts.step = v
            isRatio = m[1].lowercased() == "ratio" || m[2] == "r"
        }
        if let isRatio { guard facts.kind == nil || (facts.kind == .geometric) == isRatio else { return nil }; facts.kind = isRatio ? .geometric : .arithmetic }
        for m in take(#"(?:sum of (?:the |its )?first (\d+) terms|sum to (\d+) terms|S_\(?(\d+)\)?)"# + of + #"(?: is equal to| is| ?=| equals) ?"# + value) { guard let n = Int(m[1] + m[2] + m[3]), let v = q.rational(m[4]) else { return nil }; facts.sums.append((n, v)) }
        for m in take(#"(?:sum to infinity|S_?∞|S_\(∞\))"# + of + #"(?: is equal to| is| ?=| equals| of)? ?"# + value) { guard facts.infinity == nil, let v = q.rational(m[1]) else { return nil }; facts.infinity = v }
        if !take(#"(?:all )?(?:the |its )?terms"# + of + #" are (?:all )?positive|positive common ratio|common ratio(?:,? r,?)?"# + of + #" is positive|r ?> ?0"#).isEmpty { facts.isPositive = true }
        _ = take(#"first \d+ terms"# + of + #" are(?= ¤)"#)
        // Everything else has to be words that say nothing.
        text = text.replacingOccurrences(of: #"[¤.,?;:]"#, with: " ", options: .regularExpression)
        guard text.range(of: #"^(?:\s|\b(?:an?|the|this|that|its?|has|have|having|is|are|with|and|of|in|for|whose|where|given|series|sequence|progression|terms?|begins|starts|consider|here|there|infinite|have)\b)*$"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        if facts.last == nil, case .count = ask { return nil }
        guard let answer = worked(facts, ask, q) else { return nil }
        if wantsPlace, var place = Optional(answer), case .worded(_, let lines) = place.kind { place.kind = .worded(question: "which term", answers: lines); return place }
        if let claimed {
            guard case .worded(_, let lines) = answer.kind, lines.count == 1, let value = lines[0].parts.last?.evaluate(), abs(value - claimed.double) < 1e-9 else { return nil }
        }
        return answer
    }

    private static func isWrittenAsSum(_ text: String) -> Bool { text.contains("+") }

    /// The numbers in "2 + 5 + 8 + … + 62", "8 − 4 + 2 − …" or "5, 8, 11, …".
    private static func read(_ text: String, _ q: PureQuestion) -> ([Rational], Rational?, Bool)? {
        let isCommas = text.contains(",") || text.contains(" and ")
        var numbers: [Rational] = [], last: Rational?, isPastDots = false
        let sides = text.components(separatedBy: "...")
        guard sides.count <= 2 else { return nil }
        for side in sides {
            if isCommas {
                for piece in side.replacingOccurrences(of: " and ", with: ",").split(separator: ",") {
                    let piece = piece.trimmingCharacters(in: .whitespaces)
                    if piece.isEmpty { continue }
                    guard let value = q.rational(piece) else { return nil }
                    if isPastDots { last = value } else { numbers.append(value) }
                }
            } else {
                var sign = 1, piece = ""
                func end() -> Bool {
                    let text = piece.trimmingCharacters(in: .whitespaces)
                    piece = ""
                    if text.isEmpty { return true }
                    guard let value = q.rational(text) else { return false }
                    let signed = sign < 0 ? value.negated : value
                    if isPastDots { last = signed } else { numbers.append(signed) }
                    sign = 1
                    return true
                }
                for character in side {
                    if character == "+" || character == "-" { guard end() else { return nil }; if character == "-" { sign = -sign } } else { piece.append(character) }
                }
                guard end() else { return nil }
            }
            isPastDots = true
        }
        return numbers.count >= 2 ? (numbers, last, sides.count == 2) : nil
    }

    private static func worked(_ given: Facts, _ ask: Ask, _ q: PureQuestion) -> Problem? {
        var facts = given, steps: [Step] = []
        func n(_ value: Rational) -> String { Format.number(.exact(value)) }
        func shown(_ value: Rational) -> String { Format.text(Pure.number(value, decimals: q.usesDecimals)) }
        if facts.list.count >= 2 {
            let list = facts.list
            guard list.count >= 3 || facts.kind != nil else { return nil }
            let differences = zip(list.dropFirst(), list).compactMap { $0 - $1 }, ratios = zip(list.dropFirst(), list).compactMap { $0 / $1 }
            let isEven = Set(differences).count == 1, isTimes = ratios.count == list.count - 1 && Set(ratios).count == 1
            switch facts.kind {
            case .arithmetic: guard isEven else { return nil }
            case .geometric: guard isTimes else { return nil }
            case nil:
                // (Nothing said, and set out in a way that could go on differently.)
                guard isEven || (isTimes && (list.count >= 4 || facts.last != nil)) else { return nil }
                facts.kind = isEven ? .arithmetic : .geometric
            }
            guard facts.step == nil else { return nil }
            facts.step = facts.kind == .arithmetic ? differences[0] : ratios[0]
            facts.terms.append((1, list[0]))
            steps.append(Step(facts.kind == .arithmetic ? "Find a and d" : "Find a and r", facts.kind == .arithmetic ? "It starts at \(shown(list[0])) and goes \(differences[0] < Rational(0) ? "down" : "up") by the same amount each time." : "It starts at \(shown(list[0])) and is multiplied by the same number each time.",
                              [MathLine(.symbol("a"), Pure.number(list[0], decimals: q.usesDecimals)), facts.kind == .arithmetic ? MathLine(.symbol("d"), .symbol("\(shown(list[1])) − \(bracketed(list[0]))"), Pure.number(differences[0], decimals: q.usesDecimals)) : MathLine(.symbol("r"), .symbol("\(shown(list[1])) ÷ \(bracketed(list[0]))"), Pure.number(ratios[0], decimals: q.usesDecimals))])
                .hinted(nil, facts.kind == .arithmetic ? "a is the first term. d is any term minus the one before." : "a is the first term. r is any term divided by the one before."))
        }
        guard let kind = facts.kind else { return nil }
        // Every (a, d) or (a, r) that fits everything given.
        var pairs: [(Rational, Rational)] = []
        if kind == .arithmetic {
            guard facts.infinity == nil else { return nil }
            var rows: [[Rational]] = [], lines: [MathLine] = []
            if let step = facts.step { rows.append([Rational(0), Rational(1), step]) }
            for (k, v) in facts.terms { rows.append([Rational(1), Rational(k - 1), v]); lines.append(MathLine(.symbol(k == 1 ? "a" : (k == 2 ? "a + d" : "a + \(k - 1)d")), Pure.number(v, decimals: q.usesDecimals))) }
            for (k, v) in facts.sums { guard let half = Rational.make(k * (k - 1), 2) else { return nil }; rows.append([Rational(k), half, v]); lines.append(MathLine(.symbol("\(k)/2 × (2a + \(k - 1)d)"), Pure.number(v, decimals: q.usesDecimals))) }
            guard rows.count >= 2, let found = Pure.solved(rows) else { return nil }
            pairs = [(found[0], found[1])]
            if facts.list.isEmpty, facts.step == nil || facts.terms.first(where: { $0.0 == 1 }) == nil {
                steps.append(Step("Write what you're told with a and d", "The nth term is a + (n − 1)d" + (facts.sums.isEmpty ? "." : ", and the sum of n terms is n/2 (2a + (n − 1)d)."), lines + (facts.step.map { [MathLine(.symbol("d"), Pure.number($0, decimals: q.usesDecimals))] } ?? [])))
                steps.append(Step("Solve for a and d", facts.step != nil ? "Put d into the other equation." : facts.sums.isEmpty ? "Take one equation from the other. The a goes, and only d is left." : "Make the number of a's match in both, then take one equation from the other.", [MathLine(.symbol("a"), Pure.number(found[0], decimals: q.usesDecimals)), MathLine(.symbol("d"), Pure.number(found[1], decimals: q.usesDecimals))]))
            }
        } else {
            guard let found = geometric(facts, q, &steps, ask) else { return nil }
            pairs = found
        }
        guard !pairs.isEmpty else { return nil }
        let (a, d) = pairs[0]
        let isArithmetic = kind == .arithmetic
        /// The kth term and the sum of k terms, exactly.
        func term(_ a: Rational, _ d: Rational, _ k: Int) -> Rational? { isArithmetic ? (d * Rational(k - 1)).flatMap { a + $0 } : d.power(k - 1).flatMap { a * $0 } }
        func sum(_ a: Rational, _ d: Rational, _ k: Int) -> Rational? {
            if isArithmetic { return (d * Rational(k - 1)).flatMap { part in (a * Rational(2)).flatMap { $0 + part } }.flatMap { $0 * Rational(k) }.flatMap { $0 / Rational(2) } }
            if d == Rational(1) { return a * Rational(k) }
            return d.power(k).flatMap { Rational(1) - $0 }.flatMap { a * $0 }.flatMap { top in (Rational(1) - d).flatMap { top / $0 } }
        }
        /// One answer, or two where the common ratio can be either sign.
        func several(_ name: String?, _ values: [Rational?], _ step: Step) -> Problem? {
            var unique: [Rational] = []
            for value in values { guard let value else { return nil }; if !unique.contains(value) { unique.append(value) } }
            if unique.count == 1 { return Pure.told(title, name, unique[0], decimals: q.usesDecimals, steps + [step]) }
            return Pure.told(title, unique.map { v in name.map { MathLine(.symbol($0), Pure.number(v, decimals: q.usesDecimals)) } ?? MathLine(Pure.number(v, decimals: q.usesDecimals)) }, steps + [step])
        }
        var title: String { isArithmetic ? "the arithmetic series" : "the geometric series" }
        let letter = isArithmetic ? "d" : "r"
        func rounded(_ value: Double) -> Expr { .number(.real(Double(String(format: "%.10g", value)) ?? value)) }
        switch ask {
        case .term(let k):
            guard k <= 1_000_000 else { return nil }
            let sums = isArithmetic ? "\(shown(a)) + \(k - 1) × \(bracketed(d))" : "\(shown(a)) × \(bracketed(d))^\(k - 1)"
            let step = Step(isArithmetic ? "Use a + (n − 1)d" : "Use arⁿ⁻¹", (isArithmetic ? "The nth term is the first with d added n − 1 times." : "The nth term is the first multiplied by r, n − 1 times.") + " Put in a = \(shown(a)), \(letter) = \(shown(d)) and n = \(k).", [])
            if let value = term(a, d, k) {
                var step = step
                step.lines = [MathLine(.symbol(sums), Pure.number(value, decimals: q.usesDecimals))]
                return several(nil, pairs.map { term($0.0, $0.1, k) }, step)
            }
            guard pairs.count == 1, !isArithmetic else { return nil }
            let value = a.double * pow(d.double, Double(k - 1))
            guard value.isFinite else { return nil }
            return Pure.told(title, [MathLine(rounded(value), relation: "≈")], steps + [Step(step.title, step.explanation, [MathLine(.symbol(sums), rounded(value), relation: "≈")])])
        case .sum(let k):
            guard k >= 1, k <= 1_000_000 else { return nil }
            let sums = isArithmetic ? "\(k)/2 × (2 × \(bracketed(a)) + \(k - 1) × \(bracketed(d)))" : (abs(d.double) > 1 ? "\(shown(a)) × (\(bracketed(d))^\(k) − 1) ÷ (\(shown(d)) − 1)" : "\(shown(a)) × (1 − \(bracketed(d))^\(k)) ÷ (1 − \(bracketed(d)))")
            let name = isArithmetic ? "Use S = n/2 (2a + (n − 1)d)" : (abs(d.double) > 1 ? "Use S = a(rⁿ − 1)/(r − 1)" : "Use S = a(1 − rⁿ)/(1 − r)")
            let why = "a is the first term and n is how many terms there are. Put in a = \(shown(a)), \(letter) = \(shown(d)) and n = \(k)."
            if let value = sum(a, d, k) { return several(nil, pairs.map { sum($0.0, $0.1, k) }, Step(name, why, [MathLine(.symbol(sums), Pure.number(value, decimals: q.usesDecimals))])) }
            guard pairs.count == 1, !isArithmetic else { return nil }
            let value = a.double * (1 - pow(d.double, Double(k))) / (1 - d.double)
            guard value.isFinite else { return nil }
            return Pure.told(title, [MathLine(rounded(value), relation: "≈")], steps + [Step(name, why, [MathLine(.symbol(sums), rounded(value), relation: "≈")])])
        case .infinity:
            guard !isArithmetic else { return nil }
            let kept = pairs.filter { abs($0.1.double) < 1 }
            guard kept.count == pairs.count || facts.list.isEmpty, let (a, r) = kept.first else { return nil }
            func total(_ pair: (Rational, Rational)) -> Rational? { (Rational(1) - pair.1).flatMap { pair.0 / $0 } }
            guard let value = total((a, r)) else { return nil }
            return several(nil, kept.map(total), Step("Use S = a/(1 − r)", "It settles down because r is between −1 and 1.", [MathLine(.symbol("\(shown(a)) ÷ (1 − \(bracketed(r)))"), Pure.number(value, decimals: q.usesDecimals))]))
        case .firstAndStep:
            guard pairs.count == 1 else { return nil }
            let lines = [MathLine(.symbol("a"), Pure.number(a, decimals: q.usesDecimals)), MathLine(.symbol(letter), Pure.number(d, decimals: q.usesDecimals))]
            return Pure.told("a and \(letter)", Pure.together(lines), steps, note: "a is the first term and \(letter) is the common \(isArithmetic ? "difference" : "ratio").")
        case .first:
            guard facts.terms.allSatisfy({ $0.0 != 1 }) else { return nil }
            var unique: [Rational] = []
            for pair in pairs where !unique.contains(pair.0) { unique.append(pair.0) }
            return Pure.told("the first term", unique.map { MathLine(.symbol("a"), Pure.number($0, decimals: q.usesDecimals)) }, steps)
        case .step:
            guard given.step == nil else { return nil }
            var unique: [Rational] = []
            for pair in pairs where !unique.contains(pair.1) { unique.append(pair.1) }
            return Pure.told("the common \(isArithmetic ? "difference" : "ratio")", unique.map { MathLine(.symbol(letter), Pure.number($0, decimals: q.usesDecimals)) }, steps)
        case .rule:
            guard pairs.count == 1 else { return nil }
            let rule: Expr = isArithmetic ? Simplify.expand(.number(.exact(a)) + (.symbol("n") - .one) * .number(.exact(d))) : .multiply([.number(.exact(a)), .power(.number(.exact(d)), .symbol("n") - .one)])
            return Pure.told("the nth term", [MathLine(rule)], steps + [Step(isArithmetic ? "Use a + (n − 1)d" : "Use arⁿ⁻¹", isArithmetic ? "Put in a and d, then multiply out." : "Put in a and r, and leave n as a letter.", [MathLine(rule)])])
        case .count, .total:
            guard let last = facts.last else {
                // The sum of a series that goes on for ever.
                guard case .total = ask, !isArithmetic, facts.goesOn, abs(d.double) < 1, let value = (Rational(1) - d).flatMap({ a / $0 }) else {
                    // Or of one with every term written.
                    guard case .total = ask, !facts.goesOn, facts.list.count >= 3, let value = sum(a, d, facts.list.count) else { return nil }
                    return Pure.told(title, nil, value, decimals: q.usesDecimals, [Step("Add them up", "", [MathLine(.symbol(joined(facts.list)), Pure.number(value, decimals: q.usesDecimals))])])
                }
                return Pure.told("the sum to infinity", nil, value, decimals: q.usesDecimals, steps + [Step("Use S = a/(1 − r)", "It goes on for ever, and settles down because r is between −1 and 1.", [MathLine(.symbol("\(shown(a)) ÷ (1 − \(bracketed(d)))"), Pure.number(value, decimals: q.usesDecimals))])])
            }
            // How far along the last one is.
            var count: Int?
            if isArithmetic {
                guard !d.isZero, let along = (last - a).flatMap({ $0 / d }), along.isInteger, along.numerator >= facts.list.count - 1 else { return nil }
                count = along.numerator + 1
            } else { count = (facts.list.count...200).first { term(a, d, $0) == last } }
            guard let count else { return nil }
            let counting = Step("Count the terms", isArithmetic ? "The last term is a + (n − 1)d. Put it equal to \(shown(last)) and solve for n." : "The last term is arⁿ⁻¹. Put it equal to \(shown(last)) and find n.", [MathLine(.symbol(isArithmetic ? "\(shown(a)) + (n − 1) × \(bracketed(d))" : "\(shown(a)) × \(bracketed(d))^(n − 1)"), Pure.number(last, decimals: q.usesDecimals)), MathLine(.symbol("n"), .integer(count))])
            if case .count = ask { return Pure.told("the number of terms", [MathLine(.integer(count))], steps + [counting]) }
            guard let value = sum(a, d, count) else { return nil }
            let adding = isArithmetic ? Step("Use S = n/2 (a + l)", "Half the number of terms, times the first and last together.", [MathLine(.symbol("\(count)/2 × (\(shown(a)) + \(bracketed(last)))"), Pure.number(value, decimals: q.usesDecimals))])
                : Step("Use S = a(rⁿ − 1)/(r − 1)", "n is the number of terms you counted.", [MathLine(.symbol("\(shown(a)) × (\(bracketed(d))^\(count) − 1) ÷ (\(shown(d)) − 1)"), Pure.number(value, decimals: q.usesDecimals))])
            return Pure.told(title, nil, value, decimals: q.usesDecimals, steps + [counting, adding])
        case .least(let bound, let allowsEqual, let isSum):
            guard pairs.count == 1, d.double > (isArithmetic ? 0 : 1) || (!isArithmetic && isSum && a.double > 0 && d.double > 0) else { return nil }
            func value(_ k: Int) -> Double {
                if isArithmetic { return isSum ? Double(k) / 2 * (2 * a.double + Double(k - 1) * d.double) : a.double + Double(k - 1) * d.double }
                return isSum ? (d.double == 1 ? a.double * Double(k) : a.double * (1 - pow(d.double, Double(k))) / (1 - d.double)) : a.double * pow(d.double, Double(k - 1))
            }
            // (A sum that settles down may never get there.)
            guard let k = (1...20_000).first(where: { allowsEqual ? value($0) >= bound.double - 1e-9 : value($0) > bound.double + 1e-9 }), k >= 2 else { return nil }
            let what = isSum ? "S" : "u", digits = Array("₀₁₂₃₄₅₆₇₈₉")
            func name(_ k: Int) -> String { what + String(String(k).compactMap { $0.wholeNumberValue.map { digits[$0] } }) }
            let rule = isSum ? (isArithmetic ? "n/2 × (2 × \(bracketed(a)) + (n − 1) × \(bracketed(d)))" : "\(shown(a)) × (\(bracketed(d))ⁿ − 1) ÷ (\(shown(d)) − 1)") : (isArithmetic ? "\(shown(a)) + (n − 1) × \(bracketed(d))" : "\(shown(a)) × \(bracketed(d))ⁿ⁻¹")
            return Pure.told("the least n", [MathLine(.symbol("n"), .integer(k))], steps + [Step("Write what's wanted", isSum ? "Put the sum of n terms on one side and the target on the other." : "Put the nth term on one side and the target on the other.", [MathLine(.symbol(rule), .number(.exact(bound)), relation: allowsEqual ? "≥" : ">")]),
                                                                                             Step("Find where it first gets there", "Solve it, or try values, and check the whole number before.", [MathLine(.symbol(name(k - 1)), rounded(value(k - 1)), suffix: "not enough"), MathLine(.symbol(name(k)), rounded(value(k)), suffix: "enough")])])
        }
    }

    /// Every first term and common ratio that fits.
    private static func geometric(_ facts: Facts, _ q: PureQuestion, _ steps: inout [Step], _ ask: Ask) -> [(Rational, Rational)]? {
        func shown(_ value: Rational) -> Expr { Pure.number(value, decimals: q.usesDecimals) }
        func power(_ k: Int) -> String { k == 0 ? "a" : (k == 1 ? "ar" : "ar" + String(String(k).compactMap { $0.wholeNumberValue.map { Array("⁰¹²³⁴⁵⁶⁷⁸⁹")[$0] } })) }
        let first = facts.terms.first { $0.0 == 1 }?.1, others = facts.terms.filter { $0.0 != 1 }
        let given = facts.terms.count + facts.sums.count + (facts.infinity == nil ? 0 : 1) + (facts.step == nil ? 0 : 1)
        guard given == 2 else { return nil }
        var isShrinking = facts.infinity != nil
        if case .infinity = ask { isShrinking = true }
        func allowed(_ r: Rational) -> Bool { !r.isZero && !(isShrinking && abs(r.double) >= 1) && !(facts.isPositive && r.numerator < 0) && !(q.positive.contains("r") && r.numerator < 0) }
        if let r = facts.step {
            if let first { return [(first, r)] }
            if let (k, v) = others.first, let raised = r.power(k - 1), let a = v / raised {
                steps.append(Step("Find the first term", "The nth term is arⁿ⁻¹.", [MathLine(.symbol("a × (\(Format.text(shown(r))))^\(k - 1)"), shown(v)), MathLine(.symbol("a"), shown(a))]))
                return [(a, r)]
            }
            if let total = facts.infinity, let less = Rational(1) - r, let a = total * less, allowed(r) {
                steps.append(Step("Find the first term", "The sum to infinity is a/(1 − r).", [MathLine(.symbol("a"), .symbol("\(Format.text(shown(total))) × (1 − \(bracketed(r)))"), shown(a))]))
                return [(a, r)]
            }
            if let (k, v) = facts.sums.first {
                var times = Rational(0)
                for j in 0..<min(k, 60) { guard let raised = r.power(j), let next = times + raised else { return nil }; times = next }
                guard k <= 60, let a = v / times else { return nil }
                steps.append(Step("Find the first term", "Put what you know into a(1 − rⁿ)/(1 − r).", [MathLine(.symbol("a"), shown(a))]))
                return [(a, r)]
            }
            return nil
        }
        if facts.terms.count == 2 {
            let two = facts.terms.sorted { $0.0 < $1.0 }, gap = two[1].0 - two[0].0
            guard gap > 0, gap <= 12, let ratio = two[1].1 / two[0].1 else { return nil }
            let isNegative = ratio.numerator < 0
            guard !(isNegative && gap % 2 == 0), let top = Rational.exactRoot(abs(ratio.numerator), gap), let bottom = Rational.exactRoot(ratio.denominator, gap), let size = Rational.make(top, bottom) else { return nil }
            let found = (gap % 2 == 0 ? [size, size.negated] : [isNegative ? size.negated : size]).filter(allowed)
            steps.append(Step("Divide one term by the other", "The nth term is arⁿ⁻¹, so dividing leaves only the r's.\(gap == 1 ? "" : " Then take the root.")", [MathLine(.symbol(power(two[1].0 - 1) + " ÷ " + power(two[0].0 - 1)), .symbol("\(Format.text(shown(two[1].1))) ÷ \(bracketed(two[0].1))")), MathLine(gap == 1 ? .symbol("r") : .power(.symbol("r"), .integer(gap)), shown(ratio))] + (gap == 1 ? [] : found.map { MathLine(.symbol("r"), shown($0)) })))
            var pairs: [(Rational, Rational)] = []
            for r in found { guard let raised = r.power(two[0].0 - 1), let a = two[0].1 / raised else { return nil }; pairs.append((a, r)) }
            if two[0].0 != 1, case .step = ask {} else if two[0].0 != 1 { steps.append(Step("Find the first term", "Take one of the terms you're told, and divide by the r's in it.", pairs.map { MathLine(.symbol("a"), shown($0.0)) })) }
            return pairs.isEmpty ? nil : pairs
        }
        // An equation for r, with a gone from it.
        let r = Expr.symbol("r")
        var equation: Equation?, start: (Rational) -> Rational? = { _ in nil }, why = ""
        if let first, let total = facts.infinity {
            equation = Equation(left: .multiply([.number(.exact(total)), .add([.one, -r])]), right: .number(.exact(first)))
            start = { _ in first }
            why = "The sum to infinity is a/(1 − r), so S(1 − r) = a."
        } else if let first, let (k, v) = facts.sums.first, k <= 4 {
            equation = Equation(left: .multiply([.number(.exact(first)), .add((0..<k).map { $0 == 0 ? .one : Simplify.power(r, .integer($0)) })]), right: .number(.exact(v)))
            start = { _ in first }
            why = "Write the first \(k) terms out with r in them."
        } else if let (k, v) = others.first, let total = facts.infinity, k <= 4 {
            equation = Equation(left: .multiply([.number(.exact(total)), .add([.one, -r]), Simplify.power(r, .integer(k - 1))]), right: .number(.exact(v)))
            start = { r in (Rational(1) - r).flatMap { total * $0 } }
            why = "a is S(1 − r) from the sum to infinity, and the \(k == 2 ? "2nd" : (k == 3 ? "3rd" : "4th")) term is \(power(k - 1))."
        }
        guard let equation, let (values, inner) = ExactEquations.exact(equation, "r") else { return nil }
        let rationals = values.compactMap { $0.number?.rational }
        guard rationals.count == values.count else { return nil }
        let kept = rationals.filter(allowed)
        guard !kept.isEmpty else { return nil }
        steps.append(Step("Write an equation for r", why, [MathLine(equation.left, equation.right)]))
        steps += inner
        if kept.count < rationals.count { steps.append(Step("Keep what can be the common ratio", isShrinking ? "There's only a sum to infinity when r is between −1 and 1." : "Look back at what the question says.", kept.map { MathLine(.symbol("r"), shown($0)) })) }
        var pairs: [(Rational, Rational)] = []
        for r in kept { guard let a = start(r) else { return nil }; pairs.append((a, r)) }
        return pairs
    }

    // MARK: Whole numbers added up

    /// "Find the sum of the integers from 1 to 200", "…of all the multiples of 3 between 1 and 100", "…of the first 50 odd numbers"
    private static func wholeNumbers(_ q: PureQuestion, _ text: String) -> Problem? {
        guard q.sentences.count == 1 else { return nil }
        let what = #"(?:(?:positive |consecutive |whole |natural )*(even |odd )?(?:positive )?(?:integers|numbers|whole numbers|natural numbers)|(?:positive )?multiples of (\d+))"#
        let that = #"(?: (?:that|which) are (?:divisible by|multiples of|exactly divisible by) (\d+))?"#
        let start = find + #" (?:the )?sum of (?:all )?(?:of )?(?:the )?"#
        var from = 1, to = 0, step = 1, odd = false, count: Int?
        var kind = ["", "", ""]
        if let m = Q.whole(start + what + #",? (from|between) (\d+) (?:to|and) (\d+)(,? inclusive)?"# + that, text) ?? Q.whole(start + what + that + #",? (from|between) (\d+) (?:to|and) (\d+)(,? inclusive)?"#, text).map({ [$0[0], $0[1], $0[2], $0[4], $0[5], $0[6], $0[7], $0[3]] }) {
            kind = [m[1], m[2], m[7]]
            guard let a = Int(m[4]), let b = Int(m[5]), a < b else { return nil }
            (from, to) = (a, b)
            step = Int(kind[1]) ?? Int(kind[2]) ?? (kind[0].isEmpty ? 1 : 2)
            odd = kind[0].lowercased().hasPrefix("odd")
            // (Whether "between" takes in its ends only matters if one of them would count.)
            func counts(_ value: Int) -> Bool { odd ? value % 2 == 1 : value % step == 0 }
            if m[3].lowercased() == "between", m[6].isEmpty, counts(a) || counts(b) { return nil }
        } else if let m = Q.whole(start + what + #" (?:(less than|below|under)|up to(?: and including)?) (\d+)"#, text) {
            kind = [m[1], m[2], ""]
            guard let b = Int(m[4]) else { return nil }
            to = m[3].isEmpty ? b : b - 1
            step = Int(kind[1]) ?? (kind[0].isEmpty ? 1 : 2)
            odd = kind[0].lowercased().hasPrefix("odd")
        } else if let m = Q.whole(start + #"first (\d+) "# + what, text) {
            kind = [m[2], m[3], ""]
            count = Int(m[1])
            step = Int(kind[1]) ?? (kind[0].isEmpty ? 1 : 2)
            odd = kind[0].lowercased().hasPrefix("odd")
        } else { return nil }
        guard step >= 1, kind[0].isEmpty || (kind[1].isEmpty && kind[2].isEmpty) else { return nil }
        let first = odd ? (from % 2 == 1 ? from : from + 1) : max(1, (from + step - 1) / step) * step
        let last = count.map { first + ($0 - 1) * step } ?? (odd ? (to % 2 == 1 ? to : to - 1) : to / step * step)
        guard last >= first, last < 1_000_000 else { return nil }
        let n = (last - first) / step + 1, total = Rational(n * (first + last)) / Rational(2)
        guard let total, n >= 3 else { return nil }
        return Pure.told("the sum", nil, total, [Step("See it as an arithmetic series", "The numbers go up by \(step) each time.", [MathLine(.symbol("\(first) + \(first + step) + \(first + 2 * step)" + (n > 4 ? " + …" : "") + (n > 3 ? " + \(last)" : "")))])
                                                    .hinted("Write out the first few numbers and the last", "They go up by the same amount each time, so it's an arithmetic series."),
                                                 Step("Count the terms", "Take the first from the last, divide by the step, then add 1.", [MathLine(.symbol("(\(last) − \(first)) ÷ \(step) + 1"), .integer(n))]),
                                                 Step("Use S = n/2 (a + l)", "Half the number of terms, times the first and last together.", [MathLine(.symbol("\(n)/2 × (\(first) + \(last))"), .number(.exact(total)))])])
    }

    // MARK: A rule for the nth term or the sum

    /// "The sum of the first n terms of an arithmetic series is n(3n + 5)/2. Find …", "The nth term of a sequence is 5n − 2. Find the sum of the first 12 terms."
    private static func fromRule(_ q: PureQuestion, _ text: String) -> Problem? {
        guard q.sentences.count == 2 else { return nil }
        let given = numbered(q.given[0]), ask = numbered(q.ask)
        let of = #"(?:,? S_?n?,?)?(?: (?:of|in) (?:an?|the|this) (arithmetic |geometric )?(?:series|sequence|progression))?(?:,? S_?n,?)?"#
        var rule: Expr?, isSum = false, isArithmetic = false
        if let m = Q.whole(#"(?:the )?sum(?:,? S_?n,?)? of (?:the )?first n terms"# + of + #",? is (?:given by )?(?:S_n ?= ?)?(.+)"#, given) ?? Q.whole(#"(?:for (?:an?|the) (?:(arithmetic|geometric) )?(?:series|sequence),? )?S_n ?= ?(.+)"#, given) {
            rule = q.exactMaths(m[2])
            isSum = true
            isArithmetic = m[1].lowercased().hasPrefix("arith")
        } else if let m = Q.whole(#"(?:the )?(?:nth|n\^\(th\)|n-th|general) term"# + of + #" is (?:given by )?(?:u_n ?= ?)?(.+)"#, given) { rule = q.exactMaths(m[2]) }
        guard let rule, rule.symbols == ["n"], !rule.containsFunction else { return nil }
        func at(_ k: Int) -> Rational? { Simplify.run(rule.substituting("n", with: .integer(k))).number?.rational }
        let tail = #"(?: of (?:the|this) (?:series|sequence|progression))?"#
        if let m = Q.whole(find + #" (?:the )?(?:sum of (?:the )?first (\d+) terms|S_\(?(\d+)\)?)"# + tail, ask), let k = Int(m[1] + m[2]), k >= 1, k <= 5000 {
            if isSum { guard let value = at(k) else { return nil }; return Pure.told("the sum of the first \(k) terms", nil, value, [Step("Put n = \(k) into the sum", "", [MathLine(rule.substituting("n", with: .integer(k)), .number(.exact(value)))])]) }
            var total = Rational(0), terms: [Rational] = []
            for j in 1...k { guard let value = at(j), let sum = total + value else { return nil }; total = sum; terms.append(value) }
            let isStraight = PolynomialForm(Simplify.expand(rule), in: "n")?.degree == 1
            guard k <= 10 || isStraight else { return nil }
            let steps = isStraight && k > 3 ? [Step("Find the first and last terms", "Put n = 1 into the rule, then the last value of n.", [MathLine(.symbol("n = 1"), .number(.exact(terms[0])), relation: "gives"), MathLine(.symbol("n = \(k)"), .number(.exact(terms[k - 1])), relation: "gives")]),
                                             Step("Use S = n/2 (a + l)", "The terms go up by the same amount each time, so it's arithmetic.", [MathLine(.symbol("\(k)/2 × (\(bracketed(terms[0])) + \(bracketed(terms[k - 1])))"), .number(.exact(total)))])]
                : [Step("Work out the terms and add them", "", [MathLine(.symbol(joined(terms)), .number(.exact(total)))])]
            return Pure.told("the sum of the first \(k) terms", nil, total, steps)
        }
        guard isSum else { return nil }
        if let m = Q.whole(find + #" (?:the )?(?:(\d+)(?:st|nd|rd|th) term|u_\(?(\d+)\)?)"# + tail, ask), let k = Int(m[1] + m[2]), k >= 1, let now = at(k), let before = k == 1 ? Rational(0) : at(k - 1), let value = now - before {
            return Pure.told("the \(k)th term", nil, value, [Step("Take one sum from the next", k == 1 ? "The first term is the sum of one term." : "What the sum of \(k) terms has that the sum of \(k - 1) doesn't is the \(k)th term.", [MathLine(.symbol(k == 1 ? "S₁" : "\(Format.number(.exact(now))) − \(bracketed(before))"), .number(.exact(value)))])])
        }
        if isArithmetic, Q.whole(find + #" (?:the )?common difference"# + tail, ask) != nil, let one = at(1), let two = at(2), let three = at(3), let second = two - one, let third = three - two, let d = second - one, third - second == d {
            return Pure.told("the common difference", [MathLine(.symbol("d"), .number(.exact(d)))], [Step("Find the first two terms from the sums", "The first term is S₁, and the second is S₂ − S₁.", [MathLine(.symbol("first term"), .number(.exact(one))), MathLine(.symbol("second term"), .symbol("\(Format.number(.exact(two))) − \(bracketed(one))"), .number(.exact(second)))]), Step("Take one from the other", "", [MathLine(.symbol("d"), .number(.exact(d)))])])
        }
        return nil
    }

    // MARK: Terms with a letter in them

    /// "The first three terms of a geometric series are k + 4, k and 2k − 15. Find k."
    private static func letterTerms(_ q: PureQuestion, _ text: String) -> Problem? {
        guard q.sentences.count == 2, let wanted = q.names(in: q.ask), wanted.count == 1 else { return nil }
        let given = numbered(q.given[0]), kind = #"(?:an? |the )(arithmetic|geometric) (?:series|sequence|progression)"#, name = wanted[0]
        guard let m = Q.whole(#"(?:the )?first 3 terms (?:of|in) "# + kind + #" are (.+?), (.+?),? and (.+?)(?: respectively)?"#, given) ?? Q.whole(#"(.+?), (.+?),? and (.+?) are (?:the first 3|3 consecutive|consecutive|the first three|three consecutive) terms (?:of|in) "# + kind, given).map({ [$0[0], $0[4], $0[1], $0[2], $0[3]] }),
              let a = q.exactMaths(m[2]), let b = q.exactMaths(m[3]), let c = q.exactMaths(m[4]), a.symbols.union(b.symbols).union(c.symbols) == [name] else { return nil }
        let isArithmetic = m[1].lowercased() == "arithmetic"
        let equation = isArithmetic ? Equation(left: b - a, right: c - b) : Equation(left: .power(b, .two), right: .multiply([a, c]))
        guard let (values, steps) = ExactEquations.exact(equation, name) else { return nil }
        // (No term of a geometric series is zero.)
        let fit = values.filter { value in isArithmetic || [a, b, c].allSatisfy { term in value.evaluate().flatMap { term.evaluate([name: $0]) }.map { abs($0) > 1e-12 } ?? false } }
        let kept = q.allowed(fit, for: name)
        guard !kept.isEmpty else { return nil }
        let lead = Step(isArithmetic ? "The gaps between the terms are equal" : "Each term over the one before is the same", isArithmetic ? "The second take away the first is the third take away the second." : "So the middle term squared is the other two multiplied together.", [MathLine(equation.left, equation.right)])
            .hinted(isArithmetic ? "Write two gaps that are equal" : "Write two ratios that are equal", isArithmetic ? "Second minus first is the same as third minus second." : "Second ÷ first is the same as third ÷ second. Multiplied across, that's the middle term squared = first × third.")
        return Pure.told(name, kept.map { MathLine(.symbol(name), $0) }, [lead] + steps + (kept.count < values.count ? [Step("Keep what fits", "Look back at what the question says about \(name).", kept.map { MathLine(.symbol(name), $0) })] : []))
    }
}
