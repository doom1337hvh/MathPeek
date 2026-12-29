import Foundation

/// The counting itself, once it's known what there is and what has to happen.
extension SampleSpaces.Setup {
    func answer(_ ask: ChanceAsk, form: AnswerForm, text: String) -> Problem? {
        // "How many possible outcomes are there?"
        if ask.kind == .count, picks == 0, only == nil, combined == nil, Words.has(#"^(?:(?:different|possible) )*outcomes$|^possible$"#, ask.event), text.range(of: "outcomes", options: .caseInsensitive) != nil, spaces.allSatisfy({ [.dice, .coin, .spinner].contains($0.kind) && Set($0.outcomes.map(\.count)) == [1] }) {
            let sizes = spaces.flatMap { Array(repeating: $0.outcomes.count, count: $0.times) }
            guard (2...6).contains(sizes.count) else { return nil }
            return PlainAnswer.number(Rational(sizes.reduce(1, *)), sum: .multiply(sizes.map { .integer($0) }), [Step("Multiply how many ways each one can go", "Every way the first can go is with every way the next can go.")], form: form, text: text)
        }
        guard !(goesBack && isKept), ask.kind != .count, ask.kind != .expectedGap else { return nil }
        var goes: [Space] = [], isDependent = false, times = 1
        let isRolled = { (space: Space) in [.dice, .coin, .spinner].contains(space.kind) }
        if spaces.count == 1 {
            let space = spaces[0]
            if isRolled(space) {
                guard picks == 0 else { return nil }
                if ask.kind == .probability { guard space.times <= 6 else { return nil }; goes = Array(repeating: space, count: space.times) } else { goes = [space]; times = space.times }
            } else {
                var k = max(picks, 1)
                if ask.kind == .probability, space.times > 1 { guard goesBack, picks <= 1, space.times <= 6 else { return nil }; k = space.times } else { times = space.times }
                // One after another with nothing said about putting it back: not known.
                guard k <= 5, k == 1 || isTogether || goesBack || isKept else { return nil }
                isDependent = k > 1 && !goesBack
                guard k == 1 || !space.isScaled, !isDependent || k <= space.total else { return nil }
                goes = Array(repeating: space, count: k)
            }
        } else {
            guard spaces.count <= 3 else { return nil }
            if spaces.contains(where: { !isRolled($0) }) {
                // From bags, one each. (A bag and a dice: one of each too, where just one's taken.)
                let bags = spaces.filter { !isRolled($0) }.count
                guard fromEach ? picks <= bags || picks == 1 : picks == bags, !spaces.contains(where: \.isScaled) || true, only == nil else { return nil }
            } else { guard picks == 0 else { return nil } }
            goes = spaces
            if ask.kind == .probability { guard spaces.allSatisfy({ $0.times == 1 }) else { return nil } }
            else if Set(spaces.map(\.times)).count == 1 { times = spaces[0].times } else {
                // "A coin is thrown 60 times and a dice is rolled 60 times. How many sixes …"
                let fits = spaces.filter { EventReader(goes: [$0], combined: nil).event(ask.event) != nil }
                guard fits.count == 1 else { return nil }
                goes = fits; times = fits[0].times
            }
            if ask.kind != .probability, goes.count > 1, combined == nil, let one = single(ask.event) { goes = [one] }
        }
        let reader = EventReader(goes: goes, combined: combined)
        guard let event = reader.event(ask.event) else { return nil }
        var given: ChanceEvent?
        if let said = only { guard goes.count == 1, ask.given == nil else { return nil }; given = reader.event(said) } else if ask.kind == .probability, let said = ask.given { given = reader.event(said) }
        if only != nil || (ask.kind == .probability && ask.given != nil) { guard given != nil, ask.kind == .probability else { return nil } }

        // Everything that could come up, gone through.
        guard goes.reduce(1.0, { $0 * Double($1.outcomes.count) }) <= 60_000 else { return nil }
        var all = 0, fits = 0, shown: [[Outcome]] = []
        func go(_ so: [Outcome], _ gone: [Int], _ weight: Int) {
            let at = so.count
            if at == goes.count {
                if let given, !given.holds(so) { return }
                all += weight
                if event.holds(so) { fits += weight; if shown.count <= 200 { shown.append(so) } }
                return
            }
            for (index, outcome) in goes[at].outcomes.enumerated() {
                let left = outcome.count - (isDependent ? gone.filter { $0 == index }.count : 0)
                if left > 0 { go(so + [outcome], gone + [index], weight * left) }
            }
        }
        go([], [], 1)
        guard all > 0, let chance = Rational.make(fits, all) else { return nil }
        // Something that can't happen is only an answer where that's plainly the question: "getting a 7".
        if fits == 0 { guard goes.count == 1, goes[0].isNumbers, ask.kind == .probability, given == nil, !Words.has(#"\band\b|\bbut\b"#, ask.event) else { return nil } }

        var steps: [Step] = [], sum: Expr
        if goes.count == 1 { (steps, sum) = counted(goes[0], event, given, fits: fits, all: all, shown: shown, only: only, asked: ask.event) }
        else if let given {
            guard let one = byWays(goes, event, isDependent, given: given, chance) ?? (isDependent && goes.count == 2 ? afterFirst(goes[0], event, given, chance) : nil) ?? byCounting(goes, fits: fits, all: all, shown: shown, isGiven: true, asked: ask.event) else { return nil }
            (steps, sum) = one
        } else {
            guard let one = byWays(goes, event, isDependent, given: nil, chance) ?? byCounting(goes, fits: fits, all: all, shown: shown, isGiven: false, asked: ask.event) else { return nil }
            (steps, sum) = one
        }
        if ask.kind == .probability {
            // Counted out: the one number still has to go over the other.
            if fits > 0, steps.last?.title == "Count the ones that fit" { steps.append(Step("Put one over the other", "How many fit goes on top, and how many there are on the bottom.", [Self.lowest(sum, chance)])) }
            return PlainAnswer.chance(chance, sum: sum, steps, form: form, text: text)
        }
        // How many times it's expected.
        guard times >= 2, let expected = chance * Rational(times) else { return nil }
        let line = PlainAnswer.fraction(chance.numerator, chance.denominator)
        // (A coin has nothing to count.)
        if goes.count == 1, goes[0].kind == .coin { steps = [Step("Find the chance each time", "A fair coin: heads and tails are equally likely.", [Self.lowest(sum, chance)])] }
        else { steps.append(Step("Find the chance each time", "How many fit, out of how many there are.", [Self.lowest(sum, chance)])) }
        if ask.kind == .expected {
            return PlainAnswer.number(expected, sum: .integer(times) * line, steps + [Step("Multiply by how many times", "It's done \(times) times, so expect that share of them.")], form: form, text: text)
        }
        guard let words = ask.given?.split(separator: " "), words.count == 2, let seen = Int(words[1]), seen <= times, let gap = words[0] == "more" ? Rational(seen) - expected : expected - Rational(seen), gap.numerator >= 0 else { return nil }
        let e = PlainAnswer.decimal(expected)
        return PlainAnswer.number(gap, sum: words[0] == "more" ? .integer(seen) - e : e - .integer(seen),
                                  steps + [Step("Find how many are expected", "Multiply the chance by the \(times) times it's done.", [MathLine(.integer(times) * line, e)]), Step("Compare with what happened", "Take the smaller number from the bigger one.")], form: form, text: text)
    }

    /// For how many times something's expected: the one thing it could be about.
    private func single(_ event: String) -> Space? {
        guard Set(spaces.map(\.kind)).count > 1 else { return nil }
        let fits = spaces.filter { EventReader(goes: [$0], combined: nil).event(event) != nil }
        return fits.count == 1 ? fits[0] : nil
    }

    /// One go: how many fit, out of how many there are.
    private func counted(_ space: Space, _ event: ChanceEvent, _ given: ChanceEvent?, fits: Int, all: Int, shown: [[Outcome]], only: String?, asked: String) -> ([Step], Expr) {
        var steps: [Step] = []
        let words = space.outcomes.count <= 8 && !space.isNumbers && space.kind != .letters && space.kind != .coin
        if given != nil {
            steps.append(Step("Count only the ones it could be", "It's known that it's one of these, so the others don't count: that leaves \(all).").hinted(nil, "It's already known to be one of these, so leave the others out. How many could it be?"))
        } else if space.isScaled {
            steps.append(Step("Count the parts", space.outcomes.map { "\($0.count) \($0.shown)" }.joined(separator: " + ") + " makes \(all) equal parts.").hinted(nil, "Think of them all as equal parts. How many parts are there altogether?"))
        } else if words {
            steps.append(Step("Count them all", space.outcomes.map { "\($0.count) \($0.shown)" }.joined(separator: " + ") + " makes \(all).").hinted(nil, "Add up how many there are of each kind."))
        } else {
            steps.append(Step("Count them all", space.kind == .coin ? "A coin can land 2 ways." : "There are \(all), all equally likely.").hinted(nil, space.kind == .coin ? "How many ways can it land?" : "How many different ones could come up? They're all equally likely."))
        }
        let names = shown.flatMap { $0 }.flatMap { outcome in Array(repeating: outcome.shown, count: words ? 1 : outcome.count) }
        let how = space.kind == .pack && given == nil ? "Every suit has one card of each kind. There are 4 suits, with 13 cards in each." : Self.reminder(asked)
        if fits == 0 { steps.append(Step("Count the ones that fit", "None of them does, so it's impossible.").hinted(nil, how)) }
        else if words { steps.append(Step("Count the ones that fit", shown.flatMap { $0 }.map { "\($0.count) \($0.shown)" }.joined(separator: " + ") + (shown.count > 1 ? " makes \(fits)." : ".")).hinted(nil, how)) }
        else if names.count <= 16 { steps.append(Step("Count the ones that fit", names.joined(separator: ", ") + ": that's \(fits).").hinted(nil, how)) }
        else { steps.append(Step("Count the ones that fit", "There are \(fits).").hinted(nil, how)) }
        return (steps, PlainAnswer.fraction(fits, all))
    }

    /// "3/6 = 1/2", or only "3/5" where that's as simple as it goes.
    static func lowest(_ sum: Expr, _ chance: Rational) -> MathLine {
        let least = PlainAnswer.fraction(chance.numerator, chance.denominator)
        return Format.text(sum) == Format.text(least) ? MathLine(least) : MathLine(sum, least)
    }

    /// How to go about counting them, with what the word that decides it means.
    private static func reminder(_ asked: String) -> String {
        for (pattern, fact) in [(#"\bprimes?\b"#, "A prime number has exactly two factors, so 1 isn't prime."), (#"\bsquare\b"#, "A square number is a whole number times itself."),
                                (#"\bcube\b"#, "A cube number is a whole number times itself, and times itself again."), (#"\bfactors?\b"#, "A factor goes into it exactly. 1 and the number itself count too."),
                                (#"\bmultiples?\b"#, "The multiples of a number are its times table."), (#"\bor equal to\b|\bat (?:least|most) \d"#, "This time the number itself counts too."),
                                (#"\bthan \d"#, "The number after “than” doesn't count itself.")] where Words.has(pattern, asked) { return fact + " Count each one that fits." }
        return "Go through them one at a time and count each one that fits."
    }

    /// Two taken one after the other, when it's known what the first was: only what's left counts.
    private func afterFirst(_ space: Space, _ event: ChanceEvent, _ given: ChanceEvent, _ chance: Rational) -> ([Step], Expr)? {
        var left: (fits: Int, all: Int)?
        for (at, first) in space.outcomes.enumerated() {
            let next = space.outcomes.indices.map { (space.outcomes[$0], space.outcomes[$0].count - ($0 == at ? 1 : 0)) }.filter { $0.1 > 0 }
            let known = next.filter { given.holds([first, $0.0]) }
            if known.isEmpty { continue }
            // (Only where what's known is about the first one, and it leaves the same whichever that was.)
            guard known.count == next.count else { return nil }
            let one = (fits: next.filter { event.holds([first, $0.0]) }.reduce(0) { $0 + $1.1 }, all: next.reduce(0) { $0 + $1.1 })
            guard left == nil || left! == one else { return nil }
            left = one
        }
        guard let left, left.fits > 0, Rational.make(left.fits, left.all) == chance else { return nil }
        return ([Step("See what's left after the first one", "It isn't put back, so there are \(left.all) left.").hinted(nil, "The first one isn't put back. How many does that leave to pick from?"),
                 Step("Count the ones that fit", "\(left.fits) of those \(left.all).").hinted(nil, "Only count what's still there now that the first one has gone.")], PlainAnswer.fraction(left.fits, left.all))
    }

    /// Several goes, counted out of every pair there could be.
    private func byCounting(_ goes: [Space], fits: Int, all: Int, shown: [[Outcome]], isGiven: Bool, asked: String) -> ([Step], Expr)? {
        let isEven = goes.allSatisfy { $0.outcomes.allSatisfy { $0.count == 1 } }
        var steps: [Step] = []
        let sizes = goes.map { String($0.total) }.joined(separator: " × ")
        if isGiven { steps.append(Step("Count only the ones it could be", "\(all) of them fit what's known already.").hinted(nil, "Leave out every \(goes.count == 2 ? "pair" : "result") that doesn't fit what's already known.")) }
        else if all == goes.reduce(1, { $0 * $1.total }) { steps.append(Step("Count them all", "\(sizes) = \(all) equally likely \(goes.count == 2 ? "pairs" : "results").").hinted(nil, "Every result of one goes with every result of the other\(goes.count == 2 ? "" : "s"), so multiply how many each has.")) }
        else { steps.append(Step("Count them all", "There are \(all) equally likely ways, with one fewer each time.").hinted(nil, "Multiply how many there are to pick from each time. Nothing goes back, so it's one fewer each time.")) }
        let names = shown.map { "(" + $0.map(\.shown).joined(separator: ", ") + ")" }
        steps.append(Step("Count the ones that fit", isEven && names.count <= 18 ? names.joined(separator: ", ") + ": that's \(fits)." : "\(fits) of them do.").hinted(nil, isEven && goes.count == 2 && goes.allSatisfy { $0.isNumbers && $0.outcomes.count > 1 } ? "Work through the first number in order. The same two numbers the other way round make a different pair." : "List them in order, so that none is missed or counted twice."))
        return (steps, PlainAnswer.fraction(fits, all))
    }

    /// Several goes, by multiplying along each way it can happen and adding the ways up.
    private func byWays(_ goes: [Space], _ event: ChanceEvent, _ isDependent: Bool, given: ChanceEvent?, _ chance: Rational) -> ([Step], Expr)? {
        guard !event.isWorkedOut else { return nil }
        // Given what the first was: only the second one's fraction is left.
        if let given {
            guard goes.count == 2, let known = given.ways.first, given.ways.count == 1 || given.ways.isEmpty, event.ways.count >= 1 else { return nil }
            _ = known
            return nil
        }
        guard !event.ways.isEmpty else { return nil }
        /// One way's fractions, with one fewer to take from each time where nothing goes back.
        func product(_ tests: [ChanceTest]) -> (expr: Expr, value: Rational)?? {
            var factors: [Expr] = [], value = Rational(1)
            for (at, test) in tests.enumerated() {
                let space = goes[at], outcomes = space.outcomes
                var top = outcomes.filter(test).reduce(0) { $0 + $1.count }, bottom = space.total
                if isDependent {
                    for before in tests[..<at] {
                        let came = outcomes.filter(before)
                        if came.allSatisfy(test) { top -= 1 } else if came.contains(where: test) { return .none }
                    }
                    bottom -= at
                }
                guard top > 0, bottom > 0 else { return .some(nil) }
                guard let part = Rational.make(top, bottom), let next = value * part else { return .none }
                factors.append(PlainAnswer.fraction(top, bottom)); value = next
            }
            return .some((factors.count == 1 ? factors[0] : .multiply(factors), value))
        }
        var ways: [(name: String, expr: Expr, value: Rational)] = []
        for way in event.ways { guard let one = product(way.tests) else { return nil }; if let one { ways.append((way.name, one.expr, one.value)) } }
        guard !ways.isEmpty || event.isRest else { return nil }
        var sum = Rational(0)
        for way in ways { guard let next = sum + way.value else { return nil }; sum = next }
        guard let value = event.isRest ? Rational(1) - sum : sum, value == chance else { return nil }
        var steps: [Step] = []
        let how = isDependent ? "Multiply the chances. Nothing goes back, so there's one fewer to pick from each time." : (goes.count > 1 && goes[0].kind == .bag && spaces.count == 1 ? "Multiply the chances. It goes back each time, so they stay the same." : "One doesn't change the other, so multiply their chances.")
        guard !ways.isEmpty else { return nil }
        let isEven = ways.count > 3 && ways.allSatisfy { $0.value == ways[0].value }
        guard isEven || ways.count <= 6 else { return nil }
        var total: Expr = isEven ? .integer(ways.count) * ways[0].expr : (ways.count == 1 ? ways[0].expr : .add(ways.map(\.expr)))
        func written(_ value: Rational) -> Expr { PlainAnswer.fraction(value.numerator, value.denominator) }
        if ways.count == 1 {
            if event.isRest {
                steps.append(Step("Find the chance it doesn't happen", "That's \(ways[0].name.hasPrefix("none ") ? "“not \(ways[0].name.dropFirst(5))” every time" : ways[0].name). \(how)", [MathLine(ways[0].expr, written(ways[0].value))]))
                steps.append(Step("Take it from 1", "It either happens or it doesn't, so what's left is the chance that it does."))
            } else { steps.append(Step("Multiply the chances", how.replacingOccurrences(of: "Multiply the chances. ", with: ""))) }
        } else {
            let kind = event.isRest ? "doesn't happen" : "can happen"
            steps.append(Step(isEven ? "Find the chance of one way it \(kind)" : "Find each way it \(kind)", how, (isEven ? [ways[0]] : ways).map { MathLine(parts: [.symbol("P(\($0.name))"), $0.expr, written($0.value)]) }))
            steps.append(isEven ? Step("Count how many ways there are", "There are \(ways.count), each with the same chance.").hinted(nil, "They all have that same chance, so multiply it by how many ways there are." + (event.isRest ? " Then take it from 1." : ""))
                : Step("Add them up", "They can't happen together, so add their chances.", event.isRest ? [MathLine(.add(ways.map { written($0.value) }), written(sum))] : []))
            if event.isRest, !isEven { steps.append(Step("Take it from 1", "It either happens or it doesn't, so what's left is the chance that it does.")) }
        }
        if event.isRest { total = .integer(1) - total }
        return (steps, total)
    }
}
