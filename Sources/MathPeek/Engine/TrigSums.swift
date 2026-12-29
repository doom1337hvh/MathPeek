import Foundation

/// A question that asks for more than one thing: "Express … in the form R sin(x + α). Hence solve …", "Find sin 45° and hence find cosec 45°".
/// Each part is read by itself, with what the question is told at the start, and every one has to come out.
enum TrigParts {
    private static let starts = #"(?:^|(?<=[.;?!:]) ?|,? and |, )(?:(?:hence|then|so|also|therefore|thus|now|and|next),? )*(?:(?:or )?otherwise,? )?(?=(?:find|solve|work out|calculate|evaluate|determine|state|write down|write|show|prove|verify|express|simplify|obtain|estimate|expand|sketch|draw|what is|what are|prove)\b)"#

    static func read(_ input: String) -> WordedTrig.Reading? {
        var text = input
        // "Find the height at 4 am and the time of the first low tide": the asking goes for both.
        let things = "(?:times?|heights?|depths?|lengths?|temperatures?|periods?|angles?|values?|area|perimeter|coordinates|radius|arc|number|maximum|minimum|greatest|least)"
        if let (range, parts) = WordedTrig.groups(#"\b(find|state|calculate|work out|determine|write down) (the (?:[^.;?](?!\band (?:the|its)\b))*?[^.;?])(?:,)? and (?=(?:the|its) (?:[a-z]+ ){0,2}\#(things)\b)"#, in: text), !parts[2].contains(" and ") {
            // "… and the first time at which this occurs": what occurs is what was asked for before it.
            var rest = String(text[range.upperBound...])
            if let back = WordedTrig.groups(#"\b(?:at|for) which (?:this|it) (?:first )?(?:occurs|happens)\b|\bwhen (?:this|it) (?:first )?(?:occurs|happens)\b"#, in: rest) { rest.replaceSubrange(back.range, with: "of \(parts[2])") }
            text = text[..<range.lowerBound] + "\(parts[1]) \(parts[2]). \(parts[1]) \(rest)"
        }
        guard let regex = Patterns.expression(pattern: starts, options: [.caseInsensitive]) else { return nil }
        let places = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
        guard (2...5).contains(places.count) else { return nil }
        let told = String(text[..<places[0].lowerBound])
        var parts = places.indices.map { index in String(text[places[index].upperBound..<(index + 1 < places.count ? places[index + 1].lowerBound : text.endIndex)]) }
        // "Give your answers to 3 significant figures", at the end, is about all of them.
        if let last = parts.last, let (range, _) = WordedTrig.groups(#"\bgive (?:all |each |both )?(?:of )?(?:your |the )?answers\b[^.]*"#, in: last) {
            let ending = " " + last[range]
            parts = parts.indices.map { $0 == parts.count - 1 ? parts[$0] : parts[$0].trimmingCharacters(in: CharacterSet(charactersIn: " .,;")) + "." + ending }
        }
        // (What's only to be shown has no answer to give, and the parts after it say what they need.)
        let asked = parts.filter { !WordedTrig.has(#"^(?:show|prove|verify)\b"#, $0) }
        guard !asked.isEmpty else { return nil }
        var problems: [Problem] = []
        for part in asked {
            guard case .answer(let problem)? = WordedTrig.single((told + " " + part).trimmingCharacters(in: .whitespaces)) else { return nil }
            problems.append(problem)
        }
        if problems.count == 1 { return .answer(problems[0]) }
        guard Set(problems.map { $0.angles ?? .degrees }).count == 1 else { return nil }
        let unit = problems[0].angles ?? .degrees
        var answers: [MathLine] = [], steps: [Step] = [], close: [String] = [], notes: [String] = []
        for problem in problems {
            guard let solution = Engine.solve(problem, angles: unit), !solution.answers.isEmpty else { return nil }
            var lines = solution.answers
            // (A value by itself says whose it is.)
            if case .evaluate(let sum) = problem.kind, lines.count == 1, lines[0].parts.count == 1 { lines[0].parts.insert(sum, at: 0) }
            answers += lines
            steps += solution.steps
            if let approximation = solution.approximation { close.append(approximation.replacingOccurrences(of: #"^≈ "#, with: "", options: .regularExpression)) }
            if let note = solution.note, !note.hasPrefix("Solutions between") { notes.append(note) }
        }
        return MathSettings.$angles.withValue(unit) { WordedTrig.told(answers, steps, close: close.isEmpty ? nil : (close[0].contains("≈") ? "" : "≈ ") + close.joined(separator: ", "), note: notes.isEmpty ? nil : notes.joined(separator: " ")) }
    }
}

/// Sines, cosines and tangents of known angles asked for in words: "the exact values of sin 30° and tan 60°", "the product of
/// cos 45° and sin 60°", "sin 62° as the cosine of an acute angle".
enum TrigSums {
    private enum Join { case sum, product, difference, quotient, mean }
    private static let words: Set<String> = ["a", "express", "trigonometric", "ratio", "ratios", "trig", "number", "numbers", "whole", "rational", "single", "without", "do", "not", "must", "can", "be", "written", "expressed", "found", "constant", "two", "three", "four"]

    static func read(_ question: WordedTrig.Question) -> WordedTrig.Reading? {
        guard question.range == nil, question.kind == nil, !question.isBroken else { return nil }
        var text = question.text
        // "in the form a + b√3, where a and b are integers": the exact value is written that way as it is.
        var isForm = false
        if let (range, parts) = WordedTrig.groups(#",?\s*\b(?:(?:giving|give|leaving|leave|writing|write|expressing|express|with) (?:your |the )?answers? )?in the form ([^.;,]*?√[^.;,]*?)(?=,| where| with|\.|;|$)(?:,? (?:where|with) [^.;=]*?\b(?:integers?|rational(?: numbers?)?|constants?|whole numbers?|numbers?|prime)\b)?"#, in: text) {
            guard let form = Parser.expression(parts[1]), !form.symbols.isEmpty else { return nil }
            text.replaceSubrange(range, with: " ")
            isForm = true
        }
        // "Subtract cos 60° from tan 45°", "Multiply sin 60° by tan 30°": the sum they're words for.
        for (pattern, sum) in [(#"\b(?:subtract|take) (?!away)([^.;?]*?) (?:away )?from ([^.;?]*)"#, "work out $2 minus $1"), (#"\bmultiply ([^.;?]*?) by ([^.;?]*)"#, "work out $1 times $2"), (#"\bdivide ([^.;?]*?) by ([^.;?]*)"#, "work out $1 divided by $2"), (#"\badd ([^.;?]*?) (?:to|and) ([^.;?]*)"#, "work out $1 plus $2")] {
            text = text.replacingOccurrences(of: pattern, with: sum, options: [.regularExpression, .caseInsensitive])
        }
        // "… is an integer. State its value", "… = k, where k is an integer to be found"
        let isShown = WordedTrig.has(#"\b(?:show|prove|verify)\b"#, text)
        var letter: String?
        if isShown {
            guard let kind = WordedTrig.groups(#"\b(?:is|as|to|where) (?:always )?(?:an? )?(?:(?-i:([a-z])) is )?(?:an? )?(?:exact )?(integer|whole number|rational(?: number)?|constant|fraction)\b(?: to be (?:found|determined|stated))?"#, in: text) else { return nil }
            if let named = WordedTrig.groups(#"=\s?(?-i:([a-z]))\b(?!\s?[(^²])"#, in: text) { letter = named.parts[1]; text.replaceSubrange(named.range, with: " ") } else if !WordedTrig.has(#"\b(?:value|find)\b"#, text) { return nil }
            _ = kind
        }
        guard let wanted = sums(in: text, isShown: isShown, letter: letter), !wanted.isEmpty else { return nil }
        // (sin 1 and cos 1 with nothing to say what the 1 is.)
        let unit = question.unit ?? .degrees
        func angles(_ expr: Expr) -> [Double] { TrigValues.functions(in: expr).compactMap { if case .function(_, let inside) = $0 { inside.evaluate() } else { nil } } }
        if question.unit == nil, wanted.count > 1 || isShown, wanted.flatMap(angles).contains(where: { abs($0 - $0.rounded()) > 1e-9 || abs($0) < 10 && $0 != 0 }) { return nil }
        return MathSettings.$angles.withValue(unit) {
            if wanted.count == 1, letter == nil {
                var problem = Problem(kind: .evaluate(wanted[0]), text: text, usesDecimals: false, angles: question.unit)
                problem.trig = TrigAsk(rounding: question.rounding, wantsExact: question.wantsExact || question.wantsPi || isForm || isShown)
                guard let solution = Engine.solve(problem, angles: unit), !solution.answers.isEmpty else { return nil }
                if isForm || isShown { guard TrigValues.exact(wanted[0], true) != nil else { return .refused } }
                return .answer(problem)
            }
            var answers: [MathLine] = [], steps: [Step] = [], close: [String] = []
            for expr in wanted {
                guard let double = expr.evaluate(), double.isFinite else { return .refused }
                let exact = TrigValues.exact(expr, true)
                if exact == nil, question.wantsExact || isShown { return .refused }
                let value: Expr = if let rounding = question.rounding, exact?.number?.rational?.isInteger != true { .symbol(rounding.text(double)) } else { exact ?? .number(.real(double)) }
                var problem = Problem(kind: .evaluate(expr), text: "", usesDecimals: false, angles: unit)
                problem.trig = TrigAsk(wantsExact: true)
                steps += Engine.solve(problem, angles: unit)?.steps ?? []
                answers.append(MathLine(letter.map(Expr.symbol) ?? expr, value))
                if question.rounding == nil, let exact, exact.number?.rational?.isInteger != true { close.append(Format.decimal((double * 1e6).rounded() / 1e6)) }
            }
            return WordedTrig.told(answers, steps, close: close.isEmpty ? nil : "≈ " + close.joined(separator: ", "))
        }
    }

    /// What's to be worked out, with "the sum of … and …" and "divided by" as the sums they are. Nil where a word can't be accounted for.
    private static func sums(in text: String, isShown: Bool, letter: String?) -> [Expr]? {
        enum Piece { case word(String), maths(String) }
        var pieces: [Piece] = [], run: [String] = []
        func close() { if !run.isEmpty { pieces.append(.maths(run.joined(separator: " "))) }; run = [] }
        let tokens = text.split(separator: " ").map(String.init)
        for (index, token) in tokens.enumerated() {
            if WordedTrig.isWord(token) || run.isEmpty && ["a", "A"].contains(token) && index + 1 < tokens.count && WordedTrig.isWord(tokens[index + 1]) { close(); pieces.append(.word(token.lowercased().filter { $0.isLetter || $0 == "-" })) } else {
                run.append(token)
                if let last = token.last, ".;?,".contains(last) { close() }
            }
        }
        close()
        var done: [Expr] = [], group: Join?, items: [Expr] = [], infix: Join?, before: ((Expr) -> Expr)?
        func finish() -> Bool {
            guard infix == nil, before == nil else { return false }
            defer { group = nil; items = [] }
            guard let group else { done += items; return true }
            guard items.count >= 2, group == .sum || group == .product || group == .mean || items.count == 2 else { return false }
            switch group {
            case .sum: done.append(.add(items))
            case .product: done.append(.multiply(items))
            case .mean: done.append(.multiply([.fraction(1, items.count), .add(items)]))
            case .quotient: done.append(items[0] / items[1])
            // (The difference is the bigger less the smaller.)
            case .difference:
                guard let one = items[0].evaluate(), let two = items[1].evaluate() else { return false }
                done.append(one >= two ? items[0] - items[1] : items[1] - items[0])
            }
            return true
        }
        var index = 0
        while index < pieces.count {
            switch pieces[index] {
            case .maths(let written):
                let sum = written.trimmingCharacters(in: CharacterSet(charactersIn: " .,;:?")).replacingOccurrences(of: #"^\((?:[a-h]|[ivx]{1,4})\)\s*|\s?=\s?\??$"#, with: "", options: .regularExpression)
                if sum.isEmpty || sum == letter { index += 1; continue }
                guard !sum.contains("="), var expr = Parser.expression(sum), expr.symbols.isEmpty, expr.containsTrig || infix != nil || group != nil || sum.contains(where: \.isNumber) else { return nil }
                if let change = before { expr = change(expr); before = nil; if infix != nil { return nil } }
                if let join = infix {
                    // (Only one of them: "A plus B times C" could be two sums.)
                    guard group == nil, items.count == 1 else { return nil }
                    switch join {
                    case .sum: expr = items[0] + expr
                    case .difference: expr = items[0] - expr
                    case .product: expr = .multiply([items[0], expr])
                    case .quotient: expr = items[0] / expr
                    case .mean: return nil
                    }
                    (items, infix) = ([], nil)
                    done.append(expr)
                } else { items.append(expr) }
            case .word(let word):
                func next(_ words: String...) -> Bool {
                    for (place, one) in words.enumerated() { guard index + place + 1 < pieces.count, case .word(let other) = pieces[index + place + 1], other == one else { return false } }
                    index += words.count
                    return true
                }
                func opens(_ join: Join) -> Bool { guard finish() else { return false }; group = join; return true }
                func joins(_ join: Join) -> Bool { guard infix == nil, before == nil else { return false }; infix = join; return true }
                switch word {
                case "sum", "total": if next("of") { guard opens(.sum) else { return nil } } else { return nil }
                case "product": guard next("of"), opens(.product) else { return nil }
                case "mean", "average": guard next("of"), opens(.mean) else { return nil }
                case "quotient": guard next("of"), opens(.quotient) else { return nil }
                case "difference": guard next("between") || next("of") || next("in"), opens(.difference) else { return nil }
                case "square" where next("root", "of"): before = { TrigRatios.root($0) }
                case "square": guard next("of") else { return nil }; before = { .power($0, .two) }
                case "cube": guard next("of") else { return nil }; before = { .power($0, .integer(3)) }
                case "reciprocal": guard next("of") else { return nil }; before = { .one / $0 }
                case "twice", "double": before = { .multiply([.two, $0]) }
                case "half": _ = next("of"); before = { .multiply([.half, $0]) }
                case "divided": guard next("by"), joins(.quotient) else { return nil }
                case "multiplied": guard next("by"), joins(.product) else { return nil }
                case "times": guard joins(.product) else { return nil }
                case "plus", "add": guard joins(.sum) else { return nil }
                case "minus": guard joins(.difference) else { return nil }
                case "and": if infix != nil { return nil }
                case "find", "solve", "calculate", "evaluate", "determine", "state", "work", "write", "hence", "then": guard finish() else { return nil }
                default: guard WordedTrig.plain.contains(word) || words.contains(word) || isShown && ["show", "prove", "verify"].contains(word) else { return nil }
                }
            }
            index += 1
        }
        guard finish(), done.allSatisfy(\.containsTrig), (1...6).contains(done.count) else { return nil }
        // ("Find two values": as many as there are.)
        for (word, count) in ["two": 2, "three": 3, "four": 4] where WordedTrig.has(#"\b\#(word)\b"#, text) && done.count != count { return nil }
        return done
    }

    // MARK: One ratio as another

    /// "Write sin 62° as the cosine of an acute angle", "tan 35° in terms of sin 35° and cos 35°", "cos 200° in terms of an acute angle".
    static func renamed(_ text: String) -> WordedTrig.Reading? {
        guard let parts = WordedTrig.groups(#"^(?:write|express|give|rewrite) (?:the )?((?:-|sin|cos|tan|sec|cosec|cot)[^,;=A-Zb-z]*?|(?:-?(?:sin|cos|tan|sec|cosec|cot)) ?\(?[^,;=A-Za-z]*?) (?:as|in terms of|using) ([^=]+?)[ .]*$"#, in: text)?.parts, let first = Parser.expression(parts[1]), first.symbols.isEmpty else { return nil }
        let isRadian = WordedTrig.has(#"π|\bpi\b|radian"#, text)
        return MathSettings.$angles.withValue(isRadian ? .radians : .degrees) {
            let run = Simplify.run(first)
            guard case .function(let function, let inside) = run, let size = TrigValues.degrees(inside), let value = run.evaluate() else { return nil }
            func angle(_ degrees: Rational) -> Expr { isRadian ? Simplify.run(.multiply([.number(.exact(degrees)), .pi, .fraction(1, 180)])) : .number(.exact(degrees)) }
            func done(_ answer: Expr, _ why: String) -> WordedTrig.Reading? {
                guard let check = answer.evaluate(), abs(check - value) < 1e-9 * max(1, abs(value)) else { return .refused }
                return WordedTrig.told([MathLine(answer)], [Step("Write it the other way", why, [MathLine(run, answer)])])
            }
            let names: [String: MathFunction] = ["sine": .sin, "sin": .sin, "cosine": .cos, "cos": .cos, "tangent": .tan, "tan": .tan]
            var target = parts[2].replacingOccurrences(of: #"\b(?:only|alone)\b"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            // Functions of numbers: made of just those.
            let given = target.components(separatedBy: " and ").compactMap(Parser.expression)
            if given.count == target.components(separatedBy: " and ").count, given.allSatisfy({ $0.symbols.isEmpty && $0.containsTrig }) {
                guard given.allSatisfy({ if case .function = $0 { true } else { false } }), case .function(let one, let place) = given[0] else { return .refused }
                if given.count == 1 {
                    let same = given[0]
                    for (answer, why) in [(same, "They have the same value, by the symmetry of the graphs."), (Expr.multiply([.minusOne, same]), "They're the same size with the sign changed, by the symmetry of the graphs.")] where abs((answer.evaluate() ?? .nan) - value) < 1e-9 { return done(answer, why) }
                    if function == .cos, let half = place.evaluate(), abs(half * 2 - (inside.evaluate() ?? 0)) < 1e-9 {
                        if one == .sin { return done(.one - .multiply([.two, .power(same, .two)]), "Use cos 2A = 1 − 2 sin²A.") }
                        if one == .cos { return done(.multiply([.two, .power(same, .two)]) - .one, "Use cos 2A = 2 cos²A − 1.") }
                    }
                    return .refused
                }
                guard given.count == 2, let s = given.first(where: { if case .function(.sin, place) = $0 { true } else { false } }), let c = given.first(where: { if case .function(.cos, place) = $0 { true } else { false } }) else { return .refused }
                let ways: [(Expr, String)] = [(s / c, "Use tan A = sin A/cos A."), (c / s, "Use cot A = cos A/sin A."), (.multiply([.two, s, c]), "Use sin 2A = 2 sin A cos A."), (.power(c, .two) - .power(s, .two), "Use cos 2A = cos²A − sin²A.")]
                return ways.first { abs(($0.0.evaluate() ?? .nan) - value) < 1e-9 }.flatMap { done($0.0, $0.1) } ?? .refused
            }
            target = target.replacingOccurrences(of: #"^(?:an? |the )"#, with: "", options: [.regularExpression, .caseInsensitive]).lowercased()
            let wanted: MathFunction
            if let found = WordedTrig.groups(#"^(sine|cosine|tangent|sin|cos|tan)(?: of an? (?:positive )?acute angle)?$"#, in: target) { wanted = names[found.parts[1]] ?? function }
            else if WordedTrig.has(#"^(?:trig(?:onometric)? (?:ratio|function) of an? )?acute angle$"#, target) { wanted = function } else { return nil }
            // The acute angle that goes with it, and the one that makes a right angle with that.
            let past = abs(size.double).truncatingRemainder(dividingBy: 180), acute = past > 90 ? 180 - past : past
            guard acute > 1e-9, acute < 90 - 1e-9, let near = Rational.parse(String(format: "%.6g", acute)), let rest = Rational(90) - near else { return .refused }
            let pairs: [MathFunction: MathFunction] = [.sin: .cos, .cos: .sin, .tan: .cot, .cot: .tan, .sec: .csc, .csc: .sec]
            guard wanted == function || wanted == pairs[function] else { return .refused }
            let answer = Expr.function(wanted, angle(wanted == function ? near : rest))
            let isNegative = value * (answer.evaluate() ?? 0) < 0
            return done(isNegative ? .multiply([.minusOne, answer]) : answer, wanted == function ? "By the symmetry of the graph, it's the same size as the \(Format.functionName(function)) of the acute angle\(isNegative ? ", and negative" : "")." : "The sine of an angle is the cosine of 90° minus it, and the other way round.")
        }
    }
}
