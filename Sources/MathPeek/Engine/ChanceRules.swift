import Foundation

/// Chances worked out from chances that are told: "The probability that Ben is late is 0.2", "P(red) = 0.25, P(blue) = 0.4", a biased coin thrown
/// three times, two things that don't affect each other, chances that add up to 1, a tree told in words.
enum ChanceRules {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\bprobabilit|\bchances?\b|\bP ?\("#, input), input.contains(where: \.isNumber), !Words.has(#"\btable\b|\bfrequency\b|\bVenn\b|\bnormal(?:ly)? distribut|\bbinomial|\bX ?~|\bP\(X\b|\bdiscrete\b"#, input),
              let question = PlainQuestion.read(input), !ChanceAsk.isUnclear(question.text) else { return nil }
        guard var found = told(question) else { return nil }
        found.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    /// A chance as it's written: 3/8, 0.35, 35%, or a letter for one that isn't known.
    static let value = #"(\d+ ?/ ?\d+|\d*\.\d+%?|\d+(?:\.\d+)?%|[01](?![\d./]))"#

    private struct Fact {
        var phrase: String
        var value: Rational
        /// "If it is raining"
        var when: String?
        var stems: Set<String>
    }

    /// Words for what's thrown, picked or played, which don't say what happens.
    private static let things: Set<String> = Set(["biased", "unfair", "fair", "dice", "die", "coin", "spinner", "counter", "ball", "bead", "marble", "sweet", "disc", "bag", "box", "jar", "card", "pen", "colour", "number", "game", "match", "section", "time",
                                                  "side", "random", "next", "any", "day", "given", "particular", "certain", "one", "single", "sock", "tile", "token", "chocolate", "cube", "letter", "exam", "test", "subject", "event", "attempt", "turn", "shot", "go", "chess", "tennis", "football", "round", "throw", "spin", "travel"].map(Words.stem))

    /// What happens, without who or what it happens to: "a train is late" is "is late".
    private static func predicate(_ phrase: String) -> String {
        phrase.replacingOccurrences(of: #"^(?:(?:it|he|she|they|[A-Z][a-z]+(?:'s [a-z]+)?) |(?:a|an|the|any|one|each|his|her|this|my) (?:[a-z]+ ){1,3}?)(?=(?:is|are|will|was|has|being|does|not)\b|[a-z]+(?:s|ing)\b)"#, with: "", options: .regularExpression)
    }

    /// What a phrase says happens, cut down: "that a biased spinner lands on red" is ["red"].
    private static func label(_ phrase: String) -> [String] {
        var words: [String] = []
        let phrase = phrase.replacingOccurrences(of: #"\bto (?:school|work|college)\b"#, with: "", options: .regularExpression)
        for piece in phrase.split(whereSeparator: { " ,.;:?!()".contains($0) }).map(String.init) {
            let lower = piece.lowercased(), stem = Words.stem(lower)
            if Words.filler.contains(lower) || things.contains(stem) || EventReader.dropped.contains(lower) { continue }
            if piece.range(of: #"^[A-Z][a-z]+(?:'s)?$"#, options: .regularExpression) != nil, !Words.telling.contains(lower), !["Red", "Blue", "Green", "Yellow", "Heads", "Tails", "Head", "Tail", "White", "Black"].contains(piece) { continue }
            words.append(stem)
        }
        return words
    }

    // MARK: Reading

    /// How many there are of two kinds, compared, as what it says of their chances: "The number of red cubes is the same as the number of yellow cubes",
    /// "The ratio of the number of red counters to the number of green counters is 7 : 8", "There are twice as many red as blue".
    static func compared(_ text: String) -> String {
        let place = #"(?: (?!is\b|to\b|as\b|and\b)[a-z]+)?(?: in the [a-z]+)?"#, options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        var text = Words.numbered(text).replacingOccurrences(of: "\\bthe number of ([a-z]+)\(place) is (the same as|equal to|twice|double|half|\\d+ times) the number of ([a-z]+)\(place)", with: "the probability of $1 is $2 the probability of $3", options: options)
        text = text.replacingOccurrences(of: "\\bthe ratio of (?:the )?(?:number of )?([a-z]+)\(place) to (?:the )?(?:number of )?([a-z]+)\(place) is (\\d+) ?: ?(\\d+)", with: "the probability of $1 is $3/$4 times the probability of $2", options: options)
        text = text.replacingOccurrences(of: "\\bthere are (twice|\\d+ times) as many ([a-z]+)\(place) as (?:there are )?([a-z]+)\(place)(?=[.,;]|$)", with: "the probability of $2 is $1 the probability of $3", options: options)
        text = text.replacingOccurrences(of: "\\bthere (?:are|is) (?:the same|an equal) number of ([a-z]+)\(place) (?:and|as) ([a-z]+)\(place)(?=[.,;]|$)", with: "the probability of $1 is the same as the probability of $2", options: options)
        return text
    }

    static func told(_ question: PlainQuestion) -> Problem? {
        var text = compared(Words.numbered(Words.grouped(question.text)))
        text = text.replacingOccurrences(of: #"\bthe only other (?:colour|section|result|outcome|number)s?(?: [a-z ]+)? (?:is|are) (?=[a-z0-9]+(?:\.|$))"#, with: "the rest are ", options: [.regularExpression, .caseInsensitive])
        // "The probability that it lands on red is 0.35, blue is 0.25 and green is 0.2"
        while let m = Words.groups("(\\bthe probability (?:that|of) [^.]*? is \(value))(,? and |, )(?:on )?(?!the\\b|a\\b|it\\b|he\\b|she\\b|they\\b)([a-z0-9]+) is (?=\(value))", in: text) { text = text.replacingOccurrences(of: m[0], with: "\(m[1]), the probability of \(m[4]) is ") }
        text = text.replacingOccurrences(of: #"\bhas (?:\d+ )?(?:equal )?(?:coloured )?sections,? (?:coloured |labelled |marked )?(?=[a-z]+, [a-z])"#, with: "can land on ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"(\bis \d*[a-z]),? and (?=the probability (?:of|that)\b)"#, with: "$1. The ", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: ". The the probability", with: ". The probability")
        // "P(red) = 0.25" is the probability of red. (P(A) with capitals is EventAlgebra's.)
        guard !Words.has(#"\bP ?\((?:not )?[A-Z]\b(?!')"#, text) || text.range(of: #"\bP ?\((?:not )?[A-Z](?:'|\)| )"#, options: .regularExpression) == nil else { return nil }
        text = text.replacingOccurrences(of: #"\bP ?\(((?:not )?[A-Za-z0-9][A-Za-z0-9 ]*)\)"#, with: "the probability of $1", options: .regularExpression)
        // "has a probability of 0.6 of landing on heads", "there is a 0.3 chance of rain"
        text = text.replacingOccurrences(of: "\\b(?:(an?|the) ([a-z ]+?) has|there is) an? (?:probability of )?\(value) (?:chance |probability )?(?:of|that) ((?:(?!, |\\. ).)+?)(?=[.,]|$)", with: "the probability of $4 is $3", options: [.regularExpression, .caseInsensitive])
        if let m = Words.groups("(?:(?<=\\. )|^)([^.]+?) with (?:a )?probability (?:of )?\(value)(?=[.,]|$)", in: text), let first = m[1].first {
            // (Its "A" goes small, so it doesn't look like a spinner's name.)
            text = text.replacingOccurrences(of: m[0], with: "The probability that \(Words.has(#"^(?:an?|the) "#, m[1]) ? first.lowercased() + m[1].dropFirst() : m[1]) is \(m[2])")
        }
        // "The probability of heads when a biased coin is thrown is 0.6"
        text = text.replacingOccurrences(of: #",? (?:when|if) (?:an?|the|this) (?:biased |unfair |fair )?(?:coin|dice|die|spinner) is (?:thrown|rolled|spun|flipped|tossed)(?: once)?,?(?= is )"#, with: "", options: .regularExpression)
        // (A draw in a game isn't a pick from a bag.)
        if Words.has(#"\bwin(?:s|ning)?\b"#, text) { text = text.replacingOccurrences(of: #"\bdraw(?:s|ing|n)?\b"#, with: "drew", options: [.regularExpression, .caseInsensitive]) }
        // "on time" is the other side of "late", and so on, where there's nothing in between.
        let isThreeWay = Words.has(#"\blate\b"#, text) && Words.has(#"\bearly\b"#, text)
        if isThreeWay { text = text.replacingOccurrences(of: #"\bon time\b"#, with: "punctual", options: [.regularExpression, .caseInsensitive]) } else if Words.has(#"\blate\b"#, text) { text = text.replacingOccurrences(of: #"\bon time\b"#, with: "not late", options: [.regularExpression, .caseInsensitive]) }
        if Words.has(#"\bpass(?:es)?\b"#, text) { text = text.replacingOccurrences(of: #"\bfails?\b"#, with: "not pass", options: [.regularExpression, .caseInsensitive]) }
        if Words.has(#"\bhits?\b"#, text) { text = text.replacingOccurrences(of: #"\bmiss(?:es)?\b"#, with: "not hit", options: [.regularExpression, .caseInsensitive]) }
        else if Words.has(#"\bscores?\b"#, text) { text = text.replacingOccurrences(of: #"\bmiss(?:es)?\b"#, with: "not score", options: [.regularExpression, .caseInsensitive]) }
        if Words.has(#"\bcoin\b"#, text) { text = text.replacingOccurrences(of: #"\bHeads?\b"#, with: "heads", options: .regularExpression).replacingOccurrences(of: #"\bTails?\b"#, with: "tails", options: .regularExpression) }
        text = text.replacingOccurrences(of: #"\bboth (?:on )?[A-Z][a-z]+day and (?:on )?[A-Z][a-z]+day\b"#, with: "both days", options: .regularExpression)
        let sentences = DataLists.sentences(text)
        guard sentences.count <= 9 else { return nil }

        // What's asked. ("Find x" is for one of the chances.)
        var ask: ChanceAsk?, letter: String?
        if let last = sentences.last, let m = Words.groups(#"^(?:work out|find|calculate|what is|determine) (?:the )?(?:value of )?([a-z])$"#, in: last) { letter = m[1]; ask = ChanceAsk(kind: .probability, event: "", given: nil, told: Array(sentences.dropLast())) } else { ask = ChanceAsk.read(sentences) }
        guard let ask else { return nil }

        var facts: [Fact] = [], same: [(String, String, Rational)] = [], left: [String] = [], unknowns: [(label: String, times: Rational)] = [], evenRest = false, needsAll = false
        for sentence in ask.told {
            var s = sentence.replacingOccurrences(of: #"^(?:and|also|but|so|then),? "#, with: "", options: [.regularExpression, .caseInsensitive])
            var when: String?
            if let m = Words.groups(#"^(?:if|when|on days when|given that) (.+?),? (?:then )?(the probability .+)$"#, in: s) { when = m[1]; s = m[2] }
            else if let m = Words.groups("^(the probability .+? is \(value)) (?:if|when|given that) (.+)$", in: s) { s = m[1]; when = m[3] }
            else if Words.has(#"\b(?:if|when|given|unless|depends?)\b"#, s) { return nil }
            // "The probability that a bus is late is x": late, on time and early are all there is, and so are winning, drawing and losing.
            if let letter, when == nil, let m = Words.groups("^the probability (?:of|that) (.+?) is (\\d*)\(letter)$", in: s), isThreeWay || ["win", "lose|losing", "drew"].allSatisfy({ Words.has("\\b(?:\($0))", text) }) { unknowns.append((m[1], m[2].isEmpty ? Rational(1) : Words.value(m[2])!)); needsAll = true; continue }
            // "The probabilities of a biased dice landing on 1, 2, 3 and 4 are 0.1, 0.2, 0.3 and x"
            if let m = Words.groups(#"^the probabilit(?:y|ies) (?:of|that) (.+?) (?:are|is) ((?:\d*\.\d+|\d+/\d+|\d*[a-z])(?:(?:, | and |, and )(?:\d*\.\d+|\d+/\d+|\d*[a-z])){1,7})(?: respectively)?$"#, in: s), when == nil {
                let names = m[1].replacingOccurrences(of: #"^.*?\b(?:landing on|lands on|getting|rolling|taking|picking|choosing|of) "#, with: "", options: .regularExpression).components(separatedBy: CharacterSet(charactersIn: ",")).flatMap { $0.components(separatedBy: " and ") }.flatMap { $0.components(separatedBy: " or ") }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                let values = m[2].replacingOccurrences(of: " and ", with: ",").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                guard names.count == values.count else { return nil }
                for (name, one) in zip(names, values) {
                    if let known = Words.value(one) { facts.append(Fact(phrase: name, value: known, when: nil, stems: Set(label(name)))) }
                    else if let part = Words.groups(#"^(\d*)([a-z])$"#, in: one) { guard letter == nil || letter == part[2] else { return nil }; unknowns.append((name, part[1].isEmpty ? Rational(1) : Words.value(part[1])!)) } else { return nil }
                }
                continue
            }
            // "A spinner has probabilities x, 2x, 3x and 0.4."
            if let letter, let m = Words.groups(#"\bprobabilities ((?:\d*\.\d+|\d+/\d+|\d*[a-z])(?:(?:, | and |, and )(?:\d*\.\d+|\d+/\d+|\d*[a-z])){1,7})$"#, in: s) {
                for one in m[1].replacingOccurrences(of: " and ", with: ",").split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }).filter({ !$0.isEmpty }) {
                    if let known = Words.value(one) { facts.append(Fact(phrase: "", value: known, when: nil, stems: [])) }
                    else { guard let part = Words.groups("^(\\d*)\(letter)$", in: one) else { return nil }; unknowns.append(("", part[1].isEmpty ? Rational(1) : Words.value(part[1])!)) }
                }
                continue
            }
            // "The other numbers are equally likely."
            if Words.has(#"^(?:all )?(?:of )?the (?:other|remaining)(?: [a-z0-9]+)?(?: numbers| scores| colours| outcomes)? are (?:all )?equally likely$|^the (?:other|remaining) (?:\d )?(?:numbers|colours|scores) (?:all )?have (?:the same|equal) (?:probability|probabilities)$"#, s) { evenRest = true; continue }
            // "The probability of blue is twice the probability of green."
            if let m = Words.groups(#"^the probability (?:of|that) (.+?) is (the same as|equal to|twice|double|half|(\d+(?:/\d+)?) times) the probability (?:of|that) (.+)$"#, in: s) {
                let times: Rational = ["twice", "double"].contains(m[2].lowercased()) ? Rational(2) : (m[2].lowercased() == "half" ? Rational.make(1, 2)! : (Words.value(m[3]) ?? Rational(1)))
                same.append((m[1], m[4], times)); continue
            }
            if let m = Words.groups(#"^(?:it is |the spinner is |they are )?equally likely (?:to land on|to be|to take|that it lands on) ([a-z0-9]+) (?:or|and|as) ([a-z0-9]+)$"#, in: s) { same.append((m[1], m[2], Rational(1))); continue }
            if let m = Words.groups(#"^(?:a |an |the )?([a-z]+)(?: [a-z]+)? is (twice|(\d+) times) as likely as (?:a |an |the )?([a-z]+)(?: [a-z]+)?$"#, in: s) { same.append((m[1], m[4], m[2].lowercased() == "twice" ? Rational(2) : Rational(Int(m[3])!))); continue }
            var ledger = Ledger(s)
            var count = 0
            while let m = ledger.take("(?:(?:and|but|while) )?(?:the |a )?(?:probability|chance) (?:that|of) ((?:(?!\\bprobability\\b|\\bchance\\b).)+?) ?(?:is|=|was|will be) ?(?:only )?\(value)(?![\\d.])(?: ?,)?") ?? ledger.take("(?:the )?(?:probability|chance) (?:it|he|she|they) ((?:(?!\\bprobability\\b|\\bchance\\b).)+?) is \(value)(?![\\d.])") {
                guard let p = Words.value(m[2].replacingOccurrences(of: " ", with: "")), p.numerator >= 0, p <= Rational(1) else { return nil }
                facts.append(Fact(phrase: m[1], value: p, when: when, stems: Set(label(m[1])))); count += 1
            }
            if when != nil { guard count == 1, ledger.isSpent() else { return nil }; continue }
            if count > 0 { guard !ledger.has(#"\d|\bnot\b|\bif\b"#) else { return nil } }
            let rest = ledger.rest.replacingOccurrences(of: "¤", with: " ").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " ,."))
            if !rest.isEmpty, count == 0 || Words.stems(rest).count > 0 { left.append(rest) }
        }
        guard !facts.isEmpty || !unknowns.isEmpty else { return nil }
        let inDecimals = !facts.contains { fact in question.text.contains("/") && fact.value.denominator > 1 } && !question.text.contains("%")
        let writer = Writer(inDecimals: inDecimals, form: question.form, text: question.text)

        // The letter's value: they add up to 1.
        if let letter {
            // (Each of the three told once.)
            if needsAll { guard facts.count + unknowns.count == 3, facts.allSatisfy({ $0.when == nil }), (isThreeWay ? ["late", "early", "punctual"] : ["win", "lose|losing", "drew"]).allSatisfy({ word in (facts.map(\.phrase) + unknowns.map(\.label)).filter { Words.has("\\b(?:\(word))", $0) }.count == 1 }) else { return nil } }
            guard !unknowns.isEmpty, same.isEmpty, left.allSatisfy({ !$0.contains(where: \.isNumber) }) else { return nil }
            var sum = Rational(0), all = Rational(0)
            for fact in facts { guard let next = sum + fact.value else { return nil }; sum = next }
            for unknown in unknowns { guard let next = all + unknown.times else { return nil }; all = next }
            guard let rest = Rational(1) - sum, rest.numerator > 0, let x = rest / all else { return nil }
            let front: Expr = .integer(1) - (facts.count == 1 ? writer.show(facts[0].value) : .add(facts.map { writer.show($0.value) }))
            var steps = [Step("Use that they add up to 1", "One of them has to happen, so take the ones that are known from 1.", [MathLine(all == Rational(1) ? .symbol(letter) : PlainAnswer.decimal(all) * .symbol(letter), facts.isEmpty ? .integer(1) : front)])]
            if all != Rational(1) { steps.append(Step("Divide by \(PlainAnswer.written(all))", "That leaves \(letter) on its own.")) }
            return PlainAnswer.chance(x, sum: all == Rational(1) ? front : PlainAnswer.over(facts.isEmpty ? .integer(1) : writer.show(rest), PlainAnswer.decimal(all)), steps, form: question.form, inDecimals: inDecimals, text: question.text)
        }
        guard unknowns.isEmpty else { return nil }
        if facts.contains(where: { $0.when != nil }) { return same.isEmpty ? tree(facts, left, ask, writer) : nil }
        // One thing that comes out one of several ways, or things that happen side by side.
        let isOneThing = Words.has(#"\bspinner\b|\bdice\b|\bdie\b|\bcoin\b|\bcounters?\b|\bbeads?\b|\bballs?\b|\bsweets?\b|\bmarbles?\b|\bdiscs?\b"#, text) || (Words.has(#"\bbag\b|\bbox\b"#, text) && facts.allSatisfy { $0.stems.count == 1 })
            // Early, late or on time; by car or by bus: one journey is only one of them.
            || isThreeWay || (facts.count >= 2 && facts.allSatisfy { Words.has(#"\bby (?:car|bus|train|bike|tram|taxi|bicycle)\b|\bwalks\b|\bcycles\b|\bdrives\b"#, $0.phrase) } && Set(facts.map { Words.groups(#"^(?:that )?(\w+)"#, in: $0.phrase)?[1].lowercased() ?? "" }.filter { !["he", "she", "they"].contains($0) }).count <= 1) || facts.contains { $0.stems.contains("draw") } || left.contains { Words.has(#"\bcan only\b"#, $0) }
            || facts.allSatisfy { ["red", "blue", "green", "yellow", "black", "white", "orange", "pink", "purple"].map(Words.stem).contains($0.stems.first ?? "") && $0.stems.count == 1 }
        if isOneThing || !same.isEmpty || evenRest { return oneThing(facts, same, left, ask, writer, text, evenRest: evenRest) }
        return sideBySide(facts, left, ask, writer, text)
    }

    /// How chances are written in the working: as decimals where the question has decimals.
    struct Writer {
        var inDecimals: Bool, form: AnswerForm, text: String
        func show(_ value: Rational) -> Expr { inDecimals || value.isInteger ? PlainAnswer.decimal(value) : PlainAnswer.fraction(value.numerator, value.denominator) }
    }

    // MARK: How many goes

    /// How many times it's done, from the sentences that aren't about chances. Nil where one of them says something that isn't known.
    private static func goes(_ left: [String], _ event: String, known: Set<String>, isExpected: Bool) -> (k: Int, named: Set<String>)? {
        var k: Int?, named = Set<String>()
        func set(_ n: Int) -> Bool { guard k == nil || k == n else { return false }; k = n; return true }
        for sentence in left {
            if Words.has(#"\bindependent\b"#, sentence), !sentence.contains(where: \.isNumber), !Words.has(#"\bnot independent\b"#, sentence) { continue }
            var ledger = Ledger(sentence)
            if Words.has(#"\b(?:without replacement|not replaced|not put back|eats?|more|fewer|less|added|removed|changed?|different|another|other|new|instead|after|before|until|except|half|already)\b"#, sentence) { return nil }
            _ = ledger.take(#"\b(?:then |and )*(?:replaced|puts it back|put back|replaces it|is replaced|with replacement)\b"#)
            var numbers: [Int] = ledger.takeAll(#"\b(?:(\d+) times?|(\d+)(?= [a-z]+)|(once)|(twice))\b"#).map { m in m[3].isEmpty ? (m[4].isEmpty ? Int(m[1].isEmpty ? m[2] : m[1]) ?? 0 : 2) : 1 }
            // A week of days, seven sections: how it's made isn't how often it's done.
            if numbers.count == 1, Words.has(#"\b\d+ (?:equal )?(?:sections|sides|faces|colours)\b"#, sentence) { numbers = [] }
            guard numbers.count <= 1, !ledger.has(#"\d"#) else { return nil }
            if let n = numbers.first { guard set(n) else { return nil } }
            named.formUnion(Words.stems(sentence))
        }
        if !isExpected {
            // "Both days", "all 3", "either of 2 days", "the next 2 planes"
            if Words.has(#"\bboth\b|\btwice\b"#, event) { guard set(2) else { return nil } }
            for m in Words.every(#"\b(?:all|next) (\d)\b(?!th)|\b(?:of(?: the| his| her| these)?|on|in|the) (\d) (?!both|each|and|or|twice|times|on|then|in\b)[a-z]"#, in: event) { guard let n = Int(m[1].isEmpty ? m[2] : m[1]), set(n) else { return nil } }
            if k == nil, let m = Words.groups(#"\b(?:either|neither)\b"#, in: event), !m.isEmpty { k = 2 }
        }
        return (k ?? 1, named)
    }

    // MARK: One thing

    private static func oneThing(_ facts: [Fact], _ same: [(String, String, Rational)], _ left: [String], _ ask: ChanceAsk, _ writer: Writer, _ text: String, evenRest: Bool) -> Problem? {
        // Two spinners, or two bags, aren't one thing.
        guard !Words.has(#"\b(?:spinner|bag|box|dice|coin) [A-Z1-9]\b(?! times)|\bspinners\b|\bbags\b|\bcoins\b|\b2 (?:biased )?dice\b|\banother (?:spinner|bag|dice|coin)\b|\bred dice\b|\bblue dice\b"#, text), ask.given == nil || ask.kind == .expectedGap else { return nil }
        // Everything it could be, where that's said.
        var names: [String] = [], isClosed = false, rest: [String] = [], total: Int?
        // "There are 24 blue beads", "The rest are red"
        var have: (name: String, n: Int)?, others: String?
        for sentence in left {
            if let m = Words.groups(#"^(.*?)(?:can (?:only )?(?:land on|be)|lands on|contains(?: only)?|there are(?: only)?|has(?: only)?|can(?: only)?) (?:either )?(?:only )?((?:[a-z0-9]+(?: (?!or\b|and\b)[a-z]+)?(?:, or |, and |, | or | and ))+[a-z0-9]+)((?: [a-z]+){0,4})$"#, in: sentence), !m[2].contains(where: \.isNumber) || Words.has(#"^\d(?:, \d)*,? (?:or|and) \d$"#, m[2]) {
                guard !isClosed else { return nil }
                names = Words.every(#"([A-Za-z0-9]+)(?: (?!or\b|and\b)[a-z]+)?(?:, or |, and |, | or | and |$)"#, in: m[2]).map { Words.stem($0[1]) }
                isClosed = names.count >= 2; continue
            }
            // "There are 60 counters in the bag."
            if let m = Words.groups(#"^(?:there are|the (?:bag|box|jar) (?:contains|has)|a (?:bag|box|jar) (?:contains|has)|in (?:the|a) (?:bag|box|jar),? there are) (?:only |exactly )?(\d+) ([a-z]+)(?: ([a-z]+))?(?: in (?:the|a) [a-z]+)?$|^(\d+) of the ()(?:[a-z]+) (?:in the [a-z]+ )?are ([a-z]+)$"#, in: sentence), let n = Int(m[1].isEmpty ? m[4] : m[1]),
               let name = [m[2], m[3], m[6]].filter({ !$0.isEmpty }).map(Words.stem).first(where: { !Self.things.contains($0) }), facts.contains(where: { $0.stems.contains(name) }) {
                guard have == nil else { return nil }; have = (name, n); continue
            }
            if have != nil || ask.kind == .count, let m = Words.groups(#"^(?:all )?the (?:rest|others|other [a-z]+)(?: of the [a-z]+)? are ([a-z]+)$"#, in: sentence) { others = Words.stem(m[1]); continue }
            if let m = Words.groups(#"^(?:there are|the bag contains|a bag contains|the box contains|a box contains) (\d+) (?:counters|balls|beads|sweets|marbles|discs|cards)(?: in (?:the|a) [a-z]+)?(?: (?:altogether|in total))?$"#, in: sentence) { guard total == nil else { return nil }; total = Int(m[1]); continue }
            rest.append(sentence)
        }
        // "The rest are white", after all the others have been told of.
        if have == nil, others == nil, !isClosed, let at = rest.firstIndex(where: { Words.has(#"^(?:all )?the (?:rest|others|other [a-z]+)(?: of the [a-z]+)? are [a-z]+$"#, $0) }), let last = Words.groups(#"([a-z]+)$"#, in: rest[at]) {
            var all: [Set<String>] = facts.map(\.stems) + [[Words.stem(last[1])]]
            for pair in same { all += [Set(label(pair.0)), Set(label(pair.1))] }
            guard all.allSatisfy({ $0.count == 1 }) else { return nil }
            names = Array(Set(all.flatMap { $0 })).sorted(); isClosed = names.count >= 2; rest.remove(at: at)
        }
        if let others { guard !isClosed, facts.count == 1, let one = facts[0].stems.first, facts[0].stems.count == 1, one != others else { return nil }; names = [one, others]; isClosed = true }
        if Words.has(#"\bcoin\b"#, text) { guard !isClosed else { return nil }; names = ["head", "tail"]; isClosed = true }
        else if !isClosed, facts.contains(where: { $0.stems.contains("draw") }) { names = [Words.stem("wins"), "draw", Words.stem("loses")]; isClosed = true }
        else if !isClosed, Words.has(#"\bpunctual\b|\bearly\b"#, text), Words.has(#"\blate\b"#, text) { names = ["early", "late", "punctual"].map(Words.stem); isClosed = true }
        else if !isClosed, Words.has(#"\b(?:dice|die)\b"#, text), !Words.has(#"-sided"#, text) { names = (1...6).map(String.init); isClosed = true }
        var chances: [(name: String, value: Rational)] = []
        for fact in facts {
            let results = fact.stems.intersection([Words.stem("wins"), "draw", Words.stem("loses"), "early", Words.stem("late"), "punctual"])
            guard fact.stems.count == 1 || results.count == 1, let name = results.first ?? fact.stems.first, !chances.contains(where: { $0.name == name }), !isClosed || names.contains(name) else { return nil }
            chances.append((name, fact.value))
        }
        var sum = Rational(0)
        for one in chances { guard let next = sum + one.value else { return nil }; sum = next }
        guard let missing = Rational(1) - sum, missing.numerator >= 0 else { return nil }
        // Those that aren't told yet.
        var unknown = isClosed ? names.filter { name in !chances.contains { $0.name == name } } : []
        var lead: [Step] = [], found: [String: (Rational, Expr)] = [:], told: [String: (title: String, how: String)] = [:]
        let known: Expr = chances.count == 1 ? writer.show(chances[0].value) : .add(chances.map { writer.show($0.value) })
        if evenRest {
            guard isClosed, same.isEmpty, unknown.count >= 2, let each = missing / Rational(unknown.count) else { return nil }
            lead = [Step("Find what's left for the others", "All the chances add up to 1, so take the ones that are known from 1.", [MathLine(.integer(1) - known, writer.show(missing))])]
            for name in unknown { told[name] = ("Share it equally", "The others all have the same chance, so divide by how many of them there are."); chances.append((name, each)); found[name] = (each, PlainAnswer.over(writer.show(missing), .integer(unknown.count))) }
            unknown = []
        } else if !same.isEmpty {
            guard same.count == 1, let a = label(same[0].0).first, let b = label(same[0].1).first, label(same[0].0).count == 1, label(same[0].1).count == 1 else { return nil }
            if let of = chances.first(where: { $0.name == b }) {
                // Twice one that's known.
                guard unknown.contains(a) || !isClosed, let value = of.value * same[0].2 else { return nil }
                told[a] = ("Use the chance it's compared with", same[0].2 == Rational(1) ? "It has the same chance as \(b)." : "It's \(PlainAnswer.shown(same[0].2)) times the chance of \(b).")
                chances.append((a, value)); found[a] = (value, PlainAnswer.decimal(same[0].2) * writer.show(of.value))
                unknown.removeAll { $0 == a }
                guard let less = missing - value, less.numerator >= 0 else { return nil }
                if unknown.count == 1 { chances.append((unknown[0], less)); found[unknown[0]] = (less, .integer(1) - .add(chances.dropLast().map { writer.show($0.value) })); unknown = [] }
            } else {
                guard isClosed, Set(unknown) == [a, b], let parts = same[0].2 + Rational(1), let one = missing / parts, let more = one * same[0].2 else { return nil }
                lead = [Step("Find what's left for the two of them", "All the chances add up to 1, so take the ones that are known from 1.", [MathLine(.integer(1) - known, writer.show(missing))])]
                chances += [(b, one), (a, more)]
                if same[0].2.denominator > 1 {
                    // In a ratio: so many parts each.
                    let p = same[0].2.numerator, q = same[0].2.denominator
                    guard let part = missing / Rational(p + q) else { return nil }
                    lead.append(Step("Share it in the ratio \(p) : \(q)", "That's \(p + q) parts.", [MathLine(PlainAnswer.over(writer.show(missing), .integer(p + q)), writer.show(part))]))
                    told[a] = ("Multiply by its number of parts", "Its number in the ratio is how many of the parts it has."); told[b] = told[a]
                    found[b] = (one, .integer(q) * writer.show(part)); found[a] = (more, .integer(p) * writer.show(part))
                } else {
                    told[b] = same[0].2 == Rational(1) ? ("Halve it", "The two have the same chance, so they share what's left equally.") : ("Share it into equal parts", "\(a) is \(PlainAnswer.written(same[0].2)) times as likely as \(b), so think of \(b) as 1 part and \(a) as \(PlainAnswer.written(same[0].2)).".capitalizedFirst)
                    told[a] = told[b]
                    found[b] = (one, PlainAnswer.over(writer.show(missing), PlainAnswer.decimal(parts)))
                }
                if same[0].2.denominator == 1 { found[a] = (more, same[0].2 == Rational(1) ? PlainAnswer.over(writer.show(missing), .integer(2)) : PlainAnswer.decimal(same[0].2) * writer.show(one)) }
                unknown = []
            }
        } else if unknown.count == 1 { chances.append((unknown[0], missing)); found[unknown[0]] = (missing, .integer(1) - known); unknown = [] }
        // As a space to be read against, with sizes over one bottom.
        var bottom = 1
        for one in chances { guard let next = lcm(bottom, one.value.denominator), next <= 1_000_000 else { return nil }; bottom = next }
        var space = Space(kind: .spinner, outcomes: chances.filter { $0.value.numerator > 0 }.map { Outcome(labels: [$0.name], number: Int($0.name), count: $0.value.numerator * (bottom / $0.value.denominator), shown: $0.name) }, isScaled: true)
        let over = bottom - space.total
        guard over >= 0 else { return nil }
        if over > 0 { space.outcomes.append(Outcome(shown: "other")) ; space.outcomes[space.outcomes.count - 1].count = over }
        if ask.kind == .count, let have {
            // How many there are, from how many of one kind there are.
            guard total == nil, rest.allSatisfy({ !$0.contains(where: \.isNumber) }), let p = chances.first(where: { $0.name == have.name })?.value, let all = Rational(have.n) / p, all.isInteger else { return nil }
            let sum = PlainAnswer.over(.integer(have.n), writer.show(p)), part = Format.text(writer.show(p)).replacingOccurrences(of: "/", with: "∕")
            let why = "\(have.n) is \(part) of them all, " + (writer.inDecimals ? "so divide by \(part)." : p.numerator == 1 ? "so multiply by \(p.denominator)." : "so divide by \(p.numerator) to find 1∕\(p.denominator) of them, then multiply by \(p.denominator).")
            let left = label(ask.event)
            if left.isEmpty { return PlainAnswer.number(all, sum: sum, [Step("Work back to them all", why)], form: writer.form, text: writer.text) }
            guard left.count == 1, isClosed, names.contains(left[0]), !Words.has(#"\bnot\b"#, ask.event), left[0] != have.name || false, let share = chances.first(where: { $0.name == left[0] })?.value, let n = all * share, n.isInteger else { return nil }
            let steps = [Step("Work back to them all", why, [MathLine(sum, .integer(all.numerator))])]
            return names.count == 2 ? PlainAnswer.number(n, sum: .integer(all.numerator) - .integer(have.n), steps + [Step("Take away the ones that are known", "The rest are the others.")], form: writer.form, text: writer.text)
                : PlainAnswer.number(n, sum: .integer(all.numerator) * writer.show(share), steps + [Step("Find that share of them", "Multiply how many there are by its chance.")], form: writer.form, text: writer.text)
        }
        guard have == nil else { return nil }
        let isExpected = ask.kind != .probability
        guard let (k, more) = goes(rest, ask.event, known: Set(names), isExpected: isExpected) else { return nil }
        space.nouns = more.union(things).union(facts.reduce(Set<String>()) { $0.union($1.stems) }).subtracting(chances.map(\.name))
        let count = isExpected ? 1 : k
        // (How many are in the bag needs to be told how many there are.)
        guard count <= 6, total == nil || isExpected, ask.kind != .count || (total != nil && k == 1) else { return nil }
        let reader = EventReader(goes: Array(repeating: space, count: count))
        if ask.kind == .expectedGap {
            // "How many more heads than tails would you expect?"
            guard total == nil, k >= 2, let more = reader.event(ask.event), let fewer = ask.given.flatMap(reader.event), let a = work(reader.goes, more, writer, found: found, told: told), let b = work(reader.goes, fewer, writer, found: found, told: told),
                  let gap = a.0 - b.0, gap.numerator >= 0, let number = gap * Rational(k) else { return nil }
            let n = Expr.integer(k), x = n * writer.show(a.0), y = n * writer.show(b.0)
            guard let first = a.0 * Rational(k), let second = b.0 * Rational(k) else { return nil }
            var steps = lead
            for (name, how) in found { steps.append(Step("Find the chance of a \(name)", told[name]?.how ?? "They all add up to 1, so take what's known from 1.", [MathLine(how.1, writer.show(how.0))])) }
            return PlainAnswer.number(number, sum: PlainAnswer.decimal(first) - PlainAnswer.decimal(second), steps + [Step("Find how many of each to expect", "Multiply each chance by how many times it's done.", [MathLine(x, PlainAnswer.decimal(first)), MathLine(y, PlainAnswer.decimal(second))]), Step("Take one from the other", "That's how many more there should be.")], form: writer.form, text: writer.text)
        }
        guard let event = reader.event(ask.event.replacingOccurrences(of: #"\bby (?=(?:car|bus|train|bike|tram|taxi|bicycle)\b)"#, with: "", options: .regularExpression)) else { return nil }
        guard let (value, sumExpr, steps) = work(reader.goes, event, writer, found: found, told: told, bottom: bottom) else { return nil }
        // Those that aren't told can only be counted on where they can't make a difference.
        if ask.kind == .probability { return PlainAnswer.chance(value, sum: sumExpr, lead + steps, form: writer.form, inDecimals: writer.inDecimals, text: writer.text) }
        guard isExpected, total == nil || k == 1 else { return nil }
        return expected(value, sumExpr, times: total ?? k, lead + steps, writer)
    }

    private static func lcm(_ a: Int, _ b: Int) -> Int? {
        var x = a, y = b
        while y != 0 { (x, y) = (y, x % y) }
        let (all, over) = (a / x).multipliedReportingOverflow(by: b)
        return over ? nil : all
    }

    private static func expected(_ chance: Rational, _ sum: Expr, times: Int, _ steps: [Step], _ writer: Writer) -> Problem? {
        guard times >= 2, let number = chance * Rational(times) else { return nil }
        var steps = steps
        let line = MathLine(sum, writer.show(chance))
        // (The chance as it's told, 1/20, has nothing to be worked out.)
        if case .number = sum {} else if Format.text(line.parts[0]) != Format.text(line.parts[1]) {
            if let last = steps.last, last.lines.isEmpty { steps[steps.count - 1].lines = [line] } else { steps.append(Step("Find the chance", "", [line])) }
        }
        return PlainAnswer.number(number, sum: .integer(times) * writer.show(chance), steps + [Step("Multiply the chance by \(times)", "It's that share of the \(times).")], form: writer.form, text: writer.text)
    }

    // MARK: The working

    /// The chance of an event over goes that don't affect each other, with each one's sizes over `bottom`.
    private static func work(_ goes: [Space], _ event: ChanceEvent, _ writer: Writer, found: [String: (Rational, Expr)] = [:], told: [String: (title: String, how: String)] = [:], bottom: Int? = nil) -> (Rational, Expr, [Step])? {
        func part(_ test: ChanceTest, _ space: Space) -> Rational? { Rational.make(space.outcomes.filter(test).reduce(0) { $0 + $1.count }, space.total) }
        if goes.count == 1 {
            let space = goes[0], fits = space.outcomes.filter { event.holds([$0]) }, others = space.outcomes.filter { !event.holds([$0]) }
            // (Something that isn't told of may be left over, but it isn't something that can be asked for.)
            guard !fits.isEmpty, !others.isEmpty || fits.count > 1, let value = Rational.make(fits.reduce(0) { $0 + $1.count }, space.total) else { return nil }
            func size(_ outcome: Outcome) -> Rational { Rational.make(outcome.count, space.total)! }
            if fits.count == 1, let one = found[fits[0].shown] { let it = told[fits[0].shown]; return (value, one.1, [Step(it?.title ?? "Use that they add up to 1", it?.how ?? "One of them has to happen, so take the ones that are known from 1.")]) }
            if fits.contains(where: { $0.labels.isEmpty && $0.number == nil }) || (others.count == 1 && fits.count > 1 && !(others[0].labels.isEmpty && others[0].number == nil)) {
                guard others.allSatisfy({ !$0.labels.isEmpty || $0.number != nil }), !others.isEmpty else { return nil }
                return (value, .integer(1) - (others.count == 1 ? writer.show(size(others[0])) : .add(others.map { writer.show(size($0)) })), [Step("Take it from 1", "It either happens or it doesn't, so the two chances add up to 1.")])
            }
            var steps: [Step] = []
            for one in fits { if let how = found[one.shown] { steps.append(Step("Find the chance that isn't told", told[one.shown]?.how ?? "They all add up to 1, so take what's known from 1.", [MathLine(how.1, writer.show(how.0))])) } }
            // (It not happening, from the chance that it does.)
            if fits.count == 1, others.count == 1, fits[0].labels == ["¬"] { return (value, .integer(1) - writer.show(size(others[0])), steps + [Step("Take it from 1", "It either happens or it doesn't, so the two chances add up to 1.")]) }
            if fits.count == 1 { return (value, writer.show(value), steps) }
            return (value, .add(fits.map { writer.show(size($0)) }), steps + [Step("Add them", "They can't happen together, so add their chances.")])
        }
        // Everything that could come up.
        guard goes.reduce(1.0, { $0 * Double($1.outcomes.count) }) <= 20_000 else { return nil }
        var value = Rational(0), isBroken = false
        func go(_ so: [Outcome], _ weight: Rational) {
            if so.count == goes.count { if event.holds(so) { if let next = value + weight { value = next } else { isBroken = true } }; return }
            let space = goes[so.count]
            for outcome in space.outcomes { if let one = Rational.make(outcome.count, space.total), let next = weight * one { go(so + [outcome], next) } else { isBroken = true } }
        }
        go([], Rational(1))
        guard !isBroken, value.numerator > 0, !event.ways.isEmpty, event.ways.count <= 10 else { return nil }
        var ways: [(name: String, expr: Expr, value: Rational)] = []
        for way in event.ways {
            var product = Rational(1), factors: [Expr] = []
            for (test, space) in zip(way.tests, goes) { guard let one = part(test, space), let next = product * one else { return nil }; product = next; factors.append(writer.show(one)) }
            if product.numerator > 0 { ways.append((way.name, .multiply(factors), product)) }
        }
        var sum = Rational(0)
        for way in ways { guard let next = sum + way.value else { return nil }; sum = next }
        guard !ways.isEmpty, let total = event.isRest ? Rational(1) - sum : sum, total == value else { return nil }
        var steps: [Step] = []
        // One that isn't told, found first.
        for (name, how) in found.sorted(by: { $0.key < $1.key }) where goes[0].outcomes.contains(where: { $0.shown == name }) && event.ways.contains(where: { way in way.tests.contains { test in goes[0].outcomes.contains { $0.shown == name && test($0) } && goes[0].outcomes.filter(test).count == 1 } }) {
            steps.append(Step("Find the chance that isn't told", told[name]?.how ?? "They all add up to 1, so take what's known from 1.", [MathLine(how.1, writer.show(how.0))]))
        }
        let why = "One doesn't change the other, so multiply their chances."
        let isEven = ways.count > 2 && ways.allSatisfy { $0.value == ways[0].value }
        var expr: Expr = isEven ? .integer(ways.count) * ways[0].expr : (ways.count == 1 ? ways[0].expr : .add(ways.map(\.expr)))
        if ways.count == 1 {
            if event.isRest {
                steps += [Step("Find the chance it doesn't happen", why, [MathLine(ways[0].expr, writer.show(ways[0].value))]), Step("Take it from 1", "It either happens or it doesn't, so what's left is the chance that it does.")]
                expr = .integer(1) - writer.show(ways[0].value)
            } else { steps.append(Step("Multiply the chances", why)) }
        } else {
            let kind = event.isRest ? "doesn't happen" : "can happen"
            steps.append(Step(isEven ? "Find the chance of one way it \(kind)" : "Find each way it \(kind)", why, (isEven ? [ways[0]] : ways).map { MathLine($0.expr, writer.show($0.value)) }))
            steps.append(isEven ? Step("Count how many ways there are", "There are \(ways.count), each with the same chance.").hinted(nil, "They all have that same chance, so multiply it by how many ways there are." + (event.isRest ? " Then take it from 1." : ""))
                : Step("Add them up", "They can't happen together, so add their chances.", event.isRest ? [MathLine(.add(ways.map { writer.show($0.value) }), writer.show(sum))] : []))
            if event.isRest, !isEven { steps.append(Step("Take it from 1", "It either happens or it doesn't, so what's left is the chance that it does.")) }
            if event.isRest { expr = .integer(1) - expr }
        }
        return (value, expr, steps)
    }

    private static func yesNo(_ labels: Set<String>, _ p: Rational, nouns: Set<String>) -> Space? {
        guard p.numerator > 0, p < Rational(1) else { return nil }
        return Space(kind: .bag, outcomes: [Outcome(labels: labels, count: p.numerator, shown: "yes"), Outcome(labels: ["¬"], count: p.denominator - p.numerator, shown: "no")], nouns: nouns, isScaled: true)
    }

    // MARK: Things that happen or don't

    private static let days: Set<String> = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]

    /// Everything a phrase names, people and days too.
    private static func all(_ phrase: String) -> Set<String> {
        Set(phrase.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "-" }).map { String($0) }.filter { !Words.filler.contains($0.lowercased()) && !["will", "being", "gets"].contains($0.lowercased()) }.map { Words.stem($0) })
    }

    private static func sideBySide(_ facts: [Fact], _ left: [String], _ ask: ChanceAsk, _ writer: Writer, _ text: String) -> Problem? {
        guard ask.given == nil, ask.kind == .probability || ask.kind == .expected, facts.count <= 3 else { return nil }
        // (A fact told as its opposite: "The probability that she is not late is 0.8".)
        var facts = facts
        for at in facts.indices where Words.has(#"\bnot\b"#, facts[at].phrase) {
            guard let other = Rational(1) - facts[at].value else { return nil }
            facts[at].phrase = facts[at].phrase.replacingOccurrences(of: #"\b(?:(?:does|do|will|is|are) )?not (?:be )?"#, with: "", options: .regularExpression)
            facts[at].value = other; facts[at].stems = Set(label(facts[at].phrase))
        }
        guard facts.allSatisfy({ !$0.stems.isEmpty && !Words.has(#"\bor\b|\band\b|\bboth\b|\bneither\b|\beither\b|\bat least\b|\bonly\b"#, $0.phrase) }) else { return nil }
        let event = ask.event
        if facts.count == 1 {
            let fact = facts[0]
            guard let (k, more) = goes(left, event, known: fact.stems, isExpected: ask.kind == .expected) else { return nil }
            let nouns = more.union(things).union(all(fact.phrase)).subtracting(core(fact, event))
            guard let space = yesNo(core(fact, event), fact.value, nouns: nouns) else { return nil }
            let count = ask.kind == .expected ? 1 : k
            guard count <= 6 else { return nil }
            var phrase = event.replacingOccurrences(of: #"\b(?:the )?next \d (?:[a-z]+ (?:are|is) )?"#, with: "", options: [.regularExpression, .caseInsensitive])
            if ask.kind == .expected { phrase = phrase.replacingOccurrences(of: #"^(?:people|\#(Words.stem("people"))) "#, with: "", options: .regularExpression) }
            let reader = EventReader(goes: Array(repeating: space, count: count))
            guard let wanted = reader.event(phrase), let (value, sum, steps) = work(reader.goes, wanted, writer) else { return nil }
            if ask.kind == .expected { return expected(value, sum, times: k, steps, writer) }
            guard ask.kind == .probability else { return nil }
            return PlainAnswer.chance(value, sum: sum, steps, form: writer.form, inDecimals: writer.inDecimals, text: writer.text)
        }
        guard ask.kind == .probability, let (k, more) = goes(left, "", known: [], isExpected: false), k == 1 || k == facts.count else { return nil }
        // What tells them apart: a day, a name, or what happens.
        let sets = facts.map { all($0.phrase) }
        let marks = sets.indices.map { at in sets[at].subtracting(sets.indices.filter { $0 != at }.reduce(Set<String>()) { $0.union(sets[$1]) }) }
        let shared = facts.dropFirst().reduce(facts[0].stems) { $0.intersection($1.stems) }
        guard marks.allSatisfy({ !$0.isEmpty }) else { return nil }
        let here = all(event), hit = marks.indices.filter { !marks[$0].isDisjoint(with: here) }
        func space(_ at: Int, _ labels: Set<String>) -> Space? { yesNo(labels, facts[at].value, nouns: more.union(things).union(sets.reduce(Set<String>()) { $0.union($1) }).subtracting(labels)) }
        func finish(_ goes: [Space], _ wanted: ChanceEvent) -> Problem? {
            guard let (value, sum, steps) = work(goes, wanted, writer) else { return nil }
            return PlainAnswer.chance(value, sum: sum, steps, form: writer.form, inDecimals: writer.inDecimals, text: writer.text)
        }
        let isCounted = Words.has(#"\bboth\b|\ball\b|\bneither\b|\beither\b|\bat least\b|\bonly (?:one|1)\b|\bexactly\b|\bjust (?:one|1)\b|\bnone\b|\bno\b"#, event)
        if hit.count == 1, !isCounted {
            // Only one of them is asked about.
            let at = hit[0], labels = shared.isEmpty ? core(facts[at], event) : shared
            guard !Words.has(#"\band\b|\bor\b|\bbut\b"#, event), !here.isDisjoint(with: labels), let one = space(at, labels), let wanted = EventReader(goes: [one]).event(event) else { return nil }
            return finish([one], wanted)
        }
        if hit.count == facts.count, facts.count == 2, !Words.has(#"\bneither\b|\beither\b|\bat least\b|\bonly\b|\bexactly\b|\bor\b"#, event) {
            // "Amir passes and Beth does not", "it rains on both Saturday and Sunday"
            if !shared.isEmpty, Words.has(#"\bboth\b"#, event), let a = space(0, shared), let b = space(1, shared) {
                let bare = event.replacingOccurrences(of: #"\bboth (?:on )?[A-Z][a-z]+ and (?:on )?[A-Z][a-z]+\b"#, with: "both", options: .regularExpression)
                guard let wanted = EventReader(goes: [a, b]).event(bare) else { return nil }
                return finish([a, b], wanted)
            }
            guard let m = Words.groups(#"^(.+?),? (?:and|but) (.+)$"#, in: event), !m[2].contains(" and ") else { return nil }
            var tests: [Int: ChanceTest] = [:], spaces: [Int: Space] = [:]
            var verb = Set<String>()
            for half in [m[1], m[2]] {
                let words = all(half), its = marks.indices.filter { !marks[$0].isDisjoint(with: words) }
                guard its.count == 1, let at = its.first, tests[at] == nil else { return nil }
                var labels = shared.isEmpty ? core(facts[at], half) : shared, half = half
                // "… and Beth does not": what the first half said.
                if words.isDisjoint(with: labels) {
                    guard !shared.isEmpty, !verb.isEmpty else { return nil }
                    half = half.replacingOccurrences(of: #"\b(does|do|did|will|is)(?: not|n't)?(?: do)?$"#, with: "", options: .regularExpression) + (Words.has(#"\bnot\b|n't\b"#, half) ? " not " : " ") + verb.joined(separator: " ")
                    labels = verb
                }
                verb = labels.intersection(all(half)).isEmpty ? labels : labels.intersection(all(half))
                // (The label's own word may be cut down already, so it's put back as it is.)
                guard let one = space(at, labels) else { return nil }
                let isNot = Words.has(#"\bnot\b|n't\b"#, half)
                guard !Words.has(#"\bno\b|\bnever\b"#, half), words.subtracting(["not", "doesn", "t"]).isSubset(of: sets[at].union(more).union(sets.reduce(Set<String>()) { $0.union($1) }).union(["doe", "do"])) else { return nil }
                spaces[at] = one; tests[at] = isNot ? { $0.shown == "no" } : { $0.shown == "yes" }
            }
            guard let a = spaces[0], let b = spaces[1], let x = tests[0], let y = tests[1] else { return nil }
            return finish([a, b], ChanceEvent(holds: { x($0[0]) && y($0[1]) }, ways: [("", [x, y])]))
        }
        // "On both days", "only one of them passes", "neither of them", "at least one"
        guard !shared.isEmpty, isCounted, hit.isEmpty || Words.has(#"\bneither\b|\beither\b"#, event), !here.isDisjoint(with: shared) else { return nil }
        var bare = event
        if !hit.isEmpty {
            guard let m = Words.groups(#"\b(neither|either) ([A-Za-z]+) (?:nor|or) ([A-Za-z]+)"#, in: event), hit.count == 2, m[1].lowercased() == "neither" else { return nil }
            bare = event.replacingOccurrences(of: m[0], with: "neither")
        }
        let spaces = facts.indices.compactMap { space($0, shared) }
        guard spaces.count == facts.count, let wanted = EventReader(goes: spaces).event(bare) else { return nil }
        return finish(spaces, wanted)
    }

    /// The words of what happens that the question uses again: "late" of "late for school".
    private static func core(_ fact: Fact, _ event: String) -> Set<String> {
        let said = all(predicate(fact.phrase)).intersection(fact.stems), here = all(event).intersection(said)
        return here.isEmpty ? said : here
    }

    // MARK: A tree in words

    /// "The probability that it is raining is 0.3. If it is raining, the probability that Kay is late is 0.6. If it is not raining, …"
    private static func tree(_ facts: [Fact], _ left: [String], _ ask: ChanceAsk, _ writer: Writer) -> Problem? {
        guard ask.kind == .probability, facts.count == 3, left.allSatisfy({ !$0.contains(where: \.isNumber) }), let root = facts.first(where: { $0.when == nil }) else { return nil }
        let branches = facts.filter { $0.when != nil }
        guard branches.count == 2, !Words.has(#"\bnot\b"#, root.phrase) else { return nil }
        // (Where there are two branches, losing is not winning.)
        let turned = Words.has(#"\bwins?\b"#, root.phrase) ? "loses?" : Words.has(#"\bpass(?:es)?\b"#, root.phrase) ? "fails?" : Words.has(#"\bhits?\b"#, root.phrase) ? "misses|miss" : "\u{1}"
        func isNot(_ phrase: String) -> Bool { Words.has("\\bnot\\b|n't\\b|\\b(?:\(turned))\\b", phrase) }
        func bare(_ phrase: String) -> Set<String> { all(phrase.replacingOccurrences(of: "\\b(?:\(turned))\\b", with: turned == "loses?" ? "wins" : turned == "fails?" ? "passes" : "hits", options: .regularExpression).replacingOccurrences(of: #"\b(?:does|do|did|is) not\b|\bnot\b"#, with: "", options: .regularExpression)).subtracting(["be", "do"]) }
        let rain = bare(root.phrase)
        // "Sam wins the first game", then "she wins the second": the same person all through, so the name tells nothing apart.
        if branches.allSatisfy({ Words.has(#"^(?:he|she|they)\b"#, $0.phrase) }), let m = Words.groups(#"^([A-Z][a-z]+) "#, in: root.phrase, exact: true) {
            func plain(_ text: String) -> String { text.replacingOccurrences(of: "\\b\(m[1])\\b", with: "she", options: .regularExpression) }
            let same = facts.map { Fact(phrase: plain($0.phrase), value: $0.value, when: $0.when.map(plain), stems: $0.stems.subtracting([Words.stem(m[1])])) }
            return tree(same, left, ChanceAsk(kind: ask.kind, event: plain(ask.event), given: ask.given.map(plain), told: ask.told), writer)
        }
        guard isNot(branches[0].when!) != isNot(branches[1].when!), branches.allSatisfy({ !bare($0.when!).isEmpty && (bare($0.when!).isSubset(of: rain) || rain.isSubset(of: bare($0.when!))) }),
              !isNot(branches[0].phrase), !isNot(branches[1].phrase), bare(branches[0].phrase) == bare(branches[1].phrase) else { return nil }
        let yes = isNot(branches[0].when!) ? branches[1] : branches[0], no = isNot(branches[0].when!) ? branches[0] : branches[1]
        let late = bare(yes.phrase), lateOnly = late.subtracting(rain), rainOnly = rain.subtracting(late)
        guard !lateOnly.isEmpty, !rainOnly.isEmpty, let notRoot = Rational(1) - root.value, let a = root.value * yes.value, let b = notRoot * no.value, let both = a + b else { return nil }
        let people = Set(["he", "she", "it", "they", "will"])
        func says(_ phrase: String) -> (late: Bool, rain: Bool, rest: Bool) {
            let words = bare(phrase).subtracting(people)
            return (!words.isDisjoint(with: lateOnly), !words.isDisjoint(with: rainOnly), !words.isSubset(of: late.union(rain)))
        }
        let event = says(ask.event), show = writer.show
        // "He wins exactly one of the games", "it rains on both days": the same thing happening twice, counted.
        let shared = rain.intersection(late).subtracting(people)
        if ask.given == nil, !shared.isEmpty, let kind = [("one", #"\b(?:exactly|only|just) (?:1|one|once)\b"#), ("some", #"\bat least (?:1|one|once)\b"#), ("none", #"\bneither\b|\bnot\b.*\beither\b|\b(?:loses|lose|fails|misses) both\b"#), ("both", #"\bboth\b"#)].first(where: { Words.has($0.1, ask.event) })?.0 {
            let plain = Set(["exactly", "only", "just", "1", "one", "once", "at", "least", "neither", "either", "both", "2", "two", "of", "these", "day", "game", "match", "test", "race", "time", "go", "shot", "throw", "set", "round", "exam", "lose", "fail", "miss", "on", "in"].map(Words.stem))
            let words = bare(ask.event).subtracting(people), isTurned = Words.has(#"\b(?:loses?|fails?|miss(?:es)?)\b"#, ask.event)
            guard words.subtracting(plain).isSubset(of: shared), isTurned ? kind == "none" : !words.isDisjoint(with: shared), kind == "none" || !isNot(ask.event), let notYes = Rational(1) - yes.value, let notNo = Rational(1) - no.value, let two = root.value * yes.value, let first = root.value * notYes, let second = notRoot * no.value, let none = notRoot * notNo else { return nil }
            let firstLine = MathLine(show(root.value) * show(notYes), show(first)), secondLine = MathLine(show(notRoot) * show(no.value), show(second))
            switch kind {
            case "both": return PlainAnswer.chance(two, sum: show(root.value) * show(yes.value), [Step("Multiply along the branch", "Both have to happen.")], form: writer.form, inDecimals: writer.inDecimals, text: writer.text)
            case "none": return PlainAnswer.chance(none, sum: show(notRoot) * show(notNo), [Step("Find the chance of each not happening", "Take each from 1.", [MathLine(.integer(1) - show(root.value), show(notRoot)), MathLine(.integer(1) - show(no.value), show(notNo))]), Step("Multiply along the branch", "Neither happens.")], form: writer.form, inDecimals: writer.inDecimals, text: writer.text)
            case "some": guard let value = Rational(1) - none else { return nil }
                return PlainAnswer.chance(value, sum: .integer(1) - show(none), [Step("Find the chance that neither happens", "Multiply the chances of each one not happening.", [MathLine(show(notRoot) * show(notNo), show(none))]), Step("Take it from 1", "At least one is everything except neither.")], form: writer.form, inDecimals: writer.inDecimals, text: writer.text)
            default: guard let value = first + second else { return nil }
                return PlainAnswer.chance(value, sum: show(first) + show(second), [Step("Multiply along each branch", "The first happens and not the second, or the second and not the first.", [firstLine, secondLine]), Step("Add them up", "It can happen either way.")], form: writer.form, inDecimals: writer.inDecimals, text: writer.text)
            }
        }
        guard !event.rest, !Words.has(#"\bor\b|\beither\b|\bneither\b|\bboth\b|\bonly\b"#, ask.event) else { return nil }
        let lines = [MathLine(show(root.value) * show(yes.value), show(a)), MathLine(show(notRoot) * show(no.value), show(b))]
        let isLate = !isNot(ask.event)
        if let said = ask.given {
            // Turned round: "Given that Kay is late, find the probability that it is raining."
            let given = says(said)
            guard !given.rest, given.late, !given.rain, !isNot(said), event.rain, !event.late, let chance = (isLate ? a : b) / both else { return nil }
            return PlainAnswer.chance(chance, sum: PlainAnswer.over(show(isLate ? a : b), show(both)), [Step("Multiply along each branch", "Both things on a branch have to happen, so multiply their chances.", lines), Step("Add the two branches", "That's the chance of it happening at all.", [MathLine(show(a) + show(b), show(both))]), Step("Put the branch you want over the total", "It's known to have happened, so only those two branches count.")],
                                      form: writer.form, inDecimals: writer.inDecimals, text: writer.text)
        }
        if event.late, !event.rain {
            guard isLate || Rational(1) - both != nil else { return nil }
            let sum = show(root.value) * show(yes.value) + show(notRoot) * show(no.value)
            let steps = [Step("Find the other branch", "The two chances add up to 1.", [MathLine(.integer(1) - show(root.value), show(notRoot))]), Step("Multiply along each branch", "Both things on a branch have to happen, so multiply their chances.", lines)]
            if isLate { return PlainAnswer.chance(both, sum: sum, steps + [Step("Add them up", "It can happen either way.")], form: writer.form, inDecimals: writer.inDecimals, text: writer.text) }
            guard let not = Rational(1) - both else { return nil }
            return PlainAnswer.chance(not, sum: .integer(1) - show(both), steps + [Step("Add them up", "It can happen either way.", [MathLine(sum, show(both))]), Step("Take it from 1", "It either happens or it doesn't.")], form: writer.form, inDecimals: writer.inDecimals, text: writer.text)
        }
        if event.late, event.rain, let m = Words.groups(#"^(.+?),? (?:and|but) (.+)$"#, in: ask.event) {
            let first = says(m[1]), second = says(m[2])
            guard first.late != second.late, first.rain != second.rain, first.late != first.rain else { return nil }
            let rains = !isNot(first.rain ? m[1] : m[2]), comes = !isNot(first.late ? m[1] : m[2])
            let r = rains ? root.value : notRoot, l = rains ? yes.value : no.value
            guard let branch = comes ? l : Rational(1) - l, let value = r * branch else { return nil }
            return PlainAnswer.chance(value, sum: show(r) * show(branch), [Step("Multiply along the branch", "Both have to happen.")], form: writer.form, inDecimals: writer.inDecimals, text: writer.text)
        }
        return nil
    }
}
