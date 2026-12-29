import Foundation

/// One thing that can come up when something's picked, rolled or spun, and how many of them there are.
struct Outcome {
    /// What it can be called, cut down: ["red"], ["king", "heart", "red", "picture"].
    var labels: Set<String> = []
    var number: Int?
    var count = 1
    /// How it's written in the working.
    var shown: String
}

/// A dice, a coin, a spinner, a bag, a pack of cards: what one go at it can give.
struct Space {
    enum Kind { case dice, coin, spinner, bag, cards, pack, letters }
    var kind: Kind
    var outcomes: [Outcome] = []
    /// What sets it apart from the others there are: "red" for the red dice, "A" for bag A.
    var name: String?
    /// Words for the things in it, cut down, which say nothing by themselves: "counter", "sweet".
    var nouns: Set<String> = []
    /// How many times it's rolled, thrown or spun.
    var times = 1
    /// Sizes that are only in proportion (a ratio, or fractions of a whole), so nothing can be taken away from them.
    var isScaled = false

    var total: Int { outcomes.reduce(0) { $0 + $1.count } }
    var isNumbers: Bool { !outcomes.isEmpty && outcomes.allSatisfy { $0.number != nil } }
}

typealias ChanceTest = (Outcome) -> Bool

/// What has to happen, for its chance to be found.
struct ChanceEvent {
    /// Whether what came up, one from each go, fits.
    var holds: ([Outcome]) -> Bool
    /// The same thing as separate ways it can happen, one test for each go. Added up, or taken from 1 where they're the ways it can't.
    var ways: [(name: String, tests: [ChanceTest])] = []
    var isRest = false
    /// A sum, difference or product of the numbers, which is counted out of all the pairs.
    var isWorkedOut = false
}

/// Reads the words that say what has to happen: "both counters are the same colour", "at least one six", "the total is greater than 9".
/// Words that say nothing are dropped, and every other word has to be understood.
struct EventReader {
    /// What each go is from, in order. The same one again where it's gone at more than once.
    var goes: [Space]
    /// What's done with the numbers, where the question has already said: "the scores are added".
    var combined: String?

    /// Words that only say how it's done.
    static let dropped: Set<String> = Set("""
    that the a an it he she they you we will would be is are was were being been its his her their this these those them there from in on with who which does do did has have had having out up?
    land lands landing landed stop stops stopping show shows showing shown get gets getting got roll rolls rolling rolled throw throws throwing thrown spin spins spinning spun toss tosses tossing flip flips flipping flipped
    pick picks picking picked take takes taking taken took choose chooses choosing chosen select selects selecting selected draw draws drawing drawn obtain obtains obtaining pull pulls pulling random come comes coming
    bag box jar tin packet drawer pack dice die coin coins spinner spinners card cards letter letters result results outcome outcomes written numbered labelled marked colour coloured side
    student students person people member child children section sections roll throw fair ordinary final when after also eat eats eating of wear?
    """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map { String($0) }.filter { !$0.hasSuffix("?") })

    private static let logic: Set<String> = Set("""
    and or not nor neither either both all each every none no at least most exactly only just same different first second third then followed by twice time times more fewer less than greater higher lower
    bigger smaller larger over under above below even odd prime square cube triangular number numbers multiple multiples factor factors divisible between inclusive to equal double total sum difference product score scores add
    adds up differ single digit integer
    """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init))

    // MARK: Words

    /// The words that matter, with number words as numbers and names of things cut down. Nil where one isn't known.
    func words(_ phrase: String) -> [String]? {
        var text = phrase.replacingOccurrences(of: #"\bat random\b|\bin any order\b|\bin either order\b|\brespectively\b|\baltogether\b"#, with: " ", options: [.regularExpression, .caseInsensitive])
        for (word, digit) in [("ones", "1s"), ("twos", "2s"), ("threes", "3s"), ("fours", "4s"), ("fives", "5s"), ("sixes", "6s"), ("tails", "tail"), ("heads", "head")] {
            text = text.replacingOccurrences(of: "\\b\(word)\\b", with: digit, options: [.regularExpression, .caseInsensitive])
        }
        // Two socks that match are the same colour.
        text = text.replacingOccurrences(of: #"\b(?:make |makes |form |forms )?a matching pair\b|\bmatch\b|\ba pair (?=of the same colour\b)"#, with: "the same colour", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: "the same colour of the same colour", with: "the same colour")
        text = text.replacingOccurrences(of: #"\b(one\b.*?\band (?:\w+ )?)the other(?: one)?\b"#, with: "$1one", options: [.regularExpression, .caseInsensitive])
        text = Words.numbered(text).replacingOccurrences(of: #"\b[Oo]ne\b"#, with: "1", options: .regularExpression)
            .replacingOccurrences(of: #"\bisn't\b|\bdoesn't\b|\bdon't\b|\bwon't\b|\baren't\b|\bcannot\b|\bdidn't\b"#, with: "not", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\b1st\b"#, with: "first", options: .regularExpression).replacingOccurrences(of: #"\b2nd\b"#, with: "second", options: .regularExpression).replacingOccurrences(of: #"\b3rd\b"#, with: "third", options: .regularExpression)
        // "red, blue or green"
        if Words.has(#"\bor\b"#, text), !Words.has(#"\band\b"#, text) { text = text.replacingOccurrences(of: #",(?: or\b)?"#, with: " or ", options: .regularExpression) }
        var labels = Set<String>(), nouns = Set<String>()
        for space in goes { for outcome in space.outcomes { labels.formUnion(outcome.labels) }; nouns.formUnion(space.nouns) }
        let isLetters = goes.contains { $0.kind == .letters }
        var kept: [String] = []
        let all = text.split(whereSeparator: { " .,;:?!()\"".contains($0) }).map(String.init)
        for (index, word) in all.enumerated() {
            let lower = word.lowercased(), next = index + 1 < all.count ? all[index + 1].lowercased() : "", stem = Words.stem(lower)
            if word.count == 1, word.first!.isLetter {
                if word == "a" || (word == "A" && !labels.contains("a")) { if word == "A" { return nil }; continue }
                // A letter by itself is a label: "the letter M", "section B".
                guard labels.contains(lower), word.first!.isUppercase else { return nil }
                kept.append(lower); continue
            }
            if word.first!.isNumber {
                guard lower.range(of: #"^\d+(?:'?s)?$"#, options: .regularExpression) != nil else { return nil }
                kept.append(lower.replacingOccurrences(of: "'", with: "")); continue
            }
            if isLetters, ["vowel", "consonant"].contains(stem) { kept.append(stem); continue }
            // What it can be comes before what words usually do: "a head", "a square".
            if labels.contains(stem), !Self.logic.contains(lower) || !goes.contains(where: \.isNumbers) { kept.append(stem); continue }
            switch lower {
            case "of": if let last = kept.last, ["multiple", "multiples", "factor", "factors", "1", "sum", "total", "difference", "product", "both", "all", "none", "neither", "each", "2", "3"].contains(last) { kept.append("of") }; continue
            case "to": if let last = kept.last, ["equal", "up", "add", "adds"].contains(last) || last.first!.isNumber { kept.append("to") }; continue
            case "at": guard next == "least" || next == "most" else { return nil }; kept.append("at"); continue
            case "colour", "colours", "color", "colors": if let last = kept.last, ["same", "different", "each"].contains(last) { kept.append("colour") }; continue
            default: break
            }
            if nouns.contains(stem), !["same", "different"].contains(lower) { continue }
            if Self.logic.contains(lower) { kept.append(lower); continue }
            if Self.dropped.contains(lower) { continue }
            // A person's name.
            if word.range(of: #"^[A-Z][a-z]+(?:'s)?$"#, options: .regularExpression) != nil, !Words.telling.contains(lower) { continue }
            return nil
        }
        return kept
    }

    // MARK: One go

    /// A test on what comes up in one go: "red or blue", "not a multiple of 3", "a king".
    func test(_ words: [String], for space: Space) -> ChanceTest? {
        guard !words.isEmpty else { return nil }
        if space.isNumbers {
            let numbers = space.outcomes.compactMap(\.number)
            if let event = NumberEvents.read(words.joined(separator: " "), among: numbers) { return { event.holds($0.number ?? -1) } }
        }
        return labelled(words, space)
    }

    private func labelled(_ given: [String], _ space: Space) -> ChanceTest? {
        // ("6s" is 6.)
        var words = given.map { $0.range(of: #"^\d+s$"#, options: .regularExpression) != nil ? String($0.dropLast()) : $0 }
        if words.first == "either" { words.removeFirst() }
        if words.first == "neither" {
            guard let nor = words.firstIndex(where: { $0 == "nor" || $0 == "or" }), let a = labelled(Array(words[1..<nor]), space), let b = labelled(Array(words[(nor + 1)...]), space) else { return nil }
            return { !a($0) && !b($0) }
        }
        if words.contains("or") {
            let parts = words.split(separator: "or").map(Array.init)
            // ("not red or blue" can be meant two ways.)
            guard parts.count >= 2, !words.contains("not") else { return nil }
            var tests: [ChanceTest] = []
            for part in parts { guard let one = labelled(part, space) else { return nil }; tests.append(one) }
            return { outcome in tests.contains { $0(outcome) } }
        }
        if let and = words.firstIndex(where: { $0 == "and" || $0 == "but" }) {
            guard and + 1 < words.count, words[and + 1] == "not" || words[0] == "not", let a = labelled(Array(words[..<and]), space), let b = labelled(Array(words[(and + 1)...]), space) else { return nil }
            return { a($0) && b($0) }
        }
        if let not = words.firstIndex(of: "not") {
            guard let b = labelled(Array(words[(not + 1)...]), space) else { return nil }
            if not == 0 { return { !b($0) } }
            guard let a = labelled(Array(words[..<not]), space) else { return nil }
            return { a($0) && !b($0) }
        }
        if words.first == "no" || words.first == "none" { return nil }
        guard !words.isEmpty, words.allSatisfy({ word in space.outcomes.contains { $0.labels.contains(word) || $0.number.map(String.init) == word } }) else { return nil }
        let wanted = words
        return { outcome in wanted.allSatisfy { outcome.labels.contains($0) || outcome.number.map(String.init) == $0 } }
    }

    // MARK: Several goes

    func event(_ phrase: String) -> ChanceEvent? {
        let isOrdered = Words.has(#"\bin that order\b"#, phrase)
        let phrase = phrase.replacingOccurrences(of: #",? ?\bin that order\b"#, with: "", options: [.regularExpression, .caseInsensitive])
        if goes.count == 1 {
            guard let words = words(phrase), let test = test(words, for: goes[0]) else { return nil }
            return ChanceEvent(holds: { test($0[0]) }, ways: [("", [test])])
        }
        if let named = named(phrase) { return named }
        guard let words = words(phrase), !words.isEmpty else { return nil }
        return several(words, isOrdered: isOrdered)
    }

    private var k: Int { goes.count }
    /// Every go is at the same kind of thing.
    private var isAlike: Bool { goes.allSatisfy { $0.outcomes.map(\.shown) == goes[0].outcomes.map(\.shown) } }

    private func opposite(_ test: @escaping ChanceTest) -> ChanceTest { { !test($0) } }

    /// A test that can be made on every go.
    private func shared(_ words: [String]) -> ChanceTest? {
        var words = words
        if words.count > 1, let last = words.last, last == "score" || last == "scores" { words.removeLast() }
        var tests: [ChanceTest] = []
        for space in goes { guard let one = test(words, for: space) else { return nil }; tests.append(one) }
        guard let first = tests.first else { return nil }
        if isAlike { return first }
        // Different things: one test each, told apart by what comes up.
        return goes.allSatisfy(\.isNumbers) || goes.allSatisfy({ !$0.isNumbers }) ? first : nil
    }

    private func choose(_ n: Int, _ m: Int) -> [[Bool]] {
        guard n > 0 else { return m == 0 ? [[]] : [] }
        return (m > 0 ? choose(n - 1, m - 1).map { [true] + $0 } : []) + (n > m ? choose(n - 1, m).map { [false] + $0 } : [])
    }

    private func exactly(_ m: Int, _ test: @escaping ChanceTest, _ name: String) -> ChanceEvent? {
        guard m >= 0, m <= k else { return nil }
        let not = opposite(test)
        let ways = choose(k, m).map { way in (name: way.map { $0 ? name : "not \(name)" }.joined(separator: ", "), tests: way.map { $0 ? test : not }) }
        return ChanceEvent(holds: { $0.filter(test).count == m }, ways: ways)
    }

    private func atLeast(_ m: Int, _ test: @escaping ChanceTest, _ name: String) -> ChanceEvent? {
        guard m >= 1, m <= k else { return nil }
        let holds: ([Outcome]) -> Bool = { $0.filter(test).count >= m }
        if m == 1 { return ChanceEvent(holds: holds, ways: [("none \(name)", Array(repeating: opposite(test), count: k))], isRest: true) }
        var ways: [(name: String, tests: [ChanceTest])] = []
        for size in m...k { ways += exactly(size, test, name)?.ways ?? [] }
        return ChanceEvent(holds: holds, ways: ways)
    }

    private func several(_ given: [String], isOrdered: Bool) -> ChanceEvent? {
        var words = given
        var text: String { words.joined(separator: " ") }
        func rest(_ pattern: String) -> [String]? { Words.groups("^\(pattern)$", in: text) }
        func split(_ part: String) -> [String] { part.split(separator: " ").map(String.init) }
        // "The probability of either …"
        if words.first == "either", words.contains("or") { words.removeFirst() }

        // A sum, a difference, a product.
        if goes.allSatisfy(\.isNumbers), k == 2 || (k == 3 && text.range(of: #"\b(?:total|sum|add)\b"#, options: .regularExpression) != nil) {
            var kind: String?, value = ""
            if let m = rest(#"(total|sum|difference|product)(?: (?:of|between)(?: \d)?(?: (?:scores|numbers|score|number))?| scores?| numbers?)? (.+)"#), combined == nil || combined == m[1] || Set([combined!, m[1]]) == ["total", "sum"] { kind = m[1]; value = m[2] }
            else if let m = rest(#"((?:not )?(?:even|odd|prime|square|cube)) (total|sum|score|product|difference)"#), m[2] != "score" || combined != nil { kind = m[2] == "score" ? combined : m[2]; value = m[1] }
            else if let m = rest(#"(?:scores|numbers) add (?:up )?to (.+)"#) { kind = "sum"; value = m[1] }
            else if let m = rest(#"(?:scores|numbers) differ by (.+)"#) { kind = "difference"; value = m[1] }
            else if let combined, let m = rest(#"(?:score|number) (.+)"#) { kind = combined; value = m[1] }
            if let kind {
                guard k == 2 || kind == "sum" || kind == "total" else { return nil }
                func worked(_ values: [Int]) -> Int { kind == "product" ? values.reduce(1, *) : (kind == "difference" ? abs(values[0] - values[1]) : values.reduce(0, +)) }
                var among: [Int] = [0]
                if k == 2 { for a in goes[0].outcomes.compactMap(\.number) { for b in goes[1].outcomes.compactMap(\.number) { among.append(worked([a, b])) } } }
                guard combined == nil || combined == kind || Set([combined!, kind]) == ["total", "sum"], let event = NumberEvents.read(value, among: among) else { return nil }
                return ChanceEvent(holds: { event.holds(worked($0.compactMap(\.number))) }, isWorkedOut: true)
            }
        }
        // (The scores are added, but the question isn't about their total: it isn't clear what is meant, unless it says "both".)
        if combined != nil, !["both", "each", "double", "same", "neither", "at"].contains(words[0]) { return nil }

        // "The second number is greater than the first"
        if k == 2, goes.allSatisfy(\.isNumbers), let m = rest(#"(first|second)(?: numbers?| scores?)? (greater|higher|more|bigger|larger|less|lower|smaller|fewer) than (first|second)(?: numbers?| scores?)?"#), m[1] != m[3] {
            let isMore = ["greater", "higher", "more", "bigger", "larger"].contains(m[2]), wantsFirst = (m[1] == "first") == isMore
            return ChanceEvent(holds: { came in guard let a = came[0].number, let b = came[1].number else { return false }; return wantsFirst ? a > b : b > a }, isWorkedOut: true)
        }

        // The same, or different.
        let thing = #"(?: (?:numbers?|scores?|colour|time))?"#
        if rest("(?:(?:both|all|\(k)|all \(k))\(thing) )?(?:numbers? |scores? )?same\(thing)(?: (?:both|twice|each|each time|both time|both times|all|time))?") != nil || (text == "double" && k == 2) { return same(isSame: true) }
        if rest("not (?:(?:both|all|\(k)|all \(k))\(thing) )?same\(thing)") != nil { return same(isSame: false) }
        if rest("(?:(?:both|all|\(k)|all \(k))\(thing) )?different\(thing)") != nil {
            if k == 2 { return same(isSame: false) }
            guard isAlike, goes[0].outcomes.count == k, goes[0].outcomes.allSatisfy({ !$0.labels.isEmpty || $0.number != nil }) else { return nil }
            return ChanceEvent(holds: { Set($0.map(\.shown)).count == k })
        }
        if rest(#"1 of each(?: colour)?|1 each colour"#) != nil {
            guard isAlike, goes[0].outcomes.count == k, goes[0].outcomes.allSatisfy({ !$0.labels.isEmpty }) else { return nil }
            if k == 2 { return pair(split(goes[0].outcomes[0].shown.lowercased()), split(goes[0].outcomes[1].shown.lowercased()), isOrdered: false) ?? same(isSame: false) }
            return ChanceEvent(holds: { Set($0.map(\.shown)).count == k })
        }

        // How many of them. "Wins at least one" is "at least one win".
        if let m = rest(#"(.+?) (at least|at most|exactly|only|just) (\d)(?: of)?(?: \d)?(?: times?| time)?"#), !m[1].contains(" and ") { words = split("\(m[2]) \(m[3]) \(m[1])") }
        else if let m = rest("(.+?) (\\d) of \(k)") { words = split("exactly \(m[2]) \(m[1])") }
        else if let m = rest(#"(.+?) (?:neither|none|no)(?: of)?(?: \d)?(?: times?)?"#), !m[1].contains("and") { words = split("none \(m[1])") }
        if let m = rest("not (?:both|all(?: \(k))?)(?: numbers?| scores?)? (.+)"), let test = shared(split(m[1])) {
            return ChanceEvent(holds: { !$0.allSatisfy(test) }, ways: [("all \(m[1])", Array(repeating: test, count: k))], isRest: true)
        }
        if let m = rest("(?:both|all \(k)|all|each|every)(?: of)?(?: \(k))?(?: numbers?| scores?| times?)? (.+)") ?? rest("(.+) (?:both|twice|both times?|each time|every time|all \(k)(?: times?)?|\(k) times|each|every)"), m[1] != "1" {
            if text.hasSuffix("twice"), k != 2 { return nil }
            if text.hasPrefix("both"), k != 2 { return nil }
            guard let test = shared(split(m[1])) else { return nil }
            return ChanceEvent(holds: { $0.allSatisfy(test) }, ways: [(Array(repeating: m[1], count: k).joined(separator: ", "), Array(repeating: test, count: k))])
        }
        if k == 2, let m = rest("double (.+)"), let test = shared(split(m[1])) { return exactly(2, test, m[1]) }
        if let m = rest(#"at least (\d) (?:of (?:\d )?)?(?:numbers? |scores? )?(.+)"#) ?? rest(#"(\d) or more (.+)"#), let n = Int(m[1]), let test = shared(split(m[2])) { return atLeast(n, test, m[2]) }
        if let m = rest(#"at most (\d) (?:of (?:\d )?)?(.+)"#), let n = Int(m[1]), n < k, let test = shared(split(m[2])) {
            guard let more = atLeast(n + 1, test, m[2]) else { return nil }
            if n == 0 { return nil }
            return ChanceEvent(holds: { !more.holds($0) }, ways: more.ways, isRest: true)
        }
        if let m = rest(#"(?:exactly|only|just) (\d) (?:of (?:\d )?)?(?:numbers? |scores? )?(.+)"#), !m[2].contains(" and "), let n = Int(m[1]), let test = shared(split(m[2])) { return exactly(n, test, m[2]) }
        if let m = rest(#"(?:neither|none|no)(?: of)?(?: \d)?(?: numbers?| scores?)? (.+)"#) ?? rest(#"not (?:either )?(.+?)(?: either(?: time| of)?(?: \d)?)?"#), !words.contains("or"), !words.contains("and"), !words.contains("nor"), let test = shared(split(m[1])) {
            return ChanceEvent(holds: { !$0.contains(where: test) }, ways: [(Array(repeating: "not \(m[1])", count: k).joined(separator: ", "), Array(repeating: opposite(test), count: k))])
        }
        if let m = rest(#"(more|fewer|less) (.+) than (.+)"#), let a = shared(split(m[2])), let b = shared(split(m[3])) {
            return ChanceEvent(holds: { came in m[1] == "more" ? came.filter(a).count > came.filter(b).count : came.filter(a).count < came.filter(b).count })
        }

        // Which came first.
        if k == 2 {
            if let m = rest(#"first (.+?) (?:and )?second (.+)"#) ?? rest(#"(.+?) first (?:time )?(?:and )?(.+?) second(?: time)?"#) ?? rest(#"(.+?) (?:and )?(?:then|followed by) (.+)"#) { return pair(split(m[1]), split(m[2]), isOrdered: true) }
            if let m = rest(#"second (.+)"#) ?? rest(#"(.+) second"#), let test = shared(split(m[1])) {
                let not = opposite(test)
                return ChanceEvent(holds: { test($0[1]) }, ways: [("\(m[1]), \(m[1])", [test, test]), ("not \(m[1]), \(m[1])", [not, test])])
            }
            if let m = rest(#"first (.+)"#) ?? rest(#"(.+) first"#), let test = shared(split(m[1])) { return ChanceEvent(holds: { test($0[0]) }) }
        }

        // One of this and one of that. ("Greater than 2 and less than 5" has an "and" of its own, so each place it could be cut is tried.)
        let ands = words.indices.filter { words[$0] == "and" }
        if ands.count == 1, let at = ands.first {
            var a = Array(words[..<at]), b = Array(words[(at + 1)...]), n = 1, m = 1
            func counted(_ side: inout [String]) -> Int? {
                if ["exactly", "only", "just"].contains(side.first ?? "") { side.removeFirst() }
                if side.count > 1, let size = Int(side[0]), size <= 4 { side.removeFirst(); return size }
                if side.count > 1, let size = Int(side[side.count - 1]), size <= 4, !goes[0].isNumbers { side.removeLast(); return size }
                return nil
            }
            let first = counted(&a), second = counted(&b)
            n = first ?? 1; m = second ?? 1
            guard n + m == k, !a.contains("not"), !b.contains("not") else { return nil }
            if k == 2 { return pair(a, b, isOrdered: isOrdered) }
            guard first != nil, second != nil, let x = shared(a), let y = shared(b), !goes[0].outcomes.contains(where: { x($0) && y($0) }) else { return nil }
            let ways = choose(k, n).map { way in (name: way.map { ($0 ? a : b).joined(separator: " ") }.joined(separator: ", "), tests: way.map { $0 ? x : y }) }
            return ChanceEvent(holds: { came in came.filter(x).count == n && came.filter(y).count == m }, ways: ways)
        }
        // "2 heads": all of them, or just that many.
        if let m = rest(#"(\d) (.+)"#), let n = Int(m[1]), n >= 2, n <= k, !words.contains("or"), let test = shared(split(m[2])) { return exactly(n, test, m[2]) }
        return nil
    }

    private func same(isSame: Bool) -> ChanceEvent? {
        // Those with no colour said can't be told apart.
        guard isAlike || goes.allSatisfy(\.isNumbers) || k == 2, goes.allSatisfy({ $0.outcomes.allSatisfy { !$0.labels.isEmpty || $0.number != nil } }) else { return nil }
        let shown = goes[0].outcomes.map(\.shown).filter { one in goes.allSatisfy { $0.outcomes.contains { $0.shown == one } } }
        guard !shown.isEmpty else { return nil }
        let ways = shown.map { one in (name: Array(repeating: one, count: k).joined(separator: ", "), tests: Array(repeating: { (outcome: Outcome) in outcome.shown == one }, count: k)) }
        return ChanceEvent(holds: { came in came.allSatisfy { $0.shown == came[0].shown } == isSame }, ways: ways, isRest: !isSame)
    }

    /// Two things that have to come up, one from each go.
    private func pair(_ a: [String], _ b: [String], isOrdered: Bool) -> ChanceEvent? {
        guard k == 2 else { return nil }
        let names = (a.joined(separator: " "), b.joined(separator: " "))
        let a1 = test(a, for: goes[0]), b2 = test(b, for: goes[1]), b1 = test(b, for: goes[0]), a2 = test(a, for: goes[1])
        if isOrdered || !isAlike {
            // Different things: which is which has to be plain ("a head and a 6").
            if let a1, let b2, isOrdered || a2 == nil || b1 == nil { return ChanceEvent(holds: { a1($0[0]) && b2($0[1]) }, ways: [("\(names.0), \(names.1)", [a1, b2])]) }
            if !isOrdered, let b1, let a2, a1 == nil || b2 == nil { return ChanceEvent(holds: { b1($0[0]) && a2($0[1]) }, ways: [("\(names.1), \(names.0)", [b1, a2])]) }
            if isOrdered { return nil }
        }
        guard let a1, let b2, let b1, let a2 else { return nil }
        let isApart = !goes[0].outcomes.contains { a1($0) && b1($0) } && !goes[1].outcomes.contains { a2($0) && b2($0) }
        return ChanceEvent(holds: { (a1($0[0]) && b2($0[1])) || (b1($0[0]) && a2($0[1])) }, ways: isApart ? [("\(names.0), \(names.1)", [a1, b2]), ("\(names.1), \(names.0)", [b1, a2])] : [])
    }

    /// "The red dice shows an even number and the blue dice shows a 5", "a head on the coin and a 6 on the dice".
    private func named(_ phrase: String) -> ChanceEvent? {
        func call(_ space: Space) -> String? {
            let thing: String
            switch space.kind {
            case .dice: thing = "(?:dice|die)"
            case .coin: thing = "coin"
            case .spinner: thing = "spinner"
            case .bag: thing = "(?:bag|box|jar)"
            case .cards, .pack: thing = "card"
            case .letters: return nil
            }
            if let name = space.name { return name.count == 1 ? "\\b\(thing) \(name)\\b" : "\\b\(name) \(thing)\\b" }
            return goes.filter { $0.kind == space.kind }.count == 1 ? "\\b\(thing)\\b" : nil
        }
        let calls = goes.map(call)
        guard k == 2, let one = calls[0], let two = calls[1], !isAlike || goes[0].name != nil else { return nil }
        func at(_ call: String) -> Range<String.Index>? { phrase.range(of: call, options: call.contains(" ") && call.hasSuffix("[A-Z]\\b") ? .regularExpression : [.regularExpression, .caseInsensitive]) }
        guard let first = at(one), let second = at(two) else { return nil }
        // Each half has one of them in it.
        for cut in Words.every(#",? (?:and|but) "#, in: phrase).indices {
            let matches = Patterns.expression(pattern: #",? (?:and|but) "#, options: [])?.matches(in: phrase, range: NSRange(phrase.startIndex..., in: phrase)) ?? []
            guard cut < matches.count, let range = Range(matches[cut].range, in: phrase) else { return nil }
            let isTurned = second.lowerBound < first.lowerBound
            let (early, late) = isTurned ? (second, first) : (first, second)
            guard early.upperBound <= range.lowerBound, late.lowerBound >= range.upperBound else { continue }
            var left = String(phrase[..<range.lowerBound]), right = String(phrase[range.upperBound...])
            left = left.replacingOccurrences(of: isTurned ? two : one, with: " ", options: [.regularExpression, .caseInsensitive])
            right = right.replacingOccurrences(of: isTurned ? one : two, with: " ", options: [.regularExpression, .caseInsensitive])
            guard let a = words(left), let b = words(right), let x = test(a, for: goes[isTurned ? 1 : 0]), let y = test(b, for: goes[isTurned ? 0 : 1]) else { continue }
            let tests = isTurned ? [y, x] : [x, y]
            return ChanceEvent(holds: { tests[0]($0[0]) && tests[1]($0[1]) }, ways: [("", tests)])
        }
        return nil
    }
}
