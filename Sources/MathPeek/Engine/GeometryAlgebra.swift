import Foundation

/// A shape with a letter in its sides: "The sides of a right-angled triangle are x cm, (x + 7) cm and (x + 8) cm. Find x",
/// "A rectangle has length (2x + 3) cm and width x cm. Its perimeter is 36 cm. Work out its area". What's said about the
/// shape makes an equation, and only a value that leaves every side longer than nothing is an answer.
enum GeometryAlgebra {
    private static let verb = GeometryWords.verb
    /// A side with the letter in it, or a plain number: "(x + 7) cm", "2x", "5 cm".
    private static let side = #"(\((?:\d*(?-i:[a-z]) ?[-+] ?\d+(?:\.\d+)?|\d+(?:\.\d+)? ?[-+] ?\d*(?-i:[a-z]))\)|\d*(?-i:[a-z]) ?[-+] ?\d+(?:\.\d+)?|\d*(?-i:[a-z])(?![A-Za-z])|\d+(?:\.\d+)?)(?: ?(mm|cm|m|km)(?![A-Za-z^]))?"#

    static func problem(_ given: GeometryWords) -> Problem? {
        guard given.has(#"\b(?:triangle|rectangle|square)\b"#), given.has(#"(?<![A-Za-z])\d*(?-i:[b-hj-z])(?![A-Za-z'])"#), !given.has(#"(?-i:\b[A-Z]{2,4}\b)|°|\b(?:angles?|circle|similar|and a|both|another|two (?:rectangles|squares|triangles)|same|equal to|twice|half|more than|less than)\b"#) else { return nil }
        return shape(given)
    }

    /// A side as so many of the letter and so much more.
    private struct Line {
        var many: GeometryExact, more: GeometryExact, text: String
        func at(_ x: Double) -> Double { many.double * x + more.double }
        var expr: (Expr) -> Expr { { many.expr * $0 + more.expr } }
        var inSum: String { many.double == 0 || (more.double == 0 && many.double == 1) ? text : "(\(text))" }
    }

    private static func line(_ words: String, _ letter: String) -> Line? {
        let text = words.trimmingCharacters(in: CharacterSet(charactersIn: "() "))
        guard let expr = Parser.expression(text), expr.symbols.isSubset(of: [letter]) else { return nil }
        func at(_ x: Int) -> GeometryExact? { Simplify.run(expr.substituting(letter, with: .integer(x))).number?.rational.map { GeometryExact($0) } }
        guard let zero = at(0), let one = at(1) else { return nil }
        return Line(many: one - zero, more: zero, text: Format.text(expr))
    }

    private static func shape(_ start: GeometryWords) -> Problem? {
        var words = start
        guard let kind = ["triangle", "rectangle", "square"].first(where: { words.has(#"\b\#($0)\b"#) }), words.takeAll(#"\b(?:triangle|rectangle|square)\b"#).allSatisfy({ $0[0].lowercased() == kind }) else { return nil }
        let isRight = words.take(#"\bright[- ]angled?\b"#) != nil
        guard !isRight || kind == "triangle" else { return nil }
        // What's asked for: the letter, or the shape's size once it's known.
        let size = #"area|perimeter|(?:length of the )?(?:longest|shortest|hypotenuse)(?: side)?|length|width"#
        var ask = ""
        if let found = words.take(#"\b(?:hence |then )?(?:\#(verb)|solve for|show that) (?:the )?(?:possible )?(?:value of )?((?-i:[a-z]))(?![A-Za-z])"#) { ask = found[1] }
        else if let found = words.take(#"\b\#(verb) (?:the |its )?(\#(size))(?: of (?:the|this) (?=\|))?"#) { ask = found[1].lowercased() }
        guard !ask.isEmpty, words.take(#"\b\#(verb)\b"#) == nil else { return nil }
        // Its sides.
        var sides: [Line] = [], unit: String?, letters = Set<String>()
        var texts: [[String]] = []
        let joined = #"(?:,| and|, and) ?"#
        if kind == "triangle", let found = words.take(#"(?:\b(?:the |its |has |have |with |three |of )*(?:sides|side lengths|lengths)(?: of)?(?: the| a)?(?: ?\|)?(?: sides)?(?: are| of| have| lengths?|:| is| measure)* ?)?"# + side + #", ?"# + side + joined + side) { texts = [[found[1], found[2]], [found[3], found[4]], [found[5], found[6]]] }
        else if kind == "rectangle" {
            let name = { (word: String) in #"(?:\b(?:the |its |has |with |of |a |and )*(?:\#(word))(?: of (?:the |a )?\|)?(?: is| of| =|:)* ?)"# }
            if let found = words.take(#"(?:\b(?:the |its |has |with )*(?:sides|dimensions|measures|measuring|is)(?: of)?(?: lengths?)?(?: are)? ?)"# + side + #" ?(?:\bby\b|×|and) ?"# + side) { texts = [[found[1], found[2]], [found[3], found[4]]] }
            else if let long = words.take(name("length|base") + side), let wide = words.take(name("width|height") + side) { texts = [[long[1], long[2]], [wide[1], wide[2]]] }
            else if let long = words.take(side + " long"), let wide = words.take(side + " wide") { texts = [[long[1], long[2]], [wide[1], wide[2]]] }
        } else if kind == "square", let found = words.take(#"\b(?:the |its |has |with |a |of |each )*(?:sides?|side lengths?)(?: of)?(?: lengths?)?(?: is| of| are|:)* ?"# + side) { texts = [[found[1], found[2]]] }
        guard !texts.isEmpty else { return nil }
        for text in texts {
            for found in text[0] where found.isLetter { letters.insert(String(found)) }
            if !text[1].isEmpty { guard unit == nil || unit == text[1] else { return nil }; unit = text[1] }
        }
        guard letters.count == 1, let letter = letters.first, ask.count > 1 || ask == letter else { return nil }
        for text in texts { guard let line = line(text[0], letter) else { return nil }; sides.append(line) }
        // What's said about it.
        var total: GeometryExact?, what = ""
        if let found = words.take(#"\b(?:the |its |has |have |and |with |a |an |where |given that |if )*(area|perimeter)(?: of (?:the |this )?\|)?(?: is| of| =|:)* ?(\d+(?:\.\d+)?)(?: ?(mm|cm|m|km)(\^2)?)?(?![A-Za-z^\d])"#) {
            what = found[1].lowercased()
            guard found[3].isEmpty || (found[3] == unit || unit == nil) && (what == "area") == !found[4].isEmpty else { return nil }
            if unit == nil, !found[3].isEmpty { unit = found[3] }
            total = GeometryExact.parse(found[2])
        }
        guard words.isUsedUp("where|all|measurements|lengths|sides|centimetres|positive|value|\(letter)|if|when|given|cm|metres") else { return nil }
        guard (total == nil) == isRight, what != ask else { return nil }
        // The equation, as a·x² + b·x + c = 0; a triangle's hypotenuse is whichever side comes out longest.
        func roots(_ a: GeometryExact, _ b: GeometryExact, _ c: GeometryExact) -> [GeometryValue] {
            if a.double == 0 { return b.double == 0 ? [] : [GeometryValue((GeometryExact(0) - c).expr / b.expr)].compactMap { $0 } }
            let inside = b * b - GeometryExact(4) * a * c
            guard inside.double.isFinite, inside.double >= 0 else { return [] }
            let root = Simplify.run(.power(inside.expr, .half))
            return (inside.double == 0 ? [GeometryExact(1)] : [GeometryExact(1), GeometryExact(-1)]).compactMap { GeometryValue(((GeometryExact(0) - b).expr + $0.expr * root) / (GeometryExact(2) * a).expr) }
        }
        func square(_ line: Line) -> [GeometryExact] { [line.many * line.many, GeometryExact(2) * line.many * line.more, line.more * line.more] }
        func times(_ one: Line, _ two: Line) -> [GeometryExact] { [one.many * two.many, one.many * two.more + two.many * one.more, one.more * two.more] }
        var found: [(value: GeometryValue, equation: String, reason: String, quadratic: [GeometryExact])] = []
        func fits(_ value: GeometryValue) -> Bool { sides.allSatisfy { $0.at(value.size) > 1e-9 } }
        if isRight {
            for long in 0..<3 {
                let short = (0..<3).filter { $0 != long }, a = square(sides[short[0]]), b = square(sides[short[1]]), c = square(sides[long])
                let sum = (0..<3).map { a[$0] + b[$0] - c[$0] }
                for value in roots(sum[0], sum[1], sum[2]) where fits(value) && short.allSatisfy({ sides[$0].at(value.size) < sides[long].at(value.size) }) {
                    found.append((value, "\(sides[short[0]].inSum)² + \(sides[short[1]].inSum)² = \(sides[long].inSum)²", "Pythagoras: the squares of the two shorter sides add up to the square of the longest side.", sum))
                }
            }
        } else if let total {
            var sum: [GeometryExact], equation: String, reason: String
            let shown = Format.text(total.expr)
            if what == "perimeter" {
                let all = kind == "triangle" ? sides : (kind == "rectangle" ? sides + sides : [sides[0], sides[0], sides[0], sides[0]])
                sum = [GeometryExact(0), all.reduce(GeometryExact(0)) { $0 + $1.many }, all.reduce(GeometryExact(0)) { $0 + $1.more } - total]
                equation = (kind == "triangle" ? sides.map(\.inSum).joined(separator: " + ") : (kind == "rectangle" ? "2 × \(sides[0].inSum) + 2 × \(sides[1].inSum)" : "4 × \(sides[0].inSum)")) + " = \(shown)"
                reason = "The perimeter is all the sides added up."
            } else {
                guard kind != "triangle" else { return nil }
                let two = kind == "square" ? sides[0] : sides[1]
                sum = times(sides[0], two)
                sum[2] = sum[2] - total
                equation = (kind == "square" ? "\(sides[0].inSum)²" : "\(sides[0].inSum) × \(two.inSum)") + " = \(shown)"
                reason = kind == "square" ? "The area of a square is its side squared." : "The area is length × width."
            }
            // (Three sides make a triangle only where the longest is less than the other two together.)
            for value in roots(sum[0], sum[1], sum[2]) where fits(value) {
                let lengths = sides.map { $0.at(value.size) }
                if kind == "triangle", (lengths.max() ?? 0) * 2 >= lengths.reduce(0, +) { continue }
                found.append((value, equation, reason, sum))
            }
        }
        // One value only: a question with two would need to say which.
        guard let first = found.first, found.allSatisfy({ abs($0.value.size - first.value.size) < 1e-9 }) else { return nil }
        let x = first.value
        func shown(_ value: GeometryValue) -> Expr { value.isNeat ? value.written : .number(.real(value.size)) }
        var steps = [Step("Make an equation", first.reason, [MathLine(.symbol(first.equation))])]
        let q = first.quadratic
        if q[0].double != 0 {
            // (Written with its square positive.)
            let t = q[0].double < 0 ? q.map { GeometryExact(0) - $0 } : q
            let sign = Simplify.run(t[0].expr * .power(.symbol(letter), .two) + t[1].expr * .symbol(letter) + t[2].expr)
            steps.append(Step("Multiply out and collect everything on one side", first.equation.contains(")²") ? "A bracket squared is the bracket times itself. Leave 0 on the other side." : "Leave 0 on the other side, ready to solve.", [MathLine(sign, .zero)]))
            let others = roots(q[0], q[1], q[2]).filter { abs($0.size - x.size) > 1e-9 }
            steps.append(Step("Solve the quadratic", others.isEmpty ? "" : "\(letter) = \(Format.text(shown(others[0]))) is left out: it would make a side no longer than nothing.", [MathLine(.symbol(letter), shown(x))])
                .hinted(nil, "Factorise it, or use the formula." + (others.isEmpty ? "" : " Leave out a value that would make a side 0 or negative.")))
        } else {
            steps.append(Step("Collect the terms", "Get the \(letter) terms on one side and the numbers on the other.", [MathLine(Simplify.run(q[1].expr * .symbol(letter)), (GeometryExact(0) - q[2]).expr)]))
            steps.append(Step("Solve it", "Divide both sides by what \(letter) is multiplied by.", [MathLine(.symbol(letter), shown(x))]))
        }
        if ask == letter { return words.problem(letter, x, unit: nil, name: letter, steps: steps) }
        // Then the size that's asked for.
        let lengths = sides.compactMap { GeometryValue($0.expr(x.exact)) }
        guard lengths.count == sides.count else { return nil }
        steps.append(Step("Find the sides", "Put \(letter) = \(Format.text(shown(x))) into each.", zip(sides, lengths).map { MathLine(.symbol($0.text), shown($1), suffix: unit) }))
        let ordered = lengths.sorted { $0.size < $1.size }
        var result: GeometryValue?, sum = "", power = 1
        switch ask {
        case "area":
            power = 2
            if kind == "triangle" { guard isRight else { return nil }; result = GeometryValue(ordered[0].exact * ordered[1].exact / .two); sum = "½ × \(ordered[0].inSum) × \(ordered[1].inSum)" }
            else { let two = kind == "square" ? lengths[0] : lengths[1]; result = GeometryValue(lengths[0].exact * two.exact); sum = "\(lengths[0].inSum) × \(two.inSum)" }
        case "perimeter":
            let all = kind == "triangle" ? lengths : (kind == "rectangle" ? lengths + lengths : [lengths[0], lengths[0], lengths[0], lengths[0]])
            result = GeometryValue(.add(all.map(\.exact)))
            sum = all.map(\.inSum).joined(separator: " + ")
        case "length" where kind != "triangle": result = lengths[0]
        case "width" where kind == "rectangle": result = lengths[1]
        default:
            guard kind != "square" else { return nil }
            if ask.contains("hypotenuse") { guard isRight else { return nil } }
            result = ask.contains("shortest") ? ordered.first : (ask.contains("longest") || ask.contains("hypotenuse") ? ordered.last : nil)
        }
        guard let result else { return nil }
        let how = power == 2 ? (kind == "triangle" ? "Half the base times the height: the two shorter sides are at right angles." : "Length × width.") : (ask == "perimeter" ? "Add up all the sides." : "")
        if !sum.isEmpty { steps.append(Step("Work out the \(ask)", how, [MathLine(.symbol(sum), shown(result), suffix: unit.flatMap { GeometryUnit($0, power: power) }?.text)])) }
        guard words.form.unit == nil || words.form.unit == unit.flatMap({ GeometryUnit($0, power: power) }) else { return nil }
        return words.problem(ask.contains("area") || ask.contains("perimeter") ? "\(ask) of the \(kind)" : ask, result, unit: unit.flatMap { GeometryUnit($0, power: power) }, steps: steps)
    }
}
