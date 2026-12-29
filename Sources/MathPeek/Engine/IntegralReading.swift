import Foundation

/// Reads calculus as it's written in a question: ∫₀² x² dx with its limits however they were typed or read,
/// and the maths in a sentence ("the curve y = x² − 4x and the x-axis").
enum IntegralReading {
    struct Integral: Sendable {
        /// What's integrated, as written, and as maths (nil where it's a function named elsewhere: f(x), y).
        var written: String
        var integrand: Expr?
        var variable: String
        var from: Expr?
        var to: Expr?
        var isDefinite: Bool { from != nil && to != nil }
    }

    /// Integrals added together, each with the number in front of it: 3∫₀² (x² + 1) dx.
    struct Sum: Sendable {
        var terms: [(times: Expr, integral: Integral)]
        var range: Range<Int>

        /// Whether two readings came to the same maths, whatever the spacing.
        func isSame(as other: Sum) -> Bool {
            terms.count == other.terms.count && zip(terms, other.terms).allSatisfy { a, b in
                a.times == b.times && a.integral.variable == b.integral.variable && a.integral.from == b.integral.from && a.integral.to == b.integral.to
                    && (a.integral.integrand != nil ? a.integral.integrand == b.integral.integrand : a.integral.written == b.integral.written)
            }
        }
    }

    private static let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁺": "+", "⁻": "-", "⁽": "(", "⁾": ")",
                                                         "ᐟ": "/", "ⁿ": "n", "ˣ": "x", "ʸ": "y", "ᵃ": "a", "ᵇ": "b", "ᵏ": "k", "ᵐ": "m", "ᵖ": "p", "ᵗ": "t", "ᶿ": "θ", "ᵘ": "u", "ᵉ": "e", "ᶜ": "c"]
    private static let lowered: [Character: Character] = ["₀": "0", "₁": "1", "₂": "2", "₃": "3", "₄": "4", "₅": "5", "₆": "6", "₇": "7", "₈": "8", "₉": "9", "₊": "+", "₋": "-", "₍": "(", "₎": ")",
                                                          "ₐ": "a", "ₓ": "x", "ₙ": "n", "ₖ": "k", "ₘ": "m", "ₚ": "p", "ₜ": "t"]

    // MARK: Expressions

    /// Raised characters written with ^: e²ˣ as e^(2x), x⁻² as x^(-2).
    static func flat(_ text: String) -> String {
        var result = "", run = ""
        func end() {
            guard !run.isEmpty else { return }
            result += run.count == 1 ? "^" + run : (run == "-1" ? "^-1" : "^(" + run + ")")
            run = ""
        }
        for character in text {
            if let plain = raised[character] { run.append(plain); continue }
            end()
            switch character {
            case "⅓": result += "(1/3)"
            case "⅔": result += "(2/3)"
            case "⅕": result += "(1/5)"
            case "⅙": result += "(1/6)"
            case "⅛": result += "(1/8)"
            case "−", "–": result += "-"
            case "{": result += "("
            case "}": result += ")"
            case "[": result += "("
            case "]": result += ")"
            default: result.append(character)
            }
        }
        end()
        return result
    }

    /// Maths written on a line, read the way it's meant in calculus. Nil where it might be read two ways: 1/2x, e^2x².
    static func expression(_ text: String) -> Expr? {
        // (5^2x, typed: all of it is the power, since 25x would be written 25x. A 5²x with only the 2 raised isn't this.)
        let whole = text.contains("^") ? text.replacingOccurrences(of: #"(?<![\w.^)])(\d+(?:\.\d+)?)\^([-−]?\d+(?:\.\d+)?[a-zθ])(?![\w^(²³])"#, with: "$1^($2)", options: .regularExpression) : text
        var text = flat(whole).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, text.count < 160 else { return nil }
        // e^2x and e^-3x lost their brackets: nothing else would be written like that.
        text = text.replacingOccurrences(of: #"(?<![a-z])([a-z]?)e\^(-?\d*(?:\.\d+)?[a-zθ])(?![a-z\d^(])"#, with: "$1e^($2)", options: .regularExpression)
        if text.range(of: #"e\^-?\d+(?:\.\d+)?[a-zθ]"#, options: .regularExpression) != nil { return nil }
        // 1/2x may be ½x or 1/(2x), and 1/x(x + 1) isn't (x + 1)/x.
        if text.range(of: #"/ ?\d+(?:\.\d+)?[a-zθ]|/ ?[a-zθ](?:\^\d)?\(|/ ?[a-zθ]\d* ?[a-zθ](?![a-z])|/ ?√ ?[a-z\d]+[a-z]|\) ?/ ?\([^()]*\)\("#, options: .regularExpression) != nil { return nil }
        guard text.filter({ $0 == "(" }).count == text.filter({ $0 == ")" }).count, let last = text.last, !"+-*/×·^".contains(last) else { return nil }
        return MathSettings.$eIsLetter.withValue(false) { Parser.expression(text) }.map(exact)
    }

    /// Decimals as the fractions they are, so that they can be worked with exactly.
    static func exact(_ e: Expr) -> Expr {
        switch e {
        case .number(.real(let value)):
            for places in 0...6 {
                let scaled = value * pow(10, Double(places))
                if abs(scaled - scaled.rounded()) < 1e-9, abs(scaled) < 1e12, let fraction = Rational.make(Int(scaled.rounded()), Int(pow(10, Double(places)))) { return .number(.exact(fraction)) }
            }
            return e
        case .number, .symbol, .constant: return e
        case .add(let parts): return .add(parts.map(exact))
        case .multiply(let parts): return .multiply(parts.map(exact))
        case .power(let base, let exponent): return .power(exact(base), exact(exponent))
        case .function(let function, let inside): return .function(function, exact(inside))
        }
    }

    /// The other way: 1/5 as 0.2, where the question is in decimals.
    static func decimals(_ e: Expr) -> Expr {
        switch e {
        case .number(.exact(let value)) where !value.isInteger:
            var bottom = value.denominator
            for factor in [2, 5] { while bottom % factor == 0 { bottom /= factor } }
            return bottom == 1 ? .number(.real(value.double)) : e
        case .number, .symbol, .constant: return e
        case .add(let parts): return .add(parts.map(decimals))
        case .multiply(let parts): return .multiply(parts.map(decimals))
        // (A power of ½ is a root.)
        case .power(let base, let exponent): return .power(decimals(base), exponent.number == nil ? decimals(exponent) : exponent)
        case .function(let function, let inside): return .function(function, decimals(inside))
        }
    }

    /// Words of one, two or three letters that are words, not letters multiplied together.
    private static let words: Set<String> = ["a", "i", "an", "at", "as", "by", "do", "go", "he", "if", "in", "is", "it", "me", "my", "no", "of", "on", "or", "so", "to", "up", "us", "we", "be", "am", "and", "the", "for",
                                             "has", "are", "its", "use", "was", "not", "but", "per", "cm", "km", "mm", "dx", "dy", "dt", "du", "ms", "let", "can", "may", "why", "how", "any", "all", "one", "two", "six", "ten", "via", "when"]

    /// Words with the name of a function in them.
    private static let lookalikes: Set<String> = ["using", "cost", "tank", "sing", "sink", "sins", "tang", "tans", "logs", "logo", "blog", "slog", "cosy", "sect", "cots", "scot", "cote", "expo"]

    /// The maths a sentence starts with, up to its first word, comma or full stop: "x² − 4x" of "x² − 4x and the x-axis".
    static func maths(at start: Int, of c: [Character]) -> Range<Int>? {
        var i = start, depth: [Int] = []
        var last = start
        func stop() -> Range<Int>? {
            var end = depth.first ?? i
            while end > start, c[end - 1] == " " || c[end - 1] == ":" { end -= 1 }
            _ = last
            return end > start ? start..<end : nil
        }
        while i < c.count {
            let character = c[i]
            if character.isLetter, raised[character] == nil, character != "π" {
                var end = i
                while end < c.count, c[end].isLetter, raised[c[end]] == nil, c[end] != "π" { end += 1 }
                let word = String(c[i..<end])
                // ("using" isn't u × sin g, nor "cost" cos t.)
                let isName = !lookalikes.contains(word.lowercased()) && word.range(of: #"^(?:[a-zθ]?(?:arcsin|arccos|arctan|sinh|cosh|tanh|sin|cos|tan|cosec|sec|cot|ln|log|exp|sqrt)[a-zθ]?){1,3}$"#, options: .regularExpression) != nil
                // (A lone "a" with a word after it is the article: "3x² a second time".)
                let isArticle = word == "a" && end + 2 < c.count && c[end] == " " && c[end + 1].isLetter && c[end + 2].isLetter
                    && String(c[(end + 1)...].prefix { $0.isLetter }).range(of: #"^(?:sin|cos|tan|ln|log|sec|cot|cosec|exp|e|x)$"#, options: .regularExpression) == nil
                if !isName, word.count > 3 || (word.count > 1 && words.contains(word.lowercased())) || isArticle || word == "I" { return stop() }
                i = end
                continue
            }
            switch character {
            case "(", "[", "{": depth.append(i)
            case ")", "]", "}":
                if depth.isEmpty { return stop() }
                depth.removeLast()
            case ".":
                guard i + 1 < c.count, c[i + 1].isNumber else { return stop() }
            case ",", ";", "?", ":", "=", "<", ">", "≤", "≥", "⩽", "⩾", "≠", "≈", "≡", "¶", "§", "\"", "“", "”", "£", "%", "&", "∫", "→", "⇒":
                return stop()
            default: break
            }
            i += 1
            last = i
        }
        return stop()
    }

    // MARK: Integrals

    /// The first integral in a line, with whatever's added to it.
    static func sum(in c: [Character]) -> Sum? {
        guard let sign = c.firstIndex(of: "∫") else { return nil }
        var start = sign, times: Expr = .one
        // The number in front: 3∫, π∫, ½∫, 1/2 ∫.
        let before = String(c[..<sign])
        if let found = before.range(of: #"(?<![\w.)^])-?(?:(?:\d+ ?/ ?\d+|[½¼¾⅓⅔]|\d*π|π ?/ ?\d+|\(\d+ ?/ ?\d+\)) ?|\d+(?:\.\d+)?)[×·]?$"#, options: .regularExpression) {
            let text = String(before[found]).trimmingCharacters(in: CharacterSet(charactersIn: " ×·"))
            guard let value = expression(text) else { return nil }
            times = value
            start = before.distance(from: before.startIndex, to: found.lowerBound)
        } else if let last = before.last(where: { $0 != " " }), last.isNumber || ")+-−*×/^".contains(last) || raised[last] != nil {
            // "3 ∫" may be question 3, and "(x + 1)∫" is something else. (A label, "(a) ∫", is all right.)
            guard before.range(of: #"(?:^|[\s¶.])\(?(?:[a-z]|i{1,3}|iv|vi{0,3})\) *$|^ *(?:Q(?:uestion)? ?\d{1,2}[.:)]?|\(?\d{1,2}[.)]) +$|^ *Q\d{1,2}$"#, options: .regularExpression) != nil else { return nil }
        }
        var terms: [(Expr, Integral)] = []
        var at = sign
        while true {
            guard let (integral, end) = integral(c, at: at) else { return nil }
            terms.append((times, integral))
            // "+ ∫", "− 2∫"
            let rest = String(c[end...])
            guard let next = rest.range(of: #"^ ?[+−-] ?(?:\d+(?:\.\d+)?|[½¼¾⅓⅔]|\d+/\d+ ?)? ?(?=∫)"#, options: .regularExpression) else {
                return Sum(terms: terms, range: start..<end)
            }
            let link = rest[next].filter { $0 != " " }
            guard let value = link.count == 1 ? .one : expression(String(link.dropFirst())) else { return nil }
            times = link.first == "+" ? value : Simplify.run(-value)
            at = end + rest.distance(from: rest.startIndex, to: next.upperBound)
        }
    }

    /// A limit: 2, −1, π/2, ln 3, k, ∞.
    static func limit(_ text: String) -> Expr? {
        var text = flat(text).trimmingCharacters(in: .whitespaces)
        text = text.replacingOccurrences(of: #"^[a-zθ] ?= ?"#, with: "", options: .regularExpression)
        if ["∞", "+∞", "infinity"].contains(text) { return Integration.infinity }
        if ["-∞", "minus infinity", "-infinity"].contains(text) { return .multiply([.minusOne, Integration.infinity]) }
        guard text.count < 24, text.range(of: #"[=<>]"#, options: .regularExpression) == nil else { return nil }
        return expression(text)
    }

    /// The integral whose sign is at `start`, and where it ends.
    static func integral(_ c: [Character], at start: Int) -> (Integral, Int)? {
        var i = start + 1
        var low: String?, high: String?
        func skip() { while i < c.count, c[i] == " " { i += 1 } }
        /// (…), {…} or a run of figures, a letter or π after _ or ^.
        func group() -> String? {
            skip()
            guard i < c.count else { return nil }
            if "({[".contains(c[i]) {
                var depth = 0
                for j in i..<c.count {
                    if "({[".contains(c[j]) { depth += 1 } else if ")}]".contains(c[j]) { depth -= 1 }
                    if depth == 0 { defer { i = j + 1 }; return String(c[(i + 1)..<j]) }
                }
                return nil
            }
            let rest = String(c[i...])
            guard let found = rest.range(of: #"^[-−+]?(?:\d+(?:\.\d+)?π?|π|∞|[a-zθ](?![a-zθ\d(^]))(?:/\d+)?"#, options: .regularExpression) else { return nil }
            i += rest.distance(from: rest.startIndex, to: found.upperBound)
            return String(rest[found])
        }
        // "∫ from 0 to 3 of (x² + 1) dx"
        let after = String(c[i...])
        if let found = Self.groups(#"^ ?(?:from|between) ([^∫]{1,16}?) (?:to|and) ([^∫]{1,16}?) of (?:the )?"#, in: after) {
            (low, high) = (found[1], found[2])
            i += found[0].count
        }
        // Typed with neither _ nor a gap after the sign: ∫-1^2 (x² + 1) dx.
        if low == nil, let found = Self.groups(#"^([-−]?(?:\d+(?:\.\d+)?|π))\^([-−]?(?:\d+(?:\.\d+)?|π|∞)|\([^()]{1,8}\))(?= ?[\da-z(√π])(?! ?d[a-z]\b)"#, in: String(c[i...])) {
            (low, high) = (found[1], found[2].trimmingCharacters(in: CharacterSet(charactersIn: "()")))
            i += found[0].count
        }
        for _ in 0..<2 where low == nil || high == nil {
            skip()
            guard i < c.count else { return nil }
            if low == nil, lowered[c[i]] != nil {
                var text = ""
                while i < c.count, let plain = lowered[c[i]] { text.append(plain); i += 1 }
                low = text
            } else if high == nil, raised[c[i]] != nil {
                var text = ""
                while i < c.count, let plain = raised[c[i]] { text.append(plain); i += 1 }
                high = text
            } else if low == nil, c[i] == "_" {
                i += 1
                guard let text = group() else { return nil }
                low = text
            } else if high == nil, c[i] == "^" {
                i += 1
                guard let text = group() else { return nil }
                high = text
            } else if low != nil, high == nil {
                // ∫₁∞ and ∫₀π: what's hard up against the lower limit is the upper one, since there has to be one.
                guard c[i - 1] != " ", let found = String(c[i...]).range(of: #"^(?:∞|\d?π(?:/\d+)?)(?= )"#, options: .regularExpression) else { return nil }
                high = String(String(c[i...])[found])
                i += high?.count ?? 0
            } else {
                break
            }
        }
        // (One limit without the other: something was lost.)
        guard (low == nil) == (high == nil) else { return nil }
        // The function, up to its dx.
        let body = i
        var depth = 0, end: Int?
        var variable = ""
        search: for j in body..<c.count {
            switch c[j] {
            case "(", "[", "{": depth += 1
            case ")", "]", "}": depth -= 1
            case "∫", "=", "¶" where depth == 0 && c[j] != "¶": return nil
            case "d", "𝑑":
                guard depth == 0, j + 1 < c.count else { continue }
                var k = j + 1
                if c[k] == " ", k + 1 < c.count { k += 1 }
                guard c[k].isLetter, raised[c[k]] == nil, c[k].isLowercase || !c[k].isASCII, k + 1 >= c.count || !(c[k + 1].isLetter || c[k + 1] == "'" || c[k + 1] == "(") else { continue }
                // (The letter before it is the end of the maths, "2xdx", not the middle of a word.)
                var back = j
                while back > body, c[back - 1].isLetter, raised[c[back - 1]] == nil, c[back - 1] != "π" { back -= 1 }
                let stuck = String(c[back..<j])
                guard stuck.count <= 1 || stuck.range(of: #"^(?:sin|cos|tan|sec|ln|[a-z])?[xtuyθ]$"#, options: .regularExpression) != nil else { continue }
                if j > body, c[j - 1] == "/" { return nil }
                if k + 2 < c.count, c[k + 1] == "/", c[k + 2] == "d" { return nil }
                variable = String(c[k])
                end = j
                i = k + 1
                break search
            default: continue
            }
        }
        guard let end else { return nil }
        var written = String(c[body..<end]).replacingOccurrences(of: "¶", with: " ").trimmingCharacters(in: .whitespaces)
        if written.isEmpty {
            // ∫ dx/(x + 1), and ∫ dx on its own.
            if let found = Self.groups(#"^ ?/ ?(\((?:[^()]|\([^()]*\))*\)|√\((?:[^()]|\([^()]*\))*\)|√?[a-z](?:\^\d|[²³])?)(?![\w(^²³])"#, in: String(c[i...])) {
                written = "1/(" + found[1] + ")"
                i += found[0].count
            } else {
                guard i >= c.count || c[i] != "/" else { return nil }
                written = "1"
            }
        } else if i < c.count, c[i] == "/" || c[i] == "^" || raised[c[i]] != nil {
            return nil
        }
        // "dx from 0 to 3", "dx between x = 1 and x = 3"
        if low == nil, let found = Self.groups(#"^ ?,? ?(?:from|between|for|with)(?: the)?(?: limits(?: of)?)? ((?:[a-z] ?= ?)?(?:-|−)?(?:ln |√|e\^?)?[\w.π∞/()⁰¹²³⁴⁵⁶⁷⁸⁹]+) (?:to|and) ((?:[a-z] ?= ?)?(?:-|−)?(?:ln |√|e\^?)?[\w.π∞/()⁰¹²³⁴⁵⁶⁷⁸⁹]*[\wπ∞)⁰¹²³⁴⁵⁶⁷⁸⁹])(?![\w(])"#, in: String(c[i...])) {
            (low, high) = (found[1], found[2])
            i += found[0].count
        }
        var from: Expr?, to: Expr?
        if let low, let high {
            guard let a = limit(low), let b = limit(high), !a.contains(variable), !b.contains(variable) else { return nil }
            (from, to) = (a, b)
        }
        // (An angle in degrees: calculus is done in radians, and a number out of this would be wrong.)
        guard !written.contains("°"), !written.contains("º"), !(low ?? "").contains("°"), !(high ?? "").contains("°") else { return nil }
        // f(x) and y are functions given somewhere else.
        if isNamed(written, variable) { return (Integral(written: written, integrand: nil, variable: variable, from: from, to: to), i) }
        guard let integrand = expression(withoutSlips(written, variable)) else { return nil }
        let letters = integrand.symbols
        // (Any other letter is a sign or a word that was misread: the V of √x, the I of ln x.)
        guard letters.subtracting([variable]).isSubset(of: constants), letters.subtracting([variable]).count <= 3 else { return nil }
        // (∫ 2x dt, with no t: one of the letters was read wrong. d is a second dx.)
        guard letters.isEmpty || letters.contains(variable) || letters.isDisjoint(with: ["x", "y", "t", "u", "θ", "z"]), !letters.contains("d") || !letters.contains("x") else { return nil }
        return (Integral(written: written, integrand: integrand, variable: variable, from: from, to: to), i)
    }

    /// The letters that stand for constants in an integral.
    private static let constants: Set<String> = ["a", "b", "c", "k", "m", "n", "p", "q", "r", "g", "h", "A", "B", "K", "P", "λ", "μ", "ω", "α", "β", "x", "y", "t", "u", "θ", "z"]

    /// What a picture is commonly read as, put right: "In x" for ln x, "Vx" for √x, "x2" for x².
    private static func withoutSlips(_ text: String, _ variable: String) -> String {
        var text = text
        if text.contains("In") { text = text.replacingOccurrences(of: #"(?<![A-Z])In(?= ?[\d(|]| ?[a-zθ](?![a-z]))"#, with: "ln", options: .regularExpression) }
        if text.contains("V") { text = text.replacingOccurrences(of: #"V(?= ?[\d(a-zθ])"#, with: "√", options: .regularExpression) }
        if variable != "v", text.contains("v") { text = text.replacingOccurrences(of: "(?<![a-z])v(?=\\(|\\d|\(variable)(?![a-z]))", with: "√", options: .regularExpression) }
        return text.replacingOccurrences(of: "(?<![a-z])\(variable)([2-9])(?![\\d./])", with: "\(variable)^$1", options: .regularExpression)
    }

    static func isNamed(_ written: String, _ variable: String) -> Bool {
        written.range(of: #"(?<![a-zA-Z])[fghv]'? ?\( ?[a-zθ] ?\)"#, options: .regularExpression) != nil
            || (variable != "y" && written.range(of: #"(?<![a-zA-Z])y(?![a-zA-Z])"#, options: .regularExpression) != nil)
    }

    /// The groups of the first match, the whole of it first ("" for a group that isn't there).
    static func groups(_ pattern: String, in text: String, insensitive: Bool = false) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: insensitive ? [.caseInsensitive] : []),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    // MARK: Lines

    /// A line that's an integral and nothing else to speak of: what the finder and the parser take as it stands.
    static func problem(_ input: String) -> Problem? {
        guard input.contains("∫") else { return nil }
        let c = Array(input.replacingOccurrences(of: "¦", with: " "))
        guard let sum = sum(in: c), sum.terms.count == 1, let term = sum.terms.first, var integrand = term.integral.integrand else { return nil }
        let outside = (String(c[..<sum.range.lowerBound]) + " " + String(c[sum.range.upperBound...])).trimmingCharacters(in: CharacterSet(charactersIn: " .,;:?=_…"))
        guard outside.range(of: #"^(?:(?i:evaluate|find|work out|calculate|integrate|hence|the value of|the|exact|value|of) ?)*$"#, options: .regularExpression) != nil else { return nil }
        if !term.times.isOne { integrand = .multiply([term.times, integrand]) }
        var problem = Problem(kind: .integrate(integrand, variable: term.integral.variable, from: term.integral.from, to: term.integral.to),
                              text: input.trimmingCharacters(in: .whitespacesAndNewlines), usesDecimals: isDecimal(input), angles: .radians)
        problem.angles = .radians
        return problem
    }

    /// The integral in a line the finder is looking through.
    static func found(in line: [Character]) -> (text: String, range: Range<Int>)? {
        let c = line.map { character in character == "п" ? "π" : Parser.lookalikes[character] ?? character }
        guard let sum = sum(in: c) else { return nil }
        // (Not one that's told, "∫₁ᵏ 2x dx = 8", nor one to be estimated.)
        let after = String(c[sum.range.upperBound...]).trimmingCharacters(in: .whitespaces)
        if after.range(of: #"^= ?[-−]?[\w√π(]"#, options: .regularExpression) != nil { return nil }
        // (Nor one that's multiplied, divided or raised to a power afterwards: it isn't the answer by itself.)
        if after.range(of: #"^\)? ?[×·*÷/^²³⁴]|^[+−-] ?[\d(√π∫a-z]"#, options: .regularExpression) != nil { return nil }
        if String(c).range(of: #"trapezi|simpson|ordinate"#, options: [.regularExpression, .caseInsensitive]) != nil { return nil }
        let text = String(c[sum.range])
        return problem(text) == nil ? nil : (text, sum.range)
    }

    static func isDecimal(_ text: String) -> Bool { text.range(of: #"\d\.\d"#, options: .regularExpression) != nil }
}

/// A question with what's been understood taken out of it, bit by bit, so that what's left shows whether anything
/// it says hasn't been used.
struct Accounted {
    /// (One space at a time, whatever's been taken out.)
    var c: [Character] {
        didSet {
            var kept: [Character] = []
            for character in c where !(character == " " && kept.last == " ") { kept.append(character) }
            if kept.count != c.count { c = kept }
        }
    }
    var text: String { String(c) }

    init(_ text: String) { c = Array(text) }

    /// Finds a pattern, takes it out and gives its groups.
    @discardableResult
    mutating func take(_ pattern: String, cased: Bool = false) -> [String]? {
        let text = self.text
        guard let regex = Patterns.expression(pattern: pattern, options: cased ? [] : [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let whole = Range(match.range, in: text) else { return nil }
        let found = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        c = Array(text[..<whole.lowerBound] + " § " + text[whole.upperBound...])
        return found
    }

    func has(_ pattern: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }

    /// A pattern and the maths straight after it, taken out together: the groups, and the maths as written.
    mutating func takeMaths(after pattern: String, cased: Bool = false, then ending: String? = nil) -> (groups: [String], written: String)? {
        let text = self.text
        guard let regex = Patterns.expression(pattern: pattern, options: cased ? [] : [.caseInsensitive]) else { return nil }
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text) else { continue }
            let at = text.distance(from: text.startIndex, to: whole.upperBound), start = text.distance(from: text.startIndex, to: whole.lowerBound)
            guard let span = IntegralReading.maths(at: at, of: c) else { continue }
            var end = span.upperBound
            if let ending {
                let rest = String(c[end...])
                guard let found = rest.range(of: "^ ?(?:" + ending + ")", options: [.regularExpression, .caseInsensitive]) else { continue }
                end += rest.distance(from: rest.startIndex, to: found.upperBound)
            }
            let written = String(c[span])
            let groups = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
            c = Array(c[..<start]) + Array(" § ") + Array(c[end...])
            return (groups, written)
        }
        return nil
    }

    /// Whether all that's left is words from a list.
    /// (With `labels`, a capital by itself is a name too: the points A and B, the region R.)
    func isDone(_ allowed: Set<String>, labels: Bool = false) -> Bool { leftOver(allowed, labels: labels) == nil }

    private func leftOver(_ allowed: Set<String>, labels: Bool) -> String? {
        // ("Find a", "a in terms of t": there a is a letter that's asked for, not the word.)
        if has(#"\b(?:find|calculate|determine|values? of|constant) a(?= ?(?:[.?,;]|$)| (?:when|in terms|at|and|given|for)\b)|\ba in terms of\b"#) { return "a" }
        var plain = text.replacingOccurrences(of: "§", with: " ")
        if labels { plain = plain.replacingOccurrences(of: #"(?<![\w=+*/^-])[A-Z](?![\w'=+*/^])"#, with: " ", options: .regularExpression) }
        plain = plain.lowercased()
        for word in plain.split(whereSeparator: { " .,;:?!()¶\"“”…_".contains($0) || $0 == "\n" || $0 == "\t" }) {
            let bare = word.trimmingCharacters(in: CharacterSet(charactersIn: "'’-–−"))
            if bare.isEmpty || allowed.contains(bare) { continue }
            return bare
        }
        return nil
    }
}
