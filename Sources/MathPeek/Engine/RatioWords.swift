import Foundation

/// Ratios: written in their simplest form with units, decimals or fractions in them; a missing
/// number in two equal ratios; two ratios joined into one; and something shared in a ratio, where
/// the amount told is all of it, one share, or the difference between two, and so is what's asked.
enum RatioWords {
    typealias Unit = NumberWords.Unit

    private static func has(_ pattern: String, _ text: String) -> Bool { NumberQuestion.has(pattern, text) }
    private static func groups(_ pattern: String, in text: String) -> [String]? { NumberQuestion.groups(pattern, in: text) }
    private static func every(_ pattern: String, in text: String) -> [[String]] { NumberQuestion.every(pattern, in: text) }
    private static func line(_ left: String, _ right: String) -> MathLine { NumberWords.line(left, right) }
    private static func said(_ value: Rational, _ unit: Unit = .none) -> String { NumberWords.said(value, unit) }
    private static let ask = PercentWords.ask

    static func problem(_ given: NumberQuestion) -> Problem? {
        guard given.text.contains(":") || has(#"\bratio\b"#, given.text) else { return nil }
        var question = given
        question.takeAccuracy()
        // "split between 3 bowls in the ratio 1 : 2 : 5": as many bowls as parts, so the largest bowl has the largest share.
        if let found = groups(#" (?:between|among|into|for) (?:the )?(\d+|two|three|four|five) ([a-z]+?)(?:e?s|ren) in the ratio (\d+(?: ?: ?\d+)+)"#, in: question.text), let count = NumberQuestion.count(found[1]), !has(#"^(?:piec|part|share|section|length|amount)"#, found[2]), count == found[3].filter({ $0 == ":" }).count + 1 {
            question.text = question.text.replacingOccurrences(of: found[0], with: " in the ratio \(found[3])")
                .replacingOccurrences(of: #"\b(smallest|largest|biggest|greatest|least|middle|longest|shortest|heaviest|lightest) \#(found[2])\b"#, with: "$1 share", options: [.regularExpression, .caseInsensitive])
        }
        for kind in [simplified, missing, fromEquation, fromShare, shared] { if let problem = kind(question) { return problem } }
        return nil
    }

    // MARK: Simplest form

    private static let item = #"(?:[£€$]?(?:\d+ \d+/\d+|\d+/\d+|\d+(?:\.\d+)?)(?:p\b| ?\#(NumberQuestion.unitWord)\b)?)"#

    /// The whole numbers a ratio comes to.
    static func lowest(_ parts: [Rational]) -> [Int]? {
        guard parts.allSatisfy({ $0.numerator > 0 }), let bottom = NumberWords.commonBottom(parts.map(\.denominator)) else { return nil }
        let whole = parts.compactMap { ($0 * Rational(bottom))?.numerator }
        guard whole.count == parts.count, let common = whole.dropFirst().reduce(Optional(whole[0]), { a, b in a.map { Rational.gcd($0, b) } }), common > 0 else { return nil }
        return whole.map { $0 / common }
    }
    private static func text(_ parts: [Int]) -> String { parts.map(String.init).joined(separator: " : ") }

    /// "Write 45p : £1.20 as a ratio in its simplest form", "Simplify 2/3 : 1/2", "Write 8 : 20 in the form 1 : n".
    private static func simplified(_ question: NumberQuestion) -> Problem? {
        guard let found = groups(#"^(?:(?:simplify|write|express|give|work out|find|change|put)(?: down)? )?(?:fully )?(?:the )?(?:ratio )?(?:of )?(\#(item)) ?(?::|to) ?(\#(item))(?: ?(?::|to) ?(\#(item)))?(?: as a ratio)?(?: fully)?(?:,? ?(?:in|to) (?:its|the|their) (?:simplest|lowest|simplified) (?:form|terms))?(?:,? ?(?:giving your answer )?in the form (1 ?: ?n|n ?: ?1|1 ?: ?[a-z]|[a-z] ?: ?1))?[.?]?$"#, in: question.text), found[0].contains(":") || has("ratio", found[0]) else { return nil }
        guard !question.form.isRounded || !found[4].isEmpty else { return nil }
        var form = found[4].replacingOccurrences(of: " ", with: "")
        if form.isEmpty, has(#"\bform (?:1 ?: ?n|n ?: ?1)"#, question.text) { form = "?" }
        let written = [found[1], found[2], found[3]].filter { !$0.isEmpty }
        var amounts: [Telling.Amount] = []
        for piece in written {
            if !has("[a-z£€$]", piece), let size = NumberWords.size(piece) { amounts.append(Telling.Amount(value: size, unit: .none, said: piece, noun: "")); continue }
            var telling = Telling(piece)
            guard let one = telling.takeAmount(), !telling.has(#"[\d/]"#) else { return nil }
            amounts.append(one)
        }
        // "2 : 5 kg" would be odd: units on all of them, or none.
        let isPlain = amounts.allSatisfy { $0.unit == .none }
        guard isPlain || amounts.allSatisfy({ $0.unit != .none }) else { return nil }
        var sizes = [amounts[0].value], steps: [Step] = []
        for other in amounts.dropFirst() {
            guard let (one, next) = PercentWords.same(amounts[0], other) else { return nil }
            sizes[0] = one
            sizes.append(next)
        }
        // (Three in a row, the first in one unit with one and in another with the next.)
        if amounts.count == 3, Set(amounts.map { "\($0.unit)" }).count > 1 {
            var base: [Rational] = []
            for one in amounts {
                switch one.unit {
                case .coins: guard let pence = one.value * Rational(100) else { return nil }; base.append(pence)
                case .measure("p"): base.append(one.value)
                case .measure(let name): guard let unit = NumberQuestion.unit(name), let size = one.value * unit.size else { return nil }; base.append(size)
                default: return nil
                }
            }
            sizes = base
        }
        guard let least = lowest(sizes) else { return nil }
        if !isPlain, Set(amounts.map { "\($0.unit)" }).count > 1 {
            // In the smaller of the units.
            var small = sizes
            if case .coins = amounts[0].unit, let a = sizes[0] * Rational(100), let b = sizes[1] * Rational(100), sizes.count == 2 { small = [a, b] }
            if case .measure("p") = amounts[0].unit, let a = sizes[0] * Rational(100), let b = sizes[1] * Rational(100), sizes.count == 2 { small = [a, b] }
            // (Metres and centimetres are compared in centimetres: whichever of the units told is the smaller.)
            let units = amounts.compactMap { one -> (name: String, size: Rational)? in if case .measure(let name) = one.unit, name != "p", let unit = NumberQuestion.unit(name) { return (name, unit.size) } else { return nil } }
            var least = "", from = ""
            if units.count == amounts.count, let smallest = units.min(by: { $0.size.double < $1.size.double }), let biggest = units.max(by: { $0.size.double < $1.size.double }) {
                let scaled = sizes.compactMap { $0 / smallest.size }
                if scaled.count == sizes.count { small = scaled; (least, from) = (smallest.name, biggest.name) }
            } else if amounts.contains(where: { if case .coins = $0.unit { return true } else { return false } }) { (least, from) = ("pence", "pounds") }
            steps.append(Step("Write them in the same unit", "", [line(written.joined(separator: " : "), small.map(NumberWords.written).joined(separator: " : "))])
                .hinted(nil, least.isEmpty ? "A ratio only compares like with like, so change the bigger unit to the smaller one." : "Change the \(from) to \(least), so you're comparing like with like."))
            sizes = small
        }
        if sizes.contains(where: { !$0.isInteger }), let bottom = NumberWords.commonBottom(sizes.map(\.denominator)) {
            let whole = sizes.compactMap { $0 * Rational(bottom) }
            steps.append(Step("Make them whole numbers", "Multiply \(sizes.count == 2 ? "both sides" : "every part") by \(bottom).", [line(sizes.map { said($0) }.joined(separator: " : "), whole.map { said($0) }.joined(separator: " : "))])
                .hinted(nil, sizes.contains { !NumberWords.stops($0) } || !written.contains { $0.contains(".") } ? "Multiply \(sizes.count == 2 ? "both sides" : "every part") by a number that \(sizes.count == 2 ? "both" : "all the") bottoms go into." : "Multiply \(sizes.count == 2 ? "both sides" : "every part") by the same number until there's nothing after the point."))
            sizes = whole
        }
        if !form.isEmpty {
            guard least.count == 2, form != "?" else { return nil }
            let isFirst = form.hasPrefix("1"), by = isFirst ? least[0] : least[1]
            guard let n = Rational.make(isFirst ? least[1] : least[0], by) else { return nil }
            steps.append(Step("Divide both sides by the one that has to be 1", "", [line("\(said(isFirst ? sizes[1] : sizes[0])) ÷ \(said(isFirst ? sizes[0] : sizes[1]))", NumberWords.stops(n) ? NumberWords.written(n) : said(n))])
                .hinted("Divide both sides by \(said(isFirst ? sizes[0] : sizes[1]))", "That's the side that has to be 1. Doing the same to both sides keeps the ratio the same."))
            var inside = question.form, shown = NumberWords.stops(n) ? NumberWords.written(n) : said(n)
            if inside.isRounded { inside.unit = nil; guard let line = NumberWords.answer(.exact(n), .none, inside, steps: &steps) else { return nil }; shown = line.text }
            return NumberWords.told("the ratio", isFirst ? "1 : \(shown)" : "\(shown) : 1", steps)
        }
        let by = sizes[0].numerator / least[0]
        if by > 1 { steps.append(Step("Divide by the biggest number that goes into them all", "\(by) goes into \(sizes.count == 2 ? "both" : "them all").", [line(sizes.map { said($0) }.joined(separator: " : "), text(least))])
            .hinted(sizes.count == 2 ? "Divide both sides by the same number" : "Divide every part by the same number", "Look for a number that divides exactly into \(sizes.count == 2 ? "both sides" : "every part"). Keep going until nothing but 1 does.")) }
        return NumberWords.told("the ratio in its simplest form", text(least), steps)
    }

    /// "x : 12 = 5 : 4. Work out x."
    private static func missing(_ question: NumberQuestion) -> Problem? {
        let side = #"(\d+(?:\.\d+)?|(?-i:[a-z]))"#
        guard let found = groups(#"^(?:given that |if )?\#(side) ?: ?\#(side) ?(?:=|is equal to|is equivalent to|is the same as|::) ?\#(side) ?: ?\#(side)[.,]? (?:\#(ask)) (?:the )?(?:value of )?([a-z])[.?]?$"#, in: question.text) else { return nil }
        let sides = Array(found[1...4]), at = sides.indices.filter { Rational.parse(sides[$0]) == nil }
        guard at.count == 1, sides[at[0]] == found[5], !question.form.isRounded || true else { return nil }
        let values = sides.map { Rational.parse($0) ?? Rational(1) }
        // Across from it over the one beside it.
        let i = at[0], pair = i < 2 ? 2 : 0, own = i % 2
        guard let beside = Optional(values[(i < 2 ? 0 : 2) + 1 - own]), values[pair + 1 - own].numerator > 0, let scale = beside / values[pair + 1 - own], let value = values[pair + own] * scale else { return nil }
        var steps = [Step("Find what one side is multiplied by to make the other", "\(said(values[pair + 1 - own])) and \(said(beside)) are in matching places, so divide to find the multiplier.", [line("\(said(beside)) ÷ \(said(values[pair + 1 - own]))", said(scale))]), Step("Multiply the matching part by it", "Both parts of a ratio are multiplied by the same number.", [line("\(said(values[pair + own])) × \(said(scale))", said(value))])]
        guard let answer = NumberWords.answer(.exact(value), .none, question.form, steps: &steps) else { return nil }
        return NumberWords.told(found[5], answer, steps)
    }

    /// "Given that 3x = 5y, write down the ratio x : y", "x is 60% of y. Find x : y": what one is of the other.
    private static func fromEquation(_ question: NumberQuestion) -> Problem? {
        let tail = #"[.,]? (?:\#(ask)|express|give|write) (?:the )?(?:ratio )?(?:of )?((?-i:[a-zA-Z])) ?(?::|to) ?((?-i:[a-zA-Z]))(?: as a ratio)?(?:,? (?:in|as) (?:its|the) (?:simplest|lowest) (?:form|terms))?(?:,? where [^.?]*)?[.?]?$"#, times = #"(\d+(?:\.\d+)?|\d+/\d+)?"#
        let first: String, second: String, size: Rational, step: Step, asked: [String]
        if let found = groups(#"^(?:given that |if )?\#(times) ?((?-i:[a-zA-Z])) ?= ?\#(times) ?((?-i:[a-zA-Z]))\#(tail)"#, in: question.text) {
            guard let a = found[1].isEmpty ? Rational(1) : NumberWords.size(found[1]), let b = found[3].isEmpty ? Rational(1) : NumberWords.size(found[3]), a.numerator > 0, b.numerator > 0, let share = b / a else { return nil }
            (first, second, size, asked) = (found[2], found[4], share, [found[5], found[6]])
            step = Step("Find what \(first) is as a multiple of \(second)", "Divide both sides by \(said(a)).", [line(first, "\(share == Rational(1) ? "" : Format.number(.exact(share)))\(second)")])
        } else if let found = groups(#"^(?:given that |if )?((?-i:[a-zA-Z])) is (?:equal to )?(\d+/\d+|\d+(?:\.\d+)?%|\d+(?:\.\d+)? times|twice|half)(?: of)? ((?-i:[a-zA-Z]))\#(tail)"#, in: question.text) {
            guard let share = found[2].lowercased() == "twice" ? Rational(2) : found[2].lowercased() == "half" ? Rational.make(1, 2) : NumberWords.size(found[2].replacingOccurrences(of: " times", with: "")), share.numerator > 0 else { return nil }
            (first, second, size, asked) = (found[1], found[3], share, [found[4], found[5]])
            step = Step("Write \(first) as a multiple of \(second)", found[2].contains("%") ? "Put the percentage over 100, then cancel." : "“Of” means multiply.", [line(first, "\(Format.number(.exact(share)))\(second)")])
        } else { return nil }
        guard first != second, Set(asked) == [first, second], !question.form.isRounded, let least = lowest(asked[0] == first ? [size, Rational(1)] : [Rational(1), size]) else { return nil }
        // (x = 3y has said so already.)
        return NumberWords.told("\(asked[0]) : \(asked[1])", text(least), (step.explanation == "Divide both sides by 1." ? [] : [step]) + [Step("Write them side by side", "For every \(size.denominator) of \(second) there \(size.numerator == 1 ? "is" : "are") \(size.numerator) of \(first).", [line("\(first) : \(second)", "\(size.numerator) : \(size.denominator)")])
            .hinted("Compare \(first) with \(second)", size.isInteger ? "Call \(second) 1 part. How many parts is \(first)?" : "Call \(second) as many parts as the bottom of the fraction. Then \(first) is as many as the top.")])
    }

    /// "3/8 of the students are boys. Write down the ratio of boys to girls."
    private static func fromShare(_ question: NumberQuestion) -> Problem? {
        guard let found = groups(#"^(?:in an? [a-z ]+, )?(\d+/\d+|\d+(?:\.\d+)?%) of (?:the |all the |all )?[a-z ]+? (?:are|is|were|have) ([a-z]+)(?: [a-z]+)?\. (?:(?:the rest|the others|the rest of the [a-z]+) (?:are|is|were|have) ([a-z]+)(?: [a-z]+)?\. )?(?:write down|write|work out|find|what is|give) the ratio of (?:the number of )?([a-z]+)(?: [a-z]+)? to (?:the number of )?([a-z]+)(?: [a-z]+)?(?: in (?:the|a) [a-z]+)?(?:,? in its (?:simplest|lowest) (?:form|terms))?[.?]?$"#, in: question.text), let share = NumberWords.size(found[1]), let rest = Rational(1) - share, rest.numerator > 0, share.numerator > 0 else { return nil }
        let one = found[2].lowercased(), other = found[3].lowercased(), asked = [found[4].lowercased(), found[5].lowercased()]
        let pairs = [["boys", "girls"], ["men", "women"], ["male", "female"], ["males", "females"], ["adults", "children"]]
        guard asked.contains(one), let second = asked.first(where: { $0 != one }), second == other || other.isEmpty && pairs.contains(where: { $0.contains(one) && $0.contains(second) }) || second == "not" else { return nil }
        guard let parts = lowest(asked[0] == one ? [share, rest] : [rest, share]) else { return nil }
        return NumberWords.told("the ratio of \(asked[0]) to \(asked[1])", text(parts), [Step("Find the other part", "All of them together make \(found[1].contains("%") ? "100%, which is " : "")1 whole, so take this part from 1.", [line("1 − \(NumberWords.stops(share) && found[1].contains("%") ? NumberWords.written(share) : Format.number(.exact(share)))", Format.number(.exact(rest)))]), Step("Write them side by side", "Over the same bottom number, the tops are the ratio.", [line(asked[0] == one ? "\(Format.number(.exact(share))) : \(Format.number(.exact(rest)))" : "\(Format.number(.exact(rest))) : \(Format.number(.exact(share)))", text(parts))])])
    }

    // MARK: Shared in a ratio

    private struct Ratio { var names: [String], parts: [Rational] }
    private static let ratio = #"(\d+(?:\.\d+)?) ?: ?(\d+(?:\.\d+)?)(?: ?: ?(\d+(?:\.\d+)?))?(?: ?: ?(\d+(?:\.\d+)?))?(?![\d.]*\d)"#

    /// Each ratio said, with who or what its parts are, taken out.
    private static func ratios(_ rest: inout Telling) -> [Ratio]? {
        var all: [Ratio] = []
        func parts(_ found: ArraySlice<String>) -> [Rational]? { let sizes = found.filter { !$0.isEmpty }.map { Rational.parse($0) }; return sizes.contains { $0 == nil } ? nil : sizes.map { $0! } }
        let name = #"([a-z][a-z' ]*?)"#, count = #"(?:the )?(?:number of |amount of |weight of |mass of |length of |cost of |size of )?"#
        while all.count < 3 {
            // "The ratio of the ages of Tom and Sue is 2 : 3".
            if let found = rest.take(#"\b(?:the |a )?ratio of (?:the|their) (?:ages|heights|weights|masses|lengths|shares|amounts|numbers|sizes|costs|prices|salaries|wages|scores)(?: of money)? of ((?-i:[A-Z])[a-z]*|[a-z]+)(?:, ((?-i:[A-Z])[a-z]*|[a-z]+))? and ((?-i:[A-Z])[a-z]*|[a-z]+) (?:is|was|are|=) \#(ratio)"#, leaving: "¶") {
                guard let sizes = parts(found[4...7]) else { return nil }
                let names = [found[1], found[2], found[3]].filter { !$0.isEmpty }
                guard names.count == sizes.count else { return nil }
                all.append(Ratio(names: names, parts: sizes))
                continue
            }
            // "The ratio of red counters to blue counters in a bag is 7 : 3".
            if let found = rest.take(#"\b(?:the |a )?ratio of \#(count)\#(name) to \#(count)\#(name)(?: to \#(count)\#(name))?(?:,? (?:in|at|on|for|of|inside|used|sold|who|that|working) [^.:]*?)? ?(?:is|was|are|=|must be|should be|needs to be)(?: always)? \#(ratio)"#, leaving: "¶") {
                guard let sizes = parts(found[4...7]) else { return nil }
                let names = [found[1], found[2], found[3]].filter { !$0.isEmpty }
                guard names.count == sizes.count else { return nil }
                all.append(Ratio(names: names, parts: sizes))
            } else if let found = rest.take(#"(?<![a-z:])(?:the ratio )?([a-z]+) ?: ?([a-z]+)(?: ?: ?([a-z]+))? ?(?:=|is|are) ?\#(ratio)"#, leaving: "¶") {
                guard let sizes = parts(found[4...7]) else { return nil }
                let names = [found[1], found[2], found[3]].filter { !$0.isEmpty }
                guard names.count == sizes.count else { return nil }
                all.append(Ratio(names: names, parts: sizes))
            } else if let found = rest.take(#"\bin (?:the|a) ratio(?: of)? \#(ratio)"#, leaving: "¶") {
                guard let sizes = parts(found[1...4]) else { return nil }
                all.append(Ratio(names: listed(&rest, sizes.count) ?? [], parts: sizes))
            } else { break }
        }
        return all.isEmpty ? nil : all
    }

    /// Who shares it, or what's mixed: "Amy, Ben and Cal share", "between Al and Bo", "sand and cement in the ratio".
    private static func listed(_ rest: inout Telling, _ count: Int) -> [String]? {
        let person = #"((?-i:[A-Z])[a-z]+|[a-z]+(?: [a-z]+)?)"#, one = #"((?-i:[A-Z])[a-z]+)"#
        let three = count == 3, middle = three ? #", \#(one),? and \#(one)"# : #" and \#(one)"#
        if count == 2 || three {
            if let found = groups(#"(?<![,a-z] )(?<!and )\b\#(one)\#(middle)(?= (?:share[ds]?|divide[ds]?|split|decide|each|are|get|have|win|won|buy|invest|own|receive|inherit|work|play)\b)"#, in: rest.text) ?? groups(#"\b(?:between|among|amongst|to) (?:(?:his|her|their) [a-z ]+ )?\#(one)\#(middle)\b"#, in: rest.text) { return Array(found[1...count]) }
            // Things rather than people, right before "in the ratio".
            let thing = #"([a-z]+(?: (?!and\b|in\b|are\b|is\b)[a-z]+)?)"#, list = three ? #"\#(thing), \#(thing),? and \#(thing)"# : #"\#(thing) and \#(thing)"#
            if let found = groups(#"\b(?:mix(?:ing|es|ed)?|from|of|using|contains?|uses?|with|are|has|between) (?:only )?\#(list)(?: paint| juice| beads)? ¶"#, in: rest.text) { return Array(found[1...count]) }
            if let found = groups(#"(?:^|\. )\#(list) (?:are|is) (?:mixed|shared|combined|used|added)(?: together)? ¶"#, in: rest.text) { return Array(found[1...count]) }
        }
        return nil
    }

    private static func words(_ text: String) -> Set<String> { PercentWords.words(text).subtracting(["number", "amount", "share", "money", "part", "side", "angle"]) }

    /// Two ratios with something in both, as one: a : b = 2 : 3 and b : c = 4 : 5 make 8 : 12 : 15.
    private static func joined(_ one: Ratio, _ two: Ratio) -> (Ratio, Step)? {
        guard one.names.count == 2, two.names.count == 2 else { return nil }
        for (i, name) in one.names.enumerated() {
            for (j, other) in two.names.enumerated() where words(name) == words(other) && !words(name).isEmpty || name == other {
                guard one.names[1 - i] != two.names[1 - j], let a = one.parts[1 - i] * two.parts[j], let b = one.parts[i] * two.parts[j], let c = two.parts[1 - j] * one.parts[i], let least = lowest([a, b, c]) else { return nil }
                let step = Step("Make \(name) the same in both", "Multiply each ratio so that \(name)'s part matches.", [line("\(one.names[1 - i]) : \(name)", "\(least[0]) : \(least[1])"), line("\(name) : \(two.names[1 - j])", "\(least[1]) : \(least[2])")])
                return (Ratio(names: [one.names[1 - i], name, two.names[1 - j]], parts: least.map { Rational($0) }), step)
            }
        }
        return nil
    }

    /// "Amy and Ben share £35 in the ratio 3 : 4. How much does each get?", "The ratio of cats to dogs is 5 : 6. There are 24 dogs. How many cats are there?", "a : b = 2 : 3 and b : c = 4 : 5. Find a : b : c".
    private static func shared(_ question: NumberQuestion) -> Problem? {
        // "The ratio of the angles in a quadrilateral is 1 : 2 : 3 : 4": the angles are in that ratio.
        var rest = Telling(question.text.replacingOccurrences(of: #"(?i)\bthe ratio of the (?:sizes of the )?((?:three |four |five )?(?:interior )?(?:angles|sides)) (in|of) (a|the|this) ([a-z ]+?) is (?=\d)"#, with: "The $1 $2 $3 $4 are in the ratio ", options: .regularExpression))
        guard let found = ratios(&rest), found.count <= 2 else { return nil }
        var ratio = found[0], steps: [Step] = []
        if found.count == 2 {
            guard let (whole, step) = joined(found[0], found[1]) else { return nil }
            ratio = whole; steps = [step]
            // Only the ratio is asked for.
            if let asked = rest.take(#"(?:work out|find|write down|calculate|write|express|give|what is) (?:the )?(?:ratio )?(?:of )?(?:(?:the number of )?([a-z][a-z ]*?) ?(?::|to) ?(?:the number of )?([a-z][a-z ]*?)(?: ?(?::|to) ?(?:the number of )?([a-z][a-z ]*?))?)(?:,? in (?:its|the) (?:simplest|lowest) (?:form|terms))?[.?]?$"#) {
                let names = [asked[1], asked[2], asked[3]].filter { !$0.isEmpty }
                let at = names.compactMap { name in ratio.names.firstIndex { $0.lowercased() == name.lowercased() || !words($0).isDisjoint(with: words(name)) } }
                guard at.count == names.count, Set(at).count == at.count, rest.isSpent(allowing: "given"), !rest.has(#"\d"#), let least = lowest(at.map { ratio.parts[$0] }) else { return nil }
                if names.count == 2 { steps.append(Step("Take the two that are asked for", "Leave the other one out, then see if the two that are left will cancel.", [])) }
                return NumberWords.told(names.joined(separator: " : "), text(least), steps)
            }
        }
        // What one of them does with it afterwards.
        var then: (who: String, share: Rational, said: String)?
        if let more = rest.take(#"\b([A-Z][a-z]+|he|she) (?:then )?(?:gives|gave|spends|spent|saves|uses|donates|puts|eats|loses) (\d+/\d+|\d+(?:\.\d+)?%|half) of (?:his|her) (?:share|money|sweets|part|[a-z]+)(?: (?:to|on|in|into|for) [^.]*)?"#), let size = more[2].lowercased() == "half" ? Rational.make(1, 2) : NumberWords.size(more[2]) { then = (more[1], size, more[2]) }
        // Angles add up to what the shape's do.
        var amounts = rest.takeAmounts(), isAngles = false
        guard !rest.has(#"[\d%]"#) else { return nil }
        let count = ratio.parts.count
        if has(#"\bangles?\b"#, rest.text), amounts.isEmpty {
            let sum = has(#"\btriangle\b"#, rest.text) && count == 3 ? 180 : has(#"\bquadrilateral\b"#, rest.text) && count == 4 ? 360 : has(#"\bstraight line\b"#, rest.text) ? 180 : 0
            guard sum > 0 else { return nil }
            amounts = [Telling.Amount(value: Rational(sum), unit: .measure("°"), said: "\(sum)°", noun: "")]
            isAngles = true
        }
        guard let last = NumberQuestion.sentences(rest.text).last, has(#"^(?:hence,? |so,? )?(?:\#(ask)|how much|how many|what fraction|what percentage)\b"#, last) else { return nil }
        var asked = last
        rest.text = rest.text.replacingOccurrences(of: asked, with: " ")
        // "How much sand is needed to make 21 kg of the mixture?": what's told comes in the asking.
        var within = ""
        if asked.contains("§") {
            guard let cut = groups(#"^(.*?),? ((?:is |are )?(?:needed |used |required )?(?:to (?:make|mix|go)|(?:mixed )?with|if|when|for|in|from)\b[^§]*§.*)$"#, in: asked) else { return nil }
            (asked, within) = (cut[1], cut[2])
        }
        guard let sum = ratio.parts.reduce(Optional(Rational(0)), { a, b in a.flatMap { $0 + b } }) else { return nil }

        // Which part some words name: by its name, or as the smaller or larger.
        // ("red to blue to green beads": they're all beads.)
        var called = ratio.names
        if let final = called.last?.split(separator: " "), final.count >= 2, called.dropLast().allSatisfy({ !$0.contains(" ") }) { called[called.count - 1] = final.dropLast().joined(separator: " ") }
        let own = called.enumerated().map { index, name in called.enumerated().reduce(words(name)) { $1.offset == index ? $0 : $0.subtracting(words($1.element)) } }
        let order = ratio.parts.indices.sorted { ratio.parts[$0].double < ratio.parts[$1].double }, isDistinct = Set(ratio.parts.map(\.double)).count == count
        func parts(_ text: String) -> [Int] {
            let said = words(text), named = own.indices.filter { !own[$0].isDisjoint(with: said) || ratio.names[$0].count == 1 && has("(?-i:\\b\(ratio.names[$0])\\b)", text) }
            if !named.isEmpty { return named }
            guard isDistinct else { return [] }
            if has(#"\b(?:smaller|smallest|shorter|shortest|least|lesser)\b"#, text), !has(#"\b(?:larger|largest|longer|longest|biggest|bigger|greatest)\b"#, text) { return [order[0]] }
            if has(#"\b(?:larger|largest|longer|longest|biggest|bigger|greatest|greater)\b"#, text), !has(#"\b(?:smaller|smallest|shorter|shortest)\b"#, text) { return [order[count - 1]] }
            return []
        }

        /// The two that a difference is between.
        func pair(_ text: String) -> [Int] {
            if isDistinct, has(#"\b(?:largest|biggest|greatest|longest)\b[^.]*\b(?:smallest|least|shortest)\b|\b(?:smallest|least|shortest)\b[^.]*\b(?:largest|biggest|greatest|longest)\b"#, text) { return [order[0], order[count - 1]] }
            let two = parts(text)
            return two.count == 2 ? two : count == 2 ? [0, 1] : []
        }

        // A fraction asked for, with nothing measured.
        let named = parts(asked)
        if amounts.isEmpty {
            guard has(#"\bwhat (?:fraction|percentage)\b|\b(?:find|work out|write down) the (?:fraction|percentage)\b"#, asked), named.count == 1, rest.isSpent(allowing: "only|given|both"), !has(#"\bnot\b|n't\b|\bmore\b|\bless\b"#, asked), then == nil, let share = ratio.parts[named[0]] / sum else { return nil }
            steps.append(Step("Add the parts", "That's how many equal parts there are altogether.", [line(ratio.parts.map { said($0) }.joined(separator: " + "), said(sum))]))
            var form = question.form
            if has("percentage", asked) {
                steps.append(Step("Write it as a percentage", "Divide its number of parts by all the parts, then multiply by 100.", [line("\(said(ratio.parts[named[0]])) ÷ \(said(sum)) × 100", NumberWords.said((share * Rational(100))!) )]))
                guard let answer = NumberWords.answer(.exact((share * Rational(100))!), .percent, form, steps: &steps) else { return nil }
                return NumberWords.told("the percentage", answer, steps)
            }
            steps.append(Step("Put its parts over all the parts", "The top is how many parts it has, and the bottom is how many there are altogether.", [line("\(said(ratio.parts[named[0]]))/\(said(sum))", said(share))]).hinted(nil, "The top is how many parts it has, and the bottom is how many there are altogether. Cancel if you can."))
            form.isFraction = true
            guard let answer = NumberWords.answer(.exact(share), .none, form, steps: &steps) else { return nil }
            return NumberWords.told("the fraction", answer, steps)
        }
        guard amounts.count == 1, !has(#"\b(?:fraction|percentage|ratio)\b"#, asked) else { return nil }
        var amount = amounts[0]
        let unit = amount.unit
        /// "36 men and women in total": some of them together, not all.
        func some(_ told: [Int]) -> Rational? { told.reduce(Optional(Rational(0))) { a, b in a.flatMap { $0 + ratio.parts[b] } } }
        // The clause the amount is in says what it is.
        guard let clause = isAngles ? "" : !within.isEmpty ? within : groups(#"[^.;]*§[^.;]*"#, in: rest.text)?[0] else { return nil }
        let role: Role
        let around = clause.replacingOccurrences(of: "¶", with: "")
        // What a length and a width add up to is half of the way round; an area or a volume isn't shared out in the ratio at all.
        guard !has(#"\b(?:areas?|volumes?)\b"#, around) || ratio.names.contains(where: { has(#"\barea|\bvolume"#, $0) }) else { return nil }
        var halved: Step?
        if has(#"\bperimeter\b"#, around), !(count == 3 && has(#"\btriang"#, question.text)), !(count == 4 && !has(#"\brectang"#, question.text)) {
            guard count == 2, has(#"\brectang"#, question.text), ratio.names.contains(where: { has(#"\blength\b"#, $0) }), ratio.names.contains(where: { has(#"\bwidth\b"#, $0) }), let half = amount.value / Rational(2) else { return nil }
            halved = Step("Halve the perimeter", "The perimeter is two lengths and two widths, so one of each makes half of it.", [line("\(said(amount.value, unit)) ÷ 2", said(half, unit))])
            amount.value = half
        }
        if isAngles { role = .total } else if has(#"§[^.]{0,30}\b(?:more|fewer|less|longer|heavier|taller|older)\b[^.]*\bthan\b|\b(?:more|difference)\b[^.]*§"#, around) {
            let pair = pair(around)
            guard pair.count == 2 else { return nil }
            // (Said the right way round: the one with more has the bigger part. "40 more children than adults" has it after the "more".)
            if let said = groups(#"^(.*?)§(.*?)\bthan\b(.*)$"#, in: around), !own.isEmpty { let more = parts(said[1] + " " + said[2]), less = parts(said[3]); if more.count == 1, less.count == 1 { let isUp = has(#"\b(?:more|longer|heavier|taller|older)\b"#, said[2]); guard (ratio.parts[more[0]].double > ratio.parts[less[0]].double) == isUp else { return nil } } }
            role = .gap(pair[0], pair[1])
        } else {
            let told = parts(around), isAll = has(#"\b(?:cut|broken|split) into\b|\b(?:total|altogether|in all|all together|perimeter|sum|between|shares?|shared|divided?|divides|split|splits|make|making|made|mixture)\b"#, around)
            // "Amy's share is £20", "Bea gets £42"; "Amy, Ben and Cal share £180" names them all.
            if told.count == 1, !(isAll && !has(#"\b(?:'s share|share is|share of the|gets?|got|receives?|received|share was|part)\b"#, around)) { role = .part(told[0]) }
            else if told.count == count || told.isEmpty && (isAll || has(#"\bthere (?:are|were) §|\b(?:has|have|contains?|needs?|wants?|is|are|of) (?:a |an |to make )?§"#, around)) || told.isEmpty && !ratio.names.isEmpty { role = .total }
            else if told.isEmpty, has(#"\b(?:money|sum|amount)\b"#, clause) { role = .total }
            else if count == 3, told.count == 2, has(#"\b(?:and|or)\b"#, around), let both = some(told) { role = .some(told, both) } else { return nil }
        }
        rest.text += " " + within
        guard rest.isSpent(allowing: #"\#(["", "", "two", "three", "four", "five"][Swift.min(count, 5)])|total|altogether|share[sd]?|only|both|more|than|fewer|less|difference|same|given|one|all|some|combined|gets?|gives?|gave"#), !rest.has(#"\b(?:each|per|every|cost[s]?|not)\b|n't\b|\bmore (?!than|[a-z]+(?: [a-z]+)? than)"#) else { return nil }
        if let halved { steps.append(halved) }
        // One part's worth.
        let partial: Rational, how: String, way: String
        switch role {
        case .total: (partial, how, way) = (sum, "Add the parts: \(ratio.parts.map { said($0) }.joined(separator: " + ")) = \(said(sum)).", "Add the numbers in the ratio to see how many equal parts there are. Then divide the total by that.")
        case .some(let told, let both): (partial, how, way) = (both, "Those are \(told.map { said(ratio.parts[$0]) }.joined(separator: " + ")) = \(said(both)) parts.", "Add up the parts that \(said(amount.value, unit)) covers, then divide by that.")
        case .part(let index): (partial, how, way) = (ratio.parts[index], "\(said(amount.value, unit)) is \(said(ratio.parts[index])) part\(ratio.parts[index] == Rational(1) ? "" : "s").", "\(said(amount.value, unit)) is \(said(ratio.parts[index])) of the parts, so divide by that.")
        case .gap(let a, let b):
            guard let gap = ratio.parts[a].double > ratio.parts[b].double ? ratio.parts[a] - ratio.parts[b] : ratio.parts[b] - ratio.parts[a], gap.numerator > 0 else { return nil }
            (partial, how, way) = (gap, "The difference is \(said(gap)) part\(gap == Rational(1) ? "" : "s").", "\(said(amount.value, unit)) is the difference. How many parts is that? Take one from the other, then divide by it.")
        }
        guard let one = amount.value / partial else { return nil }
        // (24 counters shared 5 : 7 comes out whole; 25 wouldn't.)
        if case .count = unit { guard ratio.parts.allSatisfy({ ($0 * one)?.isInteger ?? false }) else { return nil } }
        if case .part(let index) = role, ratio.parts[index] == Rational(1) {
            // (Nothing to divide: it's one part already.)
        } else {
            steps.append(Step("Find what one part is worth", how, [line("\(said(amount.value, unit)) ÷ \(said(partial))", said(one, unit))]).hinted(nil, way))
        }
        func finish(_ value: Rational?, _ name: String) -> Problem? {
            guard let value, value.numerator > 0, let answer = NumberWords.answer(.exact(value), unit, question.form, steps: &steps) else { return nil }
            return NumberWords.told(name, answer, steps)
        }
        func share(_ index: Int) -> Rational? { ratio.parts[index] * one }
        /// "Amy's", "the girls'".
        func owner(_ name: String) -> String { name + (name.hasSuffix("s") ? "'" : "'s") }
        func name(_ index: Int) -> String { ratio.names.indices.contains(index) ? ratio.names[index] : "\(said(ratio.parts[index])) parts" }

        if let then, !(named.count == 1 && parts(then.who).count == 1 && named != parts(then.who)) {
            // Whose it is, and what's left of it or given away.
            let who = has(#"^(?:he|she)$"#, then.who) ? named : parts(then.who)
            // (Somebody else's: what they did with theirs doesn't come into it.)
            guard who.count == 1, named == who || named.isEmpty, let whole = share(who[0]), let gone = whole * then.share, let left = whole - gone else { return nil }
            steps.append(Step("Find \(owner(name(who[0]))) share", "Multiply the number of parts by what one part is worth.", [line("\(said(ratio.parts[who[0]])) × \(said(one, unit))", said(whole, unit))]))
            let isLeft = has(#"\b(?:left|remaining|keep|have now)\b"#, asked)
            guard isLeft || has(#"\b(?:give|spend|save|donate|use|eat)\b"#, asked) else { return nil }
            steps.append(Step(isLeft ? "Take off the part that's gone" : "Find that part of it", then.said.contains("%") ? "Find 1% by dividing by 100, then multiply by the percentage.\(isLeft ? " Take it from the share." : "")" : then.share.numerator == 1 ? "Divide by the bottom of the fraction.\(isLeft ? " Then take it from the share." : "")" : "Divide by the bottom of the fraction, then multiply by the top.\(isLeft ? " Take it from the share." : "")", [line(isLeft ? "\(said(whole, unit)) − \(then.said) of \(said(whole, unit))" : "\(then.said) of \(said(whole, unit))", said(isLeft ? left : gone, unit))]))
            return finish(isLeft ? left : gone, "what's left")
        }
        guard !has(#"\b(?:left|remain\w*|not|half|twice|spend|cost|after|now|percentage|average|mean)\b"#, asked) else { return nil }
        let isGap = has(#"\b(?:more|less|fewer|longer|heavier|older|taller)\b[^.]*\bthan\b|\bdifference\b|\bhow (?:much|many) more\b"#, asked)
        if isGap {
            // (More of a thing than there is of another: the two that are named.)
            if case .gap = role { return nil }
            let two = pair(asked)
            guard two.count == 2, let gap = ratio.parts[two[0]].double > ratio.parts[two[1]].double ? ratio.parts[two[0]] - ratio.parts[two[1]] : ratio.parts[two[1]] - ratio.parts[two[0]] else { return nil }
            steps.append(Step("Find the difference in parts", "Take one number of parts from the other. Then multiply by what one part is worth.", [line("\(said(Swift.max(ratio.parts[two[0]].double, ratio.parts[two[1]].double) == ratio.parts[two[0]].double ? ratio.parts[two[0]] : ratio.parts[two[1]])) − \(said(ratio.parts[two[0]].double > ratio.parts[two[1]].double ? ratio.parts[two[1]] : ratio.parts[two[0]]))", said(gap)), line("\(said(gap)) × \(said(one, unit))", (gap * one).map { said($0, unit) } ?? "")]))
            return finish(gap * one, "the difference")
        }
        let isEach = has(#"\b(?:each|all (?:three|the)|both|sizes of the|every|(?:the|these|those) (?:two |three )?(?:numbers|amounts|lengths))\b"#, asked) && !has(#"\b(?:largest|smallest|total|altogether)\b"#, asked)
        if isEach || (named.count == count && has(#"\b(?:and|both)\b"#, asked)) {
            // Each person's or each thing's, in the order of the ratio.
            let shares = ratio.parts.indices.compactMap { share($0) }
            guard shares.count == count, isEach || !has(#"\b(?:total|altogether)\b"#, asked) else { return nil }
            steps.append(Step("Multiply each part by it", "Each number in the ratio says how many parts go there, and they're all worth the same.", ratio.parts.indices.map { line("\(name($0)): \(said(ratio.parts[$0])) × \(said(one, unit))", said(shares[$0], unit)) }))
            var lines: [MathLine] = []
            for index in shares.indices {
                guard let answer = NumberWords.answer(.exact(shares[index]), unit, question.form, steps: &steps) else { return nil }
                lines.append(ratio.names.count == count ? MathLine(parts: [.symbol(ratio.names[index])] + answer.parts, suffix: answer.suffix) : answer)
            }
            if ratio.names.count != count { lines = [MathLine(.symbol(lines.map(\.text).joined(separator: ", ")))] }
            var problem = Problem(kind: .worded(question: "each share", answers: lines), text: "", usesDecimals: false)
            problem.lead = steps
            return problem
        }
        // What's counted has to be what they all are, "people" or "counters": not teachers, where the ratio is of boys to girls.
        let everything = #"(?:people|persons|students|pupils|children|animals|pets|members|guests|passengers|workers|staff|players|counters|beads|balls|marbles|sweets|chocolates|cars|vehicles|fish|birds|flowers|coins|cards|books|pens|pencils|drinks|fruits?|pieces|items|things|tickets|cakes|biscuits|trees|houses|buttons|tiles|stamps|toys)"#
        if named.isEmpty, let counted = groups(#"\b(?:how many|(?:total )?number of) ([a-z]+(?: [a-z]+)?)"#, in: asked)?[1] {
            let shared = ratio.names.map(words).reduce(nil as Set<String>?) { $0?.intersection($1) ?? $1 } ?? [], last = words(ratio.names.last.map { String($0.split(separator: " ").last ?? "") } ?? "")
            guard has("^\(everything)\\b", counted) || !shared.union(last).isDisjoint(with: words(counted)) || !words(clause).isDisjoint(with: words(counted)) else { return nil }
        }
        let wantsAll = has(#"\b(?:altogether|in total|total|in all|all together)\b"#, asked) || named.isEmpty && has(#"\b(?:share|shared|did they|do they|in the|at the|on the|in this|in his|in her|are there|were there|sum of money|original|value of the|the prize|winnings|the bill|whole)\b"#, asked)
        if wantsAll {
            if case .total = role { return nil }
            guard named.isEmpty || named.count == count, let all = sum * one else { return nil }
            steps.append(Step("Multiply by all \(said(sum)) parts", "", [line("\(said(sum)) × \(said(one, unit))", said(all, unit))]).hinted("Now find what all the parts come to", "Add the numbers in the ratio, then multiply by what one part is worth."))
            return finish(all, "the total")
        }
        guard named.count == 1, let value = share(named[0]) else { return nil }
        if case .part(let index) = role, index == named[0] { return nil }
        steps.append(Step("Multiply by \(name(named[0]).hasSuffix("parts") ? "its parts" : "\(owner(name(named[0]))) parts")", "Every part is worth the same, so multiply by how many there are.", [line("\(said(ratio.parts[named[0]])) × \(said(one, unit))", said(value, unit))]))
        return finish(value, name(named[0]))
    }

    private enum Role { case total, part(Int), gap(Int, Int), some([Int], Rational) }
}
