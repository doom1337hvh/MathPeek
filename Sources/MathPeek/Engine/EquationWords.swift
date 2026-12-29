import Foundation

/// Equations made from words and solved: a number thought of, sides that make a perimeter or an area, angles that make 180°, amounts linked to each
/// other with a total, prices bought in two mixtures, numbers one after another. Every sentence, number and letter has to be used.
enum EquationWords {
    private static let found = Memo<Problem?>()

    static func problem(_ input: String) -> Problem? {
        guard input.count <= 520 else { return nil }
        let lower = input.lowercased()
        guard ["number", "perimeter", "area", "angle", "total", "altogether", "cost", "consecutive", "sum of", "between them", "together", "expression", "formula", "share", "class of", "adds up", "add up", "spend", "spent", "given by", "charge", "formula", "older", "younger", "old as", "ages"].contains(where: { lower.contains($0) }) else { return nil }
        return found.value(for: input) {
            let text = plain(input)
            var problem: Problem?
            if text.lowercased().contains("number") { problem = thoughtOf(text) ?? consecutive(text) }
            if problem == nil, lower.contains("consecutive") { problem = consecutive(text) }
            if problem == nil, lower.contains("perimeter") || lower.contains("area") || lower.contains("angle") { problem = shape(text) }
            if problem == nil, lower.contains("perimeter") { problem = side(text) }
            if problem == nil, ["cost", "pay", "spend", "spent"].contains(where: { lower.contains($0) }) { problem = prices(text) ?? shopping(text) }
            if problem == nil, text.contains("=") { problem = givenFormula(text) }
            if problem == nil { problem = linked(text) ?? groupsOfThings(text) ?? ExpressionWords.problem(text) }
            problem?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
            return problem
        }
    }

    // MARK: Reading

    static let find = "(?:find|work out|write down|calculate|what is|what are|determine|state)"
    private static let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "twelve": 12]

    /// The question on one line, with its marks, number and instructions about working taken off.
    private static func plain(_ input: String) -> String {
        // (A line that ends in an amount, with another amount or a new sentence under it, is a sentence without its full stop.)
        var text = AlgebraReading.withoutLabel(input).replacingOccurrences(of: #"(?<=\d|\dp|pence)[ \t]*\n(?=\s*(?:\d+ [a-z]|[A-Z][a-z]))|(?<=[a-z\d)])[ \t]*\n(?=\s*(?:Work out|Find|Write|Calculate|How|What|State|Give)\b)"#, with: ". ", options: .regularExpression)
            .replacingOccurrences(of: "\n", with: " ")
        for (from, to) in [("–", "−"), ("—", "−"), ("-", "−"), ("\u{00A0}", " "), ("’", "'"), ("“", ""), ("”", ""), ("^2", "²")] { text = text.replacingOccurrences(of: from, with: to) }
        for pattern in [#"[\[(] ?(?:total )?\d{1,2} ?marks?\.? ?[\])]| \(\d{1,2}\) *$|\[\d{1,2}\] *$|\.{4,}|_{3,}"#, #"^\s*(?:question \d{1,2}[.:)]?|q\d{1,2}[.:)]?|\d{1,2}[.)]|\d{1,2}(?= +(?-i:[A-Z][a-z]+)\b))\s"#, #"^\s*(?:\(?[a-h]\)|\((?:i{1,3}|iv|v)\))\s"#,
                        #"\b(?:the )?(?:diagram|shape|rectangle|triangle|it)?(?: is)? ?not (?:drawn )?(?:accurately drawn|accurately|to scale)\b\.?"#, #",? ?\b(?:you must |make sure you )?(?:show|showing) (?:all |clear |clearly |your |full |algebraic |how you (?:get|got|worked out) your answer)+(?:working)?(?: out)?\b\.?"#,
                        #"\ball (?:the )?(?:measurements|lengths|sides|angles) are (?:given )?in (?:centimetres|metres|millimetres|degrees|cm|m|mm)\b\.?"#, #"\b(?:by )?(?:forming|setting up|form|set up|write) (?:and solving |and solve )?an equation(?: and solve it| in [a-z])?(?: to| and)? ?"#] {
            text = text.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        return text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    static func groups(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { index in Range(match.range(at: index), in: text).map { String(text[$0]) } ?? "" }
    }
    static func whole(_ pattern: String, _ text: String) -> [String]? { groups("^(?:\(pattern))$", text) }

    static func sentences(_ text: String) -> [String] {
        text.replacingOccurrences(of: #"[.?!;](?= |$)"#, with: "\n", options: .regularExpression).split(separator: "\n").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ,:")) }.filter { !$0.isEmpty }
    }

    static func count(_ word: String) -> Rational? { counts[word.lowercased()].map { Rational($0) } ?? Rational.parse(word) }
    static func exact(_ value: Rational) -> Expr { .number(.exact(value)) }
    static func shown(_ value: Rational) -> String { Format.number(.exact(value)) }
    static func told(_ question: String, _ answers: [MathLine], _ steps: [Step]) -> Problem {
        var problem = Problem(kind: .worded(question: question, answers: answers), text: "", usesDecimals: false)
        problem.lead = steps
        return problem
    }

    /// The one value (or the one over nought) that makes an equation true, with the working.
    static func solved(_ equation: Equation, _ x: String, positive: Bool) -> (value: Expr, steps: [Step])? {
        guard let solution = Engine.solve(Problem(kind: .solve([equation], unknowns: [x]), text: "", usesDecimals: false), angles: .degrees) else { return nil }
        let values = solution.answers.compactMap { $0.relation == "=" ? $0.parts.last : nil }.filter { $0.symbols.isEmpty }
        guard values.count == solution.answers.count else { return nil }
        let kept = positive ? values.filter { ($0.evaluate() ?? -1) > 0 } : values
        guard kept.count == 1 else { return nil }
        let steps = solution.steps.filter { $0.title != "Check" }
        return (kept[0], values.count == 1 ? steps : steps + [Step("Keep the positive value", "The other one doesn't fit the question.", [MathLine(.symbol(x), kept[0])])])
    }

    // MARK: A number thought of

    /// "I think of a number. I multiply it by 3 and add 5. The answer is 26. What is my number?"
    private static func thoughtOf(_ text: String) -> Problem? {
        var rest = text
        guard let start = groups("^(i|(?-i:[A-Z][a-z]+)) (?:think|thinks|thought|am thinking|is thinking) of a (positive )?(?:whole )?number(?: n)?[.,]? ?", rest) else { return nil }
        rest = String(rest.dropFirst(start[0].count))
        // (Whoever thought of it, and nobody else: a word that isn't known here could change what's done.)
        let who = "(?:i|he|she|they|\(start[1]))"
        guard let end = groups("[.,]? ?(?:and )?(?:(?:the|my|his|her|their) (?:final )?(?:answer|result|number) is(?: now)?|\(who) (?:now )?(?:gets?|has|have)(?: an answer of)?|to get|giving|to give)(?: an answer of)? (−?\\d+(?:\\.\\d+)?)[.,]? (?:(?:\(find)|what was) (?:the |my |his |her |their |\(start[1])'s )(?:original |starting |first )?number(?: (?:that )?\(who) (?:first |originally )?(?:thought of|started with|was thinking of|think of|thinks of))?|what (?:number )?(?:did|was) \(who) (?:first |originally )?(?:think of|start with|thinking of)|what number did \(who) (?:first |originally )?(?:think of|start with))[.?]?$", rest), let target = SequenceWords.value(end[1]) else { return nil }
        rest = String(rest.dropLast(end[0].count))
        // What's done to it, one thing after another.
        let x = Expr.symbol("n"), it = "(?: (?:it|the number|this number|my number|his number|her number|the result|the answer|this|my answer|his answer|her answer|this result))?"
        var made = x, isFirst = true
        while !rest.isEmpty {
            guard let step = groups("^(?:[.,]? ?(?:and |then |\(who) |next |now )*)?(?:(multipl(?:y|ies))\(it) by (\\d+(?:\\.\\d+)?|[a-z]+)|(divides?)\(it) by (\\d+(?:\\.\\d+)?|[a-z]+)|(adds?) (?:on )?(\\d+(?:\\.\\d+)?|[a-z]+)(?: (?:to|on to|onto)\(it))?|(subtracts?|takes? away|takes?) (\\d+(?:\\.\\d+)?|[a-z]+)(?: (?:from|away from|away)\(it))?|(doubles?|trebles?|triples?|halves?|halve|squares?)\(it))(?=[ .,]|$)", rest), !step[0].isEmpty else { return nil }
            rest = String(rest.dropFirst(step[0].count)).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
            // ("I multiply it by 2. I add 5 to my number": to the first number, or to what it's become?)
            guard isFirst || !step[0].lowercased().contains("number") else { return nil }
            func amount(_ word: String) -> Expr? { count(word).map(exact) }
            if !step[1].isEmpty { guard let by = amount(step[2]) else { return nil }; made = .multiply([by, made]) }
            else if !step[3].isEmpty { guard let by = amount(step[4]) else { return nil }; made = .multiply([made, .power(by, .minusOne)]) }
            else if !step[5].isEmpty { guard let by = amount(step[6]) else { return nil }; made = .add([made, by]) }
            else if !step[7].isEmpty { guard let by = amount(step[8]) else { return nil }; made = .add([made, Simplify.run(-by)]) }
            else {
                let how = step[9].lowercased()
                made = how.hasPrefix("double") ? .multiply([.two, made]) : how.hasPrefix("tr") ? .multiply([.integer(3), made]) : how.hasPrefix("hal") ? .multiply([made, .fraction(1, 2)]) : .power(made, .two)
            }
            isFirst = false
        }
        guard !isFirst, let (value, steps) = solved(Equation(left: made, right: exact(target)), "n", positive: !start[2].isEmpty) else { return nil }
        return told("the number", [MathLine(value)], [Step("Write it as an equation", "Call the number n, and do to it what the words say, in order.", [MathLine(made, exact(target))])] + steps)
    }

    // MARK: Sides and angles

    /// An expression in one letter, or a number: "3x + 1", "(x − 4)", "2x", "7".
    private static let side = "(\\(?(?:\\d+(?:\\.\\d+)?)?(?:\\(?[a-z](?![a-z])²?|(?<=\\d))(?: ?[+−] ?\\d*(?:\\.\\d+)?(?:[a-z](?![a-z]))?)*\\)?)"

    /// "The perimeter of a rectangle is 40 cm. Its length is 3x + 1 and its width is x + 3. Work out the value of x."
    private static func shape(_ text: String) -> Problem? {
        // ("Write an expression for the area in the form ax² + bx + c": multiplied out, which it is anyway, if the shape of it fits.)
        var text = text, form: PolynomialForm?
        if let found = groups(#",? (?:giving (?:your|the) answer |give your answer |writing it )?in the form ([^.,(]+?)(?:,? where [a-z ,]+ (?:are|is)(?: an?)? (?:integers?|constants?|whole numbers?|numbers))?\.?$"#, text), let place = text.range(of: found[0], options: .backwards) {
            guard let expr = Parser.expression(found[1]), let letter = groups("([a-z])²|([a-z]) ?[+−]", found[1]).map({ $0[1] + $0[2] }), let shape = PolynomialForm(expr, in: expr.contains("x") ? "x" : letter) else { return nil }
            form = shape
            text.removeSubrange(place)
        }
        var words = text.replacingOccurrences(of: #"(?<=[\d)a-z]) ?(?:cm|mm|km|metres|centimetres|millimetres)(?:²|2)?(?![a-z])| square (?:centimetres|metres)"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"(?<=[\d)]) m(?:²|2)?(?![a-z])"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #" ?°| degrees\b"#, with: "", options: [.regularExpression, .caseInsensitive])
        let unit = groups(#"(?<=[\d)a-z ])(cm|mm|km)(?:²|2)?(?![a-z])"#, text)?[1] ?? (groups(#"(?<=[\d)]) (m)(?:²|2)?(?![a-z])"#, text)?[1] ?? "")
        /// Takes one phrase out of the question. What it was goes back.
        func take(_ pattern: String) -> [String]? {
            guard let found = groups(pattern, words), let range = words.range(of: found[0]) else { return nil }
            words.replaceSubrange(range, with: " ¶ ")
            return found
        }
        func value(_ written: String) -> Expr? { Parser.expression(written) }
        let kind = "(?:(equilateral|isosceles|right−angled) )?(rectangle|square|triangle|quadrilateral|(?:regular )?(?:pentagon|hexagon|octagon))"

        // What's asked comes last, and goes first.
        let name = "(?: of (?:the|this|each) (?:\(kind)))?"
        guard let asked = groups("(?:hence |so )?(?:(?:\(find)|write|give) (?:the )?(?:(value of )?([a-z])(?![a-z])|(?:actual )?(length|width|perimeter|area)\(name)|size of (?:the )?(largest|smallest|biggest|larger|smaller|bigger) angle(?: (?:in|of) the (?:triangle|quadrilateral|pentagon|hexagon))?|an expression(?:,? in terms of ([a-z]),?)? for (?:the|its) (perimeter|area)\(name)|(?:length of (?:the )?)?(longest|shortest) side(?: of (?:the|this) triangle)?))(?:,? in terms of [a-z])?[.?]?(?: ?(?:give your answer |write your answer )?(?:in|as simply as) (?:its simplest form|possible)\\.?)?$", words), let last = words.range(of: asked[0], options: .backwards) else { return nil }
        words = String(words[..<last.lowerBound])
        guard let what = groups(kind, words) else { return angles(words, asked, text) }
        if words.lowercased().contains("angles") { return angles(words, asked, text) }
        let shapeName = what[2].lowercased().replacingOccurrences(of: "regular ", with: "")
        words = words.replacingOccurrences(of: "(?:regular )?\(kind)", with: "shape", options: [.regularExpression, .caseInsensitive])
        let total = "(\\d+(?:\\.\\d+)?)(?![a-z\\d(]| ?[+−])"
        let perimeter = take("perimeter (?:of (?:a|the|this) shape )?(?:is|of|=) \(total)").flatMap { Rational.parse($0[1]) }
        let area = take("area (?:of (?:a|the|this) shape )?(?:is|of|=) \(total)").flatMap { Rational.parse($0[1]) }
        var sides: [Expr] = [], length: Expr?, width: Expr?
        // "The length is 4 more than the width", "The length is twice the width": taken out first, and put to use once the other side is known.
        let many = "(\\d+(?:\\.\\d+)?|two|three|four|five|six)", ofShape = "(?: of (?:a|the|this) shape)?"
        let link = shapeName == "rectangle" ? take("\\b(length|width)\(ofShape) (?:is|of) (?:(twice|double|\(many) times)(?: (?:as long as|the length of))?|\(many) (more|less|longer|shorter|greater|bigger|smaller) than) (?:its|the) (length|width)\(ofShape)(?= |$|\\.|,)") : nil
        if let found = take("\\b(?:sides|(?:each|every|a|one) side) (?:is |are |has |have |of )*lengths? (?:is |of )?\(side)(?= |$|\\.|,)") { guard let one = value(found[1]) else { return nil }; sides.append(one) }
        if let found = take("\\blength\(ofShape) (?:is |of |= ?)?(?!an? |the )\(side)(?= |$|\\.|,)") { length = value(found[1]); guard length != nil else { return nil } }
        if let found = take("\\b(?:width|height|breadth)\(ofShape) (?:is |of |= ?)?(?!an? |the )\(side)(?= |$|\\.|,)") { width = value(found[1]); guard width != nil else { return nil } }
        if let found = take("\\bsides?\(ofShape) (?:lengths |of lengths? |are |of |have lengths? |is )*(?:¶ ?)?\(side)(?:, \(side))?(?:(?:,| and|, and) \(side))?(?: and \(side))?(?= |$|\\.|,)") {
            for part in found.dropFirst() where !part.isEmpty { guard let one = value(part) else { return nil }; sides.append(one) }
        }
        var isLinked = false
        if let link {
            let isLength = link[1].lowercased() == "length", how = link[2].lowercased()
            guard link[1].lowercased() != link[6].lowercased(), sides.isEmpty, (isLength ? length : width) == nil, let by = how.isEmpty ? count(link[4]) : ["twice", "double"].contains(how) ? Rational(2) : count(link[3]) else { return nil }
            // (Neither side given: the one the other goes by gets a letter.)
            isLinked = (isLength ? width : length) == nil
            let from = (isLength ? width : length) ?? .symbol("x")
            let made: Expr = how.isEmpty ? .add([from, exact(["less", "shorter", "smaller"].contains(link[5].lowercased()) ? by.negated : by)]) : .multiply([exact(by), from])
            (length, width) = isLength ? (made, from) : (from, made)
        }
        // Nothing left but the words that hold it together.
        let left = words.lowercased().replacingOccurrences(of: "[.,:¶]", with: " ", options: .regularExpression).split(separator: " ").map(String.init)
        let glue: Set<String> = ["a", "an", "the", "this", "shape", "has", "have", "with", "and", "its", "is", "of", "here", "diagram", "shows", "are", "given", "that", "each", "side", "in", "it"]
        guard left.allSatisfy(glue.contains) else { return nil }

        var around: Expr?, inside: Expr?, words1 = "", edges: [Expr]
        switch shapeName {
        case "rectangle":
            guard let l = length ?? (sides.count == 2 ? sides[0] : nil), let w = width ?? (sides.count == 2 && length == nil ? sides[1] : nil), sides.isEmpty || length == nil else { return nil }
            around = .multiply([.two, .add([l, w])]); inside = .multiply([l, w]); edges = [l, w]
            words1 = "A rectangle has two of each side."
        case "square":
            guard width == nil, let s = length ?? (sides.count == 1 ? sides[0] : nil), sides.count <= 1, length == nil || sides.isEmpty else { return nil }
            around = .multiply([.integer(4), s]); inside = .power(s, .two); edges = [s]
            words1 = "All four sides are the same."
        case "triangle", "quadrilateral":
            guard width == nil else { return nil }
            if what[1].lowercased() == "equilateral" {
                guard let s = length ?? sides.first, sides.count <= 1, length == nil || sides.isEmpty else { return nil }
                around = .multiply([.integer(3), s]); edges = [s]; words1 = "All three sides are the same."
            } else {
                guard length == nil, sides.count == (shapeName == "triangle" ? 3 : 4) else { return nil }
                around = .add(sides); edges = sides; words1 = "Add up the sides."
            }
        default:
            guard what[2].lowercased().hasPrefix("regular"), width == nil, let s = length ?? sides.first, sides.count <= 1, length == nil || sides.isEmpty else { return nil }
            let n = ["pentagon": 5, "hexagon": 6, "octagon": 8][shapeName] ?? 0
            around = .multiply([.integer(n), s]); edges = [s]; words1 = "All \(n) sides are the same."
        }
        let letters = edges.reduce(into: Set<String>()) { $0.formUnion($1.symbols) }
        guard letters.count == 1, let x = letters.first else { return nil }
        // "Write an expression for the perimeter"
        let wanted = asked.first { ["perimeter", "area"].contains($0.lowercased()) }?.lowercased()
        if asked[0].lowercased().contains("an expression") {
            guard !isLinked, perimeter == nil, area == nil, let expr = wanted == "perimeter" ? around : inside else { return nil }
            if let form { guard let made = Polynomial(Simplify.expand(expr), in: x), made.degree == form.degree, (0...form.degree).allSatisfy({ !form.coefficient($0).isZero || made.coefficient($0).isZero }) else { return nil } }
            let isSquared = if case .power = expr { true } else { false }
            let how = wanted == "perimeter" ? "Add up the terms that have the same letters and powers." : (isSquared ? "It's the bracket times itself: every" : "Multiply every") + " term in one times every term in the other. Then add up the terms that match."
            return told("the \(wanted ?? "")", [MathLine(Simplify.expand(expr))], [Step(wanted == "perimeter" ? "Add up the sides" : "Multiply the sides", words1, [MathLine(expr)]), Step("Multiply out and collect like terms", how, [MathLine(Simplify.expand(expr))])])
        }
        guard form == nil, (perimeter == nil) != (area == nil), let expr = perimeter == nil ? inside : around, let size = perimeter ?? area, let (answer, steps) = solved(Equation(left: expr, right: exact(size)), x, positive: true) else { return nil }
        // Every side has to have a length.
        func put(_ expr: Expr) -> Expr { Simplify.run(expr.substituting(x, with: answer)) }
        guard edges.allSatisfy({ (put($0).evaluate() ?? 0) > 0 }) else { return nil }
        let isFromWidth = width == .symbol("x")
        let named = isLinked ? [Step("Use a letter", "Call the \(isFromWidth ? "width" : "length") x. Then the \(isFromWidth ? "length" : "width") is \(Format.text(Simplify.run(isFromWidth ? edges[0] : edges[1]))).")] : []
        let lead = named + [Step("Make an equation", "\(words1) The \(perimeter == nil ? "area" : "perimeter") is \(shown(size)).", [MathLine(expr, exact(size))])] + steps
        if asked[2] == x, !isLinked { return told("find \(x)", [MathLine(.symbol(x), answer)], lead) }
        guard asked[2].isEmpty else { return nil }
        if let which = asked.first(where: { ["longest", "shortest"].contains($0.lowercased()) })?.lowercased() {
            guard shapeName == "triangle", edges.count == 3 else { return nil }
            let lengths = edges.map(put), ordered = lengths.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
            return told("the \(which) side", [MathLine(which == "longest" ? ordered[2] : ordered[0], suffix: unit.isEmpty ? nil : unit)], lead + [Step("Work out each side", "Put your value of \(x) into each one.", zip(edges, lengths).map { MathLine($0, $1) })])
        }
        let isArea = wanted == "area"
        let target: Expr? = asked[3].lowercased() == "length" ? (shapeName == "rectangle" ? edges[0] : edges.count == 1 ? edges[0] : nil) : asked[3].lowercased() == "width" ? (shapeName == "rectangle" ? edges[1] : nil) : isArea && area == nil ? inside : wanted == "perimeter" && perimeter == nil ? around : nil
        guard let target else { return nil }
        let result = put(target)
        return told("the \(asked[3].lowercased())", [MathLine(result, suffix: unit.isEmpty ? nil : unit + (isArea ? "²" : ""))], lead + [Step("Put \(x) = \(Format.text(answer)) in", "The \(asked[3].lowercased()) is \(Format.text(Simplify.run(target))).", [MathLine(target.substituting(x, with: answer), result)])])
    }

    /// "The angles of a triangle are 2x + 10, 3x − 5 and x + 25. Work out the size of the largest angle."
    private static func angles(_ words: String, _ asked: [String], _ text: String) -> Problem? {
        let list = "\(side)(?:, \(side))?(?:, \(side))?(?:, \(side))?(?:,? and \(side))"
        let places = "(triangle|quadrilateral|pentagon|hexagon|straight line|point)"
        let given = words.replacingOccurrences(of: #"[.] *$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        guard let found = whole("(?:here is a (?:triangle|quadrilateral)\\. )?(?:the )?(?:sizes of the )?(?:two |three |four |five |interior )*angles (?:in|of|on|around|round|at) (?:a |an |the |this )?(?:isosceles |right−angled )?\(places) (?:are|measure)(?: of size)? \(list)|(?:a|an|the|this) (?:isosceles )?\(places) has (?:interior )?angles (?:of |of size )?\(list)|(?:the diagram shows|here is|this is) an? (?:isosceles )?\(places)[.,] (?:the |its |the three |the four )?(?:interior )?angles are \(list)", given) else { return nil }
        let place = (found[1] + found[7] + found[13]).lowercased()
        var all: [Expr] = []
        for part in Array(found[2...6]) + Array(found[8...12]) + Array(found[14...18]) where !part.isEmpty { guard let one = Parser.expression(part) else { return nil }; all.append(one) }
        guard let sum = ["triangle": 180, "straight line": 180, "quadrilateral": 360, "point": 360, "pentagon": 540, "hexagon": 720][place], place != "hexagon" else { return nil }
        if place == "triangle", all.count != 3 { return nil }
        if place == "quadrilateral", all.count != 4 { return nil }
        if place == "pentagon", all.count != 5 { return nil }
        let letters = all.reduce(into: Set<String>()) { $0.formUnion($1.symbols) }
        guard letters.count == 1, let x = letters.first, let (answer, steps) = solved(Equation(left: .add(all), right: .integer(sum)), x, positive: false) else { return nil }
        let sizes = all.map { Simplify.run($0.substituting(x, with: answer)) }
        guard sizes.allSatisfy({ ($0.evaluate() ?? 0) > 0 }) else { return nil }
        let why = ["triangle": "Angles in a triangle add up to 180°.", "straight line": "Angles on a straight line add up to 180°.", "quadrilateral": "Angles in a quadrilateral add up to 360°.", "point": "Angles round a point add up to 360°.", "pentagon": "The angles in a pentagon add up to 540°."][place] ?? ""
        let lead = [Step("Make an equation", why, [MathLine(.add(all), .integer(sum))])] + steps
        if asked[2] == x { return told("find \(x)", [MathLine(.symbol(x), answer)], lead) }
        guard let which = asked.first(where: { ["largest", "smallest", "biggest", "larger", "smaller", "bigger"].contains($0.lowercased()) })?.lowercased(), all.count == 2 || !which.hasSuffix("er") else { return nil }
        let ordered = sizes.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
        let size = which.hasPrefix("small") ? ordered[0] : ordered[ordered.count - 1]
        return told("the \(which) angle", [MathLine(size, suffix: "°")], lead + [Step("Work out each angle", "", zip(all, sizes).map { MathLine($0, $1, suffix: "°") })])
    }

    // MARK: Prices in two mixtures

    private static let amount = "(\\d+|one|two|three|four|five|six|seven|eight|nine|ten|a|an)", thing = "((?:[a-z]+ ){0,2}?[a-z]+)"
    /// "adult tickets", "adult ticket" and "adults" are the same thing.
    static func single(_ word: String) -> String {
        let word = word.lowercased().replacingOccurrences(of: " tickets", with: "").replacingOccurrences(of: " ticket", with: "")
        for (plural, one) in [("children", "child"), ("ies", "y"), ("ches", "ch"), ("shes", "sh"), ("sses", "ss"), ("xes", "x"), ("oes", "o")] where word.hasSuffix(plural) { return String(word.dropLast(plural.count)) + one }
        return word.hasSuffix("s") && !word.hasSuffix("ss") ? String(word.dropLast()) : word
    }
    private static func size(_ word: String) -> Rational? { ["a", "an"].contains(word.lowercased()) ? Rational(1) : count(word) }

    /// "3 apples and 2 bananas cost £1.90. 2 apples and 5 bananas cost £2.55. Work out the cost of one apple."
    private static func prices(_ text: String) -> Problem? {
        let lines = sentences(text)
        guard lines.count == 3 else { return nil }
        let money = "(£)?(\\d+(?:\\.\\d{1,2})?)(p| pence)?"
        var rows: [(a: Rational, b: Rational, total: Rational)] = [], names: [String] = []
        for line in lines.prefix(2) {
            var m = Rational(1), n = Rational(1), one = "", other = "", written: [String]
            if let found = whole("(?:the (?:total )?cost of )?\(amount) \(thing) and \(amount) \(thing) (?:costs?|pays?|is|have a total cost of|costs? a total of|pays? a total of|costs? altogether) \(money)(?: (?:altogether|in total))?", line), let first = size(found[1]), let second = size(found[3]) {
                (m, n, one, other, written) = (first, second, single(found[2]), single(found[4]), Array(found[5...7]))
            } else if let found = whole("(?:a|an|one|each) \(thing) costs \(money) (more|less) than (?:a|an|one|each) \(thing)", line), let back = Optional(Rational(-1)) {
                // "A pen costs 20p more than a pencil": the difference of the two.
                (one, other, written) = (single(found[1]), single(found[6]), Array(found[2...4]))
                if found[5].lowercased() == "more" { n = back } else { m = back }
            } else { return nil }
            guard written[0].isEmpty != written[2].isEmpty, var total = Rational.parse(written[1]) else { return nil }
            // (In pence, whichever way each was written.)
            if !written[0].isEmpty { guard let pence = total * Rational(100) else { return nil }; total = pence }
            if names.isEmpty { names = [one, other] }
            guard one != other, Set(names) == [one, other] else { return nil }
            rows.append(one == names[0] ? (m, n, total) : (n, m, total))
        }
        guard rows.count == 2, let ab = rows[0].a * rows[1].b, let ba = rows[1].a * rows[0].b, let under = ab - ba, !under.isZero,
              let p1 = rows[0].total * rows[1].b, let p2 = rows[1].total * rows[0].b, let pTop = p1 - p2, let p = pTop / under, let q1 = rows[0].a * rows[1].total, let q2 = rows[1].a * rows[0].total, let qTop = q1 - q2, let q = qTop / under, p > Rational(0), q > Rational(0) else { return nil }
        // ("The cost, in pence, of one ruler")
        let inUnit = ",? in (pence|pounds)\\b,?", wanted = groups(inUnit, lines[2])?[1].lowercased()
        let question = lines[2].replacingOccurrences(of: inUnit, with: "", options: [.regularExpression, .caseInsensitive])
        func price(_ pence: Rational) -> String? {
            guard pence.isInteger else { return nil }
            if wanted == "pence" { return "\(pence.numerator)p" }
            if wanted == "pounds" { return pence.numerator % 100 == 0 ? "£\(pence.numerator / 100)" : "£" + String(format: "%.2f", pence.double / 100) }
            return pence.numerator < 100 ? "\(pence.numerator)p" : pence.numerator % 100 == 0 ? "£\(pence.numerator / 100)" : "£" + String(format: "%.2f", pence.double / 100)
        }
        guard let ask = whole("(?:\(find) )?(?:the )?(?:total )?(?:cost|price) of (?:\(amount)|each) \(thing)(?: and (the (?:cost|price) of )?\(amount) \(thing))?", question) else { return nil }
        let x = Expr.symbol(String(names[0].prefix(1))), y = names[1].first == names[0].first ? Expr.symbol("y") : Expr.symbol(String(names[1].prefix(1)))
        let equations = rows.map { MathLine(Simplify.run(.add([.multiply([exact($0.a), x]), .multiply([exact($0.b), y])])), .symbol(price($0.total) ?? shown($0.total) + "p")) }
        guard let one = price(p), let other = price(q) else { return nil }
        var lead = [Step("Write two equations", "\(Format.text(x)) is the price of one \(names[0]) and \(Format.text(y)) is the price of one \(names[1]).", equations),
                    Step("Solve them together", "Multiply them so that one letter has the same number in front, then take one from the other.", [MathLine(x, .symbol(one)), MathLine(y, .symbol(other))])]
        // (In plain numbers, all in pence or all in pounds: 290p next to the letter p looks like p times 290.)
        let isPounds = wanted != "pence" && (rows.map(\.total) + [p, q]).allSatisfy { $0.isInteger && $0.numerator % 100 == 0 }
        func plain(_ pence: Rational) -> Expr { exact(isPounds ? pence / Rational(100) ?? pence : pence) }
        let pair = rows.map { Equation(left: Simplify.run(.add([.multiply([exact($0.a), x]), .multiply([exact($0.b), y])])), right: plain($0.total)) }
        var working: [Step] = []
        if let sets = AlgebraTasks.settle(pair, &working), sets.count == 1, sets[0][Format.text(x)] == plain(p), sets[0][Format.text(y)] == plain(q), !working.isEmpty {
            let a = Format.text(x), b = Format.text(y), unit = isPounds ? "pounds" : "pence"
            lead = [Step("Write two equations", "Let \(a) be the price of one \(names[0]) and \(b) the price of one \(names[1]), both in \(unit).", pair.map { MathLine($0.left, $0.right) })] + working
        }
        let first = single(ask[2])
        guard names.contains(first), let m = ask[1].isEmpty ? Rational(1) : size(ask[1]) else { return nil }
        if ask[5].isEmpty {
            guard let total = m * (first == names[0] ? p : q), let answer = price(total) else { return nil }
            return told("the cost", [MathLine(.symbol(answer))], lead)
        }
        let second = single(ask[5])
        guard Set([first, second]) == Set(names), let n = size(ask[4]) else { return nil }
        // "The cost of one apple and the cost of one banana" is two prices; "the total cost of 2 apples and 3 bananas" is one. "The cost of a pen and a ruler" could be either.
        if !ask[3].isEmpty {
            guard m == Rational(1), n == Rational(1) else { return nil }
            return told("the prices", [MathLine(.symbol("\(names[0]) \(one), \(names[1]) \(other)"))], lead)
        }
        guard ask[0].lowercased().contains("total") || m != Rational(1) || n != Rational(1), let a = m * (first == names[0] ? p : q), let b = n * (second == names[0] ? p : q), let sum = a + b, let answer = price(sum) else { return nil }
        return told("the cost", [MathLine(.symbol(answer))], lead + [Step("Add them up", "", [MathLine(.symbol(answer))])])
    }

    // MARK: Kinds of thing in a bag or a class

    /// "A bag contains x red counters, 2x blue counters and x + 4 green counters. There are 40 counters in total. Work out the number of green counters."
    private static func groupsOfThings(_ text: String) -> Problem? {
        let lines = sentences(text)
        guard (2...3).contains(lines.count) else { return nil }
        let item = "\(side) ([a-z]+)(?: ([a-z]+))?", list = "\(item)(?:, \(item))?(?:, \(item))?,? and \(item)"
        var named: [(name: String, thing: String, size: Expr)] = [], total: Rational?
        guard let first = whole("(?:there are|(?:a|the|an) [a-z]+ (?:contains|has|holds)(?: only)?|in (?:a|the) [a-z]+,? there are) \(list)(?:,? (?:in|at|on) (?:a|the) [a-z]+(?: of (\\d+)(?: [a-z]+)?)?)?", lines[0]) else { return nil }
        for index in stride(from: 1, through: 10, by: 3) where !first[index].isEmpty {
            guard let size = Parser.expression(first[index]) else { return nil }
            named.append((first[index + 1].lowercased(), first[index + 2].lowercased(), size))
        }
        total = first[13].isEmpty ? nil : Rational.parse(first[13])
        if lines.count == 3 {
            guard total == nil, let found = whole("(?:there are|the [a-z]+ (?:contains|has|holds)) (?:a total of )?(\\d+)(?: [a-z]+)?(?: (?:in total|altogether|in the [a-z]+|in the [a-z]+ (?:in total|altogether)))?|the total number of [a-z]+(?: in the [a-z]+)? is (\\d+)|in total,? there are (\\d+) [a-z]+(?: in the [a-z]+)?", lines[1]) else { return nil }
            total = Rational.parse(found[1] + found[2] + found[3])
        }
        let letters = named.reduce(into: Set<String>()) { $0.formUnion($1.size.symbols) }
        guard let total, named.count >= 2, Set(named.map(\.name)).count == named.count, letters.count == 1, let x = letters.first, let (value, steps) = solved(Equation(left: .add(named.map(\.size)), right: exact(total)), x, positive: true) else { return nil }
        let sizes = named.map { Simplify.run($0.size.substituting(x, with: value)) }
        // (Things come in whole numbers.)
        guard sizes.allSatisfy({ ($0.number?.integer ?? -1) >= 0 }) else { return nil }
        let lead = [Step("Make an equation", "They add up to \(shown(total)).", [MathLine(.add(named.map(\.size)), exact(total))])] + steps
        let ask = lines[lines.count - 1]
        if whole("\(find) (?:the )?(?:value of )?\(x)", ask) != nil { return told("find \(x)", [MathLine(.symbol(x), value)], lead) }
        guard let found = whole("(?:\(find) (?:the )?number of|how many) ([a-z]+)(?: [a-z]+)?(?: (?:are )?(?:there )?(?:are )?(?:in the [a-z]+)?)?", ask), let place = named.firstIndex(where: { $0.name == found[1].lowercased() }) else { return nil }
        return told("the number", [MathLine(sizes[place])], lead + [Step("Put \(x) = \(Format.text(value)) in", "", [MathLine(named[place].size.substituting(x, with: value), sizes[place])])])
    }

    // MARK: Amounts linked to each other

    /// "Tom is x years old. Sam is 3 years older than Tom. Ali is twice as old as Tom. The sum of their ages is 51. Find the value of x."
    private static func linked(_ text: String) -> Problem? {
        var lines = sentences(text.replacingOccurrences(of: #"(?<=[a-z\d]) and (?=(?-i:[A-Z][a-z]+) (?:is|has|gets|scores|scored|got) )"#, with: ". ", options: .regularExpression))
        guard (3...7).contains(lines.count) else { return nil }
        lines = lines.map { $0.replacingOccurrences(of: "£", with: "") }
        let person = "((?-i:[A-Z][a-z]+))", verb = "(?:is|has|gets|got|receives|scored|scores)", many = "(\\d+|two|three|four|five|six|seven|eight|nine|ten)"
        var amounts: [String: Expr] = [:], order: [String] = [], letter: String?, things: String?
        var waiting: [(name: String, from: String, change: (Expr) -> Expr)] = []
        func isThing(_ word: String) -> Bool {
            let word = word.lowercased()
            if word.isEmpty { return true }
            if things == nil { things = word }
            return things == word
        }
        let ask = lines.removeLast()
        var total: Rational?, everyone = Set<String>()
        // "In 5 years' time the sum of their ages will be 50", "4 years ago Ann was twice as old as Ben"
        var later: (years: Rational, who: [String], times: Rational)?
        for line in lines {
            if let found = whole("\(person) \(verb) ([a-z])(?: years old| years| ([a-z]+))?", line), found[2].count == 1 {
                guard letter == nil || letter == found[2], amounts[found[1]] == nil, isThing(found[3]) else { return nil }
                letter = found[2]; amounts[found[1]] = .symbol(found[2]); order.append(found[1])
            } else if let found = whole("\(person) \(verb) \(many) (?:years? )?(?:(more|fewer|less|older|younger)(?: ([a-z]+))?|([a-z]+) (more|fewer|less)) than \(person)(?: (?:has|does|is))?", line), let by = count(found[2]) {
                guard isThing(found[4] + found[5]) else { return nil }
                let isMore = ["more", "older"].contains((found[3] + found[6]).lowercased())
                waiting.append((found[1], found[7], { .add([$0, exact(isMore ? by : by.negated)]) })); order.append(found[1])
            } else if let found = whole("\(person) \(verb) (twice|double|half|(?:\(many)) times) (?:as (?:old|many(?: ([a-z]+))?|much)(?: money)? as|the (?:number of ([a-z]+)|age|amount)(?: (?:of|as|that))?) \(person)(?: (?:has|does|is))?", line) {
                guard isThing(found[4] + found[5]) else { return nil }
                let how = found[2].lowercased()
                guard let times = how == "half" ? Rational.make(1, 2) : ["twice", "double"].contains(how) ? Rational(2) : count(found[3]) else { return nil }
                waiting.append((found[1], found[6], { .multiply([exact(times), $0]) })); order.append(found[1])
            } else if let found = whole("\(person)(?:, \(person))?(?:, \(person))?,? and \(person) (?:share|shared|have|had|get|got|scored?|collect(?:ed)?)(?: a total of)? (\\d+)(?: ([a-z]+))?(?: (?:between them|in total|altogether))?", line), let sum = Rational.parse(found[5]) {
                // "Tom, Ben and Sam share £80."
                guard total == nil, everyone.isEmpty, isThing(found[6]) else { return nil }
                everyone = Set(found[1...4].filter { !$0.isEmpty })
                total = sum
            } else if let found = whole("\(person) is (twice|\(many) times) \(person)'s age", line), let times = found[2].lowercased() == "twice" ? Rational(2) : count(found[3]) {
                waiting.append((found[1], found[4], { .multiply([exact(times), $0]) })); order.append(found[1])
            } else if let found = whole("(?:in \(many) years?(?:'s?)?(?: time)?|\(many) years? (ago|from now)),? (?:the (?:sum|total) of (?:their|the \\w+|all (?:three|\\w+) of their) ages (?:will be|was) (\\d+)|\(person) (?:will be|was) (?:(twice|\(many) times)|(\\d+) years (older|younger)) (?:as old as|than) \(person)(?: (?:will be|was))?)", line), let years = count(found[1] + found[2]) {
                let shift = found[3].lowercased() == "ago" ? years.negated : years
                guard later == nil, found[8].isEmpty else { return nil }
                if !found[4].isEmpty { guard total == nil, let sum = Rational.parse(found[4]) else { return nil }; total = sum; later = (shift, [], Rational(1)) }
                else { guard let times = found[6].lowercased() == "twice" ? Rational(2) : count(found[7]) else { return nil }; later = (shift, [found[5], found[10]], times) }
            } else if let found = whole("(?:the (?:sum|total) of (?:their|the \\w+|all (?:three|\\w+) of their) (?:ages|scores|[a-z]+) is|(?:in total,? |altogether,? |between them,? |together,? )?(?:the \\w+ of them|they)(?: all)? (?:have|has|scored|score|got)(?: a total of)?|the total number of ([a-z]+) is|there are) (\\d+)(?: years)?(?: ([a-z]+))??(?: (?:in total|altogether|between them|in all))?", line), let sum = Rational.parse(found[2]) {
                guard total == nil, isThing(found[1] + found[3]) else { return nil }
                total = sum
            } else { return nil }
        }
        // Each one from the one it's said to go by.
        for _ in 0..<6 {
            for (index, link) in waiting.enumerated().reversed() {
                guard let from = amounts[link.from] else { continue }
                guard amounts[link.name] == nil else { return nil }
                amounts[link.name] = link.change(from)
                waiting.remove(at: index)
            }
        }
        if amounts.isEmpty, let root = Set(waiting.map(\.from)).subtracting(waiting.map(\.name)).first, Set(waiting.map(\.from)).subtracting(waiting.map(\.name)).count == 1 {
            // Nobody's amount is given a letter, so the one the rest go by gets one.
            letter = "x"; amounts[root] = .symbol("x"); order.insert(root, at: 0)
            for _ in 0..<6 {
                for (index, link) in waiting.enumerated().reversed() where amounts[link.from] != nil {
                    guard amounts[link.name] == nil else { return nil }
                    amounts[link.name] = link.change(amounts[link.from]!)
                    waiting.remove(at: index)
                }
            }
        }
        let inTurn = "Take the sentences one at a time, and write each amount using \(letter ?? "the letter")."
        guard waiting.isEmpty, let x = letter, amounts.count >= 2, Set(order).count == amounts.count, everyone.isEmpty || everyone == Set(order) else { return nil }
        let said = order.map { MathLine(.symbol($0), Simplify.run(amounts[$0]!), relation: ":") }
        func then(_ name: String) -> Expr { .add([amounts[name]!, exact(later?.years ?? Rational(0))]) }
        let sum = Expr.add(order.map { later == nil ? amounts[$0]! : then($0) })
        if let later {
            // Everyone is that much older, or younger, by then.
            var match = Equation(left: sum, right: total.map(exact) ?? .zero)
            if later.who.count == 2 {
                guard total == nil, later.who.allSatisfy({ amounts[$0] != nil }), later.who[0] != later.who[1] else { return nil }
                match = Equation(left: then(later.who[0]), right: .multiply([exact(later.times), then(later.who[1])]))
            }
            guard let (value, steps) = solved(match, x, positive: true), value.number?.rational != nil, order.allSatisfy({ (Simplify.run(then($0).substituting(x, with: value)).number?.integer ?? -1) >= 0 }) else { return nil }
            let years = shown(later.years.numerator < 0 ? later.years.negated : later.years)
            let lead = [Step("Write each one with \(x)", inTurn, said), Step("Make an equation", "\(later.years.numerator < 0 ? "\(years) years ago each of them was \(years) younger" : "In \(years) years each of them is \(years) older").", [MathLine(match.left, match.right)])] + steps
            guard let found = whole("how old (?:is|are) \(person)(?: now| today)?|\(find) (?:how old \(person) is(?: now| today)?|\(person)'s? (?:present |current )?age(?: now| today)?|(?:the )?(?:value of )?(?-i:\(x)))", ask) else { return nil }
            guard let who = found.dropFirst().first(where: { !$0.isEmpty }) else { return told("find \(x)", [MathLine(.symbol(x), value)], lead) }
            guard let expr = amounts[who] else { return nil }
            let answer = Simplify.run(expr.substituting(x, with: value))
            return told(who, [MathLine(answer)], lead + (expr == .symbol(x) ? [] : [Step("Work out \(who)'s", "Put your value of \(x) into \(Format.text(Simplify.run(expr))).", [MathLine(expr.substituting(x, with: value), answer)])]))
        }
        if total == nil, let found = whole("(?:\(find)|write|give) an expression(?:,? in terms of \(x),?)? for (?:\(person)'s? (?:age|score)|the number of [a-z]+ (?:that )?\(person) (?:has|gets|got)|the amount (?:of money )?(?:that )?\(person) has)(?:,? in terms of \(x))?", ask) {
            guard let expr = amounts[found[1] + found[2] + found[3]], expr != .symbol(x) else { return nil }
            return told("the expression", [MathLine(Simplify.expand(expr))], [Step("Write each one with \(x)", inTurn, said)])
        }
        if total == nil {
            guard whole("(?:\(find)|write|give) an expression(?:,? in terms of \(x),?)? for (?:the (?:sum|total) of their ages|the total (?:number of [a-z]+|age|amount)(?: (?:they|the \\w+ of them) (?:have|has)(?: altogether| in total)?)?)(?:,? in terms of \(x))?", ask) != nil else { return nil }
            return told("the total", [MathLine(Simplify.expand(sum))], [Step("Write each one with \(x)", inTurn, said), Step("Add them up", "Then collect the terms that match.", [MathLine(Simplify.expand(sum))])])
        }
        guard let total, let (value, steps) = solved(Equation(left: sum, right: exact(total)), x, positive: true), value.number?.rational != nil else { return nil }
        let lead = [Step("Write each one with \(x)", inTurn, said), Step("Make an equation", "They add up to \(shown(total)).", [MathLine(sum, exact(total))])] + steps
        if whole("\(find) (?:the )?(?:value of )?\(x)", ask) != nil, text.range(of: "\\b\(x)\\b", options: .regularExpression) != nil { return told("find \(x)", [MathLine(.symbol(x), value)], lead) }
        guard let found = whole("how (?:old|many(?: [a-z]+)?|much(?: money)?) (?:is|does|did|has) \(person)(?: (?:have|get|receive|score|got))?|\(find) how (?:old|many(?: [a-z]+)?|much(?: money)?) \(person) (?:is|has|gets|got|receives|scored)|\(find) the amount (?:of money )?(?:that )?\(person) (?:has|gets|got|receives)|\(find) \(person)'s? (?:age|score)|\(find) (?:the )?(?:number of [a-z]+|age|score) (?:of |that )?\(person)(?: (?:has|gets|got|have))?", ask), let who = found.dropFirst().first(where: { !$0.isEmpty }), let expr = amounts[who] else { return nil }
        let answer = Simplify.run(expr.substituting(x, with: value))
        return told(who, [MathLine(answer)], lead + (expr == .symbol(x) ? [] : [Step("Work out \(who)'s", "Put your value of \(x) into \(Format.text(Simplify.run(expr))).", [MathLine(expr.substituting(x, with: value), answer)])]))
    }
}
