import Foundation

/// The parts of a Venn diagram as unknowns, with what's told as equations between them: P(A) = 0.6, P(A ∪ B) = 0.8, "7 study both".
/// Something is only answered where what's told settles it, so nothing has to be assumed.
struct VennRegions {
    /// How many sets there are. Part number 3 of two sets is the one in both, 0 the one in neither.
    let sets: Int
    var parts: Int { 1 << sets }
    /// Equations, each part's size times a number adding up to the last one, kept in reduced form.
    private var rows: [[Rational]] = []
    private(set) var isBroken = false

    init(sets: Int) { self.sets = sets }

    static func inside(_ set: Int, of sets: Int) -> Set<Int> { Set((0..<(1 << sets)).filter { $0 & (1 << set) != 0 }) }

    mutating func tell(_ part: Set<Int>, is value: Rational) { tell((0..<parts).map { part.contains($0) ? Rational(1) : Rational(0) }, value) }

    /// One equation more. Nothing new is fine; something that can't be true with the rest isn't.
    mutating func tell(_ sizes: [Rational], _ value: Rational) {
        guard var row = reduced(sizes + [value]) else { isBroken = true; return }
        guard let lead = (0..<parts).first(where: { !row[$0].isZero }) else { if !row[parts].isZero { isBroken = true }; return }
        let front = row[lead]
        for at in row.indices { guard let one = row[at] / front else { isBroken = true; return }; row[at] = one }
        for index in rows.indices where !rows[index][lead].isZero {
            let times = rows[index][lead]
            for at in row.indices { guard let take = row[at] * times, let left = rows[index][at] - take else { isBroken = true; return }; rows[index][at] = left }
        }
        rows.append(row)
    }

    private func reduced(_ given: [Rational]) -> [Rational]? {
        var row = given
        for known in rows {
            guard let lead = (0..<parts).first(where: { !known[$0].isZero }), !row[lead].isZero else { continue }
            let times = row[lead]
            for at in row.indices { guard let take = known[at] * times, let left = row[at] - take else { return nil }; row[at] = left }
        }
        return row
    }

    /// The size of some of the parts together, where it's settled.
    func size(_ part: Set<Int>) -> Rational? {
        guard !isBroken, let row = reduced((0..<parts).map { part.contains($0) ? Rational(1) : Rational(0) } + [Rational(0)]), row[0..<parts].allSatisfy(\.isZero) else { return nil }
        return row[parts].negated
    }

    /// Whether every part that's settled is a size there can be.
    func isPossible(whole: Rational) -> Bool {
        guard !isBroken else { return false }
        for part in 0..<parts { if let size = size([part]), size.numerator < 0 || size > whole { return false } }
        return true
    }
}

/// Questions in the letters of probability and sets: "P(A) = 0.6, P(B) = 0.5 and P(A ∩ B) = 0.3. Find P(A ∪ B)", "n(ξ) = 40, n(A) = 18 …".
enum EventAlgebra {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\b[Pn] ?\("#, input), let question = PlainQuestion.read(input) else { return nil }
        var text = question.text
        for (from, to) in [("⋂", "∩"), ("⋃", "∪"), ("ʹ", "'"), ("`", "'"), ("ε", "ξ"), ("Ɛ", "ξ"), ("ℰ", "ξ"), ("∣", "|")] { text = text.replacingOccurrences(of: from, with: to) }
        text = text.replacingOccurrences(of: #"\b([Pn]) \("#, with: "$1(", options: .regularExpression)
        let inner = #"((?:[^()]|\([^()]*\))+)"#
        guard text.range(of: "\\b[Pn]\\((?:not |\\()?[A-Zξ](?=[ )'|∩∪])", options: .regularExpression) != nil else { return nil }
        var ledger = Ledger(text)
        guard let ask = ledger.take("\\b(?:hence,? )?(?:work out|find|calculate|what is|write down|determine|evaluate)(?: the)?(?: value of)? ([Pn])\\(\(inner)\\)", exact: false), ask[1] == "P" || ask[1] == "n" else { return nil }
        let isCount = ask[1] == "n"
        let facts = ledger.takeAll("\\b([Pn])\\(\(inner)\\) ?= ?(\\d+ ?/ ?\\d+|\\d*\\.\\d+|\\d+%?)", exact: true)
        guard (1...7).contains(facts.count), facts.allSatisfy({ $0[1] == ask[1] }) else { return nil }
        guard ledger.take(#"\bnot (?:mutually exclusive|independent)\b"#) == nil else { return nil }
        let isApart = ledger.take(#"\bmutually exclusive\b"#) != nil, isFree = ledger.take(#"\bindependent\b"#) != nil
        // The letters, in order.
        let letters = Set((facts.map { $0[2] } + [ask[2]]).flatMap { Words.every(#"[A-Z]"#, in: $0, exact: true).map { $0[0] } }).sorted()
        guard (1...3).contains(letters.count), !(isApart && isFree), !(isApart || isFree) || letters.count == 2,
              ledger.takeAll("\\b(?:\(letters.joined(separator: "|")))\\b(?!')", exact: true).count <= 6, ledger.isSpent(["events", "event", "two", "given", "such", "where", "sets"]) else { return nil }

        var regions = VennRegions(sets: letters.count)
        func read(_ words: String) -> Set<Int>? { SetWords.read(words, letters: letters) }
        /// "A | B" as what and out of what.
        func split(_ words: String) -> (Set<Int>, Set<Int>?)? {
            let sides = words.components(separatedBy: "|")
            guard sides.count <= 2, let what = read(sides[0]) else { return nil }
            if sides.count == 1 { return (what, nil) }
            guard let of = read(sides[1]) else { return nil }
            return (what, of)
        }
        var told: [Set<Int>: Rational] = [:], shares: [(what: Set<Int>, of: Set<Int>, value: Rational)] = [], whole = isCount ? nil : Optional(Rational(1))
        let all = Set(0..<regions.parts)
        for fact in facts {
            guard let value = Words.value(fact[3].replacingOccurrences(of: " ", with: "")), let (what, of) = split(fact[2]) else { return nil }
            if !isCount { guard value <= Rational(1) else { return nil } }
            if let of {
                guard !isCount else { return nil }
                shares.append((what, of, value))
                let sizes = (0..<regions.parts).map { part -> Rational in
                    guard of.contains(part) else { return Rational(0) }
                    return what.contains(part) ? (Rational(1) - value ?? Rational(0)) : value.negated
                }
                regions.tell(sizes, Rational(0))
            } else {
                told[what] = value; regions.tell(what, is: value)
                if what == all { whole = value }
            }
        }
        if !isCount { regions.tell(all, is: Rational(1)); told[all] = Rational(1) }
        let a = VennRegions.inside(0, of: letters.count), b = letters.count > 1 ? VennRegions.inside(1, of: letters.count) : a, both = a.intersection(b)
        if isApart { regions.tell(both, is: Rational(0)); told[both] = Rational(0) }
        if isFree {
            // P(A ∩ B) = P(A) × P(B), once one of the two is known.
            guard let (one, other) = regions.size(a) != nil ? (a, b) : (regions.size(b) != nil ? (b, a) : nil), let known = regions.size(one) else { return nil }
            regions.tell((0..<regions.parts).map { part in (both.contains(part) ? Rational(1) : Rational(0)) - (other.contains(part) ? known : Rational(0)) ?? Rational(0) }, Rational(0))
        }
        guard regions.isPossible(whole: whole ?? Rational(1_000_000_000)), let (what, of) = split(ask[2]) else { return nil }
        let inDecimals = !question.text.contains("/") && !question.text.contains("%")
        func show(_ value: Rational) -> Expr { inDecimals || value.isInteger ? PlainAnswer.decimal(value) : PlainAnswer.fraction(value.numerator, value.denominator) }
        func finish(_ value: Rational, _ sum: Expr, _ steps: [Step]) -> Problem? {
            guard value.numerator >= 0 else { return nil }
            var found = isCount ? PlainAnswer.number(value, sum: sum, steps, form: question.form, text: question.text) : PlainAnswer.chance(value, sum: sum, steps, form: question.form, inDecimals: inDecimals, text: question.text)
            found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
            return found
        }
        func name(_ part: Set<Int>) -> String { SetWords.write(part, letters: letters) }

        /// How one size comes from the ones that are told, the way it's taught.
        func how(_ part: Set<Int>) -> (sum: Expr, steps: [Step])? {
            guard let value = regions.size(part) else { return nil }
            if told[part] != nil { return (show(value), []) }
            let rest = all.subtracting(part)
            if let other = told[rest], let whole { return (show(whole) - show(other), [Step("Take it from \(isCount ? "all of them" : "1")", "It's everything that isn't in \(name(rest)).")]) }
            if letters.count == 2 {
                if part == both {
                    if isFree, let x = regions.size(a), let y = regions.size(b) { return (show(x) * show(y), [Step("Multiply", "They're independent, so the chance of both is one times the other.")]) }
                    for share in shares where share.what.intersection(share.of) == both { if let out = regions.size(share.of) { return (show(share.value) * show(out), [Step("Multiply along", "The chance of the first, times the chance of the second given the first.")]) } }
                    if let x = regions.size(a), let y = regions.size(b), let either = regions.size(a.union(b)) { return (.add([show(x), show(y), .multiply([.minusOne, show(either)])]), [Step("Add the two, then take away the union", "Adding \(letters[0]) and \(letters[1]) counts the part in both twice.")]) }
                }
                if part == a.union(b), let x = regions.size(a), let y = regions.size(b), let middle = regions.size(both) {
                    if middle.isZero { return (show(x) + show(y), [Step("Add them", "They can't happen together, so there's nothing counted twice.")]) }
                    var steps: [Step] = []
                    if told[both] == nil, let first = how(both) { steps = first.steps.map { Step("Find \(isCount ? "n" : "P")(\(name(both)))", $0.explanation, [MathLine(first.sum, show(middle))]) } }
                    return (.add([show(x), show(y), .multiply([.minusOne, show(middle)])]), steps + [Step("Add the two, then take away what's in both", "The part in both was counted twice.")])
                }
                for (one, other) in [(a, b), (b, a)] where part == one.subtracting(other) {
                    if let x = regions.size(one), let middle = regions.size(both) {
                        var steps: [Step] = []
                        if told[both] == nil, let first = how(both) { steps = first.steps.map { Step("Find \(isCount ? "n" : "P")(\(name(both)))", $0.explanation, [MathLine(first.sum, show(middle))]) } }
                        return (show(x) - show(middle), steps + [Step("Take away the part in both", "What's left of \(name(one)) is outside \(name(other)).")])
                    }
                }
            }
            // The other way about: everything outside it.
            if let other = regions.size(rest), let whole, let first = part.count > rest.count || part == all.subtracting(a.union(b)) ? how(rest) : nil {
                return (show(whole) - show(other), first.steps + [Step("Take it from \(isCount ? "all of them" : "1")", "It's everything that isn't in \(name(rest)).", [MathLine(first.sum, show(other))])])
            }
            let lines = (0..<regions.parts).compactMap { one in regions.size([one]).map { MathLine(.symbol(name([one])), show($0)) } }
            guard !lines.isEmpty else { return nil }
            let pieces = part.sorted().compactMap { regions.size([$0]) }.filter { !$0.isZero }
            return (pieces.count == part.count && pieces.count > 1 ? .add(pieces.map(show)) : show(value), [Step("Fill in the Venn diagram", "Work out each part from what's told.", lines)])
        }
        if let of {
            let top = what.intersection(of)
            guard !isCount, let x = regions.size(top), let y = regions.size(of), y.numerator > 0, let value = x / y else { return nil }
            var steps: [Step] = []
            for (part, size) in [(top, x), (of, y)] where told[part] == nil { if let one = how(part) { steps.append(Step("Find P(\(name(part)))", one.steps.last?.explanation ?? "", [MathLine(one.sum, show(size))])) } }
            return finish(value, PlainAnswer.over(show(x), show(y)), steps + [Step("Share it out", "Given \(name(of)), only \(name(of)) counts, so divide by its chance.")])
        }
        guard let value = regions.size(what), let (sum, steps) = how(what) else { return nil }
        return finish(value, sum, steps)
    }
}

/// Sets written with letters, ∩, ∪ and ', or with "and", "or" and "not", as the parts of a Venn diagram.
enum SetWords {
    static func read(_ words: String, letters: [String]) -> Set<Int>? {
        let text = words.replacingOccurrences(of: #"\band\b"#, with: "∩", options: .regularExpression).replacingOccurrences(of: #"\bor\b"#, with: "∪", options: .regularExpression)
            .replacingOccurrences(of: #"\bnot\b"#, with: "¬", options: .regularExpression).filter { $0 != " " }
        var rest = text[...]
        let all = Set(0..<(1 << letters.count))
        func either() -> Set<Int>? {
            guard var so = both() else { return nil }
            var kinds = Set<Character>()
            while let sign = rest.first, sign == "∪" { kinds.insert(sign); rest = rest.dropFirst(); guard let next = both() else { return nil }; so.formUnion(next) }
            return so
        }
        func both() -> Set<Int>? {
            guard var so = one() else { return nil }
            var isMixed = false
            while rest.first == "∩" { rest = rest.dropFirst(); guard let next = one() else { return nil }; so.formIntersection(next); isMixed = true }
            // ("A ∩ B ∪ C" without brackets can be meant two ways.)
            if isMixed, rest.first == "∪" { return nil }
            return so
        }
        func one() -> Set<Int>? {
            guard let first = rest.first else { return nil }
            rest = rest.dropFirst()
            var so: Set<Int>
            if first == "¬" { guard let inside = one() else { return nil }; return all.subtracting(inside) }
            if first == "(" { guard let inside = either(), rest.first == ")" else { return nil }; rest = rest.dropFirst(); so = inside }
            else if first == "ξ" { so = all }
            else if let at = letters.firstIndex(of: String(first)) { so = VennRegions.inside(at, of: letters.count) } else { return nil }
            while rest.first == "'" { rest = rest.dropFirst(); so = all.subtracting(so) }
            return so
        }
        guard let found = either(), rest.isEmpty else { return nil }
        // ("A ∪ B ∩ C" too.)
        return Words.has(#"∪[^()]*∩"#, text) && !text.contains("(") ? nil : found
    }

    static func write(_ part: Set<Int>, letters: [String]) -> String {
        let all = Set(0..<(1 << letters.count))
        var names: [(Set<Int>, String)] = [(all, "ξ")]
        for (at, letter) in letters.enumerated() { let one = VennRegions.inside(at, of: letters.count); names += [(one, letter), (all.subtracting(one), letter + "'")] }
        for (at, x) in letters.enumerated() { for (bt, y) in letters.enumerated() where bt > at {
            let a = VennRegions.inside(at, of: letters.count), b = VennRegions.inside(bt, of: letters.count)
            names += [(a.intersection(b), "\(x) ∩ \(y)"), (a.union(b), "\(x) ∪ \(y)"), (a.subtracting(b), "\(x) ∩ \(y)'"), (b.subtracting(a), "\(x)' ∩ \(y)"), (all.subtracting(a.union(b)), "\(x)' ∩ \(y)'"), (all.subtracting(a.intersection(b)), "(\(x) ∩ \(y))'")]
        } }
        if let known = names.first(where: { $0.0 == part }) { return known.1 }
        if part.count == 1, let one = part.first { return letters.indices.map { one & (1 << $0) != 0 ? letters[$0] : letters[$0] + "'" }.joined(separator: " ∩ ") }
        return "it"
    }
}
