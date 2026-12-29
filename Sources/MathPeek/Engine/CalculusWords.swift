import Foundation

/// A question about differentiation taken apart into its words and its maths: "Find the gradient of
/// the curve y = x² + 3x at the point where x = 2" is the words of the question with two facts in
/// them, a curve and a value. The solvers (`Differentiation`) then take out the words and facts they
/// understand, and answer only when nothing is left over: a number, a condition or a second
/// question that nobody made use of means the question wasn't understood.
struct CalculusWords {
    /// dy/dx, d²V/dr², f′(x), f″(3), or d/dx waiting for something to work on.
    struct Derivative: Hashable {
        var order = 1
        /// What's differentiated: y, or f. Nil for d/dx on its own.
        var of: String?
        /// The letter it's with respect to, where that's written.
        var by: String?
        /// The number it's taken at: f′(3).
        var at: Expr?
        var isPrimed = false

        /// The way it was written, for the answer.
        var name: String {
            if isPrimed { return (of ?? "f") + Differentiation.primes(order) + (of == "y" ? "" : "(\(by ?? "x"))") }
            let power = order == 2 ? "²" : (order == 3 ? "³" : (order == 4 ? "⁴" : ""))
            return "d\(power)\(of ?? "y")/d\(by ?? "x")\(power)"
        }
    }

    /// Values a letter is kept between: x > 0, −2 ≤ x ≤ 3, x ≠ 0.
    struct Range {
        var letter: String
        var low: Expr?, high: Expr?
        var isLowIn = false, isHighIn = false
        var not: Expr?

        func contains(_ value: Double) -> Bool {
            if let not = not?.evaluate(), abs(not - value) < 1e-9 { return false }
            if let low = low?.evaluate(), isLowIn ? value < low - 1e-9 : value <= low + 1e-9 { return false }
            if let high = high?.evaluate(), isHighIn ? value > high + 1e-9 : value >= high - 1e-9 { return false }
            return true
        }
    }

    enum Fact {
        /// y = x² + 3, or f(x) = x² + 3 (`variable` is the letter in the brackets).
        case definition(name: String, variable: String?, body: Expr)
        /// x = 2
        case value(String, Expr)
        case equation(Expr, Expr)
        case expression(Expr)
        case number(Expr)
        case letter(String)
        case point(String?, Expr, Expr)
        case range(Range)
        /// dy/dx or f′(x), asked for (`isOpen`: with an = after it) or mentioned.
        case derivative(Derivative, isOpen: Bool)
        case derivativeIs(Derivative, Expr)
        /// d/dx (x² + 3), and what it's said to be.
        case applied(Derivative, Expr, stated: Expr?)
        case bareOperator(Derivative)
        /// f(2), or f′(2).
        case valueAt(String, order: Int, at: Expr)
        case valueAtIs(String, order: Int, at: Expr, value: Expr)
        /// f(x), standing for the function.
        case function(String)
        /// y = f(x)
        case alias(String, String)
        case unread(String)

        /// The letter each kind goes by in the words.
        var code: Character {
            switch self {
            case .definition: "D"
            case .value: "V"
            case .equation: "Q"
            case .expression: "E"
            case .number: "N"
            case .letter: "L"
            case .point: "P"
            case .range: "I"
            case .derivative: "G"
            case .derivativeIs: "H"
            case .applied: "O"
            case .bareOperator: "J"
            case .valueAt: "U"
            case .valueAtIs: "W"
            case .function: "K"
            case .alias: "A"
            case .unread: "X"
            }
        }
    }

    /// The words, small letters, with each fact as «D0»: its kind and its place in `facts`.
    var text: String
    var facts: [Fact]
    /// The unit written after a fact's maths, "cm³/s", by the fact's place.
    var units: [Int: String]
    /// How many labelled parts, (a) and (b), are in it.
    var labels: Int

    /// "The derivative of a function is 6x − 2", "a curve whose gradient is 3x²": that's dy/dx,
    /// said in words, not something to be differentiated.
    mutating func nameGradients() {
        for place in facts.indices {
            guard case .expression(let body) = facts[place], body.symbols.count == 1, let x = body.symbols.first else { continue }
            let said = #"\b(?:derivative|derived function|gradient(?: function)?)(?: (?:of|to|the|a|an|this|curve|function|graph|tangent|«K\d+»|at|any|each|point|«P\d+»|,))* (?:is|equals|given|by|=)(?: (?:given|by|equal|to))* «E\#(place)»"#
            // ("A curve has gradient function 3x² − 4x." But "the gradient function of 3x² − 4x" is to be found.)
            guard let range = text.range(of: said, options: .regularExpression) ?? text.range(of: "\\b(?:has|have|with|whose|having)(?: (?:the|a|its))? (?:gradient(?: function)?|derived function|derivative)(?: of)?(?: ,)? «E\(place)»", options: .regularExpression) else { continue }
            facts[place] = .derivativeIs(Derivative(by: x), body)
            text.replaceSubrange(range, with: text[range].replacingOccurrences(of: "«E\(place)»", with: "«H\(place)»"))
        }
    }

    // MARK: Reading

    static func read(_ input: String) -> CalculusWords? {
        var labels = 0
        var text = plain(input, labels: &labels)
        guard !text.isEmpty else { return nil }
        var derivatives: [(Derivative, isOperator: Bool)] = []
        text = markDerivatives(text, &derivatives)
        var units: [String] = []
        text = markUnits(text, &units)
        return scan(Array(text), derivatives, units, labels)
    }

    private static let raised: [Character: Character] = [
        "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-", "⁺": "+", "⁽": "(", "⁾": ")",
        "ⁿ": "n", "ˣ": "x", "ʸ": "y", "ᵗ": "t", "ᵃ": "a", "ᵇ": "b", "ᵏ": "k", "ᵐ": "m", "ᵖ": "p", "ᵘ": "u", "ʳ": "r", "ᶿ": "θ", "ᶻ": "z", "˙": ".",
    ]
    private static let fractions: [Character: String] = [
        "½": "(1/2)", "⅓": "(1/3)", "⅔": "(2/3)", "¼": "(1/4)", "¾": "(3/4)", "⅕": "(1/5)", "⅖": "(2/5)", "⅗": "(3/5)", "⅘": "(4/5)", "⅙": "(1/6)", "⅚": "(5/6)",
        "⅛": "(1/8)", "⅜": "(3/8)", "⅝": "(5/8)", "⅞": "(7/8)",
    ]

    /// Everything written one way: signs, raised figures, primes, spaces; and the furniture of an
    /// exam page (a question's number, its marks, its answer line) taken off.
    static func plain(_ input: String, labels: inout Int) -> String {
        var text = input
        // e^2x with no brackets is e to the 2x: that's what's meant, whatever the rules of typing say.
        // (Before raised figures are written as powers in brackets, which say themselves how far they go.)
        text = text.replacingOccurrences(of: #"(?<![A-Za-z])e\^ ?([-−–]? ?\d*(?:\.\d+)?[a-zA-Zθ])(?![\^²³⁴⁵⁶⁷⁸⁹'′])"#, with: "e^($1)", options: .regularExpression)
        // (x^1/2 is a square root: nobody writes a power of 1.)
        text = text.replacingOccurrences(of: #"\^([-−]?1)/(\d)(?![\d.])"#, with: "^($1/$2)", options: .regularExpression)
        // e^x² is e to the x².
        text = text.replacingOccurrences(of: #"(?<![A-Za-z])e\^ ?([-−–]?\d*[a-zθ])([²³⁴])"#, with: "e^($1$2)", options: .regularExpression)
        // "v = ds/dt, s = 5t² − t³. Find v": what v and a are, said in signs.
        for (said, letter, name) in [(#"\bv ?= ?ds ?/ ?dt\b"#, "v", "velocity"), (#"\ba ?= ?dv ?/ ?dt\b"#, "a", "acceleration")] where text.contains("/") && Differentiation.has(said, text) {
            text = text.replacingOccurrences(of: #"(?:,|and|where|using|Using|Use|use|Given that|given that)? ?"# + said + #" ?(?:,|and|\.)?"#, with: " ", options: .regularExpression)
                .replacingOccurrences(of: #"\b([Ff]ind|[Cc]alculate|[Ww]ork out|[Dd]etermine|and) "# + letter + #"\b(?! ?[=(])"#, with: "$1 the \(name)", options: .regularExpression)
        }
        // ³√x, a cube root.
        text = text.replacingOccurrences(of: "³√", with: "∛")
        var result = "", inPower = false
        for character in text {
            if let small = raised[character] {
                if !inPower { result += "^("; inPower = true }
                result.append(small)
                continue
            }
            if inPower { result += ")"; inPower = false }
            if let fraction = fractions[character] { result += fraction; continue }
            switch character {
            case "−", "–", "—", "‒", "﹣", "－": result += "-"
            case "×", "✕", "✖", "∗", "⋅", "·": result += "*"
            case "÷", "∕", "⁄": result += "/"
            case "′", "ʹ", "’", "‘", "ʼ", "`", "´": result += "'"
            case "″", "ʺ", "”", "“", "\"": result += "''"
            case "‴": result += "'''"
            case "\u{00A0}", "\u{2009}", "\u{202F}", "\u{2003}", "\u{2002}", "\t": result += " "
            case "⩽", "≦": result += "≤"
            case "⩾", "≧": result += "≥"
            case "⇒", "⟹", "∴", "⟶": result += " ⇒ "
            case "≡": result += "="
            case "ϑ": result += "θ"
            case "{": result += "("
            case "}": result += ")"
            default: result.append(Parser.lookalikes[character] ?? character)
            }
        }
        if inPower { result += ")" }
        text = result
        func swap(_ pattern: String, _ with: String, _ options: String.CompareOptions = [.regularExpression]) { text = text.replacingOccurrences(of: pattern, with: with, options: options) }
        swap(#"<="#, "≤"); swap(#">="#, "≥"); swap(#"=>"#, " ⇒ ")
        swap(#"£(?=[A-Z]\b)"#, "")
        // "Where the gradient is zero", "the x-value of the stationary point".
        swap(#"\b((?:gradient|slope|derivative|dy ?/ ?dx|[fy]'(?:\(x\))?)(?: of [^.\n]{1,60}?)? (?:is|equals|is equal to)) zero\b"#, "$1 0")
        swap(#"\b([xy])[- ]?value(s?)(?= of (?:the |its |each |any |all )*(?:stationary|turning|maximum|minimum) point)"#, "$1coordinate$2")
        // "At² + bt" is a times t², not the word "at".
        swap(#"(?<=ifferentiate |[=+−-] |[=+−\d½-])at(?=[²³^])"#, "a·t")
        // "A maximum at A and a minimum at B. Find the coordinates of A": the maximum.
        for (letter, kind) in [("\\2", "$1"), ("\\4", "$3")] {
            swap(#"\bhas (?:a |its )?(?:local )?(maximum|minimum) (?:turning )?(?:point,? )?(?:at )?(?:the )?(?:point )?([A-Z]) and (?:a |its )?(?:local )?(?!\1)(maximum|minimum) (?:turning )?(?:point,? )?(?:at )?(?:the )?(?:point )?([A-Z])\.\s+(Find|Work out|Calculate|Determine) the ((?:[xy][- ]?)?coordinates?) of (?:the )?(?:point )?"# + letter + #"(?=\.|\s*$)"#, ". $5 the $6 of the " + kind + " point")
        }
        // ln x read as In x.
        swap(#"(?<=[(+\-*/=\d]|[(+\-*/=\d] |ifferentiate |derivative of )In ?(?=\(|\d|[a-z](?![A-Za-z]))"#, "ln ")
        // Marks and the like.
        swap(#"(?m)^ *\(\d{1,2}\) *$"#, "")
        swap(#"\[ ?(?:total ?:? ?)?\d{1,2} ?(?:marks?)? ?\]"#, " ", [.regularExpression, .caseInsensitive])
        swap(#"\( ?(?:total ?:? ?)?\d{1,2} ?marks?\)"#, " ", [.regularExpression, .caseInsensitive])
        swap(#"(?m)(?<=[\w.)?°]) +\(\d{1,2}\) *$"#, "")
        swap(#"[_…]+|\.{3,}"#, " ")
        swap(#"[\[]"#, "("); swap(#"[\]]"#, ")")
        // The question's number, and the letters of its parts.
        swap(#"(?m)^ *(?:Q(?:uestion)?\.? ?)?\d{1,2} ?[.)] +(?=[(A-Za-z\\])"#, "", [.regularExpression, .caseInsensitive])
        swap(#"(?m)^ *Q(?:uestion)? ?\d{1,2} ?[:.)]? +"#, "", [.regularExpression, .caseInsensitive])
        swap(#"(?m)^ *\d{1,2} +(?=\(?[a-h]\) )"#, "")
        swap(#"(?m)^ *(?:\d{1,2}|\(\d{1,2}\)) +(?=(?:Differentiate|Find|The|A|Given|Show|Use|Calculate|Work|Determine|Prove|Express)\b)"#, "")
        if let regex = Patterns.expression(pattern: #"(?m)(?:^|(?<=[ \t.,:;]))\((?:[a-h]|i{1,3}|iv|v)\)(?=[ \t])|^ *(?:[a-h]|i{1,3}|iv)\)(?= )"#) {
            labels = regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
            text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        }
        // Full stops that don't end anything, and words that are said two ways.
        swap(#"\bs\. ?f\.?(?![a-z])"#, "sf", [.regularExpression, .caseInsensitive]); swap(#"\bd\. ?p\.?(?![a-z])"#, "dp", [.regularExpression, .caseInsensitive])
        swap(#"\bw\. ?r\. ?t\.?(?![a-z])|\bwrt\b"#, "with respect to", [.regularExpression, .caseInsensitive])
        swap(#"(?<=\d)(sf|dp)\b"#, " $1", [.regularExpression, .caseInsensitive])
        swap(#"\b[Cc]o-?ordinate"#, "coordinate"); swap(#"\binflexion"#, "inflection")
        swap(#"(?<![A-Za-z])([xyt]) ?- ?(axis|axes|coordinates?|intercepts?|values?)\b"#, "$1$2"); swap(#"(?<![A-Za-z])([xy]) (axis|axes|coordinates?|intercepts?)\b"#, "$1$2")
        swap(#",? ?[a-zθ] ?∈ ?(?:ℝ|R)\b"#, "")
        // "Solve f′(x) < 0": where it's decreasing. (With ≤, the ends are in it: another answer.)
        if text.contains("<") || text.contains(">") {
            for (sign, what) in [("<", "decreasing"), (">", "increasing")] {
                swap(#"\b[Ss]olve (?:the inequality )?([fgh])'\(x\) ?"# + sign + #" ?0(?!\d|\.\d)"#, "find the set of values of x for which $1(x) is \(what)")
                swap(#"\b[Ss]olve (?:the inequality )?dy ?/ ?dx ?"# + sign + #" ?0(?!\d|\.\d)"#, "find the set of values of x for which y is \(what)")
                swap(#"\b(values? of x (?:for which|such that|where)) ([fgh])'\(x\) ?"# + sign + #" ?0(?!\d|\.\d)"#, "$1 $2(x) is \(what)")
                swap(#"\b(values? of x (?:for which|such that|where)) dy ?/ ?dx ?"# + sign + #" ?0(?!\d|\.\d)"#, "$1 y is \(what)")
            }
        }
        // A power read on the line: x2 + 3x, (x − 1)3.
        swap(#"(?<![A-Za-z'])([a-z])([2-9])(?![\d.])"#, "$1^$2")
        swap(#"(?<=[a-z\d])\)([2-9])(?=$|[ +\-=*/)])"#, ")^$1")
        // Two and a half, 2½.
        swap(#"(?<![\d.^/])(\d+)\((\d)/(\d)\)"#, "($1+$2/$3)")
        // sin x° is of an angle in degrees, whose derivative isn't cos x.
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Derivatives

    private static let base: UInt32 = 0xE000
    private static let unitBase: UInt32 = 0xF000
    private static func mark(_ index: Int, _ from: UInt32) -> Character { Character(Unicode.Scalar(from + UInt32(index))!) }
    private static func index(_ character: Character, _ from: UInt32) -> Int? {
        guard character.unicodeScalars.count == 1, let value = character.unicodeScalars.first?.value, value >= from, value < from + 0x400 else { return nil }
        return Int(value - from)
    }

    /// Each dy/dx, f′(x) and d/dx in the text swapped for one character that stands for it.
    private static func markDerivatives(_ input: String, _ found: inout [(Derivative, isOperator: Bool)]) -> String {
        var text = input
        func replace(_ pattern: String, _ make: ([String]) -> (Derivative, isOperator: Bool)?) {
            guard let regex = Patterns.expression(pattern: pattern) else { return }
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Swift.Range(match.range, in: text) else { continue }
                let groups = (0..<match.numberOfRanges).map { Swift.Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
                guard let made = make(groups) else { continue }
                found.append(made)
                text.replaceSubrange(whole, with: String(mark(found.count - 1, base)))
            }
        }
        let power = #"(?: ?\^ ?\(?([2-4])\)?)?"#
        func orders(_ a: String, _ b: String) -> Int? { a == b ? (a.isEmpty ? 1 : Int(a)) : nil }
        // (dy)/(dx) as the reader writes one stacked, then dy/dx.
        for pattern in ["\\( ?d\(power) ?([A-Za-zθ]) ?\\) ?/ ?\\( ?d ?([A-Za-zθ])\(power) ?\\)", "(?<![A-Za-z])d\(power) ?([A-Za-zθ]) ?/ ?d ?([A-Za-zθ])\(power)(?![A-Za-zθ])"] {
            replace(pattern) { g in orders(g[1], g[4]).map { (Derivative(order: $0, of: g[2], by: g[3]), false) } }
        }
        // d(x³)/dx, and (d(x³))/(dx): the bottom goes in front, over what's in the brackets.
        for pattern in [#"\( ?d ?(\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)) ?\) ?/ ?\( ?d ?([A-Za-zθ]) ?\)"#, #"(?<![A-Za-z])d ?(\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)) ?/ ?d ?([A-Za-zθ])(?![A-Za-zθ])"#] {
            guard let regex = Patterns.expression(pattern: pattern) else { continue }
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Swift.Range(match.range, in: text), let inside = Swift.Range(match.range(at: 1), in: text), let by = Swift.Range(match.range(at: 2), in: text) else { continue }
                found.append((Derivative(order: 1, of: nil, by: String(text[by])), true))
                text.replaceSubrange(whole, with: String(mark(found.count - 1, base)) + String(text[inside]))
            }
        }
        for pattern in ["\\( ?\\( ?d\(power) ?\\) ?/ ?\\( ?d ?([A-Za-zθ])\(power) ?\\) ?\\)", "\\( ?d\(power) ?\\) ?/ ?\\( ?d ?([A-Za-zθ])\(power) ?\\)",
                        "\\( ?d\(power) ?/ ?d ?([A-Za-zθ])\(power) ?\\)", "(?<![A-Za-z])d\(power) ?/ ?d ?([A-Za-zθ])\(power)(?![A-Za-zθ])"] {
            replace(pattern) { g in orders(g[1], g[3]).map { (Derivative(order: $0, of: nil, by: g[2]), true) } }
        }
        // f′(x), f″(3), y′. (Not the 's of "the curve's".)
        replace(#"(?<![A-Za-z])([A-Za-z]) ?('{1,3}) ?\( ?([^()]*(?:\([^()]*\))?[^()]*) ?\)"#) { g in
            if g[3].count == 1, g[3].first!.isLetter, !["π", "e"].contains(g[3]) { return (Derivative(order: g[2].count, of: g[1], by: g[3], isPrimed: true), false) }
            guard let at = Parser.expression(g[3]), at.symbols.isEmpty else { return nil }
            return (Derivative(order: g[2].count, of: g[1], at: at, isPrimed: true), false)
        }
        replace(#"(?<![A-Za-z])([yfghuvs])('{1,2})(?![A-Za-z'(])"#) { g in (Derivative(order: g[2].count, of: g[1], isPrimed: true), false) }
        // (3x² + 1)′
        if let regex = Patterns.expression(pattern: #"(\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\))('{1,2})(?![A-Za-z'])"#) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Swift.Range(match.range, in: text), let inside = Swift.Range(match.range(at: 1), in: text) else { continue }
                found.append((Derivative(order: match.range(at: 2).length, of: nil, by: nil), true))
                text.replaceSubrange(whole, with: String(mark(found.count - 1, base)) + String(text[inside]))
            }
        }
        return text
    }

    // MARK: Units

    /// A number's unit, "3 cm/s", "50 cm^3 s^-1", taken off it, so it isn't read as letters.
    private static func markUnits(_ input: String, _ found: inout [String]) -> String {
        var text = input
        // "water of depth h m after", "at time t s its": a letter with a formula of its own, or that a
        // formula is in, said in the middle of words with its unit after it.
        if let named = Patterns.expression(pattern: #"(?<=[a-z]{3} )([A-Za-z]) (m|s|g|l|m/s)(?=,| [a-z]{2,}|\.? ?$|\. )"#) {
            for match in named.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let letter = Swift.Range(match.range(at: 1), in: text), let unit = Swift.Range(match.range(at: 2), in: text), text[letter] != "a", text[letter] != "I", text[letter] != text[unit],
                      text.range(of: "(?<![A-Za-z])\(text[letter]) ?(?:=|\\()|=[^,.]*(?<![A-Za-z])\(text[letter])(?![A-Za-z])", options: .regularExpression) != nil else { continue }
                found.append(String(text[unit]))
                text.replaceSubrange(unit, with: String(mark(found.count - 1, unitBase)))
            }
        }
        let long = #"(?:cm|mm|km|kg|centimetres?|millimetres?|kilometres?|metres?|meters?|litres?|ml|seconds?|secs?|minutes?|mins?|hours?|hrs?|days?|weeks?|months?|years?|degrees|radians?|grams?|°C)"#
        let power = #"(?: ?\^ ?\(?[23]\)?)?"#
        let rate = #"(?: ?/ ?(?:seconds?|secs?|s|minutes?|mins?|hours?|hr|h|days?|weeks?|months?|years?)(?: ?\^ ?\(?2\)?)?| ?(?:s|min|h|hr) ?\^ ?\(?-[12]\)?| per (?:second|minute|hour|day|week|month|year)(?: per second| squared)?)?"#
        for pattern in ["(?<=[\\d)a-zA-Z]) ?((?:square |cubic )?\(long)\(power)\(rate))(?![A-Za-z(^])", "(?<=\\d) ([msghl]\(power)\(rate))(?![A-Za-z(^=]| ?[-+*/=^(])", "(?<=[\\d)a-z]) (m\(rate.dropLast()))(?![A-Za-z(^=])"] {
            guard let regex = Patterns.expression(pattern: pattern) else { continue }
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Swift.Range(match.range(at: 1), in: text) else { continue }
                // (After a letter only where the letter ends some maths, "9t metres", not a word: "after seconds".)
                let before = text[..<whole.lowerBound].reversed().drop { $0 == " " }
                if let last = before.first, last.isLetter, before.dropFirst().first?.isLetter == true { continue }
                let unit = String(text[whole])
                // (A letter that has a value of its own in the question isn't a unit.)
                if unit.count == 1, text.range(of: "(?<![A-Za-z])\(unit) ?=|d\(unit)(?![a-z])|(?<![A-Za-z])\(unit) ?\\(", options: .regularExpression) != nil { continue }
                found.append(unit)
                text.replaceSubrange(whole, with: String(mark(found.count - 1, unitBase)))
            }
        }
        return text
    }

    /// cm³/s, however it was written.
    static func tidyUnit(_ unit: String) -> String {
        var text = unit
        for (pattern, short) in [(#"square "#, "²"), (#"cubic "#, "³")] where text.hasPrefix(pattern) {
            text.removeFirst(pattern.count)
            if let end = text.firstIndex(where: { !$0.isLetter }) { text.insert(contentsOf: short, at: end) } else { text += short }
        }
        for (pattern, short) in [(#"centimetres?|centimeters?"#, "cm"), (#"millimetres?"#, "mm"), (#"kilometres?"#, "km"), (#"(?:metres?|meters?)"#, "m"), (#"\bseconds?\b|\bsecs?\b"#, "s"), (#"\bminutes?\b|\bmins?\b"#, "min"),
                                 (#"\bhours?\b|\bhrs?\b"#, "h"), (#" per s squared| per s per s"#, "/s²"), (#" per "#, "/"), (#" ?/ ?"#, "/"), (#" ?\^ ?\(?-1\)?"#, "⁻¹"), (#" ?\^ ?\(?-2\)?"#, "⁻²"), (#" ?\^ ?\(?2\)?"#, "²"), (#" ?\^ ?\(?3\)?"#, "³")] {
            text = text.replacingOccurrences(of: pattern, with: short, options: .regularExpression)
        }
        // s⁻¹ the way it's said: cm s⁻¹ is cm/s.
        text = text.replacingOccurrences(of: #" ?(s|min|h)⁻¹"#, with: "/$1", options: .regularExpression).replacingOccurrences(of: #" ?s⁻²"#, with: "/s²", options: .regularExpression)
        return text
    }

    // MARK: Words and maths told apart

    private static let functions = ["arcsin", "arccos", "arctan", "cosech", "cosec", "sech", "coth", "sinh", "cosh", "tanh", "sqrt", "sin", "cos", "tan", "sec", "csc", "cot", "exp", "log", "ln"]
    /// Words with sin, cos or tan inside them, or as short as letters multiplied together.
    private static let english: Set<String> = [
        "a", "an", "as", "at", "be", "by", "do", "go", "he", "if", "in", "is", "it", "me", "my", "no", "of", "on", "or", "so", "to", "up", "us", "we", "am",
        "the", "and", "for", "are", "was", "its", "has", "had", "how", "any", "all", "one", "two", "six", "ten", "let", "set", "cut", "can", "not", "now", "out", "use", "you", "via", "per", "new", "who", "why",
        "may", "end", "off", "top", "max", "min", "put", "get", "see", "say", "own", "due", "but", "her", "his", "she", "him", "our", "car", "box", "cup", "tin", "lid", "tap", "oil", "ice", "air", "day", "sum",
        "far", "did", "sf", "dp", "lim", "xaxis", "yaxis", "taxis", "since", "single", "using", "second", "seconds", "cost", "costs", "tank", "tanks", "stand", "stands", "rising", "losing", "closing", "costing", "raising",
        "expand", "cousin", "basin", "sing", "sink", "sine", "cosine", "tangent", "logs", "login", "rec", "abs", "mod", "axis", "axes", "easing", "sector", "section", "expert", "export", "easing", "passing", "being", "lies", "obtain", "instant", "contain",
    ]

    /// Whether a run of letters is letters multiplied together, functions among them ("xsinx",
    /// "ax"), and not a word.
    static func isMaths(_ run: String) -> Bool {
        guard !english.contains(run.lowercased()) else { return false }
        var rest = Substring(run), letters = 0, named = 0
        while !rest.isEmpty {
            if let name = functions.first(where: { rest.lowercased().hasPrefix($0) }) {
                rest = rest.dropFirst(name.count)
                named += 1
            } else {
                guard rest.first!.isASCII || "θαβλμφω".contains(rest.first!) else { return false }
                rest = rest.dropFirst()
                letters += 1
            }
        }
        return letters <= 3
    }

    /// Nothing in it but maths: no word that isn't a function's name.
    static func isAllMaths(_ text: String) -> Bool {
        text.split { !($0.isLetter && $0.isASCII) }.allSatisfy { run in
            var rest = Substring(run), hasOne = false
            guard rest.count > 1, rest != "In" else { return true }
            if english.contains(rest.lowercased()) { return false }
            while let name = functions.first(where: { rest.lowercased().contains($0) }), let range = rest.lowercased().range(of: name) {
                let start = rest.lowercased().distance(from: rest.lowercased().startIndex, to: range.lowerBound)
                guard start <= 2 else { return false }
                rest = rest.dropFirst(start + name.count); hasOne = true
            }
            return rest.count <= (hasOne ? 2 : 3)
        }
    }

    private static func hasFunction(_ run: String) -> Bool { functions.contains { run.lowercased().contains($0) } }

    private static func scan(_ c: [Character], _ derivatives: [(Derivative, isOperator: Bool)], _ units: [String], _ labels: Int) -> CalculusWords? {
        var code = "", facts: [Fact] = [], factUnits: [Int: String] = [:]
        var span = "", depth = 0
        func previousInk(_ i: Int) -> Character? { var k = i - 1; while k >= 0, c[k] == " " { k -= 1 }; return k >= 0 ? c[k] : nil }
        func nextInk(_ i: Int) -> Character? { var k = i; while k < c.count, c[k] == " " { k += 1 }; return k < c.count ? c[k] : nil }
        /// Where the bracket opened at `i` closes, and whether there are words inside.
        func bracket(_ i: Int) -> (end: Int, hasWords: Bool, hasComma: Bool)? {
            var level = 0, k = i, run = "", words = false, comma = false
            func close() { if run.count >= 2, !isMaths(run) { words = true }; run = "" }
            while k < c.count {
                if c[k].isLetter, c[k] != "π" { run.append(c[k]) } else { close() }
                if c[k] == "(" { level += 1 }
                if c[k] == ")" { level -= 1; if level == 0 { return (k, words, comma) } }
                if c[k] == ",", level == 1 { comma = true }
                k += 1
            }
            return nil
        }
        func endSpan() {
            defer { span = ""; depth = 0 }
            let maths = span.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !maths.isEmpty else { return }
            let (fact, unit) = made(maths, derivatives, units)
            // (An answer line with nothing on it, "x =", says nothing.)
            guard let fact else { return }
            if let unit { factUnits[facts.count] = unit }
            code += "«\(fact.code)\(facts.count)» "
            facts.append(fact)
        }
        var i = 0
        var gap = 0, isNewLine = false
        /// Whether what's gathered so far wants something after it.
        func isOpenEnded() -> Bool { span.last(where: { $0 != " " }).map { "+-*/^=(<>≤≥≠√∛".contains($0) } ?? false }
        func hasRelation() -> Bool { span.contains { "=<>≤≥≠".contains($0) } }
        /// Something new to multiply by comes after a gap: is it more of the same maths?
        func breaksBefore(_ i: Int) -> Bool {
            guard !span.isEmpty, gap > 0, !isOpenEnded(), depth == 0 else { return false }
            if isNewLine || gap >= 3 { return true }
            let rest = String(c[i..<min(i + 40, c.count)])
            if hasRelation(), rest.range(of: #"^[A-Za-zθ](?: ?\( ?[A-Za-zθ] ?\))? ?(?:=|<|>|≤|≥|≠)"#, options: .regularExpression) != nil { return true }
            if c[i] == "(", let found = bracket(i), found.hasComma { return !(span.trimmingCharacters(in: .whitespaces).count == 1 && span.first?.isUppercase == true) }
            // "the curve C y = …": a name, then the maths.
            if span.trimmingCharacters(in: .whitespaces).count == 1, span.first?.isUppercase == true, c[i].isLetter { return true }
            if c[i].isNumber, let last = span.last(where: { $0 != " " }), last.isNumber || last.isLetter {
                // (sin 2x: the number is what it's the sine of.)
                let word = String(span.trimmingCharacters(in: .whitespaces).reversed().prefix { $0.isLetter }.reversed())
                return !functions.contains { word.hasSuffix($0) }
            }
            return false
        }
        while i < c.count {
            let character = c[i]
            if character == " " || character == "\n" {
                gap += 1
                if character == "\n" { isNewLine = true }
                if !span.isEmpty { span.append(" ") }
                i += 1
                continue
            }
            defer { gap = 0; isNewLine = false }
            if let k = index(character, base) {
                // dy/dx in the middle of something ("x dy/dx + y") stays there; after an equation it starts another.
                if !span.isEmpty, !isOpenEnded(), hasRelation() || derivatives[k].isOperator || gap >= 2 || isNewLine { endSpan() }
                span.append(character)
                i += 1
                continue
            }
            if index(character, unitBase) != nil {
                span.append(character)
                endSpan()
                i += 1
                continue
            }
            if character.isLetter, character != "π" {
                var end = i
                while end < c.count, c[end].isLetter && c[end] != "π" || (c[end] == "'" && end > i && end + 1 < c.count && c[end + 1].isLetter) { end += 1 }
                let run = String(c[i..<end])
                let before = i > 0 ? c[i - 1] : " ", after = end < c.count ? c[end] : " "
                var isWord: Bool
                if run.count == 1 {
                    // A curve; a, b and c.
                    isWord = false
                    if "aA".contains(run), span.isEmpty || !isOpenEnded(), after == " " {
                        var k = end
                        while k < c.count, c[k] == " " { k += 1 }
                        var word = ""
                        while k < c.count, c[k].isLetter { word.append(c[k]); k += 1 }
                        if word.count >= 2, !["and", "or", "is", "are", "in", "when", "if", "such", "so", "for", "at", "where", "given", "to", "has", "lies", "as", "with", "on"].contains(word.lowercased()), !isMaths(word) || word.count > 3 { isWord = true }
                    }
                } else if english.contains(run.lowercased()) {
                    // (at² is a times t squared, and ½at² too.)
                    // (And "by" in ax + by + c = 0 is b times y.)
                    isWord = !(run.count == 2 && (after == "^" || (before.isNumber || before == ")") && gap == 0 && i > 0 || previousInk(i).map { "+-=/".contains($0) } ?? false && !isNewLine))
                } else if isMaths(run) {
                    let left = previousInk(i), right = nextInk(end)
                    isWord = !(hasFunction(run) || (left.map { "+-*/^(=√<>≤≥|".contains($0) } ?? false) || (gap == 0 && (before.isNumber || before == ")" || before == "π"))
                               || (right.map { "+-*/^=)<>≤≥|".contains($0) } ?? false))
                    // (Hard against its bracket, x(x + 1)-like: ax(…).)
                    if after == "(" { isWord = false }
                } else {
                    isWord = true
                }
                if isWord {
                    endSpan()
                    code += run.lowercased().replacingOccurrences(of: "'", with: " ") + " "
                } else {
                    if breaksBefore(i) { endSpan() }
                    span += run
                }
                i = end
                continue
            }
            if character.isNumber || character == "." && i + 1 < c.count && c[i + 1].isNumber {
                if breaksBefore(i) { endSpan() }
                var end = i
                while end < c.count, c[end].isNumber || (c[end] == "." && end + 1 < c.count && c[end + 1].isNumber)
                        || (c[end] == "," && depth == 0 && end + 3 < c.count && c[(end + 1)...(end + 3)].allSatisfy(\.isNumber) && (end + 4 >= c.count || !c[end + 4].isNumber) && end - i <= 3) { end += 1 }
                span += String(c[i..<end]).filter { $0 != "," }
                i = end
                continue
            }
            if character == "(" {
                guard let found = bracket(i), !found.hasWords else {
                    endSpan()
                    i += 1
                    continue
                }
                if breaksBefore(i) { endSpan() }
                if !found.hasComma || span.isEmpty || span.trimmingCharacters(in: .whitespaces).count == 1 {
                    // The whole of the bracket at once: its commas belong to it.
                    span += String(c[i...found.end])
                } else {
                    endSpan()
                    span += String(c[i...found.end])
                }
                i = found.end + 1
                continue
            }
            if character == ")" { endSpan(); i += 1; continue }
            if "+-*/^=<>≤≥≠√∛|°%_π→".contains(character) {
                if character == "-", span.isEmpty, code.last == " ", gap == 0, i > 0, c[i - 1].isLetter { i += 1; continue }
                if !"^=<>≤≥≠*/".contains(character), breaksBefore(i), "√∛π|".contains(character) || isNewLine && character != "+" && character != "-" || gap >= 3 { endSpan() }
                span.append(character)
                i += 1
                continue
            }
            endSpan()
            switch character {
            case ",", ":": code += ", "
            case ".", "?", ";", "⇒", "!": code += ". "
            case "'", "-", "&", "•", "|", "¦": break
            default:
                code += "«X\(facts.count)» "
                facts.append(.unread(String(character)))
            }
            i += 1
        }
        endSpan()
        return CalculusWords(text: " " + code, facts: facts, units: factUnits, labels: labels)
    }

    // MARK: Facts

    private static func made(_ maths: String, _ derivatives: [(Derivative, isOperator: Bool)], _ units: [String]) -> (Fact?, String?) {
        var text = maths, unit: String?
        if let last = text.last, let k = index(last, unitBase) {
            unit = tidyUnit(units[k])
            text = String(text.dropLast()).trimmingCharacters(in: .whitespaces)
            // (A unit with nothing before it: the 3 went into the maths before.)
            if text.isEmpty { return (nil, nil) }
        }
        return (fact(text, derivatives), unit)
    }

    /// Maths with nothing in it that can't be read one way: sin x/2 is half of sin x or the sine of half.
    static func expression(_ text: String) -> Expr? {
        let text = text.trimmingCharacters(in: .whitespaces)
        if text.range(of: #"(?:sin|cos|tan|sec|cosec|cot|ln) ?\d*[a-zθ]/\d|(?<![A-Za-z])e\^\(\d+\)[a-zθ]|(?<![\d.])\d+\^\d+[a-zθ]|e\^\d*[a-z]\^"#, options: .regularExpression) != nil { return nil }
        // f(2x), g(x) + 1: some other function, not a letter to multiply by.
        if text.range(of: #"(?<![A-Za-z])[fgh] ?\("#, options: .regularExpression) != nil { return nil }
        if text.contains("°") || text.contains("→") || text.contains("%") { return nil }
        guard let expr = Parser.expression(text) else { return nil }
        // Vectors, t²i + 3tj.
        if expr.contains("i"), expr.contains("j") { return nil }
        return expr
    }

    private static func fact(_ text: String, _ derivatives: [(Derivative, isOperator: Bool)]) -> Fact? {
        let unread = Fact.unread(text)
        guard let first = text.first else { return nil }
        if let k = index(first, base) {
            let (derivative, isOperator) = derivatives[k]
            let rest = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
            guard !rest.contains(where: { index($0, base) != nil }) else { return unread }
            if isOperator {
                if rest.isEmpty { return .bareOperator(derivative) }
                let sides = rest.split(separator: "=", omittingEmptySubsequences: false).map(String.init)
                guard sides.count <= 2, let body = expression(sides[0]) else { return unread }
                var stated: Expr?
                if sides.count == 2, !sides[1].trimmingCharacters(in: .whitespaces).isEmpty {
                    guard let said = expression(sides[1]) else { return unread }
                    stated = said
                }
                return .applied(derivative, body, stated: stated)
            }
            if rest.isEmpty || rest == "=" {
                if let at = derivative.at { return .valueAt(derivative.of ?? "f", order: derivative.order, at: at) }
                return .derivative(derivative, isOpen: rest == "=")
            }
            guard rest.first == "=", let value = expression(String(rest.dropFirst())) else { return unread }
            if let at = derivative.at { return .valueAtIs(derivative.of ?? "f", order: derivative.order, at: at, value: value) }
            return .derivativeIs(derivative, value)
        }
        guard !text.contains(where: { index($0, base) != nil || index($0, unitBase) != nil }) else { return unread }
        // A point, (2, 5) or P(2, 5).
        if let point = groups(#"^([A-Z])? ?\(((?:[^(),]|\([^()]*\))+),((?:[^(),]|\([^()]*\))+)\)$"#, text) {
            guard let x = expression(point[2]), let y = expression(point[3]) else { return unread }
            return .point(point[1].isEmpty ? nil : point[1], x, y)
        }
        if text.contains(where: { "<>≤≥≠".contains($0) }) { return range(text).map(Fact.range) ?? unread }
        var sides = text.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        if sides.count == 1 {
            if let named = groups(#"^([a-zA-Z]) ?\( ?([a-zA-Zθ]) ?\)$"#, text), named[1] != named[2], "fghFGHpPvsyxVACN".contains(named[1]) { return .function(named[1]) }
            if let called = groups(#"^([fgh]) ?\((.+)\)$"#, text), let at = expression(called[2]), at.symbols.isEmpty { return .valueAt(called[1], order: 0, at: at) }
            if text.count == 1, first.isLetter, first != "π", first != "e" { return .letter(text) }
            guard let expr = expression(text) else { return unread }
            return expr.symbols.isEmpty ? .number(expr) : .expression(expr)
        }
        // y = f(x) = x² + 3
        if sides.count == 3, sides[0].count == 1, sides[1].range(of: #"^[a-zA-Z] ?\( ?[a-zA-Zθ] ?\)$"#, options: .regularExpression) != nil { sides.removeFirst() }
        guard sides.count == 2 else { return unread }
        // "the gradient = 4"
        if sides[0].isEmpty { return expression(sides[1]).map { $0.symbols.isEmpty ? .number($0) : .expression($0) } ?? unread }
        // An answer line, "x =".
        if sides[1].isEmpty { return sides[0].count <= 2 ? nil : unread }
        if let named = groups(#"^([a-zA-Z]) ?\( ?([a-zA-Zθ]) ?\)$"#, sides[0]), named[1] != named[2] {
            guard let body = expression(sides[1]), !body.contains(named[1]) else { return unread }
            return .definition(name: named[1], variable: named[2], body: body)
        }
        if let called = groups(#"^([fgh]) ?\((.+)\)$"#, sides[0]) {
            guard let at = expression(called[2]), at.symbols.isEmpty, let value = expression(sides[1]) else { return unread }
            return .valueAtIs(called[1], order: 0, at: at, value: value)
        }
        if let named = groups(#"^([fgh]) ?\( ?([a-zA-Zθ]) ?\)$"#, sides[1]), sides[0].count == 1 { return .alias(sides[0], named[1]) }
        guard let right = expression(sides[1]) else { return unread }
        if sides[0].count == 1, sides[0].first!.isLetter, !"eπ".contains(sides[0]), !right.contains(sides[0]) {
            return right.symbols.isEmpty ? .value(sides[0], right) : .definition(name: sides[0], variable: nil, body: right)
        }
        guard let left = expression(sides[0]) else { return unread }
        return .equation(left, right)
    }

    private static func range(_ text: String) -> Range? {
        var parts: [String] = [""], signs: [Character] = []
        for character in text { if "<>≤≥≠".contains(character) { signs.append(character); parts.append("") } else { parts[parts.count - 1].append(character) } }
        let exprs = parts.compactMap { expression($0) }
        guard exprs.count == parts.count, signs.count <= 2 else { return nil }
        func letter(_ expr: Expr) -> String? { if case .symbol(let name) = expr { return name }; return nil }
        if signs.count == 2 {
            guard let name = letter(exprs[1]), exprs[0].symbols.isEmpty, exprs[2].symbols.isEmpty else { return nil }
            if signs.allSatisfy({ "<≤".contains($0) }) { return Range(letter: name, low: exprs[0], high: exprs[2], isLowIn: signs[0] == "≤", isHighIn: signs[1] == "≤") }
            if signs.allSatisfy({ ">≥".contains($0) }) { return Range(letter: name, low: exprs[2], high: exprs[0], isLowIn: signs[1] == "≥", isHighIn: signs[0] == "≥") }
            return nil
        }
        var (left, right, sign) = (exprs[0], exprs[1], signs[0])
        if letter(left) == nil { swap(&left, &right); sign = ["<": ">", ">": "<", "≤": "≥", "≥": "≤", "≠": "≠"][sign] ?? sign }
        guard let name = letter(left), right.symbols.isEmpty else { return nil }
        switch sign {
        case "≠": return Range(letter: name, not: right)
        case "<", "≤": return Range(letter: name, high: right, isHighIn: sign == "≤")
        default: return Range(letter: name, low: right, isLowIn: sign == "≥")
        }
    }

    static func groups(_ pattern: String, _ text: String, _ options: NSRegularExpression.Options = []) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: options), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Swift.Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
}
