import Foundation

/// The same question in the words the readers know best. Each change keeps what's meant: "He eats two sweets chosen at random" is two taken at random, "7 do not work" is
/// 7 broken and the rest working, "twice as many blue as green" is a ratio. Only tried where the question as it's written wasn't understood.
enum Reworded {
    static func plain(_ input: String) -> (text: String, steps: [Step])? {
        var text = Words.numbered(Words.grouped(input)), steps: [Step] = []
        func swap(_ pattern: String, _ with: String) { text = text.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive]) }
        let before = text
        swap(#"(?<=chosen at random|picked at random|selected at random) (?:to|for) (?!the probability)[^.,?\d]+(?=[.,]|$)"#, "")
        swap(#"\b(?:eats|uses|wins|sells|gives away) (\d+|an?|one)( of the)? ([a-z]+) (?:chosen |picked |taken )?at random"#, "takes $1$2 $3 at random")
        swap(#"\b(people|passengers|members|children|students|adults|guests|men|women|boys|girls) (?:at|on|in) (?:a|an|the) (?:party|bus|coach|train|plane|choir|club|gym|cinema|concert|meeting|wedding|trip|tour|ship|boat|theatre|camp|village|office|queue|hall)\b"#, "$1 in a room")
        swap(#"\bwithout looking\b"#, "at random"); swap(#"^both (?:of them )?are (?=(?:spun|rolled|thrown|flipped)\b)|(?<=\. )both (?:of them )?are (?=(?:spun|rolled|thrown|flipped)\b)"#, "They are ")
        // "A spinner lands on red with probability 0.4, blue with probability 0.35 and green otherwise"
        if let m = Words.groups("^(.*?)\\b((?:the|an?) (?:[a-z]+ )?spinner) (?:can )?lands? on ((?:[a-z0-9]+ with (?:a )?probability (?:of )?\\d[\\d./]*(?:,? and |, ))+)([a-z0-9]+) otherwise\\b", in: text) {
            let known = Words.every(#"([a-z0-9]+) with (?:a )?probability (?:of )?(\d[\d./]*\d)"#, in: m[3])
            text = text.replacingOccurrences(of: m[0], with: m[1] + m[2] + " can land on \(known.map { $0[1] }.joined(separator: ", ")) or \(m[4]). " + known.map { "The probability of \($0[1]) is \($0[2])" }.joined(separator: ". "))
        }
        // "Ella and Finn each roll a fair dice": two dice, or one of them twice.
        if let m = Words.groups(#"\b([A-Z][a-z]+) and ([A-Z][a-z]+) each (?:roll|throw)s? an? ((?:fair |ordinary |normal |six-sided |6-sided )*)dice\b(?: once)?|\b([A-Z][a-z]+) (?:rolls|throws) a ((?:fair |ordinary |normal |six-sided |6-sided )*)dice(?:,? and|\.) ([A-Z][a-z]+) (?:rolls|throws) a \5dice\b"#, in: text, exact: true), text.contains("dice") {
            let one = m[1] + m[4], two = m[2] + m[6]
            text = text.replacingOccurrences(of: m[0], with: "A \(m[3] + m[5])dice is rolled twice")
            for (name, place) in [(one, "first"), (two, "second")] { text = text.replacingOccurrences(of: "\\b\(name)(?:'s|’s)(?: (?:score|number|dice))?(?= |\\?|\\.|$)", with: "the \(place) score", options: .regularExpression) }
            // (Somebody named on their own, "Ella rolls a higher number than Finn", isn't put another way here.)
            guard !Words.has("\\b(?:\(one)|\(two))\\b", text) else { return nil }
        }
        swap(#"^There are 52 cards in (?:a|the|an ordinary) pack\. (?:One|An?) (?:card )?(?:of (?:them|the cards) )?is (taken|picked|chosen|selected|drawn) at random\."#, "A card is $1 at random from a pack of 52 cards.")
        // "In a sample of 40 plants the mean height was 12 cm"
        swap(#"\bIn a (?:random )?sample of (\d+) ([a-z]+),? the mean ([a-z]+) (?:is|was) "#, "The mean $3 of $1 $2 is ")
        // "Lena takes a sample of 50 light bulbs and finds that 3 are faulty"
        swap(#"(?<=^|\. )(?:[A-Z][a-z]+|he|she|they|a [a-z]+|the [a-z]+) (?:takes|took|tests|tested|checks|checked|inspects|inspected|looks at) (?:a (?:random )?sample of )?(\d+) ([a-z]+(?: [a-z]+)?)(?: from the [a-z]+)?(?:,? and|\. (?:He|She|They)) (?:finds|found) (?:that )?(\d+)(?: of them| of these| of the [a-z]+)? (?:are|were|to be) (?=[a-z]+\.)"#, "In a sample of $1 $2, $3 are ")
        // A thing with two words to its name is known by the last: "light bulbs".
        if let m = Words.groups(#"\bsample of \d+ ([a-z]+) ([a-z]+), \d+ are "#, in: text), Words.stem(m[2]) != m[2].lowercased() { swap("\\b\(m[1]) (?=\(m[2])\\b)", "") }
        swap(#",? (?:writes down|notes|records|looks at) (?:its|the) (?:type|colour|number|letter|flavour|value)(?: of the [a-z]+)?(?:,? and|,) (?:then )?(puts it back|replaces it|returns it to the [a-z]+)\b"#, " and puts it back")
        // "The probability that a fair coin lands on heads", with nothing said of throwing it.
        if let m = Words.groups(#"^((?:Write down|Work out|Find|What is|State) the probability )that an? ((?:fair|ordinary|normal) (?:six-sided |6-sided )?(?:coin|dice)) (?:lands|landing|shows) (?:on )?(.+)$"#, in: text) { text = "A \(m[2]) is thrown once. \(m[1])that it lands on \(m[3])" }
        // "3 times as many black pens as red pens" is 3 to 1, where those are the only two.
        if let m = Words.groups(#"^(?:A|The|In a|There are) ?(?:(bag|box|jar|tin|drawer) (?:contains|has|holds) )(?:only )?(twice|\d+ times) as many ([a-z]+) ([a-z]+) as ([a-z]+) \4\. "#, in: text), let times = m[2].lowercased() == "twice" ? 2 : Int(m[2].split(separator: " ")[0]), times > 1, !Words.has(#"\b(?:rest|others?|added|more|twice)\b"#, String(text.dropFirst(m[0].count))) {
            text = text.replacingOccurrences(of: m[0], with: "The ratio of \(m[3]) \(m[4]) to \(m[5]) \(m[4]) in a \(m[1]) is \(times) : 1. ")
            steps.append(Step("Write it as a ratio", "\(times) \(m[3]) for every 1 \(m[5])."))
        }
        // Boys are the ones who aren't girls, where that's all that's told.
        for (one, other) in [("girl", "boy"), ("boy", "girl")] where Words.every("\\b\(other)s?\\b", in: text).count == 1 && Words.has("\\bprobability (?:of (?:picking|choosing|selecting) an? \(one)|that (?:it is |the [a-z]+ is )?an? \(one))\\b", text) { swap("\\bhow many \(other)s are (?:there|in the class)(?: in the [a-z]+)?(?=\\?|$)", "How many students are not \(one)s") }
        // How many the graph is of isn't needed for its quartiles.
        swap(#"^(?:The )?[A-Za-z ]+ of \d+ [a-z]+ (?:is|are) shown (?:in|on|by) an? (?:cumulative frequency (?:graph|diagram|curve)|box plot)\. (?=The lower quartile|The median|The upper quartile)"#, "")
        swap(#"^A (?:cumulative frequency (?:graph|diagram|curve)|box plot) (?:is drawn|shows [^.\d]*(?:\d+ [a-z]+)?)\. (?=The lower quartile|The median|The upper quartile)"#, "")
        // What the test was out of says nothing about the marks.
        swap(#"\b(sat|took|did|take|sit) (an?|the) ([a-z]+ )?(test|exam|quiz) (?:which |that )?(?:was |is )?(?:marked )?out of \d+(?=\.)"#, "$1 $2 $4")
        // "A red counter is taken out and not replaced. Another counter is taken at random": it's as if there were one red fewer to start with.
        if let m = Words.groups(#"\. (?:An? |One |[A-Z][a-z]+ takes an? )([a-z]+) ([a-z]+)(?: is (?:taken|removed))?(?: out)?(?: (?:of|from) the [a-z]+)?(?: (?:and (?:is )?|and does |but )?not (?:replaced|put back|replace it|put it back)|\. It is not (?:replaced|put back))\. (?:Another|A second|A) ([a-z]+) is (?:then |now )?(?:taken|picked|chosen)"#, in: text), Words.stem(m[2]) == Words.stem(m[3]), !["first", "second", "third", "single", "random"].contains(m[1].lowercased()),
           let some = Words.groups("\\b(\\d+) \(m[1])\\b", in: text), let n = Int(some[1]), n >= 2, Words.every("\\b\(m[1])\\b", in: String(text[..<(text.range(of: m[0])?.lowerBound ?? text.startIndex)])).count == 1 {
            text = text.replacingOccurrences(of: m[0], with: ". A \(m[3]) is taken").replacingOccurrences(of: some[0], with: "\(n - 1) \(m[1])")
            steps.append(Step("Take away the one that's gone", "That leaves \(n - 1) \(m[1])."))
        }
        if let listed = written(text) { text = listed.0; steps.append(listed.1) }
        // "There are n counters in a bag. 4 are red": n is how many there are.
        if let m = Words.groups(#"\bthere are ([a-z]) ([a-z]+) in (?:a|the) (bag|box|jar)\. (?:there are )?(\d+)(?: of (?:them|the [a-z]+))? (?:are )?([a-z]+)(?: [a-z]+)?\. "#, in: text), !text.contains("both"), let ask = Words.groups("\\b(?:work out|find|calculate) (?:the value of )?\(m[1])[.?]?$", in: text) {
            text = text.replacingOccurrences(of: m[0], with: "There are \(m[4]) \(m[5]) \(m[2]) in a \(m[3]). ").replacingOccurrences(of: ask[0], with: "Work out the total number of \(m[2]) in the \(m[3]).")
        } else if let m = Words.groups(#"\bthere are (\d+) ([a-z]+) ([a-z]+) in a (bag|box|jar) of ([a-z]) [a-z]+\. "#, in: text), !text.contains("both"), let ask = Words.groups("\\b(?:work out|find|calculate) (?:the value of )?\(m[5])[.?]?$", in: text) {
            text = text.replacingOccurrences(of: m[0], with: "There are \(m[1]) \(m[2]) \(m[3]) in a \(m[4]). ").replacingOccurrences(of: ask[0], with: "Work out the total number of \(m[3]) in the \(m[4]).")
        }
        // Cards with numbers on them are numbers.
        if Words.has(#"\b(?:mean|average)\b"#, text), Words.has(#"\bcards with a number on (?:each|them)\b|\bnumber cards\b"#, text) {
            swap(#"\b(\d+) (?:number )?cards(?: with a number on (?:each|them)(?: card| one)?)?"#, "$1 numbers"); swap(#"\b(\d+) of the cards (?:show|have|are)(?: the numbers)?\b"#, "$1 of the numbers are")
            swap(#"\bnumber on the (?:other|last|missing|fifth|fourth|third|sixth) card\b"#, "other number"); swap(#"\bmean of the cards\b"#, "mean")
        }
        // Pens that work and pens that don't.
        if Words.has(#"\b\d+(?: of (?:them|the [a-z]+))? (?:do not|don't) work\b"#, text) {
            swap(#"\b(\d+)(?: of (?:them|the [a-z]+))? (?:do not|don't) work\b"#, "$1 are broken. The rest are working"); swap(#"\b(?:do not|don't|does not|doesn't) work\b"#, "are broken"); swap(#"\bneither (?:of them |pen |bulb |battery )?works?\b"#, "both are broken")
            swap(#"\bboth (?:of them |[a-z]+ )?work\b"#, "both are working"); swap(#"\bat least (?:one|1) (?:of them |[a-z]+ )?works\b"#, "at least one is working")
        }
        // "The probability of blue = the probability of green"
        swap(#"\bP ?\(([a-z]+)\) ?= ?P ?\(([a-z]+)\)"#, "the probability of $1 is the same as the probability of $2")
        swap(#",? and (?=the probability of [a-z]+ is the same as the probability of [a-z]+(?:\.|$))"#, ". ")
        // The height of a histogram's bar is its frequency density.
        if Words.has(#"\bhistogram\b"#, text) {
            swap(#"\b(?:has|with|is drawn with) (?:a )?height (?:of )?(?=\d)"#, "has frequency density of ")
            swap(#"\bhow many (?:[a-z]+ )?(?:are|were|is) (?:there )?in (?:this|the) (?:class(?: interval)?|group)\b"#, "Work out the frequency")
        }
        // What a code has to keep to, said first.
        if let m = Words.groups(#"[,?.]? (?:if |when )?((?:no digits?|the digits|digits|each digit) (?:(?! if | when )[^.?])*(?:repeated|once))[.?]*$"#, in: text), Words.has(#"\bhow many\b"#, String(text.dropLast(m[0].count))) { text = m[1] + ". " + text.dropLast(m[0].count) + "?" }
        // "In a box of 20 pens, 7 are broken"
        swap(#"\bin a (box|bag|packet|crate|class|group) of (\d+) ([a-z]+), (?=\d+ (?:of (?:them|the [a-z]+) )?(?:are|do|have)\b)"#, "There are $2 $3 in a $1. ")
        if let ratio = related(text) { text = ratio.0; steps.append(ratio.1) } else if let shared = remainder(text) { text = shared.0; steps.append(shared.1) }
        return text == before ? nil : (text, steps)
    }

    /// "The mean of the first five prime numbers", "the median of the factors of 12": the numbers themselves in place of what they're called.
    private static func written(_ given: String) -> (String, Step)? {
        guard let m = Words.groups(#"\b(?:mean|median|range|average|interquartile range) of (?:all )?(?:the )?((?:first (\d+) (prime|square|cube|even|odd|triangular)(?: numbers)?)|(?:first (\d+) (?:positive )?multiples of (\d+))|(?:(?:positive )?factors of (\d+))|(?:(prime|square|cube|even|odd) numbers (?:between (\d+) and (\d+)|less than (\d+))))[.?]?$"#, in: given) else { return nil }
        func holds(_ kind: String, _ n: Int) -> Bool {
            switch kind.lowercased() {
            case "prime": return n > 1 && !(2..<max(2, n)).contains { $0 * $0 <= n && n % $0 == 0 }
            case "square": let r = Int(Double(n).squareRoot().rounded()); return n > 0 && r * r == n
            case "cube": let r = Int(cbrt(Double(n)).rounded()); return n > 0 && r * r * r == n
            case "even": return n > 0 && n % 2 == 0
            case "odd": return n % 2 == 1
            case "triangular": let r = Int((2 * Double(n)).squareRoot()); return n > 0 && r * (r + 1) == 2 * n
            default: return false
            }
        }
        var numbers: [Int] = []
        if let n = Int(m[2]), (2...12).contains(n) { var at = 1; while numbers.count < n, at < 5000 { if holds(m[3], at) { numbers.append(at) }; at += 1 } }
        else if let n = Int(m[4]), let k = Int(m[5]), (2...12).contains(n), k > 0 { numbers = (1...n).map { $0 * k } }
        else if let n = Int(m[6]), (2...1000).contains(n) { numbers = (1...n).filter { n % $0 == 0 } }
        else if let low = Int(m[8]), let high = Int(m[9]), low < high, high <= 200 {
            // (Whether the ends count isn't said, so it can't matter.)
            guard !holds(m[7], low), !holds(m[7], high) else { return nil }
            numbers = (low...high).filter { holds(m[7], $0) }
        } else if let high = Int(m[10]), high <= 200 { numbers = (1..<high).filter { holds(m[7], $0) } }
        guard (2...20).contains(numbers.count) else { return nil }
        let list = numbers.map(String.init).joined(separator: ", ")
        return (given.replacingOccurrences(of: m[1], with: list).replacingOccurrences(of: "of the \(list)", with: "of \(list)").replacingOccurrences(of: "of all \(list)", with: "of \(list)"), Step("Write the numbers out", "They're \(list)."))
    }

    /// "A bag contains blue, green and red counters. There are twice as many blue as green. There are 3 times as many red as blue."
    private static func related(_ given: String) -> (String, Step)? {
        guard let names = Words.groups(#"\b(?:contains|has|there are)(?: only)? ((?:[a-z]+, )*[a-z]+ and [a-z]+) ([a-z]+)\b"#, in: given) else { return nil }
        let kinds = names[1].replacingOccurrences(of: " and ", with: ", ").components(separatedBy: ", ")
        guard (2...4).contains(kinds.count), Set(kinds).count == kinds.count else { return nil }
        var text = given, links: [(String, String, Int)] = []
        let more = #"\b(?:there are |and |it has |with )?(twice|(\d+) times) as many ([a-z]+)(?: [a-z]+)? as (?:there are )?([a-z]+)(?: \#(names[2]))?(?:,|(?= and)|\.)?"#
        for m in Words.every(more, in: given) {
            guard let times = m[1].lowercased() == "twice" ? 2 : Int(m[2]), times >= 1, kinds.contains(m[3]), kinds.contains(m[4]), m[3] != m[4] else { return nil }
            links.append((m[3], m[4], times)); text = text.replacingOccurrences(of: m[0], with: "")
        }
        guard links.count == kinds.count - 1 else { return nil }
        var sizes: [String: Rational] = [links[0].1: Rational(1)]
        for _ in links { for (many, few, times) in links {
            if let one = sizes[few], sizes[many] == nil { sizes[many] = one * Rational(times) } else if let one = sizes[many], sizes[few] == nil { sizes[few] = one / Rational(times) }
        } }
        guard sizes.count == kinds.count else { return nil }
        let bottom = sizes.values.reduce(1) { $0 * $1.denominator }
        var parts = kinds.compactMap { sizes[$0].flatMap { $0 * Rational(bottom) }?.numerator }
        guard parts.count == kinds.count, parts.allSatisfy({ $0 > 0 && $0 < 10_000 }) else { return nil }
        while let shared = (2...max(2, parts.min()!)).first(where: { d in parts.allSatisfy { $0 % d == 0 } }) { parts = parts.map { $0 / shared } }
        let ratio = parts.map(String.init).joined(separator: " : ")
        text = text.replacingOccurrences(of: names[0], with: names[0] + " in the ratio \(ratio)").replacingOccurrences(of: #"\s+\."#, with: "", options: .regularExpression).replacingOccurrences(of: #"\.{2,}"#, with: ".", options: .regularExpression)
        return (text, Step("Write them as a ratio", "\(kinds.joined(separator: " : ")) = \(ratio)."))
    }

    /// "There are 60 counters in a bag. 24 are blue. The rest are red or green in the ratio 1 : 2."
    private static func remainder(_ given: String) -> (String, Step)? {
        guard let total = Words.groups(#"\b(?:there are|contains|has) (\d+) [a-z]+\b"#, in: given).flatMap({ Int($0[1]) }), let known = Words.groups(#"(?<![\d.:])(\d+)(?: of (?:them|the [a-z]+|these))? are [a-z]+\b"#, in: given).flatMap({ Int($0[1]) }),
              let m = Words.groups(#"\bthe (?:rest|others|other [a-z]+)(?: of the [a-z]+)? are ([a-z]+) (?:or|and) ([a-z]+),? in the ratio (\d+) ?: ?(\d+)"#, in: given), let a = Int(m[3]), let b = Int(m[4]), a > 0, b > 0, total > known, (total - known) % (a + b) == 0,
              Words.every(#"\d+(?: of (?:them|the [a-z]+|these))? are [a-z]+\b"#, in: given).count == 1 else { return nil }
        let part = (total - known) / (a + b)
        return (given.replacingOccurrences(of: m[0], with: "\(a * part) are \(m[1]). \(b * part) are \(m[2])"),
                Step("Share out the rest", "\(total) − \(known) = \(total - known), shared in the ratio \(a) : \(b), is \(a * part) \(m[1]) and \(b * part) \(m[2])."))
    }
}
