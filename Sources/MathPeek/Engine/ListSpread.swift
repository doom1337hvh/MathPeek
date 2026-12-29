import Foundation

/// How spread out a list of numbers is: "Find the mean and standard deviation of 14, 17, 11, 20, 18, 16". A list is divided by n, the way the
/// formula sheets have it; an estimate from a sample is divided by n − 1, when that's asked for.
enum ListSpread {
    static func problem(_ question: StatsText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:variance|standard deviation)\b"#), input.count <= 400,
              !question.has(#"\b(?:distribut\w*|normal|binomial|poisson|probabilit\w*|frequenc\w*|table|class|grouped|cod(?:ed|ing)|combined|removed|added|adds?|extra|another|new|increased?|decreased?|multipl\w*|doubled|halved|outliers?|excluding|without|ignoring|except|regression|correlation|hypothes\w*|compare|weighted|within|respectively|both|each|sets|lists|sample mean|expected)\b|[=~<>≤≥Σ%|(]"#) else { return nil }
        var text = question
        let N = #"-?\d+(?:\.\d+)?"#
        // The one list, with a unit after each number or after the last of them, or none.
        let unit = #"(?: ?(?:cm|mm|km|kg|ml|m|g|s|minutes?|mins?|seconds?|hours?|years?|marks?)\b)?"#
        text.dropForms()
        guard let list = text.take(#"(?<![\w.])"# + N + unit + #"(?:(?: ?[,;] ?(?:and )?| and | )"# + N + unit + #"){2,59}(?!\w|\.\d)"#)?.first, let regex = Patterns.expression(pattern: N) else { return nil }
        let numbers = regex.matches(in: list, range: NSRange(list.startIndex..., in: list)).compactMap { Range($0.range, in: list) }.compactMap { Rational.parse(String(list[$0])) }
        guard numbers.count >= 3 else { return nil }
        // How many there are, where that's said, has to be how many were read.
        let words = ["three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12]
        while let m = text.take(#"\b(\d+|\#(words.keys.sorted { $0.count > $1.count }.joined(separator: "|")))(?= (?:[a-z]+ ){0,2}?(?:values|observations|numbers|data|items|people|students|measurements|results|readings|pupils|children|boys|girls|men|women|days|times|scores|marks|games|plants|cars|runners|players|tests|friends|houses|families|adults|matches|weeks|months)\b)"#) {
            guard (Int(m[1]) ?? words[m[1].lowercased()]) == numbers.count else { return nil }
        }
        guard !text.paper.hasNumbersLeft else { return nil }

        // What's asked, and only that.
        guard let start = text.rest.range(of: PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let asked = String(text.rest[start.upperBound...])
        guard asked.range(of: PaperText.asking, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        var ask = StatsText.piece(asked)
        let isEstimate = ask.take(#"\b(?:an? |the )?unbiased (?:estimates? (?:of|for) )?(?:the )?|\bsample (?=variance|standard deviation)|\bestimates? (?:of|for) (?:the )?(?:population )?"#) != nil
        if isEstimate { ask.drop(#"\b(?:of|for) (?:the|this) population\b|\bpopulation(?= variance| standard deviation| mean)"#) }
        let wantsMean = ask.take(#"\bmean\b"#) != nil, wantsVariance = ask.take(#"\bvariance\b"#) != nil, wantsDeviation = ask.take(#"\bstandard deviation\b"#) != nil
        guard wantsVariance || wantsDeviation, !ask.isLeft(#"\b(?:median|mode|range|quartiles?|if|when|estimate|total|sum|difference|percentage|population)\b"#), !text.has(#"\b(?:median|mode|range|quartiles?)\b"#) else { return nil }

        // The working, exact all the way to the root.
        let n = Expr.integer(numbers.count), values = numbers.map { Expr.number(.exact($0)) }
        let total = Paper.worked(.add(values)), squares = Paper.worked(.add(values.map { .power($0, .two) }))
        let mean = Paper.worked(total / n), left = Paper.worked(squares - total * total / n)
        let variance = Paper.worked(left / (isEstimate ? Expr.integer(numbers.count - 1) : n)), deviation = Paper.worked(variance.squareRoot())
        guard Paper.size(variance) >= 0, mean.number != nil else { return nil }
        func seen(_ value: Expr) -> Expr { Engine.presentNumber(value, decimals: true).0 }
        func result(_ name: String, _ value: Expr) -> MathLine { MathLine(.symbol(name), seen(value), relation: value.number?.rational.map(PaperText.stops) == true ? "=" : "≈") }
        let square = isEstimate ? "s²" : "σ²", root = isEstimate ? "s" : "σ"
        // (The first few of a long list, and dots.)
        let few: [Expr] = values.prefix(numbers.count <= 6 ? 6 : 3).map { .power(Paper.shown($0), .two) } + (numbers.count <= 6 ? [] : [.symbol("…")])
        var steps = [Step("Find the mean", "Add them up and divide by how many there are, \(numbers.count).", [MathLine(parts: [.symbol("x̄"), .multiply([Paper.shown(total), .power(n, .minusOne)]), seen(mean)], relation: mean.number?.rational.map(PaperText.stops) == true ? "=" : "≈")]),
                     Step("Add up the squares", "Square each number, then add.", [MathLine(.symbol("Σx²"), .add(few), Paper.shown(squares))])]
        if isEstimate {
            steps.append(Step("Find the variance", "An estimate from a sample divides by n − 1, which is \(numbers.count - 1).", [MathLine(.symbol(square), .multiply([.add([Paper.shown(squares), .multiply([.minusOne, n, .power(seen(mean), .two)])]), .power(Expr.integer(numbers.count - 1), .minusOne)])), result(square, variance)]))
        } else {
            steps.append(Step("Find the variance", "It's the mean of the squares less the square of the mean.", [MathLine(.symbol(square), .add([.multiply([Paper.shown(squares), .power(n, .minusOne)]), .multiply([.minusOne, .power(seen(mean), .two)])])), result(square, variance)]))
        }
        if wantsDeviation { steps.append(Step("Take the square root", "The standard deviation is the square root of the variance.", [MathLine(.symbol(root), seen(variance).squareRoot()), result(root, deviation)])) }
        // (A calculator has both keys, and which one's wanted is the course's choice.)
        let other = Paper.worked(left / (isEstimate ? n : Expr.integer(numbers.count - 1)))
        let note = isEstimate ? nil : "If your course divides by n − 1, " + (wantsDeviation ? "s ≈ \(Format.text(Chances.rough(Paper.size(other).squareRoot())))." : "s² ≈ \(Format.text(Chances.rough(Paper.size(other)))).")
        var answers: [(name: String, symbol: String, value: Expr)] = []
        if wantsMean { answers.append(("mean", "x̄", mean)) }
        if wantsVariance { answers.append(("variance", square, variance)) }
        if wantsDeviation { answers.append(("standard deviation", root, deviation)) }
        if answers.count == 1 { return Paper.told(answers[0].name, answers[0].value, unit: nil, decimals: true, note: note, steps, text: input) }
        return Paper.told(answers.map(\.name).joined(separator: " and "), answers.map { result($0.symbol, $0.value) }, note: note, steps, text: input)
    }
}
