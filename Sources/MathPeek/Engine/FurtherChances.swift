import Foundation

/// Two steps on from a plain binomial or normal chance: one event given another, the same chance for each of several ("find the probability that
/// all four are taller than 180 cm"), and how many of a crowd to expect. The plain question inside is put into words of its own and answered by
/// the rules for those, so that whatever they can't account for isn't answered here either.
enum FurtherChances {
    static func problem(_ question: StatsText, _ input: String) -> Problem? {
        guard input.count <= 700 else { return nil }
        return written(question, input) ?? ofTheMean(question, input) ?? approximated(question, input) ?? boundary(question, input) ?? cutOff(question, input) ?? conditional(question, input) ?? repeated(question, input) ?? expected(question, input)
    }

    // MARK: A plain chance, measured

    struct Measured {
        enum Kind { case binomial(Int, Expr), normal(Expr, Expr) }
        var kind: Kind, event: Chances.Event, letter: String, steps: [Step]

        /// The chance, to every figure there is.
        func value(_ event: Chances.Event) -> Double? {
            switch kind {
            case .binomial(let n, let p): return event.whole(n).map { Chances.binomial(n, Paper.size(p), from: $0.low, to: $0.high) }
            case .normal(let mean, let sd): return Chances.area(event, mean: mean, sd: sd, letter)?.value
            }
        }
    }

    /// Answers the question by the plain rules, and reads back which distribution it was and which event.
    static func measured(_ text: String) -> Measured? {
        guard let problem = Chances.plain(text), case .worded(let name, _) = problem.kind, let open = name.firstIndex(of: "("), name.hasPrefix("P("), name.hasSuffix(")") else { return nil }
        let inside = name[name.index(after: open)...].dropLast().replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "∕", with: "/")
        guard let letter = inside.first(where: { $0.isUppercase }).map(String.init), let event = Chances.Event(inside, of: letter), event.isPlain, !event.isOfMean else { return nil }
        let working = ([text] + problem.lead.flatMap { [$0.explanation] + $0.lines.flatMap { $0.parts.map(Format.text) } }).joined(separator: "\n").replacingOccurrences(of: "−", with: "-")
        func groups(_ pattern: String) -> [String]? {
            guard let regex = Patterns.expression(pattern: pattern), let match = regex.firstMatch(in: working, range: NSRange(working.startIndex..., in: working)) else { return nil }
            return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: working).map { String(working[$0]) } ?? "" }
        }
        if let m = groups(#"\#(letter) ?~ ?(?:B|Bin) ?\( ?(\d+) ?, ?(\d+(?:\.\d+)?(?:/\d+)?) ?\)"#), let n = Int(m[1]), let p = PaperText.value(m[2]) { return Measured(kind: .binomial(n, p), event: event, letter: letter, steps: problem.lead) }
        if let m = groups(#"\#(letter) ?~ ?N ?\( ?(-?\d+(?:\.\d+)?) ?, ?(\d+(?:\.\d+)?) ?(?:(²|\^ ?2) ?)?\)"#), let mean = PaperText.value(m[1]), let second = PaperText.value(m[2]), Paper.size(second) > 0 {
            return Measured(kind: .normal(mean, m[3].isEmpty ? Paper.worked(second.squareRoot()) : second), event: event, letter: letter, steps: problem.lead)
        }
        return nil
    }

    // MARK: Written another way

    /// "P(X is at least 5)" is P(X ≥ 5), and "P(X ≠ 3)" is all but P(X = 3).
    private static func written(_ question: StatsText, _ input: String) -> Problem? {
        var text = input, changed = false
        for (words, sign) in [("(?:at least|no less than|not less than|greater than or equal to)", "≥"), ("(?:at most|no more than|not more than|less than or equal to)", "≤"), ("(?:more than|greater than)", ">"), ("(?:less than|fewer than)", "<"), ("(?:exactly|equal to)", "=")] {
            let new = text.replacingOccurrences(of: #"(\bP ?\( ?[A-Z]) (?:is )?\#(words) (\d+(?:\.\d+)? ?\))"#, with: "$1 \(sign) $2", options: .regularExpression)
            if new != text { changed = true; text = new }
        }
        if changed { return Chances.plain(text).map { found in var problem = found; problem.text = input; return problem } }
        guard question.count(#"\bP ?\("#) == 1, let place = input.range(of: #"\bP ?\( ?[A-Z] ?(?:≠|!=) ?\d+ ?\)"#, options: .regularExpression) else { return nil }
        let same = input[place].replacingOccurrences(of: "!=", with: "=").replacingOccurrences(of: "≠", with: "=")
        guard let one = measured(input.replacingCharacters(in: place, with: same)), case .binomial = one.kind, let value = one.value(one.event) else { return nil }
        let name = "P(\(one.event.name))", other = name.replacingOccurrences(of: "=", with: "≠")
        return Chances.answer(other, 1 - value, one.steps + [Step("Take it from 1", "It's everything else, and all the probabilities add up to 1.", [MathLine(parts: [.symbol(other), .add([.one, .multiply([.minusOne, Chances.rough(value)])]), Chances.rough(1 - value)], relation: "≈")])], text: input)
    }

    /// X ~ N(50, 16), "a sample of 4 … the probability that the sample mean is greater than 52": P(X̄ > 52).
    private static func ofTheMean(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"~ ?N ?\("#), question.has(#"\b(?:sample mean|mean of (?:the|this) sample|mean of (?:these|the) \w+ (?:values|observations))\b"#), !question.has(#"\bP ?\(|[x̄X̄] ?[<>=]|\bhypothes\w*|\bsignificance\b"#) else { return nil }
        let text = inDigits(input)
        guard let regex = Patterns.expression(pattern: #"\b(?:the )?probability that (?:the )?(?:sample mean|mean of (?:the|this) sample|mean of (?:these|the) \w+ (?:values|observations)) (?:is |will be )?(greater than|more than|bigger than|larger than|above|exceeds|less than|smaller than|below|under) (-?\d+(?:\.\d+)?) ?(?=[.?]|$)"#, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let whole = Range(match.range, in: text), let way = Range(match.range(at: 1), in: text), let value = Range(match.range(at: 2), in: text) else { return nil }
        let sign = ["less than", "smaller than", "below", "under"].contains(text[way].lowercased()) ? "<" : ">"
        let one = text.replacingCharacters(in: whole, with: "P(X̄ \(sign) \(text[value]))").replacingOccurrences(of: #"\bsample of (\d+)(?: (?:values|observations|items))?(?: of X)?"#, with: "sample of size $1", options: [.regularExpression, .caseInsensitive])
        guard var problem = Chances.plain(one) else { return nil }
        problem.text = input
        return problem
    }

    /// X ~ B(25, 0.15): "the largest value of k such that P(X ≤ k) < 0.1". Each k's chance is one of the table's, and they only go one way.
    private static func boundary(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"~ ?(?:B|Bin) ?\("#), question.has(#"\b(?:largest|greatest|biggest|highest|smallest|least|lowest)\b"#), question.count(#"\bP ?\("#) == 1 else { return nil }
        var text = question
        text.dropForms()
        guard let who = text.takeCased(#"\b([A-Z]) ?~ ?(?:B|Bin) ?\( ?(\d{1,3}) ?, ?(\d*\.?\d+(?:/\d+)?) ?\)"#), let n = Int(who[2]), let p = PaperText.value(who[3]), n <= 200, Paper.size(p) > 0, Paper.size(p) < 1 else { return nil }
        guard let m = text.take(#"\b(largest|greatest|biggest|highest|smallest|least|lowest)(?: possible)? (?:(?:integer |whole number )?value of |integer |whole number )?(?-i:([a-z]))(?: (?:such that|for which|so that|where|with|satisfying))+ ?(?-i:P) ?\( ?(?-i:([A-Z])) ?([<>≤≥]) ?(?-i:([a-z])) ?\) ?([<>≤≥]) ?(0?\.\d+)(?!\d|\.\d)"#), m[2] == m[5], m[3] == who[1], let bound = Double(m[7].hasPrefix(".") ? "0" + m[7] : m[7]) else { return nil }
        text.drop(#"\b(?:find|write down|determine|state|calculate|work out|what|is|the|random|variable|discrete|given|that|has|distribution|where|and|of|for|a)\b"#)
        guard !text.isLeft(#"[A-Za-z0-9=<>≤≥]"#) else { return nil }
        let chance = Paper.size(p), wantsMost = ["largest", "greatest", "biggest", "highest"].contains(m[1].lowercased())
        func of(_ k: Int) -> Double {
            switch m[4] {
            case "≤": Chances.binomial(n, chance, from: 0, to: k)
            case "<": k == 0 ? 0 : Chances.binomial(n, chance, from: 0, to: k - 1)
            case "≥": Chances.binomial(n, chance, from: k, to: n)
            default: k == n ? 0 : Chances.binomial(n, chance, from: k + 1, to: n)
            }
        }
        func fits(_ k: Int) -> Bool { let value = of(k); return switch m[6] { case "<": value < bound; case "≤": value <= bound; case ">": value > bound; default: value >= bound } }
        let good = (0...n).filter(fits)
        // (The next one along has to be one that doesn't: at the end of them all, nothing's being found.)
        guard let k = wantsMost ? good.last : good.first, case let next = wantsMost ? k + 1 : k - 1, (0...n).contains(next), !fits(next), abs(of(k) - bound) > 1e-9, abs(of(next) - bound) > 1e-9 else { return nil }
        let sign = m[4], X = who[1], letter = m[2]
        return Paper.told(letter, [MathLine(.symbol(letter), .integer(k))], [Step("Try values from the cumulative table", "One is on the right side of \(m[7]) and the next isn't.", [Chances.line("P(\(X) \(sign) \(k))", of(k)), Chances.line("P(\(X) \(sign) \(next))", of(next))]), Step("Pick the one that works", "It has to be on the right side of \(m[7]).", [MathLine(.symbol(letter), .integer(k))])], text: input)
    }

    /// "40% of people are left-handed … Use a normal approximation to find the probability that fewer than 70 of the 200 are": the binomial it's in place
    /// of is read first, without those words, and then put the way the rule for approximations takes it.
    private static func approximated(_ question: StatsText, _ input: String) -> Problem? {
        let words = #"\b(?:(?:by |then |hence )?us(?:e|ing) )?(?:an? |the )?(?:suitable |appropriate )?(?:normal )?approximation(?: (?:to (?:find|calculate|work out|estimate)|to (?:the )?binomial(?: distribution)?(?: to (?:find|calculate|work out|estimate))?))?,?"#
        guard question.has(#"\bnormal approximation\b"#), !question.has(#"~|\bpoisson\b|\bhypothes\w*|\bsignificance\b"#), question.count(#"\bapproximat\w*"#) == 1 else { return nil }
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        var plain = input.replacingOccurrences(of: #"\n"#, with: " ", options: .regularExpression).replacingOccurrences(of: words, with: "find ", options: options)
        plain = plain.replacingOccurrences(of: #"\bfind +,? *(?:find|calculate|work out|estimate|determine)\b"#, with: "find", options: options)
        guard let one = measured(plain), case .binomial(let n, let p) = one.kind else { return nil }
        let chance = Paper.size(p), name = one.event.name
        // (Where neither tail's cut short: otherwise it isn't one to use.)
        guard Double(n) * chance >= 5, Double(n) * (1 - chance) >= 5, var problem = Chances.problem("\(one.letter) ~ B(\(n), \(Paper.text(p).replacingOccurrences(of: "∕", with: "/"))). Use a normal approximation to find P(\(name)).") else { return nil }
        problem.text = input
        return problem
    }

    // MARK: The value that cuts off so much

    /// A normal distribution that's known, and the value it's asked for: "20% take longer than k minutes", its quartiles, or an even spread about the mean
    /// ("P(50 − a < X < 50 + a) = 0.95").
    private static func cutOff(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bnormal|~ ?N ?\("#), !question.has(#"\b(?:sample|hypothes\w*|significance|given that [^.;¦]*(?:taller|longer|heavier)[^.;¦]*(?:taller|longer|heavier)|binomial|approximat\w*|two|both|independent\w*)\b"#) else { return nil }
        var text = question
        let N = #"((?<![\d.])-?\d+(?:\.\d+)?)(?!\d|\.\d)"#, unit = #"(?: ?(cm|mm|km|kg|mg|ml|litres?|hours?|minutes?|seconds?|years?|days?|marks?|points?|grams?|metres?|g|m|s|l)\b)?"#
        guard var ask = text.ask() else { return nil }
        // The mean and the spread.
        var mean: Expr?, sd: Expr?, units: [String] = [], X = "X"
        if let m = text.takeCased(#"\b([A-Z]) ?~ ?N ?\( ?"# + N + " ?, ?" + N + #" ?(\^2|²)? ?\)"#) {
            X = m[1]; mean = PaperText.value(m[2])
            sd = PaperText.value(m[3]).map { m[4].isEmpty ? Paper.worked($0.squareRoot()) : $0 }
        } else {
            if let m = text.take(#"\bmean(?: (?:height|weight|mass|length|time|score|mark|lifetime|life|volume|diameter|width|age|speed|content|contents))?(?: (?:of|is|=))? ?"# + N + unit) { mean = PaperText.value(m[1]); units.append(m[2]) }
            if let m = text.take(#"\bstandard deviation(?: (?:of|is|=))? ?"# + N + unit) { sd = PaperText.value(m[1]); units.append(m[2]) }
            else if let m = text.take(#"\bvariance(?: (?:of|is|=))? ?"# + N + #"(?: ?(cm|mm|km|kg|mg|ml|hours?|minutes?|seconds?|years?|days?|marks?|g|m|s|l) ?(?:\^2|²))?(?![\w²^])"#) { sd = PaperText.value(m[1]).map { Paper.worked($0.squareRoot()) }; units.append(m[2]) }
        }
        guard let mean, let sd, Paper.size(sd) > 0 else { return nil }
        let μ = Paper.size(mean), σ = Paper.size(sd)
        func shown(_ value: Double) -> String { Format.text(Chances.rough(value)) }
        func finish(_ name: String, _ value: Double, _ steps: [Step]) -> Problem? {
            let said = Set(units.filter { !$0.isEmpty })
            guard said.count <= 1, value.isFinite else { return nil }
            return Chances.answer(name, value, unit: said.first, steps, text: input)
        }
        /// x = μ + zσ, written out.
        func out(_ name: String, _ z: Double) -> MathLine {
            MathLine(parts: [.symbol(name), .add([Paper.shown(mean), .multiply([Chances.rough(z), Paper.shown(sd)])]), Chances.rough(μ + z * σ)], relation: "≈")
        }

        // Its quartiles.
        if let m = ask.take(#"^ ?(?:the |its )?(interquartile range|IQR|upper quartile|lower quartile)\b"#) {
            ask.drop(#"\b(?:of|the|these|this|times?|heights?|weights?|masses|lengths?|marks|scores|distribution|(?-i:[A-Z]))\b"#)
            guard !text.paper.hasNumbersLeft, !text.isLeft(#"[%=<>≤≥]"#), !ask.isLeft(#"[A-Za-z0-9]"#), let z = Chances.z(for: 0.75) else { return nil }
            let which = m[1].lowercased()
            if which == "upper quartile" { return finish("upper quartile", μ + z * σ, [Step("Three quarters are below it", "The z with 0.75 of the area to its left.", [Chances.line("z", z)]), Step("Use x = μ + zσ", "z counts how many standard deviations it is from the mean.", [out("Q₃", z)])]) }
            if which == "lower quartile" { return finish("lower quartile", μ - z * σ, [Step("A quarter is below it", "The z with 0.25 of the area to its left.", [Chances.line("z", -z)]), Step("Use x = μ + zσ", "z counts how many standard deviations it is from the mean.", [out("Q₁", -z)])]) }
            return finish("interquartile range", 2 * z * σ, [Step("Find the z-value of the upper quartile", "Three quarters of the area is to its left. The lower one is the same distance the other way.", [Chances.line("z", z)]), Step("Each quartile is zσ from the mean", "So the range between them is 2zσ.", [MathLine(parts: [.symbol("IQR"), .multiply([.two, Chances.rough(z), Paper.shown(sd)]), Chances.rough(2 * z * σ)], relation: "≈")])])
        }
        // "Find a such that P(…) = 0.95": what it's to be is part of the story.
        if let such = ask.rest.range(of: #"\b(?:such that|so that|for which|given that|if|where)\b"#, options: [.regularExpression, .caseInsensitive]) {
            text.rest += " " + ask.rest[such.upperBound...]
            ask.rest = String(ask.rest[..<such.lowerBound])
        }
        guard let wanted = ask.takeCased(#"^ ?(?:the )?(?:value of )?([a-z])\b"#)?[1], !["g"].contains(wanted), !ask.isLeft(#"[A-Za-z0-9]"#) else { return nil }

        // As far each side of the mean.
        if let m = text.takeCased(#"\bP ?\( ?"# + N + #" ?[-−] ?([a-z]) ?[<≤] ?([A-Z]) ?[<≤] ?"# + N + #" ?\+ ?([a-z]) ?\) ?= ?(0?\.\d+)"#) {
            guard m[2] == wanted, m[5] == wanted, m[3] == X, let low = PaperText.value(m[1]), let high = PaperText.value(m[4]), low == mean, high == mean, let p = Double(m[6].hasPrefix(".") ? "0" + m[6] : m[6]), p > 0, p < 1, let z = Chances.z(for: (1 + p) / 2) else { return nil }
            text.drop(#"\b(?:given|that|such|the|random|variable|has|distribution|is|for|which|where)\b"#)
            guard !text.paper.hasNumbersLeft, !text.isLeft(#"[=<>≤≥%]"#), !ask.isLeft(#"[=<>≤≥%]"#) else { return nil }
            return finish(wanted, z * σ, [Step("Use the area to the left", "It's the same each side of the mean, so half of what's left over is above \(Paper.text(mean)) + \(wanted).", [MathLine(parts: [.symbol("P(\(X) < \(Paper.text(mean)) + \(wanted))"), Chances.rough((1 + p) / 2)])]), Step("Find its z-value", "Look up the z that has that much of the area to its left.", [Chances.line("z", z)]), Step("Multiply z by σ", "z counts standard deviations, and \(wanted) is how far that is.", [MathLine(parts: [.symbol(wanted), .multiply([Chances.rough(z), Paper.shown(sd)]), Chances.rough(z * σ)], relation: "≈")])])
        }
        // "20% take longer than k minutes", "the probability that he takes longer than k minutes is 0.2"
        let than = #"(?: than)? "#, way = "(?:(" + ChanceStories.above + ")|(" + ChanceStories.under + "))"
        var share: Double?, isAbove = false, letter = ""
        if let m = text.take(#"\b(\d+(?:\.\d+)?) ?% (?:of |are |have |weigh |last |take )[^.;¦%\d]{0,60}?\b"# + way + than + #"(?-i:([a-z]))\b"# + unit) { share = Double(m[1]).map { $0 / 100 }; isAbove = !m[2].isEmpty; letter = m[4]; units.append(m[5]) }
        else if let m = text.take(#"\b(?:the )?probability (?:that|of) [^.;¦%\d]{0,70}?\b"# + way + than + #"(?-i:([a-z]))\b"# + unit + #" (?:is|=) ?(0?\.\d+)"#) { share = Double(m[5].hasPrefix(".") ? "0" + m[5] : m[5]); isAbove = !m[1].isEmpty; letter = m[3]; units.append(m[4]) }
        guard let share, share > 0, share < 1, letter == wanted, !text.paper.hasNumbersLeft, !text.isLeft(#"[%=<>≤≥]|\b(?:probability|quartile|median|percent\w*)\b"#), let z = Chances.z(for: isAbove ? 1 - share : share) else { return nil }
        let below = isAbove ? 1 - share : share
        return finish(letter, μ + z * σ, [Step("Use the area to the left", isAbove ? "\(shown(share)) is above \(letter), so the rest is below it." : "", [MathLine(parts: [.symbol("P(\(X) < \(letter))"), Chances.rough(below)])]), Step("Find its z-value", "Look up the z that has that much of the area to its left.", [Chances.line("z", z)]), Step("Use x = μ + zσ", "z counts how many standard deviations it is from the mean.", [out(letter, z)])])
    }

    // MARK: Given that

    private static func conditional(_ question: StatsText, _ input: String) -> Problem? {
        let text = question.text
        guard question.has(#"\bgiven that\b|\bP ?\([^()|]+\|[^()|]+\)"#), question.count(#"\bgiven\b"#) <= 1 else { return nil }
        let options: String.CompareOptions = [.regularExpression, .caseInsensitive]
        func groups(_ pattern: String) -> (all: Range<String.Index>, parts: [String])? {
            guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let all = Range(match.range, in: text) else { return nil }
            return (all, (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
        }
        let find = #"(?:hence |then )?(?:find|calculate|work out|determine|what is|write down|state|estimate)(?: the)?(?: conditional)?"#
        // The two events, in the words or the signs they're in.
        var story = "", first = "", second = ""
        if let m = groups(#"\b\#(find)(?: value of)? ?P ?\(([^()|]+)\|([^()|]+)\) ?[.?]?\s*$"#) { story = String(text[..<m.all.lowerBound]); first = m.parts[1]; second = m.parts[2] }
        else if let m = groups(#"\b\#(find) probability (?:that|of) ((?:[^.?;¦]|\.(?=\d))+?),? given that ((?:[^.?;¦]|\.(?=\d))+?)[.?]?\s*$"#) { story = String(text[..<m.all.lowerBound]); first = m.parts[1]; second = m.parts[2] }
        else if let m = groups(#"\bgiven that ((?:[^.?;¦]|\.(?=\d))+?),? \#(find) (?:probability (?:that|of) ((?:[^.?;¦]|\.(?=\d))+?)|P ?\(([^()|]+)\))[.?]?\s*$"#) { story = String(text[..<m.all.lowerBound]); second = m.parts[1]; first = m.parts[2].isEmpty ? m.parts[3] : m.parts[2] }
        else { return nil }
        guard !story.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        func ask(_ event: String) -> String {
            let plain = event.trimmingCharacters(in: .whitespaces)
            let isSigns = plain.range(of: #"^(?:-?[\d.]+ ?[<≤] ?)?[A-Z] ?[<>=≤≥] ?-?[\d.]+(?:/\d+)?$"#, options: .regularExpression) != nil
            return story + (isSigns ? " Find P(\(plain))." : " Find the probability that \(plain).")
        }
        // (The same distribution for both, and neither may bring in one of its own.)
        guard story.range(of: PaperText.asking + #"\b.*[.?]"#, options: options) == nil || story.range(of: #"\?"#) == nil, let a = measured(ask(first)), let b = measured(ask(second)), a.letter == b.letter else { return nil }
        let X = a.letter
        var both: String, whole: Double, chance: Double
        switch (a.kind, b.kind) {
        case (.binomial(let n, let p), .binomial(let m, let q)):
            guard n == m, p == q, let one = a.event.whole(n), let two = b.event.whole(n) else { return nil }
            let low = max(one.low, two.low), high = min(one.high, two.high)
            guard low <= high else { return nil }
            whole = Chances.binomial(n, Paper.size(p), from: two.low, to: two.high); chance = Chances.binomial(n, Paper.size(p), from: low, to: high)
            both = low == high ? "\(X) = \(low)" : (low == 0 ? "\(X) ≤ \(high)" : (high == n ? "\(X) ≥ \(low)" : "\(low) ≤ \(X) ≤ \(high)"))
        case (.normal(let mean, let sd), .normal(let other, let spread)):
            guard mean == other, sd == spread, !a.event.isPoint, !b.event.isPoint else { return nil }
            func size(_ end: Chances.Event.End?) -> Double? { if case .number(let value)? = end { Paper.size(value) } else { nil } }
            let lows = [size(a.event.low), size(b.event.low)].compactMap { $0 }, highs = [size(a.event.high), size(b.event.high)].compactMap { $0 }
            func text(_ x: Double) -> String { Format.text(.number(.real(x))) }
            let low = lows.max(), high = highs.min()
            guard low != nil || high != nil, low ?? -.infinity < high ?? .infinity else { return nil }
            func below(_ x: Double?) -> Double? { x.map { Chances.below(($0 - Paper.size(mean)) / Paper.size(sd)) } }
            guard let share = b.value(b.event) else { return nil }
            whole = share; chance = (below(high) ?? 1) - (below(low) ?? 0)
            both = low.map { l in high.map { "\(text(l)) < \(X) < \(text($0))" } ?? "\(X) > \(text(l))" } ?? "\(X) < \(text(high!))"
        default: return nil
        }
        guard whole > 0, chance > 0, chance < whole - 1e-12 else { return nil }
        let bar = "P(\(a.event.name) | \(b.event.name))", value = chance / whole
        var steps = b.steps
        steps.append(Step("Both have to happen", "\(a.event.name) and \(b.event.name) together mean \(both).", [Chances.line("P(\(both))", chance)]))
        steps.append(Step("Divide by the chance of what's given", "P(A given B) = P(A and B) ÷ P(B).", [MathLine(parts: [.symbol(bar), .multiply([Chances.rough(chance), .power(Chances.rough(whole), .minusOne)]), Chances.rough(value)], relation: "≈")]))
        return Chances.answer(bar, value, steps, text: input)
    }

    // MARK: The same for each of several

    private static let numbers = ["one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10", "eleven": "11", "twelve": "12"]
    private static let verbs = ["are": "is", "have": "has", "contain": "contains", "weigh": "weighs", "last": "lasts", "take": "takes", "score": "scores", "exceed": "exceeds", "measure": "measures", "cost": "costs", "live": "lives", "run": "runs", "wait": "waits",
                                "took": "takes", "weighed": "weighs", "scored": "scores", "lasted": "lasts", "had": "has", "were": "is", "waited": "waits", "spent": "spends", "spend": "spends"]
    private static let verb = #"(?:is|are|has|have|contains?|weighs?|lasts?|takes?|scores?|exceeds?|measures?|costs?|lives?|runs?|waits?|took|weighed|scored|lasted|had|were|waited|spends?|spent)"#

    /// "are taller than 180 cm" of one of them: "is taller than 180 cm".
    private static func forOne(_ said: String) -> String {
        var words = said.trimmingCharacters(in: .whitespaces).components(separatedBy: " ")
        if let first = words.first?.lowercased(), let one = verbs[first] { words[0] = one }
        return words.joined(separator: " ")
    }

    private static func inDigits(_ text: String) -> String {
        numbers.reduce(text) { $0.replacingOccurrences(of: #"\b\#($1.key)\b"#, with: $1.value, options: [.regularExpression, .caseInsensitive]) }
    }

    private static func repeated(_ question: StatsText, _ input: String) -> Problem? {
        var text = question
        // "Find the probability that, in a box of 6 eggs, exactly 2 are…": the box is said first.
        text = StatsText.piece(text.text.replacingOccurrences(of: #"\b(find|calculate|work out|determine|what is) (?:the )?probability that,? (?:in|for|of|from|out of) (?:a|any) (?:random |randomly chosen |randomly selected )?(?:sample|group|batch|box|pack|packet|bag|crate|tray|set|selection|team|carton) of (\d+|two|three|four|five|six|eight|ten|twelve)( [a-z-]+)?( chosen at random| selected at random)?,? (?=(?:exactly|at least|at most|more than|fewer than|less than|no more than|only|just|all|none|every|\d|one|two|three|four)\b)"#, with: "A random sample of $2$3 is taken. $1 the probability that ", options: [.regularExpression, .caseInsensitive]))
        guard !text.has(#"\b(?:given that|without replac|mean of (?:the|a|this) sample|sample mean|approximat\w*|first|next|until|hypothes\w*|significance|total|combined|sum)\b"#), let ask = text.ask() else { return nil }
        var story = PaperText.piece(inDigits(text.rest))
        // How many are taken.
        let chosen = #"(?: (?:are|is|were))?(?: (?:then|now|also|each|independently|randomly))*(?: (?:chosen|selected|picked|taken|measured|weighed|tested|bought|inspected|examined))(?: (?:independently|randomly|at random|from [^.;¦]{3,40}?))*(?=[ .;,¦]|$)"#
        guard let sample = story.take(#"\b(?:needs|uses|requires) (\d+)(?: of (?:these|them|the))?(?: [a-z-]+){1,2}(?= ?[.;,¦])"#) ?? story.take(#"\b(?:a |the )?(?:random )?(?:sample|group|batch|selection) of (\d+)(?: (?:[a-z-]+ ){0,2}?[a-z-]+)??"# + chosen) ?? story.take(#"(?:^|(?<=[.;¦] )|(?<=^ ))(\d+)(?: (?:of (?:these|the|them) )?(?:[a-z-]+ ){0,2}?[a-z-]+)??"# + chosen), let n = Int(sample[1]), (2...200).contains(n) else { return nil }
        // Of how many it has to be so, and what.
        var asked = PaperText.piece(inDigits(ask.text))
        guard asked.take(#"^ ?(?:the )?probability that\b"#) != nil else { return nil }
        let them = #"(?: of (?:the|these|those|them|this sample|the sample))?(?: (\d+))?(?: (?!\#(verb)\b)[a-z-]+){0,2}? (?=\#(verb)\b)"#
        var count: Count?
        if let m = asked.take(#"^[ ¦]*(?:all|both|every one|each)"# + them) {
            guard m[1].isEmpty || Int(m[1]) == n, !m[0].lowercased().contains("both") || n == 2 else { return nil }
            count = Count(low: n, high: n)
        } else if let m = asked.take(#"^[ ¦]*(?:none|neither)"# + them) {
            guard m[1].isEmpty || Int(m[1]) == n, !m[0].lowercased().contains("neither") || n == 2 else { return nil }
            count = Count(low: 0, high: 0)
        } else {
            // (Only the number at the start: the "more than 505 g" after it is about each one.)
            guard let many = asked.take(#"^[ ¦]*((?:(?:exactly|precisely|only|just|at least|at most|more than|fewer than|less than|no more than|no fewer than) )?\d+(?: or (?:more|fewer|less))?)(?= )"#) else { return nil }
            var said = many[1]
            guard let found = Count(&said), !said.contains(where: \.isNumber), let m = asked.take(#"^[ ¦]*"# + them.replacingOccurrences(of: "(?: of", with: "(?: ?of")), m[1].isEmpty || Int(m[1]) == n else { return nil }
            count = found
        }
        guard let count, let range = count.range(n) else { return nil }
        let predicate = asked.rest.trimmingCharacters(in: CharacterSet(charactersIn: " .?¦"))
        // (The rest is about each one of them: a second count in it would be another question.)
        guard !predicate.isEmpty, predicate.range(of: #"\b(?:and the (?:other|rest)|respectively|each other)\b"#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        guard let one = measured(story.rest.replacingOccurrences(of: "¦", with: "") + " Find the probability that it " + forOne(predicate) + "."), let p = one.value(one.event), p > 0, p < 1 else { return nil }
        let value = Chances.binomial(n, p, from: range.low, to: range.high), name = "P(\(count.name("Y")))", shown = Format.text(Chances.rough(p))
        var steps = one.steps
        steps.append(Step("Now the \(n) of them", "Each has the same chance, so the number of them is binomial. Call it Y.", [MathLine(.symbol("Y ~ B(\(n), \(shown))"))]))
        func row(_ r: Int) -> MathLine { MathLine(parts: [.symbol("P(Y = \(r))"), .multiply((r == 0 || r == n ? [] : [Chances.ways(n, r)]) + (r == 0 ? [] : [.power(Chances.rough(p), .integer(r))]) + (r == n ? [] : [.power(Chances.rough(1 - p), .integer(n - r))])), Chances.rough(Chances.binomial(n, p, r))], relation: "≈") }
        if range.low == range.high { steps.append(Step("Work out the chance", "Use the binomial formula with the chance you've just found.", [row(range.low)])) }
        else if range.low == 1, range.high == n { steps.append(Step("Find the chance of none, and take it from 1", "At least one is everything except none.", [row(0), MathLine(parts: [.symbol(name), .add([.one, .multiply([.minusOne, Chances.rough(1 - value)])]), Chances.rough(value)], relation: "≈")])) }
        else { steps.append(Step("Add up the chances", "From a calculator, or one at a time.", (range.high - range.low < 6 ? (range.low...range.high).map(row) : []) + [Chances.line(name, value)])) }
        return Chances.answer(name, value, steps, text: input)
    }

    // MARK: How many to expect

    private static func expected(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\bexpect(?:ed)?\b"#), question.has(#"\bhow many\b|\bexpected number\b"#), question.has(#"\bnormally distributed\b|\bnormal distribution\b|~ ?N ?\("#) else { return nil }
        let text = inDigits(question.text)
        let crowd = #"(?:a |the |this )?(?:random )?(?:sample|box|bag|batch|crate|sack|group|school|population|delivery|consignment|tray|pack|packet|year group|set|field|orchard) of (\d+)(?: [a-z-]+){0,2}?"#
        let patterns = [#"\b(?:in|from|out of|of) \#(crowd),? how many (?:[a-z-]+ ){0,2}?(?:would|do|should|can) (?:you|we|he|she|they|be) (?:expect|expected)(?: there)? to (?:be )?((?:[^.?;¦]|\.(?=\d))+)[.?]?\s*$"#,
                        #"\b(?:find|calculate|work out|estimate) (?:the )?expected number of (?:[a-z-]+ ){1,3}?(?:in|from|out of) \#(crowd) (?:that|which|who|with)(?: a (?:mass|height|length|weight|time))? ((?:[^.?;¦]|\.(?=\d))+)[.?]?\s*$"#]
        for pattern in patterns {
            guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let all = Range(match.range, in: text), let size = Range(match.range(at: 1), in: text), let said = Range(match.range(at: 2), in: text), let n = Int(text[size]), n > 1 else { continue }
            var predicate = forOne(String(text[said]))
            if predicate.range(of: "^" + verb + #"\b"#, options: [.regularExpression, .caseInsensitive]) == nil { predicate = "is " + predicate }
            guard let one = measured(String(text[..<all.lowerBound]) + " Find the probability that it " + predicate + "."), let p = one.value(one.event) else { return nil }
            let many = p * Double(n)
            return Paper.told("number", .integer(Int(many.rounded())), unit: nil, decimals: true, note: "It's \(Format.text(Chances.rough(many))) before rounding to a whole number.", one.steps + [Step("Multiply by how many there are", "Expect that share of them.", [MathLine(parts: [.multiply([Chances.rough(p), .integer(n)]), Chances.rough(many)], relation: "≈")])], text: input)
        }
        return nil
    }

    /// "A farmer picks 500 apples. Estimate the number with a mass less than 100 g": how many there are has a sentence of its own, or comes first in the question.
    static func ofACrowd(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:estimate|expect(?:ed)?|how many|number of|number (?:who|that|which|with))\b"#), question.has(#"\bnormally distributed\b|\bnormal distribution\b|~ ?N ?\("#), !question.has(#"\b(?:sample mean|mean of the sample|binomial|test|hypothes\w*|approximat\w*|least number|smallest number|given that)\b"#) else { return nil }
        func groups(_ pattern: String, _ text: String) -> (all: Range<String.Index>, parts: [String])? {
            guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let all = Range(match.range, in: text) else { return nil }
            return (all, (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
        }
        // The question: which of them are counted.
        var text = question.text
        let thing = #"(?: (?:of|the|these|those|them|his|her|their|its|all))*(?: (?!(?:who|that|which|with|would|will|do|did)\b)[a-z-]+){0,3}?"#
        let start = #"(?:^|(?<=[.;¦] )|(?<=[.;¦]  ))(?:hence,? |also,? )?(?:(?:in|from|out of|of) (?:a |the |this )?(?:[a-z ]{3,25} of )?(\d+)(?: (?:such|these|of the|of these))?(?: [a-z-]+){0,2},? )?(?:find|calculate|work out|estimate|determine|how|what is)(?: (?:an estimate (?:of|for)|the expected|the|expected))*(?: how)? (?:many|number)"#
        guard let ask = groups(start + thing + #" (?:(?:who|that|which|(?:would )?(?:you|we) (?:would )?expect to|(?:would|will|can|could|should)(?: be expected to)?|are expected to|did|do) )*(with |be |(?=\#(verb)\b))((?:[^.?;¦]|\.(?=\d))+)[.?]?[ ¦]*$"#, text) else { return nil }
        let link = ask.parts[2].lowercased()
        var predicate = ask.parts[3].trimmingCharacters(in: .whitespaces), crowd = Int(ask.parts[1])
        // ("With a mass less than 100 g", "to be shorter than 150 cm".)
        if !link.isEmpty { predicate = (link == "with " && predicate.lowercased().hasPrefix("a ") ? "has " : "is ") + predicate }
        text = String(text[..<ask.all.lowerBound])
        // How many there are: the one whole number in a sentence that says nothing else.
        let units = #"(?:cm|mm|km|kg|mg|ml|hours|minutes|seconds|years|days|weeks|months|marks|grams|kilograms|metres|litres|points|pounds|times|and)"#
        if let m = groups(#"(?<=^|[.;¦] |[.;¦]  )(?:[a-z'’-]+ ){0,7}?(\d+) (?!\#(units)\b)(?:[a-z-]+ )?(?:[a-z]{3,}s|people|men|women|children|fish|sheep)\b(?: [a-z'’-]+){0,8}? ?[.;¦]"#, text), groups(#"\b(?:mean|deviation|variance|probability|average|sample|test|group of|each)\b"#, m.parts[0]) == nil {
            guard crowd == nil, let n = Int(m.parts[1]) else { return nil }
            crowd = n
            text.replaceSubrange(m.all, with: "")
        }
        // "The heights of 300 students are normally distributed."
        if let m = groups(#"(?<=\b(?:of|for) )(?:a (?:group|batch|set) of )?(\d+) (?=[a-z ]{3,30}? (?:is|are|can be|may be) (?:modelled|normally|approximately|assumed))"#, text) {
            guard crowd == nil, let n = Int(m.parts[1]) else { return nil }
            crowd = n
            text.replaceSubrange(m.all, with: "")
        }
        guard let crowd, crowd > 1, let one = measured(text + " Find the probability that it " + forOne(predicate) + "."), let p = one.value(one.event) else { return nil }
        let many = p * Double(crowd)
        return Paper.told("number", .integer(Int(many.rounded())), unit: nil, decimals: true, note: "It's \(Format.text(Chances.rough(many))) before rounding to a whole number.", one.steps + [Step("Multiply by how many there are", "Expect that share of them.", [MathLine(parts: [.multiply([Chances.rough(p), .integer(crowd)]), Chances.rough(many)], relation: "≈")])], text: input)
    }
}
