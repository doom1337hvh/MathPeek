import Foundation

/// A line of working from a geometry question, with one length or angle left to find: "sin 35° = BC/12",
/// "AC² = 8² + 15²", "sin A/7 = sin 50°/9", "10² = 6² + 7² − 2 × 6 × 7 × cos x"; and a formula for a shape with
/// its numbers, "V = πr²h, r = 4, h = 9". What's found is a length or a triangle's angle, so a negative
/// length, or an angle that would take the triangle past 180°, isn't an answer.
enum GeometryEquations {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 160, input.contains("=") || input.contains("π") || input.contains("⁻¹") else { return nil }
        let text = plain(input)
        return formula(text) ?? equation(text)
    }

    private static func plain(_ input: String) -> String {
        var text = input
        for (from, to) in [("–", "-"), ("−", "-"), ("—", "-"), ("×", "*"), ("·", "*"), ("÷", "/"), ("∕", "/"), ("²", "^2"), ("³", "^3"), ("º", "°"), ("˚", "°"), ("∠", " angle "), ("½", "(1/2)"), ("⅓", "(1/3)"),
                           ("¼", "(1/4)"), ("⅔", "(2/3)"), ("\u{00A0}", " "), ("\n", " ; "), ("[", "("), ("]", ")"), ("{", "("), ("}", ")")] { text = text.replacingOccurrences(of: from, with: to) }
        for (pattern, new) in [(#"\bpi\b"#, "π"), (#"\(\d+ marks?\)|\[\d+ marks?\]"#, " "), (#"\^\(([23])\)"#, "^$1"), (#"(?<=[0-9)]) ?[xX](?= ?[0-9(])"#, "*"), (#"(?<=\d) (?=°)"#, ""), (#"\s+"#, " ")] {
            text = text.replacingOccurrences(of: pattern, with: new, options: .regularExpression)
        }
        return text.trimmingCharacters(in: .whitespaces)
    }

    private static func groups(_ pattern: String, _ text: String, anyCase: Bool = false) -> [String]? {
        guard let match = Patterns.expression(pattern: pattern, options: anyCase ? [.caseInsensitive] : [])?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    private static func every(_ pattern: String, _ text: String) -> [String] {
        guard let regex = Patterns.expression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    // MARK: An equation with one thing to find

    private static let trig = "sin|cos|tan"

    private static func equation(_ whole: String) -> Problem? {
        var text = whole, form = GeometryForm()
        // What's asked for, and how it's to be given, after the equation or in front of it.
        if let found = groups(#"[,.;]? ?\(?(?:give (?:your|the) answer )?(?:correct )?to (\d) (?:decimal places?|d\.? ?p\.?)\)?\.?"#, text, anyCase: true) { form.places = Int(found[1]); form.said = "\(found[1]) decimal place\(found[1] == "1" ? "" : "s")"; text = text.replacingOccurrences(of: found[0], with: " ") }
        else if let found = groups(#"[,.;]? ?\(?(?:give (?:your|the) answer )?(?:correct )?to (\d) (?:significant figures?|s\.? ?f\.?)\)?\.?"#, text, anyCase: true) { form.figures = Int(found[1]); form.said = "\(found[1]) significant figure\(found[1] == "1" ? "" : "s")"; text = text.replacingOccurrences(of: found[0], with: " ") }
        var asked: String?
        let name = #"(?:the )?(?:length of |size of |value of )?(?:the )?(?:side |angle )?([A-Z]{2,3}|[A-Za-zθ]|x)"#
        if let found = groups(#"[,.;]? ?\b(?:[Ff]ind|[Ww]ork out|[Cc]alculate|[Ss]olve for) \#(name)\.?$"#, text) ?? groups(#"^(?:[Ff]ind|[Ww]ork out|[Cc]alculate) \#(name) (?:if|when|where|given(?: that)?) "#, text) {
            asked = found[1]
            text = text.replacingOccurrences(of: found[0], with: "")
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " ;,.")).trimmingCharacters(in: .whitespaces)
        // "sin θ = opp/hyp = 3/8": the ratio's own name says it's a right-angled triangle.
        var isRight = false
        if let found = groups(#"= ?(?:opp|adj|hyp|O|A|H)(?:osite|acent|otenuse)? ?/ ?(?:opp|adj|hyp|O|A|H)(?:osite|acent|otenuse)? ?(?==)"#, text) { text = text.replacingOccurrences(of: found[0], with: ""); isRight = true }
        // A line that goes on: "x² = 11² − 6² x = √85 =", "AC² = 5² + 12² = 169, AC =". The last piece is only the start of the answer.
        var parts = text.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        while parts.count > 2, parts.last?.isEmpty ?? false { parts.removeLast() }
        guard parts.count >= 2, !parts[0].isEmpty else { return nil }
        if parts.count == 2, parts[1].isEmpty { return nil }
        // The next line's name stuck to the end of this one: "169, AC" or "11² − 6² x".
        // (Where its root is written next, that says it's the positive one that's meant.)
        var root: Double?
        let nameAtEnd = #"[ ,;]+(?:angle )?([A-Z]{2,3}|[a-zθ])$"#
        for index in 1..<parts.count {
            guard let found = groups(nameAtEnd, parts[index]), groups(#"(?<![A-Za-z])\#(found[1])(?![A-Za-z])"#, parts[0]) != nil else { continue }
            parts[index] = String(parts[index].dropLast(found[0].count)).trimmingCharacters(in: CharacterSet(charactersIn: " ,;"))
            if index + 1 < parts.count { root = Parser.expression(parts[index + 1])?.evaluate() }
            parts = Array(parts[0...index])
            break
        }
        // Middle pieces have to agree: a value worked out already on the way.
        guard parts.count <= 3, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
        // The one thing without a value.
        let line = parts.joined(separator: " = ")
        let bare = line.replacingOccurrences(of: #"\b(?:a|arc)?(?:\#(trig))(?:\^-1|⁻¹|\^\(-1\))?"#, with: " ", options: .regularExpression)
        let names = Set(every(#"(?:angle )?[A-Z]{3}(?![A-Za-z])|(?<![A-Za-z])(?:opposite|adjacent|hypotenuse|opp|adj|hyp)(?![A-Za-z])|(?<![A-Za-z])[A-Z]{2}(?![A-Za-z])|(?<![A-Za-z])(?:angle )?[A-Za-zθαβ](?![A-Za-z])|[A-Za-z]{2,}"#, bare).map { $0.replacingOccurrences(of: "angle ", with: "") })
        guard names.count == 1, let unknown = names.first, asked == nil || asked == unknown else { return nil }
        let isNamedSide = groups(#"^(?:[A-Z]{2}|opposite|adjacent|hypotenuse|opp|adj|hyp)$"#, unknown) != nil, isNamedAngle = groups(#"^[A-Z]{3}$"#, unknown) != nil
        guard isNamedSide || isNamedAngle || unknown.count == 1, unknown != "e", unknown != "π" else { return nil }
        if isNamedSide || isNamedAngle, Set(unknown).count != unknown.count, unknown.first?.isUppercase ?? false { return nil }
        // Read with a letter in its place, then worked out.
        let letter = "x"
        func read(_ part: String) -> Expr? {
            var part = part.replacingOccurrences(of: #"(?:\bangle )?(?<![A-Za-z])\#(unknown)(?![A-Za-z])"#, with: "(\(letter))", options: .regularExpression)
            part = part.replacingOccurrences(of: "°", with: "")
            // "cos 48" after a bracket or a number is multiplied; "sin(A)" is sin A.
            part = part.replacingOccurrences(of: #"(?<=[\d)])\s*(?=(?:\#(trig)))"#, with: "*", options: .regularExpression)
            part = part.replacingOccurrences(of: #"(\#(trig)) ?\(\(x\)\)"#, with: "$1(x)", options: .regularExpression)
            // "sin 42)/14" and "sin A/7": the angle is only what's next to it.
            part = part.replacingOccurrences(of: #"(\#(trig)) ?(\d+(?:\.\d+)?|\(x\))(?! ?\^)"#, with: "($1($2))", options: .regularExpression).replacingOccurrences(of: "((x))", with: "(x)")
            return Parser.expression(part)
        }
        guard let left = read(parts[0]), let right = read(parts[1]), left.symbols.union(right.symbols) == [letter] else { return nil }
        // The unknown on one side only, and a third piece equal to the second.
        let (side, value, valueText) = left.contains(letter) ? (left, right, parts[1]) : (right, left, parts[0])
        guard side.contains(letter), !value.contains(letter), let size = value.evaluate(), size.isFinite else { return nil }
        if parts.count == 3 {
            guard !right.contains(letter), let last = read(parts[2]), last.symbols.isEmpty, let end = last.evaluate(), abs(end - size) <= 0.006 * abs(size) else { return nil }
        }
        // Which kind of equation it is.
        let sines = every(#"\bsin ?\(?\d+(?:\.\d+)?"#, line).compactMap { Double($0.filter { $0.isNumber || $0 == "." }) }
        let isSineRule = sines.count == 1 && groups(#"\bsin\b.*\bsin\b"#, line) != nil && groups(#"\b(?:cos|tan)\b|\+|(?<=[\d)]) ?-"#, line) == nil && line.contains("/")
        let isCosineRule = groups(#"\bcos\b"#, line) != nil && every(#"\^2"#, line).count == 3 && groups(#"- ?\(?2 ?[*(\dA-Za-z]"#, line) != nil || (groups(#"^cos"#, line) != nil && every(#"\^2"#, line).count == 3)
        let inTrig = findTrig(side, letter)
        // (One letter in any other equation is algebra's, or a trig equation with angles all round the circle.)
        // "4/3 × π × r³ = 288π": π and a power of one letter make it a circle's or a solid's radius, which isn't negative.
        let isRound = ["r", "R", "d", "h", "x"].contains(unknown) && line.contains("π") && groups(#"\^[23]"#, side == left ? parts[0] : parts[1]) != nil && (side.evaluate([letter: 0]).map { abs($0) < 1e-12 } ?? false) && value.symbols.isEmpty
            && (unknown != "x" || groups(#"\^3"#, line) != nil)
        let isGoingOn = root.map { $0 > 0 && abs($0 * $0 - size) < 0.006 * size } ?? false && side == .power(.symbol(letter), .two)
        guard isNamedSide || isNamedAngle || isSineRule || isCosineRule || isRight || isRound || isGoingOn else { return nil }
        if isRound { guard inTrig == nil, let ways = alone(side, letter, value), ways.count == 1, ways[0].power > 1 else { return nil } }
        guard (inTrig == nil) == (isNamedSide || (!isNamedAngle && inTrig == nil)) || isNamedAngle && inTrig == nil else { return nil }

        let title = isNamedAngle ? "angle \(unknown)" : unknown
        func shown(_ expr: Expr) -> String { Format.text(expr).replacingOccurrences(of: "/", with: "∕") }
        let sum = tidy(valueText)
        if let inTrig {
            // An angle: what its sine, cosine or tangent is, then the angle.
            guard isNamedAngle || unknown.count == 1, let found = alone(replacing(side, inTrig.node), "t", value) else { return nil }
            guard let ratio = found.first(where: { $0.power == 1 })?.value, found.count == 1, let size = ratio.evaluate(), size.isFinite else { return nil }
            var steps: [Step] = []
            let label = "\(inTrig.function.rawValue) \(unknown)"
            let first = GeometryValue(ratio)
            let isAlone = side == inTrig.node, isNumber = groups(#"^\(?-?[\d.]+\)?(?: ?/ ?\(?[\d.]+\)?)?$"#, valueText) != nil
            // ("sin x = 0.62" is where it's got to already.)
            if !isAlone || !isNumber || first?.isNeat != true {
                let how = isAlone ? "\(label) is on its own already. " + (valueText.contains(")/(") ? "Work out the top and the bottom first, then divide." : "The other side is one sum for the calculator.")
                    : (isCosineRule ? "Take the other two squares on its side away from both sides. Then divide by all that \(label) is multiplied by, minus sign and all." : found[0].why)
                steps.append(Step("Find \(label)", isAlone ? "Work out the other side." : how, [MathLine(.symbol(label), first?.isNeat ?? false ? first?.written ?? ratio : .symbol(GeometryValue.short(size)))])
                    .hinted(isAlone ? "Work out the other side" : "Get \(label) on its own", how))
            }
            let inverse: MathFunction = inTrig.function == .sin ? .asin : (inTrig.function == .cos ? .acos : .atan)
            guard size > 0 || inTrig.function == .cos, inTrig.function == .tan || abs(size) < 1 || (inTrig.function == .sin && size == 1), let angle = GeometryValue(.function(inverse, ratio)), let sharp = angle.exact.number?.rational != nil ? angle : GeometryValue(decimal: angle.size) else { return nil }
            steps.append(Step("Use \(Format.functionName(inverse))", "It gives the angle with that \(inTrig.function == .sin ? "sine" : (inTrig.function == .cos ? "cosine" : "tangent")).", [MathLine(.symbol(title), .symbol("\(Format.functionName(inverse))(\(first?.isNeat ?? false ? shown(first?.written ?? ratio) : GeometryValue.short(size)))"), .number(.real(angle.size)), suffix: "°")]))
            var angles = [sharp], note: String?
            if inTrig.function == .sin, sharp.size < 90, let blunt = GeometryValue(decimal: 180 - sharp.size) {
                if isSineRule, let other = sines.first {
                    // The other angle with that sine fits only where the three angles still come to 180°.
                    if blunt.size + other < 180 - 1e-9 { angles.append(blunt); steps.append(Step("The other angle with that sine", "sin is the same for an angle and for 180° less it. Both fit in a triangle with \(GeometryValue.short(other))°, so look at the triangle to see whether the angle is acute or obtuse.", [MathLine(.symbol("180 − \(GeometryValue.short(sharp.size))"), .number(.real(blunt.size)), suffix: "°")])
                        .hinted("Find the other angle with that sine", "An angle and 180° minus it have the same sine. Then see whether it fits in the triangle with the angle in the question.")) }
                    else { steps.append(Step("Only one angle fits", "180° less it has the same sine, but \(GeometryValue.short(blunt.size))° and \(GeometryValue.short(other))° are already too much for a triangle.")
                        .hinted("Check the other angle with that sine", "180° minus this angle has the same sine. Would it still fit in the triangle with the angle in the question?")) }
                } else if !isRight { note = "If the angle is obtuse it's \(Format.decimal(blunt.size))°: that has the same sine." }
            }
            let written = angles.compactMap { form.write($0, unit: nil, suffix: "°") }
            guard written.count == angles.count else { return nil }
            if let step = written[0].step { steps.append(step) }
            var problem = Geometry.told(title, written.map { MathLine(parts: [.symbol(title)] + $0.line.parts, suffix: "°") }, steps)
            problem.note = note
            return problem
        }
        // An angle given by its inverse: "angle BAC = cos⁻¹(5/9)"; or a length.
        guard let ways = alone(side, letter, value) else { return nil }
        if isNamedAngle {
            guard side == .symbol(letter), case .function(let function, _) = value, function.givesAngle, let angle = GeometryValue(value), angle.size > 0, let written = form.write(angle, unit: nil, suffix: "°") else { return nil }
            return Geometry.told(title, [MathLine(parts: [.symbol(title)] + written.line.parts, suffix: "°")], [Step("Use \(Format.functionName(function))", "It gives the angle with that ratio.", [MathLine(.symbol(title), .symbol(sum), .number(.real(angle.size)), suffix: "°")])] + (written.step.map { [$0] } ?? []))
        }
        let lengths = ways.compactMap { GeometryValue($0.root) }.filter { $0.size > 1e-9 }
        guard !lengths.isEmpty, lengths.count <= 2 else { return nil }
        var steps: [Step] = []
        if let way = ways.first {
            if way.power == 2 {
                guard let square = GeometryValue(way.value) else { return nil }
                let isPlain = side == .power(.symbol(letter), .two)
                let twoSquares = groups(#"^\(?[\d.]+\)?\^2 ?([+-]) ?\(?[\d.]+\)?\^2$"#, valueText)?[1]
                let how = !isPlain ? way.why : (twoSquares.map { "Square each number first, then \($0 == "+" ? "add" : "take away")." } ?? (isCosineRule ? "Put the whole of the other side into your calculator in one go, so nothing is rounded on the way." : ""))
                steps.append(Step(isPlain ? "Work out \(unknown)²" : "Get \(unknown)² on its own", how, [MathLine(parts: [.symbol("\(unknown)²")] + (isPlain ? [.symbol(sum)] : []) + [square.isNeat ? square.written : .symbol(GeometryValue.short(square.size))])]))
                steps.append(Step("Take the square root", "It's a length, so only the positive root counts.", [MathLine(.symbol(unknown), .symbol("√\(square.isNeat ? square.inSum : "(\(GeometryValue.short(square.size)))")"), lengths[0].isNeat ? lengths[0].written : .symbol(GeometryValue.short(lengths[0].size)))]))
            } else if way.power == 3 {
                guard let cube = GeometryValue(way.value) else { return nil }
                steps.append(Step("Get \(unknown)³ on its own", way.why, [MathLine(.symbol("\(unknown)³"), cube.isNeat ? cube.written : .symbol(GeometryValue.short(cube.size)))]))
                steps.append(Step("Take the cube root", "It undoes the cubing.", [MathLine(.symbol(unknown), .symbol("∛\(cube.isNeat ? cube.inSum : "(\(GeometryValue.short(cube.size)))")"), lengths[0].isNeat ? lengths[0].written : .symbol(GeometryValue.short(lengths[0].size)))]))
            } else if way.power == 0 {
                if let equal = quadratic(side, letter, value, unknown) { steps.append(Step("Make it a quadratic that equals 0", "Work out the numbers first, then get everything on one side.", [equal])) }
                steps.append(Step("Solve the quadratic", lengths.count < ways.count ? "Factorise it, or use the formula. A length can't be negative, so leave that solution out." : "Factorise it, or use the formula.", ways.compactMap { GeometryValue($0.root) }.map { MathLine(.symbol(unknown), $0.isNeat ? $0.written : .number(.real($0.size))) }))
            } else {
                steps.append(Step("Get \(unknown) on its own", way.why, [MathLine(.symbol(unknown), .symbol(way.sum(sum)), lengths[0].isNeat ? lengths[0].written : .symbol(GeometryValue.short(lengths[0].size)))]))
            }
        }
        let written = lengths.compactMap { form.write($0, unit: nil) }
        guard written.count == lengths.count else { return nil }
        if let step = written[0].step { steps.append(step) }
        return Geometry.told(unknown, written.map { MathLine(parts: [.symbol(unknown)] + $0.line.parts) }, approximation: written.count == 1 ? written[0].approximation : nil, steps)
    }

    /// "7² = x² + 5² − 2 × 5 × x × cos 60°" as x² − 5x − 24 = 0, where its numbers come out short enough to write.
    private static func quadratic(_ side: Expr, _ letter: String, _ value: Expr, _ unknown: String) -> MathLine? {
        guard let zero = side.evaluate([letter: 0]), let one = side.evaluate([letter: 1]), let minus = side.evaluate([letter: -1]), let whole = value.evaluate() else { return nil }
        let numbers = [(one + minus) / 2 - zero, (one - minus) / 2, zero - whole].map { (number: $0, near: ($0 * 1000).rounded() / 1000) }
        guard numbers.allSatisfy({ abs($0.number - $0.near) < 1e-9 }), let a = Rational.parse(String(format: "%.3f", numbers[0].near)), let b = Rational.parse(String(format: "%.3f", numbers[1].near)), let c = Rational.parse(String(format: "%.3f", numbers[2].near)) else { return nil }
        let x = Expr.symbol(unknown)
        return MathLine(Simplify.run(.add([.multiply([.number(.exact(a)), .power(x, .two)]), .multiply([.number(.exact(b)), x]), .number(.exact(c))])), .zero)
    }

    /// The maths as it was written, for the working.
    private static func tidy(_ text: String) -> String {
        var text = text
        for (from, to) in [("*", " × "), ("^2", "²"), ("^3", "³"), ("-", " − "), ("/", "∕"), ("  ", " "), ("  ", " ")] { text = text.replacingOccurrences(of: from, with: to) }
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// The sine, cosine or tangent the letter is inside, where it's inside one.
    private static func findTrig(_ expr: Expr, _ letter: String) -> (node: Expr, function: MathFunction)? {
        switch expr {
        case .function(let function, .symbol(letter)) where [.sin, .cos, .tan].contains(function): return (expr, function)
        case .add(let parts), .multiply(let parts): return parts.lazy.compactMap { findTrig($0, letter) }.first
        case .power(let base, _): return findTrig(base, letter)
        default: return nil
        }
    }

    private static func replacing(_ expr: Expr, _ node: Expr) -> Expr {
        if expr == node { return .symbol("t") }
        switch expr {
        case .add(let parts): return .add(parts.map { replacing($0, node) })
        case .multiply(let parts): return .multiply(parts.map { replacing($0, node) })
        case .power(let base, let exponent): return .power(replacing(base, node), exponent)
        default: return expr
        }
    }

    /// What a letter comes to, where the side it's on is a times it plus b, a times its square (or cube) plus b, a over it
    /// plus b, or a quadratic. `value` is what that power of it comes to.
    private static func alone(_ side: Expr, _ letter: String, _ value: Expr) -> [(power: Int, value: Expr, root: Expr, why: String, sum: (String) -> String)]? {
        func at(_ x: Double) -> Double? { side.evaluate([letter: x]) }
        func exactly(_ x: Int) -> Expr { Simplify.run(side.substituting(letter, with: .integer(x))) }
        guard let one = at(1), let two = at(2), let three = at(3), let five = at(5) else { return nil }
        func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= 1e-7 * max(1, abs(a), abs(b)) }
        func added(_ b: Double) -> String { b > 0 ? "Take away from both sides what's added to it." : "Add to both sides what's taken away from it." }
        // (⅓ × π × …, 4/3 × π × …: a third is undone by 3, before the rest.)
        func undoing(_ a: Double) -> String {
            let isThirds = [a, a / .pi].contains { close(3 * $0, (3 * $0).rounded()) && !close($0, $0.rounded()) }
            return isThirds ? "Undo the third first, by multiplying both sides by three. Then divide both sides by everything else it's multiplied by." : "Divide both sides by everything it's multiplied by."
        }
        // a/x + b: it has no value at 0.
        guard let zero = at(0), zero.isFinite else {
            let a = 2 * (one - two), b = one - a
            guard close(three, a / 3 + b), close(five, a / 5 + b), let v = value.evaluate(), abs(v - b) > 1e-12, a != 0 else { return nil }
            let top = close(b, 0) ? exactly(1) : Expr.number(.real(a)), under = close(b, 0) ? value : Expr.number(.real(v - b))
            guard let written = GeometryValue(top) else { return nil }
            let name = written.isNeat ? written.inSum : Format.text(top)
            return [(1, Simplify.run(top / under), Simplify.run(top / under), close(b, 0) ? "It's on the bottom, so multiply both sides by it. Then divide both sides by what's left beside it." : "Get the fraction on its own. Then multiply both sides by what's on the bottom, and divide.", { "\(name) ÷ (\($0))" })]
        }
        let b = exactly(0)
        func exact(_ expr: Expr) -> Expr { Simplify.run(expr) }
        if close(two - zero, 2 * (one - zero)), close(five - zero, 5 * (one - zero)), !close(one, zero) {
            let a = exact(exactly(1) - b), result = exact((value - b) / a)
            // Multiplied by 12 where it was over 12.
            let isOver = GeometryValue(exact(.one / a)).map { $0.isNeat && ($0.exact.number?.rational?.isInteger ?? false) && $0.size != 1 } ?? false
            let flipped = exact(.one / a), isPlain = close(zero, 0)
            let divided: String? = if case .power(let base, .minusOne) = a { Format.text(base) } else { isOver ? Format.text(flipped) : nil }
            let why = !isPlain ? (close(one - zero, 1) ? added(zero) : "Deal with what's added or taken away first. Then divide by what it's multiplied by.")
                : (close(one, 1) ? "" : (divided.map { "It's divided by \($0), so multiply both sides by \($0)." }
                    // (sin x/6.5: 2/13 of it is also 1/6.5 of it.)
                    ?? (a.containsTrig || close(one, one.rounded()) ? "Divide both sides by what it's multiplied by." : "Undo what's done to it: multiply where it's divided, and divide where it's multiplied.")))
            return [(1, result, result, why, { sum in
                if !isPlain { return "(\(sum) − \(Format.text(b))) ÷ \(Format.text(a))" }
                if close(one, 1) { return sum }
                if isOver { return "\(Format.text(flipped)) × \(sum)" }
                // (AB ÷ sin 67° = …: multiplied by sin 67°.)
                if case .power(let base, .minusOne) = a { return "\(Format.text(base)) × \(sum)" }
                return "\(sum) ÷ \(GeometryValue(a).map { $0.isNeat ? $0.inSum : Format.text(a) } ?? Format.text(a))"
            })]
        }
        if close(two - zero, 4 * (one - zero)), close(three - zero, 9 * (one - zero)), !close(one, zero) {
            let square = exact((value - b) / exact(exactly(1) - b))
            guard let size = square.evaluate(), size > 0 else { return nil }
            return [(2, square, exact(.power(square, .half)), close(zero, 0) ? undoing(one) : (close(one - zero, 1) ? added(zero) : "Deal with what's added or taken away first. Then divide by what it's multiplied by."), { $0 })]
        }
        if close(two - zero, 8 * (one - zero)), close(three - zero, 27 * (one - zero)), !close(one, zero) {
            let cube = exact((value - b) / exact(exactly(1) - b))
            return [(3, cube, exact(.power(cube, .fraction(1, 3))), close(zero, 0) ? undoing(one) : "Deal with what's added or taken away first. Then divide by what it's multiplied by.", { $0 })]
        }
        // a quadratic: a and b from its values at 1 and −1.
        guard let minus = at(-1) else { return nil }
        let p = (one + minus) / 2 - zero, q = (one - minus) / 2
        guard close(two, 4 * p + 2 * q + zero), close(five, 25 * p + 5 * q + zero), p != 0, let v = value.evaluate() else { return nil }
        let inside = q * q - 4 * p * (zero - v)
        guard inside >= 0 else { return nil }
        let roots = [(-q - inside.squareRoot()) / (2 * p), (-q + inside.squareRoot()) / (2 * p)].sorted()
        return (roots[0] == roots[1] ? [roots[0]] : roots).compactMap { GeometryValue(decimal: $0)?.exact }.map { (0, $0, $0, "", { $0 }) }
    }

    // MARK: A shape's formula with its numbers

    private struct Formula {
        /// The letter it's for, and the right-hand side with its spaces and signs taken out.
        let out: String
        let rhs: [String]
        let power: Int
        let what: String
        let letters: [String]
        let make: ([Expr]) -> Expr
        let sum: ([String]) -> String
    }

    private static func n(_ value: Int) -> Expr { .integer(value) }
    private static func sq(_ expr: Expr) -> Expr { .power(expr, .two) }

    nonisolated(unsafe) private static let formulas: [Formula] = [
        Formula(out: "A", rhs: ["(1/2)bh", "bh/2", "(bh)/2"], power: 2, what: "area of a triangle", letters: ["b", "h"], make: { .multiply([.half, $0[0], $0[1]]) }, sum: { "½ × \($0[0]) × \($0[1])" }),
        Formula(out: "A", rhs: ["(1/2)(a+b)h", "(a+b)h/2", "((a+b)/2)h", "(1/2)h(a+b)", "(a+b)/2h"], power: 2, what: "area of a trapezium", letters: ["a", "b", "h"], make: { .multiply([.half, $0[0] + $0[1], $0[2]]) }, sum: { "½ × (\($0[0]) + \($0[1])) × \($0[2])" }),
        Formula(out: "A", rhs: ["bh"], power: 2, what: "area of a parallelogram", letters: ["b", "h"], make: { $0[0] * $0[1] }, sum: { "\($0[0]) × \($0[1])" }),
        Formula(out: "A", rhs: ["lw"], power: 2, what: "area of a rectangle", letters: ["l", "w"], make: { $0[0] * $0[1] }, sum: { "\($0[0]) × \($0[1])" }),
        Formula(out: "V", rhs: ["lwh"], power: 3, what: "volume of a cuboid", letters: ["l", "w", "h"], make: { .multiply($0) }, sum: { "\($0[0]) × \($0[1]) × \($0[2])" }),
        Formula(out: "A", rhs: ["πr^2"], power: 2, what: "area of a circle", letters: ["r"], make: { .pi * sq($0[0]) }, sum: { "π × \($0[0])²" }),
        Formula(out: "C", rhs: ["2πr"], power: 1, what: "circumference of a circle", letters: ["r"], make: { .multiply([n(2), .pi, $0[0]]) }, sum: { "2 × π × \($0[0])" }),
        Formula(out: "C", rhs: ["πd"], power: 1, what: "circumference of a circle", letters: ["d"], make: { .pi * $0[0] }, sum: { "π × \($0[0])" }),
        Formula(out: "V", rhs: ["πr^2h"], power: 3, what: "volume of a cylinder", letters: ["r", "h"], make: { .multiply([.pi, sq($0[0]), $0[1]]) }, sum: { "π × \($0[0])² × \($0[1])" }),
        Formula(out: "V", rhs: ["(1/3)πr^2h", "πr^2h/3", "(πr^2h)/3"], power: 3, what: "volume of a cone", letters: ["r", "h"], make: { .multiply([.fraction(1, 3), .pi, sq($0[0]), $0[1]]) }, sum: { "1∕3 × π × \($0[0])² × \($0[1])" }),
        Formula(out: "V", rhs: ["(4/3)πr^3", "4πr^3/3", "(4πr^3)/3"], power: 3, what: "volume of a sphere", letters: ["r"], make: { .multiply([.fraction(4, 3), .pi, .power($0[0], n(3))]) }, sum: { "4∕3 × π × \($0[0])³" }),
        Formula(out: "A", rhs: ["4πr^2"], power: 2, what: "surface area of a sphere", letters: ["r"], make: { .multiply([n(4), .pi, sq($0[0])]) }, sum: { "4 × π × \($0[0])²" }),
        Formula(out: "A", rhs: ["πrl"], power: 2, what: "curved surface area of a cone", letters: ["r", "l"], make: { .multiply([.pi, $0[0], $0[1]]) }, sum: { "π × \($0[0]) × \($0[1])" }),
        Formula(out: "A", rhs: ["2πrh"], power: 2, what: "curved surface area of a cylinder", letters: ["r", "h"], make: { .multiply([n(2), .pi, $0[0], $0[1]]) }, sum: { "2 × π × \($0[0]) × \($0[1])" }),
        Formula(out: "A", rhs: ["2πrh+2πr^2", "2πr^2+2πrh"], power: 2, what: "surface area of a cylinder", letters: ["r", "h"], make: { .multiply([n(2), .pi, $0[0], $0[1]]) + .multiply([n(2), .pi, sq($0[0])]) }, sum: { "2 × π × \($0[0]) × \($0[1]) + 2 × π × \($0[0])²" }),
        Formula(out: "A", rhs: ["πrl+πr^2", "πr^2+πrl"], power: 2, what: "surface area of a cone", letters: ["r", "l"], make: { .multiply([.pi, $0[0], $0[1]]) + .pi * sq($0[0]) }, sum: { "π × \($0[0]) × \($0[1]) + π × \($0[0])²" }),
        Formula(out: "A", rhs: ["(1/2)absinC", "absinC/2"], power: 2, what: "area of a triangle", letters: ["a", "b", "C"], make: { .multiply([.half, $0[0], $0[1], .function(.sin, $0[2])]) }, sum: { "½ × \($0[0]) × \($0[1]) × sin \($0[2])°" }),
    ]

    private static func formula(_ whole: String) -> Problem? {
        // The values: "r = 4 cm", "h = 9", "C = 30°".
        var text = whole
        if let found = groups(#"^(?:[Uu]se|[Uu]sing|[Gg]iven(?: that)?|[Tt]he formula(?: is)?) (?:the formula )?"#, text) { text = String(text.dropFirst(found[0].count)) }
        // "Area = ½ab sin C = ½ × 8 × 11 × sin 73°": the formula, then the same with its numbers in.
        if let found = groups(#"^(?:A|V|C|S|SA|[Aa]rea|[Vv]olume|[Cc]ircumference|[Pp]erimeter) ?= ?([^=]*[A-Za-zπ][^=]*) ?= ?([^=]*\d[^=]*) ?=?$"#, text), let shape = find(found[1]),
           let value = Parser.expression(found[2].replacingOccurrences(of: "°", with: "").replacingOccurrences(of: #"(?<=[\d)π]) ?(?=\#(trig))"#, with: "*", options: .regularExpression)), value.symbols.isEmpty, let size = GeometryValue(value), size.size > 0,
           let written = GeometryForm().write(size, unit: nil) {
            return Geometry.told(shape.what, [written.line], approximation: written.approximation, [Step("Work it out", "", [MathLine(.symbol(tidy(found[2])), size.isNeat ? size.written : .number(.real(size.size)))])])
        }
        var values: [(name: String, measure: GeometryWords.Measure)] = []
        let one = #"(?:,|;|\band\b|\bwhen\b|\bwhere\b|\bif\b|\bwith\b|\bfor\b|\.)? ?(?<![A-Za-z])([A-Za-z]) ?= ?"# + GeometryWords.quantity + #" ?[.,]?$"#
        var asked: String?
        if let found = groups(#"[,.;]? ?\b(?:and )?(?:[Ff]ind|[Ww]ork out|[Cc]alculate) (?:the value of )?([A-Za-z])\.?$"#, text) { asked = found[1]; text = String(text.dropLast(found[0].count)) }
        else if let found = groups(#"^(?:[Ff]ind|[Ww]ork out|[Cc]alculate) (?:the value of )?([A-Za-z]) (?:if|when|where|using|from) "#, text) { asked = found[1]; text = String(text.dropFirst(found[0].count)) }
        while values.count < 4, let found = groups(one, text), let measure = GeometryWords.measure(found[2...5]), !values.contains(where: { $0.name == found[1] }) {
            values.append((found[1], measure))
            text = String(text.dropLast(found[0].count)).trimmingCharacters(in: CharacterSet(charactersIn: " ,;."))
        }
        guard !values.isEmpty else { return nil }
        let sides = text.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard sides.count <= 2, let shape = find(sides.last ?? "") else { return nil }
        let out = sides.count == 2 ? sides[0] : shape.out
        guard out == shape.out || ["area", "volume", "circumference", "s", "sa", "a", "v", "c"].contains(out.lowercased()), !shape.letters.contains(out) else { return nil }
        let given = Set(values.map(\.name))
        guard given.isSubset(of: Set(shape.letters + [out])) else { return nil }
        // Units together; an angle has none.
        guard values.allSatisfy({ $0.name == "C" && shape.letters.contains("C") ? ($0.measure.isAngle || $0.measure.unit == nil) : !$0.measure.isAngle && ($0.measure.unit?.power ?? ($0.name == out ? shape.power : 1)) == ($0.name == out ? shape.power : 1) }),
              let (known, unit, change) = GeometryUnits.together(values.map { ($0.name, $0.measure) }, wanted: nil) else { return nil }
        var steps = change.map { [$0] } ?? []
        if given == Set(shape.letters) {
            guard asked == nil || asked == out, let value = GeometryValue(shape.make(shape.letters.compactMap { known[$0]?.exact })), value.size > 0,
                  let written = GeometryForm().write(value, unit: unit.flatMap { GeometryUnit($0, power: shape.power) }) else { return nil }
            steps.append(Step("Put the numbers in", "It's the \(shape.what).", [MathLine(parts: [.symbol(out), .symbol(shape.sum(shape.letters.map { known[$0]?.inSum ?? "" })), value.isNeat ? value.written : .number(.real(value.size))])]))
            return Geometry.told(out, [MathLine(parts: [.symbol(out)] + written.line.parts, suffix: written.line.suffix)], approximation: written.approximation, steps)
        }
        // One of the letters on the right is what's to be found.
        let missing = shape.letters.filter { !given.contains($0) }
        guard given.contains(out), missing.count == 1, let letter = missing.first, letter != "C", asked == nil || asked == letter, let whole = known[out],
              let ways = alone(shape.make(shape.letters.map { known[$0]?.exact ?? .symbol($0) }), letter, whole.exact), ways.count == 1, let way = ways.first, let value = GeometryValue(way.root), value.size > 0,
              let written = GeometryForm().write(value, unit: unit.flatMap { GeometryUnit($0) }) else { return nil }
        steps.append(Step("Put the numbers in", "It's the \(shape.what).", [MathLine(.symbol(shape.sum(shape.letters.map { known[$0]?.inSum ?? $0 })), whole.written)]))
        guard let step = GeometryValue(way.value) else { return nil }
        let raised = way.power == 1 ? letter : letter + (way.power == 2 ? "²" : "³")
        steps.append(Step("Get \(raised) on its own", way.why.isEmpty ? "Divide by everything it's multiplied by." : way.why, [MathLine(.symbol(raised), step.isNeat ? step.written : .number(.real(step.size)))]))
        if way.power > 1 { steps.append(Step(way.power == 2 ? "Take the square root" : "Take the cube root", way.power == 2 ? "It's a length, so only the positive root counts." : "It undoes the cubing.", [MathLine(.symbol(letter), value.isNeat ? value.written : .number(.real(value.size)))])) }
        return Geometry.told(letter, [MathLine(parts: [.symbol(letter)] + written.line.parts, suffix: written.line.suffix)], approximation: written.approximation, steps)
    }

    private static func find(_ rhs: String) -> Formula? {
        var plain = rhs.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "*", with: "")
        for (pattern, new) in [(#"^(1/2|1/3|4/3)(?=[a-zπ(])"#, "($1)"), (#"^\(?0\.5\)?(?=[a-z(])"#, "(1/2)"), ("bcsinA|acsinB", "absinC")] { plain = plain.replacingOccurrences(of: pattern, with: new, options: .regularExpression) }
        // (Another pair of sides and the angle between them would need its own letters: left alone.)
        guard groups("bcsinA|acsinB", rhs.replacingOccurrences(of: " ", with: "")) == nil else { return nil }
        return formulas.first { $0.rhs.contains(plain) }
    }
}
