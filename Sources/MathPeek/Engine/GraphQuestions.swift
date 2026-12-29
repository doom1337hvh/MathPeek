import Foundation

/// Lines, curves and functions asked in words, read as phrases inside phrases: "the gradient of the perpendicular bisector of the line
/// joining (1, 2) and (5, 10)" is a gradient, of a bisector, of a line, through two points. So a new way of putting them together needs no
/// rule of its own. Every word and every number has to be accounted for: one that isn't understood means no answer.
/// Tried before the other solvers of words, on the lines of the question the pointer is in.
enum GraphQuestions {
    private static let known = Memo<Problem?>()

    static func problem(_ input: String) -> Problem? {
        guard isLikely(input) else { return nil }
        return known.value(for: input) {
            let display = input.trimmingCharacters(in: .whitespacesAndNewlines)
            guard var problem = read(display) else { return nil }
            problem.text = display
            return problem
        }
    }

    /// Whether it's worth reading at all: this is asked of every line on a screen.
    private static func isLikely(_ text: String) -> Bool {
        guard text.count >= 12, text.count <= 700, text.contains(where: \.isNumber) || text.contains("(") || text.contains("ₙ") || text.contains("ransformation") else { return false }
        let lower = text.lowercased()
        // (Without a word of the kind: two points with their coordinates.)
        return ["gradient", "line", "midpoint", "mid-point", "mid point", "distance", "intercept", "turning", "minimum", "maximum", "vertex", "symmetry", "roots", "curve", "graph", "function", "parallel", "perpendicular",
                "axis", "axes", "tangent", "mx", "co-ordinates", "n has", "solutions", "has a solution", "arranged", "solutions of", "to solve", "written in the form x", "transformation", "= f(", "t+1", "t + 1", "can be rearranged", "inverse", "reciprocal", "domain", "coordinates", "lowest", "greatest", "least", "n+1", "n + 1", "ₙ", "output", "isosceles", "right-angled", "circle x", "circle with", "of a circle", "of the circle"].contains { lower.contains($0) }
            || lower.contains("circle") && (lower.contains("equation") || lower.contains("x²") || lower.contains("x^2"))
            || text.range(of: #"\b[A-Z] ?\([^()]*,[^()]*\)|\([−-]?[\d./]+ ?, ?[−-]?[\d./a-z]+\)"#, options: .regularExpression) != nil
            || lower.range(of: #"(?<![a-z])[a-z] ?\( ?[a-zθ] ?\) ?=|[a-z] ?: ?[a-zθ] ?(?:→|↦|⟼|->)"#, options: .regularExpression) != nil
    }

    static func read(_ display: String) -> Problem? {
        var text = GraphWords.plain(display)
        // "Tom says lines A and B are parallel. Is he correct?" asks whether they are.
        if let found = GraphWords.groups(#"\b(?-i:([A-Z][a-z]+)) (?:says|said|thinks|claims|believes)(?: that)?,? ?["“”']?([^.?"“”]+)["“”']?\.?["“”']?\s+Is (?:he|she|they|\1) (?:correct|right)(?-i:\??)"#, in: text) {
            // ("The lines …" begins what's said, not a sentence.)
            let claim = GraphWords.groups(#"^([A-Z][a-z]+) (?=[a-z(])"#, in: found[2]) == nil ? found[2] : found[2].prefix(1).lowercased() + found[2].dropFirst()
            text = text.replacingOccurrences(of: found[0], with: ". Decide whether " + claim + ". ")
        }
        // "The line 2y = 5x − 8 has a gradient of 2.5. True or false?"
        if let found = GraphWords.groups(#"^\s*(?:(?:is (?:this|the following)(?: statement)? )?true or false\s*[:?.]\s*)?([A-Z(][^?]*?)[.?]?\s*(?:(?:is this (?:statement )?|state (?:whether|if) this (?:statement )?is )?true or false)?[.?]?\s*$"#, in: text),
           GraphWords.has(#"\btrue or false\b"#, text), !GraphWords.has(#"[.:]\s+[A-Z]|true or false"#, found[1]) {
            text = "Decide whether " + (GraphWords.groups(#"^([A-Z][a-z]+) (?=[a-z(])"#, in: found[1]) == nil ? found[1] : found[1].prefix(1).lowercased() + found[1].dropFirst()) + ". True or false."
        }
        // "f-1(x)" is f⁻¹(x) with its small −1 read as a big one: nothing is taken from a function's letter alone.
        for name in Set(GraphWords.every(#"(?<![A-Za-z])((?-i:[a-z])) ?\( ?[a-zθ] ?\) ?="#, in: text).map { $0[1] }) {
            text = text.replacingOccurrences(of: "(?<![A-Za-z\\d)])\(name) ?- ?1 ?\\(", with: "\(name)^(-1)(", options: .regularExpression)
        }
        // Several lettered parts in one: each is a question of its own.
        guard GraphWords.every(#"(?:^|\s)\((?:[b-h]|ii|iii)\)\s"#, in: text).isEmpty else { return nil }
        if let found = GraphRecurrence.problem(text) ?? GraphChoices.problem(text) ?? GraphReader.lineToDraw(text) ?? GraphMachine.problem(text) { return found }
        guard let notes = GraphWords.notes(&text) else { return nil }
        let functions = GraphWords.functionNames(in: text)
        // What the functions are comes before what's said of them.
        let all = GraphWords.sentences(text, functions: functions), rules = all.filter(isRule)
        let sentences = rules + all.filter { !isRule($0) }
        guard !sentences.isEmpty, sentences.count <= 14 else { return nil }
        let reader = GraphReader(notes: notes, functions: functions)
        do {
            for sentence in sentences { try reader.take(sentence) }
            return try reader.answer()
        } catch { return nil }
    }
}

private extension GraphQuestions {
    /// "f(x) = x² − 8x + 21", with nothing else said.
    static func isRule(_ sentence: [GraphWords.Token]) -> Bool {
        guard sentence.count <= 2, case .maths(let raw)? = sentence.first else { return false }
        // ("f(k) = 20" isn't what f is: the letter has to be in what it equals.)
        guard let head = GraphWords.groups(#"^[a-z] ?\( ?([a-zθ]) ?\) ?=([^=]*)$"#, in: raw) else { return false }
        return head[2].contains(head[1])
    }
}

/// What a question's sentences say, and what they ask.
final class GraphReader {
    typealias Token = GraphWords.Token
    /// Something that isn't understood, or can't be worked out from what's given.
    struct Stuck: Error {}

    // MARK: What there can be

    struct Point { var x: Expr; var y: Expr; var steps: [Step] = [] }

    /// A point as the words name it, worked out once everything has been read.
    indirect enum PointWords {
        case at(Expr, Expr)
        case name(String)
        case middle(Ends)
        case meeting(LineWords, LineWords)
        case turning(CurveWords, isLeast: Bool?)
        case centre(String)
        /// Where a point of one graph goes when the graph becomes another.
        case image(PointWords, CurveWords)
        /// One of the places a curve crosses the x-axis, the lowest first.
        case root(CurveWords, Int)
        /// One of the two places a line and a curve meet, the lowest x first.
        case common(ShapePair, Int)
        /// Where a curve crosses the y-axis.
        case height(CurveWords)
        /// A point moved by itself: so far across and up, or to the other side of an axis.
        case shifted(PointWords, across: Expr, up: Expr, mirror: String?)
    }

    indirect enum Ends { case two(PointWords, PointWords), line(LineWords) }

    indirect enum LineWords {
        case key(String)
        case facts(LineFacts)
        case axis(String)
    }

    struct LineFacts {
        var equation: Equation?
        var gradient: NumberWords?
        var points: [PointWords] = []
        var parallel: [LineWords] = []
        var perpendicular: [LineWords] = []
        var yCut: NumberWords?
        var xCut: NumberWords?
        var bisects: Ends?
        /// The circle it touches, and where.
        var touches: (circle: String, at: PointWords)?
        var isEmpty: Bool { equation == nil && gradient == nil && points.isEmpty && parallel.isEmpty && perpendicular.isEmpty && yCut == nil && xCut == nil && bisects == nil && touches == nil }
        /// Whether its gradient can be found from these alone.
        var hasDirection: Bool { equation != nil || gradient != nil || points.count >= 2 || !parallel.isEmpty || !perpendicular.isEmpty || bisects != nil || touches != nil }
    }

    enum CurveWords { case current, equation(Expr), named(String), moved(Moved) }

    /// y = a f(bx + c) + d, for an f that is only known by its graph.
    struct Moved: Equatable { var a = Rational(1), b = Rational(1), c = Rational(0), d = Rational(0) }

    struct CurveFacts {
        var rule: Expr?
        var moved: Moved?
        var points: [PointWords] = []
        var turning: (point: PointWords, isLeast: Bool?)?
        var least: NumberWords?
        var isLeast = true
        var symmetry: Expr?
        /// Where it crosses the x-axis.
        var roots: [Expr] = []
        var turnsOnAxis = false
        /// The graph it was moved from, and the steps.
        var steps: [Step] = []
        var was: (rule: Expr, mirror: String?)?
    }

    indirect enum NumberWords {
        case value(String)
        case gradient(LineWords)
        case yCut(LineWords), xCut(LineWords)
        case distance(Ends)
        case across(PointWords), up(PointWords)
        case scaled(Rational, NumberWords, String)
        case sum(NumberWords, NumberWords), difference(NumberWords, NumberWords), product(NumberWords, NumberWords)
        case flipped(NumberWords, negative: Bool)
        case best(CurveWords, isLeast: Bool)
        case triangle([PointWords])
        case disc(String, isArea: Bool)
        /// The one a line makes with the axes.
        case corner(LineWords)
        case curveCut(CurveWords)
        case roots(CurveWords, String)
        case count(CurveWords)
        /// How many times two graphs meet.
        case meetings(ShapePair)
        case radius(String)
    }

    /// What a question asks for.
    enum Wanted {
        case letters([String])
        case equation(LineWords)
        case curveEquation(CurveWords)
        case circleEquation(String)
        case points([PointWords])
        case number(NumberWords)
        case expression(String)
        case inverse(String)
        case inverseOf(Expr, String)
        case roots(CurveWords, asPoints: Bool)
        /// Only the x-coordinates, or only the y-coordinates, of two points.
        case coordinates(String, Ends)
        case completed(Expr)
        case turning(CurveWords, isLeast: Bool?)
        case symmetry(CurveWords)
        /// Everywhere a curve crosses the axes.
        case onAxes(CurveWords)
        case solve(String, String?)
        case excluded(String)
        case range(Character)
        case check(Claim)
        case transformation(CurveWords, CurveWords)
        case rearranged(Equation)
    }

    enum Claim { case equal(NumberWords, NumberWords), at(PointWords, Expr, Expr), row([PointWords]), touches(ShapePair), misses(ShapePair), meetsTwice(ShapePair), meet(LineWords, LineWords), isosceles([PointWords]), rightAngled([PointWords]), inCircle(PointWords, String, isAsked: Bool), crosses(CurveWords), on(PointWords, LineWords), parallel(LineWords, LineWords), perpendicular(LineWords, LineWords), onCurve(PointWords, CurveWords), same(String, String) }

    struct Rule {
        var letter: String; var body: Expr; var low: Rational?; var high: Rational?
        /// "−2 < x ≤ 3", as it was written.
        var written = ""
    }

    /// Something said to be equal to something else, with letters in it to be found.
    struct Fact { var left: Expr; var right: Expr; var steps: [Step] }

    let notes: GraphWords.Notes
    let functions: Set<Character>
    var rules: [Character: Rule] = [:]
    var points: [String: PointWords] = [:]
    /// Points known only by one coordinate, "P has x-coordinate 4", and what they're on: the axis, and how far along it.
    /// The last sentence that said something: what "its" is about.
    var lastFact: [GraphWords.Token] = []
    var halfKnown: [String: (axis: String, value: NumberWords)] = [:]
    var lines: [String: LineFacts] = [:]
    var curves: [String: CurveFacts] = [:]
    struct CircleFacts { var equation: Equation?; var centre: PointWords?; var radius: NumberWords?; var through: PointWords?; var diameter: Ends? }
    var circles: [String: CircleFacts] = [:]
    /// Points whose letters could be the other way round: "crosses the x-axis at A and B".
    var eitherWay: Set<String> = []
    var middles: [(PointWords, Ends)] = []
    var relations: [(LineWords, LineWords, isParallel: Bool)] = []
    /// What a shape's name says of its sides: in a rectangle ABCD, BC is at right angles to AB.
    var sides: [String: LineFacts] = [:]
    /// Lines whose direction is being worked out: one that depends on itself says nothing.
    var visiting: Set<String> = []
    /// The points being worked out from the two lines they're on, so neither line waits on the other.
    var placing: Set<String> = []
    /// The corners of a parallelogram of some kind, in order.
    var diagonals: [String] = []
    /// The letters an answer is wanted in terms of.
    var inTermsOf: Set<String>?
    var currentLine: String?, currentCurve: String?, currentPoint: PointWords?
    /// The graph that y = f(x) is made into, and the point that was moved with where it went.
    var becomes: CurveWords?, becomesFrom: CurveWords?
    /// Points said to be on a circle.
    var onCircles: [(PointWords, String)] = []
    /// A line and a curve said to touch, and the two that were last said to meet.
    var tangents: [ShapePair] = [], currentPair: ShapePair?
    var moves: (from: PointWords, to: PointWords)?
    var claims: [Claim] = []
    /// Equations between numbers or functions, as written: "f(3) = 19", "x = 4".
    var said: [String] = []
    var equalities: [(NumberWords, NumberWords)] = []
    var wanted: [Wanted] = []
    /// Only the positive one, only the negative one.
    var sign = 0
    /// "Show that …", rather than "Is …?".
    var showing = false
    /// "… does not pass through …".
    var isDenied = false
    /// What a letter can be, said apart from any function: "where x > 0".
    var limits: [String: (low: Rational?, high: Rational?, isUsed: Bool)] = [:]
    var letterValues: [String: Expr] = [:]
    var lettersUsed: [Step] = []

    init(notes: GraphWords.Notes, functions: Set<Character>) {
        self.notes = notes
        self.functions = functions
    }

    // MARK: The sentence being read

    var t: [Token] = []
    var i = 0

    var isDone: Bool { i >= t.count }
    func peek(_ ahead: Int = 0) -> Token? { i + ahead < t.count ? t[i + ahead] : nil }
    func see(_ words: String...) -> Bool { if case .word(let word)? = peek() { return words.contains(word) }; return false }
    func see(at ahead: Int, _ words: String...) -> Bool { if case .word(let word)? = peek(ahead) { return words.contains(word) }; return false }
    @discardableResult func eat(_ words: String...) -> Bool {
        if case .word(let word)? = peek(), words.contains(word) { i += 1; return true }
        return false
    }
    /// All of these words, one after another, or none of them.
    func eat(all words: [String]) -> Bool {
        for (index, word) in words.enumerated() { guard case .word(let found)? = peek(index), found == word else { return false } }
        i += words.count
        return true
    }
    var mathsHere: String? { if case .maths(let raw)? = peek() { return raw }; return nil }
    var nameHere: String? { if case .name(let name)? = peek() { return name }; return nil }

    /// Tries a way of reading what's next; what doesn't work out leaves the place where it was.
    func attempt<T>(_ way: () throws -> T?) -> T? {
        let start = i
        if let found = try? way() { return found }
        i = start
        return nil
    }

    // MARK: Maths as written

    static func tight(_ text: String) -> String { text.filter { $0 != " " } }

    /// An expression with its decimals kept exact.
    static func expression(_ raw: String) -> Expr? {
        var text = raw
        for found in GraphWords.every(#"(?<![\d.])\d*\.\d+"#, in: raw) {
            guard let value = Rational.parse(found[0]) else { return nil }
            text = text.replacingOccurrences(of: "(?<![\\d.])" + NSRegularExpression.escapedPattern(for: found[0]) + "(?![\\d.])", with: "(\(value.numerator)/\(value.denominator))", options: .regularExpression)
        }
        guard !text.contains("="), let read = Parser.expression(text) else { return nil }
        return read
    }

    static func tidy(_ expr: Expr) -> Expr { Simplify.run(Simplify.expand(Simplify.run(expr))) }

    static func rational(_ expr: Expr) -> Rational? { tidy(expr).number?.rational }

    /// "(2, 5)", "A(2, 5)", "A = (2, 5)": the point, and its name if it has one.
    static func point(_ raw: String) -> (name: String?, x: Expr, y: Expr)? {
        guard let found = GraphWords.groups(#"^((?-i:[A-Z])'?)? ?=? ?\((.+)\)$"#, in: raw) else { return nil }
        let inside = Array(found[2])
        var depth = 0, commas: [Int] = []
        for (index, character) in inside.enumerated() {
            if character == "(" { depth += 1 } else if character == ")" { depth -= 1 } else if character == ",", depth == 0 { commas.append(index) }
            guard depth >= 0 else { return nil }
        }
        guard commas.count == 1, let x = expression(String(inside[..<commas[0]])), let y = expression(String(inside[(commas[0] + 1)...])) else { return nil }
        return (found[1].isEmpty ? nil : found[1], x, y)
    }

    /// The two sides of an equation, where there are two.
    static func sides(_ raw: String) -> (String, String)? {
        let parts = raw.split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        return (parts[0], parts[1])
    }

    static func equation(_ raw: String) -> Equation? {
        guard let (left, right) = sides(raw), let l = expression(left), let r = expression(right) else { return nil }
        return Equation(left: l, right: r)
    }

    /// Whether it's the equation of a straight line in x and y: 3x + 2y = 7, y = mx + c, x = 4 (only where a line is being talked of).
    static func isLine(_ equation: Equation, alone: Bool = false) -> Bool {
        guard let form = lineForm(equation) else { return false }
        return !alone || !form.b.isZero
    }

    /// ax + by + c = 0.
    static func lineForm(_ equation: Equation) -> (a: Expr, b: Expr, c: Expr)? {
        let all = tidy(equation.left - equation.right)
        guard let inY = PolynomialForm(all, in: "y"), inY.degree <= 1, let rest = PolynomialForm(inY.coefficient(0), in: "x"), rest.degree <= 1 else { return nil }
        let b = tidy(inY.coefficient(1)), a = tidy(rest.coefficient(1)), c = tidy(rest.coefficient(0))
        guard !b.contains("x"), !a.contains("y"), !(a.isZero && b.isZero) else { return nil }
        return (a, b, c)
    }

    /// y = a rule in x that isn't a straight line.
    static func curveRule(_ equation: Equation) -> Expr? {
        let rule: Expr
        if equation.left == .symbol("y") { rule = equation.right } else if equation.right == .symbol("y") { rule = equation.left } else {
            // y − 3 = x², 2y = x² + 4
            guard let inY = PolynomialForm(tidy(equation.left - equation.right), in: "y"), inY.degree == 1, let k = inY.coefficient(1).number?.rational, !k.isZero else { return nil }
            rule = tidy(.multiply([.minusOne, inY.coefficient(0), .power(.number(.exact(k)), .minusOne)]))
        }
        return rule.contains("x") && !rule.contains("y") ? rule : nil
    }

    static func isLinear(_ rule: Expr) -> Bool { PolynomialForm(rule, in: "x").map { $0.degree <= 1 } ?? false }

    /// "y = -2f(x + 3) - 1", with f only known by its graph.
    func moved(_ raw: String) -> Moved? {
        let tight = Self.tight(raw)
        guard let found = GraphWords.groups(#"^y=(-|-?\d+(?:\.\d+)?|-?\(\d+/\d+\)|-?\d+/\d+)?([a-z])\(([^()]+|[^()]*\([^()]*\)[^()]*)\)([+-]\d+(?:\.\d+)?)?$"#, in: tight), let name = found[2].first,
              functions.contains(name), rules[name] == nil, let inside = Self.expression(found[3]), let line = PolynomialForm(inside, in: "x"), line.degree == 1,
              let b = Self.rational(line.coefficient(1)), let c = Self.rational(line.coefficient(0)) else { return nil }
        var result = Moved()
        if found[1] == "-" { result.a = Rational(-1) } else if !found[1].isEmpty {
            guard let a = Self.expression(found[1]).flatMap(Self.rational) else { return nil }
            result.a = a
        }
        result.b = b; result.c = c
        if !found[4].isEmpty {
            guard let d = Self.expression(found[4]).flatMap(Self.rational) else { return nil }
            result.d = d
        }
        return result.a.isZero ? nil : result
    }

    /// Whether a piece of maths uses a function: f(2), fg(x), (fg)⁻¹(x).
    func isCall(_ raw: String) -> Bool {
        guard let regex = Patterns.expression(pattern: #"(?<![A-Za-z])([a-zA-Z]{1,4}) ?(?:∘ ?[a-z] ?)?\)? ?(?:\^ ?\(? ?-? ?\d ?\)?|⁻¹|²|³)? ?\("#) else { return false }
        return regex.matches(in: raw, range: NSRange(raw.startIndex..., in: raw)).contains { match in
            Range(match.range(at: 1), in: raw).map { raw[$0].allSatisfy { functions.contains($0) } } ?? false
        }
    }
}
