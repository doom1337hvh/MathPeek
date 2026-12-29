import Foundation

/// The binomial and normal distributions told as a story: dice rolled 8 times, 5% of bulbs faulty, heights with a mean and a standard deviation.
/// What's counted in the question has to be what the chance was given for (or plainly not it), and
/// every number has to be the size of the sample, the chance or the count.
enum ChanceStories {
    static func problem(_ question: StatsText, _ input: String) -> Problem? { normal(question, input) ?? binomial(question, input) }

    private static let words = ["once": "1 times", "twice": "2 times", "thrice": "3 times", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10", "eleven": "11", "twelve": "12", "fifteen": "15", "twenty": "20"]

    // MARK: Binomial

    private static func binomial(_ original: StatsText, _ input: String) -> Problem? {
        // ("A company claims that 30% of its customers…": that's the chance to use, unless it's being tested.)
        var original = original
        if !original.has(#"\b(?:test|hypothes\w*|significance|evidence|believes?|suspects?)\b"#) { original = StatsText.piece(original.text.replacingOccurrences(of: #"\b(?:A|The|An) [a-z ]{2,40}? claims? that (?=(?:on average,? )?\d+(?:\.\d+)? ?%|\d+ (?:out of|in)\b)"#, with: "", options: [.regularExpression, .caseInsensitive])) }
        let lower = original.text.lowercased()
        guard ["probab", "chance", "%", "mean", "expect", "variance", "deviation"].contains(where: { lower.contains($0) }),
              // Anything taken and not put back, a condition, a first time, two kinds counted: other kinds of question.
              !original.has(#"\b(?:without replac|given that|first|last|until|either|both|neither|replaced|conditional|independent events|tree diagram|table|normally|in a row|consecutive|more \w+ than|total (?:score|of the)|sum of|product|different (?:colours?|numbers?)|same|two dice|pairs?|poisson|approximat\w*|hypothes\w*|significance|test (?:at|whether|the)|claims?|estimate|confidence|per (?:hour|day|week|metre|minute)|~)\b"#) else { return nil }
        var text = original
        // Small numbers in words, where they count something.
        let isDice = original.has(#"\b(?:die|dice)\b"#)
        for (word, digits) in words where lower.contains(word) {
            // ("Exactly one five" with a dice is a face of it.)
            if isDice, ["three", "four", "five"].contains(word), original.has(#"\b(?:a|one|1) \#(word)\b(?! times)"#) {
                text.rest = text.rest.replacingOccurrences(of: #"(?<!\ba )(?<!\bone )(?<!\d )\b\#(word)\b"#, with: digits, options: [.regularExpression, .caseInsensitive])
                continue
            }
            text.rest = text.rest.replacingOccurrences(of: word.count > 3 && word != "once" ? #"\b\#(word)\b(?! (?:possible|other))"# : (word == "one" ? #"(?<=exactly |at least |at most |more than |fewer than |less than |just |only )one\b"# : (word == "ten" || word == "two" || word == "six" ? (word == "six" ? #"(?<!\ba )(?<!\d )(?<!\b(?:one|two|three|four|five) )"# : "") + #"\b\#(word)\b(?!-sided| sided)"# : #"\b\#(word)\b"#)), with: digits, options: [.regularExpression, .caseInsensitive])
        }
        text.rest = text.rest.replacingOccurrences(of: #"(\d+) out of (?=the |these |those |them)"#, with: "$1 of ", options: .regularExpression)
        guard var ask = text.ask() else { return nil }
        ask.rest = ask.rest.replacingOccurrences(of: #"\bat most 1 times\b"#, with: "at most 1", options: .regularExpression)

        // The chance, and of what.
        guard let chance = Chance(&text, ask: &ask) else { return nil }

        // How many times: the one number that isn't the chance or the count.
        // (Said in the question sometimes: "2 of the next 9 trains".)
        var n: Int?
        let size = #"(?:(?:random )?(?:sample|batch|group|class|box|packet|pack|tray|crate|bag|set|boxes|packets|packs|trays|crates|bags|batches|sets) (?:of|contain(?:s|ing)?) (?:size )?(\d+)|(?:next|of|out of|these|those|the|all) (\d+)(?= \w)|(\d+)(?= (?:times|multiple[- ]choice \w+s\b|\w+s\b|people|children|men|women|\w+ \w+s\b|\w+ (?:are|is|were))))(?!\d|\.\d| ?%)"#
        // What's counted is read first, so that its number isn't taken for the size.
        var goal: String?, count: Count?
        if ask.take(#"\b(?:the )?(?:mean|expected|average)(?: value)?(?: of(?: the)?)?(?: number)?(?: of)?"#) != nil { goal = "mean" }
        else if ask.take(#"\b(?:the )?variance(?: of(?: the)?)?(?: number)?(?: of)?"#) != nil { goal = "variance" }
        else if ask.take(#"\b(?:the )?standard deviation(?: of(?: the)?)?(?: number)?(?: of)?"#) != nil { goal = "deviation" }
        else if ask.take(#"\b(?:the )?(?:probability|chance)(?: that| of| is it that)?"#) != nil {
            if let m = ask.take(#"\b(?:all|every one)(?: of(?: the| them)?)?(?: (?:the )?(\d+))?\b(?! \d)"#) {
                count = Count(low: -1, high: nil)
                if let said = Int(m[1]) { n = said }
            } else if ask.take(#"\b(?:none|no)\b(?! (?:more|fewer|less))(?: of(?: the| them)?)?"#) != nil { count = Count(low: 0, high: 0) }
            else { count = Count(&ask.rest) }
            guard count != nil else { return nil }
        } else { return nil }
        // "at least 13 of the 15 seeds": the bigger one.
        for part in 0..<2 {
            var one = part == 0 ? text : ask
            if let m = one.take(size), let found = Int(m[1...].first { !$0.isEmpty } ?? "") {
                guard n == nil || n == found else { return nil }
                n = found
            }
            if part == 0 { text = one } else { ask = one }
        }
        guard let n, (1...5000).contains(n), !text.paper.hasNumbersLeft, !ask.paper.hasNumbersLeft else { return nil }

        // What's counted is what the chance is of, or it's plainly not that.
        // ("Find the mean of X", where X was said to be the number of something: that's what's counted.)
        var counted = ask.rest
        if let letter = ask.rest.matches(#"(?-i:\b[A-Z]\b)"#).first, let thing = original.text.matches(#"(?-i:\b\#(letter)) (?:is|be|represents?|denotes?|stands for|counts|=) (?:the )?(?:total )?number (?:of )?[^.;,¦]*"#).first { counted = String(thing.dropFirst()) }
        guard let isSame = chance.isCounted(in: counted, wholeAsk: original.text) else { return nil }
        let p = isSame ? chance.p : Paper.worked(.one - chance.p)
        var lead = chance.steps
        if !isSame { lead.append(Step("Find the chance of it not happening", "It either happens or it doesn't, so take the chance that it does from 1.", [MathLine(.add([.one, .multiply([.minusOne, Paper.shown(chance.p)])]), Paper.shown(p))])) }
        let X = "X"
        let first = lead
        lead.append(Step("It's a binomial distribution", "\(n) tries, each with the same chance of \(Paper.text(p)). X is how many of the \(n) are the ones being counted.", [MathLine(.symbol("X ~ B(\(n), \(Paper.text(p)))"))])
            .hinted("Write down the distribution of X", "X is how many of the \(n) are the ones being counted. A fixed number, each with the same chance, is binomial: B(n, p)."))
        switch goal {
        case "mean"?:
            let mean = Paper.worked(.integer(n) * p)
            return Paper.told("mean", mean, unit: nil, decimals: false, lead + [Step("Use mean = np", "Multiply how many there are by the chance each time.", [MathLine(.multiply([.integer(n), Paper.shown(p)]), Paper.shown(mean))])], text: input)
        case "variance"?, "deviation"?:
            let q = Paper.worked(.one - p), variance = Paper.worked(.integer(n) * p * q)
            var steps = lead + [Step("Use variance = np(1 − p)", "1 − p is the chance of it not happening.", [MathLine(.multiply([.integer(n), Paper.shown(p), Paper.shown(q)]), Paper.shown(variance))])]
            if goal == "variance" { return Paper.told("variance", variance, unit: nil, decimals: false, steps, text: input) }
            let sd = Paper.worked(variance.squareRoot())
            steps.append(Step("Take the square root", "The standard deviation is the square root of the variance.", [MathLine(.power(Paper.shown(variance), .half), Engine.presentNumber(sd, decimals: true).0, relation: sd.number == nil ? "≈" : "=")]))
            return Paper.told("standard deviation", sd, unit: nil, decimals: true, steps, text: input)
        default:
            guard var count else { return nil }
            if count.low == -1 { count = Count(low: n, high: n) }
            guard let range = count.range(n) else { return nil }
            let asPercentage = original.has(#"\bpercentage\b|\bas a percentage\b"#)
            let short = asPercentage ? nil : byHand(n, p, range.low, range.high, first, decimals: input.range(of: #"\d\.\d|%"#, options: .regularExpression) != nil)
            return Chances.binomial(.integer(n), p, low: range.low, high: range.high, name: short?.name ?? "P(\(count.name(X)))", X, lead: lead, byHand: short?.steps, asPercentage: asPercentage, input)
        }
    }

    /// Only a few goes, and all of them, none, at least one, or one or two of up to three: the chances are multiplied, as they are without the binomial distribution.
    private static func byHand(_ n: Int, _ p: Expr, _ low: Int, _ high: Int, _ lead: [Step], decimals: Bool) -> (name: String, steps: [Step])? {
        guard (2...6).contains(n) else { return nil }
        let q = Paper.worked(.one - p)
        func show(_ value: Expr) -> Expr { decimals ? Paper.shown(value) : value }
        /// "0.8³ = 0.512"
        func line(_ name: String?, _ sum: Expr, _ value: Expr) -> MathLine {
            let exact = Paper.worked(value), written = decimals ? Engine.presentNumber(exact, decimals: true).0 : exact
            return MathLine(parts: (name.map { [.symbol($0)] } ?? []) + [sum, written], relation: abs(Paper.size(written) - Paper.size(exact)) < 1e-14 ? "=" : "≈")
        }
        func power(_ base: Expr, _ times: Int) -> Expr { times == 1 ? show(base) : .power(show(base), .integer(times)) }
        let alone = "One doesn't change the other", not = Step("Find the chance of it not happening", "It either happens or it doesn't, so take the chance that it does from 1.", [line(nil, .add([.one, .multiply([.minusOne, show(p)])]), q)])
        // (Tails is as likely as heads.)
        let before = lead + (p == q ? [] : [not])
        if low == n, high == n {
            return ("P(all \(n))", lead + [Step("Multiply the chances", "It has to happen all \(n) times. \(alone), so multiply.", [line("P(all \(n))", power(p, n), .power(p, .integer(n)))])])
        }
        let none = Step("Find the chance that there are none", "That's not happening \(n) times in a row. \(alone), so multiply.", [line("P(none)", power(q, n), .power(q, .integer(n)))])
        if low == 0, high == 0 { return ("P(none)", before + [none]) }
        if low == 1, high == n {
            let nothing = Paper.worked(.power(q, .integer(n)))
            return ("P(at least 1)", before + [none, Step("Take it from 1", "At least one is everything except none.", [line("P(at least 1)", .add([.one, .multiply([.minusOne, decimals ? Engine.presentNumber(nothing, decimals: true).0 : nothing])]), .one - nothing)])])
        }
        guard low == high, n <= 3, low > 0, low < n else { return nil }
        let r = low, one = Paper.worked(.power(p, .integer(r)) * .power(q, .integer(n - r)))
        return ("P(exactly \(r))", before + [Step("Find the chance of one order", "It happens \(r == 1 ? "once" : "twice") and doesn't the other \(n - r == 1 ? "time" : "2 times"), so multiply those chances.", [line(nil, .multiply([power(p, r), power(q, n - r)]), one)]),
                                           Step("Multiply by how many orders there are", "List the orders it could come in. Each one has that same chance.", [line("P(exactly \(r))", .multiply([.integer(n), decimals ? Engine.presentNumber(one, decimals: true).0 : one]), .integer(n) * one)])])
    }

    /// A chance and the words it was given for.
    private struct Chance {
        var p: Expr, of: String, steps: [Step] = [], isCoin = false

        init?(_ text: inout StatsText, ask: inout StatsText) {
            let P = #"(\d*\.\d+|\d+/\d+|\d+(?:\.\d+)? ?%)"#
            func value(_ written: String) -> Expr? {
                let isPercentage = written.contains("%")
                let digits = written.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
                guard let found = PaperText.value(digits.hasPrefix(".") ? "0" + digits : digits) else { return nil }
                let p = isPercentage ? Paper.worked(found / .integer(100)) : found
                return (0..<1).contains(Paper.size(p)) && Paper.size(p) > 0 ? p : nil
            }
            // One chance only: with two, which it is isn't plain.
            if let m = text.take(#"\b(?:the )?(?:probability|chance) (?:that|of) ([^.,;]{2,90}?),? (?:is|=|was|has been found to be|is known to be|is estimated to be) ?\#(P)"#)
                ?? text.take(#"\b(?:the )?(?:probability|chance) (?:that|of) ([^.,;]{2,90}?) (?:is|=) ?\#(P)"#) {
                guard let p = value(m[2]) else { return nil }
                self.p = p; of = m[1]
            } else if let m = text.take(#"\b(?:has|with|have|is|are)(?: an?)?(?: constant| fixed)? (?:probability|chance)(?: of)? ?\#(P)(?: chance)? (?:of|that) ([^.,;]{2,90})"#) ?? text.take(#"\b(?:has|have|is|are|with)(?: an?)? ?\#(P) (?:probability|chance) (?:of|that) ([^.,;]{2,90})"#) {
                guard let p = value(m[1]) else { return nil }
                self.p = p; of = m[2]
            } else if let m = text.take(#"([^.,;¦]{2,90}?) with (?:a )?(?:constant )?probability(?: of)? ?\#(P)"#) {
                guard let p = value(m[2]) else { return nil }
                self.p = p; of = m[1]
            } else if let m = text.take(#"\b(?:on average,? |it is known that |in general,? |overall,? )?\#(P) of (?:the |all (?:the )?|a |an )?([^.,;¦]{2,110}?)(?=[.,;¦]|$)"#) {
                guard let p = value(m[1]) else { return nil }
                self.p = p; of = m[2]
            } else if let m = text.take(#"\b(?:on average,? )?1 in (?:every )?(\d+)(?: of)?(?: the| all)? ([^.,;¦]{2,110}?)(?=[.,;¦]|$)"#) {
                guard let whole = Int(m[1]), whole > 1 else { return nil }
                p = .fraction(1, whole); of = m[2]
            } else if text.has(#"\b(?:fair|unbiased|ordinary|normal) (?:\w+ )?coin\b|\bcoin is (?:fair|unbiased)\b"#), !text.has(#"\bbiased\b"#) {
                text.drop(#"\b(?:fair|unbiased|ordinary) (?:\w+ )?coin\b"#)
                p = .half; of = "heads"; isCoin = true
                steps = [Step("Find the chance each time", "A fair coin: heads and tails are equally likely.", [MathLine(.symbol("p"), .half)])]
            } else if let sides = Self.sides(&text), let m = ask.take(#"\b(?:(?:it |the \w+ )?(?:lands? on|lands? with|shows?|scor(?:es?|ing)|roll(?:s|ing)?|get(?:s|ting)?|obtain(?:s|ing)?|spin(?:s|ning)?)) (?:an? |the number |a score of )?([1-9]\d?)\b(?! times| or | (?:[1-9]|(?!less\b)[a-z]+s\b))"#), let face = Int(m[1]), face <= sides {
                ask.rest += " counted"
                p = .fraction(1, sides); of = "counted"
                steps = [Step("Find the chance each time", "It's fair, with \(sides) equal sides or sections: one of them counts.", [MathLine(.symbol("p"), .fraction(1, sides))])]
            } else if text.has(#"\b(?:fair|unbiased|ordinary)(?:,)? (?:(?:six|6)-?(?: )?sided |ordinary |cubical )?(?:die|dice)\b"#), !text.has(#"\bbiased\b|\b(?:four|eight|ten|twelve|twenty|4|8|10|12|20)[- ]sided\b"#) {
                text.drop(#"\b(?:six|6)[- ]sided\b"#)
                // Which faces count.
                let faces: [(String, Int, String)] = [(#"\b(?:sixes|fives|fours|threes|twos|ones|[1-6]s|[1-6]'s)\b"#, 1, "one face of six"), (#"\b(?:is |are |shows? |on |lands on )?an? [1-6]\b"#, 1, "one face of six"), (#"\b(?:an? |the )?(?:score of )?(?:six|five|four|three)\b"#, 1, "one face of six"),
                                                      (#"\b(?:an? )?(?:even|odd|prime) (?:numbers?|scores?)\b"#, 3, "three faces of six"), (#"\b(?:a )?square numbers?\b"#, 2, "two faces of six: 1 and 4")]
                guard let face = faces.first(where: { ask.isLeft($0.0) }), ask.take(face.0) != nil else { return nil }
                ask.rest += " counted"
                p = .fraction(face.1, 6); of = "counted"
                p = Paper.worked(p)
                steps = [Step("Find the chance each time", "A fair dice: \(face.2).", [MathLine(.symbol("p"), .fraction(face.1, 6))] + (face.1 > 1 ? [MathLine(.symbol("p"), p)] : [])).hinted(nil, "How many of the dice's faces are the ones being counted?")]
            } else if let m = text.take(#"\b(?:each (?:question )?(?:with|has|having)|each of which has|there are|with) (\d+) (?:possible |alternative |different )*(?:answers?|options?|choices|alternatives)(?: to choose from| for each(?: question)?| each)?"#), text.has(#"\bguess\w*|\bat random\b|\brandomly\b"#) {
                guard let whole = Int(m[1]), whole > 1 else { return nil }
                p = .fraction(1, whole); of = "correct right"
                text.drop(#"\bonly 1 (?:\w+ )?(?:is|correct)\b|\b1 (?:of which )?is correct\b"#)
                steps = [Step("Find the chance each time", "Guessing: one answer in \(whole) is right.", [MathLine(.symbol("p"), .fraction(1, whole))]).hinted(nil, "It's a guess, so each of the \(whole) answers is as likely as the others.")]
            } else { return nil }
            // A second one, anywhere, is something this doesn't know what to do with.
            guard !text.isLeft(P + #"(?! ?(?:kg|g|m|cm))"#), !ask.isLeft(P) else { return nil }
            if of.range(of: #"\d"#, options: .regularExpression) != nil { return nil }
        }

        /// "A fair five-sided spinner numbered 1 to 5", "a fair 8-sided dice": how many sides, each as likely as the others. Nil for the plain six.
        private static func sides(_ text: inout StatsText) -> Int? {
            guard !text.has(#"\b(?:biased|unequal|coloured|red|blue|green|two (?:spinners|dice)|not (?:equal|fair))\b"#) else { return nil }
            let number = #"(four|five|eight|ten|twelve|twenty|\d{1,2})"#
            var one = text
            guard let m = one.take(#"\b(?:fair|unbiased),? \#(number)[- ]sided (?:spinner|die|dice)\b"#) ?? one.take(#"\b(?:fair|unbiased) (?:spinner|die|dice)(?: (?:has|with|is divided into|divided into))+ \#(number) (?:equal )?(?:sides|sections|sectors|faces|parts)\b"#),
                  let sides = ["four": 4, "five": 5, "eight": 8, "ten": 10, "twelve": 12, "twenty": 20][m[1].lowercased()] ?? Int(m[1]), sides > 1, sides != 6 || m[0].contains("spinner") else { return nil }
            // (The numbers on it, each once.)
            if let m = one.take(#"\b(?:(?:which|that|with|its|the|has|are|is|and|sides|sections|sectors|faces) )*(?:numbered|labelled|marked|numbers)(?: with)?(?: the)?(?: numbers)? ?(?:from )?1 (?:to|-) (\d{1,2})\b"#) { guard Int(m[1]) == sides else { return nil } }
            else if one.take(#"\b(?:numbered|labelled|marked)(?: with)?(?: the)?(?: numbers)? ?\#((1...sides).map(String.init).joined(separator: ", ?").replacingOccurrences(of: ", ?\(sides)", with: ",? (?:and )?\(sides)"))\b"#) == nil, one.has(#"\b(?:numbered|labelled|marked|coloured)\b"#) || m[0].contains("spinner") { return nil }
            text = one
            return sides
        }

        private static let plain: Set<String> = ["a", "an", "the", "of", "that", "is", "are", "was", "were", "be", "it", "its", "he", "she", "they", "them", "their", "his", "her", "in", "on", "at", "to", "for", "by", "from", "with", "and", "or", "will", "would", "has", "have", "had", "do", "does", "did", "get", "gets", "getting", "got",
                                                 "obtain", "obtains", "obtaining", "exactly", "each", "any", "this", "these", "those", "there", "when", "which", "who", "one", "ones", "chosen", "selected", "random", "randomly", "sample", "times", "time", "number", "occasions", "occasion", "tries", "attempts", "throws", "rolls", "spins", "tosses", "flips", "given", "particular", "certain", "some", "all", "every",
                                                 "next", "you", "can", "expect", "expected", "made", "make", "makes", "produced", "produce", "taken", "picked", "being", "using", "if", "as", "counted", "obtained", "scored", "successes", "success", "contain", "contains", "containing"]

        private static func content(_ text: String) -> [String] {
            text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "-" }).map(String.init).filter { $0.count > 1 && !plain.contains($0) }
        }

        /// The start two forms of a word share: germinate, germinates, germinated.
        private static func alike(_ a: String, _ b: String) -> Bool {
            if a == b { return true }
            var x = a, y = b
            for end in ["ing", "ies", "ied", "es", "ed", "s", "y", "e"] {
                if x.hasSuffix(end), x.count - end.count >= 3 { x.removeLast(end.count); break }
            }
            for end in ["ing", "ies", "ied", "es", "ed", "s", "y", "e"] {
                if y.hasSuffix(end), y.count - end.count >= 3 { y.removeLast(end.count); break }
            }
            // (A last letter doubled: fit, fitted.)
            return x == y || (x.count >= 3 && y.count >= 3 && (x + String(x.last!) == y || y + String(y.last!) == x))
        }

        private static let negations = #"\b(?:not|no|never|don't|doesn't|isn't|aren't|won't|cannot|can't|fails? to|without|didn't|wasn't|weren't)\b"#

        /// Whether the question counts what the chance is of: true, or false where it's the same with "not". Nil where it's neither for certain.
        func isCounted(in ask: String, wholeAsk: String) -> Bool? {
            if of == "counted" { return ask.range(of: Self.negations, options: [.regularExpression, .caseInsensitive]) == nil }
            if isCoin { return ask.range(of: #"\b(?:heads?|tails?)\b"#, options: [.regularExpression, .caseInsensitive]) != nil ? true : nil }
            func isNegative(_ text: String) -> Bool { text.range(of: Self.negations, options: [.regularExpression, .caseInsensitive]) != nil }
            let turned = isNegative(ask) != isNegative(of)
            func bare(_ text: String) -> String { text.replacingOccurrences(of: Self.negations, with: " ", options: [.regularExpression, .caseInsensitive]) }
            let asked = Self.content(bare(ask)), said = Self.content(bare(of))
            // Heads and tails are each other's opposites.
            if said.contains(where: { $0.hasPrefix("head") }), asked.contains(where: { $0.hasPrefix("tail") }) { return turned }
            if said.contains(where: { $0.hasPrefix("tail") }), asked.contains(where: { $0.hasPrefix("head") }) { return turned }
            guard !said.isEmpty else { return nil }
            // So are a hit and a miss, a pass and a fail, where everything else is the same.
            for (one, other) in [("hit", "miss"), ("miss", "hit"), ("pass", "fail"), ("fail", "pass")] where said.contains(where: { Self.alike($0, one) }) && asked.contains(where: { Self.alike($0, other) }) && !asked.contains(where: { Self.alike($0, one) }) {
                let others = Self.content(wholeAsk)
                guard asked.allSatisfy({ word in Self.alike(word, other) || said.contains { Self.alike($0, word) } || others.filter { Self.alike($0, word) }.count > 1 }) else { return nil }
                return turned
            }
            // What it is said to do or be comes last: "bulbs made by a factory are FAULTY".
            let matched = asked.filter { word in said.contains { Self.alike(word, $0) } }
            let strange = asked.filter { word in !said.contains { Self.alike(word, $0) } }
            if asked.isEmpty { return turned ? nil : true }
            // A word the chance wasn't given for may only be a name for the things themselves, said elsewhere in the question.
            let others = Self.content(wholeAsk)
            for word in strange where others.filter({ Self.alike($0, word) }).count < 2 { return nil }
            let predicate = said.reversed().first { word in !["people", "town", "factory", "machine", "population", "company"].contains(word) } ?? said[said.count - 1]
            let isAbout = matched.contains { Self.alike($0, predicate) } || matched.contains { word in
                // (Or the verb before it: "SCORES a penalty".)
                guard let place = said.firstIndex(where: { Self.alike($0, word) }) else { return false }
                return place == said.count - 1 || (place > 0 && place >= said.count - 3)
            } || (matched.count == 1 && said.count <= 2)
            return isAbout ? !turned : nil
        }
    }

    // MARK: Normal

    static let above = #"(?:taller|heavier|longer|more|greater|larger|bigger|higher|older|later|over|above|exceeds?|exceeding|in excess|at least|no less|not less|warmer|hotter|slower time|weighs over)"#
    static let under = #"(?:shorter|lighter|less|fewer|smaller|lower|younger|under|below|earlier|at most|no more|not more|cooler|colder|up to)"#

    private static func normal(_ original: StatsText, _ input: String) -> Problem? {
        guard original.has(#"\bnormal(?:ly)? (?:distribut\w+|with)\b|\bfollows? a normal\b|\bnormal model\b"#),
              !original.has(#"\b(?:hypothes\w*|significance|test (?:at|whether|the)|claims?|samples|approximat\w*|binomial|both|two (?:men|women|people|bags|items)|given that|independent\w*|conditional|estimate|confidence|respectively|quartiles?|interquartile|total|combined|altogether|together|sum of|difference between|heavier than the|taller than the|(?:exactly|at least) (?:one|two|three|\d+) of|~)\b"#),
              // (Several are chosen, and it's how many of them that counts: that takes two steps.)
              !original.has(#"\b(?:exactly|precisely|only|just|at least|at most|more than|fewer than|no more than|no fewer than) (?:one|two|three|four|five|six|seven|eight|nine|ten)\b|\bexactly \d|\b(?:at least|at most|more than|fewer than|only|just) \d+ (?:of|are|is|have|has|weighs?|lasts?|takes?|scores?|contains?|live|run)\b|\b(?:two|three|four|five|six|seven|eight|nine|ten|\d+) (?:[a-z]+ ){1,2}(?:are|were) (?:[a-z]+ )?(?:chosen|selected|picked)\b"#) || original.has(#"\b(?:sample mean|mean of the|(?:their|the) mean)\b"#) else { return nil }
        var text = original
        // A unit the numbers are in: one for all of them.
        let unitPattern = #"(?<=\d) ?(cm|mm|km|kg|mg|ml|cl|litres?|hours?|minutes?|mins?|seconds?|years?|days?|marks?|points?|grams?|kilograms?|metres?|centimetres?|miles?|volts?|amps?|°C|g|m|s|l|h|°)(?![\w^/])"#
        var units: Set<String> = []
        if let regex = Patterns.expression(pattern: unitPattern) {
            for match in regex.matches(in: text.rest, range: NSRange(text.rest.startIndex..., in: text.rest)).reversed() {
                guard let whole = Range(match.range, in: text.rest), let name = Range(match.range(at: 1), in: text.rest) else { continue }
                var unit = String(text.rest[name])
                for (long, short) in [("grams", "g"), ("gram", "g"), ("kilograms", "kg"), ("kilogram", "kg"), ("metres", "m"), ("metre", "m"), ("centimetres", "cm"), ("centimetre", "cm"), ("minute", "minutes"), ("mins", "minutes"), ("min", "minutes"), ("hour", "hours"), ("h", "hours"), ("second", "seconds"), ("s", "seconds"), ("year", "years"), ("day", "days"), ("mark", "marks"), ("point", "points"), ("litre", "litres"), ("l", "litres")] where unit == long { unit = short; break }
                units.insert(unit)
                text.rest.replaceSubrange(whole, with: "")
            }
        }
        text.rest = text.rest.replacingOccurrences(of: #"£(?=\d)"#, with: "", options: .regularExpression)
        guard units.count <= 1 else { return nil }
        let unit = units.first
        let N = #"((?<![\d.])-?\d+(?:\.\d+)?)"#
        guard var ask = text.ask() else { return nil }
        // The mean and the spread.
        var m0: Expr?, s0: Expr?, variance: Expr?, facts = 0
        for part in 0..<2 {
            var one = part == 0 ? text : ask
            if m0 == nil, let m = one.take(#"\b(?:a |the |an? unknown )?mean(?: (?:height|weight|mass|length|time|score|mark|lifetime|life|volume|temperature|diameter|speed|age|value|of the [a-z]+|[a-z]+))?(?:,? μ)? ?(?:of|is|=|equal to|:)? ?\#(N)"#) { m0 = PaperText.value(m[1]); facts += 1 }
            if s0 == nil, let m = one.take(#"\b(?:a |the )?standard deviation(?:,? σ)? ?(?:of|is|=|equal to|:)? ?\#(N)"#) { s0 = PaperText.value(m[1]); variance = s0.map { Paper.worked($0 * $0) }; facts += 1 }
            if s0 == nil, let m = one.take(#"\b(?:a |the )?variance(?:,? σ\^2)? ?(?:of|is|=|equal to|:)? ?\#(N)(?: ?(?:cm|g|kg|m|mm|km|ml|l|s|N|min(?:ute)?s?|hours?|days?|years?|°C)?\^2)?"#) { variance = PaperText.value(m[1]); s0 = variance.map { Paper.worked($0.squareRoot()) }; facts += 1 }
            if part == 0 { text = one } else { ask = one }
        }
        text.drop(#"\b(?:a |an unknown |the )?mean(?: of)? μ\b|\b(?:a |the )?standard deviation(?: of)? σ\b|\bvariance σ\^2"#)
        func answer(_ name: String, _ value: Double, unit: String?, _ steps: [Step]) -> Problem? { Chances.answer(name, value, unit: unit, steps, text: input) }
        guard let mean = m0, let one = s0, Paper.size(one) > 0 else { return unknown(text, ask, m0, s0, unit, input) }
        // The mean of a sample of n varies less: σ ÷ √n.
        var sd = one, lead: [Step] = []
        if original.has(#"\bsample\b"#) {
            guard let m = text.take(#"\b(?:a |the )?(?:random )?sample of (?:size )?(\d+)\b"#) ?? ask.take(#"\b(?:a |the )?(?:random )?sample of (?:size )?(\d+)\b"#), let n = Int(m[1]), n > 1, ask.take(#"\b(?:(?:the |their |its )?sample mean|(?:the |their |its )?mean (?:\w+ )?(?:of|for|in) (?:the |this |these )?(?:sample|¦|\w+)|(?:the |their |its )?mean(?: \w+)?(?= is| will| exceeds| lies))"#) != nil else { return nil }
            sd = Paper.worked(one / Expr.integer(n).squareRoot())
            lead = [Step("Find the sample mean's standard deviation", "It's σ ÷ √n for a sample of n.", [MathLine(.multiply([Paper.shown(one), .power(Expr.integer(n).squareRoot(), .minusOne)]), Engine.presentNumber(sd, decimals: true).0, relation: sd.number == nil ? "≈" : "=")])]
            guard !original.has(#"\b(?:how many|percentage|top|exceeded by)\b"#), !text.paper.hasNumbersLeft, ask.take(#"\b(?:the )?probability(?: that| of)?"#) != nil, let range = Span(&ask, mean, sd) else { return nil }
            ask.drop(#"\b(?:of|for|in|the|this|these|sample|is|will|be|are|from|taken)\b"#)
            guard !ask.paper.hasNumbersLeft, !ask.isLeft(#"\b(?:not|both|all|none|each|two|three|either|neither|or|given|twice|half|double|times)\b|[%=<>≤≥]"#), let event = Chances.Event(range.written.replacingOccurrences(of: "X", with: "Xbar"), of: "X"), let found = Chances.area(event, mean: mean, sd: sd, "X") else { return nil }
            return answer("P(\(event.name))", found.value, unit: nil, lead + range.steps + found.steps)
        }
        var crowd: Expr?
        // Something said about how many of them there are.
        for part in 0..<2 where ask.isLeft(#"^ ?(?:many|\d|¦)|\bhow many\b|\b(?:the )?(?:expected )?number of\b|\bestimate\b"#) || original.has(#"\bhow many\b|\bestimate the number\b"#) {
            var one = part == 0 ? text : ask
            if crowd == nil, let m = one.take(#"\b(?:of|out of|from|in|there are|has|have|contains?|are|a (?:group|batch|population|school|sample) of|makes?|produces?)(?: a(?: group| batch)? of| the| these)? (\d+) (?=[a-z])"#) { crowd = PaperText.value(m[1]) }
            if part == 0 { text = one } else { ask = one }
        }
        // A value for a chance: "the top 10%", "exceeded by 5% of", "the lowest mark needed".
        if let inverse = inverse(&text, &ask, mean, sd) {
            guard crowd == nil, let z = Chances.z(for: inverse.area) else { return nil }
            let value = Paper.size(mean) + z * Paper.size(sd)
            return answer("value", value, unit: unit, inverse.steps + [Step("Find its z-value", "The z with \(Format.text(Chances.rough(inverse.area))) to its left.", [Chances.line("z", z)]),
                                                                        Step("Change it back", "x = μ + zσ.", [MathLine(parts: [.symbol("x"), .add([Paper.shown(mean), .multiply([Chances.rough(z), Paper.shown(sd)])]), .number(.real(value))], relation: "≈")])])
        }
        // Plain words may be left in the story; no numbers.
        guard !text.paper.hasNumbersLeft, !text.isLeft(#"\bprobability|%|=|[<>≤≥]"#) else { return nil }
        // A chance, a percentage or a number of them.
        let isShare = ask.take(#"\b(?:the )?(?:percentage|proportion|fraction)(?: of)?"#), isPercentage = isShare?[0].lowercased().contains("percentage") ?? original.has(#"\bas a percentage\b"#)
        let isNumber = crowd != nil && ask.take(#"\b(?:how )?many\b|\b(?:the )?(?:expected )?number of\b"#) != nil
        guard isShare != nil || isNumber || ask.take(#"\b(?:the )?probability(?: that| of)?"#) != nil, (crowd != nil) == isNumber else { return nil }
        guard let range = Span(&ask, mean, sd) else { return nil }
        ask.drop(#"\b(?:would|you|expect|chosen|randomly|selected|picked|random|at|than|them|these|those|who|whose|do|does|can|should|will|there|he|she|they|his|her|their|one)\b"#)
        // ("On a given day" is just one of them.)
        ask.drop(#"\b(?:on|in) (?:a|an|any)(?: given| particular| certain| random| randomly chosen| randomly selected| ¦)* (?:day|night|week|month|year|occasion|morning|evening)\b|\b(?:a|any) (?:given|particular) (?=[a-z])"#)
        guard !ask.paper.hasNumbersLeft, !ask.isLeft(#"\b(?:not|both|all|none|each|two|three|either|neither|or|given|twice|half|double|times)\b|[%=<>≤≥]"#) else { return nil }
        guard let event = Chances.Event(range.written, of: "X"), let found = Chances.area(event, mean: mean, sd: sd, "X") else { return nil }
        var steps = [Step("Write it with X", "X ~ N(\(Paper.text(mean)), \(Paper.text(sd))²).", [MathLine(.symbol("P(\(event.name))"))])] + range.steps + found.steps
        if let crowd {
            let many = found.value * Paper.size(crowd)
            steps.append(Step("Multiply by how many there are", "Expect that share of them.", [MathLine(parts: [.multiply([Chances.rough(found.value), Paper.shown(crowd)]), Chances.rough(many)], relation: "≈")]))
            return Paper.told("number", .integer(Int(many.rounded())), unit: nil, decimals: true, note: "It's \(Format.text(Chances.rough(many))) before rounding to a whole number.", steps, text: input)
        }
        if isPercentage {
            steps.append(Step("Write it as a percentage", "Multiply by 100.", [MathLine(parts: [.symbol("P(\(event.name))"), Chances.rough(found.value * 100)], relation: "≈", suffix: "%")]))
            return answer("percentage", found.value * 100, unit: "%", steps)
        }
        return answer("P(\(event.name))", found.value, unit: nil, steps)
    }

    /// "Mean 120 g and standard deviation σ. 10% of apples weigh more than 135 g. Find σ." One share for one unknown, two for both.
    private static func unknown(_ story: StatsText, _ question: StatsText, _ mean: Expr?, _ sd: Expr?, _ unit: String?, _ input: String) -> Problem? {
        var text = story, ask = question
        guard mean == nil || sd == nil, !text.has(#"\bsample\b"#) else { return nil }
        let N = #"((?<![\d.])-?\d+(?:\.\d+)?)(?!\d|\.\d| ?%)"#, than = #"(?: than| of| in length| in weight| in height)?"#
        var shares: [(x: Expr, below: Double)] = []
        func add(_ x: String, _ share: Double?, isAbove: Bool) -> Bool {
            guard let x = PaperText.value(x), let share, share > 0, share < 1 else { return false }
            shares.append((x, isAbove ? 1 - share : share))
            return true
        }
        for _ in 0..<2 {
            if let m = text.take(#"\b(\d+(?:\.\d+)?) ?% (?:of |are |have |weigh |last |take )[^.;¦%\d]{0,60}?\b(?:(\#(above))|(\#(under)))\#(than) \#(N)"#) { guard add(m[4], Double(m[1]).map { $0 / 100 }, isAbove: !m[2].isEmpty) else { return nil } }
            else if let m = text.take(#"\b(?:the )?probability (?:that|of) [^.;¦%\d]{0,70}?\b(?:(\#(above))|(\#(under)))\#(than) \#(N) (?:is|=) ?(0?\.\d+)"#) { guard add(m[3], Double(m[4].hasPrefix(".") ? "0" + m[4] : m[4]), isAbove: !m[1].isEmpty) else { return nil } }
        }
        text.drop(#"(?<![A-Za-z])[μσ](?:\^2)?(?![A-Za-z])|\b(?:mean|standard deviation|variance|unknown)\b"#)
        guard !shares.isEmpty, !text.paper.hasNumbersLeft, !text.isLeft(#"[%=<>≤≥]|\b(?:probability|quartile|median)\b"#) else { return nil }
        let wantsMean = ask.take(#"\b(?:the )?(?:values? of )?(?:the )?(?:mean|μ)(?![A-Za-z])(?: (?:height|weight|mass|length|time|score|mark|lifetime|volume))?(?:,? μ)?|μ"#) != nil, wantsVariance = ask.take(#"\b(?:the )?variance\b|σ\^2"#) != nil, wantsDeviation = ask.take(#"\b(?:the )?standard deviation(?:,? σ)?|σ"#) != nil
        guard wantsMean || wantsVariance || wantsDeviation, !ask.paper.hasNumbersLeft, !ask.isLeft(#"[%=<>≤≥]|\b(?:probability|percentage|proportion|how many)\b"#), !(wantsVariance && wantsDeviation) else { return nil }
        guard let first = shares.first, let z1 = Chances.z(for: first.below) else { return nil }
        let look = Step("Find its z-value", "The z with \(Format.text(Chances.rough(first.below))) of the area to its left.", [Chances.line("z", z1)])
        if shares.count == 1 {
            if let sd, mean == nil, wantsMean, !wantsVariance, !wantsDeviation {
                let value = Paper.size(first.x) - z1 * Paper.size(sd)
                return Chances.answer("mean", value, unit: unit, [look, Step("Use z = (x − μ) ÷ σ", "Put in what you know, then solve it for μ.", [MathLine(.multiply([.add([Paper.shown(first.x), .multiply([.minusOne, .symbol("μ")])]), .power(Paper.shown(sd), .minusOne)]), Chances.rough(z1)), Chances.line("μ", value)])], text: input)
            }
            guard let mean, sd == nil, !wantsMean else { return nil }
            let value = (Paper.size(first.x) - Paper.size(mean)) / z1
            // (More than half can't be above something over the mean.)
            guard value > 0, value.isFinite else { return nil }
            var steps = [look, Step("Use z = (x − μ) ÷ σ", "Put in what you know, then solve it for σ.", [MathLine(.multiply([.add([Paper.shown(first.x), .multiply([.minusOne, Paper.shown(mean)])]), .power(.symbol("σ"), .minusOne)]), Chances.rough(z1)), Chances.line("σ", value)])]
            if wantsVariance { steps.append(Step("Square it", "The variance is the standard deviation squared.", [Chances.line("σ²", value * value)])); return Chances.answer("variance", value * value, steps, text: input) }
            return Chances.answer("standard deviation", value, unit: unit, steps, text: input)
        }
        guard shares.count == 2, mean == nil, sd == nil, let z2 = Chances.z(for: shares[1].below), abs(z1 - z2) > 1e-9 else { return nil }
        return Chances.both(first.x, z1, shares[1].x, z2, [], wanted: (wantsMean ? ["μ"] : []) + (wantsDeviation ? ["σ"] : []) + (wantsVariance ? ["σ^2"] : []), unit: unit, input)
    }

    /// "taller than 190", "between 85 and 115", "within 5 of the mean".
    private struct Span {
        var written: String, steps: [Step] = []

        init?(_ ask: inout StatsText, _ mean: Expr, _ sd: Expr) {
            let N = #"(-?\d+(?:\.\d+)?)"#
            let words = #"(?: than| of| in length| in weight| in height)?(?: or equal to)?"#
            if let m = ask.take(#"\bbetween \#(N) and \#(N)"#) ?? ask.take(#"\bfrom \#(N) to \#(N)"#) ?? ask.take(#"\b(?:more|greater|longer|taller|heavier) than \#(N) (?:but|and) (?:less|shorter|lighter|fewer) than \#(N)"#) {
                guard let a = Double(m[1]), let b = Double(m[2]), a < b else { return nil }
                written = "\(m[1]) < X < \(m[2])"
            } else if let m = ask.take(#"\bwithin \#(N) of (?:the|its|their) mean\b"#) ?? ask.take(#"\bwithin (\d+|one|two|three) standard deviations? of (?:the|its|their) mean\b"#) {
                guard let amount = PaperText.value(["one": "1", "two": "2", "three": "3"][m[1]] ?? m[1]) else { return nil }
                let width = m[0].contains("deviation") ? Paper.worked(amount * sd) : amount
                let low = Paper.worked(mean - width), high = Paper.worked(mean + width)
                guard let a = low.number?.rational, let b = high.number?.rational else { return nil }
                written = "\(PaperText.written(a)) < X < \(PaperText.written(b))"
                steps = [Step("Find the two ends", "\(Paper.text(width)) either side of the mean.", [MathLine(.add([Paper.shown(mean), .multiply([.minusOne, Paper.shown(width)])]), Paper.shown(low)), MathLine(.add([Paper.shown(mean), Paper.shown(width)]), Paper.shown(high))])]
            } else if let m = ask.take(#"\b\#(ChanceStories.above)\#(words) \#(N)"#) ?? ask.take(#"\b\#(N) or (?:more|above|over|longer|taller|heavier)\b"#) {
                written = "X > \(m[1])"
            } else if let m = ask.take(#"\b\#(ChanceStories.under)\#(words) \#(N)"#) ?? ask.take(#"\b\#(N) or (?:less|below|under|fewer|shorter|lighter)\b"#) {
                written = "X < \(m[1])"
            } else { return nil }
        }
    }

    /// The area to the left of the value that's asked for.
    private static func inverse(_ text: inout StatsText, _ ask: inout StatsText, _ mean: Expr, _ sd: Expr) -> (area: Double, steps: [Step])? {
        let P = #"(\d+(?:\.\d+)?) ?%"#
        var found: (Double, Bool)?
        for part in 0..<2 where found == nil {
            var one = part == 0 ? text : ask
            if let m = one.take(#"\b(?:the )?(?:top|tallest|heaviest|longest|highest|largest|biggest|oldest|best|upper|fastest) \#(P)(?: of)?"#) ?? one.take(#"\b(?:exceeded by|is exceeded by) (?:only |just )?\#(P)(?: of)?"#) ?? one.take(#"\b\#(P) of (?:the )?[a-z ]{2,40}? (?:are|is|have|weigh|last|take|score|get|exceed)(?: a \w+)? (?:\#(above) than|above|over|more than|at least|longer than)(?: this| that)?(?! ?-?\d)"#) {
                found = Double(m[1]).map { ($0, true) }
            } else if let m = one.take(#"\b(?:the )?(?:bottom|shortest|lightest|lowest|smallest|youngest|worst|lower|slowest) \#(P)(?: of)?"#) ?? one.take(#"\b\#(P) of (?:the )?[a-z ]{2,40}? (?:are|is|have|weigh|last|take|score|get)(?: a \w+)? (?:\#(under) than|below|under|less than|at most|shorter than)(?: this| that)?(?! ?-?\d)"#) {
                found = Double(m[1]).map { ($0, false) }
            }
            if part == 0 { text = one } else { ask = one }
        }
        guard let (size, isTop) = found, size > 0, size < 100,
              // The value itself has to be what's asked for: the mark needed, the height exceeded.
              ask.take(#"\b(?:the )?(?:minimum|lowest|least|smallest|maximum|greatest|highest|longest|shortest)?(?: possible)? ?(?:mark|score|height|weight|mass|length|time|value|lifetime|age|temperature|volume|speed)s?\b(?: \w+){0,12}"#) != nil,
              !ask.paper.hasNumbersLeft, !text.paper.hasNumbersLeft else { return nil }
        let left = isTop ? 100 - size : size
        return (left / 100, [Step("Find the area to its left", isTop ? "The top \(Format.decimal(size))% leaves \(Format.decimal(left))% below it." : "\(Format.decimal(size))% are below it.", [MathLine(.symbol("P(X < x)"), .number(.real(left / 100)))]).hinted(nil, isTop ? "The top \(Format.decimal(size))% are above it. What share does that leave below?" : "The bottom \(Format.decimal(size))% are below it. Write that as a decimal.")])
    }
}
