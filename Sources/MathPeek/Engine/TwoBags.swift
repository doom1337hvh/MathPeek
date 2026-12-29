import Foundation

/// Two bags where what comes out of one changes the other: "A ball is taken from bag A and put in bag B. A ball is then taken from bag B." And a bag picked at random, then something out of it.
enum TwoBags {
    private static let holder = "(?:bag|box|jar|tin)", taken = "(?:taken|picked|chosen|selected|removed|drawn)", takes = "(?:takes|picks|chooses|selects|removes)"

    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\bprobability\b"#, input), Words.has("\\b\(holder) [A-Z1-2]\\b", input), let question = PlainQuestion.read(input) else { return nil }
        var found = worked(question)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    private static func worked(_ question: PlainQuestion) -> Problem? {
        let sentences = DataLists.sentences(Words.numbered(question.text)).filter { !Words.has("^there are 2 \(holder)(?:e?s)?(?:, .*)?$", $0) }
        guard (4...7).contains(sentences.count), let ask = sentences.last else { return nil }
        var bags: [(name: String, counts: [(colour: String, n: Int)])] = [], noun = ""
        for sentence in sentences.prefix(2) {
            guard let m = Words.groups("^\(holder) ([A-Z1-2]) (?:contains|has) (?:only )?(\\d.+)$", in: sentence) else { return nil }
            var counts: [(colour: String, n: Int)] = []
            for item in m[2].replacingOccurrences(of: #",? and |, "#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}") {
                guard let one = Words.groups(#"^(\d+) ([a-z]+)(?: ([a-z]+))?$"#, in: item), let n = Int(one[1]), n > 0, !counts.contains(where: { $0.colour == one[2].lowercased() }) else { return nil }
                if !one[3].isEmpty { guard noun.isEmpty || noun == Words.stem(one[3]) else { return nil }; noun = Words.stem(one[3]) }
                counts.append((one[2].lowercased(), n))
            }
            guard counts.count >= 2 else { return nil }
            bags.append((m[1].uppercased(), counts))
        }
        guard !noun.isEmpty, bags[0].name != bags[1].name, let m = Words.groups("^(?:work out|find|calculate|what is) the probability (?:that|of) (.+)$", in: ask) else { return nil }
        let event = m[1], story = sentences.dropFirst(2).dropLast().joined(separator: ". "), thing = "(?:an?|1|another|a second) ([a-z]+)"
        func n(_ bag: Int, _ colour: String) -> Int { bags[bag].counts.first { $0.colour == colour }?.n ?? 0 }
        let all = [0, 1].map { bag in bags[bag].counts.reduce(0) { $0 + $1.n } }, colours = Array(Set(bags.flatMap { $0.counts.map(\.colour) })).sorted()
        let said = colours.filter { Words.has("\\b\($0)\\b", event) }
        func part(_ top: Int, _ bottom: Int) -> Expr { PlainAnswer.fraction(top, bottom) }

        // "A bag is chosen at random. A ball is taken at random from it."
        if Words.has("^(?:(?:an?|1|1 of the) \(holder)(?:e?s)? is \(taken) at random|[A-Z][a-z]+ \(takes) (?:an?|1|1 of the) \(holder)(?:e?s)? at random)(?:,? and(?: then)?|\\.) (?:(?:he|she|they) )?(?:then )?(?:\(takes) )?(?:an?|1) [a-z]+(?: is)?(?: then)?(?: \(taken))?(?: at random)? from (?:it|the \(holder)|that \(holder)|this \(holder))(?: at random)?$", story) {
            guard let colour = said.only, Words.has("^(?:(?:the|a|an|it|this)(?: \(noun)[a-z]*)?(?: \(taken))? (?:is|will be) (?:an? )?\(colour)|(?:getting|taking|picking|choosing) an? \(colour) [a-z]+|an? \(colour) [a-z]+ is \(taken))$", event), let half = Rational.make(1, 2) else { return nil }
            let ways = [0, 1].filter { n($0, colour) > 0 }.map { bag in (half * Rational.make(n(bag, colour), all[bag])!, part(1, 2) * part(n(bag, colour), all[bag]), bag) }
            guard ways.count == 2, let a = ways[0].0, let b = ways[1].0, let sum = a + b else { return nil }
            return PlainAnswer.chance(sum, sum: ways[0].1 + ways[1].1, [Step("Multiply along each branch", "Each \(Words.has(#"\bbox"#, sentences[0]) ? "box" : "bag") is as likely as the other, so it's ½ and then the share that's \(colour).", ways.map { MathLine($0.1, $0.0.map { PlainAnswer.fraction($0.numerator, $0.denominator) } ?? .integer(0)) }), Step("Add them up", "It can come from either one.")], form: question.form, text: question.text)
        }
        // "A ball is taken at random from bag A and put in bag B. A ball is then taken at random from bag B."
        guard let move = Words.groups("^(?:[A-Z][a-z]+ \(takes) \(thing)|\(thing) is \(taken))(?: at random)? from \(holder) ([A-Z1-2])(?: at random)?(?:(?:,? and|\\.) (?:(?:he|she|it|the [a-z]+) )?(?:then )?(?:is )?(?:then )?(?:puts?|places?|placed)(?: (?:it|the [a-z]+))? (?:in|into|in to) \(holder) ([A-Z1-2]))\\. (?:(?:he|she|[A-Z][a-z]+)(?: then| now)? \(takes) \(thing)|\(thing) is (?:then |now )?\(taken))(?: at random)? from \(holder) ([A-Z1-2])(?: at random)?$", in: story),
              [move[1] + move[2], move[5] + move[6]].allSatisfy({ Words.stem($0) == noun }), let from = bags.firstIndex(where: { $0.name == move[3].uppercased() }), let into = bags.firstIndex(where: { $0.name == move[4].uppercased() }), from != into, move[7].uppercased() == bags[into].name, Words.has(#"\brandom\b"#, story) else { return nil }
        let it = "(?:(?:of )?(?:the |these )?(?:2 )?(?:\(noun)[a-z]* )?(?:(?:that )?(?:are |were )?\(taken) )?)"
        var fits: ((String, String) -> Bool)?
        if Words.has(#"\bnot\b"#, event) {
            if Words.has("^(?:the )?(?:2 )?(?:both )?\(it)(?:are|is) not (?:both )?(?:of )?the same colour$", event) { fits = { $0 != $1 } }
        } else if said.isEmpty {
            if Words.has("^(?:both )?\(it)(?:are|is|have|being) (?:both )?(?:of )?the same(?: colour)?$|^\(it)the same colour$", event) { fits = { $0 == $1 } }
            else if Words.has("^(?:both )?\(it)(?:are|have) (?:of )?different colours?$|^\(it)different colours$", event) { fits = { $0 != $1 } }
        } else if let colour = said.only {
            if Words.has("^both \(it)(?:are|is|being) \(colour)$|^\(it)are both \(colour)$|^(?:taking|getting|picking) 2 \(colour) [a-z]+$|^2 \(colour) [a-z]+ are \(taken)$", event) { fits = { $0 == colour && $1 == colour } }
            else if Words.has("^at least (?:1|one) \(it)(?:is|are) \(colour)$", event) { fits = { $0 == colour || $1 == colour } }
            else if Words.has("^(?:exactly|only) (?:1|one) \(it)(?:is|are) \(colour)$", event) { fits = { ($0 == colour) != ($1 == colour) } }
            else if Words.has("^the (?:(?:second|2nd|last) )?\(noun)[a-z]* (?:(?:that is |which is )?\(taken) )?from \(holder) \(bags[into].name) (?:is|will be) \(colour)$|^the (?:second|2nd) \(noun)[a-z]*(?: \(taken))? (?:is|will be) \(colour)$", event) { fits = { $1 == colour } }
        }
        guard let fits else { return nil }
        var total = Rational(0), parts: [Expr] = [], lines: [MathLine] = []
        for one in colours where n(from, one) > 0 {
            for two in colours where fits(one, two) {
                let there = n(into, two) + (one == two ? 1 : 0)
                guard there > 0 else { continue }
                guard let a = Rational.make(n(from, one), all[from]), let b = Rational.make(there, all[into] + 1), let way = a * b, let next = total + way else { return nil }
                total = next
                let sum = part(n(from, one), all[from]) * part(there, all[into] + 1)
                parts.append(sum); lines.append(MathLine(.symbol("\(one), \(two)"), .symbol("\(n(from, one))∕\(all[from]) × \(there)∕\(all[into] + 1)")))
            }
        }
        guard !parts.isEmpty, total <= Rational(1) else { return nil }
        let first = Step("See what's in \(bags[into].name) afterwards", "It has one more, so \(all[into] + 1) in all, and one more of the colour that was moved.")
        return PlainAnswer.chance(total, sum: parts.count == 1 ? parts[0] : .add(parts), parts.count == 1 ? [first, Step("Multiply the two chances", "Both have to happen.")] : [first, Step("Multiply for each way it can happen", "", lines), Step("Add them up", "Any of these ways will do.")], form: question.form, text: question.text)
    }
}
