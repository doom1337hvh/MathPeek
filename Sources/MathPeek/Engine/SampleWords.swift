import Foundation

/// Counting a sample and using it: relative frequency, scaling up from a sample, a stratified sample, fish tagged and caught again, angles of a pie chart,
/// frequency density, and how many ways things can be chosen or put in order.
enum SampleWords {
    static func problem(_ input: String) -> Problem? {
        guard input.contains(where: \.isNumber) || Words.has(#"\bletters (?:of|in) the word\b"#, input), Words.has(#"\brelative frequency\b|\bestimate\b|\bexpect|\bsample\b|\bpie chart\b|\btagg?|\bmark(?:s|ed) |\brings?\b|\bfrequency\b|\bhow many (?:different )?(?:ways|[a-z -]+ (?:are|is) (?:possible|there)|[a-z0-9, -]+ can)\b|\bnumber of (?:different |possible )+|\bways\b|\bhandshakes\b|\bcombinations\b|[Σ∑] ?fx"#, input),
              !Words.has(#"\bhistogram\b|\btable\b|\{"#, input) || Words.has(#"\bfrequency density\b"#, input), let question = PlainQuestion.read(input) else { return nil }
        let text = Words.numbered(Words.grouped(question.text)), sentences = DataLists.sentences(text)
        guard let ask = sentences.last, sentences.count <= 7, !sentences.dropLast().contains(where: { Words.has(DataLists.asking, $0) }) else { return nil }
        let kinds: [(PlainQuestion, [String], String) -> Problem?] = [totals, handshakes, tally, undone, density, stratified, recapture, pie, relative, scaled, profit, ways]
        for kind in kinds {
            if var found = kind(question, Array(sentences.dropLast()), ask) { found.text = input.trimmingCharacters(in: .whitespacesAndNewlines); return found }
        }
        return nil
    }

    private static let command = #"(?:work out|find|calculate|what (?:is|was)|write down|estimate|determine|state)"#
    private static func show(_ n: Rational) -> Expr { PlainAnswer.decimal(n) }
    private static func numbers(_ s: String) -> [String] { Words.every(#"(?<![\w.])\d+(?:\.\d+)?(?![\w.])"#, in: s).map { $0[0] } }

    /// "Σfx = 148 and Σf = 40. Work out the mean."
    private static func totals(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        guard told.count <= 2, Words.has("^\(command) (?:an estimate (?:for|of) )?(?:the )?(?:estimated )?mean$", ask), let m = Words.groups(#"^[Σ∑] ?fx ?= ?(\d+(?:\.\d+)?)(?:,| and|\.) ?[Σ∑] ?f ?= ?(\d+)$"#, in: told.joined(separator: ". ")),
              let sum = Words.value(m[1]), let count = Words.value(m[2]), count.numerator > 0, let mean = sum / count else { return nil }
        return PlainAnswer.number(mean, sum: PlainAnswer.over(show(sum), show(count)), [Step("Divide the total by how many there are", "Σfx is the total of all the values and Σf is how many there are.")], form: q.form, text: q.text)
    }

    // MARK: Relative frequency

    /// What a try gave, however it's told: "It lands on blue 28 times", "26 of them land point up", "6 are faulty".
    private struct Seen { var tries: Int, hits: Int, words: Set<String>, isCoin: Bool, noun: String }

    private static func seen(_ told: [String]) -> Seen? {
        var tries: Int?, hits: Int?, words = Set<String>(), noun = "", isCoin = false
        for sentence in told {
            // Both in one: "In a sample of 150 bulbs, 6 are faulty", "A coin is thrown 50 times and lands on heads 32 times"
            isCoin = isCoin || Words.has(#"\bcoin\b"#, sentence)
            guard !Words.has(#"\b(?:first|next|second|another|more|less|fewer|each|every|not|only|without|except|if|or)\b"#, sentence) else { return nil }
            // "A sample of 40 bulbs has 3 faulty bulbs", "There are 3 faulty bulbs in a sample of 40"
            if tries == nil, hits == nil, let m = Words.groups(#"^(?:a|the|one|in a) (?:random )?(?:sample|batch|box|test) of (\d+)(?: ([a-z]+))? (?:has|had|contains|contained|there (?:are|were)) (\d+) ([a-z]+)(?: ([a-z]+))?$"#, in: sentence), m[5].isEmpty || Words.stem(m[5]) == Words.stem(m[2]) {
                tries = Int(m[1]); noun = Words.stem(m[2]); hits = Int(m[3]); words = Set(Words.stems(m[4])).subtracting([noun])
                guard !words.isEmpty else { return nil }
                continue
            }
            if tries == nil, hits == nil, let m = Words.groups(#"^(?:there (?:are|were) )?(\d+) ([a-z]+) ([a-z]+) (?:(?:are|were) (?:found )?)?in a (?:random )?(?:sample|batch|box|test) of (\d+)(?: ([a-z]+))?$"#, in: sentence), m[5].isEmpty || Words.stem(m[5]) == Words.stem(m[3]) {
                tries = Int(m[4]); noun = Words.stem(m[3]); hits = Int(m[1]); words = Set(Words.stems(m[2]))
                continue
            }
            if tries == nil, hits == nil, let m = Words.groups(#"^(\d+) (?:out )?of (?:a |the )?(?:random )?(?:sample|batch|box) of (\d+) ([a-z]+) (?:are|were|is) ([a-z]+)$"#, in: sentence) {
                tries = Int(m[2]); noun = Words.stem(m[3]); hits = Int(m[1]); words = Set(Words.stems(m[4]))
                continue
            }
            for piece in sentence.replacingOccurrences(of: #",? and (?=(?:it )?(?:lands?|landed|scores?|scored|\d+ (?:of|are|were|is|have|had))\b)|, (?=\d+\b|it\b)"#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}") {
                if tries == nil, let m = Words.groups(#"^(?:.*?)\b(?:(?:thrown|spun|dropped|rolled|flipped|tossed|spins?|throws?|drops?|rolls?|flips?|tests?|tested|tosses|kicks?|asked|asks|surveyed|checked|checks|inspects?|sample of|batch of|random sample of|takes|taken|shoots|plays|played|shots at goal) ?(?:a |an |the |his |her )?(?:[a-z]+ (?:[a-z]+ )?)?)(\d+)(?: times| (?:[a-z]+ )?([a-z]+))?(?: (?:is|are|was|were) (?:taken|tested|checked|chosen|picked|inspected)(?: at random)?)?$"#, in: piece), numbers(piece).count == 1 {
                    tries = Int(m[1]); noun = Words.stem(m[2]); continue
                }
                guard tries != nil, hits == nil, numbers(piece).count == 1, let m = Words.groups(#"^(?:it |they |he |she |the [a-z]+(?: [a-z]+)? )?(.*?)\b(?:a total of )?(\d+)(?: times?)?(?: of (?:them|these|the [a-z]+))?(.*)$"#, in: piece) else { return nil }
                hits = Int(m[2]); words = Set(Words.stems(m[1] + " " + m[3], dropping: ["lands", "land", "landed", "gets", "got", "scores", "scored", "times", "found", "people", "said", "they"]))
                if words.count > 3 { return nil }
            }
        }
        guard let tries, let hits, tries > 0, hits <= tries, !words.isEmpty else { return nil }
        return Seen(tries: tries, hits: hits, words: words, isCoin: isCoin, noun: noun)
    }

    /// Whether a phrase means what was seen (true), or its opposite (false).
    private static func matches(_ phrase: String, _ seen: Seen) -> Bool? {
        let quiet: Set<String> = Set(["lands", "land", "landing", "gets", "getting", "scores", "scoring", "it", "next", "drawing", "pin", "coin", "spinner", "dice", "chosen", "random", "that", "will", "who", "times", "one", "a", "bulb", "person", "getting", "being"].map(Words.stem) + (seen.noun.isEmpty ? [] : [seen.noun]))
        let words = Set(Words.stems(phrase)).subtracting(quiet), own = seen.words.subtracting(quiet)
        guard !own.isEmpty else { return nil }
        if words == own { return true }
        if words.subtracting(["not"]) == own, words.contains("not") { return false }
        if seen.isCoin, own.count == 1, words.count == 1, let a = own.first, let b = words.first, Set([a, b]) == Set(["head", "tail"]) { return false }
        return nil
    }

    private static func relative(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        guard let m = Words.groups("^\(command) (?:an estimate (?:for|of) )?(?:the |an )?(?:estimated? )?(relative frequency|probability|experimental probability|estimated probability)(?: (?:of|that|with which|for) (.+))?$", in: ask), let seen = seen(told) else { return nil }
        // (The probability is only an estimate from the tries where the question says so.)
        guard m[1].lowercased() != "probability" || Words.has(#"\bestimate\b"#, ask) || Words.has(#"\bat random\b"#, ask), let isIt = m[2].isEmpty ? true : matches(m[2], seen) else { return nil }
        let hits = isIt ? seen.hits : seen.tries - seen.hits
        guard let value = Rational.make(hits, seen.tries) else { return nil }
        var steps = isIt ? [] : [Step("Find how many times it didn't", "Take the times it did from all the tries.", [MathLine(.integer(seen.tries) - .integer(seen.hits), .integer(hits))])]
        steps.append(Step("Divide by the number of tries", "Relative frequency is how many times it happened out of all the tries."))
        return PlainAnswer.chance(value, sum: PlainAnswer.fraction(hits, seen.tries), steps, form: q.form, text: q.text)
    }

    /// "How many faulty bulbs would you expect in a batch of 2000?", "… the number of times it would land on blue in 500 spins"
    private static func scaled(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        guard Words.has(#"\bexpect|\bestimate\b"#, ask) else { return nil }
        var told = told, all: Int?, phrase = ""
        if let m = Words.groups(#"^(.+?),? (?:in|from|out of|of) (?:a|an|the|another|the next|his next|her next)? ?(?:batch|box|sample|total|delivery|school|crate|day|population|town|group|year)? ?(?:of )?(\d+)(?: (?:spins|throws|rolls|times|drops|flips|bulbs|[a-z]+))?(?: of these [a-z]+)?$"#, in: ask), numbers(ask).count == 1 { all = Int(m[2]); phrase = m[1] }
        else if numbers(ask).isEmpty, let last = told.last, numbers(last).count == 1, let m = Words.groups(#"^(?:.*\b(?:is|are) (?:now |then )?(?:thrown|spun|dropped|rolled|flipped) (?:another )?(\d+) times|(?:he|she|[A-Z][a-z]+) (?:now |then )?(?:throws|spins|drops|rolls|flips) (?:the )?(?:[a-z]+ )?(\d+) (?:more )?times|(?:there are|the (?:factory|company|school|machine) (?:makes|has|produces)) (\d+) ([a-z]+)(?: (?:in|at) the [a-z]+)?)$"#, in: last), told.count >= 2 {
            all = [m[1], m[2], m[3]].compactMap(Int.init).first; phrase = ask; told.removeLast()
            // "How many mugs in the box are cracked?", where that's where they all are.
            if let place = Words.groups(#" (?:in|at) the [a-z]+"#, in: last)?[0] { phrase = phrase.replacingOccurrences(of: place, with: "", options: .caseInsensitive) }
        }
        // "A factory makes 1200 bulbs a day", before the sample.
        if all == nil, numbers(ask).isEmpty, let at = told.firstIndex(where: { Words.has(#"^(?:a|the) (?:factory|company|machine|farm|firm) (?:makes|produces|packs) \d+ [a-z]+(?: (?:a|each|every|per|in a) (?:day|week|hour|month|year))?$"#, $0) }) { all = numbers(told[at]).first.flatMap { Int($0) }; phrase = ask.replacingOccurrences(of: #" (?:are |is )?(?:made|produced|packed)?(?: (?:a|each|every|per|in a|in one) (?:day|week|hour|month|year))?$"#, with: "", options: .regularExpression); told.remove(at: at) }
        guard let all, let seen = seen(told) else { return nil }
        phrase = phrase.replacingOccurrences(of: #"^(?:(?:work out|find|calculate|give|write down) )?(?:an )?(?:estimate (?:for |of )?)?(?:the )?(?:(?:expected |total )?number of|how many)(?: times)?|\b(?:would|should|do|might|will) (?:you|he|she|they|[A-Z][a-z]+) expect(?: to (?:be|get|land|see|have)| it to| there to be)?|\bthat\b|\bare\b|\bwould\b"#, with: " ", options: [.regularExpression, .caseInsensitive])
        guard let isIt = matches(phrase, seen) else { return nil }
        let hits = isIt ? seen.hits : seen.tries - seen.hits
        guard let share = Rational.make(hits, seen.tries), let value = share * Rational(all) else { return nil }
        return PlainAnswer.number(value, sum: PlainAnswer.fraction(hits, seen.tries) * .integer(all), [Step("Find the share in the sample", "\(hits) out of \(seen.tries)."), Step("Take the same share of \(all)", "The rest is expected to go the way the sample did.")], form: q.form, text: q.text)
    }

    /// "It costs £1 to play a game. The probability of winning is 0.2. The prize is £3. 100 people play. How much profit would you expect the game to make?"
    private static func profit(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        guard Words.has(#"\bprofit\b|\bmoney\b.*\b(?:make|raise)"#, ask), Words.has(#"\bexpect|\bestimate\b"#, ask), numbers(ask).isEmpty else { return nil }
        var cost: Rational?, prize: Rational?, chance: Rational?, plays: Rational?
        let money = #"(£\d+(?:\.\d\d)?|\d+p)"#
        func pounds(_ w: String) -> Rational? { w.hasSuffix("p") ? Words.value(String(w.dropLast())).flatMap { $0 / Rational(100) } : Words.value(w) }
        for sentence in told.flatMap({ $0.components(separatedBy: " and ") }) {
            if let m = Words.groups("^(?:it costs|the cost is|each (?:person|player) pays|each game costs|the game costs|players pay) \(money)(?: (?:to play|to have|for|per|a|each)(?: (?:the|a|one|each)? ?(?:game|go|turn|time|once))?)?$", in: sentence) { guard cost == nil else { return nil }; cost = pounds(m[1]) }
            else if let m = Words.groups("^the probability (?:of winning|that (?:a|each) (?:person|player) wins)(?: the game| a game| a prize)? is \(ChanceRules.value)$", in: sentence) { guard chance == nil else { return nil }; chance = Words.value(m[1]) }
            else if let m = Words.groups("^(?:the|each) prize (?:is|for winning is|is worth) \(money)$|^(?:a winner|each winner|the winner) (?:gets|wins|receives) \(money)$", in: sentence) { guard prize == nil else { return nil }; prize = pounds(m[1].isEmpty ? m[2] : m[1]) }
            else if let m = Words.groups(#"^(\d+) people (?:each )?play(?: the game)?(?: once)?$"#, in: sentence) { guard plays == nil else { return nil }; plays = Words.value(m[1]) }
            else if !numbers(sentence).isEmpty || sentence.contains("£") { return nil }
        }
        guard let cost, let prize, let chance, let plays, let taken = cost * plays, let winners = chance * plays, winners.isInteger, let paid = winners * prize, let left = taken - paid, left.numerator >= 0 else { return nil }
        return PlainAnswer.number(left, sum: show(taken) - show(paid), [Step("Find the money taken", "Every person who plays pays the cost of a go.", [MathLine(show(plays) * show(cost), show(taken))]), Step("Find how many win", "Expect that share of the people who play: multiply by the chance.", [MathLine(show(plays) * show(chance), show(winners))]), Step("Find the money paid out", "Each winner gets the prize.", [MathLine(show(winners) * show(prize), show(paid))]), Step("Take what's paid out from what's taken", "What's left is the profit.")],
                                  form: q.form, money: "£", text: q.text)
    }

    // MARK: Samples

    /// "There are 240 students in Year 10 and 200 in Year 11. A stratified sample of 55 students is taken. How many Year 10 students …"
    private static func stratified(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        guard told.contains(where: { Words.has(#"\bstratified\b|\bin proportion\b"#, $0) }) || Words.has(#"\bstratified\b"#, ask) else { return nil }
        let text = (told + [ask]).joined(separator: ". ")
        var ledger = Ledger(text)
        guard let size = ledger.take(#"\bsample of (?:size )?(\d+)\b|\bsample (?:size )?(?:is|has) (\d+)\b"#), let sample = Words.value(size[1].isEmpty ? size[2] : size[1]), !ledger.has(#"\bsample of (?:size )?\d"#) else { return nil }
        var groups: [(name: Set<String>, n: Rational)] = [], total: Rational?
        // "240 students in Year 10", "320 of the students are boys", "120 boys and 80 girls"
        while let m = ledger.take(#"(?<![\w.]|Year )(\d+) (?:of the )?(?:students|pupils|people|members|workers|employees|children) (?:are )?(?:in )?((?:Year \d+)|boys|girls|men|women|adults|children|male|female)\b"#) ?? ledger.take(#"(?<![\w.]|Year )(\d+) (?:are )?(?:in )?(Year \d+|boys|girls|men|women|adults|children|teachers|students from Year \d+|male|female)\b"#) {
            guard let n = Words.value(m[1]) else { return nil }
            groups.append((Set([m[2].lowercased().hasPrefix("year") ? m[2].lowercased() : Words.stem(m[2])]), n))
        }
        if let m = ledger.take(#"\b(?:has|there are|have|are) (\d+) (?:students|pupils|people|members|workers|employees|children)\b(?! in Year)"#) { total = Words.value(m[1]) }
        // What's asked for has to be one of them, and nothing else may be left with a number.
        guard let asked = Words.groups(#"\b(Year \d+|boys|girls|men|women|adults|children|teachers|male|female)\b"#, in: ask), !groups.isEmpty, Set(groups.map { $0.name.first! }).count == groups.count else { return nil }
        let name = asked[1].lowercased().hasPrefix("year") ? asked[1].lowercased() : Words.stem(asked[1])
        guard ledger.rest.replacingOccurrences(of: #"\bYear \d+"#, with: "", options: [.regularExpression, .caseInsensitive]).range(of: #"\d"#, options: .regularExpression) == nil, let own = groups.first(where: { $0.name.contains(name) }) else { return nil }
        var sum = Rational(0)
        for one in groups { guard let next = sum + one.n else { return nil }; sum = next }
        var steps: [Step] = []
        let all: Rational
        if let total {
            // (The groups told have to fit in the whole.)
            guard groups.count == 1 ? own.n < total : sum == total else { return nil }
            all = total
        } else {
            guard groups.count >= 2 else { return nil }
            all = sum; steps.append(Step("Find how many there are altogether", "Add up the groups.", [MathLine(.add(groups.map { show($0.n) }), show(sum))]))
        }
        guard sample < all, let share = own.n / all, let value = share * sample else { return nil }
        steps.append(Step("Take the same share of the sample", "Each group is in the sample in the same proportion as in the whole."))
        let sumExpr = PlainAnswer.over(show(own.n), show(all)) * show(sample)
        if value.isInteger { return PlainAnswer.number(value, sum: sumExpr, steps, form: q.form, text: q.text) }
        // A person can't be split, so it's rounded.
        var form = q.form; if !form.isRounded { form.nearest = Rational(1); form.nearestName = "whole number" }
        guard let shown = form.rounded(value) else { return nil }
        return PlainAnswer.words(q.text, PlainAnswer.written(shown), steps + [Step("Work it out", "", [MathLine(sumExpr, show(Rational.make(Int((value.double * 100).rounded()), 100)!), relation: "≈")]), Step("Round it", "It has to be a whole number.")])
    }

    /// "Meg catches 50 fish, tags them and puts them back. The next day she catches 40 fish and 8 of them are tagged."
    private static func recapture(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        // "40 fish are caught" is "catches 40 fish".
        let text = told.joined(separator: ". ").replacingOccurrences(of: #"\b(?:a (?:random )?sample of )?(\d+) (?:more )?([a-z]+) (?:is|are|was|were) (?:then )?(?:caught|captured|trapped)\b"#, with: "catches $1 $2", options: [.regularExpression, .caseInsensitive])
        guard Words.has(#"\b(?:estimate|work out|find|calculate)\b.*\b(?:number of|how many|population)\b"#, ask), numbers(ask).isEmpty, Words.has(#"\b(?:tags?|tagged|marks?|marked|rings?|ringed)\b"#, text), numbers(text).count == 3 else { return nil }
        guard let m = Words.groups(#"\b(?:catches|caught|captures|captured|takes|took|catch|sample of) (?:a (?:random )?sample of )?(\d+) (?:of the )?([a-z]+)\b.*?\b(?:tags?|tagged|marks?|marked|rings?|ringed)\b.*?\b(?:puts?|returns?|returned|releases?|released|lets?|back|go|them|it|each|then|later)\b.*?\b(?:catches|caught|captures|captured|takes|took|catch|sample of) (?:another |a (?:second |random )?sample of |a further )?(\d+)(?: more)?(?: of the)?(?: ([a-z]+))?\b(.*)$"#, in: text) else { return nil }
        guard let tagged = Words.groups(#"\b(\d+) (?:of (?:them|these|the [a-z]+) |[a-z]+ )?(?:are|were|have|had|is|has)(?: a| already)? (tags?|tagged|marked|marks?|rings?|ringed)\b"#, in: m[5]) ?? Words.groups(#"\b(?:finds?|found) (?:that )?(\d+) (?:of (?:them|these|the [a-z]+) )?(?:are|were|have|had) (?:a )?(tags?|tagged|marked|marks?|rings?|ringed)\b"#, in: m[5]),
              !Words.has(#"\bnot\b|\bdo not\b"#, m[5]), let first = Words.value(m[1]), let second = Words.value(m[3]), let both = Words.value(tagged[1]), both.numerator > 0, both <= second, both <= first, let product = first * second, let value = product / both else { return nil }
        return PlainAnswer.number(value, sum: PlainAnswer.over(show(first) * show(second), show(both)), [Step("Compare the share that's marked", "\(tagged[1]) out of \(m[3]) in the second catch should be the same share as \(m[1]) out of them all.", [MathLine(PlainAnswer.over(show(both), show(second)), PlainAnswer.over(show(first), .symbol("N")))]), Step("Solve it for N", "Multiply across to get N out of the bottom, then divide.")], form: q.form, text: q.text)
    }

    /// "The relative frequency of a spinner landing on blue is 0.35. It is spun 200 times. How many times did it land on blue?"
    private static func undone(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        guard told.count == 2, numbers(ask).isEmpty, !Words.has(#"\bnot\b|n't\b|\bmore\b"#, q.text), let at = told.firstIndex(where: { Words.has(#"^the relative frequency\b"#, $0) }), let fact = Words.groups("^the relative frequency (?:of|that|with which) (.+?) is \(ChanceRules.value)$", in: told[at]), let share = Words.value(fact[2].replacingOccurrences(of: " ", with: "")), share <= Rational(1),
              let all = Words.groups(#"\b(?:thrown|spun|rolled|flipped|tossed|dropped|throws|spins|rolls|flips|tosses|drops)\b[^\d]*\b(\d+) times$"#, in: told[1 - at]).flatMap({ Int($0[1]) }), numbers(told[1 - at]).count == 1,
              let event = Words.groups(#"^how many times (?:did|was|does) (.+)$|^(?:work out|find|calculate) (?:how many times|the number of times) (.+)$"#, in: ask).map({ $0[1] + $0[2] }), let value = share * Rational(all), value.isInteger else { return nil }
        let quiet = Set(["land", "it", "coin", "dice", "die", "spinner", "drawing", "pin", "get", "score", "thrown", "biased", "fair", "roll", "spin", "throw", "the", "number"].map(Words.stem)), wanted = Set(Words.stems(event)).subtracting(quiet)
        guard !wanted.isEmpty, wanted == Set(Words.stems(fact[1])).subtracting(quiet) else { return nil }
        return PlainAnswer.number(value, sum: PlainAnswer.decimal(share) * .integer(all), [Step("Multiply by how many times it was done", "Relative frequency is the share of the \(all) goes when it happened.")], form: q.form, text: q.text)
    }

    // MARK: Pie charts

    private static func pie(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        let text = (told + [ask]).joined(separator: ". ")
        guard Words.has(#"\bpie chart\b"#, text), !Words.has(#"\b(?:rest|others?|remaining|remainder|not|more|fewer|twice|neither)\b"#, text) else { return nil }
        // What's asked about has to be what was told of: the angle for red isn't found from how many chose blue.
        let plain = Set(["angle", "pie", "chart", "sector", "how", "many", "number", "total", "size", "represent", "degree", "calculate", "find", "work", "what", "people", "person", "student", "there", "altogether", "whole", "circle", "would", "should", "use", "draw", "need", "were", "show", "which", "who", "one", "each", "these", "those", "this", "category", "travel", "go", "come", "like", "prefer", "vote", "pick", "have", "own", "play", "get", "take", "write", "down", "value", "correct", "chose", "choose", "chosen", "pick", "say", "said", "vote", "favourite", "fraction", "percentage", "proportion"].map(Words.stem))
        guard Set(Words.stems(ask)).subtracting(plain).filter({ !$0.contains(where: \.isNumber) }).isSubset(of: Set(told.flatMap { Words.stems($0) })) else { return nil }
        let isAngle = Words.has(#"\b(?:what|the|size of the) (?:is the )?angle\b"#, ask) && !Words.has(#"\d ?°|\bdegrees\b"#, ask)
        var ledger = Ledger(text)
        let who = #"(?:people|students|children|pupils|cars|members|adults|animals|books|customers|votes|[a-z]+)"#
        var all: Rational?, angle: Rational?, part: Rational?
        if let m = ledger.take("\\b(\\d+) \(who) are represented by 360 ?°") ?? ledger.take("\\b360 ?° represents? (\\d+) \(who)") { all = Words.value(m[1]) }
        else if let m = ledger.take("\\b(\\d+) \(who) (?:were|was) (?:asked|surveyed)\\b") ?? ledger.take("\\bpie chart (?:shows|represents|gives) (?:information about )?(?:the )?(?:[a-z ]+ of )?(\\d+) \(who)") ?? ledger.take("\\bpie chart (?:shows|represents|gives) (?:information about )?(?:how|what|where|which [a-z]+) (?:the )?(\\d+) \(who)") ?? ledger.take("\\bpie chart (?:is|was) drawn (?:for|to show (?:information about )?(?:the )?(?:[a-z ]+ of )?) ?(\\d+) \(who)") ?? ledger.take("\\b(?:asked|surveyed|there are|there were) (\\d+) \(who)\\b") { all = Words.value(m[1]) }
        if let m = ledger.take(#"\b(\d+(?:\.\d+)?) ?(?:°|degrees)"#) { angle = Words.value(m[1]) }
        if let m = ledger.take("(?<![\\w.])(\\d+)(?: \(who))?(?![\\w.])") { part = Words.value(m[1]) }
        // "45° represents 15 people. How many people does the whole pie chart represent?"
        if all == nil, let angle, let part, angle.numerator > 0, angle < Rational(360), !ledger.has(#"\d|%"#), Words.has("\\d ?(?:°|degrees) (?:represents?|is|shows|stands for|are) \\d|\\d (?:\(who) )?(?:is|are) represented by (?:an angle of )?\\d", text), Words.has(#"\bwhole\b|\baltogether\b|\bin total\b|\btotal number\b|\b(?:asked|surveyed)\b"#, ask), Words.has(#"\bhow many\b|\bnumber of\b"#, ask),
           let times = Rational(360) / angle, let value = times * part, value.isInteger {
            return PlainAnswer.number(value, sum: PlainAnswer.over(.integer(360), show(angle)) * show(part), [Step("Find how many times the angle fits into the whole circle", "The whole pie chart is 360°.")], form: q.form, text: q.text)
        }
        if all == nil, part == nil, !ledger.has(#"\d|%"#), let angle, angle < Rational(360), Words.has(#"^(?:what|\#(command) the) (?:fraction|percentage|proportion) of\b"#, ask), let share = angle / Rational(360) {
            var form = q.form
            if Words.has(#"\bpercentage\b"#, ask) { form.asPercentage = true } else { form.asFraction = true }
            return PlainAnswer.number(share, sum: PlainAnswer.over(show(angle), .integer(360)), [Step("Put the angle over the whole circle", "The whole pie chart is 360°.")], form: form, text: q.text)
        }
        guard let all, all.numerator > 0, !ledger.has(#"\d|%"#) else { return nil }
        if isAngle {
            guard angle == nil, let part, part <= all, let share = part / all, let value = share * Rational(360) else { return nil }
            return PlainAnswer.number(value, sum: PlainAnswer.over(show(part), show(all)) * .integer(360), [Step("Find the share of the whole circle", "\(PlainAnswer.written(part)) out of \(PlainAnswer.written(all)), and the whole pie chart is 360°.")], form: q.form, unit: "°", text: q.text)
        }
        // "The angle for football is 108°. What fraction of the people chose football?"
        guard part == nil, let angle, angle < Rational(360), Words.has(#"\bhow many\b|\bnumber of\b"#, ask), let share = angle / Rational(360), let value = share * all, value.isInteger else { return nil }
        return PlainAnswer.number(value, sum: PlainAnswer.over(show(angle), .integer(360)) * show(all), [Step("Find that share of them all", "The angle is \(PlainAnswer.written(angle))° out of the 360° of the whole pie chart.")], form: q.form, text: q.text)
    }

    // MARK: Histograms

    private static func density(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        guard Words.has(#"\bfrequency density\b"#, q.text) else { return nil }
        // "The frequency density of the class 20 < t ≤ 25 is 3.2", "a bar for 20 < t ≤ 25 with frequency density 3.2"
        var ledger = Ledger((told + [ask]).joined(separator: ". ").replacingOccurrences(of: #"\b(frequency density|frequency) (?:of|for) the class(?: interval)? ([^.]*?[<≤][^.]*?) is (\d+(?:\.\d+)?)(?=\.|$)"#, with: "class $2 $1 is $3", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #"\b(?:with|has) (?:a )?frequency density (?=\d)"#, with: "frequency density is ", options: [.regularExpression, .caseInsensitive]))
        let number = #"(\d+(?:\.\d+)?)"#
        guard let asked = ledger.take("\\b\(command) the (?:height of (?:its|the) bar|(class )?(width|frequency density|frequency))\\b") else { return nil }
        let wanted = asked[2].isEmpty ? "frequency density" : asked[2].lowercased()
        var width: Rational?, frequency: Rational?, density: Rational?, steps: [Step] = []
        if let m = ledger.take("\\bfrequency density (?:of|is|=|was) \(number)") { density = Words.value(m[1]) }
        if let m = ledger.take("\\b(?:class )?width (?:of |is |= ?|was )\(number)") { width = Words.value(m[1]) }
        else if let m = ledger.take("(?<![\\w.])\(number) ?[<≤] ?[a-z] ?[<≤] ?\(number)(?![\\d.])") ?? ledger.take("\\bclass (?:interval )?\(number) ?(?:-|to) ?\(number)(?![\\d.])"), let low = Words.value(m[1]), let high = Words.value(m[2]), low < high {
            // (Classes like "11-20" of whole numbers may start at 10.5.)
            guard m[0].contains("<") || m[0].contains("≤"), let gap = high - low else { return nil }
            width = gap; steps = [Step("Find the class width", "Take the bottom end of the class from the top end.", [MathLine(show(high) - show(low), show(gap))])]
        }
        if let m = ledger.take("(?<!relative )(?<!cumulative )\\bfrequency (?:of|is|=|was) \(number)") { frequency = Words.value(m[1]) }
        guard ledger.isSpent(["class", "interval", "histogram", "bar", "group", "drawn", "represents", "represent", "for", "shows", "ha"]), [width, frequency, density].compactMap({ $0 }).count == 2 else { return nil }
        switch wanted {
        case "frequency density": guard let frequency, let width, let value = frequency / width else { return nil }
            return PlainAnswer.number(value, sum: PlainAnswer.over(show(frequency), show(width)), steps + [Step("Divide the frequency by the class width", "That's what frequency density means.")], form: q.form, text: q.text)
        case "frequency": guard let density, let width, let value = density * width else { return nil }
            return PlainAnswer.number(value, sum: show(density) * show(width), steps + [Step("Multiply the density by the class width", "Frequency is the area of the bar.")], form: q.form, text: q.text)
        default: guard let density, let frequency, let value = frequency / density else { return nil }
            return PlainAnswer.number(value, sum: PlainAnswer.over(show(frequency), show(density)), [Step("Divide the frequency by the density", "Frequency density is frequency divided by class width.")], form: q.form, text: q.text)
        }
    }

    // MARK: How many ways

    /// "There are 8 people at a party. Each person shakes hands with every other person once."
    private static func handshakes(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        guard (1...2).contains(told.count), Words.has(#"^(?:how many|(?:work out|find) the (?:total )?number of) handshakes\b"#, ask), let n = Words.groups(#"^(?:there are |at a [a-z]+ there are )?(\d+) people\b"#, in: told[0]).flatMap({ Int($0[1]) }), numbers((told + [ask]).joined(separator: " ")).count == 1,
              Words.has(#"\bshakes? hands (?:once )?with (?:every other|each other|everyone else|all the others?|each of the others?)(?: person)?(?: (?:exactly |only )?once)?$"#, told.last!), n >= 2 else { return nil }
        return PlainAnswer.number(Rational(n * (n - 1) / 2), sum: PlainAnswer.over(.integer(n) * .integer(n - 1), .integer(2)), [Step("Count each person's handshakes", "Each of the \(n) people shakes hands with the other \(n - 1)."), Step("Halve it", "That counts every handshake twice, once from each side.")], form: q.form, text: q.text)
    }

    /// "Ben spins a spinner 40 times. It lands on red 12 times, blue 18 times and green the rest."
    private static func tally(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        guard told.count == 2, let m = Words.groups("^\(command) (?:an estimate (?:for|of) )?(?:the )?(?:relative frequency|(?:estimated |experimental )probability)(?: (?:of|that)) (?:(?:it|the [a-z]+) )?(?:(?:lands|landing|getting|scoring) (?:on )?)?(?:an? )?([a-z0-9]+)$", in: ask),
              let all = Words.groups(#"\b(\d+) times$"#, in: told[0]).flatMap({ Int($0[1]) }), numbers(told[0]).count == 1, let list = Words.groups(#"^(?:it |the [a-z]+ )?(?:lands?|landed) on (.+)$"#, in: told[1]) else { return nil }
        var seen: [String: Int] = [:], rest: String?
        for item in list[1].replacingOccurrences(of: #",? and |, "#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}") {
            if let one = Words.groups(#"^(?:on )?([a-z0-9]+) (\d+) times$"#, in: item), seen[one[1].lowercased()] == nil { seen[one[1].lowercased()] = Int(one[2]) }
            else if let one = Words.groups(#"^(?:on )?([a-z0-9]+) (?:the rest(?: of the time)?|every other time|the remaining times)$"#, in: item), rest == nil { rest = one[1].lowercased() } else { return nil }
        }
        let sum = seen.values.reduce(0, +)
        guard sum <= all, seen.count + (rest == nil ? 0 : 1) >= 2 else { return nil }
        var steps: [Step] = []
        if let rest { seen[rest] = all - sum; if rest == m[1].lowercased() { steps.append(Step("Find how many times it landed on \(rest)", "Take all the others from the number of tries.", [MathLine(.integer(all) - .integer(sum), .integer(all - sum))])) } }
        guard let hits = seen[m[1].lowercased()], let value = Rational.make(hits, all) else { return nil }
        return PlainAnswer.chance(value, sum: PlainAnswer.fraction(hits, all), steps + [Step("Divide by the number of tries", "Relative frequency is how many times it happened out of all the tries.")], form: q.form, text: q.text)
    }

    private static func ways(_ q: PlainQuestion, _ told: [String], _ ask: String) -> Problem? {
        let text = (told + [ask]).joined(separator: ". ")
        guard !Words.has(#"\bprobability\b|\bplays? (?:each|every)\b|\bat least\b|\bat most\b|\bfewer\b|\bmore than\b|\bless than\b|\bif\b|\btwo of\b|\bmust\b|\bcannot\b|\bnot\b|\bbegin|\bstart(?:s|ing)?\b|\bends?\b|\bwithout\b|\bteam|\bcommittee|\btogether\b|\bnext to\b|\bshakes?\b|\bround\b|\bcircle\b|\beither\b|\bor\b"#, text.replacingOccurrences(of: #"\b(?:digits|numbers) (?:can|may) (?:be repeated|not be repeated)\b|\bno (?:digits?|letters?) (?:is|are|can be) repeated\b|\b(?:digits|letters) cannot be repeated\b"#, with: "", options: [.regularExpression, .caseInsensitive])) else { return nil }
        // "In how many ways can 5 books be arranged on a shelf?"
        if told.isEmpty, let m = Words.groups(#"^(?:in )?how many (?:different )?(?:ways|orders) can (?:(\d+) (?:different )?(?:[a-z]+ )?[a-z]+|the letters (?:of|in) (?:the word )?([A-Z]{3,9})) (?:be arranged|be placed|be put|line up|stand|sit|be lined up|finish)(?: (?:in|on) (?:a|the) (?:row|line|shelf|order|queue|race|bench)| in order)?$"#, in: ask) {
            let n = Int(m[1]) ?? m[2].count
            guard (2...12).contains(n), m[2].isEmpty || Set(m[2]).count == m[2].count else { return nil }
            let factors = Array((1...n).reversed())
            return PlainAnswer.number(Rational(factors.reduce(1, *)), sum: .multiply(factors.map { .integer($0) }), [Step("Count the choices for each place", "There are \(n) for the first place, then one fewer each time."), Step("Multiply them", "Each choice goes with every choice for the next place.")], form: q.form, text: q.text)
        }
        // "A 4-digit PIN uses the digits 0 to 9. Digits can be repeated."
        if let m = Words.groups(#"\b(\d)[- ]digit (?:PIN|code|number|password|passcode)s?\b"#, in: text) ?? Words.groups(#"\b(?:lock|code|PIN|password|passcode) (?:has|uses|is made (?:up )?of|with|of|contains) (\d) (?:digits|numbers|dials)\b"#, in: text), Words.has(#"\bhow many\b|\bnumber of\b"#, ask) {
            let isPin = !Words.has(#"\b\d[- ]digit numbers?\b"#, text)
            guard let k = Int(m[1]), (2...8).contains(k), Words.has(#"\bpossible\b|\bdifferent\b|\bcan be made\b|\bare there\b"#, ask) else { return nil }
            var choices: Int?
            if let r = Words.groups(#"\b(?:digits|numbers) (?:from )?(?:0 to 9|0-9)\b|\bany digits? (?:from )?0 to 9\b"#, in: text), !r.isEmpty { choices = 10 }
            else if let r = Words.groups(#"\beach (?:digit|number|dial) (?:is|can be|goes) (?:(?:a|any) (?:number|digit|whole number) )?from ([01]) to (\d)\b"#, in: text), let from = Int(r[1]), let to = Int(r[2]) { choices = to - from + 1 }
            else if let r = Words.groups(#"\b(?:digits|numbers) (?:from )?1 to (\d)\b"#, in: text) { choices = Int(r[1]) }
            else if let r = Words.groups(#"\b(?:the )?digits ((?:\d, )+\d(?: and|,) \d|\d and \d)\b"#, in: text) { let all = r[1].filter(\.isNumber); guard Set(all).count == all.count else { return nil }; choices = all.count; if !isPin && all.contains("0") { return nil } }
            guard let choices, isPin || choices < 10 else { return nil }
            let repeats = Words.has(#"\b(?:can|may) be repeated\b|\bmore than once\b|\beach (?:digit|number|dial) (?:is|can be|goes) (?:(?:a|any) (?:number|digit|whole number) )?from [01] to \d\b"#, text), noRepeats = Words.has(#"\bno (?:digits?) (?:is|are|can be) repeated\b|\bcannot be repeated\b|\bcan not be repeated\b|\bonly be used once\b|\bused only once\b|\beach digit once\b"#, text)
            guard repeats != noRepeats, repeats || k <= choices, Set(numbers(text)).isSubset(of: Set((0...9).map(String.init))) else { return nil }
            let factors = (0..<k).map { repeats ? choices : choices - $0 }
            return PlainAnswer.number(Rational(factors.reduce(1, *)), sum: .multiply(factors.map { .integer($0) }), [Step("Count the choices for each digit", repeats ? "There are \(choices) for every one, as digits can be repeated." : "There's one fewer each time, as no digit is used twice."), Step("Multiply them", "Each choice goes with every choice for the next digit.")], form: q.form, text: q.text)
        }
        // "A menu has 4 starters, 6 mains and 3 desserts. How many different three-course meals are possible?"
        // ("He picks one shirt and one tie" says no more than that.)
        let one = told
        let told = told.count == 2 && Words.has(#"^(?:one|an?|1) [a-z]+ and (?:one|an?|1) [a-z]+ (?:are|is) (?:to be )?(?:chosen|picked|selected)(?: (?:as|to be|for) [a-z ]+)?$|^(?:the )?[A-Za-z]+ (?:chooses|picks|selects|is going to choose) (?:one|an?|1) [a-z]+ and (?:one|an?|1) [a-z]+(?: (?:as|to be|for) [a-z ]+)?$"#, told[1]) && numbers(told[1]).allSatisfy({ $0 == "1" }) ? [told[0]] : told.count == 2 && Words.has(#"^[A-Za-z]+ (?:picks|chooses|wears|has|buys|takes|wants) (?:one|an?|1) [a-z]+(?: [a-z]+)?(?:, (?:one|an?|1) [a-z]+(?: [a-z]+)?)*(?:,? and) (?:one|an?|1) [a-z]+(?: [a-z]+)?$"#, told[1]) && numbers(told[1]).isEmpty ? [told[0]] : told
        guard told.count == 1, let list = Words.groups(#"^(.*?\b(?:has|have|there are|offers|sells|from|choice of|contains|owns)) ((?:\d+ (?:different )?(?:types of |kinds of |pairs of )?[a-z-]+(?: [a-z]+)?(?:, and |, | and ))+\d+ (?:different )?(?:types of |kinds of |pairs of )?[a-z-]+(?: (?!in\b)[a-z]+)?)(?: in (?:a|an|the) [a-z]+)?$"#, in: told[0]), numbers(list[1]).isEmpty else { return nil }
        let items = Words.every(#"(\d+) (?:different )?(?:types of |kinds of |pairs of )?([a-z-]+)"#, in: list[2])
        // (Where it says which are chosen, there's one of each of them.)
        if one.count > 1, !items.allSatisfy({ item in Words.stems(one[1]).contains(Words.stem(item[2])) }) { return nil }
        let counts = items.compactMap { Int($0[1]) }
        guard (2...5).contains(counts.count), counts.allSatisfy({ $0 >= 1 && $0 < 1000 }), Words.has(#"^(?:in )?how many (?:different )?(?:possible )?(?:ways|combinations|outfits|meals|(?:\d|three|two|four)[- ]course meals|choices|sandwiches|options|pairs|lunches|menus|cars)\b|\bnumber of (?:different |possible )+(?:ways|combinations|outfits|meals|(?:\d|three|two|four)[- ]course meals|choices|sandwiches|options|lunches)\b"#, ask) else { return nil }
        // One of each: the ask can say which, but only all of them.
        let named = items.filter { Words.has("\\b\($0[2])\\b|\\b\(Words.stem($0[2]))", ask) }.count
        if let courses = Words.groups(#"\b(\d|two|three|four)[- ]course\b"#, in: ask) { guard Words.count(courses[1]) == counts.count else { return nil } } else if !numbers(ask).allSatisfy({ $0 == "1" }) { return nil }
        guard named == 0 || named == counts.count else { return nil }
        return PlainAnswer.number(Rational(counts.reduce(1, *)), sum: .multiply(counts.map { .integer($0) }), [Step("Multiply the choices", "Each choice of one goes with every choice of the others.")], form: q.form, text: q.text)
    }
}
