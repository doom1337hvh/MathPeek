import Foundation

/// Chances found by counting: dice, coins, spinners, numbered cards, a pack of cards, the letters of a word, and things in a bag taken one after another.
/// What there is and what's done with it are read from the question's sentences, then everything that could come up is gone through and counted, so the
/// answer doesn't hang on a rule of thumb. The working is written the way it's taught: fractions multiplied along and added up, or counted out of all the pairs.
enum SampleSpaces {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\bprobabilit|\bchances?\b|\bexpect|\bestimate\b|\blikelihood\b|\boutcomes\b"#, input), Words.has(#"\brandom|\bdice\b|\bdie\b|\bspinners?\b|\bcoins?\b|\bcards?\b|\beat|\bpick|\btak|\bchoos"#, input),
              !Words.has(#"\bbiased\b|\bunfair\b|\bloaded\b|\bnot fair\b|\btable\b|\bfrequency\b|\bVenn\b|\btree diagram\b|\bP\(|\bset of data\b"#, input),
              let question = PlainQuestion.read(input), !ChanceAsk.isUnclear(question.text) else { return nil }
        var text = Words.grouped(question.text)
        for (word, digit) in [("three", 3), ("four", 4), ("five", 5), ("six", 6), ("seven", 7), ("eight", 8), ("nine", 9), ("ten", 10), ("twelve", 12), ("twenty", 20)] {
            text = text.replacingOccurrences(of: "\\b\(word)[- ](sided|faced)\\b", with: "\(digit)-$1", options: [.regularExpression, .caseInsensitive])
        }
        text = Words.numbered(text).replacingOccurrences(of: #"(\d+) (sided|faced)\b"#, with: "$1-$2", options: .regularExpression)
        var sentences = DataLists.sentences(text)
        // A list that stands by itself goes with the sentence before it: "Here are 5 number cards. 2 3 5 5 9"
        if let at = sentences.firstIndex(where: { $0.range(of: #"^\d+(?:,? (?:and )?\d+)+$"#, options: .regularExpression) != nil }), at > 0, Words.has(#"\bcards?\b|\bnumbers\b|\btiles\b|\bdiscs\b|\bcounters\b"#, sentences[at - 1]) {
            sentences[at - 1] += " numbered " + sentences[at]; sentences.remove(at: at)
        }
        guard sentences.count <= 9, let ask = ChanceAsk.read(sentences) else { return nil }
        var setup = Setup()
        for sentence in ask.told { guard setup.read(sentence) else { return nil } }
        guard setup.finish(ask) else { return nil }
        var found = setup.answer(ask, form: question.form, text: question.text)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    // MARK: What there is

    struct Setup {
        var spaces: [Space] = []
        /// How many are taken, where that's said, and whether each goes back.
        var picks = 0, isTogether = false, goesBack = false, isKept = false, fromEach = false
        var combined: String?
        /// Only some of them can be picked: "One of the boys is chosen", "A student who wears glasses is chosen".
        var only: String?
        /// "There are 20 counters in a bag", before it's said what they are.
        private var totalSaid: Int?, named: Set<String> = [], isFair = false, hasRest = false

        /// Words that say nothing more about what's done.
        private static let acting: Set<String> = Set("""
        take takes taken taking took pick picks picked picking choose chooses chosen choosing chose select selects selected draw draws drawn remove removes removed pull pulls pulled roll rolls rolled rolling throw throws thrown throwing threw
        toss tosses tossed flip flips flipped spin spins spun spinning random bag box jar tin packet drawer tray urn pot fair ordinary normal standard unbiased regular contain contains only some identical game play plays playing
        note notes noted noting record records recorded writes write written down looks look colour colours coloured number numbers score scores each time times lands land it's fairly once sections section sector sectors equal sized sizes size same shape
        dice die coin coins spinner spinners card cards out put puts turns turn over face facing side sides at up from class club group people room team contents following there's happy lucky raffle competition school shown shows here want wants going goes together done this repeated placed again carried
        """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init))

        private static let colours: Set<String> = ["red", "blue", "green", "yellow", "black", "white", "orange", "purple", "pink", "brown", "grey", "gold", "silver"]
        private static let range = #"(?:from )?(\d+) ?(?:to|-|up to) ?(\d+)(?:,? inclusive)?"#
        private static let list = #"(\d+(?:, ?\d+)*,? (?:and )?\d+(?: \d+)*)"#
        /// "3 red", "4 green counters", "6 blue"
        private static let stop = #"(?!(?:in|are|on|is|and|at|left|that|which|who|from|of|or|with|were|for|to|times|more|than|equal|sided|fair|have|has|inside|the|a|put|placed|was|all|each|numbered|random|cards? numbered|identical|different|spins|rolls)\b)"#
        private static let item = #"(\d+) \#(stop)([a-z]+)(?: \#(stop)([a-z]+))?"#
        private static let thing = #"(?:bag|box|jar|tin|packet|drawer|tray|urn|pot|set|pile|class|club|group|team|room|room|basket|bowl)"#

        private mutating func add(_ kind: Space.Kind, _ outcomes: [Outcome], name: String? = nil, nouns: Set<String> = []) { spaces.append(Space(kind: kind, outcomes: outcomes, name: name, nouns: nouns)) }

        private static func numbers(_ values: [Int]) -> [Outcome] {
            var seen: [Int] = []
            for value in values where !seen.contains(value) { seen.append(value) }
            return seen.map { one in Outcome(number: one, count: values.filter { $0 == one }.count, shown: String(one)) }
        }

        static func heads() -> [Outcome] { [Outcome(labels: ["head"], shown: "H"), Outcome(labels: ["tail"], shown: "T")] }

        static func cards() -> [Outcome] {
            var all: [Outcome] = []
            for (suit, colour) in [("heart", "red"), ("diamond", "red"), ("club", "black"), ("spade", "black")] {
                for rank in ["ace"] + (2...10).map(String.init) + ["jack", "queen", "king"] {
                    var labels: Set<String> = [Words.stem(suit), colour, Words.stem(rank)]
                    if ["jack", "queen", "king"].contains(rank) { labels.formUnion([Words.stem("picture"), "face", "fac", "court"]) }
                    all.append(Outcome(labels: labels, shown: "\(rank) of \(suit)s"))
                }
            }
            return all
        }

        private static func letters(_ word: String) -> [Outcome] {
            let all = Array(word.uppercased())
            var seen: [Character] = []
            for letter in all where !seen.contains(letter) { seen.append(letter) }
            return seen.map { one in Outcome(labels: [String(one).lowercased(), "AEIOU".contains(one) ? "vowel" : "consonant"], count: all.filter { $0 == one }.count, shown: String(one)) }
        }

        mutating func read(_ given: String) -> Bool {
            var s = given.replacingOccurrences(of: #"^(?:then|and|also|when|next|later|if|suppose|now|in a game|in one game),? "#, with: "", options: [.regularExpression, .caseInsensitive])
            // "The probability is the same for each", "Each section is equally likely"
            if Words.has(#"\bequally likely\b"#, s), !s.contains(where: \.isNumber) { isFair = true; return true }
            if Words.has(#"\bbiased\b"#, s) { return false }
            if Words.has(#"^(?:both|all|they|it|each)(?: of (?:them|these|the [a-z]+)| the [a-z]+| [a-z]+)? (?:is|are) fair$"#, s) { isFair = true; return true }
            s = s.replacingOccurrences(of: #"\b(?:its|the|her|his|their) (?:colours?|numbers?|scores?|letters?) (?:is|are) (?:then )?(?:noted|recorded|written down|observed)\b"#, with: " ", options: [.regularExpression, .caseInsensitive])
            var ledger = Ledger(s)
            let before = spaces.count
            if ledger.has(#"\bfair\b|\bunbiased\b|\bequal|\bordinary\b|\bnormal\b|\bsame size\b|\bregular\b"#) { isFair = true }

            // Whether what's taken goes back.
            if ledger.take(#"\bwithout (?:any )?replac(?:ement|ing(?: (?:it|them|the [a-z]+))?)|\b(?:is|are) not (?:replaced|put back|returned)(?: in(?:to)? the [a-z]+)?|\b(?:does|do|did) not (?:replace|put|return) (?:it|them|the [a-z]+)(?: back)?(?: (?:in|into|to) the [a-z]+)?|\b(?:without putting it back|not replaced|not put back)\b|\b(?:and )?(?:eats?|keeps?|ate|kept) (?:it|them|the [a-z]+)\b|\b(?:is |it is )?eaten\b"#) != nil { isKept = true }
            if ledger.take(#"\bwith replacement\b|\b(?:then |and |he |she )*(?:replaces?|puts?|returns?|replaced|putting|replacing) (?:it|them|the (?!first|second)[a-z]+)(?: back)?(?: (?:in|into|to) the [a-z]+)?|\b(?:it )?(?:is |are )?(?:then )?(?:replaced|put back|returned)(?: (?:in|into|to) the [a-z]+)?"#) != nil {
                goesBack = true
            }

            // What's done with the numbers.
            if let m = ledger.take(#"\b(?:the |his |her |their |these |and )*(?:two |2 |both )?(?:scores?|numbers?)(?: on (?:the|each|both) [a-z]+| shown| spun| rolled)?(?: (?:are|is))? (?:then )?(added|multiplied)(?: together| up)?"#) { guard combine(m[1].lowercased() == "added" ? "sum" : "product") else { return false } }
            if let m = ledger.take(#"\b(adds|multiplies) (?:up )?(?:the |his |her |their |these |together )*(?:two |2 |both )?(?:scores|numbers)(?: together)?"#) { guard combine(m[1].lowercased() == "adds" ? "sum" : "product") else { return false } }
            if let m = ledger.take(#"\b(?:(?:works out|finds|records|writes down|notes|calculates|(?:the |his |her )?(?:total |final )?score is) )the (total|sum|product|difference)(?: (?:of|between) (?:the |his |her |their |these )?(?:2 )?(?:scores|numbers)(?: (?:shown|on (?:the|each|both)(?: 2)? [a-z]+))?)?"#) { guard combine(m[1].lowercased() == "total" ? "sum" : m[1].lowercased()) else { return false } }

            // A pack of cards.
            if ledger.take(#"\b(?:an? |the )?(?:(?:normal|ordinary|standard|full|shuffled|well-shuffled|complete|regular) )*(?:pack|deck) of (?:52 )?(?:playing )?cards\b|\b(?:an? |the )?(?:(?:normal|ordinary|standard|full|shuffled|well-shuffled|complete|regular) )*(?:52[- ]card (?:pack|deck)|(?:pack|deck)(?: of cards)?(?= at random))\b"#) != nil {
                isFair = true
                if !spaces.contains(where: { $0.kind == .pack }) { add(.pack, Self.cards(), nouns: ["card", "pack"]) }
            }
            // The letters of a word.
            if let m = ledger.take(#"\b(?:letters? (?:of|in|from) )?the word [\"']?([A-Z][A-Za-z]{2,})[\"']?"#, exact: true) {
                guard m[1] == m[1].uppercased() || m[1].dropFirst() == m[1].dropFirst().lowercased()[...], spaces.isEmpty else { return false }
                add(.letters, Self.letters(m[1]), nouns: ["letter", "card", "word"])
                _ = ledger.take(#"\b(?:each of )?the letters?\b|\beach letter\b"#)
            }

            // Dice, coins and spinners.
            let adjective = #"(?:(?:(?:fair|ordinary|normal|standard|unbiased|regular|cubical|red|blue|green|black|white|yellow|orange|different|identical|\d+-(?:sided|faced)),? (?:and )?)*)"#
            while let m = ledger.take("\\b(?:(an?|one|the|his|her|\\d+|both|each|another|these) )?(\(adjective))(dice|die|coins?|spinners?)\\b(?: ([A-Z])\\b(?! [a-z]+ (?:is|and)\\b.*\\bdice\\b))?") {
                let many = Int(m[1]) ?? 1, word = m[3].lowercased(), isAgain = ["the", "his", "her", "both", "each", "these"].contains(m[1].lowercased()) || (m[1].isEmpty && word != "dice" && word.hasSuffix("s"))
                guard many >= 1, many <= 3 else { return false }
                let kind: Space.Kind = word.hasPrefix("coin") ? .coin : (word.hasPrefix("spinner") ? .spinner : .dice)
                let colour = m[2].lowercased().split(whereSeparator: { " ,".contains($0) }).map(String.init).first { Self.colours.contains($0) }
                let name = m[4].isEmpty ? colour : m[4]
                if spaces.contains(where: { $0.kind == kind && (name == nil || $0.name == name) }), isAgain || name != nil { continue }
                let sides = Words.groups(#"(\d+)-"#, in: m[2]).flatMap { Int($0[1]) }
                var outcomes: [Outcome] = []
                switch kind {
                case .coin: outcomes = Self.heads()
                case .dice: guard (sides ?? 6) >= 3, (sides ?? 6) <= 24 else { return false }; outcomes = Self.numbers(Array(1...(sides ?? 6)))
                default: if let sides { totalSaid = sides }
                }
                let nouns: Set<String> = kind == .coin ? ["coin"] : (kind == .dice ? ["die"] : ["spinner", "section"])
                for _ in 0..<many { add(kind, outcomes, name: name, nouns: nouns) }
            }
            // Bags with names of their own.
            if let m = ledger.take("\\b(\(Self.thing)) ([A-Z1-9])\\b(?= (?:contains|has|holds)|: )", exact: true) ?? ledger.take(#"\b(Bag|Box|Jar) ([A-Z1-9])\b(?= (?:contains|has|holds)|: )"#, exact: true) {
                guard !spaces.contains(where: { $0.name == m[2] }) else { return false }
                add(.bag, [], name: m[2], nouns: [Words.stem(m[1])]); totalSaid = nil
            } else {
                // "from bag A and … from bag B": one from each.
                let froms = ledger.takeAll(#"\bfrom (?:bag|box|jar|spinner) ([A-Z1-9])\b"#, exact: true)
                if !froms.isEmpty { guard froms.count == spaces.count, Set(froms.map { $0[1] }) == Set(spaces.compactMap(\.name)) else { return false }; fromEach = true }
            }
            if ledger.take("\\bfrom each(?: of the)?(?: 2)?(?: \(Self.thing)s?| bags| boxes| set| one)?\\b") != nil { guard spaces.count >= 2 else { return false }; fromEach = true }

            // Numbers on them. "10 cards numbered 1 to 10", "The sections are numbered 1, 2, 2, 3"
            var values: [Int]?
            if let m = ledger.take("\\b(?:whole )?numbers? (?:between|from) (\\d+) (?:and|to) (\\d+)(?:,? inclusive)?|\\bfrom (?:the (?:whole )?numbers )?(\\d+) to (\\d+)(?:,? inclusive)?") {
                guard let a = Int(m[1].isEmpty ? m[3] : m[1]), let b = Int(m[2].isEmpty ? m[4] : m[2]), a < b, b - a <= 400, !m[0].lowercased().contains("between") || m[0].lowercased().contains("inclusive") else { return false }
                values = Array(a...b)
            } else if let m = ledger.take("\\b(?:labelled|numbered|with (?:the )?numbers?|has (?:the )?numbers?|have (?:the )?numbers?|(?:from|of) the numbers|marked) (?:with (?:the )?(?:numbers? )?)?(?:\(Self.range)|\(Self.list))(?: on (?:it|them|each|the [a-z]+))?") {
                if !m[1].isEmpty { guard let a = Int(m[1]), let b = Int(m[2]), a < b, b - a <= 400 else { return false }; values = Array(a...b) }
                else { values = Words.every(#"\d+"#, in: m[3]).compactMap { Int($0[0]) } }
            }
            if let values {
                // How many there are has to agree.
                let word = #"(cards?|balls?|tickets?|counters?|discs?|tiles?|tokens?|sections?|faces|sides|number cards|cubes?|beads?|sectors?)"#
                if let m = ledger.take("\\b(?:the |a set of |set of )?(\\d+) (?:(?:equal|identical|equal-sized|plastic|numbered|number|lottery|raffle|small|coloured|equally sized|equal sized) )*\(word)\\b") {
                    guard Int(m[1]) == values.count else { return false }
                    named.insert(Words.stem(m[2]))
                } else if let m = ledger.take("\\b(?:(?:some|the|a|each|a set of|set of|number|equal|raffle) )*\(word)\\b") { named.insert(Words.stem(m[1])) }
                if let said = totalSaid { guard said == values.count else { return false } }
                let outcomes = Self.numbers(values)
                let waiting = spaces.indices.filter { spaces[$0].kind == .spinner && spaces[$0].outcomes.isEmpty || (spaces[$0].kind == .dice && $0 >= before) || (spaces[$0].kind == .dice && Words.has(#"\b(?:faces|sides|dice|it|they)\b"#, given)) || (spaces[$0].kind == .bag && spaces[$0].outcomes.isEmpty) }
                if let last = waiting.last {
                    // ("Two spinners are each numbered 1 to 4": the same on both; "spinner A is numbered …": on that one.)
                    let same = waiting.filter { spaces[$0].name == spaces[last].name }
                    for at in same { spaces[at].outcomes = outcomes }
                } else {
                    guard !spaces.contains(where: { $0.kind != .coin && $0.kind != .dice }) else { return false }
                    add(.cards, outcomes, nouns: named.union(["card", "number", "ball", "ticket"]).subtracting(["number"]))
                }
                totalSaid = nil
            }
            guard contents(&ledger) else { return false }

            // How many times, and how many are taken.
            let turns = ledger.takeAll(#"\b(once|twice|(\d+) times)\b(?! as\b)"#).map { $0[1].lowercased() == "once" ? 1 : ($0[1].lowercased() == "twice" ? 2 : Int($0[2]) ?? 0) }
            if !turns.isEmpty {
                let here = before < spaces.count ? Array(before..<spaces.count) : Array(spaces.indices)
                guard !here.isEmpty, turns.allSatisfy({ $0 >= 1 }) else { return false }
                if turns.count == 1 { for at in here { spaces[at].times = turns[0] } }
                else { guard turns.count == here.count else { return false }; for (at, n) in zip(here, turns) { spaces[at].times = n } }
            }
            guard taking(&ledger) else { return false }
            return ledger.isSpent(Self.acting.union(spaces.reduce(named) { $0.union($1.nouns) }))
        }

        private mutating func combine(_ how: String) -> Bool { guard combined == nil || combined == how else { return false }; combined = how; return true }

        /// How many are taken: "two counters are taken", "She then takes another sweet".
        private mutating func taking(_ ledger: inout Ledger) -> Bool {
            let done = #"(?:taken|picked|chosen|selected|drawn|removed|pulled)(?: out)?"#, does = #"(?:takes|picks|chooses|selects|draws|removes|pulls|take|pick|choose|select)(?: out)?"#
            // Only some of them.
            if let m = ledger.take("\\b(?:an?|one) ((?!of\\b)[a-z]+) ((?:who|that|which|with|wearing) [^,.¤]+?) (?:is|was) (?:then )?\(done)\\b") ?? ledger.take("\\b(?:an?|one) ([a-z]+) (?:is|was) \(done) (?:at random )?from (?:those|the [a-z]+|all (?:the|those)(?: [a-z]+)?) ((?:who|that|which) [^,.¤]+)$") {
                guard only == nil, picks == 0 else { return false }
                only = "\(m[1]) \(m[2])"; picks = 1; return true
            }
            if let m = ledger.take("\\bone of the ([a-z]+)((?: (?:who|that|which|with) [^,.¤]+?)?) (?:is|was) (?:then )?\(done)\\b") {
                guard picks == 0 else { return false }
                picks = 1
                if !m[2].isEmpty || spaces.contains(where: { $0.outcomes.contains { $0.labels.contains(Words.stem(m[1])) } }) { only = m[1] + m[2] }
                return true
            }
            let noun = #"((?: (?!at\b|and\b|from\b|then\b|out\b|is\b|are\b|was\b|were\b|random\b|without\b|one\b|in\b)[a-z]+){0,3}?)"#
            if let m = ledger.take("\\b(\\d+|both)(?: of (?:the|these|them|those))?\(noun) (?:are|were) (?:then |now )?\(done)\\b") ?? ledger.take("\\b(?:the [a-z]+ )?(?:then )?\(does)(?: at random)? (\\d+|both)(?: of (?:the|these|them|those))?\(noun)(?= at\\b| from\\b| without\\b| and\\b| in\\b| ¤|[.,]|$)") {
                guard picks == 0, let n = Int(m[1]) ?? (m[1].lowercased() == "both" ? 2 : nil), n >= 1, plain(m[2]) else { return false }
                picks = n; isTogether = true
                return true
            }
            while let m = ledger.take("\\b(?:an?|one|another(?: one)?|the (?:second|third|first|next)|1)\(noun) (?:is|was|are) (?:then |now |next |also )*\(done)\\b") ?? ledger.take("\\b(?:the (?!first|second)[a-z]+ )?(?:then )?\(does)(?: at random)? (?:an?|one|another(?: one)?|the (?:second|third|first|next)|1)\(noun)(?= at\\b| from\\b| without\\b| and\\b| then\\b| in\\b| ¤|[.,]|$)") {
                guard !isTogether, plain(m[1]) else { return false }
                picks += 1
            }
            return true
        }

        /// Whether what's taken is just one of the things: "a second counter", not "a red counter".
        private func plain(_ words: String) -> Bool {
            let stems = Words.stems(words, dropping: ["second", "third", "first", "of", "more", "other", "different", "single", "next", "random"])
            let labels = spaces.reduce(Set<String>()) { all, space in space.outcomes.reduce(all) { $0.union($1.labels) } }
            return labels.isDisjoint(with: stems)
        }

        // MARK: Things in a bag

        private mutating func bag() -> Int {
            if let at = spaces.indices.last, spaces[at].kind == .bag || (spaces[at].kind == .spinner && (spaces[at].outcomes.isEmpty || !spaces[at].isNumbers)) { return at }
            add(.bag, []); return spaces.count - 1
        }

        private mutating func contents(_ ledger: inout Ledger) -> Bool {
            // More put in, or some taken out, with what they are.
            while let m = ledger.take(#"\b(\d+) (?:more |extra |new |further |additional |of the )?([a-z]+)(?: ([a-z]+))? (?:are|is) (?:then |now )?(added|put in|placed in|removed|taken out|put into|taken away|taken from)(?: (?:to|from|into|of|in)? ?(?:the |this )?[a-z]+)?"#) {
                guard let n = Int(m[1]), let at = spaces.indices.last, spaces[at].kind == .bag, !spaces[at].isScaled, let to = spaces[at].outcomes.firstIndex(where: { $0.labels.contains(Words.stem(m[2])) }) else {
                    // ("2 counters are removed at random": how many are taken, which is read below.)
                    if Words.has(#"\btaken out\b|\bremoved\b"#, m[0]), !spaces.isEmpty, plain(m[2]), plain(m[3]), picks == 0, let n = Int(m[1]) { picks = n; isTogether = true; continue }
                    return false
                }
                guard m[3].isEmpty || spaces[at].nouns.contains(Words.stem(m[3])) || spaces[at].outcomes[to].labels.contains(Words.stem(m[3])), picks == 0 else { return false }
                let isMore = Words.has(#"added|put|placed"#, m[4])
                guard isMore || spaces[at].outcomes[to].count >= n else { return false }
                spaces[at].outcomes[to].count += isMore ? n : -n
            }
            // "The ratio of red counters to blue counters in a bag is 3 : 5."
            if let m = ledger.take(#"\bthe ratio (?:of )?(?:the )?(?:number of )?((?:[a-z]+(?: [a-z]+)?)(?: ?(?:to|:) ?(?:the number of )?[a-z]+(?: [a-z]+)?){1,3}?)(?: in (?:the|a) [a-z]+)? is (\d+(?: ?: ?\d+){1,3})"#) {
                let names = m[1].replacingOccurrences(of: ":", with: " to ").components(separatedBy: " to ").map { Words.stems($0, dropping: ["number"]) }, sizes = m[2].split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                guard names.count == sizes.count, names.allSatisfy({ !$0.isEmpty }) else { return false }
                let at = bag()
                guard spaces[at].outcomes.isEmpty else { return false }
                var parts = sizes
                spaces[at].isScaled = true
                if let said = totalSaid { let all = sizes.reduce(0, +); guard all > 0, said % all == 0 else { return false }; parts = sizes.map { $0 * (said / all) }; spaces[at].isScaled = false }
                for (name, size) in zip(names, parts) { spaces[at].outcomes.append(Outcome(labels: [name[0]], count: size, shown: name[0])); if name.count > 1 { spaces[at].nouns.formUnion(name.dropFirst()) } }
                for (index, name) in m[1].replacingOccurrences(of: ":", with: " to ").components(separatedBy: " to ").enumerated() { spaces[at].outcomes[index].shown = name.replacingOccurrences(of: "the number of ", with: "").split(separator: " ").first.map(String.init) ?? name }
                return true
            }
            // "There are red, blue and green counters in a bag in the ratio 2 : 3 : 5."
            if let m = ledger.take(#"\b((?:[a-z]+(?: [a-z]+)?, )*[a-z]+(?: [a-z]+)? and [a-z]+(?: [a-z]+)?)(?: (?:are )?in (?:the|a) [a-z]+)?,? (?:are )?in the ratio (\d+(?: ?: ?\d+){1,3})"#) {
                let words = m[1].replacingOccurrences(of: #"^(?:there are|contains|has)(?: only)? "#, with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: " and ", with: ", ")
                let names = words.components(separatedBy: ", ").map { $0.split(separator: " ").map(String.init) }, sizes = m[2].split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                guard names.count == sizes.count, names.allSatisfy({ (1...2).contains($0.count) }), totalSaid == nil else { return false }
                let at = bag()
                guard spaces[at].outcomes.isEmpty else { return false }
                spaces[at].isScaled = true
                for (name, size) in zip(names, sizes) { spaces[at].outcomes.append(Outcome(labels: [Words.stem(name[0])], count: size, shown: name[0])); if name.count > 1 { spaces[at].nouns.insert(Words.stem(name[1])) } }
                return true
            }
            // "1/3 of the counters in a bag are red. The rest are blue."
            while let m = ledger.take(#"(?<![\d.])(\d+/\d+|\d+(?:\.\d+)?%) of the ([a-z]+)(?: in (?:the|a) [a-z]+)? (?:are|is) ([a-z]+)(?=[ .,]|$)"#) {
                guard let part = Words.value(m[1]), part.numerator > 0, part < Rational(1) else { return false }
                let at = bag()
                guard spaces[at].outcomes.isEmpty || spaces[at].isScaled else { return false }
                // Over one bottom.
                let bottom = part.denominator, whole = max(spaces[at].total, 1)
                guard spaces[at].outcomes.isEmpty else { return false }
                _ = whole
                spaces[at].isScaled = true; spaces[at].nouns.insert(Words.stem(m[2]))
                spaces[at].outcomes = [Outcome(labels: [Words.stem(m[3])], count: part.numerator, shown: m[3])]
                totalSaid = bottom
            }
            // "3 red, 5 blue and 4 green counters", "7 boys and 5 girls"
            if let m = ledger.take("(?<![\\d.:/-])\(Self.item)(?:(?:, and |,? and |, |; )\(Self.item)){1,5}(?![\\w:/])") {
                let at = bag()
                guard spaces[at].outcomes.isEmpty, !spaces[at].isScaled else { return false }
                let items = Words.every(Self.item, in: m[0]).map { (n: Int($0[1]) ?? 0, a: $0[2], b: $0[3]) }
                guard items.allSatisfy({ $0.n >= 1 }) else { return false }
                // The word they share is what they are: "counters". ("Red pens and red pencils" share none.)
                let seconds = Set(items.map(\.b).filter { !$0.isEmpty }.map(Words.stem))
                let shared = seconds.count == 1 ? seconds.first : nil
                for item in items {
                    var labels: Set<String> = [Words.stem(item.a)]
                    if shared == nil, !item.b.isEmpty { labels.insert(Words.stem(item.b)) }
                    spaces[at].outcomes.append(Outcome(labels: labels, count: item.n, shown: shared == nil && !item.b.isEmpty ? "\(item.a) \(item.b)" : (shared == nil && item.a.hasSuffix("s") && !item.a.hasSuffix("ss") ? String(item.a.dropLast()) : item.a)))
                }
                guard Set(spaces[at].outcomes.map(\.labels)).count == items.count else { return false }
                if let shared { spaces[at].nouns.insert(shared) }
                if let said = totalSaid { guard settle(at, said) else { return false } }
            }
            // "7 of them are red", "5 are blue", "3 sections are red"
            while let m = ledger.take(#"(?<![\d.:/-])(\d+)(?: of (?:the|them|these|those)(?: \d+)?)?(?: ([a-z]+))? (?:is|are) (?:coloured )?((?!taken|picked|chosen|selected|drawn|removed|rolled|thrown|spun|then|added|numbered|labelled|not|in\b|put|replaced|left|now)[a-z]+)(?=[ .,;]|$)"#) {
                let at = bag()
                guard let n = Int(m[1]), n >= 1, !spaces[at].isScaled, let said = totalSaid ?? (spaces[at].outcomes.isEmpty ? nil : spaces[at].total), !spaces[at].outcomes.contains(where: { $0.labels.contains(Words.stem(m[3])) }) else { return false }
                if totalSaid == nil { totalSaid = said }
                if !m[2].isEmpty, !["them", "these", "those"].contains(m[2]) { spaces[at].nouns.insert(Words.stem(m[2])) }
                spaces[at].outcomes.append(Outcome(labels: [Words.stem(m[3])], count: n, shown: m[3]))
                guard spaces[at].total <= said else { return false }
            }
            if let m = ledger.take(#"\b(?:all )?(?:the )?(?:rest|others?|remaining(?: [a-z]+)?|other [a-z]+)(?: of (?:the|these|them)(?: [a-z]+)?)? (?:is|are) (?:coloured |all )?([a-z]+)(?=[ .,;]|$)"#) {
                let at = bag()
                guard let said = totalSaid, said > spaces[at].total, !spaces[at].outcomes.isEmpty, !["not", "also", "either"].contains(m[1].lowercased()) else { return false }
                spaces[at].outcomes.append(Outcome(labels: [Words.stem(m[1])], count: said - spaces[at].total, shown: m[1])); totalSaid = nil
            }
            // Some of each kind have something else about them: "5 of the boys and 6 of the girls wear glasses."
            if let m = ledger.take(#"\b(\d+) of the ([a-z]+)(?:(?:, and |,? and |, )(\d+) of the ([a-z]+))? (?:(?:is|are) )?((?!is\b|are\b)[a-z]+(?:-[a-z]+)?(?: (?:a |an |the )?[a-z]+)?)(?=[.,;]|$| ¤)"#) {
                guard let at = spaces.indices.last, spaces[at].kind == .bag, spaces[at].outcomes.count == (m[3].isEmpty ? 1 : 2) || !m[3].isEmpty else { return false }
                let more = Set(m[5].split(separator: " ").map(String.init).filter { !Words.filler.contains($0.lowercased()) }.map(Words.stem))
                var next: [Outcome] = []
                for (n, name) in [(m[1], m[2]), (m[3], m[4])] where !n.isEmpty {
                    guard let from = spaces[at].outcomes.first(where: { $0.labels.contains(Words.stem(name)) }), let size = Int(n), size <= from.count else { return false }
                    next.append(Outcome(labels: from.labels.union(more), count: size, shown: "\(from.shown), \(m[5])"))
                    next.append(Outcome(labels: from.labels, count: from.count - size, shown: "\(from.shown), not"))
                }
                guard next.reduce(0, { $0 + $1.count }) == spaces[at].total else { return false }
                spaces[at].outcomes = next.filter { $0.count > 0 }
            }
            // How many there are altogether: "There are 20 counters in a bag", "It has 5 equal sections".
            if let m = ledger.take(#"\b(?:there (?:are|were) |contains |has |have |holds |divided into |split into |with |in a [a-z]+ (?:of|with) |a [a-z]+ of )(?:exactly |only |a total of )?(\d+) (?:(?:equal|identical|coloured|equal-sized|equally sized|equal sized|different coloured|equally-sized|plastic|wooden|glass) )*([a-z]+)\b(?! (?:are|is) (?!in\b|on\b)|,? \d)"#) {
                guard let n = Int(m[1]), n >= 1 else { return false }
                let stem = Words.stem(m[2])
                if let at = spaces.indices.last, spaces[at].kind == .bag, !spaces[at].outcomes.isEmpty { guard spaces[at].total == n, spaces[at].nouns.contains(stem) || m[2] == "in" else { return false } }
                else { guard totalSaid == nil || totalSaid == n else { return false }; totalSaid = n; named.insert(stem) }
            }
            // "There are only red counters and blue counters in a bag": how many is said later.
            if let m = ledger.take(#"\bonly ((?:[a-z]+(?: (?!and\b|or\b)[a-z]+)?(?:, and |,? and |, | or )){1,5}[a-z]+(?: (?!in\b|are\b)[a-z]+)?)(?= in | are in |[.]|$| ¤)"#), !m[1].contains(where: \.isNumber) { waiting.append(m[1]) }
            return true
        }
        private var waiting: [String] = []

        /// Those that haven't been said what they are. With all of them said, there have to be as many as there should be.
        private mutating func settle(_ at: Int, _ said: Int) -> Bool {
            let sum = spaces[at].total
            guard sum <= said else { return false }
            if sum == said { totalSaid = nil }
            return true
        }

        /// The last of what's told, from the words of the question itself: "What is the probability of rolling an even number on a fair dice?"
        mutating func finish(_ ask: ChanceAsk) -> Bool {
            if spaces.isEmpty {
                var ledger = Ledger(ask.event)
                guard let m = ledger.take(#"\b(?:on|with|from|when|using) ((?:an?|\d+|one) .*?(?:dice|die|coin|coins|spinner|pack of (?:playing )?cards)(?: (?:is|are) (?:rolled|thrown|flipped|tossed))?(?: numbered .+)?)$"#) else { return false }
                var other = Setup()
                guard other.read(m[1]), other.spaces.count == 1 else { return false }
                self = other
            }
            for at in spaces.indices {
                if let said = totalSaid, spaces[at].kind == .bag || spaces[at].kind == .spinner, !spaces[at].outcomes.isEmpty, spaces[at].total < said {
                    // The others are there, but what they are isn't said.
                    spaces[at].outcomes.append(Outcome(labels: [], count: said - spaces[at].total, shown: "other"))
                }
                spaces[at].nouns.formUnion(named)
                guard !spaces[at].outcomes.isEmpty, spaces[at].total >= 1 else { return false }
                spaces[at].outcomes.removeAll { $0.count == 0 }
            }
            guard spaces.allSatisfy({ $0.kind != .spinner }) || isFair else { return false }
            let labels = spaces.reduce(Set<String>()) { all, space in space.outcomes.reduce(all) { $0.union($1.labels) } }, nouns = spaces.reduce(Set<String>()) { $0.union($1.nouns) }
            return waiting.allSatisfy { Set(Words.stems($0)).isSubset(of: labels.union(nouns)) }
        }
    }
}
