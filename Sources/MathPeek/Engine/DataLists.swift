import Foundation

/// The mean, median, mode, range and quartiles of a list of numbers, however the list is brought in: "Find the mean of 3, 5, 8, 12", "Here are the ages of
/// 6 people: 21, 25, 30, 42, 18 and 26", numbers with units or pound signs, two lists with names, a letter in the list, one more number that changes the mean.
enum DataLists {
    static func problem(_ input: String) -> Problem? {
        guard Words.has(#"\bmean\b|\baverage\b|\bmedian\b|\bmod(?:e|al)\b|\brange\b|\bquartiles?\b|\bIQR\b|\b[LU]Q\b"#, input), input.contains(where: \.isNumber), var question = PlainQuestion.read(input) else { return nil }
        guard !Words.has(#"\btable\b|\bfrequency\b|\bclass(?:es)? interval|\bhistogram\b|\bpie chart\b|\bbar chart\b|\bscatter\b|\bstem and leaf\b|\baverage speed\b|\brange of (?:values|x)\b|\bprobability\b|\bf\(x\)|\bP\(|\bdeviations?\b|\bvariances?\b|\bgeometric\b|\bharmonic\b|\bweighted\b|\bpercentiles?\b|\bdeciles?\b|\bsquared?\b|\bskew"#, question.text) else { return nil }
        // (What a box plot shows is only in the words where its numbers are named.)
        let isPlot = Words.has(#"\bbox plots?\b"#, question.text)
        // "Given that x is the largest number, work out the value of x"
        question.text = question.text.replacingOccurrences(of: #"\bGiven (?:that )?([a-z] is the (?:largest|biggest|highest|greatest|smallest|lowest|least)(?: (?:number|value))?),? (work out|find|calculate) "#, with: "$1. Work out ", options: .regularExpression)
        // "Here are the marks of 8 students. … A ninth student scores 10": one more number.
        if let m = Words.groups(#"\b(?:another|an extra|one more|a (\d+th|fifth|sixth|seventh|eighth|ninth|tenth|eleventh|twelfth)) (?:student|person|pupil|player|child|boy|girl|friend|member|runner) (?:scores|scored|gets|got|is aged|takes|took|has a (?:mark|score) of|has) (-?\d+(?:\.\d+)?)(?: (?:marks|points|years old))?(?=\.(?: |$))"#, in: question.text) {
            if let place = Words.count(m[1]) { guard Words.groups(#"\b(\d+) (?:students|people|pupils|players|children|boys|girls|friends|members|runners)\b"#, in: Words.numbered(question.text)).flatMap({ Int($0[1]) }) == place - 1 else { return nil } }
            question.text = question.text.replacingOccurrences(of: m[0], with: "The number \(m[2]) is added to the list")
        }
        var found = (isPlot ? nil : Reading(question)?.answer()) ?? fromEnds(question) ?? shifted(question) ?? whichNumbers(question)
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }

    // MARK: Every number changed the same way

    /// "A set of 5 numbers has a range of 8. Each number is increased by 3. Work out the new range": adding moves the averages and leaves the spread alone.
    private static func shifted(_ question: PlainQuestion) -> Problem? {
        let sentences = DataLists.sentences(Words.numbered(question.text)), stats = "(mean|median|mode|range|interquartile range)", v = #"(-?\d+(?:\.\d+)?)"#
        guard sentences.count == 3, let m = Words.groups(#"^(?:each|every|all)(?: 1)?(?: of)?(?: the| these)? (?:numbers?|values?|scores?|marks?) (?:is|are|has been|have been) (?:then |now )?(increased by|decreased by|reduced by|multiplied by|divided by|doubled|halved)(?: (\d+(?:\.\d+)?))?$|^(\d+(?:\.\d+)?) is (added to|subtracted from|taken from|taken away from) (?:each|every|all)(?: 1)?(?: of)?(?: the| these)? (?:numbers?|values?|scores?|marks?)(?: in the (?:set|list))?$"#, in: sentences[1]),
              let ask = Words.groups("^(?:work out|find|calculate|write down|what is|state) the (new )?\(stats)( of the new (?:set|list|numbers|values)(?: of [a-z]+)?| of the (?:set|list|numbers|values) now)?$", in: sentences[2]), !ask[1].isEmpty || !ask[3].isEmpty else { return nil }
        // What's told of them before.
        var ledger = Ledger(sentences[0]), told: [String: Rational] = [:]
        while let one = ledger.take("\\b\(stats)(?: (?:of|for) (?:a|the|some|these)(?: (?:set|list) of)?(?: \\d+)? (?:numbers|values|scores|marks|data))? (?:is|was|of|=) \(v)(?![\\d.]|%)") { guard told[one[1].lowercased()] == nil else { return nil }; told[one[1].lowercased()] = Words.value(one[2]) }
        _ = ledger.take(#"\b(?:set|list|group) of \d+ (?:numbers|values|scores|marks)\b|\b\d+ (?:numbers|values|scores|marks) (?=have|has)"#)
        guard !ledger.has(#"\d|%"#), let before = told[ask[2].lowercased()] else { return nil }
        let how = (m[1].isEmpty ? m[4] : m[1]).lowercased(), by = Words.value(m[2].isEmpty ? m[3] : m[2]), isSpread = ask[2].lowercased().contains("range"), show = PlainAnswer.decimal
        func done(_ value: Rational?, _ sum: Expr, _ why: String) -> Problem? { value.flatMap { PlainAnswer.number($0, sum: sum, [Step("See what the change does to the \(ask[2].lowercased())", why)], form: question.form, text: question.text) } }
        switch how {
        case "doubled": guard by == nil else { return nil }; return done(before * Rational(2), show(before) * .integer(2), "Every number doubles, so it doubles too.")
        case "halved": guard by == nil else { return nil }; return done(before / Rational(2), PlainAnswer.over(show(before), .integer(2)), "Every number halves, so it halves too.")
        case "multiplied by": return by.flatMap { done(before * $0, show(before) * show($0), "Every number is multiplied, so it's multiplied too.") }
        case "divided by": return by.flatMap { done(before / $0, PlainAnswer.over(show(before), show($0)), "Every number is divided, so it's divided too.") }
        default:
            guard let by else { return nil }
            if isSpread { return done(before, show(before), "They all move by the same amount, so they're as far apart as before.") }
            let isUp = how == "increased by" || how == "added to"
            return done(isUp ? before + by : before - by, isUp ? show(before) + show(by) : show(before) - show(by), "They all move by the same amount, so it moves by that much too.")
        }
    }

    // MARK: Quartiles that are given

    /// "The lower quartile is 23 and the upper quartile is 41. Work out the interquartile range", "Minimum = 12, LQ = 25, …".
    private static func fromEnds(_ question: PlainQuestion) -> Problem? {
        // "The range of 5 numbers is 12. The smallest number is 4. Work out the largest number."
        let small = "smallest|lowest|least|shortest|lightest|youngest|minimum", big = "largest|highest|greatest|tallest|longest|heaviest|oldest|biggest|maximum", amount = #"(-?\d+(?:\.\d+)?)( ?(?:cm|mm|m|km|kg|g|minutes|seconds|years|marks|points|°C))?"#
        let told = DataLists.sentences(Words.numbered(question.text.replacingOccurrences(of: #"(?<=\d),? and (?=the )"#, with: ". ", options: .regularExpression).replacingOccurrences(of: ",? and (?=the (?:\(small)|\(big))\\b)", with: ". ", options: .regularExpression)))
        if told.count == 3, let gap = told[0...1].compactMap({ Words.groups("^the range(?: (?:of|in|for) [^.]*?)? (?:is|was) \(amount)$", in: $0) }).only, let end = told[0...1].compactMap({ Words.groups("^the (\(small)|\(big))(?: [a-z]+)?(?: of (?:them|these|the numbers))? (?:is|was) \(amount)$", in: $0) }).only,
           let ask = Words.groups("^(?:work out|find|calculate|what is|what was|write down) the (\(small)|\(big))(?: [a-z]+)?$", in: told[2]), gap[2] == end[3], let spread = Words.value(gap[1]), let one = Words.value(end[2]), spread.numerator > 0 {
            let isLow = Words.has("^(?:\(small))$", end[1]), wantsLow = Words.has("^(?:\(small))$", ask[1])
            guard isLow != wantsLow, let other = isLow ? one + spread : one - spread else { return nil }
            let show = PlainAnswer.decimal
            return PlainAnswer.number(other, sum: isLow ? show(one) + show(spread) : show(one) - show(spread), [Step(isLow ? "Add the range to the \(end[1].lowercased())" : "Take the range from the \(end[1].lowercased())", "The range is the \(isLow ? ask[1].lowercased() : end[1].lowercased()) take away the \(isLow ? end[1].lowercased() : ask[1].lowercased()).")], form: question.form, unit: gap[2].isEmpty ? nil : gap[2].trimmingCharacters(in: .whitespaces), text: question.text)
        }
        var ledger = Ledger(question.text)
        // "The lower quartile is 14 and the interquartile range is 9. Work out the upper quartile."
        if let ends = ledger.take(#"\b(?:work out|find|calculate|what is|write down) (?:the |its |their )?(?:value of the )?(lower|upper) quartile(?=[.?!]|$|,)"#) {
            let isUpper = ends[1].lowercased() == "upper", number = #"(?: (?:of|for) (?:the|these|this|a set of) [a-z]+(?: [a-z]+)?)? ?(?:is|was|=|of) (-?\d+(?:\.\d+)?)(?![\d/]|\.\d| ?/)(?: ?(?:cm|mm|m|km|kg|g|minutes|seconds|years|marks|points)\b)?"#
            guard let one = ledger.take("(?:the |its |their |an? )?\\b\(isUpper ? "lower" : "upper") quartile\(number)").flatMap({ Words.value($0[1]) }),
                  let gap = ledger.take("(?:the |its |their |an? )?\\b(?:interquartile range|IQR)\(number)").flatMap({ Words.value($0[1]) }), gap.numerator > 0, !ledger.has(#"\d|\bnew\b|\badd|\bincreas|\bremov|\btwice\b|\btimes\b|\bnot\b"#),
                  let other = isUpper ? one + gap : one - gap else { return nil }
            let show = PlainAnswer.decimal
            return PlainAnswer.number(other, sum: isUpper ? show(one) + show(gap) : show(one) - show(gap), [Step(isUpper ? "Add the interquartile range to the lower quartile" : "Take the interquartile range from the upper quartile", "The interquartile range is how far apart the two quartiles are.")], form: question.form, text: question.text)
        }
        guard let asked = ledger.take("\\b(?:work out|find|calculate|what is|write down|state|determine) (?:the |its |their )?(\(stat))(?: of (?:the|these|this) (?:data|numbers|marks|scores|results|set|test marks|values|times|heights|ages|weights|masses|[a-z]+))?(?=[.?!]|$|,)") else { return nil }
        let wanted = kind(asked[1])
        guard wanted == .spread || wanted == .range else { return nil }
        let v = #"(-?\d+(?:\.\d+)?)(?! ?/)(?: ?(?:cm|mm|m|km|kg|g|minutes|mins|seconds|years|marks|points|°C)\b)?"#
        var named: [String: Rational] = [:]
        let names: [(String, String)] = [("low", "lower quartile|\\bLQ\\b|\\bQ1\\b"), ("high", "upper quartile|\\bUQ\\b|\\bQ3\\b"), ("middle", "\\bmedian\\b"), ("least", "\\b(?:lowest|smallest|minimum|least|shortest|youngest|lightest)\\b"),
                                         ("most", "\\b(?:highest|largest|biggest|greatest|maximum|longest|tallest|oldest|heaviest)\\b")]
        for (name, pattern) in names {
            guard let found = ledger.take("(?:the )?(?:\(pattern))(?: (?:value|number|mark|score|time|height|age|weight|mass|temperature|[a-z]+))?(?: (?:of|for) (?:a|the|this|these|some) (?:set of )?[a-z]+(?: [a-z]+)?)? ?(?:is|was|=|:|of|,)? ?\(v)") else { continue }
            guard let value = Words.value(found[1]) else { return nil }
            named[name] = value
        }
        guard !ledger.has(#"\d|\bnot\b|\bnew\b|\bnow\b|\badd|\bincreas|\bremov|\bmore\b|\bless\b|\btwice\b|\btimes\b|\bdoubl|\bmean\b"#) else { return nil }
        let (a, b, names2) = wanted == .spread ? (named["low"], named["high"], ("lower quartile", "upper quartile")) : (named["least"], named["most"], ("smallest", "largest"))
        guard let a, let b, a < b, let gap = b - a else { return nil }
        if let middle = named["middle"], wanted == .spread { guard a <= middle, middle <= b else { return nil } }
        let why = wanted == .spread ? "The interquartile range is the upper quartile take away the lower quartile." : "The range is the largest value take away the smallest."
        return PlainAnswer.number(gap, sum: PlainAnswer.decimal(b) - PlainAnswer.decimal(a), [Step("Take the \(names2.0) from the \(names2.1)", why)], form: question.form, text: question.text)
    }

    /// "Five whole numbers have a mode of 6, a median of 7 and a range of 4. Their mean is 8. Find the numbers." Every list there could be is tried: only one may fit.
    private static func whichNumbers(_ question: PlainQuestion) -> Problem? {
        var ledger = Ledger(Words.numbered(question.text))
        guard let count = ledger.take(#"\b(\d) (?:different )?(?:positive )?(?:whole numbers|integers|number cards|cards|numbers)\b"#), let n = Int(count[1]), (2...6).contains(n), Words.has(#"\bwhole numbers?\b|\bintegers?\b|\bcards\b"#, question.text),
              ledger.take(#"\b(?:work out|find|write down|what are|list) (?:(?:the|these|a possible list of|all) )?(?:value of (?:the|each) )?(?:(\d) )?(?:possible )?(?:whole )?(?:numbers|integers|cards|number on each card)(?: on the (?:\d )?cards)?\b"#) != nil else { return nil }
        let isDistinct = Words.has(#"\bdifferent\b"#, count[0])
        var facts: [Stat: Rational] = [:], least: Rational?, most: Rational?
        while let fact = ledger.take("\\b(?:the|their|a|and|an)? ?(mean|median|mode|range|smallest|largest|lowest|highest|biggest)(?: (?:number|card|value|one|of (?:the|these) (?:\\d )?(?:numbers|cards)))? (?:is|of|=|was) (-?\\d+(?:\\.\\d+)?)") {
            guard let value = Words.value(fact[2]) else { return nil }
            switch fact[1].lowercased() {
            case "smallest", "lowest": least = value
            case "largest", "highest", "biggest": most = value
            default: guard facts[kind(fact[1])] == nil else { return nil }; facts[kind(fact[1])] = value
            }
        }
        if ledger.take(#"\bin order(?: of size)?\b"#) != nil {}
        guard facts.count + (least == nil ? 0 : 1) + (most == nil ? 0 : 1) >= 2, ledger.isSpent(["numbers", "cards", "number", "card", "whole", "written", "each", "positive", "integers", "size"]) else { return nil }
        // The sizes there could be, from whichever is known.
        let anchor = facts[.median] ?? facts[.mode] ?? facts[.mean] ?? least ?? most
        guard let anchor, let spread = facts[.range] ?? (least != nil && most != nil ? most! - least! : facts[.mean].flatMap { $0 * Rational(n) }) else { return nil }
        let reach = Int(spread.double.rounded(.up)), middle = Int(anchor.double.rounded())
        guard reach >= 0, reach <= 60 else { return nil }
        let isPositive = !question.text.contains("-")
        var found: [[Int]] = [], tried = 0
        func build(_ so: [Int]) {
            guard found.count < 2, tried < 400_000 else { return }
            tried += 1
            if so.count == n {
                let values = so.map { Rational($0) }
                if let least, values[0] != least { return }
                if let most, values[n - 1] != most { return }
                for (stat, value) in facts { guard let worked = work(stat, values), worked.value == value else { return } }
                found.append(so); return
            }
            let from = so.last.map { isDistinct ? $0 + 1 : $0 } ?? max(isPositive ? 0 : middle - reach, middle - reach)
            let to = so.first.map { $0 + reach } ?? middle + reach
            guard from <= to else { return }
            for next in from...to { build(so + [next]) }
        }
        build([])
        guard found.count == 1, tried < 400_000 else { return nil }
        var steps: [Step] = []
        if let mean = facts[.mean], let total = mean * Rational(n) { steps.append(Step("Find the total", "The mean times how many there are.", [MathLine(PlainAnswer.decimal(mean) * .integer(n), PlainAnswer.decimal(total))])) }
        if let middle = facts[.median] { steps.append(Step("Put the median in the middle", n % 2 == 1 ? "The middle number is \(PlainAnswer.written(middle))." : "The middle two are the same distance either side of \(PlainAnswer.written(middle)).").hinted(nil, "Draw a space for each number, smallest to largest. Which spaces does the median tell you about?")) }
        if let mode = facts[.mode] { steps.append(Step("Use the mode", "\(PlainAnswer.written(mode)) has to be there more often than any other number.").hinted(nil, "The mode is the number that comes up most often, so it's there at least twice.")) }
        if let range = facts[.range] { steps.append(Step("Use the range", "The largest is \(PlainAnswer.written(range)) more than the smallest.").hinted(nil, "The range is the largest take away the smallest.")) }
        steps.append(Step("Find the numbers that fit", "It's the only list that fits all of it.").hinted(nil, "Put in the ones you're sure of, then try values for the rest until everything you're told is true."))
        return PlainAnswer.words("the \(n) numbers", found[0].map(String.init).joined(separator: ", "), steps)
    }

    // MARK: The numbers

    /// A number of the list, or a letter's worth: a × the letter + b.
    struct Item {
        var a = Rational(0)
        var b: Rational
        var isKnown: Bool { a.isZero }
        func at(_ x: Rational) -> Rational? { (a * x).flatMap { $0 + b } }
    }

    struct Run {
        var items: [Item]
        var letter: String?
        var money: String?
        var unit: String?
    }

    private static let unit = #"(?: ?(?:°C|°F|°|%)| ?(?:cm|mm|km|kg|mg|ml|cl|mph|km/h|m/s|m|g|l|s|p|h|litres?|seconds?|secs?|minutes?|mins?|hours?|hrs?|years?(?: old)?|days?|grams?|metres?|miles?|points?|marks?|pence|pounds?)(?![\w/]))"#
    private static let item = #"(?:[£$€] ?\d+(?:\.\d+)?|-?\d+(?:\.\d+)?(?:/\d+)?(?![\d/]|\.\d)\#(unit)?|(?:\d*(?:[b-hj-z]|(?<=, )a(?=,| and))(?: ?[-+] ?\d+)?)(?![\w'(=:]| ?=))"#

    /// The runs of numbers in the text, each swapped for a mark: §1, §2.
    static func runs(in text: String) -> (text: String, runs: [Run])? {
        let pattern = "(?<![\\w.£$€/(=-])\(item)(?:(?: ?[,;] ?(?:and )?| and | )\(item)){1,59}(?![\\w/(%]|\\.\\d| ?=)"
        guard let regex = Patterns.expression(pattern: pattern) else { return nil }
        var marked = text, runs: [Run] = []
        let found = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
        for range in found {
            let words = String(text[range])
            let parts = Words.every("(?<![\\w.])\(item)(?![\\w/(%]|\\.\\d)", in: words, exact: true).map { $0[0] }
            // Two numbers are only a list where they're brought in as one: "aged 7 and 8", "the mean of 3 and 9".
            if parts.count == 2 {
                let before = String(text[..<range.lowerBound])
                guard Words.has(#"(?:\baged|\bare|\bwere|\bnumbers|\bages|\bscores|\bmarks|\b(?:mean|average|median|range) of):? $"#, before), Words.has(#",| and "#, words) else { continue }
            }
            guard let run = run(parts, spaced: !words.contains(",") && !words.contains(";")) else { return nil }
            runs.append(run)
            marked = marked.replacingOccurrences(of: words, with: "§\(runs.count)§", options: [], range: marked.range(of: words))
        }
        return (marked, runs)
    }

    private static func run(_ parts: [String], spaced: Bool) -> Run? {
        var run = Run(items: [])
        var units = Set<String>(), signs = Set<String>(), bare = 0
        for (index, part) in parts.enumerated() {
            // (5m and 20p are amounts, not letters multiplied.)
            if part.range(of: #"^\d+[mglsph]$"#, options: .regularExpression) == nil, let letters = Words.groups(#"^(\d*)([a-z])(?: ?([-+]) ?(\d+))?$"#, in: part, exact: true) {
                // (3 x 4 x 5 is a sum or a size, not a list.)
                guard run.letter == nil || (run.letter == letters[2] && !spaced), let a = letters[1].isEmpty ? Rational(1) : Rational.parse(letters[1]) else { return nil }
                run.letter = letters[2]
                let b = letters[4].isEmpty ? Rational(0) : (letters[3] == "-" ? Rational.parse(letters[4])!.negated : Rational.parse(letters[4])!)
                run.items.append(Item(a: a, b: b))
                continue
            }
            guard let m = Words.groups(#"^([£$€])? ?(-?\d+(?:\.\d+)?(?:/\d+)?) ?(.*)$"#, in: part, exact: true), let value = Words.value(m[2]) else { return nil }
            run.items.append(Item(b: value))
            if !m[1].isEmpty { signs.insert(m[1]) }
            if !m[3].isEmpty { units.insert(m[3].replacingOccurrences(of: " old", with: "")) } else if index < parts.count - 1 { bare += 1 }
        }
        // One unit for all of them, on each or after the last.
        guard units.count <= 1, signs.count <= 1, signs.isEmpty || units.isEmpty else { return nil }
        if !signs.isEmpty { guard parts.allSatisfy({ $0.hasPrefix(signs.first!) }) else { return nil } }
        // 21 500 23 750 might be two numbers or four.
        if spaced, parts.count % 2 == 0, stride(from: 0, to: parts.count, by: 2).allSatisfy({ parts[$0].range(of: #"^\d{1,3}$"#, options: .regularExpression) != nil && parts[$0 + 1].range(of: #"^\d{3}$"#, options: .regularExpression) != nil }),
           !parts.allSatisfy({ $0.count == 3 }) { return nil }
        run.money = signs.first
        run.unit = units.first
        return run
    }

    // MARK: What's asked

    enum Stat: String { case mean, median, mode, range, lower = "lower quartile", upper = "upper quartile", spread = "interquartile range" }

    static let stat = #"(?:inter-? ?quartile range|\bIQR\b|lower quartile|upper quartile|\bLQ\b|\bUQ\b|\bmedians?\b|\bmeans?\b|\baverages?\b|\bmodes?\b|\bmodal\b|\branges?\b)"#

    static func kind(_ word: String) -> Stat {
        let lower = word.lowercased()
        if lower.contains("inter") || lower == "iqr" { return .spread }
        if lower.contains("lower") || lower == "lq" { return .lower }
        if lower.contains("upper") || lower == "uq" { return .upper }
        if lower.hasPrefix("med") { return .median }
        if lower.hasPrefix("mod") { return .mode }
        if lower.hasPrefix("ran") { return .range }
        return .mean
    }

    /// The value of a kind of average or spread, the sum it comes from, and the steps up to it. Nil where there isn't one, or where two ways
    /// of finding a quartile come to different answers.
    static func work(_ stat: Stat, _ values: [Rational]) -> (value: Rational, sum: Expr, steps: [Step])? {
        let sorted = values.sorted(), n = values.count
        guard n >= 1 else { return nil }
        let x = { (value: Rational) in PlainAnswer.decimal(value) }
        let listed = MathLine(.symbol(sorted.map(PlainAnswer.written).joined(separator: ", ")))
        func half(_ a: Rational, _ b: Rational) -> Rational? { (a + b).flatMap { $0 / Rational(2) } }
        switch stat {
        case .mean:
            var total = Rational(0)
            for value in values { guard let next = total + value else { return nil }; total = next }
            guard let mean = total / Rational(n) else { return nil }
            return (mean, PlainAnswer.over(.add(values.map(x)), .integer(n)), [Step("Add them up and share out", "The mean is the total divided by how many numbers there are: \(n) here.").hinted(nil, "The mean is the total divided by how many numbers there are.")])
        case .median:
            let lead = Step("Put them in order", "The median is the middle one. With an even number of them, it's halfway between the middle two.", [listed])
            if n % 2 == 1 { return (sorted[n / 2], x(sorted[n / 2]), [lead]) }
            guard let middle = half(sorted[n / 2 - 1], sorted[n / 2]) else { return nil }
            return (middle, PlainAnswer.over(.add([x(sorted[n / 2 - 1]), x(sorted[n / 2])]), .two), [lead])
        case .mode:
            let counts = Dictionary(grouping: sorted, by: { $0 }).mapValues(\.count)
            guard let most = counts.values.max(), most >= 2, counts.filter({ $0.value == most }).count == 1, let mode = counts.first(where: { $0.value == most })?.key else { return nil }
            return (mode, x(mode), [Step("Count each number", "The mode is the one that comes up most: \(PlainAnswer.written(mode)) is there \(most) times.", [listed]).hinted(nil, "The mode is the one that comes up most often.")])
        case .range:
            guard n >= 2, let gap = sorted[n - 1] - sorted[0] else { return nil }
            return (gap, x(sorted[n - 1]) - x(sorted[0]), [Step("Find the biggest and the smallest", "The range is the biggest take away the smallest.", [listed])])
        case .lower, .upper, .spread:
            guard n >= 3 else { return nil }
            // The (n + 1)/4th value, and the middle of each half: both are taught, so they have to agree.
            func at(_ quarters: Int) -> Rational? {
                let place = Rational.make(quarters * (n + 1), 4)!
                let below = place.numerator / place.denominator
                guard below >= 1, below <= n else { return nil }
                guard let past = place - Rational(below) else { return nil }
                if past.isZero { return sorted[below - 1] }
                guard below < n, let step = sorted[below] - sorted[below - 1], let part = step * past else { return nil }
                return sorted[below - 1] + part
            }
            func middle(_ part: ArraySlice<Rational>) -> Rational? {
                let part = Array(part)
                return part.count % 2 == 1 ? part[part.count / 2] : half(part[part.count / 2 - 1], part[part.count / 2])
            }
            guard let low = at(1), let high = at(3), middle(sorted[..<(n / 2)]) == low, middle(sorted[((n + 1) / 2)...]) == high else { return nil }
            let lines = [listed] + (stat == .upper ? [] : [MathLine(.symbol("lower quartile"), x(low))]) + (stat == .lower ? [] : [MathLine(.symbol("upper quartile"), x(high))])
            let lead = Step("Put them in order", "The quartiles are a quarter and three quarters of the way through: the middle of the lower half, and of the upper half.", lines)
            switch stat {
            case .lower: return (low, x(low), [lead])
            case .upper: return (high, x(high), [lead])
            default:
                guard let gap = high - low else { return nil }
                return (gap, x(high) - x(low), [lead, Step("Take the lower from the upper", "The interquartile range is the upper quartile take away the lower quartile.")])
            }
        }
    }

    // MARK: Reading a question

    /// Words that change what's asked, or the numbers it's asked of: where one is left, nothing is given.
    private static let changing = #"\badd|\bincreas|\bdecreas|\breduc|\bremov|\breplac|\bdoubl|\bhalv|\bhalf\b|\bextra\b|\banother\b|\bmore\b|\bfewer\b|\bless\b|\bnew\b|\bnow\b|\bjoin|\bleav|\bleft\b|\bother|\bmissing\b|\bwrong|\bshould\b|\binstead\b|\bactual|\bcorrect|\bmultipl|\bsubtract|\blost\b|\blose|\bgain|\bexcept|\bexclud|\bwithout\b|\bnot\b|\bmeans?\b|\bmedian|\bmod(?:e|al)\b|\brange\b|\baverage\b|\btotal\b|\bsum\b|\bsmallest\b|\blargest\b|\blowest\b|\bhighest\b|\bif\b|\bthan\b|\btwice\b|\boutlier|\bpass|\blater\b|\bnext\b|\bchang|\bboth\b|\btimes\b(?=[^.]*\beach\b)|\bcombin|\bspoil|\bconver"#

    /// Nouns for the numbers themselves, which a question can use without having said them before.
    private static let general: Set<String> = ["number", "numbers", "list", "data", "set", "sets", "value", "values", "following", "above", "given", "shown", "below", "result", "results", "all", "order", "measurements", "written", "cost", "price", "amount"]

    /// The text as sentences. A full stop is often left out after a number, so a sentence also starts at a word that sentences start with.
    static func sentences(_ text: String) -> [String] {
        var text = text.replacingOccurrences(of: #"([.?!])(?=\s|$)"#, with: "$1\u{1}", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?<=[a-z0-9§)%°xy]) (?=(?:Work out|Find|Calculate|Write|What|How|Which|Estimate|Circle|Here|There|The|One|Two|Three|Another|Each|She|He|They|It|Give|Determine|State|His|Her|Their)\b)"#, with: "\u{1}", options: .regularExpression)
        // (Not in "bag A", "an A", "event A and".)
        text = text.replacingOccurrences(of: #"(?<=[a-z0-9§)%°xy])(?<!\b(?:bag|box|jar|an|a|the|or|and|of|from|to|in|set|shop|class|group|team|spinner|event|letter|town|city|car|train|liquid|metal|type|brand|school|machine|taxi|company|firm|plumber|hotel|garage|cinema|gym|plan|tariff|option|offer|route|player|runner|bottle|pack|packet|method|supermarket|store|stall|café|cafe|restaurant)) (?=(?:A|An) (?!is\b|and\b|or\b)[a-z]{2,})"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "\u{1}a ", with: " a ").replacingOccurrences(of: "\u{1}an ", with: " an ")
        text = text.replacingOccurrences(of: #"(?<=§) (?=[A-Z][a-z]+)"#, with: "\u{1}", options: .regularExpression)
        return text.components(separatedBy: "\u{1}").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .?!,;")) }.filter { !$0.isEmpty }
    }

    /// (Not "the table shows how many pets …", "people were asked what they …", "she wants to find …".)
    static let asking = #"(?<!\b(?:to|can|shows|show|showing|asked|about|of|on|and|people|students|recorded|records) )\b(?:work out|find|calculate|write down|write|what|what's|determine|state|how (?:much|many|old|tall|long|heavy|far|often)|which|circle|give|estimate)\b"#

    private struct Reading {
        let form: AnswerForm
        var runs: [Run]
        var told: [String] = [], asks: [String] = []
        /// For each list, what its sentence calls it.
        var names: [Set<String>] = []
        var choices: [Rational] = []
        var question: String

        init?(_ q: PlainQuestion) {
            form = q.form
            guard var (text, runs) = DataLists.runs(in: Words.numbered(q.text)), !runs.isEmpty, runs.count <= 4 else { return nil }
            question = q.text
            if Words.has(#"\bcircle\b"#, text) {
                // The answers to choose from: the last run, after what's asked.
                guard let last = runs.last, last.letter == nil, last.items.count == 4, let mark = text.range(of: "§\(runs.count)§"), let circle = text.range(of: "circle", options: .caseInsensitive), circle.lowerBound < mark.lowerBound,
                      runs.count >= 2 else { return nil }
                choices = last.items.map(\.b)
                text.removeSubrange(mark)
                runs.removeLast()
            }
            self.runs = runs
            let all = DataLists.sentences(text)
            for sentence in all {
                if Words.has(DataLists.asking, sentence) || (all.count <= 2 && Words.has("^(?:the )?\(DataLists.stat)", sentence) && !Words.has(#"\b(?:is|was|=)\b"#, sentence)) { asks.append(sentence) } else { told.append(sentence) }
            }
            guard asks.count >= 1, asks.count <= 4 else { return nil }
            for index in runs.indices {
                let mark = "§\(index + 1)§"
                guard let at = all.firstIndex(where: { $0.contains(mark) }) else { return nil }
                var words = Set(Words.stems(all[at].replacingOccurrences(of: #"§\d§"#, with: " ", options: .regularExpression)))
                // (A list in a sentence of its own is called what the sentence before it says.)
                if words.isEmpty, at > 0 { words = Set(Words.stems(all[at - 1].replacingOccurrences(of: #"§\d§"#, with: " ", options: .regularExpression))) }
                for one in Words.every(#"\b([A-Za-z]+) ([A-Z])\b(?!')"#, in: all[at].contains(where: \.isLetter) ? all[at] : all[max(at - 1, 0)], exact: true) { words.insert("\(one[1]) \(one[2])".lowercased()) }
                names.append(words)
            }
        }

        func checked(_ problem: Problem?, _ value: Rational?) -> Problem? {
            guard !choices.isEmpty else { return problem }
            guard let value, choices.contains(where: { abs($0.double - value.double) < 1e-9 }) else { return nil }
            return problem
        }

        func answer() -> Problem? {
            if runs.count == 1 { return one() }
            return several()
        }

        /// A unit the engine writes after a number. (Others say nothing the question hasn't.)
        func shownUnit(_ run: Run) -> String? { run.unit.flatMap { ["cm", "mm", "km", "m", "kg", "g", "mg", "ml", "l"].contains($0) ? $0 : nil } }

        /// Whether every word that's left in a phrase about the list is one that's been said about it, or a noun for numbers.
        func isGrounded(_ phrase: String, _ known: Set<String>, counts: Set<Int>) -> Bool {
            for word in phrase.replacingOccurrences(of: #"§\d§"#, with: " ", options: .regularExpression).split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init) {
                let lower = word.lowercased()
                if let n = Int(lower) { if counts.contains(n) { continue }; return false }
                if Words.filler.contains(lower) || DataLists.general.contains(lower) { continue }
                if Words.telling.contains(lower) { return false }
                if !known.contains(Words.stem(lower)) { return false }
            }
            return true
        }

        /// The kinds asked for in a sentence, and what's left of it.
        func wanted(_ sentence: String) -> (stats: [Stat], rest: String)? {
            var ledger = Ledger(sentence)
            _ = ledger.take(DataLists.asking)
            let stats = ledger.takeAll(DataLists.stat).map { DataLists.kind($0[0]) }
            guard !stats.isEmpty, Set(stats).count == stats.count || ledger.has(#"\bdifference\b|\bthan\b"#) else { return nil }
            return (stats, ledger.rest.replacingOccurrences(of: "¤", with: " "))
        }

        // MARK: One list

        func one() -> Problem? {
            var run = runs[0]
            let n = run.items.count
            var counts: Set<Int> = [n]
            var steps: [Step] = []
            // One more number, or one fewer, and what's said about the averages.
            var extra = false, facts: [(stat: Stat, value: Rational, now: Bool)] = []
            var isOrdered = false, end: String?
            var known = Set<String>()
            var changed = false
            var residues: [String] = []
            var asks = asks
            // "Write down one more number so that the mean of the five numbers is 9": what's told is in what's asked.
            if asks.count == 1, let split = Words.groups(#"^(.*?\b(?:one more|another|an extra|a (?:further|\d+th|fifth|sixth|seventh|eighth|ninth|tenth)) (?:number|value|score|mark)\b.*?),? so that (.*)$"#, in: asks[0]) {
                asks = [split[1].replacingOccurrences(of: #"^\s*(?:write down|write|find|work out|give) (?:one more|another|an extra|a [a-z0-9]+) "#, with: "find the extra ", options: [.regularExpression, .caseInsensitive])]
                extra = true
                residues.append(split[2])
            }
            // "What must she score in the fourth game to have a mean of 16?"
            if asks.count == 1, !extra, let split = Words.groups(#"^(.*?),? (?:in order )?to (?:have|get|make|bring|raise|give|keep|achieve)(?: (?:her|his|their|the|a|an|up))* ((?:overall )?(?:mean|average)(?: [a-z]+)?(?: up| down)? (?:of|to|at) [£$€]?-?\d+(?:\.\d+)?)$"#, in: asks[0]),
               !Words.has(DataLists.stat, split[1]) {
                asks = [split[1]]
                extra = true
                residues.append("the " + split[2].replacingOccurrences(of: #" (?:up |down )?(?:to|at) "#, with: " of ", options: .regularExpression))
            }
            residues += told
            let v = #"(-?[£$€]?\d+(?:\.\d+)?(?:/\d+)?)"#
            for (index, sentence) in residues.enumerated() {
                var ledger = Ledger(sentence)
                if ledger.take(#"\b(?:(?:are|is|written|arranged|listed|put) )?(?:in|into) (?:ascending |increasing |numerical )?order(?: of size)?(?:,? (?:starting with the smallest|smallest first|from smallest to largest))?\b"#) != nil { isOrdered = true }
                // "x is the largest number"
                if let letter = run.letter, let which = ledger.take("\\b\(letter) is (?:the )?(largest|biggest|highest|greatest|smallest|lowest|least)(?: (?:number|value|one))?(?: (?:of|in) (?:the|these) (?:\\d )?(?:numbers|list|values))?")?[1].lowercased() {
                    end = ["largest", "biggest", "highest", "greatest"].contains(which) ? "high" : "low"
                }
                // "Another number is added to the list", "Tom writes down one more number", "The number 4 is added"
                if ledger.take(#"\b(?:one more|another|an extra|a further|a new|an additional|a (?:\d+th|fifth|sixth|seventh|eighth|ninth|tenth|eleventh)|the next) (?:number|value|score|mark|result|person|test|game)\b(?: (?:is|was) (?:then |now )?(?:added|included|joined|put)(?: (?:to|in|into|on to) (?:the|this) (?:list|set|data|numbers))?)?"#) != nil {
                    guard !extra else { return nil }
                    extra = true
                    if let worth = ledger.take("(?:, |of (?:value )?|scoring |scores )\(v)(?: marks| points)?") ?? ledger.take("^ ?¤ ?(?:is )\(v)") {
                        guard let value = Words.value(worth[1]) else { return nil }
                        run.items.append(Item(b: value)); extra = false; changed = true; counts.insert(n + 1)
                        steps.append(Step("Put the new number in", "There are \(n + 1) numbers now."))
                    }
                } else if let worth = ledger.take("\\b(?:the |a )?(?:(?:number|value|score|mark) )?(?:of )?\(v) is (?:then |now )?(added|included|put into|removed|taken out|taken away|taken from|crossed out|deleted)(?: (?:to|in|into|from|of))?(?: (?:the|this) (?:list|set|data|set of data|data set|numbers))?(?=$|,| and\\b)") {
                    guard let value = Words.value(worth[1]), !changed else { return nil }
                    changed = true
                    if ["added", "included", "put into"].contains(worth[2].lowercased()) {
                        run.items.append(Item(b: value)); counts.insert(n + 1)
                        steps.append(Step("Put the new number in", "There are \(n + 1) numbers now."))
                    } else {
                        guard let at = run.items.firstIndex(where: { $0.isKnown && $0.b == value }) else { return nil }
                        run.items.remove(at: at); counts.insert(n - 1)
                        steps.append(Step("Take that number out", "There are \(n - 1) numbers left."))
                    }
                } else if let each = ledger.take("\\b(?:(\\d+(?:\\.\\d+)?) (?:marks? |points? )?(?:is|are) (?:then |now )?(added to|subtracted from|taken (?:away )?from|taken off) (?:each|every one|all)(?: one)?(?: of)?(?: the| these| his| her| their)?(?: [a-z]+)?|(?:each|every|all) (?:one )?(?:of )?(?:the |these )?(?:[a-z]+ )?(?:(?:in|on|from) (?:the|this) (?:list|set|data) )?(?:is|are|of the numbers is) (?:then |now )?(increased by|decreased by|reduced by|multiplied by|divided by|doubled|trebled|tripled|halved)(?: (\\d+(?:\\.\\d+)?))?(?! ?%))") {
                    guard !changed, run.letter == nil else { return nil }
                    changed = true
                    let how = (each[2].isEmpty ? each[3] : each[2]).lowercased(), by = Rational.parse(each[1].isEmpty ? each[4] : each[1])
                    guard by != nil || ["doubled", "trebled", "tripled", "halved"].contains(how) else { return nil }
                    func turned(_ value: Rational) -> Rational? {
                        switch how {
                        case "added to", "increased by": value + by!
                        case "subtracted from", "taken from", "taken away from", "taken off", "decreased by", "reduced by": value - by!
                        case "multiplied by": value * by!
                        case "divided by": value / by!
                        case "doubled": value * Rational(2)
                        case "halved": value / Rational(2)
                        default: value * Rational(3)
                        }
                    }
                    let new = run.items.compactMap { turned($0.b) }
                    guard new.count == n else { return nil }
                    run.items = new.map { Item(b: $0) }
                    steps.append(Step("Change every number", "Do it to each one in turn.", [MathLine(.symbol(new.map(PlainAnswer.written).joined(separator: ", ")))]))
                }
                // "The mean of the numbers is 6", "the range is 11", "Their mean is now 10"
                while let fact = ledger.take("\\b(?:the|their|with an?|a|and) (mean|median|range|mode|average)( [^.]*?)? ?(?:is|was|are|becomes|of|=|to be) (now |then |still )?\(v)\(DataLists.unit)?(?![\\d.])(?! (?:numbers|of))") {
                    guard let value = Words.value(fact[4]), facts.count < 2 else { return nil }
                    var about = fact[2].replacingOccurrences(of: #"§\d§|\b(?:new|now|becomes)\b"#, with: " ", options: [.regularExpression, .caseInsensitive])
                    // "His mean mark after a sixth test is 62"
                    if let later = Words.groups(#"\bafter (?:(?:a|the|his|her|their|one more|another|\d+) )*(\d+(?:th|rd|nd)|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|next|test|game)s?(?: [a-z]+)?"#, in: about), !extra {
                        guard Words.count(later[1]).map({ $0 == n + 1 }) ?? true, Words.every(#"\b\d+\b"#, in: later[0]).allSatisfy({ Int($0[0]) == n + 1 }) else { return nil }
                        extra = true
                        about = about.replacingOccurrences(of: later[0], with: " ")
                    }
                    var sized = Set([n]); if extra { sized = [n + 1] }
                    let digits = Words.every(#"\d+"#, in: about).compactMap { Int($0[0]) }
                    // "the mean of 5 numbers", with four of them given: one is left to find.
                    if !extra, digits == [n + 1], run.letter == nil { extra = true; sized = [n + 1] }
                    guard digits.allSatisfy(sized.contains), !Words.has(#"\b(?:other|remaining|first|last|of the numbers are|both|smallest|largest|each)\b"#, about) else { return nil }
                    facts.append((DataLists.kind(fact[1]), value, extra))
                }
                // "Four of the numbers are §": only some of them, unless the one that's left is what's found.
                if !extra, Words.has(#"\d+ of (?:the|these|those|his|her|their)\b"#, ledger.rest) { return nil }
                // "5 numbers have a …"
                if extra || run.letter != nil { counts.insert(run.items.count + (extra ? 1 : 0)) }
                var left = ledger.rest
                if extra { left = left.replacingOccurrences(of: #"\b(?:the first|the other|of (?:the|these)|have|has|or included|the list|the)\b"#, with: " ", options: [.regularExpression, .caseInsensitive]) }
                left = left.replacingOccurrences(of: #"\bfirst \d+\b"#, with: " \(n) ", options: .regularExpression)
                guard !Words.has(DataLists.changing, left) else { return nil }
                for digits in Words.every(#"(?<![\w§.])\d+(?:\.\d+)?(?![\w§])"#, in: left) { guard let size = Int(digits[0]), counts.contains(size) else { return nil } }
                known.formUnion(Words.stems(left))
                _ = index
            }

            // A letter in the list, found from what's said.
            if let letter = run.letter {
                guard !extra, facts.count == 1 else { return nil }
                guard let found = solve(run, facts[0], isOrdered: isOrdered, end: end) else { return nil }
                guard asks.count == 1 else { return nil }
                if Words.has("^(?:\(DataLists.asking))? ?(?:is |are |was )?(?:the )?(?:possible )?(?:value of |number )?(?:\(letter)|the (?:missing|unknown|other|fourth|fifth|sixth|third|last) number)$", asks[0]) {
                    return checked(PlainAnswer.number(found.value, sum: found.sum, steps + found.steps, form: form, money: run.money, text: question), found.value)
                }
                // Another average of it, with the letter's value put in.
                guard let (stats, rest) = wanted(asks[0]), stats.count == 1, isGrounded(rest, known.union([letter]), counts: counts) else { return nil }
                run.items = run.items.compactMap { $0.at(found.value) }.map { Item(b: $0) }
                guard run.items.count == n, let worked = DataLists.work(stats[0], run.items.map(\.b)) else { return nil }
                return checked(PlainAnswer.number(worked.value, sum: worked.sum, steps + found.steps + [Step("Find \(letter)", "", [MathLine(found.sum, PlainAnswer.decimal(found.value))])] + worked.steps, form: form, money: run.money, text: question), worked.value)
            }

            // One number that isn't in the list yet.
            if extra {
                guard asks.count == 1, facts.count == 1, facts[0].stat == .mean,
                      Words.has(#"\b(?:the|his|her|their) (?:mark|score|time|result|points|number|total) (?:in|on|for|of) (?:the|his|her|their) (?:next|last|new|other|\d+th|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth) (?:test|game|match|race|round|week|day|paper|exam)\b|\b(?:the|this|his|her|their) (?:value of the |value of this )?(?:other|missing|extra|new|added|additional|unknown|last|next|remaining|\d+th|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|eleventh) (?:number|value|score|mark|age|result|one|person|sister|brother|child|friend|height|weight|mass|test|game|[a-z]+)\b|\b(?:this|the|that) number\b|\bnumber that\b"#, asks[0]),
                      !Words.has(#"\b(?:mean|median|mode|range|total|sum|difference|more than|than|percentage)\b"#, asks[0]), Words.every(#"\d+(?!th)"#, in: asks[0].replacingOccurrences(of: #"\d+th"#, with: "", options: .regularExpression)).isEmpty,
                      let all = facts[0].value * Rational(n + 1) else { return nil }
                var total = Rational(0)
                for item in run.items { guard let next = total + item.b else { return nil }; total = next }
                guard let value = all - total else { return nil }
                let sum = PlainAnswer.decimal(facts[0].value) * .integer(n + 1) - .add(run.items.map { PlainAnswer.decimal($0.b) })
                let lead = [Step("Find the total", "The mean times how many there are is the total of all \(n + 1).", [MathLine(PlainAnswer.decimal(facts[0].value) * .integer(n + 1), PlainAnswer.decimal(all))]),
                            Step("Take away the ones that are known", "What's left is the one to find.")]
                return checked(PlainAnswer.number(value, sum: sum, lead, form: form, money: run.money, text: question), value)
            }

            // (Something true said about the whole list tells nothing new.)
            guard facts.allSatisfy({ fact in !changed && DataLists.work(fact.stat, run.items.map(\.b))?.value == fact.value }) else { return nil }
            var values = run.items.map(\.b)
            // Each sentence that asks, for the averages it wants.
            var stats: [Stat] = [], isGap = false, isMore: (Stat, Stat)?
            for ask in asks {
                var ask = ask
                // "in 10 years' time": everyone is that much older.
                if let later = Words.groups(#"\bin (\d+) (?:years|year)'?s?'? time\b"#, in: ask), let years = Int(later[1]), Words.has(#"\bages?\b|\byears old\b"#, question), asks.count == 1, !changed {
                    ask = ask.replacingOccurrences(of: later[0], with: " ")
                    values = values.compactMap { $0 + Rational(years) }
                    steps.append(Step("Make everyone \(years) years older", "Add \(years) to each age.", [MathLine(.symbol(values.map(PlainAnswer.written).joined(separator: ", ")))]))
                }
                if changed || Words.has(#"\bnew\b"#, ask) { guard changed else { return nil }; ask = ask.replacingOccurrences(of: #"\b(?:new|now)\b|\bof the remaining numbers\b"#, with: " ", options: [.regularExpression, .caseInsensitive]) }
                // The list in the same sentence says what it is itself.
                let isHere = ask.contains("§")
                if isHere { ask = ask.replacingOccurrences(of: #" ?:? ?§\d§"#, with: "", options: .regularExpression) }
                // Only some of the numbers: "of the prime numbers", "of the numbers greater than 5".
                if let some = Words.groups(#"\b(?:of|for) (?:all )?(?:the |these )?((?:[a-z]+ )?(?:even|odd|prime|square|cube|triangular)(?: numbers?)?|(?:numbers|values) (?:that are |which are )?(?:greater|less|more|bigger|smaller|above|below|over|under|at least|at most)\b[^§]*?)(?: (?:in|from|on) (?:the|this) (?:list|set|data))?$"#, in: ask) {
                    let whole = values.compactMap { $0.isInteger ? $0.numerator : nil }
                    guard whole.count == values.count, asks.count == 1, let event = NumberEvents.read(some[1].replacingOccurrences(of: "numbers", with: "number"), among: whole) else { return nil }
                    values = whole.filter(event.holds).map { Rational($0) }
                    guard values.count >= 1 else { return nil }
                    ask = ask.replacingOccurrences(of: some[0], with: " ")
                    steps.append(Step("Pick them out", "Only the ones it asks about.", [MathLine(.symbol(values.map(PlainAnswer.written).joined(separator: ", ")))]))
                }
                guard let (found, rest) = wanted(ask) else { return nil }
                if found.count == 2, asks.count == 1, let more = Words.groups(#"\bhow much (?:greater|more|bigger|larger|higher|less|lower|smaller) is the ¤? ?(?:[a-z]+ )?than the\b"#, in: "how much " + rest) ?? Words.groups(#"\b(greater|more|bigger|larger|higher|less|lower|smaller)\b[^.]*\bthan\b"#, in: rest) {
                    isMore = Words.has(#"\b(?:less|lower|smaller)\b"#, more[0]) ? (found[1], found[0]) : (found[0], found[1])
                    continue
                }
                if found.count == 2, Words.has(#"\bdifference between\b"#, rest) {
                    isGap = true
                    guard asks.count == 1, isGrounded(rest.replacingOccurrences(of: #"\b(?:the )?(?:positive )?difference between\b"#, with: " ", options: [.regularExpression, .caseInsensitive]), known, counts: counts) else { return nil }
                    stats = found
                    continue
                }
                // Otherwise every word has to have been said about it.
                // (Something else asked for beside the averages: "the mean and the third number of §".)
                if isHere { guard !Words.has(#"\band (?:the |its |their |then )*(?!of\b|for\b|the\b|its\b|their\b|then\b)[a-z]{3,}"#, rest), !Words.has(#"\b(?:squares?|cubes?|reciprocals?|multiples?|factors?|primes?|roots?|digits?|products?|powers?|logs?|largest|smallest|highest|lowest)\b"#, rest),  !Words.has(DataLists.changing, rest), !Words.has(#"\b(?:first|last|each|every|even|odd|prime|square|two|both|between|only|middle|positive|negative)\b"#, rest) else { return nil }
                    for digits in Words.every(#"(?<![\w§.])\d+(?:\.\d+)?(?![\w§])"#, in: rest) { guard let size = Int(digits[0]), counts.contains(size) else { return nil } }
                } else { guard isGrounded(rest, known, counts: counts) else { return nil } }
                stats += found
            }
            if let (a, b) = isMore { stats = [a, b] }
            guard !stats.isEmpty, Set(stats).count == stats.count else { return nil }
            // A list that runs evenly up a scale, 0 10 20 … 150, is an axis: only a list that's said to be one counts.
            if values.count >= 6, !Words.has(#"\bnumbers?\b|\blist\b|\bscores?\b|\bmarks?\b|\bages?\b|\bdata\b|\bvalues?\b"#, question), !question.contains(",") {
                let sorted = values.sorted(), gaps = Set(zip(sorted.dropFirst(), sorted).compactMap { $0 - $1 })
                if gaps.count == 1 { return nil }
            }
            let worked = stats.map { DataLists.work($0, values) }
            if isGap || isMore != nil {
                guard let a = worked[0], let b = worked[1], let gap = a.value - b.value, isMore == nil || !gap.numerator.signum().isNegative else { return nil }
                let isTurned = gap.numerator < 0
                let lead = steps + [Step("Find the \(stats[0].rawValue)", a.steps.last?.explanation ?? "", [MathLine(a.sum, PlainAnswer.decimal(a.value))]), Step("Find the \(stats[1].rawValue)", b.steps.last?.explanation ?? "", [MathLine(b.sum, PlainAnswer.decimal(b.value))]),
                                    Step("Take the smaller from the bigger", "The difference is how far apart the two are.")]
                let size = isTurned ? gap.negated : gap
                let sum = isTurned ? PlainAnswer.decimal(b.value) - PlainAnswer.decimal(a.value) : PlainAnswer.decimal(a.value) - PlainAnswer.decimal(b.value)
                return checked(PlainAnswer.number(size, sum: sum, lead, form: form, money: run.money, unit: shownUnit(run), text: question), size)
            }
            if stats.count == 1 {
                guard let only = worked[0] else { return nil }
                return checked(PlainAnswer.number(only.value, sum: only.sum, steps + only.steps, form: form, money: run.money, unit: shownUnit(run), text: question), only.value)
            }
            // Several at once: each with its name.
            var said: [String] = [], lead = steps
            for (stat, one) in zip(stats, worked) {
                guard let one, let shown = form.rounded(one.value) else { return nil }
                said.append("\(stat.rawValue) \(run.money.map { money(shown, $0) } ?? PlainAnswer.written(shown))")
                lead.append(Step("Find the \(stat.rawValue)", one.steps.map(\.explanation).filter { !$0.isEmpty }.joined(separator: " "), (one.steps.first?.lines ?? []) + [MathLine(one.sum, PlainAnswer.decimal(one.value))]))
            }
            return choices.isEmpty ? PlainAnswer.words(stats.map(\.rawValue).joined(separator: ", "), said.joined(separator: ", "), lead) : nil
        }

        func money(_ value: Rational, _ sign: String) -> String { value.isInteger ? "\(sign)\(value.numerator)" : sign + String(format: "%.2f", value.double) }

        /// The letter's value from one thing that's said about the list.
        func solve(_ run: Run, _ fact: (stat: Stat, value: Rational, now: Bool), isOrdered: Bool, end: String?) -> (value: Rational, sum: Expr, steps: [Step])? {
            let letter = run.letter!, n = run.items.count
            let d = PlainAnswer.decimal
            func term(_ item: Item) -> Expr {
                let front: Expr = item.a == Rational(1) ? .symbol(letter) : .multiply([d(item.a), .symbol(letter)])
                return item.isKnown ? d(item.b) : (item.b.isZero ? front : .add([front, d(item.b)]))
            }
            let unknown = run.items.filter { !$0.isKnown }
            guard !unknown.isEmpty else { return nil }
            switch fact.stat {
            case .mean:
                var a = Rational(0), b = Rational(0)
                for item in run.items { guard let x = a + item.a, let y = b + item.b else { return nil }; a = x; b = y }
                guard !a.isZero, let total = fact.value * Rational(n), let left = total - b, let value = left / a else { return nil }
                var steps = [Step("Find the total", "The mean times how many there are is the total of all \(n).", [MathLine(d(fact.value) * .integer(n), d(total))]),
                             Step("Take away what's known", "The numbers that are known come to \(PlainAnswer.written(b)).", [MathLine(a == Rational(1) ? .symbol(letter) : .multiply([d(a), .symbol(letter)]), d(total) - d(b))]).hinted(nil, "Add up everything that isn't \(letter), then take that from the total.")]
                if a != Rational(1) { steps.append(Step("Divide by \(PlainAnswer.written(a))", "That leaves \(letter) on its own.")) }
                let sum = a == Rational(1) ? d(total) - d(b) : PlainAnswer.over(d(total) - d(b), d(a))
                return (value, sum, steps)
            case .median:
                guard unknown.count == 1, unknown[0].a == Rational(1), unknown[0].b.isZero, let at = run.items.firstIndex(where: { !$0.isKnown }) else { return nil }
                if isOrdered {
                    let middle = n % 2 == 1 ? [n / 2] : [n / 2 - 1, n / 2]
                    guard middle.contains(at) else { return nil }
                    var value = fact.value, sum = d(value)
                    var steps = [Step("Find the middle", "They're in order, so the median is the middle one: \(letter).").hinted(nil, "They're in order already. Which one has as many before it as after it?")]
                    if middle.count == 2 {
                        let other = run.items[middle[0] == at ? middle[1] : middle[0]].b
                        guard let both = fact.value * Rational(2), let rest = both - other else { return nil }
                        value = rest; sum = .integer(2) * d(fact.value) - d(other)
                        steps = [Step("Find the middle", "They're in order, so the median is halfway between the middle two: \(letter) and \(PlainAnswer.written(other)).", [MathLine(.symbol("(\(Format.text(term(run.items[middle[0]]))) + \(Format.text(term(run.items[middle[1]]))))∕2"), d(fact.value))]),
                                 Step("Double it and take the other away", "Halfway is the two added and then halved, so doubling gives what they add up to.")]
                    }
                    // It has to sit where it's written.
                    let filled = run.items.compactMap { $0.at(value) }
                    guard filled == filled.sorted() else { return nil }
                    return (value, sum, steps)
                }
                let others = run.items.filter(\.isKnown).map(\.b).sorted()
                if n % 2 == 1 {
                    guard others.count >= 2, others[n / 2 - 1] < fact.value, fact.value < others[n / 2] else { return nil }
                    return (fact.value, d(fact.value), [Step("Put them in order", "None of the others is \(PlainAnswer.written(fact.value)), so the middle one has to be \(letter).", [MathLine(.symbol(others.map(PlainAnswer.written).joined(separator: ", ")))])])
                }
                let c = others.count / 2
                guard let both = fact.value * Rational(2), let value = both - others[c], c == 0 || others[c - 1] < value, c + 1 >= others.count || value < others[c + 1] else { return nil }
                return (value, .integer(2) * d(fact.value) - d(others[c]), [Step("Put them in order", "The median is halfway between the middle two: \(letter) and \(PlainAnswer.written(others[c])).", [MathLine(.symbol(others.map(PlainAnswer.written).joined(separator: ", ")))]), Step("Double it and take the other away", "Halfway is the two added and then halved, so doubling gives what they add up to.")])
            case .range:
                guard unknown.count == 1, unknown[0].a == Rational(1), unknown[0].b.isZero, let at = run.items.firstIndex(where: { !$0.isKnown }) else { return nil }
                let others = run.items.filter(\.isKnown).map(\.b).sorted()
                guard let low = others.first, let high = others.last, let up = low + fact.value, let down = high - fact.value, let gap = high - low, gap < fact.value else { return nil }
                var end = end
                if isOrdered, end == nil { end = at == n - 1 ? "high" : (at == 0 ? "low" : nil) }
                guard let end else { return nil }
                return end == "high" ? (up, d(low) + d(fact.value), [Step("Use what the range is", "The range is the largest take away the smallest, so the largest is the smallest add the range.")])
                    : (down, d(high) - d(fact.value), [Step("Use what the range is", "The range is the largest take away the smallest, so the smallest is the largest take away the range.")])
            default:
                return nil
            }
        }

        // MARK: Lists with names

        /// "Boys: 12, 15, 18. Girls: 11, 14, 19. Work out the range for the girls", or the difference between the two medians.
        func several() -> Problem? {
            guard asks.count == 1, runs.allSatisfy({ $0.letter == nil }), choices.isEmpty else { return nil }
            var known = names.reduce(Set<String>()) { $0.union($1) }, counts = Set(runs.map(\.items.count))
            counts.formUnion([runs.count])
            for sentence in told {
                let left = sentence.replacingOccurrences(of: #"§\d§"#, with: " ", options: .regularExpression)
                guard !Words.has(DataLists.changing, left) else { return nil }
                for digits in Words.every(#"(?<![\w§.])\d+(?:\.\d+)?(?![\w§])"#, in: left) { guard let size = Int(digits[0]), counts.contains(size) else { return nil } }
                known.formUnion(Words.stems(left))
            }
            // What only one list's sentence says is that list's name.
            let own = names.indices.map { index in names[index].subtracting(names.indices.filter { $0 != index }.reduce(Set<String>()) { $0.union(names[$1]) }).filter { Int($0) == nil } }
            guard own.allSatisfy({ !$0.isEmpty }), let (stats, rest) = wanted(asks[0]), Set(stats).count == 1 else { return nil }
            var asked = Set(Words.stems(rest))
            for one in Words.every(#"\b([A-Za-z]+) ([A-Z])\b(?!')"#, in: rest, exact: true) { asked.insert("\(one[1]) \(one[2])".lowercased()) }
            let meant = own.indices.filter { !own[$0].isDisjoint(with: asked) }
            let isGap = Words.has(#"\bdifference between\b"#, rest)
            let bare = rest.replacingOccurrences(of: #"\b(?:the )?(?:positive )?difference between\b"#, with: " ", options: [.regularExpression, .caseInsensitive])
            guard isGrounded(bare, known, counts: []) else { return nil }
            if isGap {
                guard runs.count == 2, meant.count == 2 || (meant.isEmpty && stats.count == 1), let a = DataLists.work(stats[0], runs[0].items.map(\.b)), let b = DataLists.work(stats[0], runs[1].items.map(\.b)), let gap = a.value - b.value else { return nil }
                let isTurned = gap.numerator < 0, size = isTurned ? gap.negated : gap
                func name(_ index: Int) -> String { Words.groups(#"([A-Za-z]+) ?:? ?§"#, in: told.first { $0.contains("§\(index + 1)§") } ?? "")?[1].lowercased() ?? (index == 0 ? "first list" : "second list") }
                let lead = [Step("Find the \(stats[0].rawValue) of the first list", a.steps.map(\.explanation).joined(separator: " "), (a.steps.first?.lines ?? []) + [MathLine(a.sum, PlainAnswer.decimal(a.value))]),
                            Step("Find the \(stats[0].rawValue) of the second list", "Do the same with the other list.", (b.steps.first?.lines ?? []) + [MathLine(b.sum, PlainAnswer.decimal(b.value))]), Step("Take the smaller from the bigger", "The difference is how far apart the two are.")]
                return PlainAnswer.number(size, sum: isTurned ? PlainAnswer.decimal(b.value) - PlainAnswer.decimal(a.value) : PlainAnswer.decimal(a.value) - PlainAnswer.decimal(b.value), lead, form: form, money: runs[0].money, text: question)
            }
            guard stats.count == 1, meant.count == 1, let one = DataLists.work(stats[0], runs[meant[0]].items.map(\.b)) else { return nil }
            return PlainAnswer.number(one.value, sum: one.sum, one.steps, form: form, money: runs[meant[0]].money, unit: shownUnit(runs[meant[0]]), text: question)
        }
    }
}

private extension Int { var isNegative: Bool { self < 0 } }
