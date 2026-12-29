import Foundation

/// A-level algebra asked in words: remainders and factors, partial fractions, binomial expansions, series, logs, discriminants.
/// The question is cut into sentences, and each kind reads all of them from end to end: a word or a number that no pattern
/// expects means the question says something this doesn't understand, and nothing is answered.
enum Pure {
    private static let answered = Memo<Problem?>()

    static func problem(_ input: String) -> Problem? {
        guard input.count >= 3, input.count < 900, mightBe(input) else { return nil }
        return answered.value(for: input) {
            guard let question = PureQuestion(input) else { return nil }
            for kind in kinds { if let problem = kind(question) { return inTheAccuracyAsked(problem, question) } }
            return nil
        }
    }

    /// "To the nearest year", "to the nearest hour": rounding by units is done here. (Places, figures and pounds are rounded for every
    /// kind of answer once it's worked out.) Nil if what's asked can't be done to this answer.
    private static func inTheAccuracyAsked(_ problem: Problem, _ question: PureQuestion) -> Problem? {
        guard let rounding = question.rounding, case .worded(let words, let answers) = problem.kind else { return problem }
        // ("To the nearest pound": 8088 is £8088.)
        let isMoney = (["the nearest pound", "the nearest penny"].contains(rounding.words) || rounding.words.contains("£")) && !answers.contains { $0.text.contains("£") || $0.parts.last?.evaluate() == nil }
        guard rounding.isByUnit || isMoney else { return problem }
        var lines: [MathLine] = []
        for answer in answers {
            guard let value = answer.parts.last?.evaluate(), answer.parts.count <= 2, let number = question.rounded(value) else { return nil }
            let text = (isMoney ? "£" : "") + number
            lines.append(answer.parts.count == 2 ? MathLine(answer.parts[0], .symbol(text), relation: answer.relation) : MathLine(.symbol(text)))
        }
        guard !lines.isEmpty else { return problem }
        var rounded = problem
        rounded.kind = .worded(question: words, answers: lines)
        rounded.approximation = nil
        rounded.lead.append(Step("Round to \(rounding.words)", "", lines))
        return rounded
    }

    nonisolated(unsafe) private static let kinds: [(PureQuestion) -> Problem?] = [
        PurePolynomials.division, PurePolynomials.remainder, PurePolynomials.factors, PurePolynomials.inPowers, PurePolynomials.identity, PurePolynomials.discriminant,
        PureBinomial.estimate, PureBinomial.fromTerms, PureBinomial.named, PureBinomial.problem,
        PureSeries.sigma, PureSeries.recurrence, PureSeries.letteredRecurrence, PureSeries.progression, PureSeries.letteredProgression, PureSeries.story, PureSeries.bounces,
        PureLogs.fromLine, PureLogs.laws, PureLogs.inTermsOf, PureLogs.rearranged, PureLogs.shownAsQuadratic, PureLogs.shownThenSolved, PureLogs.valueFrom, PureLogs.shownEqual, PureLogs.asPowers, PureLogs.asOnePower, PureLogs.inTermsOfPower, PureLogs.formula, PureLogs.subject, PureLogs.solutions,
        PureProofs.problem, PureRanges.solve, PureModels.problem, PureModels.fitted, PureModels.grown,
    ]

    /// Something in it that one of the kinds is about: a cheap look, as every line on a page comes this way.
    private static func mightBe(_ input: String) -> Bool {
        let lower = input.lowercased()
        return ["remainder", "factor", "divid", "÷", "partial", "expan", "binomial", "coefficient", "arithmetic", "geometric", "series", "sequence", "sum ", "∑", "σ", "discriminant",
                "4ac", " root", "solution", "tangent", "log", "ln", "e^", "eˣ", "c", "!", "<", ">", "≤", "≥", "⩽", "⩾", "|", " form ", "power of", "when ", " when", "counter", "show that", "prove", "disprove", "passes", "through", "simplify", "terms of", "estimate", "approximat", "subject", "constants",
                "product of", "u_", "u₁", "u1", "≡", "find ", "values", "…", "...", "how much", "how many", "how far", "bounc"].contains { lower.contains($0) }
    }

    /// "Use your expansion to estimate 0.995⁸", with no expansion in view: the number itself isn't what's asked for. And "Express … in partial
    /// fractions. Hence …", where the second part can't be read: the fraction worked out as it stands is neither.
    static func leansOnAnother(_ input: String) -> Bool {
        let lower = input.lowercased()
        if lower.range(of: #"\b(?:in|into|as)(?: \w+)? partial\s+fractions\b"#, options: .regularExpression) != nil { return true }
        // ("Show that 4x² − 16x − 9 = 0. Hence solve log₂ …": the quadratic's own answers aren't all the log equation's.)
        if lower.range(of: #"\bshow\s+that\b"#, options: .regularExpression) != nil, lower.range(of: #"\bhence\b"#, options: .regularExpression) != nil, lower.range(of: #"\b(?:log|ln)(?![a-z])"#, options: .regularExpression) != nil { return true }
        // ("in the form A/(x − 1) + B/(2x − 1)", which it can't be: the fraction said again isn't an answer.)
        if input.range(of: #"\bin\s+the\s+form\b.*[A-Z]\s*/\s*\(.*[A-Z]\s*/\s*\("#, options: .regularExpression) != nil { return true }
        guard lower.contains("estimat") || lower.contains("approximat") else { return false }
        if lower.contains("expansion"), ["binomial", " terms", ")^", "ascending", ")ⁿ"].contains(where: { lower.contains($0) }) { return true }
        return lower.range(of: #"\b(?:use|using) (?:your|the|this) (?:binomial )?(?:expansion|answer)[^.?]*\b(?:estimate|approximation|approximate)|\b(?:use|using|choosing|with|substituting|substitute) (?:[^.?]|\.\d)*\b(?:expansion|series|first \w+ terms|suitable value (?:of|for) [a-z])\b(?:[^.?]|\.\d)*\b(?:estimate|approximation|approximate)"#, options: .regularExpression) != nil
    }

    static func told(_ question: String, _ answers: [MathLine], _ steps: [Step], approximation: String? = nil, note: String? = nil) -> Problem {
        var problem = Problem(kind: .worded(question: question, answers: answers), text: "", usesDecimals: false)
        problem.lead = steps
        problem.approximation = approximation
        problem.note = note
        return problem
    }

    /// "a = 4, b = 1": two letters that both have to be right, on one line. (Answers on lines of their own are one or the other.)
    static func together(_ lines: [MathLine]) -> [MathLine] {
        lines.count < 2 ? lines : [MathLine(.symbol(lines.map(\.text).joined(separator: ", ")))]
    }

    /// The answer as a number, with its decimal beside it where it isn't whole.
    static func told(_ question: String, _ name: String?, _ value: Rational, decimals: Bool = false, _ steps: [Step], note: String? = nil) -> Problem {
        let shown = number(value, decimals: decimals)
        let answer = name.map { MathLine(.symbol($0), shown) } ?? MathLine(shown)
        return told(question, [answer], steps, approximation: shown.number?.rational?.isInteger == false ? (name.map { $0 + " " } ?? "") + "≈ " + Format.decimal(value.double) : nil, note: note)
    }

    /// A number the way the question writes its own: as a decimal among decimals, where it ends, and else as a fraction.
    static func number(_ value: Rational, decimals: Bool = false) -> Expr {
        guard decimals, !value.isInteger else { return .number(.exact(value)) }
        var rest = value.denominator, places = 0
        while rest % 10 == 0 { rest /= 10; places += 1 }
        while rest % 2 == 0 { rest /= 2; places += 1 }
        while rest % 5 == 0 { rest /= 5; places += 1 }
        return rest == 1 && places <= 8 ? .number(.real(value.double)) : .number(.exact(value))
    }

    /// Solves simultaneous linear equations exactly: each row is what the unknowns are multiplied by, then what it comes to. Nil unless
    /// there's one answer.
    static func solved(_ rows: [[Rational]]) -> [Rational]? {
        guard let count = rows.first.map({ $0.count - 1 }), rows.count >= count, count > 0 else { return nil }
        var rows = rows
        for column in 0..<count {
            guard let pivot = (column..<rows.count).first(where: { !rows[$0][column].isZero }) else { return nil }
            rows.swapAt(column, pivot)
            let lead = rows[column][column]
            for index in 0...count { guard let value = rows[column][index] / lead else { return nil }; rows[column][index] = value }
            for row in rows.indices where row != column && !rows[row][column].isZero {
                let times = rows[row][column]
                for index in 0...count { guard let part = times * rows[column][index], let value = rows[row][index] - part else { return nil }; rows[row][index] = value }
            }
        }
        guard rows.dropFirst(count).allSatisfy({ $0[count].isZero }) else { return nil }
        return (0..<count).map { rows[$0][count] }
    }
}

/// A question cut into sentences, with the maths written one way and what says nothing about the answer taken out.
struct PureQuestion {
    /// Every sentence that says something: what's given, then what's asked.
    var sentences: [String] = []
    /// f(x) = …, for the functions the question gives.
    var functions: [String: (letter: String, rule: Expr)] = [:]
    /// Letters said to be positive, negative or whole.
    var positive: Set<String> = [], negative: Set<String> = [], whole: Set<String> = [], nonZero: Set<String> = []
    /// Whether its numbers are decimals.
    var usesDecimals = false
    /// Whether it says how far to round, or asks for an exact value.
    var isRounded = false, wantsExact = false
    /// How far to round: so many places or figures, and how the question says it. `isByUnit` is "to the nearest year".
    var rounding: (places: Int?, figures: Int?, words: String, isByUnit: Bool)?

    /// A number as far as the question says to give it: nil if it doesn't say.
    func rounded(_ value: Double) -> String? {
        guard let rounding else { return nil }
        if let figures = rounding.figures { return RoundedNumber.text(value, figures: figures) }
        return rounding.places.map { RoundedNumber.text(value, places: $0) }
    }

    var ask: String { sentences.last ?? "" }
    var given: [String] { Array(sentences.dropLast()) }

    static let verb = #"(?:find|work out|calculate|determine|evaluate|obtain|write down|state|give|what (?:is|are)|show that|prove that|hence|express|write|solve|expand|simplify|factori[sz]e|how many|use|deduce|divide|complete)"#

    init?(_ input: String) {
        let lines = input.replacingOccurrences(of: "⏎", with: "\n").split(separator: "\n").map { Self.unlabelled(Self.withoutMarks(String($0))) }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }
        // Lines run on, unless one ends its sentence or the next starts a new one.
        var text = Self.plain(lines[0])
        for line in lines.dropFirst() {
            let next = Self.plain(line)
            let endsOpen = text.range(of: #"(?:[-+×÷/=(,<>≤≥:]|\b(?:of|the|by|in|when|is|are|a|an|and|that|for|to|as|with|from|has|have|where|equation|expression|function|curve|line|series|sequence))$"#, options: [.regularExpression, .caseInsensitive]) != nil
            let startsNew = next.range(of: #"^(?:[A-Z][a-z]+\b|A |[a-zA-Z](?:_\w+|\([a-z]\))? ?=)"#, options: .regularExpression) != nil
            // (A line that's an equation and nothing else is a sentence: "f(x) = 2x³ + ax² + 3" and then "(x − 3) is a factor".)
            let last = text.replacingOccurrences(of: #"^.*(?:\n|\. )"#, with: "", options: .regularExpression)
            let startsAfterMaths = last.range(of: #"^[a-zA-Z](?:_\w+|\([a-z]\))? ?=[^=]*$"#, options: .regularExpression) != nil && last.range(of: "[a-zA-Z]{4}", options: .regularExpression) == nil
                && next.range(of: #"^(?:[-+×÷=/,^)]|[a-z]{2})"#, options: .regularExpression) == nil
            text += (!endsOpen && (startsNew || startsAfterMaths) && text.range(of: #"[.?!;]$"#, options: .regularExpression) == nil ? ". " : " ") + next
        }
        usesDecimals = text.range(of: #"\d\.\d"#, options: .regularExpression) != nil
        if text.contains(":") { text = text.replacingOccurrences(of: #"(?<![\d ]) ?:(?= |$)"#, with: "", options: .regularExpression) }
        strip(&text)
        // Into sentences, and a sentence into what's given and what's to be found.
        text = text.replacingOccurrences(of: #"(?<!\.)\.(?!\.)(?= |$)|\?(?=[ .]|$)|;"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=\.\.\.) (?=[A-Z][a-z]+ )"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #",? (?=(?:and )?(?:hence,? |then )?"# + Self.verb + #" )(?<=, )"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        for part in text.split(separator: "\n") {
            // (The dots of "8 + 4 + 2 + ..." stay: the series goes on.)
            var sentence = part.trimmingCharacters(in: CharacterSet(charactersIn: " ,")).replacingOccurrences(of: #"(?<!\.)\.$|^\.(?!\.)"#, with: "", options: .regularExpression)
            let before = sentence
            sentence = sentence.replacingOccurrences(of: #"^hence,? or otherwise$|^(?:and |it is |you are |we are )?(?:given|told|known) (?:that )?(?:the identity )?|^(?:if|suppose|let) (?=\S)|^(?:and )?(?:hence,? (?:or otherwise,? )?|then )"#, with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"^(?:by )?using (?:the )?(?:factor theorem|remainder theorem|algebraic (?:long )?division|long division|binomial theorem|binomial expansion|laws of logarithms|quadratic formula|substitution [a-z] = \S+),? "#, with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"^use (?:the )?(?:factor theorem|remainder theorem|algebraic (?:long )?division|long division|binomial theorem|binomial expansion|laws of logarithms|logarithms|discriminant|formula) to (?="# + Self.verb + #")"#, with: "", options: [.regularExpression, .caseInsensitive])
            guard !sentence.isEmpty else { if before.isEmpty || before.lowercased().hasPrefix("hence") { continue } else { return nil } }
            if Self.saysNothing(sentence) { continue }
            sentences.append(sentence)
        }
        guard !sentences.isEmpty, sentences.count <= 6 else { return nil }
        takeFunctions()
        guard !sentences.isEmpty else { return nil }
    }

    // MARK: One way of writing it

    /// Without the marks it's worth: "(3)" standing apart at the end of a line or on one of its own, "[2 marks]", "(Total 5 marks)".
    private static func withoutMarks(_ line: String) -> String {
        line.replacingOccurrences(of: #"\s*[\[(|]\s*(?:total\s*(?:for question \d+ (?:is|=)\s*)?)?\d{1,2}\s*marks?\s*[\])|]?"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"(?:^\s*|(?<=[\w)=²³⁴⁵⁶⁷⁸⁹%°.?])\s+)(?:\(\d{1,2}\)|\[\d{1,2}\])\s*$"#, with: "", options: .regularExpression)
    }

    private static func unlabelled(_ line: String) -> String {
        line.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: #"^(?:Q(?:uestion)? ?\d{1,2}[.):]?|\d{1,2}[.)](?!\d)|\(?(?:[a-h]|i{1,3}|iv|vi{0,3})\))\s+"#, with: "", options: .regularExpression)
    }

    /// Minus signs, powers, subscripts and dots written one way, whichever way they came.
    static func plain(_ line: String) -> String {
        var text = line
        for (from, to) in [("−", "-"), ("–", "-"), ("—", "-"), ("‒", "-"), ("✕", "×"), ("✖", "×"), ("∗", "×"), ("⋅", "×"), ("·", "×"), ("…", "..."), ("⋯", "..."), ("’", "'"), ("⩽", "≤"), ("⩾", "≥"), ("<=", "≤"), (">=", "≥"),
                           ("Σ", "∑"), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("½", "(1/2)"), ("¼", "(1/4)"), ("¾", "(3/4)"), ("∕", "/"), ("⁄", "/")] {
            text = text.replacingOccurrences(of: from, with: to)
        }
        // ⁸C₃, before its raised 8 can be taken for a power.
        text = text.replacingOccurrences(of: #"(?<![\p{L}\d)])([⁰¹²³⁴⁵⁶⁷⁸⁹]{1,2}) ?C ?([₀₁₂₃₄₅₆₇₈₉]{1,2})"#, with: "^($1)C_$2", options: .regularExpression)
        var result = "", raised = "", lowered = ""
        func flush() {
            if !raised.isEmpty { result += "^(" + raised + ")"; raised = "" }
            if !lowered.isEmpty { result += lowered.count == 1 || lowered.allSatisfy(\.isNumber) ? "_" + lowered : "_(" + lowered + ")"; lowered = "" }
        }
        for character in text {
            if let full = Parser.superscripts[character] {
                if result.hasSuffix("^("), raised.isEmpty { result += full; continue }
                raised += full
            } else if let full = Parser.subscripts[character] {
                if result.hasSuffix("C_"), lowered.isEmpty, character.isNumber { result += full; continue }
                lowered += full
            } else {
                flush()
                result.append(character)
            }
        }
        flush()
        text = result.replacingOccurrences(of: "{", with: "(").replacingOccurrences(of: "}", with: ")")
        // x^3 as it's read off a page, the same as x³.
        text = text.replacingOccurrences(of: #"\^(-?\d+)(?![\d.])"#, with: "^($1)", options: .regularExpression)
        // How many ways of choosing: ^(8)C_3, 8C3, 8 C 3.
        for pattern in [#"\^\(?(\d{1,2})\)? ?C ?_?\(?(\d{1,2})\)?(?![\w.])"#, #"(?<![A-Za-z\d.^_)])(\d{1,2}) ?C ?_?\(?(\d{1,2})\)?(?![\w.°])"#] {
            guard let regex = Patterns.expression(pattern: pattern) else { continue }
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let whole = Range(match.range, in: text), let a = Range(match.range(at: 1), in: text), let b = Range(match.range(at: 2), in: text),
                      let n = Int(text[a]), let r = Int(text[b]), r <= n else { continue }
                text.replaceSubrange(whole, with: "(\(n)!/(\(r)!×\(n - r)!))")
            }
        }
        return text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// Takes out how the answer is to be written, where that's how it's written anyway, and what the letters are said to be.
    private mutating func strip(_ text: inout String) {
        func take(_ pattern: String, with new: String = "") -> Bool {
            let after = text.replacingOccurrences(of: pattern, with: new, options: [.regularExpression, .caseInsensitive])
            defer { text = after }
            return after != text
        }
        let count = #"(?:\d+|one|two|three|four|five)"#
        let places = #"(?:significant figures?|sig\.? figs?\.?|s\.? ?f\.?|decimal places?|d\.? ?p\.?)"#
        let answer = #"(?:your|the|all|each)? ?(?:final )?(?:non-exact )?(?:answers?|solutions?|values?(?: of [a-z](?: and (?:the value of )?[a-z])?)?|coefficients?)(?: (?:in|to) each case)?(?: where appropriate)?"#
        // "Give your answer in mg to 3 decimal places": it's in milligrams anyway where nothing's measured in anything else of the kind.
        let measures = [["mg", "milligrams?"], ["g", "grams?"], ["kg", "kilograms?"], ["cm", "centimetres?"], ["m", "metres?"], ["km", "kilometres?"], ["mm", "millimetres?"]]
        if let m = Self.groups("(" + answer + ") in (" + measures.flatMap { $0 }.joined(separator: "|") + ") (?=(?:correct )?to )", in: text), let range = text.range(of: m[0]) {
            let rest = text.replacingCharacters(in: range, with: " ")
            let used = measures.filter { names in rest.range(of: #"(?<![A-Za-z])(?:"# + names[1] + #")(?![A-Za-z])|(?<=\d) ?"# + names[0] + "(?![A-Za-z])", options: .regularExpression) != nil }
            if used.count == 1, Self.whole(used[0].joined(separator: "|"), m[2]) != nil { text.replaceSubrange(range, with: m[1] + " ") }
        }
        // How far to round: the first it says. (Two different ones are for two different answers.)
        let units = "whole number|integer|year|month|week|day|hour|minute|second|degree|pound|penny|gram|kilogram|metre|centimetre|person|£?1,?000(?![\\d,])|£?100(?!\\d)|£?10(?![\\d,])|£(?!\\d)|thousand|hundred|ten"
        let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5]
        if let m = Self.groups("\\bto (" + count + ") (?:(s)(?:ig|\\.? ?f)|(d))|\\bto the nearest (" + units + ")", in: text) {
            if !m[4].isEmpty {
                let said = m[4].lowercased().replacingOccurrences(of: ",", with: ""), unit = said.count > 1 ? said.replacingOccurrences(of: "£", with: "") : said
                rounding = (["penny": 2, "10": -1, "100": -2, "1000": -3, "ten": -1, "hundred": -2, "thousand": -3][unit] ?? 0, nil, "the nearest " + (unit == "£" ? "pound" : said), !["whole number", "integer", "pound", "penny", "10", "100", "1000", "ten", "hundred", "thousand"].contains(unit))
            } else if let n = Int(m[1]) ?? counts[m[1].lowercased()] {
                rounding = m[2].isEmpty ? (n, nil, "\(n) decimal place\(n == 1 ? "" : "s")", false) : (nil, n, "\(n) significant figure\(n == 1 ? "" : "s")", false)
            }
        }
        if take(#"[,.]? ?(?:(?:and |by )?(?:giving|give|writing|write|leaving|leave|round|rounding) "# + answer + #",? )?(?:correct |accurate |rounded )?to (?:"# + count + " " + places + "|the nearest (?:" + units + #"))(?: where appropriate)?(?=[ ,.?]|$)"#) { isRounded = true }
        // ("Find, to 3 significant figures, the …")
        _ = take(#"(?<=find|out|calculate|determine|state|estimate|express|write|give), (?=the |an? |in terms of )"#, with: " ")
        if take(#"[,.]? ?(?:and |by )?(?:giving|give|writing|write|leaving|leave) "# + answer + #",? (?:as an exact (?:value|number|answer)|in (?:an )?exact form|as exact values)"#) { wantsExact = true }
        if take(#"\bexact (?=values?\b|solutions?\b)"#) { wantsExact = true }
        _ = take(#"[,.]? ?(?:(?:and |by )?(?:giving|give|writing|write|simplifying|simplify) (?:"# + answer + #"|each (?:term|coefficient)|the coefficients)(?:,? (?:as simply as possible|fully))?,? ?)?(?:in|as) (?:its|their|the|a) simplest (?:possible )?(?:form|terms)"#)
        _ = take(#"[,.]? ?(?:and |by )?(?:giving|give|simplifying|simplify) each (?:term|coefficient)(?: fully| as (?:an integer or )?a simplified fraction)?(?=[ ,.]|$)"#)
        _ = take(#"[,.]? ?(?:you must |you should |please )?show(?:ing)? (?:all |each |clear |detailed )?(?:stages? of )?(?:your |the )?(?:working|reasoning|method)s?(?: out)?(?: clearly)?"#)
        _ = take(#"[,.]? ?solutions (?:relying|based)(?: entirely)? on (?:calculator technology|graphical or numerical methods) are not acceptable"#)
        _ = take(#"[,.]? ?(?:do not use|without (?:using )?|without the use of) a calculator"#)
        // "(p ≠ 0)"
        while let match = Self.groups(#" ?\(([a-zA-Z]) ?([<>≠]) ?0\)"#, in: text), let range = text.range(of: match[0]) {
            if match[2] == ">" { positive.insert(match[1]) } else if match[2] == "<" { negative.insert(match[1]) } else { nonZero.insert(match[1]) }
            text.removeSubrange(range)
        }
        // "where k is a positive constant", "p and q are constants", "k > 0"
        let letters = #"([a-zA-Z])(?:, ([a-zA-Z]))?(?:,? and ([a-zA-Z]))?"#
        while let match = Self.groups(#"(?:,? ?(?:where|and|given that|such that|with)|(?<=[.]) ?|^) ?"# + letters + #" (?:is|are) (?:an? |all |both )?(unknown |positive |negative |non-zero |real |integer |rational |unknown |whole )*(constants?|integers?|(?:whole |real |rational |positive |negative )?numbers?|positive|negative|non-zero)(?: to be found)?(?=[ ,.?;]|$)"#, in: text) {
            let names = match[1...3].filter { !$0.isEmpty }
            let words = match[0].lowercased()
            if words.contains("positive") { positive.formUnion(names) }
            if words.contains("negative") { negative.formUnion(names) }
            if words.contains("non-zero") { nonZero.formUnion(names) }
            if words.contains("integer") || words.contains("whole") { whole.formUnion(names) }
            guard let range = text.range(of: match[0]) else { break }
            text.removeSubrange(range)
        }
        while let match = Self.groups(#"(?:,? ?(?:where|and|given that|such that)|,) ?([a-zA-Z]) ?([<>≠]) ?0(?=[ ,.?;]|$)"#, in: text) {
            if match[2] == ">" { positive.insert(match[1]) } else if match[2] == "<" { negative.insert(match[1]) } else { nonZero.insert(match[1]) }
            guard let range = text.range(of: match[0]) else { break }
            text.removeSubrange(range)
        }
    }

    /// Sentences that change nothing about the answer.
    private static func saysNothing(_ sentence: String) -> Bool {
        sentence.range(of: #"^(?:show (?:your|all|all your|clear) working(?: clearly| out)?|you must show (?:all )?your working|(?:in this question )?you must show detailed reasoning|give a reason for your answer|do not use a calculator|this is a non-calculator question|x ?∈ ?ℝ|(?:for )?x is real|answer(?: =)?|total)$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Reading a sentence

    /// The groups of a pattern found anywhere in it.
    static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { index in Range(match.range(at: index), in: text).map { String(text[$0]) } ?? "" }
    }

    /// The groups of a pattern that has to be the whole of the sentence.
    static func whole(_ pattern: String, _ text: String) -> [String]? { groups("^(?:" + pattern + ")$", in: text) }

    /// Maths, with f(x) put in: nil if there's a word in it.
    func maths(_ text: String) -> Expr? {
        var text = text.trimmingCharacters(in: CharacterSet(charactersIn: " ,."))
        if let named = Self.whole(#"[a-zA-Z]\([a-z]\) ?[=≡] ?(.+)"#, text) { text = named[1] }
        guard !text.isEmpty, text.range(of: #"(?<![A-Za-z])(?:is|in|by|to|(?<![-+=×/(])(?<![-+=×/(] )at|as|an|be|so|if|we|it|do|no|on|of|or|and|the|has|for|where|when|that|are)(?![A-Za-z])|[=<>≤≥]|\.\.\."#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        // (Each f(x) is a letter of its own while the rest is read, then the function's rule.)
        var stands: [(String, Expr)] = []
        if !functions.isEmpty {
            for (name, function) in functions {
                guard let regex = Patterns.expression(pattern: "(?<![A-Za-z])" + name + #"\(([a-z]|-?\d+(?:/\d+)?)\)"#) else { return nil }
                for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                    let letters = Array("ΦΨΩΞΛΣ")
                    guard stands.count < letters.count, let whole = Range(match.range, in: text), let inside = Range(match.range(at: 1), in: text), let value = Parser.expression(String(text[inside])) else { return nil }
                    stands.append((String(letters[stands.count]), value == .symbol(function.letter) ? function.rule : function.rule.substituting(function.letter, with: value)))
                    text.replaceSubrange(whole, with: stands.last!.0)
                }
            }
        }
        // (A function nobody has said what it is isn't a letter times a bracket.)
        guard text.range(of: #"(?<![A-Za-z])[fghpqFGPQ]\((?:[xtn]|-?\d+(?:/\d+)?)\)"#, options: .regularExpression) == nil else { return nil }
        guard let expr = Parser.expression(text) else { return nil }
        return stands.reduce(expr) { $0.substituting($1.0, with: $1.1) }
    }

    /// The same with its decimals as exact fractions: 0.8 is 4/5.
    func exactMaths(_ text: String) -> Expr? {
        maths(Self.withoutDecimals(text))
    }

    static func withoutDecimals(_ text: String) -> String {
        guard text.contains("."), let regex = Patterns.expression(pattern: #"(?<![\d.])(\d*)\.(\d{1,9})(?![\d.])"#) else { return text }
        var text = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let whole = Range(match.range, in: text), let a = Range(match.range(at: 1), in: text), let b = Range(match.range(at: 2), in: text),
                  let top = Int(text[a] + text[b]), let bottom = Rational(10).power(text[b].count)?.numerator, let value = Rational.make(top, bottom) else { continue }
            text.replaceSubrange(whole, with: value.isInteger ? "\(value.numerator)" : "(\(value.numerator)/\(value.denominator))")
        }
        return text
    }

    /// A number, whole, a fraction or a decimal, kept exact.
    func rational(_ text: String) -> Rational? {
        guard let expr = exactMaths(text.replacingOccurrences(of: #"^£|(?<=\d) ?(?:cm|m|km|kg|g)$"#, with: "", options: .regularExpression)), expr.symbols.isEmpty else { return nil }
        return Simplify.run(expr).number?.rational
    }

    /// The two sides of an equation.
    func equation(_ text: String) -> Equation? {
        var sides = text.split(whereSeparator: { "=≡".contains($0) }).map(String.init)
        // ("f(x) = (2x² + 5x − 10)/((x − 1)(x + 2)) ≡ A + B/(x − 1) + C/(x + 2)": what it's called isn't one of the two sides.)
        if sides.count == 3, Self.whole(#" ?[a-zA-Z]\([a-z]\) ?"#, sides[0]) != nil { sides.removeFirst() }
        guard sides.count == 2, let left = maths(sides[0]), let right = maths(sides[1]) else { return nil }
        return Equation(left: left, right: right)
    }

    /// A polynomial in its one letter, or in x where it has others.
    func polynomial(_ text: String) -> (expr: Expr, x: String)? {
        guard let expr = exactMaths(text) else { return nil }
        let letters = expr.symbols
        guard let x = letters.count == 1 ? letters.first! : (letters.contains("x") ? "x" : nil), let form = PolynomialForm(Simplify.expand(Simplify.run(expr)), in: x), form.degree >= 1 else { return nil }
        return (Simplify.expand(Simplify.run(expr)), x)
    }

    /// Takes the sentences that say what f(x) is.
    private mutating func takeFunctions() {
        let head = #"(?:the )?(?:(?:cubic |quadratic |quartic )?(?:function|polynomial|expression|cubic|quadratic|quartic)s?,? )?(?:[a-zA-Z](?:\([a-z]\))? )?(?:is |are )?(?:defined |given )?(?:by |as |that )?"#
        sentences = sentences.filter { sentence in
            guard let found = Self.whole(head + #"([a-zA-Z])\(([a-z])\) ?[=≡] ?([^=]+?)(?:,? (?:for all (?:real )?(?:values of )?[a-z]|[a-z] ?∈ ?ℝ|for [a-z] ?∈ ?ℝ))?"#, sentence),
                  functions[found[1]] == nil, let rule = exactMaths(found[3]), rule.contains(found[2]) else { return true }
            functions[found[1]] = (found[2], rule)
            return false
        }
        // (The function was all there was: nothing was asked.)
    }

    /// What's asked for by name: "the value of k", "the values of a and b", "p". Nil unless that's all it asks.
    func names(in ask: String) -> [String]? {
        guard let found = Self.whole(#"(?:find|work out|calculate|determine|state|write down|deduce|what (?:is|are)|show how to find)(?: (?:the )?(?:two |both |set of |exact )?(?:possible )?values?(?: of)?)?(?: (?:each of )?the (?:constants?|unknowns?|integers?|numbers?|letters?))? ([a-zA-Z])(?:(?:, (?:the value of )?([a-zA-Z]))?(?:, ([a-zA-Z]))?(?:, ([a-zA-Z]))?,? and (?:the values? of )?(?:the constant )?([a-zA-Z]))?"#, ask) else { return nil }
        return found[1...5].filter { !$0.isEmpty }
    }

    /// The values that are of the kind the question says the letter is.
    func allowed(_ values: [Expr], for name: String) -> [Expr] {
        values.filter { value in
            guard let v = value.evaluate() else { return true }
            if positive.contains(name), v <= 0 { return false }
            if negative.contains(name), v >= 0 { return false }
            if nonZero.contains(name), abs(v) < 1e-12 { return false }
            if whole.contains(name), value.number?.rational?.isInteger != true { return false }
            return true
        }
    }
}
