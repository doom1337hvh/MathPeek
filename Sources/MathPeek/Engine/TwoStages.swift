import Foundation

/// "P(A) = 0.6, P(B | A) = 0.3 and P(B | A′) = 0.5. Find P(B)": a tree diagram written as symbols. Those three say everything about the two events, so
/// whatever's asked about them comes from the four ends of the tree.
enum TwoStages {
    static func problem(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bP ?\( ?[A-Z] ?\| ?[A-Z]"#), input.count <= 400, !question.has(#"~|\b(?:independent|mutually|exclusive|normal\w*|test|hypothes\w*)\b"#) else { return nil }
        var text = question
        text.dropForms()
        let N = #"(0?\.\d+|\d+ ?/ ?\d+)(?!\d|\.\d)"#, event = #"([A-Z])( ?')?"#
        var one: (name: String, isNot: Bool, p: Expr)?, given: [(of: String, isNot: Bool, on: String, onNot: Bool, p: Expr)] = []
        func value(_ said: String) -> Expr? {
            let bare = said.replacingOccurrences(of: " ", with: "")
            guard let p = PaperText.value(bare.hasPrefix(".") ? "0" + bare : bare), Paper.size(p) >= 0, Paper.size(p) <= 1 else { return nil }
            return p
        }
        while let m = text.takeCased(#"\bP ?\( ?"# + event + #" ?\| ?"# + event + #" ?\) ?= ?"# + N) {
            guard let p = value(m[5]) else { return nil }
            given.append((m[1], !m[2].isEmpty, m[3], !m[4].isEmpty, p))
        }
        while let m = text.takeCased(#"\bP ?\( ?"# + event + #" ?\) ?= ?"# + N) {
            guard one == nil, let p = value(m[3]) else { return nil }
            one = (m[1], !m[2].isEmpty, p)
        }
        // The first event's chance, and the second's on each branch.
        guard let one, given.count == 2, given[0].on == one.name, given[1].on == one.name, given[0].onNot != given[1].onNot, given[0].of == given[1].of, given[0].of != one.name else { return nil }
        let A = one.name, B = given[0].of
        func flipped(_ p: Expr, _ isNot: Bool) -> Expr { isNot ? Paper.worked(.one - p) : p }
        let a = flipped(one.p, one.isNot), withA = given[0].onNot ? given[1] : given[0], withoutA = given[0].onNot ? given[0] : given[1]
        let b1 = flipped(withA.p, withA.isNot), b2 = flipped(withoutA.p, withoutA.isNot)
        func branch(_ isA: Bool, _ isB: Bool) -> (Expr, Expr) { (flipped(a, !isA), flipped(isA ? b1 : b2, !isB)) }
        func end(_ isA: Bool, _ isB: Bool) -> Expr { let (x, y) = branch(isA, isB); return Paper.worked(x * y) }
        func n(_ e: Expr) -> Expr { Paper.shown(e) }

        // What's asked.
        guard let ask = text.takeCased(#"\bP ?\( ?"# + event + #"(?: ?([|∩∪]) ?"# + event + #")? ?\)"#), text.takeCased(#"\bP ?\("#) == nil, text.isEmptyStory || { text.drop(#"\b(?:find|work out|calculate|determine|what|is|events?|two|the|probability|that|hence|and|are|such|(?-i:[A-Z]))\b"#); return !text.isLeft(#"[a-z0-9=<>]"#) }() else { return nil }
        func name(_ letter: String, _ isNot: Bool) -> String { letter + (isNot ? "′" : "") }
        let first = (ask[1], !ask[2].isEmpty), second = (ask[4], !ask[5].isEmpty)
        guard [A, B].contains(first.0), ask[3].isEmpty || [A, B].contains(second.0) && second.0 != first.0 else { return nil }
        func line(_ isA: Bool, _ isB: Bool) -> MathLine { let (x, y) = branch(isA, isB); return MathLine(parts: [.symbol("P(\(name(A, !isA)) ∩ \(name(B, !isB)))"), .multiply([n(x), n(y)]), n(end(isA, isB))]) }
        /// The chance of B (or of not B): both ways to it.
        func total(_ isB: Bool) -> (Expr, [Step]) {
            let sum = Paper.worked(end(true, isB) + end(false, isB))
            return (sum, [Step("Multiply along each branch that ends in \(name(B, !isB))", "\(A) either happens or it doesn't.", [line(true, isB), line(false, isB)]), Step("Add the two ways", "", [MathLine(parts: [.symbol("P(\(name(B, !isB)))"), .add([n(end(true, isB)), n(end(false, isB))]), n(sum)])])])
        }
        func told(_ label: String, _ value: Expr, _ steps: [Step]) -> Problem? { Paper.told("P(\(label))", value, unit: nil, decimals: true, steps, text: input) }

        switch ask[3] {
        case "":
            // (P(A) was said.)
            guard first.0 == B else { return nil }
            let (value, steps) = total(!first.1)
            return told(name(B, first.1), value, steps)
        case "∩":
            let isA = first.0 == A ? !first.1 : !second.1, isB = first.0 == B ? !first.1 : !second.1
            return told("\(name(first.0, first.1)) ∩ \(name(second.0, second.1))", end(isA, isB), [Step("Multiply along the branch", "", [line(isA, isB)])])
        case "∪":
            // Everything but the end where neither happens.
            let isA = first.0 == A ? !first.1 : !second.1, isB = first.0 == B ? !first.1 : !second.1
            let left = end(!isA, !isB), value = Paper.worked(.one - left), label = "\(name(first.0, first.1)) ∪ \(name(second.0, second.1))"
            return told(label, value, [Step("Find the only end that isn't in it", "", [line(!isA, !isB)]), Step("Take it from 1", "", [MathLine(parts: [.symbol("P(\(label))"), .add([.one, .multiply([.minusOne, n(left)])]), n(value)])])])
        default:
            // Backwards along the tree: P(A | B). (The other way round was said, or is one from it.)
            guard first.0 == A, second.0 == B else { return nil }
            let isA = !first.1, isB = !second.1
            let (sum, steps) = total(isB)
            guard Paper.size(sum) > 0 else { return nil }
            let value = Paper.worked(end(isA, isB) / sum), label = "\(name(A, first.1)) | \(name(B, second.1))"
            return told(label, value, steps + [Step("Divide by the chance of what's given", "P(\(label)) = P(\(name(A, first.1)) ∩ \(name(B, second.1))) ÷ P(\(name(B, second.1))).", [MathLine(parts: [.symbol("P(\(label))"), .multiply([n(end(isA, isB)), .power(n(sum), .minusOne)]), Engine.presentNumber(value, decimals: true).0])])])
        }
    }
}
