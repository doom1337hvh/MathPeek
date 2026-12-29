import Foundation

/// Integration asked in words: an integral with conditions or a form to give it in, a limit or a constant to find,
/// areas under and between curves, volumes turned round the x-axis. (Areas estimated with trapeziums, iteration
/// and roots are in `NumericalMethods`, differential equations in `DifferentialEquations`.)
///
/// Every number and every word of the question has to be used or known to change nothing. A question that names one
/// of these things and can't be worked out in full gets no answer at all, rather than an answer to part of it.
enum CalculusQuestions {
    enum Outcome: Sendable {
        case answer(Problem)
        /// The question is one of these, and there's something in it that isn't understood.
        case nothing
    }

    private static let known = Memo<Outcome?>()

    static func read(_ text: String) -> Outcome? {
        // Anything else isn't looked at any further: this runs on every question there is.
        guard text.count < 1500, text.contains("∫") || text.range(of: #"integra|trapezi|simpson|ordinate|raphson|\barea\b|volume|d ?(?:²|\^?2)? ?[a-zA-Zθ] ?/ ?d ?[a-z]|f ?['′’] ?\(|n ?\+ ?1|ₙ₊₁|\broot\b|\bsolution\b|\bradians\b|gradient|velocity|displacement|(?<![\w/])[av] ?= ?.*(?<![a-z])t(?![a-z])|\] ?[₀-₉_^]|mean value|differential eq|\brate\b.{0,90}\bproportional"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        return known.value(for: text) { MathSettings.$angles.withValue(.radians) { work(text) } }
    }

    /// Of the lines handed over, those of the question the pointer is in: from the number at the start of one to the
    /// number at the start of the next. (`near` is the line pointed at.)
    static func own(_ text: String, near: String?) -> String {
        let lines = text.split(separator: "\n").map(String.init)
        let number = #"^\s*(?:Q(?:uestion)? ?\d{1,2}\b[.:)]?|\(?\d{1,2}\)|\d{1,2}\.(?!\d))(?= |$|[∫√A-Za-z(])"#
        guard lines.count > 1 else { return text }
        let at = near.flatMap { near in lines.firstIndex { near.hasSuffix($0) || $0.hasSuffix(near) } } ?? 0
        // (Marks, "(3)", aren't the number of a question.)
        var starts = lines.indices.filter { lines[$0].range(of: number, options: .regularExpression) != nil && lines[$0].range(of: #"^\s*\(\d{1,2}\)\s*$"#, options: .regularExpression) == nil }
        // One integral under another, each whole, are two questions even with no numbers.
        starts += lines.indices.dropFirst().filter { lines[$0].range(of: #"^\s*∫"#, options: .regularExpression) != nil && isWhole(lines[$0]) && isWhole(lines[$0 - 1]) && !starts.contains($0) }
        guard !starts.isEmpty else { return text }
        starts.sort()
        let first = starts.last { $0 <= at } ?? 0, last = starts.first { $0 > at } ?? lines.count
        return lines[first..<last].joined(separator: "\n")
    }

    /// A line that's an integral to be worked out and nothing else: "∫ x²eˣ dx", "Integrate 4x³ + 3x² − 7".
    private static func isWhole(_ line: String) -> Bool {
        if line.contains("∫") { return isOnlyAnIntegral(line) }
        guard let told = line.range(of: #"^\W*(?:\w{1,3}[.)] ?)?integrate "#, options: [.regularExpression, .caseInsensitive]) else { return false }
        return IntegralReading.expression(String(line[told.upperBound...])) != nil
    }

    /// The integral itself, where that's all the lines are but for stray numbers: a question's number, its marks.
    static func isOnlyAnIntegral(_ text: String) -> Bool {
        let lines = text.split(separator: "\n").map(String.init).filter { $0.range(of: #"^\s*[\[(]?\s*\d{0,2}\s*(?:m[a-z]{0,4})?\s*[\])]?[.]?\s*$"#, options: .regularExpression) == nil }
        guard lines.count == 1, let line = lines.first else { return false }
        return line.contains("∫") ? IntegralReading.found(in: Array(line)) != nil : line.range(of: #"^\W*(?:\w{1,3}[.)] ?)?integrate\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func problem(_ text: String) -> Problem? {
        if case .answer(let problem)? = read(text) { return problem }
        return nil
    }

    private static func work(_ input: String) -> Outcome? {
        let q = prepared(input)
        let has = { (pattern: String) in q.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        // "Write down an integral for the area" wants it written, not worked out.
        if has(#"\b(?:write(?: down)?|give|state|set up|form|obtain|express\b[^.;]{0,60}\bas) (?:an?|the) (?:definite |single )?integral\b(?! of [^ ]*[\dx(/^²³⁴⁵√])|\ban integral (?:for|that|which|to represent|representing)\b"#), !has(#"\bintegral (?:for|that|which)\b[^.;]*[.;,]? (?:and|hence)\b"#) { return .nothing }
        if has(#"trapezi(?:um|al) rule|trapezoid(?:al)? rule|simpson'?s|mid-?ordinate|\b(?:\d+|one|two|three|four|five|six|eight|ten) (?:equal(?:ly spaced)? )?trapezi(?:a|ums)\b"#),
           let outcome = NumericalMethods.slices(q) { return outcome }
        if has(#"raphson"#) { return NumericalMethods.newton(q) }
        if let outcome = NumericalMethods.iteration(q) { return outcome }
        if has(#"\brotat|\brevol|\bvolume"#), let outcome = volume(q) { return outcome }
        if has(#"\barea\b"#), has(#"(?<![\w/'])x ?= ?[^.;,=]*(?<![a-z])[tθ](?![a-z])"#), let outcome = parametric(q) { return outcome }
        if has(#"\barea\b"#), has(#"\bfind (?:the )?(?:exact |possible )?(?:values? of )?(?:the )?(?:constant )?[a-z]\b(?! ?[=(])"#), let outcome = areaLetter(q) { return outcome }
        if has(#"\barea\b|\bregion\b"#), let outcome = area(q) { return outcome }
        if has(#"d(?:²|\^?2)?[a-zA-Zθ]/d[a-z]|[a-z]'\(|gradient|\brate\b.{0,90}\bproportional"#), let outcome = DifferentialEquations.read(q) { return outcome }
        if has(#"\bmean value\b|\baverage value\b"#), let outcome = mean(q) { return outcome }
        if has(#"velocity|displacement|(?<![\w/'])[av] ?= ?"#), let outcome = motion(q) ?? travelled(q) { return outcome }
        if has(#"\broot\b|\bsolution\b|change of sign|\bsolve\b.*\bradians\b"#), let outcome = NumericalMethods.root(q) { return outcome }
        if q.contains("]"), let outcome = bracket(q) { return outcome }
        if q.contains("∫") || has(#"\bintegrate\b|\bintegral\b"#) { return integral(q) }
        return nil
    }

    // MARK: The words

    /// The question on one line, without its labels and marks, the signs written one way.
    static func prepared(_ input: String) -> String {
        var lines: [String] = []
        // Under "Integrate the following", each line of maths is one by itself.
        let isListed = !input.contains("∫") && input.range(of: #"\bintegrat|\bintegrals?\b|\banti-?derivative"#, options: [.regularExpression, .caseInsensitive]) != nil
        for line in input.split(separator: "\n") {
            var text = String(line.map { $0 == "п" ? "π" : Parser.lookalikes[$0] ?? $0 })
            for (from, to) in [("¦", " "), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("\t", " "), ("′", "'"), ("ʹ", "'"), ("’", "'"), ("−", "-"), ("–", "-"), ("⩽", "≤"), ("⩾", "≥"), ("<=", "≤"), (">=", "≥"), ("𝑑", "d"), ("ƒ", "f")] {
                if text.contains(from) { text = text.replacingOccurrences(of: from, with: to) }
            }
            // "Question 5", "5.", "(b)", "5 (b) (ii)" in front, and "(3)", "[4 marks]" after.
            text = text.replacingOccurrences(of: #"^\s*(?:(?:Q|Question) ?\d{1,2}[.:)]? ?|\d{1,2}[.)] ?|\(\d{1,2}\) +(?=\S)|\d{1,2} +(?=\(|[A-Z][a-z]))"#, with: "", options: .regularExpression)
            text = text.replacingOccurrences(of: #"^\s*(?:\(?(?:[a-h]|i{1,3}|iv|v|vi)\) ?){1,2}(?=\S)"#, with: "", options: .regularExpression)
            text = text.replacingOccurrences(of: #"\s*(?:[\[(] ?\d{1,2} ?marks? ?[\])]|\[ ?\d{1,2} ?\]|(?:^|(?<=[\s.?]))\(\d{1,2}\))\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            // The same labels further along: "… in partial fractions. (ii) Hence find …".
            text = text.replacingOccurrences(of: #"(?<=[.?;:)\]] )\((?:[a-h]|i{1,3}|iv|v)\) ?(?=[A-Z∫])"#, with: "", options: .regularExpression)
            // The name of a picture, by itself under it, says nothing.
            if text.range(of: #"^\(?(?:(?:Figure|Fig\.?|Diagram) ?\d{0,2}|(?:Diagram )?[Nn]ot (?:drawn )?(?:accurately drawn|accurate|to scale)|(?:Diagram )?NOT (?:accurately drawn|to scale))\)?\.?$"#, options: .regularExpression) != nil { continue }
            // "Figure 2 shows a sketch of the curve …", "shown shaded in Figure 1": what's said about it is what counts.
            text = text.replacingOccurrences(of: #"\b(?:Figure|Fig\.?|Diagram) ?\d{1,2} (?:shows|illustrates|is)(?= )(?: part of)?(?: (?:a |the )?(?:sketch|graph|diagram|plot) of)?(?: part of)?"#, with: "", options: .regularExpression)
            text = text.replacingOccurrences(of: #",? ?\(?(?:(?:which is|as|and is|see|is) )?(?:(?:shown|shaded|drawn|sketched|illustrated|seen|marked)(?: shaded)? )?(?:in|on) (?:Figure|Fig\.?|Diagram) ?\d{1,2}\b\)?(?:, ?(?=is |and |are ))?"#, with: " ", options: .regularExpression)
            text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            if !text.isEmpty { lines.append(text) }
        }
        // A line that starts with a formula is a line of its own; any other carries the sentence on.
        var all = ""
        for line in lines {
            let isFormula = line.range(of: #"^(?:[a-zA-Z] ?(?:_?[₀₁0-9ₙ]\S*)? ?(?:\( ?[a-z] ?\))? ?=|∫|d[a-zA-Z] ?/)"#, options: .regularExpression) != nil
            let isApart = isFormula || (isListed && isBare(line) && all.last.map { !"+-*/×÷·(=,".contains($0) } ?? false && !"+*/×÷·)=".contains(line.first ?? " ") && !(line.first == "-" && isBare(all)))
            all += all.isEmpty ? line : (isApart ? " ; " : " ") + line
        }
        return all.replacingOccurrences(of: #"\bd ?([a-zA-Zθ]) ?/ ?d ?([a-zθ])(?![a-z])"#, with: "d$1/d$2", options: .regularExpression)
            .replacingOccurrences(of: #"\b([xy])[ -]axis"#, with: "$1-axis", options: .regularExpression)
            .replacingOccurrences(of: #"\bthe axes\b|\bthe co-?ordinate axes\b|\bboth axes\b"#, with: "the x-axis and the y-axis", options: .regularExpression)
    }

    /// Whether a line is an expression and nothing else: no words, and no equals sign.
    private static func isBare(_ line: String) -> Bool {
        line.range(of: #"[\da-zθ]"#, options: .regularExpression) != nil && line.range(of: #"[=<>≤≥?:]"#, options: .regularExpression) == nil
            && line.replacingOccurrences(of: #"(?:arc)?(?:sin|cos|tan|cosec|sec|cot|ln|log|exp|sqrt)"#, with: " ", options: .regularExpression).range(of: #"[A-Za-z]{3,}|\b(?:of|to|in|is|at|by|on|or|if)\b"#, options: .regularExpression) == nil
    }

    /// Words that ask, or say how to set an answer out, and never change what it is.
    static let common: Set<String> = [
        "the", "a", "an", "of", "to", "for", "and", "or", "in", "on", "at", "by", "with", "from", "that", "this", "it", "its", "is", "are", "be", "as", "where", "which", "when", "then", "so", "if",
        "find", "calculate", "work", "out", "consider", "finding", "evaluate", "determine", "compute", "obtain", "write", "down", "show", "give", "given", "giving", "using", "use", "hence", "otherwise", "must", "you", "your", "what", "please",
        "answer", "answers", "value", "values", "exact", "working", "all", "clearly", "full", "detailed", "reasoning", "question", "solutions", "relying", "entirely", "calculator", "technology", "acceptable", "not_",
        "equation", "equations", "constant", "constants", "integer", "integers", "rational", "real", "number", "numbers", "simplest", "simplified", "simplify", "simplifying", "prove", "form", "fully", "term", "terms", "each", "possible", "simply", "also", "now",
        "function", "expression", "algebraic", "algebraically", "integration", "calculus", "method", "standard", "result", "results", "following", "stages", "should", "need", "any", "steps", "ie", "eg", "accurate", "correct", "appropriate", "unit", "units", "square", "defined", "part", "follows", "it's",
    ]

    static let numberWords: [String: Int] = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "twelve": 12]

    static func count(_ word: String) -> Int? { Int(word) ?? numberWords[word.lowercased()] }

    /// How the answer is to be given.
    struct Form {
        var places: Int?
        var figures: Int?
        /// "3 decimal places", as it's said.
        var said = ""
        var isExact = false
        var isFraction = false
        var isDecimal = false
        /// a + b ln 2, as written.
        var shape: String?
        var isRounded: Bool { places != nil || figures != nil }

        /// Rounded, with the noughts that say how far.
        func rounded(_ value: Double) -> String? {
            guard value.isFinite else { return nil }
            var shown: String
            if let places {
                shown = String(format: "%.\(places)f", (value * pow(10, Double(places))).rounded() / pow(10, Double(places)))
            } else if let figures {
                guard value != 0 else { return "0" }
                let size = Double(String(format: "%.\(figures - 1)e", value)) ?? value
                let left = Int(floor(log10(abs(size)))) + 1
                shown = String(format: "%.\(max(figures - left, 0))f", size)
            } else { return nil }
            if shown.allSatisfy({ "-0.".contains($0) }) { shown = shown.replacingOccurrences(of: "-", with: "") }
            return shown.replacingOccurrences(of: "-", with: "−")
        }
    }

    /// Takes out whatever says how the answer is to be given.
    static func form(_ q: inout Accounted) -> Form {
        var form = Form()
        let count = #"(\d{1,2}|one|two|three|four|five|six)"#
        let lead = #"(?:,? ?(?:and )?(?:giv(?:e|ing)|writ(?:e|ing)|stat(?:e|ing)|express(?:ing)?|leav(?:e|ing)) (?:all )?(?:your |the |each |its )?(?:final )?(?:answers?|values?(?: of (?:x|the root))?|it|roots?|solutions?|coordinates?|them)? ?(?:each )?)?(?:,? ?(?:correct|rounded|accurate|exact|both|each|all),? )*"#
        if let found = q.take(lead + #"(?:to|in) "# + count + #" ?(?:d\.? ?p\b\.?|dec(?:imal)?\.? places?\b|places of decimals)"#), let n = CalculusQuestions.count(found[1]), n < 11 {
            (form.places, form.said) = (n, "\(n) decimal place\(n == 1 ? "" : "s")")
        } else if let found = q.take(lead + #"(?:to|in) "# + count + #" ?(?:s\.? ?f\b\.?|sig(?:nificant)?\.? ?fig(?:ure)?s?\b\.?)"#), let n = CalculusQuestions.count(found[1]), n > 0, n < 11 {
            (form.figures, form.said) = (n, "\(n) significant figure\(n == 1 ? "" : "s")")
        } else if q.take(lead + #"to the nearest (?:whole number|integer|unit)\b"#) != nil {
            (form.places, form.said) = (0, "the nearest whole number")
        }
        if let found = q.take(#"(?:,? ?(?:and )?(?:giv(?:e|ing)|writ(?:e|ing)|express(?:ing)?|leav(?:e|ing)) (?:your |the )?(?:final )?(?:answers?|it) )?in the form ([^,.;:?]*?(?:\d\.\d[^,.;:?]*?)?)(?=(?:,| )(?:where|giving|and give)\b|[.;,?]|$| to be| and find| stating)"#) {
            form.shape = found[1].trimmingCharacters(in: .whitespaces)
            q.take(#",? ?(?:where|with|and|stating the values? of|and (?:find|state) the values? of(?: the constants?)?) (?:[a-zA-Z](?:, | and |,)?){1,5}(?![\w(]| ?=)(?: ?(?:are|is|being) )?(?:both |all )?(?:an? )?(?:exact |positive |rational |real |non-zero )*(?:integers?|constants?|numbers?|fractions?|prime numbers?|prime)?(?: (?:to be|which are to be|that you should|you should) (?:found|determined|find|stated))?"#, cased: true)
        }
        if q.take(#"(?:,? ?(?:and )?(?:giv(?:e|ing)|leav(?:e|ing)|writ(?:e|ing)) (?:your |the )?(?:final )?(?:answers?|it) )?(?:in (?:an )?exact(?: surd| simplified)? form|exactly(?! (?:one|two|three|once|twice|\d))|in surd form|as an exact value)\b"#) != nil || q.has(#"\bexact\b"#) { form.isExact = true }
        // "in terms of e", "in terms of π and ln 2": exact, and with those in it.
        if q.take(#"(?:,? ?(?:and )?(?:giv(?:e|ing)|leav(?:e|ing)|writ(?:e|ing)|express(?:ing)?) (?:your |the )?(?:final )?(?:answers?|it) )?in terms of (?:e|π|ln ?\d+|√\d+)(?:(?:,| and|, and) (?:e|π|ln ?\d+|√\d+))*(?![\w(])"#, cased: true) != nil { form.isExact = true }
        if q.take(#"(?:,? ?(?:and )?(?:giv(?:e|ing)|leav(?:e|ing)|writ(?:e|ing)) (?:your |the )?(?:final )?(?:answers?|it) )?as an? (?:single |simplified |exact |improper )*fraction(?: in its (?:simplest form|lowest terms))?\b"#) != nil { form.isFraction = true }
        if q.take(#"(?:,? ?(?:and )?(?:giv(?:e|ing)|leav(?:e|ing)|writ(?:e|ing)) (?:your |the )?(?:final )?(?:answers?|it) )?as an? (?:exact )?decimal\b"#) != nil { form.isDecimal = true }
        q.take(#"(?:,? ?(?:and )?(?:giv(?:e|ing)|leav(?:e|ing)|writ(?:e|ing)|simplify(?:ing)?|express(?:ing)?) (?:your |the |each )?(?:final )?(?:answers?|it|terms?|coefficients?)? ?)?(?:in (?:its|their|the|a)? ?(?:simplest|most simplified|fully simplified|simplified) form|as simply as possible|in its lowest terms|in simplest form)"#)
        q.take(#"\bshow(?:ing)? (?:all )?(?:your |the |detailed |each |full )*(?:stages of (?:your )?working|working|steps?|reasoning|method)(?: clearly)?"#)
        q.take(#"\bin this question you must show[^.]*"#)
        q.take(#"\bsolutions (?:relying (?:entirely )?on|based (?:entirely )?on)[^.]*not acceptable"#)
        return form
    }

    /// The answer as a problem worked out in words.
    static func made(_ question: String, _ answers: [MathLine], _ steps: [Step], approximation: String? = nil, note: String? = nil, decimals: Bool = false) -> Outcome {
        func radians(_ line: MathLine) -> MathLine { MathLine(parts: line.parts.map(Integration.inRadians), relation: line.relation, suffix: line.suffix) }
        let question = question.replacingOccurrences(of: "/", with: "∕")
        var problem = Problem(kind: .worded(question: question, answers: answers.map(radians)), text: question, usesDecimals: decimals, angles: .radians)
        problem.lead = steps.map { step in var step = step; step.lines = step.lines.map(radians); return step }
        problem.approximation = approximation
        problem.note = note
        return .answer(problem)
    }

    /// One value, given the way it's asked for. Nil if it can't be.
    static func told(_ question: String, _ value: Expr, _ form: Form, _ steps: [Step], name: String? = nil, note: String? = nil, decimals: Bool = false, suffix: String? = nil) -> Outcome? {
        guard let size = value.evaluate(), size.isFinite else { return nil }
        func line(_ e: Expr, _ relation: String = "=") -> MathLine { name.map { MathLine(.symbol($0), e, relation: relation, suffix: suffix) } ?? MathLine(e, relation: relation, suffix: suffix) }
        if form.isRounded {
            guard let shown = form.rounded(size) else { return nil }
            let steps = steps + [Step("Round it", "To \(form.said).", [MathLine(value.number == nil ? value : .number(.real(size)), .symbol(shown), relation: "≈")])]
            // (Both the exact value and a rounded one, where both are asked for.)
            if form.isExact { return made(question, [line(value)], steps, approximation: "≈ " + shown, note: note) }
            return made(question, [line(.symbol(shown), exactly(value, shown) ? "=" : "≈")], steps, note: note)
        }
        var value = value
        if let shape = form.shape {
            guard let shaped = shaped(value, shape) else { return nil }
            value = shaped
        }
        if form.isFraction, value.number?.rational == nil { return nil }
        let (shown, approximation) = Engine.presentNumber(value, decimals: (decimals && !form.isExact && !form.isFraction && form.shape == nil) || form.isDecimal)
        if case .number(.real(let number)) = shown {
            // Not exact: as many figures as are any use.
            if form.isExact || form.shape != nil { return nil }
            let rounded = Integration.rounded(number, figures: 6)
            return made(question, [line(.number(.real(rounded)), abs(rounded - number) < 1e-10 ? "=" : "≈")], steps, note: note)
        }
        return made(question, [line(shown)], steps, approximation: approximation, note: note)
    }

    private static func exactly(_ value: Expr, _ shown: String) -> Bool {
        guard value.number?.rational != nil || value.number?.integer != nil, let size = value.evaluate(), let said = Double(shown.replacingOccurrences(of: "−", with: "-")) else { return false }
        return abs(size - said) < 1e-12
    }

    /// The value rewritten to fit "a + b ln 2", "ln k", "p e² + q". Nil where it isn't clear that it fits.
    private static func shaped(_ value: Expr, _ shape: String) -> Expr? {
        let plain = IntegralReading.flat(shape).replacingOccurrences(of: " ", with: "")
        let logs = plain.components(separatedBy: "ln").count - 1
        let terms: [Expr] = if case .add(let parts) = value { parts } else { [value] }
        func isLog(_ e: Expr) -> Bool { if case .function(.ln, _) = Simplify.splitCoefficient(e).1 { true } else { false } }
        let logTerms = terms.filter(isLog), others = terms.filter { !isLog($0) }
        // (A form with a π, a root or an e in it is for an answer that has one.)
        let shown = Format.text(value)
        for sign in ["π", "√", "e"] where plain.contains(sign) != shown.contains(sign) { return nil }
        if logs == 0 { return logTerms.isEmpty && !(value.number?.isExact == false) ? value : nil }
        guard !logTerms.isEmpty else { return nil }
        if logs == 1 {
            guard logTerms.count == 1 else { return nil }
            let (k, log) = Simplify.splitCoefficient(logTerms[0])
            guard case .function(.ln, let inside) = log, let base = inside.number?.rational, let times = k.rational else { return nil }
            // "a + ln b": the number in front goes in as a power.
            if plain.range(of: #"(?:^|[+-])ln"#, options: .regularExpression) != nil {
                guard times.isInteger, let power = base.power(times.numerator) else { return nil }
                return Simplify.add(others + [.function(.ln, .number(.exact(power)))])
            }
            // "a + b ln 2": it has to be that log.
            if let said = IntegralReading.groups(#"ln\(?(\d+)\)?"#, in: plain), let wanted = Int(said[1]), base != Rational(wanted) {
                guard base.isInteger, let power = Self.power(of: wanted, giving: base.numerator) ?? Self.power(of: base.numerator, giving: wanted).flatMap({ Rational(1) / $0 }), let scaled = times * power else { return nil }
                return Simplify.add(others + [Simplify.run(.number(.exact(scaled)) * .function(.ln, .integer(wanted)))])
            }
            return value
        }
        // "a ln 2 + b ln 3": taken apart into just those.
        guard let regex = Patterns.expression(pattern: #"ln\(?(\d+)\)?"#) else { return nil }
        let wanted = regex.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)).compactMap { Range($0.range(at: 1), in: plain).flatMap { Int(plain[$0]) } }
        guard wanted.count == logs, let split = Integration.split(logTerms, into: wanted) else { return nil }
        return Simplify.add(others + split)
    }

    /// n where wanted^n is the number.
    private static func power(of base: Int, giving number: Int) -> Rational? {
        guard base > 1, number > 1 else { return nil }
        for n in 1...12 { if Rational(base).power(n) == Rational(number) { return Rational(n) } }
        return nil
    }

    // MARK: An integral

    private static let integralWords: Set<String> = common.union(["integral", "integrals", "integrate", "definite", "indefinite", "substitution", "suitable", "parts", "partial", "fractions", "respect", "integrand", "limits", "careful", "general", "first", "divide", "dividing", "identity", "trigonometric", "identities", "division", "denominator", "numerator", "splitting", "i", "such", "two", "possible", "functions", "expressions", "these", "both", "below", "antiderivative", "anti-derivative"])

    static func integral(_ text: String) -> Outcome? {
        var q = Accounted(text)
        var early: Form?
        if !text.contains("∫") {
            early = form(&q)
            var others: [String] = []
            guard named(&q, &others) else {
                // (An order to integrate something that isn't understood: nothing else that can be done with it is an answer.)
                return q.has(#"(?:^|[.;:,] ?)(?:hence,? )?integrate\b|\b(?:find|evaluate|work out|calculate|determine|write down) (?:each of )?(?:the|an) (?:following )?(?:(?:in)?definite |general )?(?:integrals?|anti-?derivatives?)\b"#) ? .nothing : nil
            }
            if !others.isEmpty { return listed(q, others, early ?? Form()) }
        }
        // Every integral in the question, with what it's said to equal.
        var sums: [(sum: IntegralReading.Sum, value: String?)] = []
        while q.c.contains("∫") {
            guard sums.count < 4, let sum = IntegralReading.sum(in: q.c) else { return nil }
            q.c = Array(q.c[..<sum.range.lowerBound]) + Array(" ∮ ") + Array(q.c[sum.range.upperBound...])
            var value: String?
            if q.has(#"∮ ?= ?[^\s?._]"#), let found = q.takeMaths(after: #"∮ ?= ?"#) { value = found.written } else { q.take(#"∮(?: ?= ?[?_….]*)?"#) }
            sums.append((sum, value))
        }
        var form = early ?? form(&q)
        var template: Expr?, wantsLetters = false
        // "= a + b ln 2, where a and b are integers to be found": what it equals is the form of the answer, not the answer.
        if let value = sums.first?.value, sums.count == 1, form.shape == nil, let said = IntegralReading.expression(value), !said.symbols.isEmpty,
           sums[0].sum.terms.allSatisfy({ $0.integral.isDefinite && ($0.integral.integrand?.symbols ?? []).isDisjoint(with: said.symbols) && [$0.integral.from, $0.integral.to].allSatisfy { ($0?.symbols ?? []).isDisjoint(with: said.symbols) } }) {
            template = said
            let letters = said.symbols.sorted(), any = "(?:" + letters.joined(separator: "|") + ")", list = any + "(?:(?:,| and|, and) ?" + any + ")*"
            form.shape = value
            sums[0].value = nil
            q.take(",? ?(?:where|and|for|with|given that) (?:the )?(?:constants? |integers? |numbers? )?\(list)(?: ?(?:are|is|being|∈ ?[ZQRℤℚℝ]))?(?: (?:both |all )?(?:an? )?(?:exact |positive |rational |real |non-zero |prime )*(?:integers?|constants?|numbers?|fractions?|primes?))?(?: (?:to be|which are to be|that you should|you should|whose values? (?:are|is) to be) (?:found|determined|find|stated))?", cased: true)
            wantsLetters = q.take("(?:,? ?(?:and )?(?:[Ff]ind|finding|stating|state|giving|[Ww]ork out|[Cc]alculate|[Dd]etermine) )?(?:the )?(?:exact )?(?:values? of (?:the )?(?:constants? |integers? )?\(list)|(?<=ind |ate |ine )\(list))(?: to be found)?(?![\\w(])", cased: true) != nil
        }
        // "Given that sin² x ≡ (1 − cos 2x)∕2": how it's to be done. It has to be true.
        let before = q
        if let (a, b) = q.takePair(#"\b(?:[Gg]iven|[Uu]se|[Uu]sing)(?: that)?(?: the)?(?: (?:fact that|identity|trigonometric identity|trig identity|formula|result))* "#, #" ?(?:≡|=) ?"#, ""), let left = IntegralReading.expression(a), let right = IntegralReading.expression(b), left.containsTrig, left.symbols.count == 1, left.symbols == right.symbols {
            guard let x = left.symbols.first, Integration.isSame(left, right, x) else { return .nothing }
        } else { q = before }
        q.take(#"\b(?:the |a )?function [fgh] (?:is )?(?:(?:given|defined) )?(?:by|where|such that)\b"#)
        // Functions given by name: "y = 3x² + 5 … ∫ y dx", "f(x) = … ∫₀² f(x) dx".
        var given: [String: Expr] = [:]
        let isNamed = sums.contains { $0.sum.terms.contains { $0.integral.integrand == nil } }
        if isNamed {
            while let found = q.takeMaths(after: #"(?<![\w/'])(y|[fgh]) ?(?:\( ?[xt] ?\))? ?= ?"#, cased: true) {
                guard let body = IntegralReading.expression(found.written), given[found.groups[1]] == nil else { return .nothing }
                given[found.groups[1]] = body
            }
        }
        // "for x > 0", "where a > 1", "k is a positive constant"
        var conditions: [Condition] = []
        while let found = q.take(#"(?:,? ?(?:where|for|given that|given|and|with|such that) )?(?<![\w)])([a-zθ]) ?(>|<|≥|≤|≠) ?(-?\d+(?:\.\d+)?(?:/\d+)?|-?π(?:/\d)?)(?![\w)])"#) {
            guard let limit = IntegralReading.expression(found[3])?.evaluate() else { return .nothing }
            conditions.append(Condition(letter: found[1], relation: found[2], value: limit))
        }
        while let found = q.take(#"(?:,? ?(?:where|given that|and) )?(?:the )?(?<![\w)])([a-z]) (?:is|are) (?:a |an )?(positive |negative |non-zero |real )?(?:constant|integer|number)"#) ?? q.take(#"\bthe (positive |negative |non-zero )?constant ([a-z])(?![a-z'])"#, cased: true).map({ [$0[0], $0[2], $0[1]] }) {
            if found[2].hasPrefix("positive") { conditions.append(Condition(letter: found[1], relation: ">", value: 0)) }
            if found[2].hasPrefix("negative") { conditions.append(Condition(letter: found[1], relation: "<", value: 0)) }
            if found[2].hasPrefix("non") { conditions.append(Condition(letter: found[1], relation: "≠", value: 0)) }
        }
        if isNamed, given.isEmpty { return linear(sums, &q, form) }
        guard let first = sums.first else { return nil }
        var terms: [(times: Expr, integrand: Expr, integral: IntegralReading.Integral)] = []
        for term in first.sum.terms {
            guard let integrand = term.integral.integrand ?? filled(term.integral, given) else { return .nothing }
            terms.append((term.times, integrand, term.integral))
        }
        // The way it's to be done, where that's said.
        var substitution: (letter: String, inner: Expr)?
        if let found = q.takeMaths(after: #"(?:by )?(?:us(?:e|ing)|with|making|make|by) (?:the|a) substitution ([a-zθ])(?:²|\^2)? ?= ?"#) {
            guard let inner = IntegralReading.expression(found.written) else { return .nothing }
            if !found.groups[0].contains("²"), !found.groups[0].contains("^") { substitution = (found.groups[1], inner) }
        }
        q.take(#"\b(?:by )?(?:using |use )?integration by parts(?: twice)?\b|\b(?:by )?(?:using |use )?partial fractions\b"#)
        // "Express … in partial fractions. Hence find ∫ …": the same fraction, split on the way.
        var note: String?
        if q.has(#"\b(?:express|write|split)\b[^.]*§"#) || q.has(#"\b(?:express|write|split) "#), let found = q.takeMaths(after: #"\b(?:express|write|split|decompose) "#, then: #"(?:as |in |into |using |as the sum of )*§"#) {
            guard let fraction = IntegralReading.expression(found.written), terms.count == 1, Integration.isSame(fraction, terms[0].integrand, terms[0].integral.variable),
                  let split = Integration.splitFraction(fraction, terms[0].integral.variable) else { return .nothing }
            note = "In partial fractions: \(Format.text(split))."
        }
        // "Given that y = 2x⁵ + 6∕√x, find (a) dy/dx (b) ∫ y dx": the first is the easy half, given as a note.
        if let y = given["y"], q.take(#"(?:\(?[a-z]\) ?)?dy/dx(?: ?(?:,|and|;))?(?: \(?[a-z]\))?"#) != nil { note = "dy∕dx = \(Format.text(Calculus.tidy(Calculus.derivative(y, terms[0].integral.variable))))" }
        q.take(#"with respect to [a-zθ]\b"#)
        let unknown = Set(terms.flatMap { term in term.integrand.symbols.union(term.integral.from?.symbols ?? []).union(term.integral.to?.symbols ?? []).subtracting([term.integral.variable, "∞"]) })
        for letter in unknown { q.take("(?:,? ?(?:and )?(?:giving|give|express|expressing|leaving) (?:your |the )?(?:answer|result|it) )?\\bin terms of \(letter)(?![\\w'(])", cased: true) }
        for letter in unknown { while q.take("\\b(?:values? of|find|for|constant|limit) \(letter)(?![\\w'])", cased: true) != nil {} }
        q.take(#"\b(?:where |and )?\+? ?[cC] is (?:a|an|the)?(?: arbitrary)? constant(?: of integration)?\b"#)
        q.take(#"\b(?:[yAIVR]|area|volume) ?= ?(?=§)"#)
        guard q.isDone(integralWords.union(["area"])) || q.isDone(integralWords) else { return q.has(#"∫|§"#) && isPlainInstruction(q) ? nil : .nothing }
        guard !q.has(#"\barea\b"#) || text.range(of: #"\barea ?= ?∫"#, options: [.regularExpression, .caseInsensitive]) != nil else { return .nothing }

        if sums.count > 1 { return .nothing }
        let letters = terms.reduce(into: Set<String>()) { set, term in
            set.formUnion(term.integrand.symbols.subtracting([term.integral.variable]))
            for limit in [term.integral.from, term.integral.to].compactMap({ $0 }) { set.formUnion(limit.symbols.subtracting(["∞"])) }
        }
        if let written = first.value, !letters.isEmpty, terms.allSatisfy(\.integral.isDefinite), text.range(of: #"\bshow that\b"#, options: [.regularExpression, .caseInsensitive]) == nil {
            return constant(terms, written, letters, conditions, form)
        }
        guard conditions.allSatisfy({ condition in letters.contains(condition.letter) || terms.contains { $0.integral.variable == condition.letter } }) else { return .nothing }
        let outcome = worked(terms, value: sums[0].value, form, substitution, note, decimals: IntegralReading.isDecimal(text), text)
        if let template, wantsLetters || template.symbols.count == 1 { return outcome.flatMap { lettered($0, template) } ?? .nothing }
        return outcome
    }

    /// The letters asked for, once the value is known: k = 3 from ln k = ln 3, a = 2 and b = 3 from a + b ln 2.
    private static func lettered(_ outcome: Outcome, _ template: Expr) -> Outcome {
        guard case .answer(var problem) = outcome, case .worded(let question, let answers) = problem.kind, answers.count == 1, let value = answers[0].parts.last else { return .nothing }
        let letters = template.symbols.sorted()
        var found: [String: Expr] = [:]
        if letters.count == 1 {
            // (A square has two roots: which one is meant would have to be said.)
            guard let k = letters.first, let one = Integration.inverse(template, k, value, near: 1) else { return .nothing }
            if let other = Integration.inverse(template, k, value, near: -1), abs((other.evaluate() ?? 0) - (one.evaluate() ?? 0)) > 1e-9 { return .nothing }
            found[k] = Integration.tidyLogs(one)
        } else {
            // Each term goes with the letter in front of the same thing.
            var left = template, bases: [(String, Expr)] = []
            for letter in letters {
                guard let split = PolynomialForm(Simplify.expand(left), in: letter), split.degree == 1, split.coefficient(1).symbols.isEmpty else { return outcome }
                bases.append((letter, split.coefficient(1)))
                left = split.coefficient(0)
            }
            let rest = Simplify.run(value - left)
            for term in Integration.factorTerms(rest) {
                let fits = bases.compactMap { base -> (String, Expr)? in
                    let ratio = Simplify.run(term / base.1)
                    return ratio.number?.rational != nil ? (base.0, ratio) : nil
                }
                guard fits.count == 1, found[fits[0].0] == nil else { return outcome }
                found[fits[0].0] = fits[0].1
            }
            for (letter, _) in bases where found[letter] == nil { found[letter] = .zero }
        }
        var check = template
        for (letter, value) in found { check = check.substituting(letter, with: value) }
        guard let a = check.evaluate(), let b = value.evaluate(), abs(a - b) < 1e-7 * max(1, abs(b)) else { return .nothing }
        let lines = letters.compactMap { letter in found[letter].map { MathLine(.symbol(letter), $0) } }
        problem.kind = .worded(question: question, answers: lines)
        problem.lead += [Step("Compare it with \(Format.text(template))", "", [MathLine(template, value)] + lines)]
        problem.approximation = nil
        return .answer(problem)
    }

    /// Whether what's left over is only an order to integrate that isn't in the list: left to the rules for one sum.
    private static func isPlainInstruction(_ q: Accounted) -> Bool { false }

    struct Condition {
        var letter: String, relation: String, value: Double
        func holds(_ x: Double) -> Bool {
            switch relation {
            case ">": x > value
            case "<": x < value
            case "≥": x >= value - 1e-12
            case "≤": x <= value + 1e-12
            default: abs(x - value) > 1e-12
            }
        }
    }

    /// "Integrate 6x + 8 with respect to x", "the integral of 3x² + 2 between 1 and 2": written with its sign.
    /// (`others`: the rest of a list, each written with its sign too.)
    private static func named(_ q: inout Accounted, _ others: inout [String]) -> Bool {
        var variable: String?
        if let found = q.take(#",? ?with respect to ([a-zθ])\b ?:?"#) { variable = found[1] }
        var range = q.has(#"\bintegral from\b|\bintegral between\b"#) ? q.takeRange() : nil
        guard let found = q.takeMaths(after: #"\bintegrate\b(?: ?(?:the|this|these|each|all|both|of|following|functions?|expressions?|below|by|first|simplifying|expanding|§|[:;,.](?!\d)))* ?(?:[yf](?:\(x\))? ?= ?)?|\b(?:integral|anti-?derivative) (?:§ )?(?:of )(?:the (?:function|expression) )?(?:[yf](?:\(x\))? ?= ?)?|\bfollowing (?:(?:in)?definite )?integrals?(?: ?(?:§|[:;,.](?!\d)))* ?"#), IntegralReading.expression(found.written) != nil else { return false }
        if let differential = q.take(#"§ ?d([a-zθ])(?![a-z/])"#) { variable = differential[1] }
        if range == nil { range = q.takeRange() }
        let letters = IntegralReading.expression(found.written)?.symbols ?? []
        guard let x = variable ?? (letters.contains("x") ? "x" : (letters.count == 1 ? letters.first : nil)), letters.isEmpty || letters.contains(x) else { return false }
        let limits = range.map { "_(\($0.0))^(\($0.1))" } ?? ""
        while let more = q.takeMaths(after: #"§ ;(?: ?§)* ?(?:[yf](?:\(x\))? ?= ?)?"#) {
            guard others.count < 8, let e = IntegralReading.expression(more.written), e.symbols.isEmpty || e.contains(x) else { return false }
            others.append("∫\(limits) \(more.written) d\(x)")
        }
        q.c += Array(" ∫\(limits) \(found.written) d\(x)")
        return true
    }

    /// A list of things to integrate: each worked out by itself, and all of them or none.
    private static func listed(_ q: Accounted, _ others: [String], _ form: Form) -> Outcome {
        guard let first = q.text.range(of: "∫") else { return .nothing }
        var words = q
        words.c = Array(q.text[..<first.lowerBound])
        guard words.isDone(integralWords), !form.isRounded, form.shape == nil else { return .nothing }
        var answers: [MathLine] = [], steps: [Step] = []
        let all = [String(q.text[first.lowerBound...])] + others
        for (index, one) in all.enumerated() {
            guard case .answer(let problem)? = integral(one), case .worded(let question, let found) = problem.kind, problem.approximation == nil else { return .nothing }
            answers += found
            steps += problem.lead.enumerated().map { $0.offset == 0 ? Step("\(index + 1). \(question): \($0.element.title)", $0.element.explanation, $0.element.lines) : $0.element }
        }
        return made("each integral, in order", answers, steps, note: all[0].contains("∫_") ? nil : "C is any constant.")
    }

    /// The integrand with y or f(x) put in.
    private static func filled(_ integral: IntegralReading.Integral, _ given: [String: Expr]) -> Expr? {
        var text = integral.written
        var values: [String: Expr] = [:]
        for (index, name) in given.keys.sorted().enumerated() {
            let stand = ["P", "Q", "R", "S"][min(index, 3)]
            guard !text.contains(stand) else { return nil }
            let pattern = name == "y" ? #"(?<![a-zA-Z])y(?![a-zA-Z(])"# : "(?<![a-zA-Z])\(name) ?\\( ?\(integral.variable) ?\\)"
            text = text.replacingOccurrences(of: pattern, with: stand, options: .regularExpression)
            values[stand] = given[name]
        }
        guard !IntegralReading.isNamed(text, integral.variable), var e = IntegralReading.expression(text) else { return nil }
        for (stand, value) in values where e.contains(stand) { e = e.substituting(stand, with: value) }
        return e.symbols.isEmpty || e.contains(integral.variable) ? e : nil
    }

    private static func worked(_ terms: [(times: Expr, integrand: Expr, integral: IntegralReading.Integral)], value: String?, _ form: Form,
                               _ substitution: (letter: String, inner: Expr)?, _ note: String?, decimals: Bool, _ text: String) -> Outcome? {
        let single = terms[0], x = single.integral.variable
        guard terms.allSatisfy({ $0.integral.isDefinite == single.integral.isDefinite && $0.integral.variable == x }) else { return .nothing }
        func written(_ f: Expr, _ integral: IntegralReading.Integral, _ times: Expr) -> String {
            var limits = ""
            if let from = integral.from, let to = integral.to { limits = " from \(Format.text(from)) to \(Format.text(to))" }
            return (times.isOne ? "" : Format.text(times)) + "∫ " + (Format.text(f)) + " d\(x)" + limits
        }
        let question = terms.map { written($0.integrand, $0.integral, $0.times) }.joined(separator: " + ").replacingOccurrences(of: "+ −", with: "− ")
        if !single.integral.isDefinite {
            guard !form.isRounded else { return .nothing }
            let f = Simplify.run(.add(terms.map { .multiply([$0.times, $0.integrand]) }))
            guard let found = substitution.flatMap({ Integration.substituted(f, x, $0.inner, $0.letter) }) ?? Integration.antiderivative(f, x) else { return .nothing }
            if let value {
                // "= x³ + C": what it's said to be has to be it.
                guard let said = IntegralReading.expression(value.replacingOccurrences(of: #"[+] ?[cCkK] ?$"#, with: "", options: .regularExpression)), Integration.isDerivative(said, of: f, x) else { return .nothing }
            }
            if substitution == nil, value == nil, terms.count == 1, note == nil, single.times.isOne {
                return .answer(Problem(kind: .integrate(single.integrand, variable: x, from: nil, to: nil), text: question, usesDecimals: decimals, angles: .radians))
            }
            let letter = found.result.contains("C") ? "c" : "C"
            return made(question, [MathLine(Integration.withConstant(decimals ? IntegralReading.decimals(found.result) : found.result, letter))], Integration.indefinite(found.steps, f, x, text), note: note ?? "\(letter) is any constant: differentiating it gives 0.")
        }
        var parts: [Expr] = [], steps: [Step] = [], isExact = true
        for (index, term) in terms.enumerated() {
            guard let a = term.integral.from, let b = term.integral.to else { return .nothing }
            switch Integration.definite(term.integrand, x, a, b, using: index == 0 && terms.count == 1 ? substitution : nil) {
            case .exact(let value, let F, let working):
                parts.append(Simplify.multiply([Simplify.run(term.times), value]))
                steps += Calculus.withoutPowers(working, text)
                if !F.isZero { steps.append(Integration.limitsStep(F, x, a, b, value)) }
                if !term.times.isOne { steps.append(Step("Multiply by the number in front", "", [MathLine(.multiply([term.times, value]), Integration.tidyLogs(Integration.spread(parts[index])))])) }
            case .numeric(let value):
                guard let times = term.times.evaluate() else { return .nothing }
                isExact = false
                parts.append(.number(.real(value * times)))
                steps.append(Step("Integrate numerically", "There's no neat formula for this one, so MathPeek added up thin slices under the curve.", [MathLine(.number(.real(Integration.rounded(value, figures: 6))), relation: "≈")]))
            case .none(let why):
                return terms.count == 1 ? made(question, [], [], note: why) : .nothing
            case .unknown:
                return .nothing
            }
        }
        let total = Integration.tidyLogs(Integration.spread(Simplify.add(parts)))
        if terms.count > 1 { steps.append(Step("Put them together", "", [MathLine(.add(parts), total)])) }
        if let value {
            guard let said = IntegralReading.expression(value), let a = total.evaluate(), let b = said.evaluate(), abs(a - b) < 1e-7 * max(1, abs(a)) else {
                // (With letters in it, tried with numbers for them.)
                guard let said = IntegralReading.expression(value), !total.symbols.isEmpty, Integration.isSame(said, total, total.symbols.first ?? "a") else { return .nothing }
                return made(question, [MathLine(said)], steps, note: note)
            }
            return made(question, [MathLine(said)], steps, approximation: Engine.presentNumber(said, decimals: false).1, note: note)
        }
        guard total.symbols.isEmpty else {
            return form.isRounded || form.shape != nil ? .nothing : made(question, [MathLine(total)], steps, note: note)
        }
        if !isExact, form.isExact || form.isFraction || form.shape != nil { return .nothing }
        if !form.isRounded, !isExact { return made(question, [MathLine(.number(.real(Integration.rounded(total.evaluate() ?? 0, figures: 6))), relation: "≈")], steps, note: note) }
        return told(question, total, form, steps, note: note, decimals: decimals) ?? .nothing
    }

    // MARK: A limit or a constant to find

    private static func constant(_ terms: [(times: Expr, integrand: Expr, integral: IntegralReading.Integral)], _ written: String, _ letters: Set<String>, _ conditions: [Condition], _ form: Form) -> Outcome? {
        guard letters.count == 1, let k = letters.first, let target = IntegralReading.expression(written), !target.contains(k), let size = target.evaluate(), form.shape == nil else { return .nothing }
        var total: [Expr] = [], steps: [Step] = []
        for term in terms {
            let x = term.integral.variable
            guard let a = term.integral.from, let b = term.integral.to, let found = Integration.antiderivative(term.integrand, x) else { return .nothing }
            // (ln|k| is ln k once k is known to be on the same side as the other limit.)
            let F = found.result
            let value = Integration.spread(Simplify.run(F.substituting(x, with: b) - F.substituting(x, with: a)))
            steps += found.steps
            steps.append(Step("Put in the limits", "F(\(Format.text(b))) − F(\(Format.text(a))), where F = \(Format.text(F)).", [MathLine(value)]))
            total.append(Simplify.multiply([Simplify.run(term.times), value]))
        }
        let whole = Integration.spread(Simplify.add(total))
        steps.append(Step("Make it equal to \(Format.text(target))", "", [MathLine(whole, target)]))
        var answers: [Expr] = []
        if let polynomial = Polynomial(whole - target, in: k) {
            guard let roots = Integration.roots(of: polynomial) else { return .nothing }
            answers = roots
        } else {
            for start in [2.5, -2.5] { if let one = Integration.inverse(whole, k, target, near: start), !answers.contains(one) { answers.append(one) } }
        }
        let bounds = conditions.filter { $0.letter == k }
        guard bounds.count == conditions.count || conditions.allSatisfy({ $0.letter == k || terms[0].integral.variable == $0.letter }) else { return .nothing }
        // Every value is put back in, and added up in slices.
        let kept = answers.filter { answer in
            guard let value = answer.evaluate(), bounds.allSatisfy({ $0.holds(value) }) else { return false }
            var sum = 0.0
            for term in terms {
                let f = term.integrand.substituting(k, with: answer)
                guard let from = term.integral.from?.substituting(k, with: answer).evaluate(), let to = term.integral.to?.substituting(k, with: answer).evaluate(), let times = term.times.evaluate() else { return false }
                if from == to { continue }
                let gaps = Integration.gaps(in: Simplify.run(f), term.integral.variable, min(from, to), max(from, to))
                guard gaps.places.isEmpty, !gaps.isUndefined, let part = Integration.sum(f, term.integral.variable, from, to) else { return false }
                sum += part * times
            }
            return abs(sum - size) < 1e-6 * max(1, abs(size))
        }
        guard !kept.isEmpty else { return .nothing }
        let lines = kept.map { MathLine(.symbol(k), $0) }
        steps.append(Step("Solve for \(k)", kept.count < answers.count && !bounds.isEmpty ? "Only the value the question allows is kept." : "", lines))
        if form.isRounded {
            guard kept.count == 1, let value = kept[0].evaluate(), let shown = form.rounded(value) else { return .nothing }
            return made("the value of \(k)", [MathLine(.symbol(k), .symbol(shown), relation: "≈")], steps)
        }
        let decimals = kept.compactMap { Engine.presentNumber($0, decimals: false).1 }
        return made("the value of \(k)", lines, steps, approximation: decimals.isEmpty ? nil : decimals.joined(separator: " or "))
    }

    /// "Given that ∫₀² f(x) dx = 5, find ∫₀² (3f(x) + 1) dx": f isn't known, only what its integrals come to.
    private static func linear(_ sums: [(sum: IntegralReading.Sum, value: String?)], _ q: inout Accounted, _ form: Form) -> Outcome? {
        q.take(#"\b(?:a |the )?(?:continuous )?function [fgh](?: ?\(x\))? (?:is such that|is)?"#)
        guard q.isDone(integralWords), sums.count >= 2, sums.allSatisfy({ $0.sum.terms.count == 1 }) else { return .nothing }
        var known: [(name: String, from: Double, to: Double, value: Expr)] = []
        var asked: IntegralReading.Integral?, times = Expr.one
        for (sum, value) in sums {
            let (front, integral) = sum.terms[0]
            if let value {
                guard let found = IntegralReading.groups(#"^([a-z])(?: ?\( ?[a-z] ?\))?$"#, in: integral.written), let a = integral.from?.evaluate(), let b = integral.to?.evaluate(),
                      let amount = IntegralReading.expression(value), amount.symbols.isEmpty else { return .nothing }
                known.append((found[1], a, b, Simplify.run(amount / front)))
            } else {
                guard asked == nil, integral.isDefinite else { return .nothing }
                (asked, times) = (integral, front)
            }
        }
        guard let asked, let a = asked.from?.evaluate(), let b = asked.to?.evaluate(), let from = asked.from, let to = asked.to else { return .nothing }
        var text = asked.written, names: [String] = []
        for name in Set(known.map(\.name)).sorted() {
            let stand = name.uppercased()
            guard !text.contains(stand) else { return .nothing }
            text = text.replacingOccurrences(of: name == "y" ? #"(?<![a-zA-Z])y(?![a-zA-Z(])"# : "(?<![a-zA-Z])\(name) ?\\( ?\(asked.variable) ?\\)", with: stand, options: .regularExpression)
            names.append(name)
        }
        guard !IntegralReading.isNamed(text, asked.variable), let whole = IntegralReading.expression(text).map(Simplify.expand) else { return .nothing }
        var rest = whole, parts: [Expr] = [], lines: [MathLine] = []
        for name in names where whole.contains(name.uppercased()) {
            let stand = name.uppercased()
            guard let split = PolynomialForm(rest, in: stand), split.degree == 1, split.coefficient(1).symbols.isEmpty else { return .nothing }
            // The same limits, turned round, or two stretches that join up.
            let mine = known.filter { $0.name == name }
            var steps: [(Double, Double, Expr)] = mine.map { ($0.from, $0.to, $0.value) } + mine.map { ($0.to, $0.from, Simplify.run(-$0.value)) }
            for one in steps { for two in steps where one.1 == two.0 && one.0 != two.1 { steps.append((one.0, two.1, Simplify.run(one.2 + two.2))) } }
            guard let found = steps.first(where: { $0.0 == a && $0.1 == b }) else { return .nothing }
            let k = split.coefficient(1)
            parts.append(Simplify.run(k * found.2))
            lines.append(MathLine(.multiply([k, found.2]), parts[parts.count - 1]))
            rest = split.coefficient(0)
        }
        guard !parts.isEmpty, known.allSatisfy({ whole.contains($0.name.uppercased()) }) else { return .nothing }
        var steps = [Step("Split the integral up", "A number in front comes outside, and a sum is integrated a part at a time. What the integral of \(names.joined(separator: " and ")) comes to is given.", lines)]
        rest = Simplify.run(rest)
        if !rest.isZero {
            guard case .exact(let value, let F, _) = Integration.definite(rest, asked.variable, from, to) else { return .nothing }
            steps.append(Integration.limitsStep(F, asked.variable, from, to, value))
            parts.append(value)
        }
        let total = Simplify.run(.multiply([times, .add(parts)]))
        steps.append(Step("Add them up", "", [MathLine(.multiply([times, .add(parts)]), total)]))
        return told("∫ \(asked.written) d\(asked.variable)", total, form, steps) ?? .nothing
    }

    /// "[x³/3 + 2x]₀³": the limits put in.
    private static func bracket(_ text: String) -> Outcome? {
        guard let open = text.firstIndex(of: "["), let close = text.lastIndex(of: "]"), open < close,
              String(text[..<open]).range(of: #"^(?:(?i:evaluate|find|work out|calculate)|the value of|=| )*$"#, options: .regularExpression) != nil else { return nil }
        // (The limits are read the way they are after an integral sign.)
        let after = String(text[text.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        guard let first = after.first, "₀₁₂₃₄₅₆₇₈₉₋_^⁰¹²³⁴⁵⁶⁷⁸⁹⁻".contains(first), let (limits, end) = IntegralReading.integral(Array("∫" + after + " 1 dx"), at: 0), let a = limits.from, let b = limits.to,
              limits.written == "1", end == after.count + 6, let F = IntegralReading.expression(String(text[text.index(after: open)..<close])), F.symbols.count == 1, let x = F.symbols.first else { return nil }
        let f = Calculus.tidy(Calculus.derivative(F, x))
        guard let low = a.evaluate(), let high = b.evaluate(), low != high, let upper = F.evaluate([x: high]), let lower = F.evaluate([x: low]) else { return .nothing }
        let gaps = Integration.gaps(in: f, x, min(low, high), max(low, high))
        guard gaps.places.isEmpty, !gaps.isUndefined else { return .nothing }
        let value = Integration.tidyLogs(Integration.spread(Simplify.run(F.substituting(x, with: b) - F.substituting(x, with: a))))
        guard let size = value.evaluate(), abs(size - (upper - lower)) < 1e-8 * max(1, abs(size)) else { return .nothing }
        return told("[\(Format.text(F))] from \(Format.text(a)) to \(Format.text(b))", value, Form(), [Integration.limitsStep(Simplify.run(F), x, a, b, value)])
    }

    /// "Find the mean value of f(x) = x² on the interval [0, 3]."
    private static func mean(_ text: String) -> Outcome? {
        var q = Accounted(text)
        let form = form(&q)
        guard let found = q.takeMaths(after: #"(?:y|[fgh]\( ?x ?\)) ?= ?"#) ?? q.takeMaths(after: #"mean value of (?:the function )?"#), let f = IntegralReading.expression(found.written), f.symbols == ["x"],
              let (from, to) = q.takeRange(), let a = IntegralReading.limit(from), let b = IntegralReading.limit(to), let low = a.evaluate(), let high = b.evaluate(), low < high,
              q.isDone(common.union(["mean", "average", "over", "interval", "range", "between"])) else { return nil }
        guard case .exact(let value, let F, let steps) = Integration.definite(f, "x", a, b) else { return .nothing }
        let width = Simplify.run(b - a), answer = Integration.tidyLogs(Integration.spread(Simplify.run(value / width)))
        return told("the mean value of \(Format.text(f))", answer, form,
                    [Step("The mean value is the area shared over the width", "Integrate between the limits, then divide by \(Format.text(width)), the distance between them.")] + steps
                        + [Integration.limitsStep(F, "x", a, b, value), Step("Divide by the width", "", [MathLine(value / width, answer)])])
    }

    // MARK: Areas

    private static let areaWords: Set<String> = common.union([
        "area", "total", "finite", "region", "regions", "bounded", "enclosed", "contained", "between", "under", "underneath", "beneath", "curve", "curves", "line", "lines", "straight", "x-axis", "y-axis", "graph", "graphs", "parabola", "quadratic",
        "diagram", "touches", "touching", "enclose", "encloses", "figure", "sketch", "shows", "shown", "shaded", "part", "has", "have", "intersect", "intersects", "meet", "meets", "cross", "crosses", "cut", "cuts", "point", "points", "two", "origin", "axis", "respectively", "these", "their",
        "integrate", "definite", "integral", "ordinates", "together", "positive", "labelled", "l", "both", "they", "sides", "passes", "through", "whose", "above", "below", "coordinates", "find", "bound", "lie", "lies", "entirely", "intersection", "first",
    ])

    private static func area(_ text: String) -> Outcome? {
        var q = Accounted(text)
        // (Only an area with a curve or a formula to it: the area of a shape is someone else's.)
        guard q.has(#"\bcurve|\by ?= ?|x-axis|\bgraph of"#), q.has(#"\barea\b"#), q.has(#"y ?= ?[^\s]|f ?\( ?x ?\) ?= ?"#) else { return nil }
        // An estimate from a drawn graph, or the area of a shape with straight sides on a grid, isn't this.
        let isMine = q.has(#"\bcurve|integrat|x-axis|\bunder\b|\benclosed?\b|\bbounded\b|\b(?:region|area) between\b"#)
        guard isMine else { return nil }
        guard !q.has(#"\bestimate|\bapproximat|\btriangle\b|\brectangle\b|\bquadrilateral\b|\bcircle\b"#) else { return q.has(#"\bcurve\b"#) && !q.has(#"\bestimate\b.*\bdiagram|\bgrid\b"#) ? .nothing : nil }
        let form = form(&q)
        if q.contains("∫") { return nil }
        // ("the curve y = f(x)", with f(x) given somewhere else.)
        while q.take(#"\by ?= ?[fgh] ?\( ?x ?\)(?! ?=)"#) != nil {}
        var curves: [Expr] = [], names: [String] = []
        while let found = q.takeMaths(after: #"(?<![\w/'])(?:y|[fgh] ?\( ?x ?\)) ?= ?(?:[fg] ?\( ?x ?\) ?= ?)?"#, cased: true) {
            guard let f = IntegralReading.expression(found.written), f.symbols.isSubset(of: ["x"]) else { return .nothing }
            let one = Simplify.run(f)
            if !curves.contains(one) { curves.append(one); names.append(found.written) }
        }
        // "crosses the x-axis at A(1, 0) and B(3, 0)": where it does is checked, not taken on trust.
        var points: [(Double, Double)] = []
        while let found = q.take(#"(?:the )?(?:points? )?[A-Z]? ?\( ?(-?\d+(?:\.\d+)?(?:/\d+)?) ?, ?(-?\d+(?:\.\d+)?(?:/\d+)?) ?\)"#) {
            guard let x = IntegralReading.expression(found[1])?.evaluate(), let y = IntegralReading.expression(found[2])?.evaluate() else { return .nothing }
            points.append((x, y))
        }
        let saysCrossing = q.has(#"\b(?:cross(?:es)?|cuts?|meets?|intersects?)\b"#)
        var crossings: [Double] = []
        if saysCrossing {
            if let found = q.take(#"(?<=\bx-axis )(?:at|when|where) (?:x ?= ?)?(-?\d+(?:\.\d+)?)(?:,| and)+ (?:x ?= ?)?(-?\d+(?:\.\d+)?)(?![\d.]*\d|\()"#) ?? q.take(#"(?<=\b(?:cross|meet|curve)(?:es)?|intersects?) (?:at|when|where) x ?= ?(-?\d+(?:\.\d+)?)(?:,| and)+ (?:x ?= ?)?(-?\d+(?:\.\d+)?)(?![\d.]*\d|\()"#) {
                crossings = [found[1], found[2]].compactMap(Double.init)
            } else if let found = q.take(#"(?<=\bx-axis )(?:at|when|where) x ?= ?(-?\d+(?:\.\d+)?(?:/\d+)?)(?!\.?\d|/| ?(?:,|and) ?x ?=)"#), let place = IntegralReading.expression(found[1])?.evaluate() {
                crossings = [place]
            }
        }
        var limits: [Expr] = []
        if let (from, to) = q.takeRange() {
            guard let a = IntegralReading.limit(from), let b = IntegralReading.limit(to), a.symbols.isEmpty, b.symbols.isEmpty else { return .nothing }
            limits = [a, b]
        } else {
            while let found = q.takeMaths(after: #"(?:the )?(?:vertical )?(?:lines? )?(?:with equation )?(?<![\w])x ?= ?"#) {
                guard let a = IntegralReading.expression(found.written), a.symbols.isEmpty else { return .nothing }
                limits.append(a)
            }
        }
        // "for x ≥ 0", "in the first quadrant"
        let isRight = q.take(#"(?:,? ?(?:for|where) )?x ?(?:≥|>) ?0(?!\.?\d)"#) != nil || q.take(#"\bin the first quadrant\b|\bpositive x-axis\b"#) != nil
        // (With two of them, "the area between them", and how many times they meet.)
        var meetings: Int?
        if curves.count == 2 {
            q.take(#"\bbetween them\b"#)
            if let found = q.take(#"\b(?:intersect|meet|cross)(?: each other)? (?:at|in) (?:the )?(two|three) (?:distinct )?points(?: [A-Z](?:, [A-Z])? and [A-Z](?![\w(]))?"#) { meetings = count(found[1]) }
        }
        let wasBetween = text.range(of: "between them", options: .caseInsensitive) != nil
        let isBelow = q.has(#"\bbelow the x-axis\b"#) && q.has(#"region (?:which is |that is |that lies |lying )?below|area (?:which is )?below"#), isAbove = q.has(#"region (?:which is |that is |that lies |lying )?above the x-axis"#)
        guard !(isBelow && isAbove), limits.count <= 2, (1...2).contains(curves.count), q.isDone(areaWords, labels: true) else { return .nothing }
        let hasAxis = q.has(#"x-axis"#)
        // (Where the curve cuts the y-axis is only said in passing: it's a side when the region is bounded by it.)
        let hasUpright = q.has(#"y-axis enclose\b|\b(?:bounded|enclosed|contained|between|under|beneath|underneath)\b[^.;]*y-axis"#)
        // A shaded region has to be said in words as well.
        guard q.has(#"\bbounded\b|\benclosed?\b|\bbetween\b|\bunder\b|\bunderneath\b|\bbeneath\b|\bcontained\b"#) || isBelow || isAbove || wasBetween else { return .nothing }
        var steps: [Step] = []
        let f: Expr
        if curves.count == 2 {
            // (A curve, a line and an axis: which of the pieces is meant needs the picture.)
            guard !hasAxis, !isBelow, !isAbove, !q.has(#"\bunder\b"#) else { return .nothing }
            f = Integration.spread(Simplify.expand(Simplify.run(curves[0] - curves[1])))
            guard points.allSatisfy({ point in curves.allSatisfy { c in (c.evaluate(["x": point.0])).map { abs($0 - point.1) < 1e-6 } ?? false } }),
                  crossings.allSatisfy({ (f.evaluate(["x": $0]) ?? 1).magnitude < 1e-6 }) else { return .nothing }
        } else {
            guard hasAxis || q.has(#"\bunder(?:neath)?\b|\bbeneath\b"#) || limits.count == 2 else { return .nothing }
            f = curves[0]
            guard points.allSatisfy({ point in (f.evaluate(["x": point.0]) ?? .nan).isFinite && abs((f.evaluate(["x": point.0]) ?? .nan) - point.1) < 1e-6 }), crossings.allSatisfy({ (f.evaluate(["x": $0]) ?? 1).magnitude < 1e-6 }) else { return .nothing }
        }
        guard f.contains("x") || limits.count == 2 else { return .nothing }
        if hasUpright, limits.count < 2 { limits.append(.zero) }
        guard limits.count <= 2 else { return .nothing }
        // Where it crosses.
        var ends: [Expr]
        let low = limits.compactMap { $0.evaluate() }.min(), high = limits.compactMap { $0.evaluate() }.max()
        if limits.count == 2, let low, let high {
            guard low < high else { return .nothing }
            guard let inside = Integration.zeros(of: f, "x", in: low...high) else { return .nothing }
            ends = limits.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
            ends.insert(contentsOf: inside.filter { ($0.evaluate() ?? 0) > low + 1e-9 && ($0.evaluate() ?? 0) < high - 1e-9 }, at: 1)
            // "for 0 ≤ x ≤ π" is how much of the curves is drawn, not a side of the region: what's enclosed is between the
            // places they meet.
            if text.range(of: #"[≤<] ?x ?[≤<]"#, options: .regularExpression) != nil, q.has(#"\bbounded\b|\benclosed?\b|\bcontained\b"#) {
                if curves.count == 2, !hasUpright {
                    guard inside.count >= 2 else { return .nothing }
                    ends = inside
                } else if ends.count > 2 || !inside.isEmpty {
                    let isClosed = [(low, limits[0]), (high, limits[1])].allSatisfy { edge, _ in inside.contains { abs(($0.evaluate() ?? .nan) - edge) < 1e-9 } || (hasUpright && abs(edge) < 1e-9) }
                    guard isClosed else { return .nothing }
                }
            }
        } else {
            guard !f.containsTrig, let all = Integration.zeros(of: f, "x", in: -200...200) else { return .nothing }
            var zeros = all
            if isRight { zeros = zeros.filter { ($0.evaluate() ?? -1) > -1e-9 } }
            if limits.count == 1, let edge = low {
                // One side given: the piece from there to the crossing next to it, if there's only one way to go.
                let others = zeros.filter { abs(($0.evaluate() ?? edge) - edge) > 1e-9 }
                let right = others.first { ($0.evaluate() ?? 0) > edge }, left = others.last { ($0.evaluate() ?? 0) < edge }
                guard (right == nil) != (left == nil), !hasUpright || hasAxis || curves.count == 2 else {
                    // (A curve the same both sides of the y-axis has the same area either way.)
                    guard hasUpright, let left, let right, Integration.isSame(f, f.substituting("x", with: -.symbol("x")), "x") else { return .nothing }
                    _ = left
                    ends = [.zero, right]
                    return area(f, ends, curves, names, form, steps, isRight: false, sign: isBelow ? -1 : (isAbove ? 1 : 0))
                }
                ends = [left ?? limits[0], left == nil ? (right ?? limits[0]) : limits[0]]
            } else if isRight, zeros.count == 1, let one = zeros[0].evaluate(), one > 1e-6, f.evaluate(["x": 0])?.isFinite == true {
                // (In the first quadrant the y-axis is the other side.)
                ends = [.zero, zeros[0]]
            } else {
                ends = zeros
            }
            guard meetings == nil || meetings == zeros.count else { return .nothing }
            guard ends.count >= 2 else { return .nothing }
            steps.append(Step(curves.count == 2 ? "Find where they meet" : "Find where it crosses the x-axis",
                              curves.count == 2 ? "Make the two equal and solve." : "Put y = 0 and solve.",
                              [curves.count == 2 ? MathLine(curves[0], curves[1]) : MathLine(f, .zero)] + ends.map { MathLine(.symbol("x"), $0) }))
        }
        let outcome = area(f, ends, curves, names, form, steps, isRight: isRight, sign: isBelow ? -1 : (isAbove ? 1 : 0))
        // "Find the coordinates of P and Q and the area": they're said too.
        if q.has(#"\bco-?ordinates\b"#), case .answer(var problem)? = outcome {
            guard limits.isEmpty, ends.count >= 2 else { return .nothing }
            let places = ends.map { end in "(\(Format.text(end)), \(curves.count == 2 ? Format.text(Simplify.run(curves[0].substituting("x", with: end))) : "0"))" }
            problem.note = "\(curves.count == 2 ? "They meet at" : "It crosses the x-axis at") \(places.dropLast().joined(separator: ", ")) and \(places[places.count - 1])."
            return .answer(problem)
        }
        return outcome
    }

    /// The area between the curve and the axis (or the two curves), a piece at a time.
    private static func area(_ f: Expr, _ ends: [Expr], _ curves: [Expr], _ names: [String], _ form: Form, _ before: [Step], isRight: Bool, sign: Int) -> Outcome? {
        var steps = before, parts: [Expr] = [], isExact = true, isBelow = false
        for (from, to) in zip(ends, ends.dropFirst()) {
            guard let a = from.evaluate(), let b = to.evaluate(), let middle = f.evaluate(["x": (a + b) / 2]) else { return .nothing }
            if sign != 0, (middle < 0) != (sign < 0) { continue }
            // The top one minus the bottom one.
            let g = curves.count == 2 && middle < 0 ? Integration.spread(Simplify.run(-f)) : f
            if curves.count == 2, parts.isEmpty { steps.append(Step("Take the lower one from the upper one", "Between x = \(Format.text(from)) and x = \(Format.text(to)).", [MathLine(middle < 0 ? curves[1] - curves[0] : curves[0] - curves[1], g)])) }
            let value: Expr
            switch Integration.definite(g, "x", from, to) {
            case .exact(let found, let F, let working):
                steps += parts.isEmpty ? working : []
                if !F.isZero { steps.append(Integration.limitsStep(F, "x", from, to, found)) }
                value = found
            case .numeric(let found):
                isExact = false
                value = .number(.real(found))
                steps.append(Step("Integrate numerically", "There's no neat formula for this one, so MathPeek added up thin slices.", [MathLine(.number(.real(Integration.rounded(found, figures: 6))), relation: "≈")]))
            default: return .nothing
            }
            guard let size = value.evaluate() else { return .nothing }
            if size < 0 { isBelow = true }
            parts.append(size < 0 ? Integration.spread(Simplify.run(-value)) : value)
        }
        guard !parts.isEmpty, isExact || form.isRounded else { return .nothing }
        var total = Integration.tidyLogs(Simplify.add(parts))
        // (Powers of brackets with surds in them, multiplied out where that's shorter.)
        let opened = Simplify.run(Simplify.expand(total))
        if Format.text(opened).count < Format.text(total).count, let a = opened.evaluate(), let b = total.evaluate(), abs(a - b) < 1e-9 * max(1, abs(b)) { total = opened }
        if isBelow { steps.append(Step(parts.count > 1 ? "Count each area as positive" : "An area is positive", "An integral comes out negative below the x-axis, so its minus sign is dropped.", [MathLine(.add(parts), total)])) }
        else if parts.count > 1 { steps.append(Step("Add the areas", "", [MathLine(.add(parts), total)])) }
        let question = curves.count == 2 ? "the area between y = \(names[0]) and y = \(names[1])" : "the area between y = \(names[0]) and the x-axis"
        return told(question.replacingOccurrences(of: "-", with: "−").replacingOccurrences(of: "x−axis", with: "x-axis"), total, form, steps) ?? .nothing
    }

    /// A letter in a curve, or at the end of its region, from the area said to be under it.
    private static func areaLetter(_ text: String) -> Outcome? {
        var q = Accounted(text)
        let form = form(&q)
        guard !q.contains("∫"), form.shape == nil, q.has(#"\bcurve\b|x-axis|\bunder\b"#),
              let found = q.takeMaths(after: #"(?<![\w/'])(?:y|f ?\( ?x ?\)) ?= ?"#), let f = IntegralReading.expression(found.written), !q.has(#"(?<![\w])y ?= ?"#), !q.has(#"y-axis"#) else { return nil }
        var limits: (Expr, Expr)?
        if let (from, to) = q.takeRange() {
            guard let a = IntegralReading.limit(from), let b = IntegralReading.limit(to) else { return .nothing }
            limits = (a, b)
        } else if let ends = q.take(#"\b(?:from|between|the lines) x ?= ?(-?\d+(?:\.\d+)?) (?:to|and) (?:the line )?x ?= ?([a-z])(?![\w'(])"#, cased: true), let a = IntegralReading.limit(ends[1]) { limits = (a, .symbol(ends[2])) }
        var side: Expr?
        if limits == nil, let line = q.takeMaths(after: #"\b(?:the )?(?:vertical )?line x ?= ?"#) { side = IntegralReading.expression(line.written) }
        guard let said = q.take(#"(?<=[a-z0-9§),] )(?:is|equals|is equal to|has (?:an )?area(?: of)?) (?:exactly )?(\d+(?:\.\d+)?(?:/\d+)?|ln ?\d+)(?: square units| units²| units\^2)?(?=[.,;?]| and\b| ?$)"#), let size = IntegralReading.expression(said[1]) else { return nil }
        let letters = f.symbols.subtracting(["x"]).union(limits?.1.symbols ?? [])
        guard letters.count == 1, let k = letters.first else { return nil }
        var conditions: [Condition] = []
        while let one = q.take("(?:,? ?(?:where|for|given that|given|and|with) )?(?<![\\w)])\(k) ?(>|<|≥|≤|≠) ?(-?\\d+(?:\\.\\d+)?)(?![\\w)])") { if let limit = Double(one[2]) { conditions.append(.init(letter: k, relation: one[1], value: limit)) } }
        while let one = q.take("(?:,? ?(?:where|and|given that) )?(?<![\\w])\(k) is an? (positive |negative )?(?:real )?constant\\b") { if !one[1].isEmpty { conditions.append(.init(letter: k, relation: one[1].hasPrefix("p") ? ">" : "<", value: 0)) } }
        while q.take("\\b(?:values? of|find|constant) (?:the constant )?\(k)(?![\\w'(=])") != nil {}
        guard q.isDone(areaWords, labels: true), !q.has(#"\btriangle\b|\brectangle\b|\bline\b(?! x)|\babove\b|\bbelow\b"#) else { return .nothing }
        if limits == nil {
            // k times a curve crosses the axis in the same places whatever k is.
            let shape = Simplify.run(f / .symbol(k))
            guard shape.symbols == ["x"], !shape.containsTrig, var zeros = Integration.zeros(of: shape, "x", in: -200...200) else { return .nothing }
            if let side { zeros = (zeros + [side]).sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) } }
            guard zeros.count == 2, zeros.allSatisfy({ $0.evaluate() != nil }) else { return .nothing }
            limits = (zeros[0], zeros[1])
        }
        guard let limits, let low = limits.0.evaluate() else { return .nothing }
        if limits.1 == .symbol(k), !conditions.contains(where: { $0.relation.hasPrefix(">") || $0.relation == "≥" }) { conditions.append(.init(letter: k, relation: ">", value: low)) }
        let integral = IntegralReading.Integral(written: found.written, integrand: f, variable: "x", from: limits.0, to: limits.1)
        // An area is positive, whichever side of the axis it's on, but all of it has to be on the one side.
        var answers: [Outcome] = []
        for (sign, target) in [(1.0, said[1]), (-1.0, "-(\(said[1]))")] {
            guard size.evaluate() ?? 0 > 0, case .answer(let problem)? = constant([(.one, f, integral)], target, [k], conditions, form), case .worded(_, let lines) = problem.kind else { continue }
            guard lines.count == 1, let value = lines[0].parts.last?.evaluate() ?? lines[0].parts.last.flatMap({ Double(Format.text($0).replacingOccurrences(of: "−", with: "-")) }) else { return .nothing }
            let from = limits.0.evaluate([k: value]) ?? low, to = limits.1.evaluate([k: value]) ?? low
            guard from < to, (1..<60).allSatisfy({ (f.evaluate(["x": from + (to - from) * Double($0) / 60, k: value]) ?? .nan) * sign > -1e-9 }) else { continue }
            answers.append(.answer(problem))
        }
        return answers.count == 1 ? answers[0] : .nothing
    }

    /// The area under a curve whose x and y are both given by a parameter: ∫ y (dx/dt) dt from one end to the other.
    private static func parametric(_ text: String) -> Outcome? {
        var q = Accounted(text)
        let form = form(&q)
        guard !q.contains("∫"), let (from, to) = q.takeRange(), let a = IntegralReading.limit(from), let b = IntegralReading.limit(to), let low = a.evaluate(), let high = b.evaluate(), low < high,
              let first = q.takeMaths(after: #"(?<![\w/'])x ?= ?"#), let second = q.takeMaths(after: #"(?<![\w/'])y ?= ?"#),
              let X = IntegralReading.expression(first.written), let Y = IntegralReading.expression(second.written), X.symbols.count == 1, X.symbols == Y.symbols, let t = X.symbols.first, ["t", "θ"].contains(t),
              text.range(of: "[≤<] ?\(t) ?[≤<]|\(t) ?= ?", options: .regularExpression) != nil else { return nil }
        // The sides of the region that go straight up.
        var sides: [Double] = []
        while let line = q.takeMaths(after: #"(?:the )?(?:vertical )?(?:lines? )?(?:with equations? )?(?<![\w])x ?= ?"#) { guard let x = IntegralReading.expression(line.written)?.evaluate() else { return .nothing }; sides.append(x) }
        if q.has(#"y-axis"#) { sides.append(0) }
        guard q.isDone(areaWords.union(["parametric", "parameter", "parametrically", "described", t]), labels: true), !q.has(#"y ?= ?"#) else { return .nothing }
        let isUnder = q.has(#"\b(?:under|beneath|underneath|below) the curve\b"#)
        guard isUnder || q.has("x-axis") else { return .nothing }
        // It has to go one way along the x-axis, above it, and end on the axis or on one of those sides.
        let slope = Calculus.tidy(Calculus.derivative(X, t))
        let samples = (1..<40).compactMap { step -> (Double, Double)? in
            let at = low + (high - low) * Double(step) / 40
            guard let y = Y.evaluate([t: at]), let dx = slope.evaluate([t: at]) else { return nil }
            return (y, dx)
        }
        guard samples.count == 39, samples.allSatisfy({ $0.0 > -1e-9 }), samples.allSatisfy({ $0.1 > -1e-12 }) || samples.allSatisfy({ $0.1 < 1e-12 }), samples.filter({ abs($0.1) > 1e-9 }).count > 30 else { return .nothing }
        let ends = [low, high].compactMap { at in X.evaluate([t: at]).flatMap { x in Y.evaluate([t: at]).map { (x, $0) } } }
        guard ends.count == 2, sides.allSatisfy({ side in ends.contains { abs($0.0 - side) < 1e-6 } }),
              isUnder || ends.allSatisfy({ end in abs(end.1) < 1e-6 || sides.contains { abs($0 - end.0) < 1e-6 } }) else { return .nothing }
        let isForward = samples.contains { $0.1 > 1e-9 }, inside = Simplify.run(Y * slope)
        let (start, stop) = isForward ? (a, b) : (b, a)
        guard case .exact(let value, let F, let working) = Integration.definite(inside, t, start, stop), let size = value.evaluate(), size > 0 else { return .nothing }
        let total = Integration.tidyLogs(Integration.spread(value))
        return told("the area under x = \(Format.text(X)), y = \(Format.text(Y))", total, form,
                    [Step("Area = ∫ y (dx∕d\(t)) d\(t)", "Swap dx for (dx∕d\(t)) d\(t), and go from the left end to the right end.", [MathLine(.symbol("dx∕d\(t)"), slope), MathLine(.symbol("y (dx∕d\(t))"), inside)])] + working + [Integration.limitsStep(F, t, start, stop, total)]) ?? .nothing
    }

    // MARK: Volumes

    private static func volume(_ text: String) -> Outcome? {
        var q = Accounted(text)
        guard q.has(#"\brotat|\brevol"#), q.has(#"y ?= ?|curve"#), q.has(#"\bvolume\b|\bsolid\b"#) else { return nil }
        let form = form(&q)
        guard q.take(#"(?:completely |fully |once )?(?:(?:by |through )?(?:an angle of )?(?:360 ?°|360 degrees|2 ?π(?: radians| rad)?|four right angles|one (?:complete |full )?(?:revolution|turn))|completely|fully|once) (?:completely )?(?:about|around) the x-axis"#) != nil else { return .nothing }
        guard let found = q.takeMaths(after: #"(?<![\w/'])(?:y|f ?\( ?x ?\)) ?= ?"#), let f = IntegralReading.expression(found.written), f.symbols.isSubset(of: ["x"]), !q.has(#"y ?= ?"#) else { return .nothing }
        var limits: [Expr] = []
        if let (from, to) = q.takeRange() {
            limits = [from, to].compactMap(IntegralReading.limit)
        } else {
            while let one = q.takeMaths(after: #"(?:the )?(?:lines? )?(?<![\w])x ?= ?"#) { if let a = IntegralReading.expression(one.written) { limits.append(a) } else { return .nothing } }
            if q.has("y-axis") { limits.append(.zero) }
        }
        guard limits.count <= 2, limits.allSatisfy({ $0.symbols.isEmpty }), q.isDone(areaWords.union(["volume", "solid", "revolution", "formed", "generated", "rotated", "rotating", "rotation", "revolved", "r", "obtained", "made", "about", "turned"]), labels: true) else { return .nothing }
        if limits.count < 2 {
            guard !f.containsTrig, let zeros = Integration.zeros(of: f, "x", in: -200...200) else { return .nothing }
            limits += zeros.filter { zero in !limits.contains { abs(($0.evaluate() ?? 0) - (zero.evaluate() ?? 0)) < 1e-9 } }
        }
        guard limits.count == 2 else { return .nothing }
        limits.sort { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
        let square = Simplify.expand(Simplify.run(.power(f, .two)))
        guard case .exact(let value, let F, let steps) = Integration.definite(square, "x", limits[0], limits[1]) else { return .nothing }
        let answer = Integration.tidyLogs(Integration.spread(Simplify.run(.pi * value)))
        return told("the volume when y = \(found.written) is turned round the x-axis".replacingOccurrences(of: "= -", with: "= −"), answer, form,
                    [Step("Volume = π∫ y² dx", "Square y first.", [MathLine(.power(f, .two), square)])] + steps + [Integration.limitsStep(F, "x", limits[0], limits[1], value), Step("Multiply by π", "", [MathLine(answer)])]) ?? .nothing
    }

    // MARK: Motion

    /// "Velocity v = 6t − t². Find the distance travelled between t = 0 and t = 6."
    /// a = f(t) for v, and v = f(t) for s: the velocity and the displacement are what the rates are rates of.
    private static func travelled(_ text: String) -> Outcome? {
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        let time = #"[^.;=<>≤≥]*(?<![A-Za-z])t(?![A-Za-z])"#
        let isFromAcceleration = has(#"(?<![\w/'])a ?= ?"# + time)
        guard isFromAcceleration || has(#"(?<![\w/'])v ?= ?"# + time), !has(#"d[a-z]/d[a-z]|\bdistance|\bdeceler|\bfirst\b"#) else { return nil }
        let (rate, name, noun) = isFromAcceleration ? ("a", "v", "velocity") : ("v", has(#"(?<![\w/'])x ?="#) ? "x" : (has(#"(?<![\w/'])r ?="#) ? "r" : "s"), "displacement|position")
        var changed = text
        for (from, to) in [(#"\bm ?s ?\^?\(?-[12]\)?|\bms⁻[¹²]|\bm ?/ ?s(?:\^2|²)?|\bmetres per second(?: squared| per second)?"#, ""),
                           (#"(?<![\w/'])"# + rate + #" ?= ?(?="# + time + ")", "d\(name)/dt = "),
                           // (Named where it's brought in, and asked for by name.)
                           (#"\b(?:velocity|displacement|acceleration|position)(?: of (?:the particle|a particle|P|it))?,? (?:is )?(?=[avsx]\b)"#, ""),
                           (#"\b(?:[Ii]ts|[Tt]he) "# + (isFromAcceleration ? "velocity" : "displacement") + #"(?: of (?:the particle|P))?(?: from (?:the origin|O))? (?:is|was) (?=-?\d)"#, "\(name) = "),
                           (#"\b(?:(?:its|the|an expression for the|an expression for its) )(?:"# + noun + #")(?: of (?:the particle|P|the body))?(?: from (?:the origin|O))?(?: at time t)?(?=[ .?]|$)"#, name),
                           (#"\b(?:the particle |P |it )?(?:starts|is initially|is released|begins|initially) (?:from |at )?rest(?: (?:at|from) (?:the origin|(?:a |the )?(?:fixed )?(?:point |origin )?[O0]))?(?: (?:when|at) t ?= ?0)?"#, isFromAcceleration ? "v = 0 when t = 0" : " "),
                           (#"\b[Ww]hen t ?= ?0,? (?:the particle|P|it) is (?:at )?(?:the origin|O)\b"#, isFromAcceleration ? " " : "\(name) = 0 when t = 0"),
                           (#"\b[Ww]hen t ?= ?0,? (?:the particle|P|it) is (?:instantaneously )?at rest\b"#, isFromAcceleration ? "v = 0 when t = 0" : " "),
                           (#"\b(?:the particle |P |it )?(?:starts|is initially|begins|passes through|is) (?:from |at )?(?:the origin|O)(?: (?:when|at) t ?= ?0)?"#, isFromAcceleration ? " " : "\(name) = 0 when t = 0")] {
            changed = changed.replacingOccurrences(of: from, with: to, options: .regularExpression)
        }
        guard changed.contains("d\(name)/dt") else { return nil }
        if case .answer(let problem)? = DifferentialEquations.read(changed) { return .answer(problem) }
        return nil
    }

    private static func motion(_ text: String) -> Outcome? {
        var q = Accounted(text)
        let form = form(&q)
        // (In metres only where it says so.)
        let isMetres = q.take(#"\bm ?s ?\^?\(?-1\)?|\bms⁻¹|\bm ?/ ?s\b|\bmetres per second\b"#) != nil || q.has(#"\bmetres?\b"#)
        guard let found = q.takeMaths(after: #"(?<![\w/'])v ?= ?"#), let v = IntegralReading.expression(found.written), v.symbols == ["t"] else { return nil }
        let isDistance = q.take(#"\b(?:total )?distance(?: travelled| moved| covered)?(?: by the particle)?\b"#) != nil
        guard isDistance != (q.take(#"\b(?:change in )?displacement\b"#) != nil) else { return nil }
        var limits: [Expr] = []
        if let one = q.take(#"\b(?:in|during|over) the first (\d+(?:\.\d+)?|one|two|three|four|five|six|eight|ten) (?:seconds?|s)\b"#) {
            guard let size = count(one[1]).map({ Expr.integer($0) }) ?? IntegralReading.expression(one[1]) else { return nil }
            limits = [.zero, size]
        } else if let (from, to) = q.takeRange() { limits = [from, to].compactMap(IntegralReading.limit) }
        q.take(#"\b(?:at |after )?(?:time )?t (?:seconds?|s)\b|\bat time t\b|\btime t\b"#)
        q.take(#"(?:,? ?(?:where|for) )?\bt ?≥ ?0\b"#)
        q.take(#"(?<=\bvelocity)(?:,| of)? v\b(?! ?=)"#)
        guard limits.count == 2, let low = limits[0].evaluate(), let high = limits[1].evaluate(), low < high,
              q.isDone(common.union(["particle", "p", "moves", "moving", "straight", "line", "velocity", "travelled", "body", "object", "along", "metres", "m", "seconds", "after", "has", "between", "travels", "x-axis", "motion", "second", "t"])) else { return nil }
        guard let inside = isDistance ? Integration.zeros(of: v, "t", in: low...high) : [] else { return nil }
        let ends = [limits[0]] + inside.filter { ($0.evaluate() ?? 0) > low + 1e-9 && ($0.evaluate() ?? 0) < high - 1e-9 } + [limits[1]]
        var parts: [Expr] = [], steps = [Step("Integrate the velocity", ends.count > 2 ? "It turns round where v = 0, so each stretch is worked out by itself and counted as positive." : "The area under a velocity–time graph is how far it goes.")]
        for (from, to) in zip(ends, ends.dropFirst()) {
            guard case .exact(let value, let F, let working) = Integration.definite(v, "t", from, to), let size = value.evaluate() else { return nil }
            steps += parts.isEmpty ? working : []
            steps.append(Integration.limitsStep(F, "t", from, to, value))
            parts.append(isDistance && size < 0 ? Simplify.run(-value) : value)
        }
        let total = Simplify.add(parts)
        if parts.count > 1 { steps.append(Step("Add them up", "", [MathLine(.add(parts), total)])) }
        return told(isDistance ? "the distance travelled" : "the displacement", total, form, steps, suffix: isMetres ? "m" : nil)
    }
}

extension Accounted {
    func contains(_ character: Character) -> Bool { c.contains(character) }

    /// "between x = 1 and x = 4", "from 0 to 3", "the lines x = 1 and x = 4", "0 ≤ x ≤ 3", "the interval [0, 3]": the two ends as written.
    mutating func takeRange() -> (String, String)? {
        let text = self.text
        for (before, link) in [(#"\b(?:between|from)(?: the)?(?: (?:vertical )?lines| ordinates| values?| limits| points where| points)?(?: of [xt])?(?: with equations?)? (?:[xtθ] ?= ?)?"#, #" ?(?:and|to)(?: the)?(?: line)? (?:[xtθ] ?= ?)?"#),
                               (#"\b(?:the )?(?:vertical )?(?:lines|ordinates|line|ordinate)(?: with equations?)? [xtθ] ?= ?"#, #" ?(?:,|and|, and)(?: the)?(?: line)? ?[xtθ] ?= ?"#),
                               (#"(?<![\w])[xtθ] ?= ?"#, #" ?(?:,|and|, and|to)(?: the)?(?: line)? ?[xtθ] ?= ?"#)] {
            guard let regex = Patterns.expression(pattern: before, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let whole = Range(match.range, in: text) else { continue }
                let start = text.distance(from: text.startIndex, to: whole.lowerBound)
                guard let one = IntegralReading.maths(at: text.distance(from: text.startIndex, to: whole.upperBound), of: c) else { continue }
                let rest = String(c[one.upperBound...])
                guard let joined = rest.range(of: "^" + link, options: [.regularExpression, .caseInsensitive]) else { continue }
                guard let two = IntegralReading.maths(at: one.upperBound + rest.distance(from: rest.startIndex, to: joined.upperBound), of: c) else { continue }
                let (from, to) = (String(c[one]), String(c[two]))
                guard let a = IntegralReading.limit(from), let b = IntegralReading.limit(to), a.symbols.isSubset(of: ["∞"]), b.symbols.isSubset(of: ["∞"]) else { continue }
                c = Array(c[..<start]) + Array(" § ") + Array(c[two.upperBound...])
                return (from, to)
            }
        }
        for pattern in [#"(?:,? ?(?:for|where|when|in the (?:interval|range)|over|on) )?(-?[\w./π√]+) ?(?:≤|<) ?[xtθ] ?(?:≤|<) ?(-?[\w./π√]*[\wπ])"#,
                        #"(?:(?:in|on|over|for) )?(?:the )?(?:closed |open )?(?:interval|range) ?[\[(] ?(-?[\w./π√]+) ?, ?(-?[\w./π√]+) ?[\])]"#,
                        #"(?:in|on|over) \[ ?(-?[\w./π√]+) ?, ?(-?[\w./π√]+) ?\]"#] {
            let before = c
            guard let found = take(pattern) else { continue }
            guard let a = IntegralReading.limit(found[1]), let b = IntegralReading.limit(found[2]), a.symbols.isEmpty, b.symbols.isEmpty else { c = before; continue }
            return (found[1], found[2])
        }
        return nil
    }
}
