import Foundation

/// Something used up a bit at a time: "A shop has 120 shirts. It sells 45% of them on Monday and 1/3 of the rest on Tuesday."
/// What there is after each step is kept as so many times the start, and a number more or less, so what's
/// left, what fraction that is, and what there was to start with are all read from the same working.
enum StageWords {
    typealias Unit = NumberWords.Unit

    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static func said(_ value: Rational, _ unit: Unit = .none) -> String { NumberWords.said(value, unit) }

    private static let losing = #"(?:sells?|sold|spends?|spent|gives?(?: away)?|gave(?: away)?|eats?|ate|uses?|used|leaves?|left|gets? off|got off|loses?|lost|takes?(?: out| away| off)?|took(?: out| away| off)?|pours?(?: out| away)?|poured(?: out| away)?|throws? away|threw away|drinks?|drank|donates?|donated|pays?|paid|reads?|cuts? off|removes?|removed|walks? out|goes? home|went home|breaks?|broke|plants?|planted|posts?|posted|delivers?|delivered)"#
    private static let gaining = #"(?:gets? on|got on|joins?|joined|buys?|bought|adds?|added|receives?|received|finds?|found|arrives?|arrived|picks?|picked|enters?|entered|bakes?|baked)"#
    private static let share = #"(?:\d+/\d+|\d+(?:\.\d+)?%)"#
    /// What a part can be a part of: all there was, or what's still there.
    private static let restOf = #"(?: of (?:the |what (?:is|was|he|she|they|it|has|have|had|remains?|remained) ?(?:has|have|had|is|was)? ?|his |her |its |their |these |those )?(?:rest|remainder|remaining|left)\b(?: (?:of (?:the|his|her|their|it|them)|over)\b)?(?: (?!on\b|to\b|for\b|in\b|at\b)[a-z]+)?)"#

    /// Whether two amounts can be added as they are: things counted, or both in the same unit.
    private static func isAlike(_ a: Unit, _ b: Unit) -> Bool {
        func isCounted(_ unit: Unit) -> Bool { switch unit { case .none, .count: true; default: false } }
        return a == b || isCounted(a) && isCounted(b)
    }

    private struct Change { var isUp: Bool, share: Rational?, amount: Telling.Amount?, said: String, isOfRest: Bool }

    static func problem(_ given: NumberQuestion) -> Problem? {
        guard has(#"\d/\d|\d%"#, given.text), has(#"\b(?:left|remain\w*|now|keeps?|start\w*|still|originally|begin\w*|beginning|at first|initially)\b"#, given.text), !has(#"\b(?:interest|invest\w*|price|prices|value|ratio|litres? per|per cent of the total)\b"#, given.text) else { return nil }
        var question = given
        question.text = ShareWords.numbered(question.text)
        question.takeAccuracy()
        var sentences = NumberQuestion.sentences(question.text)
        // "What fraction of the £240 does he keep?": of all there was.
        if let last = sentences.last, let found = groups(#" of the (£?\d+(?:\.\d+)?)\b"#, in: last), sentences.dropLast().contains(where: { $0.contains(found[1]) }) { sentences[sentences.count - 1] = last.replacingOccurrences(of: found[0], with: " of the total") }
        guard sentences.count >= 2, let asked = sentences.popLast(), has(#"^(?:so,? |hence,? )?(?:\#(PercentWords.ask)|what fraction|what percentage|how much|how many)\b"#, asked), !has(#"\d|\b(?:more|less|fewer|than|each|ratio|difference|altogether|not|n't|average|mean)\b"#, asked) else { return nil }

        // The start, where it's told.
        var start: Telling.Amount?, owner = "", opening = ""
        if let found = groups(#"^((?:[A-Z][a-z]+|there|an?|the|in an?|on an?)\b[^.\d£%/]*?)\b(?:has|had|have|are|were|is|was|contains?|contained|earns?|earned|bakes?|baked|makes?|made|weighs?|gets?|got|wins?|won|picks?|picked|buys|bought|holds?|held)\b([^.%/]*)[.]?$"#, in: sentences[0]), has(#"\d"#, sentences[0]), !has(share, sentences[0]) {
            var telling = Telling(found[2])
            guard let amount = telling.takeAmount(), !telling.has(#"\d"#), telling.isSpent(allowing: "a|an") else { return nil }
            start = amount; opening = sentences[0]; owner = found[1].trimmingCharacters(in: .whitespaces)
            sentences.removeFirst()
        }
        // Each change, in the order it's told.
        var changes: [Change] = [], end: Telling.Amount?, before = "", others: Set<String> = [], things = opening
        for sentence in sentences {
            // (A new sentence says what happens for itself.)
            before = ""
            // "Jo has some money.", "A tank is full of water.": nothing counted yet.
            if changes.isEmpty, start == nil, !has(#"[\d%]"#, sentence), has(#"\b(?:has|had|have|is|are|was|were|wins?|won|earns?|gets?|got)\b"#, sentence), Telling(sentence).isSpent(allowing: "gets?|full") { things += " " + sentence; continue }
            // "He now has £36 left.", "There are 24 left.", "He now has 120 sheep."
            if let found = groups(#"^(?:(?:finally|in the end),? )?(?:he|she|it|they|there|[A-Z][a-z]+) now (?:has|have|is|are) ([^,%/]*?\d[^,%/]*?)[.]?$"#, in: sentence).flatMap({ has(#"\b(?:left|remain\w*|over|now)\b"#, $0[1]) ? nil : $0 }) ?? groups(#"^(?:now |finally,? )?((?:£|\d)[^,%/]*?) (?:is|are|remains?|was|were)(?: now| still)?(?: (?:left|remaining|left over))?(?: (?:in|on|at) (?:the|his|her) [a-z]+)?[.]?$"#, in: sentence).flatMap({ has(#"\b(?:left|remain\w*)\b"#, sentence) ? $0 : nil })
                ?? groups(#"^(?:(?:then|finally|now|in the end|at the end|after this|after that),? )?(?:he|she|it|they|there|[A-Z][a-z]+|this|that)(?: (?:shop|class|bus|train|box|bag|tank|bottle))? (?:now |then |still )?(?:has|have|had|is|are|was|were|leaves|left) (?:now |then |still |only )?([^,%/]*?\d[^,%/]*?)(?: (?:left|remaining|now|left over|over))+(?: (?:in|on|at) (?:the|his|her|it)(?: [a-z]+)?)?[.]?$"#, in: sentence) {
                var telling = Telling(found[1])
                guard end == nil, start == nil, let amount = telling.takeAmount(), !telling.has(#"\d"#), telling.isSpent() else { return nil }
                end = amount; things += " " + sentence
                continue
            }
            guard end == nil, has("\\b(?:\(losing)|\(gaining))\\b", sentence) else { return nil }
            // One change to a clause: cut at each comma, "and" or "then" that's followed by another.
            let joint = #"(?:, | )?(?:,|;|\band then\b|\bthen\b|\band\b|\bbut\b) ?(?=(?:then )?(?:(?:he|she|it|they|[A-Z][a-z]+|the [a-z]+|another|a further) )?(?:also |then )?(?:(?:\#(losing)|\#(gaining)) )?(?:another |a further |the |£)?\d)"#
            let marked = sentence.replacingOccurrences(of: joint, with: "¦", options: [.regularExpression, .caseInsensitive])
            // ("She then buys 20": who, by itself, is no change.)
            for clause in marked.components(separatedBy: "¦") where has(#"[a-z\d]"#, clause) && !has(#"^ *(?:he|she|it|they|(?-i:[A-Z])[a-z]+) *$"#, clause) {
                guard let change = read(clause, &before, changes, others: &others, things: &things) else { return nil }
                changes.append(change)
            }
        }
        guard (1...4).contains(changes.count), changes.contains(where: { $0.share != nil }), changes.contains(where: { !$0.isUp }) else { return nil }
        // (One part of one thing is a plainer question, answered elsewhere.)
        let unit = start?.unit ?? end?.unit ?? changes.compactMap { $0.amount?.unit }.first ?? .none
        guard changes.allSatisfy({ change in change.amount.map { isAlike($0.unit, unit) } ?? true }) else { return nil }

        // so many starts, and so much more.
        var times = Rational(1), more = Rational(0), rows: [(Change, Rational, Rational)] = []
        for (index, change) in changes.enumerated() {
            if let share = change.share {
                guard share.double < 1, !change.isUp else { return nil }
                if change.isOfRest {
                    guard let keep = Rational(1) - share, let a = times * keep, let b = more * keep else { return nil }
                    (times, more) = (a, b)
                } else {
                    // ("1/4 of the passengers", after some have got on, could be of either.)
                    guard index == 0 || more.isZero, let a = times - share else { return nil }
                    times = a
                }
            } else if let amount = change.amount {
                guard let b = change.isUp ? more + amount.value : more - amount.value else { return nil }
                more = b
            }
            rows.append((change, times, more))
        }
        guard times.numerator > 0 else { return nil }

        // What's asked: whose it is, and of what.
        let wantsStart = has(#"\b(?:start|to begin with|at first|originally|original|initially|beginning|before)\b"#, asked) || end != nil && !has(#"\b(?:left|remain\w*|now|keeps?|still|fraction|percentage)\b"#, asked) && has(#"^(?:how much (?:is|are|was|were)|\#(PercentWords.ask)) (?:his|her|their|the) (?:total )?[a-z]+(?: [a-z]+)?[.?]?$"#, asked), wantsShare = has(#"\b(?:what|which|the) (?:fraction|percentage)\b"#, asked)
        guard wantsStart || has(#"\b(?:left|remains?|remaining|remained|now|keeps?|still)\b"#, asked) else { return nil }
        let named = PercentWords.words(asked).subtracting(["how", "many", "much", "left", "remain", "remaining", "remains", "now", "keep", "keeps", "still", "there", "are", "is", "has", "have", "he", "she", "it", "they", "doe", "do", "did", "what", "fraction", "percentage", "work", "out", "find", "calculate", "number", "amount", "start", "with", "begin", "beginning", "originally", "original", "first", "at", "over", "was", "were", "be", "will", "initially", "before", "which", "money", "at", "total", "read", "eat", "spend", "sell", "use", "drink", "give", "give", "to"])
        guard named.isDisjoint(with: others), named.isSubset(of: PercentWords.words(things + " " + owner)) else { return nil }
        // (Only one person's: "Tom has 40 sweets. Sue gives him 1/4 of hers.")
        func letter(_ change: Change) -> String { change.share != nil ? change.said : "\(change.isUp ? "+" : "−") \(change.said)" }

        var steps: [Step] = [], form = question.form
        /// What part is left, told as a share of the start.
        func parts() -> [Step]? {
            var left = Rational(1), lines: [MathLine] = []
            for change in changes {
                guard let share = change.share else { return nil }
                let isPercent = changes.allSatisfy { $0.said.contains("%") }
                func plain(_ size: Rational) -> String { isPercent ? NumberWords.written((size * Rational(100)) ?? size) + "%" : Format.number(.exact(size)) }
                guard let next = change.isOfRest ? (Rational(1) - share).flatMap({ $0 * left }) : left - share else { return nil }
                lines.append(change.isOfRest && left != Rational(1) ? line("\(plain((Rational(1) - share)!)) × \(plain(left))", plain(next)) : line("\(plain(left)) − \(plain(share))", plain(next)))
                left = next
            }
            return [Step("Find what part is left each time", changes.dropFirst().contains(where: \.isOfRest) ? "Taking \(changes.last { $0.isOfRest }?.said ?? "") of the rest leaves the other part of what was there." : "Each one is a part of what there was at the start, so take them off one at a time.", lines)]
        }
        if wantsShare {
            guard !wantsStart, more.isZero, let lead = parts() else { return nil }
            steps = lead
            if has(#"\bpercentage\b"#, asked) {
                guard let percent = times * Rational(100), let answer = NumberWords.answer(.exact(percent), .percent, form, steps: &steps) else { return nil }
                return NumberWords.told("the percentage left", answer, steps)
            }
            form.isFraction = true
            guard let answer = NumberWords.answer(.exact(times), .none, form, steps: &steps) else { return nil }
            return NumberWords.told("the fraction left", answer, steps)
        }
        if wantsStart {
            guard start == nil, let end, isAlike(end.unit, unit) else { return nil }
            // Backwards, undoing the last change first; or all at once, where they're all parts.
            if more.isZero, let lead = parts() {
                guard let first = end.value / times else { return nil }
                steps = lead + [Step("Divide to find all of it", "\(said(end.value, unit)) is what's left.", [line("\(said(end.value, unit)) ÷ \(changes.allSatisfy { $0.said.contains("%") } ? NumberWords.written(times) : "(\(Format.number(.exact(times))))")", said(first, unit))]).hinted(nil, "\(said(end.value, unit)) is what's left, and you know what part of it all that is. Divide by that part.")]
                guard let answer = NumberWords.answer(.exact(first), unit, form, steps: &steps) else { return nil }
                return NumberWords.told("how much there was to start with", answer, steps)
            }
            guard let first = (end.value - more).flatMap({ $0 / times }), first.numerator > 0, changes.dropFirst().allSatisfy({ $0.share == nil || $0.isOfRest }) else { return nil }
            var there = end.value
            for change in changes.reversed() {
                if let share = change.share {
                    guard let keep = Rational(1) - share, let whole = there / keep else { return nil }
                    steps.append(Step("Undo taking \(change.said)", "\(said(there, unit)) is the \(change.said.contains("%") ? NumberWords.written((keep * Rational(100))!) + "%" : Format.number(.exact(keep))) that was left.", [line("\(said(there, unit)) ÷ \(change.said.contains("%") ? NumberWords.written(keep) : "(\(Format.number(.exact(keep))))")", said(whole, unit))]).hinted(nil, "With \(change.said) gone, what part was left? \(said(there, unit)) is that part, so divide by it."))
                    there = whole
                } else if let amount = change.amount {
                    guard let whole = change.isUp ? there - amount.value : there + amount.value, whole.numerator > 0 else { return nil }
                    steps.append(Step(change.isUp ? "Take off what was added" : "Add back what went", "You know what there was at the end, so go backwards and do the opposite.", [line("\(said(there, unit)) \(change.isUp ? "−" : "+") \(said(amount.value, unit))", said(whole, unit))]))
                    there = whole
                }
            }
            guard there == first, let answer = NumberWords.answer(.exact(first), unit, form, steps: &steps) else { return nil }
            return NumberWords.told("how much there was to start with", answer, steps)
        }
        guard let start, end == nil else { return nil }
        var there = start.value
        for (change, a, b) in rows {
            guard let next = (a * start.value).flatMap({ $0 + b }), next.numerator >= 0 else { return nil }
            // (Half a shirt can't be sold.)
            if case .count = unit { guard next.isInteger else { return nil } }
            if let share = change.share {
                let from = change.isOfRest ? there : start.value
                guard let gone = from * share else { return nil }
                steps.append(Step("Take off \(change.said)\(change.isOfRest && there != start.value ? " of what's left" : "")", NumberWords.ofWay(change.said) + " Then take it off.", [line("\(change.said) × \(said(from, unit))", said(gone, unit)), line("\(said(there, unit)) − \(said(gone, unit))", said(next, unit))]))
            } else if let amount = change.amount {
                steps.append(Step(change.isUp ? "Add on the \(said(amount.value, unit))" : "Take off the \(said(amount.value, unit))", there == start.value ? "Follow the story one change at a time." : "Use what's there now, not what there was at the start.", [line("\(said(there, unit)) \(change.isUp ? "+" : "−") \(said(amount.value, unit))", said(next, unit))]))
            }
            there = next
        }
        guard let answer = NumberWords.answer(.exact(there), unit, form, steps: &steps) else { return nil }
        return NumberWords.told("how much is left", answer, steps)
    }

    /// One change: "It sells 45% of them on Monday", "1/3 of the rest on Tuesday", "15 people get on".
    private static func read(_ clause: String, _ before: inout String, _ changes: [Change], others: inout Set<String>, things: inout String) -> Change? {
        var rest = Telling(clause.trimmingCharacters(in: CharacterSet(charactersIn: " .,")))
        guard !has(#"n't\b|\b(?:not|each|every|per|more than|less than|times|twice|saves?|keeps?)\b"#, rest.text) else { return nil }
        let isLosing = has("\\b\(losing)\\b", rest.text), isGaining = has("\\b\(gaining)\\b", rest.text)
        // ("24 lambs are born", "3 more are broken": something happens that isn't one of the words known here.)
        guard !(isLosing && isGaining), isLosing || isGaining || has(#"^(?:(?:a further|another|the) )?[£\d]"#, rest.text) && !has(#"\b(?:is|are|was|were|been|[a-z]{2,}ed)\b"#, rest.text) else { return nil }
        let kind = isLosing ? "−" : isGaining ? "+" : before
        guard !kind.isEmpty else { return nil }
        before = kind
        var change = Change(isUp: kind == "+", share: nil, amount: nil, said: "", isOfRest: false)
        if let found = rest.take("(?<![\\d./])(\(share))\(restOf)", leaving: "§") {
            guard let size = NumberWords.size(found[1]) else { return nil }
            change.share = size; change.said = found[1]; change.isOfRest = true
            things += " " + found[0]
        } else if let found = rest.take(#"(?<![\d./])(\#(share))(?: of (?:(?:the|a|an|his|her|its|their|these|those|all|my|this|it|them) ?)*(?:(?!on\b|to\b|for\b|in\b|at\b|by\b)[a-z]+)?(?: (?:in|from) (?:the|a|his|her) [a-z]+)?)?(?! of\b)"#, leaving: "§") {
            guard let size = NumberWords.size(found[1]), !has(#"\b(?:rest|remainder|remaining|left|remains)\b"#, found[0]) else { return nil }
            change.share = size; change.said = found[1]
            // "1/3 of the red ones": of only some of them.
            let of = PercentWords.words(found[0].replacingOccurrences(of: found[1], with: ""))
            guard changes.isEmpty && things.isEmpty || of.isEmpty || !of.isDisjoint(with: PercentWords.words(things)) || !of.isDisjoint(with: ["money", "them", "it", "these", "those", "amount", "total"]) else { return nil }
            things += " " + found[0]
        } else {
            guard let amount = rest.takeAmount() else { return nil }
            change.amount = amount; change.said = amount.said
            things += " " + amount.noun
        }
        guard !rest.has(#"[\d%/]"#), rest.isSpent(allowing: "then|also|next|first|second|third|last|another|further|gives?|gave|sells?|sold|spends?|spent|loses?|lost|takes?|removed?|removes|adds?|added|day|more|left|after|after that|other|others") else { return nil }
        if rest.has(#"\bother"#), !rest.has(#"\bto (?:the |his |her )?other"#) { return nil }
        // Who or what it goes to: not whose it was.
        for found in NumberQuestion.every(#"\b(?:to|for|on|in|at|with|by) (?:his |her |the |a |an |their |its )?([a-z]+(?: [a-z]+)?)"#, in: rest.text) { others.formUnion(PercentWords.words(found[1])) }
        return change
    }
}
