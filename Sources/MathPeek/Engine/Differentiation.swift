import Foundation

/// Questions about differentiation, in words or in signs: dy/dx of a curve, its gradient at a
/// point, tangents and normals, stationary points, where a function increases, curves given by an
/// equation in x and y or by a parameter, rates of change, velocity and acceleration.
///
/// Each solver takes the words and the facts it understands out of the question. What's left has to
/// be nothing but words that ask for nothing ("the", "curve", "given"): a number, a condition or a
/// second question left over means the question wasn't understood, and it isn't answered.
enum Differentiation {
    enum Outcome: Sendable {
        case answer(Problem)
        /// It's about differentiation and couldn't be made out: nothing else should answer it
        /// from its numbers or its letters either ("dy/dx" isn't d × y ÷ d × x).
        case refused
        case none
    }

    static func outcome(_ input: String) -> Outcome {
        guard mayBe(input) else { return .none }
        // ("Differentiate sin O with respect to θ": the one letter or the other is misread.)
        if let by = input.range(of: #"(?i)(?<=differentiate )[^.\n]+ with respect to [a-zθ]\b"#, options: .regularExpression), let letter = input[by].last,
           case let what = input[by].dropLast(" with respect to x".count), !what.contains(letter), what.range(of: #"(?<![A-Za-z])[A-Za-zθ](?![A-Za-z])"#, options: .regularExpression) != nil,
           // (Not "y = 3x². Differentiate y with respect to x.")
           input.replacingCharacters(in: by, with: " ").range(of: "(?<![A-Za-z])\(letter)(?![A-Za-z])", options: .regularExpression) == nil { return .refused }
        // (Its number, "12.", "(16)", "c)" or what was read of one, isn't part of it; nor is ln x with its l read as a capital I.)
        return known.value(for: input) {
            let found = MathSettings.$angles.withValue(.radians) { read(withLogs(unnumbered(input))) }
            // ("8vx" is as likely 8√x read badly off a picture, and a bracket with no end to it a root's: that's
            // seen at a second look, which a sum gets.)
            if case .refused = found, isSum(input), has(#"\dv ?[a-z(\d]"#, input) || input.filter({ "([".contains($0) }).count != input.filter({ ")]".contains($0) }).count { return .none }
            return found
        }
    }

    /// "7) Differentiate 3x² + 1 [2 marks]": all there is to it is an expression, so it's a sum like any
    /// other, picked out by itself and looked at a second time as one.
    static func isSum(_ line: String) -> Bool {
        guard line.count <= 160, mayBe(line) else { return false }
        return sums.value(for: line) {
            let label = #"^\W{0,3}(?:(?:Q ?)?\d{1,2} ?[.):]? ?|\(?[a-zA-Z]{1,3}[.)] ?)*"#, rule = #"(?:[Uu]s(?:e|ing) the (?:chain|product|quotient) rule(?: to|,)? ?)?"#
            let ask = #"(?:[Dd]ifferentiate|(?:[Ff]ind|[Ww]hat is|[Ww]ork out|[Ww]rite down) the derivative of|d ?/ ?d ?[a-zθ](?=[ (])|d(?:²|\^2) ?/ ?d ?[a-zθ](?:²|\^2))"#
            guard let g = CalculusWords.groups(label + rule + ask + #" ?(\S[^\n]*?)(?:,? with respect to [a-zθ])?\s*[.?]?\s*(?:[\[(] ?\d{1,2} ?(?:marks?)? ?[\])]?)?\s*$"#, line), let sum = g.last, !sum.contains("="), !sum.contains(";") else { return false }
            return CalculusWords.isAllMaths(sum)
        }
    }

    private static let sums = Memo<Bool>()

    /// The sums the finder picked out of a line that's one to differentiate: the one that is the whole
    /// question among them, and none that's a different one, cut short.
    static func whole(_ found: [(text: String, range: Swift.Range<Int>)], of line: String) -> [(text: String, range: Swift.Range<Int>)] {
        guard mayBe(line), isSum(line), case .answer(let problem) = outcome(line), let answer = Engine.solve(problem, angles: .radians)?.answerText else { return found }
        func given(_ text: String) -> String? { if case .answer(let problem) = outcome(text) { return Engine.solve(problem, angles: .radians)?.answerText }; return nil }
        let kept = found.filter { given($0.text).map { $0 == answer } ?? true }
        return kept.contains { given($0.text) == answer } ? kept : [(line, 0..<line.count)]
    }

    /// What the lines in view ask, `near` being the one pointed at. A bare "Differentiate 3x²" among
    /// them is a question by itself, whatever is above and below it.
    static func outcome(ofLines text: String, near: String?) -> Outcome {
        let lines = text.split(separator: "\n").map(String.init)
        guard lines.count > 1 else {
            if isSum(text), case .answer = outcome(text) { return .none }
            return outcome(text)
        }
        func isPointedAt(_ line: String) -> Bool { near.map { $0.hasSuffix(line) || line.hasSuffix($0) } ?? false }
        // ("Find the value of ⏎ d/dx (x³ − 4x) ⏎ when x = 2" is one question.)
        func isAlone(_ k: Int) -> Bool {
            isSum(lines[k]) && !(k + 1 < lines.count && has(#"^\s*(?:when|where|at|for|and|with|if|then|hence|Hence)\b"#, lines[k + 1]))
                && !(k > 0 && has(#"(?:\b(?:[Ff]ind|[Cc]alculate|[Ee]valuate|[Ww]ork out|of|and|the|that|to|is)|,)\s*$"#, lines[k - 1]))
        }
        let alone = lines.indices.filter(isAlone).map { lines[$0] }, rest = lines.indices.filter { !isAlone($0) }.map { lines[$0] }
        if !alone.isEmpty, !has(#"(?i)\b(?:hence|derivative|gradient|stationary|tangent|normal|your answer to|increasing|decreasing)\b|\bd\w ?/ ?d"#, rest.joined(separator: " ")) {
            if let line = alone.first(where: isPointedAt) { if case .refused = outcome(line) { return .refused }; return .none }
            return outcome(rest.joined(separator: "\n"))
        }
        let whole = outcome(text)
        // Another question's line, all of it there: "Expand (2x + 1)³" under one on dy/dx.
        if case .refused = whole, let line = lines.first(where: isPointedAt), case .none = outcome(line), has(#"(?i)^\W{0,3}(?:(?:Q ?)?\d{1,2} ?[.):]? ?|\(?[a-z]{1,3}[.)] ?)*(?:expand|factori[sz]e|simplify|solve|work out|make|rearrange|evaluate|round|how many)\b.*[\d=(]"#, line) { return .none }
        return whole
    }

    /// "Solve In x = 3 − x": a natural log whose l was read as a capital I, before what it's of. (Not the
    /// start of a sentence, "In 2019": before a number only in the middle of one.)
    static func withLogs(_ text: String) -> String {
        guard text.contains("In") else { return text }
        return text.replacingOccurrences(of: #"(?<=[A-Za-z0-9=+−×(-] )In(?= ?[\dx(])|(?<=[\d=+−×(-])In(?= ?[\dx(])|(?<![A-Za-z])In(?=\(| ?x(?![A-Za-z]))"#, with: "ln", options: .regularExpression)
    }

    private static func unnumbered(_ text: String) -> String {
        text.replacingOccurrences(of: #"^\s*(?:[^\w\s(\[√∫]{0,2}\)|\(?[a-zA-Z]\)|\(?\d{1,2}[.)]|Q ?\d{1,2}[.:)]?)\s+(?=[A-Z][a-z]{2}|[a-z] ?=|d)"#, with: "", options: .regularExpression)
    }

    static func problem(_ input: String) -> Problem? {
        if case .answer(let problem) = outcome(input) { return problem }
        return nil
    }

    static func refuses(_ input: String) -> Bool {
        if case .refused = outcome(input) { return true }
        return false
    }

    private static let known = Memo<Outcome>()

    /// Cheap, and first: most of what's on a screen has none of these in it.
    private static func mayBe(_ input: String) -> Bool {
        guard input.count <= 900 else { return false }
        if input.contains("′") || input.contains("″") || input.contains("d/d") || input.contains("'(") || input.contains("' (") || input.contains("’(") || input.contains("y'") || input.contains("y’") { return true }
        if input.contains("/d") || input.contains("/ d") || input.contains("/(d") || input.contains(")'") || input.contains(")’") { return true }
        return ["ifferentia", "erivative", "derived function", "radient", "slope", "angent", "ormal", "tationary", "urning", "nflection", "nflexion", "ncreas", "ecreas", "ate of change", "elocity", "cceleration", "at rest", "aximum", "inimum", "aximis", "inimis",
                "reatest", "east value", "ate of decay", "ate of growth", "ate of cooling", "irst principles", "lim ", "steep", "rate at which", "convex", "concave", "istance travelled", "istance moved", "touches the x"].contains { input.contains($0) }
    }

    /// Words that make a question one about differentiation, whatever else is in it.
    private static let calculus = #"\bdifferentia\w*|\bderivatives?\b|\bderived function\b|\bgradient function\b|\bstationary (?:points?|values?)\b|\bpoints? of inflection\b|\bfirst principles\b|\b(?:tangents?|normals?|gradients?) [^.]{0,40}?\bcurve\b|\bcurve\b[^.]{0,60}?\b(?:tangents?|normals?|gradients?)\b"#
    /// Another topic's questions, with some of the same words: integration, circles, forces.
    private static let another = #"\bintegra\w*|\barea (?:under|between|enclosed|bounded)|\bdifferential equations?\b|\bcircle\b[^.]*\b(?:tangent|normal)|\b(?:tangent|normal)\b[^.]*\bcircle\b|\bnormal (?:distribution|reaction|force|contact)|\bnormally\b|\bgeneral solution\b|\bparticular solution\b|\bmean\b|\bstandard deviation\b|\bnewton\b|\btrapezium rule\b|\biterat\w*|\bprobability\b|\bvectors?\b"#

    private static func read(_ input: String) -> Outcome {
        if let found = limit(input) { return .answer(problem(found, input)) }
        guard var question = CalculusWords.read(input) else { return .none }
        // ln(2x + 1)³ is ln((2x + 1)³) in one book and (ln(2x + 1))³ in another: neither is a guess to make.
        if has(#"\b(?:ln|log) ?\((?:[^()]|\([^()]*\))*[a-z](?:[^()]|\([^()]*\))*\) ?(?:\^|[²³⁴⁵⁶⁷⁸⁹])"#, input), has(#"(?i)differentiat|derivative|dy|gradient|d/d"#, input) { return .refused }
        question.nameGradients()
        let facts = question.facts
        let isDerivative = facts.contains { fact in
            switch fact {
            case .derivative, .derivativeIs, .applied, .bareOperator: true
            case .valueAt(_, let order, _), .valueAtIs(_, let order, _, _): order > 0
            default: false
            }
        }
        // (A mark of a derivative inside maths that couldn't be read: "x dy/dx + y = 0".)
        let isUnreadDerivative = facts.contains { if case .unread(let text) = $0 { text.unicodeScalars.contains { (0xE000..<0xE400).contains($0.value) } } else { false } }
        // (The gradient of y = 3x + 2 is a line's: nothing to differentiate.)
        let isCurved = facts.contains { if case .definition(_, _, let body) = $0 { !(PolynomialForm(body, in: "x").map { $0.degree <= 1 } ?? false) } else { false } }
        let isAbout = has(calculus, question.text) || isCurved && has(#"\b(?:tangents?|normals?|gradients?|slopes?|rate of change)\b"#, question.text)
            // (A greatest value between two ends that wasn't found isn't the one with no ends.)
            || isCurved && facts.contains { if case .range(let range) = $0 { range.not == nil } else { false } } && has(#"\b(?:maximum|minimum|greatest|least|turning)\b"#, question.text)
            // ("y = x³ − 12x + k has its minimum point on the x-axis. Find k." isn't about k = 0. A quadratic's
            // turning point needs no differentiating, and has its own rules.)
            || isCurved && facts.contains { if case .definition(_, _, let body) = $0 { body.symbols.count > 1 && (PolynomialForm(body, in: "x")?.degree ?? 9) != 2 } else { false } } && has(#"\b(?:maximum|minimum|turning)\b|\btouch(?:es|ing)? (?:the )?xaxis\b"#, question.text)
        let isAnother = has(another, question.text)
        if isAnother { return .none }
        // A solver's answer, and only one that accounts for the whole question.
        for solver in [principles, derivative, proof, steepest, counting, meeting, tangent, wherever, stationary, inflection, changing, coefficients, connected, flowing, moving, optimum] as [(inout Reading) -> Found?] {
            var reading = Reading(question)
            guard reading.isReadable, let found = solver(&reading), reading.isAccountedFor else { continue }
            return .answer(problem(inMoney(found, input), input))
        }
        // "(a) Find dy/dx. (b) Hence find the stationary points": the derivative, and then the rest.
        for solver in [tangent, wherever, stationary, inflection, changing] as [(inout Reading) -> Found?] {
            var reading = Reading(question)
            guard reading.isReadable, let g = reading.take(#"(?:(?:find |determine |work out |obtain |calculate |write down |state )(?:an expression for |the )?«G»(?: and «G»)?|(?:show|prove)(?: that)? «H»)(?: ?(?:,|\.))?(?: (?:and|then|hence))?"#), reading.text.count > 20 else { continue }
            // (In terms of x and y goes with dy/dx, not with the rest.)
            let terms = reading.terms
            reading.terms = []
            var first: CalculusWords.Derivative?, stated: Expr?
            if let k = Int(g[1]), case .derivative(let wanted, _) = reading.facts[k] { first = wanted }
            if let k = Int(g[3]), case .derivativeIs(let wanted, let value) = reading.facts[k] { first = wanted; stated = value }
            guard let first, first.order == 1, var found = solver(&reading), reading.isAccountedFor, let slope = found.slope, first.of == nil || first.of == slope.of else { continue }
            guard terms.isEmpty || slope.first.symbols.isSubset(of: terms) else { continue }
            if let stated { guard isSame(slope.first, stated) else { continue } }
            var lines = [MathLine(.symbol(slope.name), stated ?? slope.first)]
            if let k = Int(g[2]) {
                guard case .derivative(let second, _) = reading.facts[k], second.order == 2, let body = slope.second else { continue }
                lines.append(MathLine(.symbol(slope.secondName), body))
            }
            found.answers = lines + found.answers
            found.belongTogether = true
            return .answer(problem(found, input))
        }
        // "dy/dx = 6x + 2 and the curve passes through (1, 4)": integration's.
        if facts.contains(where: { if case .derivativeIs = $0 { true } else { false } }), !has(#"\bstationary|\bturning|\bincreas|\bdecreas|\btangent|\bnormal|\brate|\bmaxim|\bminim|\binflection|\bshow that\b"#, question.text),
           has(#"\b(?:find|work out|solve|determine|obtain|express|sketch)\b"#, question.text) { return .none }
        return isDerivative || isUnreadDerivative || isAbout ? .refused : .none
    }

    static func has(_ pattern: String, _ text: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }

    // MARK: What was found, as a problem

    struct Found {
        /// What was asked for: "gradient of y = x² + 3x at x = 2".
        var question = ""
        var answers: [MathLine] = []
        var steps: [Step] = []
        var note: String?
        var approximation: String?
        var plot: Plot?
        /// Several answers that go together, not one or the other.
        var belongTogether = true
        /// A plain derivative: MathPeek's own differentiating does the working.
        var derivative: (expr: Expr, variable: String, order: Int, name: String?)?
        var usesDecimals = false
        /// The curve's derivative, for when that was asked for as well.
        var slope: (of: String, name: String, first: Expr, secondName: String, second: Expr?)?
    }

    /// "The profit £P is P = …": its greatest value is an amount of money.
    private static func inMoney(_ found: Found, _ input: String) -> Found {
        guard found.derivative == nil, found.answers.count == 1, input.contains("£"), let value = found.answers[0].parts.last?.number?.double, let first = found.answers[0].parts.first, found.answers[0].suffix == nil,
              case .symbol(let name) = first, has(#"^(?:maximum|minimum)(?: (?:profit|cost|value|income|revenue))?$"#, name),
              let letter = found.question.first, found.question.hasPrefix("\(letter) = "), input.contains("£\(letter)") else { return found }
        let pence = abs(value) * 100
        guard pence < 1e14, abs(pence - pence.rounded()) < 1e-6 else { return found }
        var changed = found
        let amount = Int(pence.rounded()) % 100 == 0 ? String(Int(pence.rounded()) / 100) : String(format: "%.2f", abs(value))
        changed.answers[0].parts[found.answers[0].parts.count - 1] = .symbol((value < 0 ? "−£" : "£") + amount)
        return changed
    }

    private static func problem(_ found: Found, _ input: String) -> Problem {
        let display = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let plain = found.derivative {
            var problem = Problem(kind: .differentiate(plain.expr, variable: plain.variable, order: plain.order), text: display, usesDecimals: false, angles: .radians)
            problem.derivativeName = plain.name
            problem.lead = found.steps
            return problem
        }
        // (A slash in words would be drawn as a fraction.)
        var problem = Problem(kind: .worded(question: found.question.replacingOccurrences(of: "/", with: "∕"), answers: found.answers), text: display, usesDecimals: found.usesDecimals, angles: .radians)
        problem.lead = found.steps
        problem.aside = Aside(approximation: found.approximation, note: found.note, plot: found.plot, belongTogether: found.belongTogether)
        return problem
    }

    // MARK: The question as it's taken apart

    struct Rounding { var places: Int?; var figures: Int? }

    struct Reading {
        var text: String
        let facts: [CalculusWords.Fact]
        let units: [Int: String]
        var used = Set<Int>()
        /// What the whole question says, before anything is taken out of it.
        let whole: String

        var ranges: [CalculusWords.Range] = []
        var constants = Set<String>(), positives = Set<String>()
        var respect: String?
        var terms: Set<String> = []
        var isExact = false, isFirstPrinciples = false, isImplicit = false, isParametric = false, isOneFraction = false
        var rounding: Rounding?
        var form: CalculusWords.Fact?
        /// Points named with a letter, "at P".
        var pointNames = Set<String>()
        var curveName: String?
        var lineName: String?

        init(_ question: CalculusWords) {
            text = question.text
            whole = question.text
            facts = question.facts
            units = question.units
            leaveOutTheScene()
            openings()
        }

        var isReadable: Bool { !facts.contains { if case .unread = $0 { true } else { false } } }

        /// «D» in a pattern is a fact of that kind, «DE» one of either; its place is a group.
        private static let expanded = Memo<String>()
        static func pattern(_ short: String) -> String {
            expanded.value(for: short) { "(?<= )(?:" + short.replacingOccurrences(of: "«([A-Z]+)»", with: "«[$1](\\\\d+)»", options: .regularExpression) + ")(?= )" }
        }

        func sees(_ short: String) -> Bool { text.range(of: Self.pattern(short), options: .regularExpression) != nil }

        /// Takes the first match out of the words: its groups, or nil. The facts in it count as used.
        @discardableResult
        mutating func take(_ short: String, leaving left: String = "") -> [String]? {
            guard let regex = Patterns.expression(pattern: Self.pattern(short)), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let whole = Swift.Range(match.range, in: text) else { return nil }
            let groups = (0..<match.numberOfRanges).map { Swift.Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
            for place in Self.places(in: groups[0]) { used.insert(place) }
            text.replaceSubrange(whole, with: left)
            text = text.replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
            return groups
        }

        static func places(in text: String) -> [Int] {
            guard text.contains("«") else { return [] }
            return text.split(separator: "«").compactMap { piece in piece.first?.isUppercase == true ? Int(piece.dropFirst().prefix { $0.isNumber }) : nil }
        }

        func letter(_ place: String) -> String? { if let k = Int(place), case .letter(let name) = facts[k] { return name }; return nil }
        func number(_ place: String) -> Expr? { if let k = Int(place), case .number(let value) = facts[k] { return value }; return nil }

        /// Words that ask for nothing and say nothing that changes the answer.
        static let plainWords: Set<String> = [
            "the", "a", "an", "of", "to", "is", "are", "has", "have", "with", "by", "that", "this", "these", "those", "and", "given", "find", "work", "out", "calculate", "determine", "obtain", "write", "down", "state", "give", "giving",
            "your", "answer", "answers", "where", "for", "which", "at", "in", "its", "it", "then", "value", "values", "curve", "graph", "function", "equation", "defined", "let", "if", "when", "what", "on", "from", "be", "now", "so", "use",
            "expression", "following", "point", "each", "consider", "suppose", "was", "we", "you", "can", "also", "please", "s", "f", "please", "called", "i", "ii", "evaluate", "compute", "whose", "having", "part", "question", "as", "such",
        ]

        var isAccountedFor: Bool {
            guard facts.indices.allSatisfy({ used.contains($0) }) else { return false }
            // (What's asked for goes with the solver that answers it: "find the equation" still there wasn't.)
            guard !Differentiation.has(#"\b(?:find|work out|calculate|determine|obtain|write down|state|give|sketch)(?: (?:the|an?|its|your|and|,))* (?:equations?|graph)\b"#, text) else { return false }
            return !text.contains("«") && text.split(separator: " ").allSatisfy { $0 == "," || $0 == "." || Self.plainWords.contains(String($0)) }
        }

        /// ln x is only there for x > 0, and √(x − 2) from 2 on: the letter's values, where the question gives none.
        mutating func keepToWhereItIs(_ c: Curve) {
            guard let body = c.body, !ranges.contains(where: { $0.letter == c.x }) else { return }
            var low: Expr?, high: Expr?
            func look(_ e: Expr) {
                func keep(_ inside: Expr) {
                    guard let line = PolynomialForm(Simplify.run(inside), in: c.x), line.degree == 1, let a = line.coefficient(1).evaluate(), a != 0 else { return }
                    let end = Differentiation.neat(-(line.coefficient(0) / line.coefficient(1)))
                    guard let at = end.evaluate() else { return }
                    if a > 0 { if at > low?.evaluate() ?? -.infinity { low = end } } else if at < high?.evaluate() ?? .infinity { high = end }
                }
                switch e {
                case .function(let function, let inside): if function == .ln || function == .log { keep(inside) }; look(inside)
                case .power(let base, let exponent): if let e = exponent.number?.rational, e.denominator % 2 == 0 { keep(base) }; look(base); look(exponent)
                case .add(let parts), .multiply(let parts): parts.forEach(look)
                default: break
                }
            }
            look(body)
            if low != nil || high != nil { ranges.append(.init(letter: c.x, low: low, high: high)) }
        }

        /// Takes one fact out by its place.
        mutating func use(_ place: Int, leaving left: String = "") {
            used.insert(place)
            text = text.replacingOccurrences(of: #"«[A-Z]\#(place)»"#, with: left, options: .regularExpression).replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
        }

        /// "The gradient of y = x³ − 3x² is 9" as "the gradient of the curve is 9", with the curve's
        /// equation after it: what's said about a curve is said the same way whether its equation
        /// comes in the middle or not.
        mutating func lift() {
            for place in facts.indices where !used.contains(place) {
                switch facts[place] {
                case .definition, .expression, .equation:
                    guard text.contains("«\(facts[place].code)\(place)»") else { continue }
                    text = text.replacingOccurrences(of: "«\(facts[place].code)\(place)»", with: "curve") + ", «\(facts[place].code)\(place)» "
                default: break
                }
            }
            text = text.replacingOccurrences(of: #"\b(?:curve|graph|function)(?: (?:with|has|whose|having|given|defined|is|of|by|the|equation|,))* curve\b"#, with: "curve", options: .regularExpression)
                .replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
        }

        /// A sentence of the scene ("A company makes metal tins.") goes: it has no maths in it, asks
        /// nothing, and says nothing a curve, a rate or a greatest value could depend on.
        private static let matters = #"\b(?:tangents?|normals?|stationary|turning|maxim\w*|minim\w*|greatest|least|largest|smallest|highest|lowest|gradient|slope|steep\w*|parallel|perpendicular|cross\w*|meets?|cuts?|intersect\w*|touch\w*|pass\w*|through|origin|xaxis|yaxis|axis|not|no|only|except|other|positive|negative|must|limit|more|less|than|between|every|per|each|increas\w*|decreas\w*|rates?|rest|velocity|speed|acceleration|displacement|inflection|first|second|third|initial\w*|constant|total|remain\w*|circle|sphere|spherical|circular|cube|square|rectang\w*|find|show|prove|work|calculate|determine|state|write|give|hence|explain|justify|sketch|draw|solve|verify|deduce|obtain|estimate|differentiate|derivative|integrate|twice|half|double|convex|concave|vertical\w*|horizontal\w*|unknown)\b"#
        /// Only where a formula is given: with none, the scene is what the working stands on ("one
        /// side of the pen is a wall").
        mutating func leaveOutTheScene() {
            guard facts.contains(where: { switch $0 { case .definition, .equation, .derivativeIs: true; default: false } }) else { return }
            // "Its height is h metres after t seconds, where h = 20t − 5t²."
            for place in facts.indices {
                guard case .definition(let name, _, let body) = facts[place], let g = CalculusWords.groups(" is «L(\\d+)»(?:( (?:after|at time|at) )«L(\\d+)»)?(?: ,)? where (?=«D\(place)»)", text), let whole = g.first, let k = Int(g[1]), case .letter(name) = facts[k] else { continue }
                if let t = Int(g[3]) { guard case .letter(let letter) = facts[t], body.symbols.contains(letter) else { continue } }
                used.insert(k)
                text = text.replacingOccurrences(of: whole, with: g[3].isEmpty ? " is " : g[2] + "«L\(g[3])» is ")
            }
            // "The cost £C per item is C = …": what's asked is that cost, unless it's of all of them.
            if !Differentiation.has(#" (?:total|altogether|all) "#, whole) { text = text.replacingOccurrences(of: #" (?:the cost )?per (?:item|unit|day|hour|week|month|person|article|kilometre|mile) is (?=«D\d)"#, with: " ", options: .regularExpression) }
            // "The cost of a journey, £C, at an average speed v km/h is C = …"
            for place in facts.indices {
                guard case .definition(let name, _, let body) = facts[place], !["y", "f", "g", "h", "x", "s", "v", "a"].contains(name), body.symbols.count == 1,
                      let g = CalculusWords.groups(" (?:the )?(cost|profit|volume|area|mass|value|temperature|height|total cost|surface area)(?: of (?:a|an|the)(?: [a-z]+){1,3}?)?(?: ,)? «L(\\d+)»(?: ,)?((?: [a-z]+){0,6}?(?: «L\\d+»)?) (?:is|is given by) (?=«D\(place)»)", text), let said = g.first, let k = Int(g[2]), case .letter(name) = facts[k],
                      Self.places(in: g[3]).allSatisfy({ if case .letter(let letter) = facts[$0] { body.symbols.contains(letter) } else { false } }), !Differentiation.has(#"\b(?:curve|when|if|where|per|hundreds?|thousands?|millions?)\b"#, g[3]) else { continue }
                used.formUnion(Self.places(in: said))
                text = text.replacingOccurrences(of: said, with: " ")
            }
            // Water leaving a tank is its volume going down, where V is what's given.
            if facts.contains(where: { if case .definition("V", _, _) = $0 { true } else { false } }) {
                text = text.replacingOccurrences(of: #" rate at which (?:the )?(?:water|oil|liquid|fluid|petrol|air|gas) is (?:leaving|draining from|draining out of|leaking from|leaking out of|flowing out of|flowing from|running out of|escaping from)(?: the (?:tank|pool|bath|container|cylinder|balloon|barrel|pond|reservoir))? "#, with: " rate at which the volume is decreasing ", options: .regularExpression)
            }
            var kept: [String] = []
            // Before the formula of a quantity with a name, S or C, what the scene's numbers do ("a can
            // to hold 500 ml") is in the formula already. (Not once a letter in it is given a value.)
            var isBefore = facts.contains { if case .definition(let name, _, let body) = $0 { !["y", "f", "g", "h", "x", "s", "v", "a"].contains(name) && body.symbols.count == 1 } else { false } }
            let known = facts.reduce(into: Set<String>()) { if case .definition(let name, _, let body) = $1 { $0.formUnion(body.symbols.union([name])) } }
            for sentence in text.components(separatedBy: " . ") {
                if sentence.contains("«D") { isBefore = false }
                if isBefore, !Differentiation.has(Self.matters.replacingOccurrences(of: "velocity|speed|acceleration|displacement|", with: "").replacingOccurrences(of: "circle|sphere|spherical|circular|cube|square|rectang\\w*|", with: "").replacingOccurrences(of: "constant|", with: ""), sentence),
                   Self.places(in: sentence).allSatisfy({ switch facts[$0] { case .number: true; case .letter(let name): known.contains(name); default: false } }) {
                    used.formUnion(Self.places(in: sentence))
                    continue
                }
                if sentence.contains("«") || Differentiation.has(Self.matters, sentence) || sentence.trimmingCharacters(in: .whitespaces).isEmpty { kept.append(sentence) } 
            }
            text = " " + kept.joined(separator: " . ").trimmingCharacters(in: .whitespaces) + " "
            // "The surface area S cm² of a tin of radius r cm is given by S = …", and after it "where
            // r is the radius in cm": what the formula's letters are.
            for place in facts.indices {
                guard case .definition(let name, let variable, let body) = facts[place] else { continue }
                let letters = body.symbols.union([name]).union([variable].compactMap { $0 })
                // (What moves is read by the rules for that.)
                // (The height of a plant or of water isn't that.)
                let isMotion = ["s", "v", "x", "h", "a", "y"].contains(name) && !(name == "h" && !Differentiation.has(#"\b(?:particle|ball|stone|rocket|firework|projectile|object|body|thrown|projected|launched|fired|dropped|ground|velocity|speed|acceleration|rest)\b"#, whole))
                func isAboutLetters(_ said: String) -> Bool {
                    let named = Self.places(in: said)
                    return (!named.isEmpty || !isMotion && Differentiation.has(#"^(?:the |its )?(?:total |curved |external )*(?:temperature|volume|area|surface area|perimeter|length|mass|population|number|cost|value|profit|height|depth|amount|concentration)\b.* (?:is|by) $|^(?:the |a |an )?[a-z ]+ (?:has|with)(?: an?)?(?: total| curved| external)* (?:surface area|volume|area|perimeter|cost|value|mass|population|temperature|height|depth)(?: of| given by)? $"#, said)) && named.allSatisfy { if case .letter(let letter) = facts[$0] { letters.contains(letter) } else { false } }
                        && !Differentiation.has(Self.matters, said.replacingOccurrences(of: #"\b(?:total|circle|circular|cube|square|rectang\w*|sphere|spherical|constant)\b"#, with: "", options: .regularExpression))
                        && !Differentiation.has(#"\b(?:thousands?|hundreds?|millions?|percent\w*|curve|graph|function|points?|line|whose|if|when|let)\b"#, said)
                        && !(isMotion && Differentiation.has(#"\b(?:distance|height|particle|ball|stone|car|train|object|body)\b"#, said))
                }
                if let lead = text.range(of: "(?<=^ |\\. )(?:[a-z]+ |«L\\d+» |, )+(?=«D\(place)»)", options: .regularExpression), isAboutLetters(String(text[lead])) {
                    used.formUnion(Self.places(in: String(text[lead])))
                    text.replaceSubrange(lead, with: "")
                }
                // "d = 10 − 0.5t² metres after t hours."
                if let after = text.range(of: "(?<=«D\(place)») (?:after|at time|at) «L\\d+»(?= (?:\\.|,))", options: .regularExpression), let said = Self.places(in: String(text[after])).first, case .letter(let letter) = facts[said], body.symbols.contains(letter) {
                    used.insert(said)
                    text.replaceSubrange(after, with: "")
                }
                for _ in 0..<4 {
                    guard let after = text.range(of: #"(?:, |and )*(?:where |here )?«L\d+» (?:is|represents|denotes|measures|stands for)(?: [a-z]+){1,14}?(?= (?:,|\.|and «L))"#, options: .regularExpression), isAboutLetters(String(text[after])),
                          !Differentiation.has(#"\b(?:equal|equals|than|integers?|numbers?|parameters?|real)\b"#, String(text[after])) else { break }
                    used.formUnion(Self.places(in: String(text[after])))
                    text.replaceSubrange(after, with: "")
                }
            }
        }

        /// "minutes" and "minute" as one.
        static func oneOf(_ unit: String) -> String { unit.count > 3 && unit.hasSuffix("s") && !unit.contains("/") ? String(unit.dropLast()) : unit }

        /// What a letter is measured in, where the question says: "after t hours", "t is the time in
        /// hours". Nil if it says two things.
        func unit(of name: String) -> String? {
            var said = Set<String>()
            for place in facts.indices {
                guard case .letter(name) = facts[place] else { continue }
                if let unit = units[place] { said.insert(Self.oneOf(unit)) }
                guard let range = whole.range(of: "«L\(place)» (?:is|represents|denotes|measures)(?: [a-z]+){0,8}? (?:in|of) (seconds|minutes|hours|days|weeks|months|years|metres|grams)\\b", options: .regularExpression), let word = whole[range].split(separator: " ").last else { continue }
                said.insert(["seconds": "s", "minutes": "min", "hours": "h", "metres": "m", "grams": "g"][String(word)] ?? Self.oneOf(String(word)))
            }
            return said.count == 1 ? said.first.map { ["gram": "g", "minute": "min", "second": "s", "hour": "h", "metre": "m"][$0] ?? $0 } : nil
        }

        /// "…parallel to the line y = 2x + 1", "…perpendicular to x + 2y = 5": the gradient the
        /// tangent has for that, taken out of the words.
        mutating func gradientOfLine(isNormal: Bool) -> (gradient: Expr, why: String)? {
            let isNormal = isNormal || Differentiation.has(" normals? (?:to (?:the )?curve )?(?:at (?:the )?points? )?(?:is |are )?(?:parallel|perpendicular) ", text)
            guard let g = take(#"(?:, )?(?:(?:which|that) (?:is|are) |(?:is|are) )?(parallel|perpendicular|at right angles) to (?:the )?(?:straight )?(?:line )?(?:(?:with|whose|has) )?(?:equation )?(?:(xaxis)|«DQ»)"#) else { return nil }
            var m = Expr.zero
            if g[2].isEmpty {
                guard let k = Int(g[3]) else { return nil }
                var line: Expr?
                if case .definition("y", _, let body) = facts[k] { line = body }
                if case .equation(let left, let right) = facts[k], let form = PolynomialForm(left - right, in: "y"), form.degree == 1 { line = Simplify.run(-(form.coefficient(0) / form.coefficient(1))) }
                guard let line, let shape = Polynomial(line, in: "x"), shape.degree <= 1 else { return nil }
                m = .number(.exact(shape.coefficient(1)))
            }
            var why = g[2].isEmpty ? "The line's gradient is \(Format.text(m)). " : ""
            if g[1] == "parallel" { why += "Parallel lines have the same gradient" } else {
                guard !m.isZero else { return nil }
                m = Differentiation.neat(-(.one / m))
                why += "Lines at right angles have gradients that multiply to −1"
            }
            if isNormal {
                guard !m.isZero else { return nil }
                m = Differentiation.neat(-(.one / m))
                why += ", and the tangent is at right angles to the normal"
            }
            return (m, why + ", so the curve's gradient is \(Format.text(m)).")
        }

        // MARK: What any question may say

        /// How the answer is to be written, what the letters stand for, which rule to use.
        private mutating func openings() {
            func every(_ short: String, _ reading: inout Reading, _ use: (inout Reading, [String]) -> Void = { _, _ in }) {
                for _ in 0..<8 { guard let found = reading.take(short) else { return }; use(&reading, found) }
            }
            every(#"(?:solutions )?(?:relying|based) (?:entirely |solely )?on (?:a )?calculator technology (?:are|is) not (?:acceptable|permitted)"#, &self)
            every(#"(?:in this question )?(?:you must |you should |please )?(?:show(?:ing)?|give|giving) (?:all |full |your |detailed |clear |each |the |stages? |of )*(?:working|reasoning|method|steps?)(?: clearly)?"#, &self)
            every(#"(?:without|do not) (?:using |use )?(?:a |your )?calculators?"#, &self)
            every(#"(?:the )?(?:diagram|figure|fig|sketch)(?: «N»)?(?: below| above| opposite)? shows(?: (?:a|the|part|some))*(?: (?:sketch|graph|part))?(?: of)?(?: (?:the )?(?:part|graph) of)?"#, &self)
            every(#"(?:from|by|using|use)?(?: differentiation)?(?: from)? ?first principles(?: to)?"#, &self) { r, _ in r.isFirstPrinciples = true }
            every(#"(?:by |using |use |with )?implicit differentiation(?: to)?|(?:by )?(?:differentiating )?implicitly"#, &self) { r, _ in r.isImplicit = true }
            every(#"(?:by |using |use |with )?parametric differentiation(?: to)?"#, &self) { r, _ in r.isParametric = true }
            every(#"(?:by |and |, )?(?:using|use|by|with|via|applying|apply)(?: the| a)?(?: (?:product|quotient|chain|power|standard|suitable))+ (?:rules?|results?)(?: and(?: the)?(?: product| quotient| chain| power)* rules?)?(?: to)?"#, &self)
            every(#"(?:by |using |use |with )(?:the )?(?:method of |process of )?(?:calculus|differentiation|differentiating)(?: to)?(?= (?:find|work|show|determine|calculate|obtain|,|\.|or|the|and|«))"#, &self)
            every(#"expand and(?= differentiate)"#, &self)
            every(#"by (?:first )?(?:expanding|multiplying out)(?: the)?(?: brackets?)?(?: first)?|(?:first )?expand(?:ing)? the brackets?(?: first)?"#, &self)
            every(#"(?:hence|or otherwise|otherwise)"#, &self)
            every(#"(?:by|using|use) (?:calculation|algebra|an algebraic method|algebraic methods|further differentiation|calculus|differentiation)"#, &self)
            every(#"(?:using|use|from) (?:the |your )?(?:results?|answers?)(?: (?:from|to|in|of))?(?: (?:parts?|above))*"#, &self)
            every(#"(?:giving |give |writing |write |leaving |leave |with )?(?:each|every|all)(?: the)? (?:terms?|coefficients?|answers?)(?: is| are)?(?= )"#, &self)
            // "The volume V cm³ of a box is given by V = …": the letter's name, which changes nothing.
            let known = Set(facts.flatMap { fact -> [String] in if case .definition(let name, let variable, let body) = fact { [name] + [variable].compactMap { $0 } + body.symbols } else { [] } })
            for place in facts.indices {
                guard case .letter(let name) = facts[place], known.contains(name) else { continue }
                // ("The rate of change of the depth h" is of h.)
                text = text.replacingOccurrences(of: " (rate of (?:change|increase|decrease) (?:of|in)|rate at which) (?:the |its )?(?:area|volume|height|radius|length|width|depth|side|surface area|temperature|population|mass)(?: ,)? «L\(place)»(?: ,)? ", with: " $1 «L\(place)» ", options: .regularExpression)
                take("(?:(?:the|its|a|an|with|total|surface|cross|sectional|base|daily|weekly|monthly|annual|running|external|curved) )*(?:area|volume|height|radius|length|width|breadth|depth|side|cost|profit|perimeter|surface area|temperature|population|mass|distance|speed|material|displacement|velocity)(?: ,)? «L\(place)»(?: ,)?(?: (?:pounds|litres|thousand|metres))?(?: ,)?")
            }
            // (And what it's the volume of, straight before the formula.)
            take(#"(?:of|for) (?:a|an|the|this|each|making|such)(?: (?!not|except|find|when|where|at|for|gradient|tangent|normal)[a-z]+){1,5}(?= (?:is|are|can be) (?:given|modelled|expressed)(?: by)?)"#)
            every(#"(?:is |are |can be )(?:given|modelled|expressed)(?: by)?(?: the)?(?: (?:formula|equation|expression|function))?"#, &self)
            every(#"(?:in|as|into|to) (?:the form of )?(?:a |one )single(?: simplified| algebraic)? fraction(?: in its simplest form)?"#, &self) { r, _ in r.isOneFraction = true }
            every(#"(?:in|to|into) (?:its |the |their |a )?(?:simplest|simplified|fully simplified|simplest possible) (?:surd )?form|as simply as possible"#, &self)
            every(#"(?:fully )?simplif(?:y|ying|ied)(?: your| the| each| as| any| all)*(?: answers?| terms?| results?| coefficients?| expressions?)?(?: as far as possible| fully| where possible| completely| where appropriate)*"#, &self)
            // (Numbers in the answer as well as the rounding are facts: "to 3 significant figures".)
            every(#"(?:correct )?to (?:«N»|(one|two|three|four)) (significant figures?|sf|decimal places?|dp)"#, &self) { r, g in
                let count = r.number(g[1])?.number?.integer ?? ["one": 1, "two": 2, "three": 3, "four": 4][g[2]] ?? 0
                guard count > 0 else { r.text += " unread " ; return }
                r.rounding = g[3].hasPrefix("s") ? Rounding(figures: count) : Rounding(places: count)
            }
            every(#"(?:correct )?to the nearest (?:whole number|integer)"#, &self) { r, _ in r.rounding = Rounding(places: 0) }
            // "…in pounds per year to the nearest pound", where that's what the letter counts.
            if Differentiation.has(#"\bpounds?\b"#, whole), !Differentiation.has(#"\b(?:thousands?|hundreds?|millions?|pence)\b"#, whole) {
                every(#"in pounds(?: per (?:year|month|week|day|hour|unit|item))?"#, &self)
                every(#"(?:correct )?to the nearest pound"#, &self) { r, _ in r.rounding = Rounding(places: 0) }
            }
            every(#"at the (?:instant|moment|time)(?: when)?(?= «V)"#, &self) { r, _ in }
            // (A cost in pence to the nearest penny is a whole number of them; one in pounds isn't.)
            if Differentiation.has(#"\bpence\b"#, whole) { every(#"(?:correct )?to the nearest (?:penny|pence)"#, &self) { r, _ in r.rounding = Rounding(places: 0) } }
            every(#"exact(?:ly)?(?: form)?"#, &self) { r, _ in r.isExact = true }
            every(#"(?:in|as|into) (?:the |an )?(?:form|equation) «QDEVH»"#, &self) { r, g in if let k = Int(g[1]) { r.form = r.facts[k] } }
            every(#"(?:in terms of|as (?:a|an) (?:function|expression) (?:of|in)) «N»"#, &self)
            every(#"(?:in terms of|as (?:a|an) (?:function|expression) (?:of|in)|in) «L»(?: and «L»)?(?: only)?"#, &self) { r, g in r.terms.formUnion([g[1], g[2]].compactMap { r.letter($0) }) }
            every(#"(?:the )?(?:following )?parametric equations?|(?:defined |given )?parametrically(?: by)?"#, &self)
            // "a curve has gradient dy/dx = …": what dy/dx is called, not something to find.
            for place in facts.indices { if case .point(_, .symbol("x"), .symbol("y")) = facts[place] { take("at (?:the |any |a )?(?:general )?point «P»".replacingOccurrences(of: "«P»", with: "«P\(place)»")); used.insert(place) } }
            every(#"(?:(?:the|a|its|whose|with|has|and|where) )*(?:gradient|derivative)(?: function)?(?: of (?:the |a |this )?(?:curve|tangent|function|graph))?(?:(?: is| given| by| ,| satisfies| at point)*)(?= «H)"#, &self)
            // where a, b and c are integers
            every(#"(?:where |and |for |, )*(?:«L»(?: ,| , and| and)? )+(?:is|are)(?: an?| both| all| some)?(?: (?:positive|negative|non|zero|nonzero|real|rational|whole|unknown|different|distinct))* (?:constants?|integers?|numbers?|parameters?)(?: to be (?:found|determined))?"#, &self) { r, g in
                let names = Reading.places(in: g[0]).compactMap { r.letter(String($0)) }
                r.constants.formUnion(names)
                if g[0].contains(" positive ") { r.positives.formUnion(names) }
                if g[0].contains(" negative ") { r.text += " unread " }
            }
            every(#"(?:for |where |when |with |given that |and |, |over |(?:in|on|over) the (?:closed |given )?(?:interval|range|domain) )*(?:the )?(?:all )?(?:values of «L» (?:in|with|where|such that) )?«I»(?: only)?"#, &self) { r, g in
                for place in Reading.places(in: g[0]) { if case .range(let range) = r.facts[place] { r.ranges.append(range) } }
            }
            every(#"(?:for )?(?:all )?real (?:values of )?«L»|«L» is (?:real|a real number)"#, &self)
            every(#"with respect to «L»"#, &self) { r, g in
                if let name = r.letter(g[1]) { if r.respect != nil, r.respect != name { r.text += " unread " }; r.respect = name }
            }
            // The names of the curve and of points on it.
            if let found = take(#"(?:curve|graph|function)(?: called| labelled)? «L»"#, leaving: "curve") { if let name = letter(found[1]) { curveName = name } }
            if let found = take(#"(?:straight )?line(?: called| labelled)? «L»"#, leaving: "line") { if let name = letter(found[1]) { lineName = name } }
            // "…meets the x-axis at A."
            for axis in ["xaxis", "yaxis", "axes", "again"] {
                guard let found = take("\(axis)(?: again)? at (?:the )?(?:points? )?«L»(?: and «L»)?", leaving: axis) else { continue }
                pointNames.formUnion([found[1], found[2]].compactMap { letter($0) })
            }
            for place in facts.indices { if case .point(let name?, _, _) = facts[place] { pointNames.insert(name) } }
            // "The tangent at P is parallel to…"
            for place in facts.indices {
                guard case .letter(let name) = facts[place], !used.contains(place), name.count == 1, name.first!.isUppercase, !known.contains(name),
                      sees("(?:tangent|normal|gradient)(?: to (?:the )?curve)? at «L\(place)»|coordinates? of «L\(place)»") else { continue }
                pointNames.insert(name)
            }
            for _ in 0..<4 {
                guard let found = take(#"point(?: called| labelled)? «L»"#, leaving: "point") else { break }
                if let name = letter(found[1]) { pointNames.insert(name) }
            }
            // "…has turning points at P and Q", "Find the coordinates of A and B."
            if Differentiation.has(#"\b(?:points?|coordinates)\b"#, text) {
                for _ in 0..<4 {
                    guard let regex = Patterns.expression(pattern: #"(?<= )(?:at|points?|of|and) «L(\d+)»"#), let place = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap({ Swift.Range($0.range(at: 1), in: text).flatMap { Int(text[$0]) } }).first(where: { k in
                        if case .letter(let name) = facts[k] { name.count == 1 && name.first!.isUppercase && !known.contains(name) && !pointNames.contains(name) && name != curveName && name != lineName } else { false }
                    }), case .letter(let name) = facts[place] else { break }
                    pointNames.insert(name)
                }
            }
            // f, once f(x) = … is given, is the function.
            let named = facts.compactMap { fact -> String? in if case .definition(let name, _?, _) = fact { name } else { nil } }
            // "The curve has equation … P lies on C": C is the curve, as there's nothing else for it to be.
            if curveName == nil, named.isEmpty, text.contains(" curve "), Differentiation.has(#" on «L\d+»"#, text), facts.contains(where: { if case .letter("C") = $0 { true } else { false } }),
               !facts.contains(where: { switch $0 { case .definition(let name, _, let body): name == "C" || body.contains("C"); case .value("C", _): true; default: false } }) { curveName = "C" }
            if curveName == nil, named.count == 1 { curveName = named[0] }
            for _ in 0..<8 {
                guard let place = facts.indices.first(where: { k in
                    guard case .letter(let name) = facts[k], !used.contains(k) else { return false }
                    return name == curveName || name == lineName || pointNames.contains(name)
                }) else { break }
                used.insert(place)
                if case .letter(let name) = facts[place] { text = text.replacingOccurrences(of: "«L\(place)»", with: name == curveName ? "curve" : (name == lineName ? "line" : "point")) }
            }
            text = text.replacingOccurrences(of: "point and point", with: "points").replacingOccurrences(of: #"(turning|stationary|minimum|maximum) (points?)(?: ,)? at (?:the )?points?(?= )"#, with: "$1 $2", options: .regularExpression)
            // "the point where the curve has a maximum"
            text = text.replacingOccurrences(of: #"(?<= )points? (?:where|at which) (?:the )?curve (?:has|have|reaches) (?:a|an|its|the) (?:local )?(maximum|minimum)(?: point| value)?(?= [.,])"#, with: "$1 point of curve", options: .regularExpression)
            // "x = 1 is a stationary point of the curve": that's where it has one.
            text = text.replacingOccurrences(of: #"(?<= )(?:there is|the curve has|curve has)? ?(?:a |an )?(?<= )(?:at )?«V(\d+)» is (?:a|the xcoordinate of a) (stationary|turning) point (?:of|on|for)(?= )"#, with: " there is a $2 point when «V$1» on", options: .regularExpression)
            // "P is the point on the curve where x = 3"
            for _ in 0..<2 {
                guard let found = take(#"«L»(?= (?:is (?:the|a) point|lies on|, which lies on))"#, leaving: "point") else { break }
                if let name = letter(found[1]) { pointNames.insert(name) }
            }
            take(#"(?<=point) lies"#); take(#"(?:which |that )?lies on(?= (?:(?:the |this )?curve|«D))|passes through(?= (?:the )?(?:point|«P))|passing through(?= (?:the )?(?:point|«P))"#)
        }
    }

    // MARK: The curve

    struct Curve {
        enum Shape {
            case explicit(Expr)
            /// left = right, in x and y
            case implicit(Expr, Expr)
            /// x and y, each in terms of a third letter
            case parametric(x: Expr, y: Expr, t: String)
            /// Only its dy/dx is known.
            case slope(Expr)
        }
        var shape: Shape
        /// What stands on the left: y, or the f of f(x).
        var y = "y"
        var x = "x"
        var isFunction = false
        /// y = f(x): both names.
        var isUnnamed = false
        /// The question says which rule to use.
        var isRuleNamed = false
        var steps: [Step] = []
        var unit: String?

        var body: Expr? { if case .explicit(let expr) = shape { return expr }; return nil }
        /// Where its x goes to find its y, in words.
        var place: String { isUnnamed ? "the function" : (isFunction ? "\(y)(\(x))" : (y == "y" ? "the curve" : "the formula for \(y)")) }
        /// ds/dt, or f′(x).
        var derivativeName: String { isFunction ? "\(y)′(\(x))" : "d\(y)/d\(x)" }
        func name(order: Int) -> String {
            let power = ["", "", "²", "³", "⁴"][min(order, 4)]
            return isFunction ? y + Differentiation.primes(order) + "(\(x))" : "d\(power)\(y)/d\(x)\(power)"
        }
        var written: String {
            switch shape {
            case .explicit(let expr): return isUnnamed ? Format.text(expr) : (isFunction ? "\(y)(\(x))" : y) + " = " + Format.text(expr)
            case .implicit(let left, let right): return Format.text(left) + " = " + Format.text(right)
            case .parametric(let a, let b, _): return "x = \(Format.text(a)), y = \(Format.text(b))"
            case .slope(let expr): return derivativeName + " = " + Format.text(expr)
            }
        }
    }

    /// The curve or function a question is about, taken out of it. `wants` is a letter the question
    /// says it's differentiated by.
    static func curve(_ r: inout Reading, by wanted: String? = nil) -> Curve? {
        typealias Definition = (place: Int, name: String, variable: String?, body: Expr)
        var definitions: [Definition] = [], equations: [(place: Int, left: Expr, right: Expr)] = [], expressions: [(place: Int, body: Expr)] = []
        var aliases: [(place: Int, name: String, function: String)] = [], functions: [(place: Int, name: String)] = []
        for (place, fact) in r.facts.enumerated() where !r.used.contains(place) {
            switch fact {
            case .definition(let name, let variable, let body):
                // (The same thing said twice over is said once.)
                if let same = definitions.first(where: { $0.name == name }) { guard same.body == body else { return nil }; r.used.insert(place); r.text = r.text.replacingOccurrences(of: "«D\(place)»", with: ""); continue }
                definitions.append((place, name, variable, body))
            case .equation(let left, let right): equations.append((place, left, right))
            case .expression(let body): expressions.append((place, body))
            case .alias(let name, let function): aliases.append((place, name, function))
            case .function(let name): functions.append((place, name))
            default: break
            }
        }
        func use(_ place: Int) { r.use(place) }
        var found: Curve?
        func variable(of body: Expr, _ said: String?) -> String? {
            if let said { return said }
            if let wanted { return wanted }
            if let respect = r.respect { return respect }
            let letters = body.symbols.subtracting(r.constants)
            if letters.count == 1 { return letters.first }
            // x among letters that stand for constants; not x and t together.
            for main in ["x", "t", "θ"] where letters.contains(main) {
                return letters.subtracting([main]).isDisjoint(with: ["x", "y", "t", "θ", "r", "h", "u", "v", "z", "s"]) ? main : nil
            }
            return letters.isEmpty ? "x" : nil
        }
        switch (definitions.count, equations.count, expressions.count) {
        case (1, 0, 0):
            let d = definitions[0]
            guard let x = variable(of: d.body, d.variable) else { return nil }
            use(d.place)
            // x = y² + 1: the other way round.
            if d.name == "x", d.variable == nil, wanted != "y", d.body.contains("y") { found = Curve(shape: .implicit(.symbol("x"), d.body)); break }
            guard x != d.name else { return nil }
            found = Curve(shape: .explicit(d.body), y: d.name, x: x, isFunction: d.variable != nil)
        case (2, 0, 0):
            let (a, b) = (definitions[0], definitions[1])
            // y = u³ with u = 2x − 1: a function of a function.
            for (outer, inner) in [(a, b), (b, a)] where outer.body.contains(inner.name) && !inner.body.contains(outer.name) {
                guard outer.body.symbols.subtracting(r.constants) == [inner.name], let x = variable(of: inner.body, inner.variable) else { return nil }
                use(a.place); use(b.place)
                let whole = outer.body.substituting(inner.name, with: inner.body)
                var curve = Curve(shape: .explicit(whole), y: outer.name, x: x, isFunction: outer.variable != nil)
                let du = Calculus.differentiated(Simplify.run(outer.body), inner.name), dx = Calculus.differentiated(Simplify.run(inner.body), x)
                let rule = "d\(outer.name)/d\(x) = d\(outer.name)/d\(inner.name) × d\(inner.name)/d\(x)."
                curve.steps = [Step("Find d\(outer.name)/d\(inner.name) and d\(inner.name)/d\(x)", "Differentiate each one by its own letter. Then the chain rule joins them: \(rule)",
                                    [MathLine(.symbol("d\(outer.name)/d\(inner.name)"), du), MathLine(.symbol("d\(inner.name)/d\(x)"), dx)]),
                               Step("Multiply them together", rule, [MathLine(.symbol(curve.derivativeName), .multiply([du, dx]))]),
                               Step("Put \(inner.name) back", "\(inner.name) = \(Format.text(inner.body)), so it's all in terms of \(x).", [MathLine(.symbol(curve.derivativeName), Calculus.differentiated(Simplify.run(whole), x))])]
                found = curve
            }
            if found == nil {
                // x = t², y = 2t³
                guard let across = [a, b].first(where: { $0.name == "x" }), let up = [a, b].first(where: { $0.name == "y" }) else { return nil }
                let letters = across.body.symbols.union(up.body.symbols).subtracting(r.constants)
                guard let t = across.variable ?? up.variable ?? (letters.count == 1 ? letters.first : ["t", "θ"].first { letters.contains($0) }), across.body.contains(t), up.body.contains(t) else { return nil }
                guard letters.subtracting([t]).isDisjoint(with: ["x", "y", "t", "θ", "u", "v"]) else { return nil }
                use(a.place); use(b.place)
                found = Curve(shape: .parametric(x: across.body, y: up.body, t: t))
            }
        case (0, 1, 0):
            let e = equations[0]
            let letters = e.left.symbols.union(e.right.symbols)
            guard letters.contains("x"), letters.contains("y"), wanted == nil || wanted == "x", r.respect == nil || r.respect == "x" else { return nil }
            use(e.place)
            // (sin y = x is x = sin y.)
            if case .symbol("x") = e.right, e.left.symbols == ["y"] { found = Curve(shape: .implicit(e.right, e.left)); break }
            found = Curve(shape: .implicit(e.left, e.right))
        case (0, 0, 1):
            let e = expressions[0]
            guard let x = variable(of: e.body, nil) else { return nil }
            use(e.place)
            found = Curve(shape: .explicit(e.body), x: x, isUnnamed: true)
        case (0, 0, 0):
            // Only dy/dx is given.
            let slopes = r.facts.enumerated().compactMap { place, fact -> (Int, CalculusWords.Derivative, Expr)? in
                if case .derivativeIs(let derivative, let body) = fact, !r.used.contains(place), derivative.order == 1, !body.symbols.isEmpty { return (place, derivative, body) }
                return nil
            }
            guard slopes.count == 1, let (place, derivative, body) = slopes.first, let x = derivative.by ?? variable(of: body, nil), body.symbols.subtracting(r.constants).isSubset(of: [x]) else { return nil }
            use(place)
            found = Curve(shape: .slope(body), y: derivative.of ?? "y", x: x, isFunction: derivative.isPrimed && derivative.of != "y")
        default:
            return nil
        }
        guard var curve = found else { return nil }
        curve.isRuleNamed = has("(?:product|quotient) rule", r.whole)
        for (place, name, function) in aliases {
            guard curve.y == function, curve.isFunction else { return nil }
            use(place)
            _ = name
        }
        for (place, name) in functions { guard name == curve.y, curve.isFunction else { return nil }; use(place) }
        curve.unit = definitions.first.flatMap { r.units[$0.place] } ?? r.unit(of: curve.y)
        return curve
    }

    // MARK: Values

    /// An expression as simply as it can be written, exactly.
    static func neat(_ expr: Expr) -> Expr {
        let run = Simplify.run(withoutLogs(Simplify.run(expr)))
        if run.number != nil { return run }
        let expanded = Simplify.expand(run)
        var options = [run, expanded]
        if run.symbols.isEmpty, let value = run.evaluate(), abs(value - value.rounded()) < 1e-12, abs(value) < 1e9, abs((expanded.evaluate() ?? .nan) - value) < 1e-9, run.containsFunction == false, !contains(run, .pi), !contains(run, .constant(.e)) {
            options.append(.integer(Int(value.rounded())))
        }
        return Solver.tidiest(options)
    }

    /// e^(2 ln 3) is 3².
    private static func withoutLogs(_ expr: Expr) -> Expr {
        switch expr {
        case .power(.constant(.e), let exponent):
            let factors: [Expr] = if case .multiply(let parts) = exponent { parts } else { [exponent] }
            guard let k = factors.firstIndex(where: { if case .function(.ln, _) = $0 { true } else { false } }), case .function(.ln, let inside) = factors[k] else { return expr }
            var rest = factors
            rest.remove(at: k)
            return .power(inside, rest.isEmpty ? .one : .multiply(rest))
        case .add(let parts): return .add(parts.map(withoutLogs))
        case .multiply(let parts): return .multiply(parts.map(withoutLogs))
        case .power(let base, let exponent): return .power(withoutLogs(base), exponent)
        default: return expr
        }
    }

    static func contains(_ expr: Expr, _ part: Expr) -> Bool {
        if expr == part { return true }
        switch expr {
        case .add(let parts), .multiply(let parts): return parts.contains { contains($0, part) }
        case .power(let a, let b): return contains(a, part) || contains(b, part)
        case .function(_, let a): return contains(a, part)
        default: return false
        }
    }

    /// Whether a number has sin or cos of a plain number left in it: cos 2 is wanted as a decimal
    /// (and written out it would look like 2 degrees).
    static func hasLooseTrig(_ expr: Expr) -> Bool { expr.symbols.isEmpty && expr.containsTrig }

    /// An expression as a line of working can show it.
    static func shown(_ expr: Expr) -> Expr {
        func hasNumberInTrig(_ e: Expr) -> Bool {
            switch e {
            case .function(let f, let a): return (f.takesAngle && a.symbols.isEmpty) || hasNumberInTrig(a)
            case .add(let parts), .multiply(let parts): return parts.contains(where: hasNumberInTrig)
            case .power(let a, let b): return hasNumberInTrig(a) || hasNumberInTrig(b)
            default: return false
            }
        }
        return hasNumberInTrig(expr) ? .symbol(Format.text(expr).replacingOccurrences(of: "/", with: "∕")) : expr
    }

    /// A value the way the question wants it: exact with its decimal beside it, or rounded.
    static func value(_ expr: Expr, _ r: Reading) -> (answer: Expr, approximation: String?) {
        guard let number = expr.evaluate() else { return (expr, nil) }
        if let rounding = r.rounding {
            let written = rounded(number, rounding)
            return (.symbol(written), nil)
        }
        if hasLooseTrig(expr) { return (.number(.real(number)), nil) }
        return Engine.presentNumber(expr, decimals: false)
    }

    static func rounded(_ number: Double, _ rounding: Rounding) -> String {
        var places = rounding.places ?? 0
        if let figures = rounding.figures {
            guard number != 0 else { return "0" }
            places = figures - 1 - Int(floor(log10(abs(number))))
            let scale = pow(10, Double(places)), once = (number * scale).rounded() / scale
            // (9.996 to 3 figures is 10.0.)
            if once != 0 { places = figures - 1 - Int(floor(log10(abs(once)) + 1e-12)) }
        }
        let scale = pow(10, Double(places))
        let value = (number * scale).rounded() / scale
        return String(format: "%.\(max(places, 0))f", value == 0 ? 0 : value).replacingOccurrences(of: "-", with: "−")
    }

    static func text(_ expr: Expr) -> String { Format.text(expr).replacingOccurrences(of: "/", with: "∕") }

    /// ′, ″ and ‴.
    static func primes(_ order: Int) -> String { ["", "′", "″", "‴"].indices.contains(order) ? ["", "′", "″", "‴"][order] : "⁽\(order)⁾" }

    /// (2, −7), as one thing to show.
    static func pair(_ x: Expr, _ y: Expr) -> Expr { .symbol("(\(text(x)), \(text(y)))") }

    /// ≈ (1.73, −10.39), where either isn't a whole number or a fraction.
    static func pairApproximation(_ points: [(Expr, Expr)]) -> String? {
        let loose = points.contains { $0.0.number == nil || $0.1.number == nil || $0.0.number?.integer == nil || $0.1.number?.integer == nil }
        guard loose else { return nil }
        let written = points.compactMap { x, y -> String? in
            guard let a = x.evaluate(), let b = y.evaluate() else { return nil }
            return "(\(Format.decimal((a * 1e4).rounded() / 1e4)), \(Format.decimal((b * 1e4).rounded() / 1e4)))"
        }
        return written.count == points.count ? "≈ " + written.joined(separator: ", ") : nil
    }
}

extension Expr {
    /// One fraction, or no fraction at all: no sum with a fraction as one of its terms.
    var isOneFraction: Bool {
        guard case .add(let terms) = self else { return true }
        return terms.allSatisfy { Simplify.numeratorAndDenominator($0).1.isOne }
    }
}

/// What goes beside an answer worked out from words: its value as a decimal, something worth
/// saying about it, a graph; and whether several answers belong together (all of a curve's
/// stationary points) rather than being one or the other.
struct Aside: Sendable {
    var approximation: String?
    var note: String?
    var plot: Plot?
    var belongTogether = false
}
