import Foundation

/// Questions with sines, cosines, tangents and radians in them, read whole: the equation or the sum, the range the
/// angles are in, degrees or radians, how the answer is to be given, and what's asked. Every word and number has to be
/// accounted for. Where the maths could be worked out but something in the words couldn't be made out ("in the third
/// quadrant"), the question is refused, so that no other rule answers it as if those words weren't there.
enum WordedTrig {
    enum Reading: Sendable { case answer(Problem), refused }

    private static let known = Memo<Reading?>()

    static func read(_ text: String) -> Reading? {
        guard mentions.contains(where: { text.contains($0) }) else { return nil }
        // (Not "cost", "since" or "distance".)
        // (Nor a line of the sine or cosine rule, or a question about a triangle: its angles stop at 180°, and `Geometry` answers those.)
        return known.value(for: text) { has(named, text) && Geometry.problem(text) == nil ? make(text) : nil }
    }

    private static let calculus = #"∫|\bd\^?2?[a-zθ]\s?/\s?d[a-zθ]|\b(?:differentia\w+|derivatives?|integra(?:l|ls|te|tion|ting)|gradients?|stationary|turning points?|points? of inflexion|points? of inflection|rotated|(?:volume|solid) of revolution|volumes?|(?:enclosed|bounded) (?:by|between) (?:the )?(?!(?:the )?(?:(?:major|minor) )?(?:chord|arc|radii|two radii))|area under|area between|(?:tangent|normal) (?:to|at)|rate of change|newton|iterat\w+|trapezium rule)\b"#

    private static let named = #"(?<![A-Za-z])(?:arc)?(?:sin|cos|tan|sec|cosec|csc|cot)(?:h(?![a-z]))?(?!t\b)(?:(?![A-Za-z]{2})|(?=[a-z](?:sin|cos|tan|sec|cosec|cot)))|radians?\b|\brads?\b|ᶜ|(?:π|\bpi\b)[^.]*\bdegrees?\b|\b(?:revolutions?|rpm|rev)\b|r ?θ|r²θ|r\^2 ?θ|\b(?:sector|arc|segment|chord)\b"#

    private static let mentions = ["sin", "cos", "tan", "sec", "cot", "csc", "Sin", "Cos", "Tan", "radian", "Radian", " rad", "ᶜ", "π", "pi", "θ", "sector", "arc", "segment", "chord", "revolution", "rpm", "rev"]

    /// The question, or what's left of it once what has been understood is taken out.
    struct Question {
        var text: String
        var range: AngleRange?
        /// The letter the range is about.
        var rangeOf: String?
        /// "acute", "obtuse" or "reflex".
        var kind: String?
        var rounding: AnswerRounding?
        var unit: AngleUnit?
        var wantsPi = false
        var wantsExact = false
        var pick = TrigAsk.Pick.all
        /// A solution that's given, so that only the others are wanted.
        var known: Double?
        /// "only the solution for which sin θ < 0"
        var signs: [TrigSign] = []
        /// "the two values": how many there are said to be.
        var count: Int?
        /// Something in it contradicts itself, or was half read.
        var isBroken = false
    }

    private static func make(_ input: String) -> Reading? {
        // (Gradients, areas under curves and the like have readers of their own, whatever is inside them.)
        if has(calculus, input) { return nil }
        // ("… in its sin" at the end of a line is a word cut short, not the sine of what's on the next line.)
        guard input.count <= 900, !has(#"(?m)(?<![a-z])(?:sin|cos|tan|sec|cosec|cot)[ \t]*$"#, input) else { return nil }
        let text = cleaned(input), reading = single(text)
        if case .answer? = reading { return named(reading, input) }
        // Two things asked for, one after the other: each worked out, and both answers given.
        return TrigParts.read(text).map { named($0, input) ?? $0 } ?? reading
    }

    /// The answer with the question as it was written.
    private static func named(_ reading: Reading?, _ input: String) -> Reading? {
        guard case .answer(var problem)? = reading else { return reading }
        let display = input.trimmingCharacters(in: .whitespacesAndNewlines)
        problem.text = display
        if case .worded(_, let answers) = problem.kind { problem.kind = .worded(question: display, answers: answers) }
        return .answer(problem)
    }

    /// One question, with its words already tidied.
    static func single(_ tidied: String) -> Reading? {
        var text = tidied
        // "Show that it can be written as … Hence solve 5 sin x = 1 + 2cos²x for 0 ≤ x < 360°": the solving is all there by itself.
        if let last = groups(#"^.*\b(?:show|prove|verify) that\b.*?(?:[.;]|\([a-z]\))\s*(?=(?:hence|use|using|so|therefore)?,?\s*(?:or otherwise,?\s*)?(?:hence\s*)?(?:solve|find all|find the (?:solutions|values))\b)"#, in: text) {
            let rest = String(text[last.range.upperBound...])
            if rest.filter({ $0 == "=" }).count == 1, has("[≤<]|between|interval", rest) { text = rest }
        }
        // (1/sin x cos x: one over all of it, or cos x over sin x? It can't be told, and the two aren't the same.)
        if has(#"/ ?(?:\d ?)?(?:sin|cos|tan|sec|cosec|cot)(?:²|\^2|\^\(2\))? ?[\dA-Za-zθαβ]{1,2} ?(?:sin|cos|tan|sec|cosec|cot)"#, text) { return .refused }
        for reader in [TrigSums.renamed, TrigShifts.read, TrigCurves.read, TrigUnknowns.read, SmallAngles.read, TrigModels.read, TrigForms.read, TrigRatios.read, TrigTurns.read, TrigTriangles.read, WordedRadians.read] { if let reading = reader(text) { return reading } }
        var question = Question(text: text)
        takeConditions(&question)
        if let reading = TrigUnknowns.fromSolutions(question) ?? equation(question) ?? value(question).map(Reading.answer) ?? TrigSums.read(question) { return reading }
        // (A range, or something about the angle, that nothing here could use: an answer that took no notice of it would be wrong.)
        let isEquation = text.contains("=") && has(#"(?<![a-z])(?:sin|cos|tan|sec|cosec|cot)(?![a-z]{2})"#, text)
        // (Nor may sin 2 be worked out in degrees where the words say radians.)
        let isRadianSum = question.unit == .radians && has(#"(?<![a-z])(?:sin|cos|tan|sec|cosec|cot) ?\(?\d+(?:\.\d+)?\)?(?![\d°a-zπθ/.²])"#, text)
        return isRadianSum || isEquation && (question.range != nil || question.isBroken) ? .refused : nil
    }

    // MARK: Words nothing here could make out

    /// What a page says round its questions, and how it asks for a sum to be done: none of it changes what the sum comes to.
    private static let pageWords: Set<String> = ["questions", "question", "spaces", "space", "provided", "here", "next", "try", "show", "showing", "working", "clearly", "clear", "section", "part", "total", "marks", "mark", "time", "paper", "exercise",
                                                 "homework", "revision", "quiz", "worksheet", "example", "examples", "practice", "notes", "without", "use", "button", "calculators", "sum", "step", "steps", "maths", "trigonometry", "trig", "number", "numbers", "you", "may", "can",
                                                 "state", "express", "sine", "cosine", "tangent", "decimal", "places", "place", "significant", "figures", "round", "rounded", "degrees", "radians", "degree", "radian", "mode", "check", "enter", "type", "display", "shown", "shows", "be", "do", "not", "now", "terms"]

    /// Whether a sine, cosine or tangent is in a sentence that says something about it none of the readers could make out: "the percentage
    /// error when … is used to estimate cos 0.3", "the product of cos 45° and sin 60°". Worked out as it stands, or only the first of them,
    /// it would be the answer to another question.
    static func isUnread(_ text: String) -> Bool {
        guard mentions.contains(where: { text.contains($0) }), has(#"(?<![A-Za-z])(?:sin|cos|tan|sec|cosec|csc|cot)(?!t\b|[a-z]{2})"#, text), !has(calculus, text), read(text) == nil else { return false }
        let ratio = #"(?<![A-Za-z])(?:arc)?(?:sin|cos|tan|sec|cosec|csc|cot)(?![a-z]{2})"#
        // Sentence by sentence, over the ends of lines; a line of maths alone goes with the words that lead up to it.
        return cleaned(text).components(separatedBy: CharacterSet(charactersIn: "?!;")).flatMap { $0.replacingOccurrences(of: #"\.(?=\s|$)"#, with: "\n", options: .regularExpression).components(separatedBy: "\n") }.contains { sentence in
            guard has(ratio, sentence) else { return false }
            let (words, maths) = split(sentence)
            // (Not a formula to be put to use, "y = x tan 30° − x²/60": what's done with it is up to the readers of those.)
            guard !words.isEmpty, !maths.contains(where: { $0.contains("=") }) else { return false }
            return maths.filter { has(ratio, $0) }.count > 1 || !words.allSatisfy(isHarmless)
        }
    }

    /// Whether a word is one that says nothing about a sum, or is a letter away from one: "Work oul".
    private static func isHarmless(_ word: String) -> Bool {
        if plain.contains(word) || pageWords.contains(word) { return true }
        guard word.count >= 4 else { return false }
        let letters = Array(word)
        return plain.union(pageWords).contains { other in
            guard abs(other.count - letters.count) <= 1, other.count >= 4 else { return false }
            let theirs = Array(other)
            var start = 0, end = 0
            while start < min(letters.count, theirs.count), letters[start] == theirs[start] { start += 1 }
            while end < min(letters.count, theirs.count) - start, letters[letters.count - 1 - end] == theirs[theirs.count - 1 - end] { end += 1 }
            return max(letters.count, theirs.count) - start - end <= 1
        }
    }

    // MARK: Tidying the words

    /// The same words with one way of writing each sign, on one line, without marks, labels and instructions about working.
    static func cleaned(_ input: String) -> String {
        // (One part under the words over them all, "Solve, for 0 ≤ x < 360°," then "(b) tan x = 3": its letter says nothing.
        // Two of them are two questions, and stay as they are.)
        let part = #"^\s*\((?:[a-h]|[ivx]{1,4})\)\s*(?:\([ivx]{1,4}\)\s*)?(?=[A-Za-zθαβφ\d√(−-])"#
        var lines = input.components(separatedBy: .newlines)
        let parts = lines.indices.filter { lines[$0].range(of: part, options: .regularExpression) != nil }
        if parts.count == 1, parts[0] > 0 { lines[parts[0]] = lines[parts[0]].replacingOccurrences(of: part, with: "", options: .regularExpression) }
        var text = lines.map { line in
            // (Not the (2) of f(2) or sin (30).)
            line.replacingOccurrences(of: #"(?:(?<!sin|cos|tan|sec|cot|csc)(?<=\S)\s+|(?<=[.?;:°])|^\s*)[\[(]\s*(?:total\s*(?:for\s*[^)\]]*)?)?\d{1,2}\s*(?:marks?)?\s*[\])]\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        }.joined(separator: " ")
        for (from, to) in [("−", "-"), ("–", "-"), ("—", "-"), ("⩽", "≤"), ("≦", "≤"), ("<=", "≤"), ("⩾", "≥"), ("≧", "≥"), (">=", "≥"), ("º", "°"), ("˚", "°"), ("∘", "°"),
                           ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("\t", " "), ("¦", " "), ("ϕ", "φ"), ("ϑ", "θ"), ("≡", "≡"), ("’", "'")] where text.contains(from) {
            text = text.replacingOccurrences(of: from, with: to)
        }
        let swaps: [(String, String)] = [
            (#"^\s*(?:Q(?:uestion)?\s?\d{1,2}\s?[:.)]?\s+(?=\D)|\d{1,2}[.)]\s+)"#, ""), (#"^\s*(?:\([a-z]{1,3}\)|[a-z]\))\s*(?=[A-Za-z(\d])"#, ""), (#"^\s*\([ivx]{1,4}\)\s*"#, ""),
            // ("5 Solve tan θ + …": a question's number with nothing after it.)
            (#"^\s*\d{1,2}\s+(?=(?-i:[A-Z])(?!(?:sin|cos|tan|sec|cot|csc|cosec|arc)\w*\b)[a-z]{2,}\b)"#, ""),
            (#"\(\s?\d{1,2} marks?\s?\)|\[\s?\d{1,2} marks?\s?\]"#, " "),
            // What papers say about how to work, which changes nothing about the answer.
            (#"in this question,? you (?:must|should) show[^.]*\.?"#, " "), (#"you (?:must|should) show[^.]*\.?"#, " "), (#"show (?:all |full |clear |each |every |detailed )*(?:of )?(?:your |stages? of |steps? of )*(?:working|reasoning|method)(?: clearly)?(?: out)?\.?"#, " "),
            (#"solutions (?:based|relying)[^.]*not acceptable\.?"#, " "), (#"(?:showing|show) (?:all |each |clear |your |full |detailed |algebraic )*(?:stages? of |steps? of )?(?:your )?(?:working|reasoning|method)\b"#, " "),
            (#",? ?(?:without (?:using |the use of )?(?:a |your )?calculator|using algebra|(?:you )?(?:do|must|should|may|can|are)(?: not|n't)?(?: to)? use a calculator|using (?:a|your) calculator),?"#, " "),
            (#"∈\s?ℝ"#, " "), (#"\s+"#, " "),
        ]
        for (pattern, with) in swaps { text = text.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive]) }
        return withoutMethod(withoutPicture(text.trimmingCharacters(in: .whitespaces)))
    }

    static let verbs = #"(?:find|solve|work out|calculate|evaluate|determine|state|write down|write|show|prove|express|simplify|give|obtain|what (?:is|are)|convert|estimate|expand|sketch|draw)"#

    /// "By first writing 5cos θ − 12sin θ in the form R cos(θ + α), solve …", "Use the substitution t = tan x to solve …", "… using a double angle
    /// formula": how it's to be worked, which changes nothing about the answer. (An approximation, or a value given to be used, does.)
    private static func withoutMethod(_ input: String) -> String {
        var text = input
        func isOnlyMethod(_ clause: String) -> Bool {
            !has(#"\b(?:approximat\w*|small|iterat\w*|formula booklet|model|degrees?|radians?|estimates?)\b|≈"#, clause) && !has(#"=\s?-?[\d.]+(?:\s?/\s?\d+)?(?![\d.]*\s?[A-Za-z(√π+*/²^-])|\d\.\d"#, clause)
        }
        while let (range, parts) = groups(#"(?:^|(?<=[.;:] )|(?<=[.;:]))(\s*(?:(?:hence|and|so|now|then|therefore),? )?)(?:by|using|use|through|with the (?:help|aid) of)\b([^.;]*?)(?:,| to| and)\s+(?:(?:hence|or otherwise),? )*(?=(?:find|solve|work out|calculate|evaluate|determine|show|prove|express|simplify|write|obtain)\b)"#, in: text), isOnlyMethod(parts[2]) {
            text.replaceSubrange(range, with: parts[1])
        }
        if let (range, _) = groups(#",?\s*\b(?:by|using)\s+(?:(?:an?|the|your|suitable|appropriate|trigonometric|trig|double|half|compound|addition|angles?|pythagorean|quadratic|algebraic|formulae?|rules?|identity|identities|methods?|substitution|factorising|factorizing|factorisation|squaring|both|sides|exact|values|special|triangles?|table|graph|and|or|of|otherwise)\b ?)+(?=[.;,]|$)"#, in: text), range.lowerBound > text.startIndex {
            text.replaceSubrange(range, with: "")
        }
        return text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    /// "Here is the graph of y = sin x° for 0 ≤ x ≤ 360. Use algebra to solve sin x° = −0.72 …": what a drawing shows, where the question
    /// after it says all it needs by itself.
    private static func withoutPicture(_ text: String) -> String {
        guard let (range, _) = groups(#"^(?:here is|here are|this is|the (?:diagram|figure|graph|sketch|picture)(?: below| above| opposite)?(?: shows?| is)?|figure \d+ shows)\b[^.]*?\.(?=\s*[A-Z])\s*"#, in: text) else { return text }
        let rest = String(text[range.upperBound...])
        return trigEquationIsIn(rest) && !has(#"\b(?:graphs?|curves?|diagram|figure|sketch|points?|shown|above|below|lines?|triangle|sector|shaded)\b|(?-i:\b[A-Z]\b)|\by\b"#, rest) ? rest : text
    }

    private static func trigEquationIsIn(_ text: String) -> Bool { split(text).maths.contains { trigEquation($0) != nil } }

    /// An answer in words, with its steps.
    static func told(_ answers: [MathLine], _ steps: [Step], close: String? = nil, note: String? = nil) -> Reading {
        var problem = Problem(kind: .worded(question: "", answers: answers), text: "", usesDecimals: false, angles: MathSettings.angles)
        problem.lead = steps
        problem.approximation = close
        problem.note = note
        problem.isTogether = answers.count > 1
        return .answer(problem)
    }

    static func groups(_ pattern: String, in text: String) -> (range: Range<String.Index>, parts: [String])? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let whole = Range(match.range, in: text) else { return nil }
        return (whole, (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
    }

    static func has(_ pattern: String, _ text: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }

    /// An angle as a number, 360° or 3π/2, with its unit if it has one.
    static let size = #"-?\s?(?:\(?-?\s?(?:\d+(?:\.\d+)?\s?)?(?:π|pi)\)?(?:\s?/\s?\(?\d+\)?)?|\(?\d+(?:\.\d+)?\)?(?:\s?/\s?\(?\d+\)?\s?(?:π|pi))?)(?:\s?(?:°|degrees?\b|radians?\b|rads?\b|ᶜ))?"#
    /// A letter that stands for an angle.
    static let letter = #"[A-Za-zθαβγφ]"#

    static func angle(_ written: String) -> (value: Expr, unit: AngleUnit?)? {
        var text = written, unit: AngleUnit?
        if text.contains("°") || has(#"degree"#, text) { unit = .degrees } else if has(#"rad|ᶜ"#, text) { unit = .radians }
        text = text.replacingOccurrences(of: #"\s?(?:°|degrees?|radians?|rads?|ᶜ)"#, with: "", options: [.regularExpression, .caseInsensitive])
        if text.contains("π") || has("pi", text) {
            guard unit != .degrees else { return nil }
            unit = .radians
        }
        guard let value = Parser.expression(text), value.symbols.isEmpty, value.evaluate() != nil else { return nil }
        return (Simplify.run(value), unit)
    }

    /// Takes the range, the unit and how the answer is to be given out of the words.
    static func takeConditions(_ question: inout Question) {
        var text = question.text
        var units = Set<AngleUnit>()
        func take(_ pattern: String, with: String = " ") -> [String]? {
            guard let (range, parts) = groups(pattern, in: text) else { return nil }
            text.replaceSubrange(range, with: with)
            return parts
        }
        func setRange(_ low: String, _ high: String, _ withLow: Bool, _ withHigh: Bool, _ letter: String?) {
            guard let a = angle(low), let b = angle(high), let from = a.value.evaluate(), let to = b.value.evaluate(), from < to else { question.isBroken = true; return }
            // (Said twice over is no trouble, if it's the same.)
            if let already = question.range { if already.low != a.value || already.high != b.value || already.includesLow != withLow || already.includesHigh != withHigh || question.rangeOf != letter { question.isBroken = true }; return }
            var unit = a.unit ?? b.unit
            if let one = a.unit, let two = b.unit, one != two { question.isBroken = true }
            // Bare numbers: 0 to 360 is degrees. A few units is radians.
            if unit == nil { unit = max(abs(from), abs(to)) >= 45 ? .degrees : .radians }
            if let unit { units.insert(unit) }
            question.range = AngleRange(low: a.value, high: b.value, includesLow: withLow, includesHigh: withHigh)
            question.rangeOf = letter
        }
        // 0° ≤ x ≤ 360°, or the other way round
        while let found = take(#"(?<![\w.)°])(\#(size))\s?(≤|<)\s?(\#(letter))\s?°?\s?(≤|<)\s?(\#(size))(?![\w(])"#) { setRange(found[1], found[5], found[2] == "≤", found[4] == "≤", found[3]) }
        while let found = take(#"(?<![\w.)°])(\#(size))\s?(≥|>)\s?(\#(letter))\s?°?\s?(≥|>)\s?(\#(size))(?![\w(])"#) { setRange(found[5], found[1], found[4] == "≥", found[2] == "≥", found[3]) }
        // "in the interval [0, 2π)", "x ∈ [−π, π]"
        if let found = take(#"(?:(?:\b(\#(letter))\s?∈\s?)|(?<=interval )|(?<=range )|(?<=domain )|(?<=in ))([\[(])\s?(\#(size))\s?,\s?(\#(size))\s?([\])])"#) {
            setRange(found[3], found[4], found[2] == "[", found[5] == "]", found[1].isEmpty ? nil : found[1])
        }
        // "between 0° and 360°", "from 0 to 2π", "in the range 0° to 360°"
        if question.range == nil, let found = take(#"\b(?:between|from|range|interval)(?: of)?\s+(\#(size))\s+(?:and|to)\s+(\#(size))(?![\w(])"#) { setRange(found[1], found[2], true, true, nil) }
        if question.range == nil, let found = take(#"(?<![\w.)=+*/-])(\#(size)) to (\#(size))(?![\w(])"#), found[1].contains(where: { "°π".contains($0) }) || found[2].contains(where: { "°π".contains($0) }) {
            setRange(found[1], found[2], true, true, nil)
        }

        // "x is acute", "the obtuse angle θ"
        let kinds = ["acute", "obtuse", "reflex"].filter { has(#"\b\#($0)\b"#, text) }
        if kinds.count == 1, !has(#"\bnot (?:an? )?\#(kinds[0])\b"#, text), question.range == nil {
            question.kind = kinds[0]
            _ = take(#"\b(?:(?:and|where|when|if|such that|that|,)\s+)*(\#(letter)|angle|it)?\s*(?:is|are|both|being)?\s*(?:an? |the |both )*\#(kinds[0])(?: angles?)?\b"#)
        } else if kinds.count == 1, !has(#"\bnot (?:an? )?\#(kinds[0])\b"#, text), let range = question.range, units.count == 1, let unit = units.first, let low = range.low.evaluate(), let high = range.high.evaluate() {
            // "… for 0° ≤ x ≤ 360°, giving only the obtuse solution": the part of the range that's obtuse.
            let quarter = unit == .degrees ? 90.0 : .pi / 2, (from, to) = kinds[0] == "acute" ? (0.0, 1.0) : (kinds[0] == "obtuse" ? (1, 2) : (2, 4))
            func edge(_ quarters: Double) -> Expr { unit == .degrees ? .integer(Int(quarters * 90)) : Simplify.run(.multiply([.fraction(Int(quarters), 2), .pi])) }
            if low <= from * quarter + 1e-9, high >= to * quarter - 1e-9,
               take(#",?\s*\b(?:(?:and|where|when|if|such that|given that|that|giving|give|find|only|write down|state)\s+)*(?:(\#(letter))|the angle|angle|it)?\s*(?:is|being)?\s*(?:an? |the |only )*\#(kinds[0])(?: (?:angle|solution|value|root|answer))?(?: only)?\b"#) != nil {
                question.range = AngleRange(low: edge(from), high: edge(to), includesLow: false, includesHigh: false)
            }
        } else if !kinds.isEmpty { question.isBroken = question.range == nil }
        if question.range == nil, question.kind == nil, let found = take(#"\b(?:(?:and|where|when|if|such that|that|,)\s+)*(\#(letter)|angle|it)?\s*(?:is|are|lies?|being)?\s*in the (first|second|third|fourth|1st|2nd|3rd|4th) quadrant\b"#) {
            question.kind = ["first": "first", "1st": "first", "second": "second", "2nd": "second", "third": "third", "3rd": "third"][found[2].lowercased()] ?? "fourth"
        }

        question.text = text
        takeRounding(&question)
        text = question.text
        if let named = question.unit { units.insert(named) }
        if question.rounding?.places == 0, units.contains(.radians) { question.isBroken = true }

        // The unit, in words.
        while let found = take(#",?\s*\bwhere (?:the )?\d+(?:\.\d+)? is (?:measured )?in (radians|degrees)\b"#) { units.insert(found[1].lowercased() == "radians" ? .radians : .degrees) }
        if take(#",?\s*\b(?:(?:in|as)\s+)?(?:exact\s+)?(?:terms|multiples?) of (?:π|pi\b)"#) != nil { question.wantsPi = true; units.insert(.radians) }
        while let found = take(#",?\s*\b(?:(?:where|with|and|if)\s+)*(?:(?:the\s+)?(?:angles?|\#(letter))\s+)?(?:(?:is|are|being)\s+)?(?:measured\s+)?(?:given\s+)?in (radians|degrees)\b"#) { units.insert(found[1].lowercased() == "radians" ? .radians : .degrees) }
        if has(#"\bexact(?:ly)?\b"#, text) { question.wantsExact = true }
        if has(#"\d\s?°|\)\s?°|\b\#(letter)°"#, text) { units.insert(.degrees) }
        if has(#"(?:sin|cos|tan|sec|cosec|csc|cot)[^=]{0,14}(?:π|\bpi\b)"#, text) { units.insert(.radians) }
        // (An angle with its own unit in a sum: sin 2 rad, cos(0.7 radians), sin(1.5ᶜ).)
        while let found = take(#"(\d|π|\))\s?(?:radians?\b|rads?\b|ᶜ|\^c\b)"#, with: "§") {
            units.insert(.radians)
            text = text.replacingOccurrences(of: "§", with: found[1])
        }
        if units.count > 1 { question.isBroken = true }
        // (With both units about, two questions ran together. Radians, so that a bare sin 2 is refused: which of a set comes first changes from run to run.)
        question.unit = units.count > 1 ? .radians : units.first
        if let kind = question.kind {
            let quarter: Expr = question.unit == .radians ? .multiply([.half, .pi]) : .integer(90)
            func turns(_ n: Int) -> Expr { Simplify.run(.multiply([.integer(n), quarter])) }
            let ends = ["acute": (0, 1), "obtuse": (1, 2), "reflex": (2, 4), "first": (0, 1), "second": (1, 2), "third": (2, 3), "fourth": (3, 4)][kind] ?? (0, 4)
            question.range = AngleRange(low: turns(ends.0), high: turns(ends.1), includesLow: false, includesHigh: false, name: ["acute", "obtuse", "reflex"].contains(kind) ? (kind == "reflex" ? "a reflex angle" : "an \(kind) angle") : "in the \(kind) quadrant")
        }
        question.text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// "correct to 3 significant figures", "to the nearest degree", taken out of the words.
    static func takeRounding(_ question: inout Question) {
        var text = question.text
        func take(_ pattern: String) -> [String]? {
            guard let (range, parts) = groups(pattern, in: text) else { return nil }
            text.replaceSubrange(range, with: " ")
            return parts
        }
        let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "1": 1, "2": 2, "3": 3, "4": 4, "5": 5, "6": 6]
        let howMany = #"(?:(?:correct|rounded|accurate|rounding|given|each)\s+)*(?:to|correct to)?\s*(?:at least )?(one|two|three|four|five|[1-6])\s?"#
        if let found = take(howMany + #"(?:decimal places?|d\.?\s?p\b\.?)"#), let count = counts[found[1].lowercased()] {
            question.rounding = AnswerRounding(places: count, words: "\(count) decimal place\(count == 1 ? "" : "s")")
        }
        if let found = take(howMany + #"(?:significant (?:figures?|digits?)|sig\.?\s?figs?\b\.?|s\.?\s?f\b\.?)"#), let count = counts[found[1].lowercased()] {
            if question.rounding != nil { question.isBroken = true }
            question.rounding = AnswerRounding(figures: count, words: "\(count) significant figure\(count == 1 ? "" : "s")")
        }
        if let found = take(#"(?:(?:correct|rounded|accurate|rounding|given|each)\s+)*to the nearest (0\.1|tenth|hundredth|whole|0\.01|integer)?\s?(?:of a )?(degrees?|number|integer|°)?"#) {
            let step = found[1].lowercased(), places = ["0.1", "tenth"].contains(step) ? 1 : (["0.01", "hundredth"].contains(step) ? 2 : 0)
            if question.rounding != nil || (step.isEmpty && found[2].isEmpty) { question.isBroken = true }
            question.rounding = AnswerRounding(places: places, words: places == 0 ? "the nearest degree" : "\(places) decimal place\(places == 1 ? "" : "s")")
            if found[2].lowercased().hasPrefix("degree") || found[2] == "°" { question.unit = .degrees }
        }
        question.text = text
    }

    // MARK: Words and maths

    /// Words that ask for the solutions or the value of the maths beside them and say nothing else about it.
    static let plain: Set<String> = [
        "solve", "find", "determine", "calculate", "work", "out", "evaluate", "write", "down", "give", "giving", "given", "obtain", "what", "is", "are", "the", "an", "all", "any", "every", "each",
        "both", "of", "for", "to", "in", "on", "by", "and", "or", "that", "which", "when", "where", "with", "values", "value", "solutions", "solution", "roots", "root", "equation", "equations", "angle", "angles",
        "size", "sizes", "following", "exact", "exactly", "answer", "answers", "your", "correct", "appropriate", "necessary", "possible", "interval", "range", "domain", "between", "satisfy",
        "satisfies", "satisfying", "such", "hence", "otherwise", "using", "lie", "lies", "lying", "this", "these", "it", "as", "has", "one", "if", "please", "then", "so", "within", "over", "from", "stating",
        "state", "stated", "use", "used", "algebra", "algebraic", "algebraically", "non-exact", "inexact", "suitable", "different", "distinct", "there", "present", "integer", "integers",
        "leave", "leaving", "form", "simplest", "surd", "surds", "fraction", "simplified", "fully", "real", "calculator", "unknown", "let", "nearest", "required", "simplify", "expression", "compute", "obtained", "true", "its",
    ]

    private static let shortWords: Set<String> = ["is", "of", "to", "in", "on", "by", "or", "if", "as", "it", "at", "be", "an", "no", "so", "up", "do", "we", "he", "us", "my", "me", "am", "pm", "cm", "mm", "km", "go", "eg", "ie"]

    /// Whether a token is a word, not maths: "solve", not "sinx" or "2cos".
    static func isWord(_ token: some StringProtocol) -> Bool {
        let core = token.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:?!()'"))
        // (−cos 50° isn't one.)
        guard core.count >= 2, !core.hasPrefix("-"), core.allSatisfy({ $0.isLetter && $0 != "π" || $0 == "-" || $0 == "'" }), core.contains(where: \.isLetter) else { return false }
        // (Two letters side by side are a product, bx, unless they're one of the short words.)
        if core.count == 2, !shortWords.contains(core.lowercased()) { return false }
        if core.range(of: #"^(?:[a-z]?(?:arc)?(?:sin|cos|tan|sec|cosec|csc|cot)[xyztuvAθαβφ]?|pi|xy|ln|log)$"#, options: [.regularExpression, .caseInsensitive]) != nil { return false }
        return true
    }

    /// The words of some text, and the maths between them.
    static func split(_ text: String) -> (words: [String], maths: [String]) {
        var words: [String] = [], maths: [String] = [], run: [String] = []
        let tokens = text.split(separator: " ").map(String.init)
        func close() {
            let joined = run.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:?"))
            if !joined.isEmpty { maths.append(joined) }
            run = []
        }
        for (index, token) in tokens.enumerated() {
            // ("a" before a word is a word: "a solution".)
            let isArticle = run.isEmpty && ["a", "A", "I"].contains(token) && index + 1 < tokens.count && isWord(tokens[index + 1])
            if isWord(token) || isArticle {
                close()
                if !isArticle { words.append(token.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:?!()'")).lowercased()) }
            } else {
                run.append(token)
                // (A sentence or a clause ends the maths: "cos x = 0.65, find".)
                if let last = token.last, ".;?".contains(last) || (last == "," && !token.contains("(")) { close() }
            }
        }
        close()
        return (words, maths)
    }

    /// One side = the other, with one letter in it that's inside a sine, a cosine or a tangent.
    static func trigEquation(_ maths: String) -> (equation: Equation, letter: String)? {
        let sides = maths.components(separatedBy: "=")
        guard sides.count == 2, let left = Parser.expression(sides[0]), let right = Parser.expression(sides[1]) else { return nil }
        let symbols = left.symbols.union(right.symbols)
        guard symbols.count == 1, let x = symbols.first, TrigEquations.hasAngle(left - right, x) else { return nil }
        return (Equation(left: left, right: right), x)
    }

    // MARK: Equations

    private static func equation(_ question: Question) -> Reading? {
        var question = question
        question.text = question.text.replacingOccurrences(of: "≡", with: "=")
        var (words, maths) = split(question.text)
        maths.removeAll { $0 == "," }
        // f(x) = 2 sin x − 1, then f(x) = 0
        if let index = maths.firstIndex(where: { groups(#"^([a-z])\s?\(\s?(\#(letter))\s?\)\s?=\s?(.+)$"#, in: $0).map { $0.parts[3].contains($0.parts[2]) } ?? false }),
           let definition = groups(#"^([a-z])\s?\(\s?(\#(letter))\s?\)\s?=\s?(.+)$"#, in: maths[index])?.parts, maths.count > 1 {
            maths.remove(at: index)
            let name = NSRegularExpression.escapedPattern(for: definition[1] + "(" + definition[2] + ")")
            maths = maths.map { $0.replacingOccurrences(of: name, with: "(" + definition[3] + ")", options: .regularExpression) }
        }
        if let reading = inequality(question, words, maths) { return reading }
        takeSigns(&question)
        if !question.signs.isEmpty { (words, maths) = split(question.text) }
        let found = maths.compactMap { item in trigEquation(item).map { (item, $0) } }
        guard let (written, (equation, x)) = found.first else { return nil }
        // What there is besides the equation: only its letter, said again.
        var others = maths.filter { $0 != written && $0 != x && $0 != x + "°" }
        // "One solution is x = 23.6°. Find the other": every solution, and that one left out.
        if others.count == 1, words.contains(where: { ["other", "another", "second"].contains($0) }), let told = groups(#"^(\#(letter))\s?=\s?(\#(size))$"#, in: others[0]), told.parts[1] == x, let value = angle(told.parts[2]), let known = value.value.evaluate(),
           value.unit == nil || question.unit == nil || value.unit == question.unit {
            question.known = known
            others = []
            words.removeAll { ["other", "another", "second", "one"].contains($0) }
        }
        // "Prove that … = …": whether the two sides are always equal.
        if words.contains(where: { ["show", "prove", "verify"].contains($0) }) {
            guard others.isEmpty, found.count == 1, question.range == nil, question.kind == nil, words.allSatisfy({ plain.contains($0) || ["show", "prove", "verify", "identity"].contains($0) }) else { return .refused }
            let problem = Problem(kind: .solve([equation], unknowns: [x]), text: written, usesDecimals: false, angles: question.unit)
            guard let solution = Engine.solve(problem, angles: question.unit ?? .degrees), solution.answers.isEmpty, solution.note?.hasPrefix("True") == true else { return .refused }
            return .answer(problem)
        }
        // "the smallest positive solution", "how many solutions"
        var asked = " " + words.joined(separator: " ") + " ", first: Int?, isFromNought = false
        func take(_ pattern: String) -> Bool {
            guard let range = asked.range(of: pattern, options: .regularExpression) else { return false }
            asked.replaceSubrange(range, with: " ")
            return true
        }
        if take(#" how many (?:different |real )?(?:solutions|roots|values|angles) (?:does |do |are there (?:to |for |of )?)?"#) || take(#" (?:the )?number of (?:real |different )?(?:solutions|roots|values) "#) {
            question.pick = .count
            _ = take(#" (?:have|there) "#)
        } else if take(#" (?:the )?sum of (?:all )?(?:the )?(?=solutions|values|roots|angles)"#) {
            question.pick = .sum
        } else if let range = asked.range(of: #" (?:the )?(?:(?:two|three|four|five|six) (?:smallest|least|lowest)|(?:smallest|least|lowest|first) (?:two|three|four|five|six)) (?:positive )?(?=(?:solution|value|root|angle)s )"#, options: .regularExpression) {
            // "The two smallest positive solutions"
            let said = asked[range]
            first = ["two": 2, "three": 3, "four": 4, "five": 5, "six": 6].first { said.contains(" \($0.key) ") }?.value
            if question.range == nil {
                guard said.contains("positive") else { return .refused }
                isFromNought = true
            } else if said.contains("positive"), question.range?.low.evaluate() ?? 0 < 0 { question.isBroken = true }
            asked.replaceSubrange(range, with: " ")
        } else if take(#" (?:the )?(?:smallest|least|lowest) positive "#) {
            if question.range == nil {
                isFromNought = true
            } else if question.range?.low.evaluate() ?? 0 < 0 { question.isBroken = true }
            question.pick = .smallest
        } else if take(#" (?:the )?(?:smallest|least|lowest) (?=value|solution|root|angle)"#) {
            question.pick = .smallest
        } else if take(#" (?:the )?(?:largest|greatest|biggest) (?=value|solution|root|angle)"#) {
            question.pick = .largest
        }
        if question.pick != .all, question.range == nil, !isFromNought { return .refused }
        if question.pick == .all, let range = asked.range(of: #" (?:the )?(two|three|four|five|six|seven|eight|both)(?= (?:(?:possible|different|real|distinct|exact) )*(?:values|solutions|roots|angles|answers) )"#, options: .regularExpression) {
            question.count = ["two": 2, "both": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8][asked[range].split(separator: " ").last.map(String.init) ?? ""]
            asked.replaceSubrange(range, with: " ")
        }
        words = asked.split(separator: " ").map(String.init)
        let isPlain = words.allSatisfy { plain.contains($0) } && others.isEmpty && found.count == 1 && !question.isBroken && (question.rangeOf == nil || question.rangeOf == x)
        guard isPlain else { return .refused }
        var unit = question.unit
        // (A letter outside the sine as well only makes sense in radians. No unit anywhere: the app's own setting.)
        if unit == nil, question.range != nil, question.kind == nil { unit = .degrees }
        if question.kind != nil, unit == nil { unit = .degrees }
        var problem = Problem(kind: .solve([equation], unknowns: [x]), text: written, usesDecimals: written.contains("."), angles: unit)
        problem.trig = TrigAsk(range: question.range, rounding: question.wantsPi ? nil : question.rounding, pick: question.pick, first: first, known: question.known, signs: question.signs)
        // The smallest positive ones: in the first turn, or as many turns as it takes.
        if isFromNought {
            guard question.signs.allSatisfy({ $0.letter == x }) else { return .refused }
            for turns in [1, 2, 4] {
                problem.trig?.range = AngleRange(low: .zero, high: unit == .radians ? .multiply([.integer(2 * turns), .pi]) : .integer(360 * turns), includesLow: false)
                if let solution = Engine.solve(problem, angles: unit ?? .degrees), solution.answers.count == first ?? 1 { return .answer(problem) }
            }
            return .refused
        }
        // (One the solver can make nothing of isn't left to a rule that would take no notice of the range.)
        guard question.signs.allSatisfy({ $0.letter == x }), let solution = Engine.solve(problem, angles: unit ?? .degrees), question.count == nil || question.count == solution.answers.count else { return .refused }
        return .answer(problem)
    }

    /// "… giving only the solution for which sin θ < 0", "Given that cos θ is negative, solve …": which of the solutions are wanted.
    private static func takeSigns(_ question: inout Question) {
        guard question.text.contains("=") else { return }
        while let (range, parts) = groups(#",?\s*\b(?:(?:giving|give|find|and|only|the|those|that|solutions?|values?|angles?|one)\s+)*(?:of (?-i:\#(letter)) )?(?:for which|where|such that|with|when|given that|if)\s+(sin|cos|tan)\s?\(?(?-i:(\#(letter)))\)?\s?(?:(<|>)\s?0(?!\.?\d)|is (positive|negative)\b)"#, in: question.text), let function = MathFunction(rawValue: parts[1].lowercased()) {
            question.signs.append(TrigSign(function: function, letter: parts[2], isMore: parts[3] == ">" || parts[4].lowercased() == "positive"))
            question.text.replaceSubrange(range, with: " , ")
        }
    }

    // MARK: Inequalities

    /// "Solve 2 sin x > 1 for 0° ≤ x ≤ 360°": where the graph is above, between the places it crosses.
    private static func inequality(_ question: Question, _ words: [String], _ maths: [String]) -> Reading? {
        // (The letter may be said first: "the values of x for which sin x > 0.5".)
        let maths = maths.filter { $0.count > 1 } + maths.filter { $0.count == 1 }
        guard maths.count == 1 || maths.count == 2 && maths[1].count == 1, let parts = groups(#"^([^<>≤≥=]+)([<>≤≥])([^<>≤≥=]+)$"#, in: maths[0])?.parts,
              let left = Parser.expression(parts[1]), let right = Parser.expression(parts[3]), left.symbols.union(right.symbols).count == 1, let x = left.symbols.union(right.symbols).first, TrigEquations.hasAngle(left - right, x) else { return nil }
        let extra: Set<String> = ["inequality", "set", "greater", "less"]
        guard !question.isBroken, let range = question.range, question.kind == nil, question.rangeOf == nil || question.rangeOf == x, words.allSatisfy({ plain.contains($0) || extra.contains($0) }), let unit = question.unit else { return .refused }
        let problem = Problem(kind: .solve([Equation(left: left, right: right)], unknowns: [x]), text: maths[0], usesDecimals: false, angles: unit)
        return MathSettings.$angles.withValue(unit) {
            guard let low = range.low.evaluate(), let high = range.high.evaluate() else { return .refused }
            var whole = problem
            whole.trig = TrigAsk(range: AngleRange(low: range.low, high: range.high))
            guard let solution = Engine.solve(whole, angles: unit) else { return .refused }
            let cuts = solution.answers.compactMap { $0.parts.last?.evaluate() }
            // (tan and the ones over something jump from top to bottom where they've no value: their graphs aren't followed here.)
            let known: Set<MathFunction> = [.sin, .cos]
            guard cuts.count == solution.answers.count, TrigValues.functions(in: left - right).allSatisfy({ if case .function(let function, _) = $0 { known.contains(function) } else { false } }), !Engine.hasSymbolicDenominator(left - right) else { return .refused }
            let isMore = parts[2] == ">" || parts[2] == "≥", isLoose = parts[2] == "≥" || parts[2] == "≤"
            let f = TrigEquations.compiled(left - right, x)
            var edges = [low] + cuts.filter { $0 > low + 1e-9 && $0 < high - 1e-9 } + [high]
            edges = TrigEquations.distinct(edges, 1e-9)
            // (Where the graph only touches, and touching counts, the two parts are one.)
            func holds(_ a: Double, _ b: Double) -> Bool { (f((a + b) / 2) > 0) == isMore }
            if isLoose { edges = edges.indices.filter { $0 == 0 || $0 == edges.count - 1 || !(holds(edges[$0 - 1], edges[$0]) && holds(edges[$0], edges[$0 + 1])) }.map { edges[$0] } }
            var isRounded = false
            func written(_ value: Double) -> String {
                let isNice = unit == .degrees ? abs(value - value.rounded()) < 1e-9 : Format.text(TrigEquations.angle(value)).contains("π") || value == 0
                if !isNice { isRounded = true }
                return (isNice ? Format.text(TrigEquations.angle(value)) : (question.rounding ?? AnswerRounding(places: unit == .degrees ? 1 : 3, words: "")).text(value)) + (unit == .degrees ? "°" : "")
            }
            let isIn = zip(edges, edges.dropFirst()).map { holds($0, $1) }
            var pieces: [String] = []
            for (index, (a, b)) in zip(edges, edges.dropFirst()).enumerated() {
                // (Where the two sides are only equal, with neither part beside it: sin x ≤ 0 has x = 0° as well as 180° ≤ x ≤ 360°.)
                if isLoose, !isIn[index], index == 0 || !isIn[index - 1], cuts.contains(where: { abs($0 - a) < 1e-9 }), index > 0 || range.includesLow { pieces.append("\(x) = \(written(a))") }
                guard isIn[index] else { continue }
                func isCut(_ value: Double) -> Bool { cuts.contains { abs($0 - value) < 1e-9 } }
                // (At the ends of the range the sign is the range's own, unless the graph crosses just there.)
                let start = isCut(a) ? isLoose && (a > low + 1e-9 || range.includesLow) : range.includesLow, end = isCut(b) ? isLoose && (b < high - 1e-9 || range.includesHigh) : range.includesHigh
                pieces.append("\(written(a)) \(start ? "≤" : "<") \(x) \(end ? "≤" : "<") \(written(b))")
            }
            if isLoose, isIn.last == false, range.includesHigh, cuts.contains(where: { abs($0 - high) < 1e-9 }) { pieces.append("\(x) = \(written(high))") }
            // (Touching pieces, or none at all, need more words than this has.)
            guard (1...8).contains(pieces.count), zip(pieces, pieces.dropFirst()).allSatisfy({ one, two in one.split(separator: " ").last != two.split(separator: " ").first }) else { return .refused }
            var answer = Problem(kind: .worded(question: "", answers: pieces.map { MathLine(.symbol($0)) }), text: "", usesDecimals: false, angles: unit)
            if isRounded, question.rounding == nil { answer.note = "Angles that don't come out whole are to \(unit == .degrees ? "1 decimal place" : "3 decimal places")." }
            answer.lead = [Step("Solve it as an equation first", "These are the places where the two sides are equal.", solution.steps.isEmpty ? solution.answers : [MathLine(left, right)]).hinted(nil, "Put = in place of the inequality sign, and find where the two sides are equal.")] + solution.steps + [Step("Look at the graph between them", "Try a value in each part, or sketch it: the left side is \(isMore ? "greater" : "less") in \(pieces.count == 1 ? "this part" : "these parts").", pieces.map { MathLine(.symbol($0)) }).hinted(nil, "Try a value in each part, or sketch the graph. Keep the parts where the left side is \(isMore ? "greater" : "less").")]
            return .answer(answer)
        }
    }

    // MARK: Values

    /// "Find the exact value of cos 30° sin 60°", "sin 2 rad", "tan θ when θ = π/4".
    private static func value(_ question: Question) -> Problem? {
        let (words, maths) = split(question.text)
        let isShown = words.contains { ["show", "prove", "verify"].contains($0) }
        guard question.range == nil, question.kind == nil, !question.isBroken, words.allSatisfy({ plain.contains($0) || isShown && ["show", "prove", "verify", "exactly"].contains($0) }), (1...3).contains(maths.count) else { return nil }
        // "Show that cos 15° = (√6 + √2)/4": the left worked out, and whether it is what it says.
        if isShown {
            guard maths.count == 1, case let sides = maths[0].components(separatedBy: "="), sides.count == 2, let left = Parser.expression(sides[0]), let right = Parser.expression(sides[1]), left.containsTrig, left.symbols.isEmpty, right.symbols.isEmpty else { return nil }
            var problem = Problem(kind: .evaluate(left), text: question.text, usesDecimals: false, angles: question.unit)
            problem.writtenAnswer = right
            problem.trig = TrigAsk(wantsExact: true)
            guard let solution = Engine.solve(problem, angles: question.unit ?? .degrees), solution.note?.contains("right") == true else { return nil }
            return problem
        }
        var values: [String: Expr] = [:]
        var wanted: [Expr] = []
        for item in maths {
            if let parts = groups(#"^(\#(letter))\s?=\s?([^=]+)$"#, in: item)?.parts, let value = Parser.expression(parts[2]), value.symbols.isEmpty {
                guard values[parts[1]] == nil else { return nil }
                values[parts[1]] = value
            } else {
                let sum = item.replacingOccurrences(of: #"\s?=\s?\??$"#, with: "", options: .regularExpression)
                guard !sum.contains("="), let expr = Parser.expression(sum), !(expr.symbols.isEmpty && expr.number != nil) else { return nil }
                wanted.append(expr)
            }
        }
        // (The letter said again: "Find the value of x".)
        guard wanted.count == 1, let expr = wanted.first, expr.containsTrig, expr.symbols == Set(values.keys) else { return nil }
        // An angle with no unit is left to the app's own setting.
        let decimals = question.text.range(of: #"\d\.\d"#, options: .regularExpression) != nil
        var problem = Problem(kind: values.isEmpty ? .evaluate(expr) : .substitute(expr, values: values), text: question.text, usesDecimals: decimals, angles: question.unit)
        problem.trig = TrigAsk(rounding: question.rounding, wantsExact: question.wantsExact || question.wantsPi)
        guard let solution = Engine.solve(problem, angles: question.unit ?? .degrees), !solution.answers.isEmpty else { return nil }
        return problem
    }
}
