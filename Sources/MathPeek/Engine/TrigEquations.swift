import Foundation

/// The angles an answer may be: 0° ≤ x ≤ 360°, −π < x < π, or an acute angle.
struct AngleRange: Hashable, Sendable {
    /// In degrees, or in radians as multiples of π, whichever the question is in.
    var low: Expr
    var high: Expr
    var includesLow = true
    var includesHigh = true
    /// What it's called where it isn't written with signs: "an acute angle".
    var name: String?

    func text(_ x: String) -> String {
        if let name { return name }
        func end(_ value: Expr) -> String { Format.text(value) + (MathSettings.angles == .degrees ? "°" : "") }
        return "\(end(low)) \(includesLow ? "≤" : "<") \(x) \(includesHigh ? "≤" : "<") \(end(high))"
    }
}

/// How many figures an answer is to be given to.
struct AnswerRounding: Hashable, Sendable {
    var places: Int?
    var figures: Int?
    var words: String

    func text(_ value: Double) -> String {
        var decimals = places ?? 0
        if let figures { decimals = value == 0 ? 0 : figures - 1 - Int(log10(abs(value)).rounded(.down)) }
        let scale = pow(10, Double(decimals))
        // (12.345 is held as 12.34499…: a hair is added so that a five still rounds up.)
        let near = (value * scale * (1 + 1e-13)).rounded(.toNearestOrAwayFromZero) / scale
        return String(format: "%.\(max(decimals, 0))f", near == 0 ? 0 : near).replacingOccurrences(of: "-", with: "−")
    }
}

/// "sin θ < 0", "where tan x is positive".
struct TrigSign: Hashable, Sendable {
    var function: MathFunction
    var letter: String
    var isMore: Bool

    func holds(_ angle: Double) -> Bool { let value = Expr.apply(function, angle); return isMore ? value > 1e-9 : value < -1e-9 }
    var words: String { "\(function.rawValue) \(letter) is \(isMore ? "positive" : "negative")" }
}

/// What a question asks of the angles that solve its equation.
struct TrigAsk: Hashable, Sendable {
    enum Pick: Hashable, Sendable { case all, smallest, largest, count, sum }
    var range: AngleRange?
    var rounding: AnswerRounding?
    var pick = Pick.all
    /// "Find the exact value of".
    var wantsExact = false
    /// "The first two positive solutions": so many of the smallest.
    var first: Int?
    /// A solution the question gives, not wanted again.
    var known: Double?
    /// Only the ones where these hold.
    var signs: [TrigSign] = []
}

/// Equations with the unknown inside sin, cos, tan, sec, cosec or cot: every angle in the range asked for,
/// with the working by the method that's taught for that shape of equation. Whatever the method finds is
/// checked against the graph: the places where the two sides really are equal.
enum TrigEquations {
    static func solution(_ equation: Equation, _ x: String, _ problem: Problem) -> Solution? {
        let difference = Simplify.run(equation.left - equation.right)
        let whole = equation.left - equation.right
        guard hasAngle(whole, x), whole.symbols == [x] else { return nil }
        // An x outside the sine or cosine as well as inside, x = cos x, only makes sense in radians.
        let isMixed = isOutside(whole, x)
        if isMixed, MathSettings.angles == .degrees {
            guard problem.angles != .degrees else { return nil }
            return MathSettings.$angles.withValue(.radians) { solution(equation, x, problem) }
        }
        let degrees = MathSettings.angles == .degrees
        let half = degrees ? 180.0 : Double.pi, turn = half * 2
        let question = MathLine(equation.left, equation.right)
        let task = "Solve for \(x)"
        let plot = Engine.plot(of: equation.right.isZero ? [(Format.text(equation.left), equation.left)]
                                   : [(Format.text(equation.left), equation.left), (Format.text(equation.right), equation.right)])
        let f = compiled(whole, x)

        // True whatever the angle is: an identity.
        let trials = [0.1234, 0.7071, 1.0912, 1.9371, 2.6543, 3.3331, 4.0123, 5.2229, 5.8517].map { f($0 * half / .pi) }.filter { $0.isFinite }
        if !isMixed || difference.isZero, trials.count >= 5, trials.allSatisfy({ abs($0) < 1e-9 }) {
            return Solution(problem: problem, question: question, task: "Check", answers: [], steps: proof(equation, x),
                            note: "True for every value of \(x): the two sides are always equal.")
        }

        let ask = problem.trig ?? TrigAsk()
        let range = ask.range ?? (isMixed ? nil : AngleRange(low: .zero, high: degrees ? .integer(360) : .multiply([.two, .pi]), includesHigh: false))
        var low = range?.low.evaluate() ?? -30, high = range?.high.evaluate() ?? 30
        guard low < high, high - low <= turn * 12 else { return nil }
        if range == nil, !isMixed { (low, high) = (0, turn) }
        func isInside(_ value: Double) -> Bool {
            let hair = turn * 1e-9
            guard value > low - hair, value < high + hair else { return false }
            if abs(value - low) <= hair { return range?.includesLow ?? true }
            if abs(value - high) <= hair { return range?.includesHigh ?? true }
            return true
        }

        // Where the two sides are equal, off the graph.
        let fastest = angles(in: whole, x).compactMap { linear($0, x).map { abs($0.slope) } }.max() ?? 4
        let seen = roots(of: f, from: low, to: high, step: turn / 1440 / max(1, min(fastest, 12))).filter { isInside($0) && isDefined(whole, x, $0) }
        guard seen.count <= 80, !isMixed || seen.count <= 10 else { return nil }

        // The method, where there is one, if it comes to the same angles.
        var steps: [Step] = []
        var values: [Double] = []
        /// All of them on one line: what's left once they've come from more than one place.
        func gathered(_ values: [Double]) -> MathLine {
            MathLine(parts: [.symbol(x), .symbol(values.map { Format.text(angle($0)) + (degrees ? "°" : "") }.joined(separator: ", "))], suffix: values.count == 1 ? "only" : nil)
        }
        var isScattered = false
        if !isMixed, let plan = plan(for: equation, x) {
            steps = plan.steps
            var found: [Double] = [], sources = 0
            for (index, basic) in plan.basics.enumerated() {
                guard let (angles, working) = every(basic, x, low, high, isInside, range, half, place: plan.basics.count > 1 ? index : nil) else { found = []; steps = []; break }
                steps += working
                found += angles
                if !angles.isEmpty { sources += 1 }
            }
            isScattered = sources > 1
            let kept = found.filter { value in isDefined(whole, x, value) && abs(f(value)) < 1e-6 }
            values = distinct(kept, turn * 1e-8)
            if values.count < distinct(found, turn * 1e-8).count {
                steps.append(Step("Leave out what doesn't work", "At one of these angles a part of the equation has no value, so it isn't a solution.", values.isEmpty ? [] : [gathered(values)]))
                isScattered = false
            }
        }
        let same = values.count == seen.count && zip(values, seen).allSatisfy {
            // (Where the graph only touches, it's so flat that the lowest point can't be seen as closely as it can be worked out.)
            abs($0 - $1) < turn * 2e-7 || (abs($0 - $1) < turn * 3e-4 && abs(f($0)) <= max(abs(f($1)), 1e-14))
        }
        if !same || steps.isEmpty {
            // (A method that loses or adds an angle isn't shown.)
            values = seen
            isScattered = false
            let place = range.map { "for \($0.text(x))" } ?? "between \(Format.decimal(low)) and \(Format.decimal(high))"
            steps = [Step("Find where the two sides are equal", "The graphs of the two sides cross at these values, \(place).",
                          values.map { MathLine(.symbol(x), angle($0), suffix: degrees ? "°" : nil) })
                .hinted("Sketch both sides as graphs", "The solutions are where they cross. Home in on each one by trying values either side\(isMixed ? ", with your calculator in radians" : "").")]
        }

        let limits = range.map { $0.text(x) } ?? ""
        let isGiven = ask.range != nil
        let usual = degrees ? "Solutions between 0° and 360°." : "Solutions between 0 and 2π."
        // On the card: a range that wasn't given isn't "the range", and a sine that's on its own already isn't to be got there.
        if !isGiven || equation.right.symbols.isEmpty {
            var isAlone = false
            if case .function(let function, _) = equation.left { isAlone = function.takesAngle }
            func isFinding(_ step: Step) -> Bool { step.title == "Get \(Format.text(equation.left)) on its own" }
            if isAlone, equation.right.number != nil { steps.removeAll(where: isFinding) }
            // (The angles of 2x go up to 720°, as the step before says.)
            let isPlain = !steps.contains { $0.title == "Work out \(x) from each one" }
            steps = steps.map { step in
                if !isGiven, step.title == "Find every angle in the range" { return step.hinted("Find every angle \(!isPlain ? "in that range" : (degrees ? "from 0° to 360°" : "from 0 to 2π"))", step.hint?.how) }
                if isAlone, isFinding(step) { return step.hinted("Work out the other side", "\(Format.text(equation.left)) is on its own already, so there's only a sum to do on the other side.") }
                return step
            }
        }
        // (An acute angle: the inverse gives the only one there is.)
        if isGiven, low >= 0, high <= half / 2, values.count == 1, steps.count >= 2, steps[steps.count - 1].title == "Find every angle in the range", steps[steps.count - 2].title == "Find the first angle" {
            let last = steps.removeLast(), first = steps.removeLast()
            steps.append(Step(first.title, first.explanation, first.lines + last.lines).hinted("Find the angle", first.hint?.how))
        }
        if values.isEmpty, ask.pick != .count {
            return Solution(problem: problem, question: question, task: task, answers: [], steps: steps,
                            note: isGiven ? "There are no solutions" + (range?.name == nil ? " for \(limits)." : ".") : "There are no real solutions.", plot: plot)
        }
        func isPlain(_ value: Double) -> Bool { degrees && abs(value - value.rounded()) < 1e-9 }
        func written(_ value: Double) -> Expr {
            guard let rounding = ask.rounding, !isPlain(value) else { return angle(value) }
            return .symbol(rounding.text(value))
        }
        func line(_ value: Double) -> MathLine { MathLine(.symbol(x), written(value), suffix: degrees ? "°" : nil) }
        let isRounding = ask.rounding != nil && values.contains { !isPlain($0) }
        if isScattered, isRounding || ask.pick != .all || ask.first != nil || !ask.signs.isEmpty {
            steps.append(Step("Put the solutions together", "Take them from every equation, smallest first.", [gathered(values)]))
        }
        if !ask.signs.isEmpty {
            let kept = values.filter { value in ask.signs.allSatisfy { $0.holds(value) } }
            guard !kept.isEmpty else { return nil }
            values = kept
            steps.append(Step("Keep the ones where \(ask.signs.map(\.words).joined(separator: " and "))", "Work out \(ask.signs.map { Format.text(.function($0.function, .symbol($0.letter))) }.joined(separator: " and ")) for each angle and look at its sign.", isRounding ? [gathered(values)] : values.map(line)))
        }
        if let known = ask.known {
            // (The one given may have been rounded.)
            let rest = values.filter { abs($0 - known) > turn * 0.0015 }
            guard rest.count == values.count - 1, !rest.isEmpty else { return nil }
            values = rest
        }
        switch ask.pick {
        case .count:
            steps.append(Step("Count them", "Count each angle once.", []))
            return Solution(problem: problem, question: question, task: "How many solutions", answers: [MathLine(.integer(values.count))], steps: steps, plot: plot)
        case .sum:
            let total = angle(values.reduce(0, +))
            steps.append(Step("Add them up", "Put every one of them in the sum.", [MathLine(.add(values.map(angle)), total, suffix: degrees ? "°" : nil)]))
            return Solution(problem: problem, question: question, task: "Add the solutions", answers: [MathLine(total, suffix: degrees ? "°" : nil)], steps: steps, plot: plot)
        case .smallest, .largest:
            values = [ask.pick == .smallest ? values[0] : values[values.count - 1]]
            steps.append(Step(ask.pick == .smallest ? "Take the smallest" : "Take the largest", "", [isRounding ? gathered(values) : MathLine(.symbol(x), angle(values[0]), suffix: degrees ? "°" : nil)]))
        case .all:
            if let first = ask.first {
                guard values.count >= first else { return nil }
                values = Array(values.prefix(first))
                steps.append(Step("Take the first \(["two", "three", "four", "five", "six"][min(max(first - 2, 0), 4)])", "", isRounding ? [gathered(values)] : values.map(line)))
            }
        }
        let answers = values.map(line)
        if let rounding = ask.rounding, values.contains(where: { !isPlain($0) }) {
            steps.append(Step("Round to \(rounding.words)", "", answers))
        }
        var approximation: String?
        if ask.rounding == nil {
            func short(_ value: Double) -> String {
                degrees ? Format.decimal((value * 10).rounded() / 10) + "°" : AnswerRounding(places: nil, figures: 3, words: "").text(value)
            }
            if !degrees || values.contains(where: { abs($0 * 10 - ($0 * 10).rounded()) > 1e-7 }) {
                approximation = "\(x) ≈ " + values.map(short).joined(separator: values.count > 2 ? ", " : " or ")
            }
            if !degrees, values.allSatisfy({ $0 == 0 }) { approximation = nil }
        }
        let note: String? = isMixed ? "\(x) is in radians." : (isGiven ? nil : usual)
        return Solution(problem: problem, question: question, task: task, answers: answers, approximation: approximation, steps: steps, note: note,
                        plot: Engine.plot(of: equation.right.isZero ? [(Format.text(equation.left), equation.left)]
                                              : [(Format.text(equation.left), equation.left), (Format.text(equation.right), equation.right)], marks: values))
    }

    /// Whether x is outside the sine or cosine as well as inside it: x = cos x.
    static func isMixed(_ equation: Equation, _ x: String) -> Bool { hasAngle(equation.left - equation.right, x) && isOutside(equation.left - equation.right, x) }

    /// Each side of an identity in sines and cosines, and the two compared.
    private static func proof(_ equation: Equation, _ x: String) -> [Step] {
        guard let left = mixture(of: Simplify.run(equation.left), x), let right = mixture(of: Simplify.run(equation.right), x, base: left.angle) else { return [] }
        let s = Expr.function(.sin, left.angle), c = Expr.function(.cos, left.angle)
        func whole(_ side: (top: Mixture, bottom: Mixture, angle: Expr, used: [String])) -> Expr { side.bottom.terms == Mixture(.one).terms ? side.top.expr(s, c) : side.top.expr(s, c) / side.bottom.expr(s, c) }
        let one = whole(left), two = whole(right), used = (left.used + right.used).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        guard Format.text(one).count < 90, Format.text(two).count < 90 else { return [] }
        var steps = [Step("Write each side in \(Format.text(s)) and \(Format.text(c))", used.isEmpty ? "" : "Use \(TrigValues.listed(used)).", [MathLine(equation.left, one), MathLine(equation.right, two)])]
        // Multiplied across, and sin² written as 1 − cos², the two are the same thing.
        let across = left.top.multiplied(by: right.bottom).reduced(sine: true).expr(s, c), over = right.top.multiplied(by: left.bottom).reduced(sine: true).expr(s, c)
        if one != two {
            guard across == over, Format.text(across).count < 90 else { return [] }
            steps.append(Step("Compare them", "Use sin²A + cos²A = 1. Left top × right bottom and right top × left bottom both come to this, so the two sides are equal.", [MathLine(across)]))
        }
        return steps
    }

    // MARK: Looking at the equation

    /// Whether `x` is inside a sine, cosine or one of their relations.
    static func hasAngle(_ expr: Expr, _ x: String) -> Bool {
        switch expr {
        case .number, .constant, .symbol: false
        case .add(let parts), .multiply(let parts): parts.contains { hasAngle($0, x) }
        case .power(let base, let exponent): hasAngle(base, x) || hasAngle(exponent, x)
        case .function(let function, let inside): function.takesAngle ? inside.contains(x) : hasAngle(inside, x)
        }
    }

    private static func isOutside(_ expr: Expr, _ x: String) -> Bool {
        switch expr {
        case .number, .constant: false
        case .symbol(let name): name == x
        case .add(let parts), .multiply(let parts): parts.contains { isOutside($0, x) }
        case .power(let base, let exponent): isOutside(base, x) || isOutside(exponent, x)
        case .function(let function, let inside): function.takesAngle ? false : isOutside(inside, x)
        }
    }

    /// What's inside each sine, cosine or relation with `x` in it.
    static func angles(in expr: Expr, _ x: String) -> [Expr] {
        switch expr {
        case .number, .constant, .symbol: []
        case .add(let parts), .multiply(let parts): parts.flatMap { angles(in: $0, x) }
        case .power(let base, let exponent): angles(in: base, x) + angles(in: exponent, x)
        case .function(let function, let inside): function.takesAngle ? (inside.contains(x) ? [inside] : []) : angles(in: inside, x)
        }
    }

    /// ax + b as a and b, in numbers.
    static func linear(_ expr: Expr, _ x: String) -> (slope: Double, start: Double)? {
        guard let form = PolynomialForm(expr, in: x), form.degree == 1, let slope = form.coefficient(1).evaluate(), let start = form.coefficient(0).evaluate(), slope != 0 else { return nil }
        return (slope, start)
    }

    /// Whether every part of it has a value there: tan 90° hasn't, nor has 1/sin 180°.
    static func isDefined(_ expr: Expr, _ x: String, _ value: Double) -> Bool {
        switch expr {
        case .number, .constant, .symbol: return true
        case .add(let parts), .multiply(let parts): return parts.allSatisfy { isDefined($0, x, value) }
        case .power(let base, let exponent):
            guard isDefined(base, x, value), isDefined(exponent, x, value) else { return false }
            if let power = exponent.number, power.isNegative { return abs(base.evaluate([x: value]) ?? 0) > 1e-7 }
            return true
        case .function(let function, let inside):
            guard isDefined(inside, x, value) else { return false }
            guard function.takesAngle, let angle = inside.evaluate([x: value]) else { return true }
            switch function {
            case .tan, .sec: return abs(Expr.apply(.cos, angle)) > 1e-7
            case .cot, .csc: return abs(Expr.apply(.sin, angle)) > 1e-7
            default: return true
            }
        }
    }

    /// The expression as a function of x, quick enough to try thousands of values. Not a number where it has none.
    static func compiled(_ expr: Expr, _ x: String) -> (Double) -> Double {
        switch expr {
        case .number(let value):
            let value = value.double
            return { _ in value }
        case .constant(let constant):
            let value = constant == .pi ? Double.pi : M_E
            return { _ in value }
        case .symbol(let name):
            return name == x ? { $0 } : { _ in .nan }
        case .add(let parts):
            let parts = parts.map { compiled($0, x) }
            return { t in var sum = 0.0; for part in parts { sum += part(t) }; return sum }
        case .multiply(let parts):
            let parts = parts.map { compiled($0, x) }
            return { t in var product = 1.0; for part in parts { product *= part(t) }; return product }
        case .power(let base, let exponent):
            let inner = compiled(base, x)
            if let rational = exponent.number?.rational, !rational.isInteger, rational.denominator % 2 == 1 {
                let power = rational.double, isEven = rational.numerator % 2 == 0
                return { t in let b = inner(t); return b < 0 ? (isEven ? pow(-b, power) : -pow(-b, power)) : pow(b, power) }
            }
            let power = compiled(exponent, x)
            return { t in pow(inner(t), power(t)) }
        case .function(let function, let inside):
            let inner = compiled(inside, x)
            let scale = MathSettings.angles == .degrees ? Double.pi / 180 : 1
            switch function {
            case .sin: return { Foundation.sin(inner($0) * scale) }
            case .cos: return { Foundation.cos(inner($0) * scale) }
            case .tan: return { Foundation.tan(inner($0) * scale) }
            case .sec: return { 1 / Foundation.cos(inner($0) * scale) }
            case .csc: return { 1 / Foundation.sin(inner($0) * scale) }
            case .cot: return { 1 / Foundation.tan(inner($0) * scale) }
            case .asin: return { Foundation.asin(inner($0)) / scale }
            case .acos: return { Foundation.acos(inner($0)) / scale }
            case .atan: return { Foundation.atan(inner($0)) / scale }
            default: return { Expr.apply(function, inner($0)) }
            }
        }
    }

    /// Where a function is nought from `low` to `high`: where its sign changes, and where it comes down to nought and goes back up.
    static func roots(of f: (Double) -> Double, from low: Double, to high: Double, step: Double) -> [Double] {
        let count = min(max(Int(((high - low) / step).rounded(.up)), 200), 60000)
        let width = (high - low) / Double(count)
        // (Half a step over at each end, so that a root at the very end has something on both sides of it. An odd start keeps
        // samples off the angles where graphs like these meet.)
        let start = low - width * 0.537
        var points: [(at: Double, value: Double)] = []
        points.reserveCapacity(count + 3)
        for i in 0...(count + 2) {
            let t = start + Double(i) * width
            points.append((t, f(t)))
        }
        var found: [Double] = []
        for i in 1..<points.count {
            let (a, fa) = points[i - 1], (b, fb) = points[i]
            guard fa.isFinite, fb.isFinite else { continue }
            if fb == 0 { found.append(b); continue }
            if fa * fb < 0 {
                var (p, q) = (a, b)
                for _ in 0..<80 {
                    let middle = (p + q) / 2, value = f(middle)
                    guard value.isFinite else { break }
                    if value * fa <= 0 { q = middle } else { p = middle }
                }
                // (A jump across a line the graph never touches isn't a root.)
                let root = (p + q) / 2
                if abs(f(root)) < 1e-6 { found.append(root) }
            } else if i + 1 < points.count, points[i + 1].value.isFinite, abs(fb) <= abs(fa), abs(fb) <= abs(points[i + 1].value), fb * points[i + 1].value > 0 {
                // The lowest point between them, if it gets down to nought.
                var (p, q) = (a, points[i + 1].at)
                let ratio = 0.6180339887498949
                var c = q - (q - p) * ratio, d = p + (q - p) * ratio
                var fc = abs(f(c)), fd = abs(f(d))
                for _ in 0..<70 {
                    if fc < fd { q = d; d = c; fd = fc; c = q - (q - p) * ratio; fc = abs(f(c)) }
                    else { p = c; c = d; fc = fd; d = p + (q - p) * ratio; fd = abs(f(d)) }
                }
                let root = (p + q) / 2
                if abs(f(root)) < 1e-11 * max(1, abs(fa)) { found.append(root) }
            }
        }
        return distinct(found.map { tidy($0, f) }, max(width * 1e-3, 1e-7))
    }

    /// A root that's a hair from a whole number of degrees, or a simple fraction of π, is that angle.
    private static func tidy(_ root: Double, _ f: (Double) -> Double) -> Double {
        let unit = MathSettings.angles == .degrees ? 1.0 : Double.pi / 180
        for parts in [2.0, 7.0, 11.0, 60.0] {
            let near = (root / unit * parts).rounded() / parts * unit
            if near != root, abs(near - root) < 4e-6 * unit, abs(f(near)) < 1e-11 { return near }
            if parts == 2, near != root, abs(near - root) < 0.1 * unit, abs(f(near)) < 1e-15, abs(f((near + root) / 2)) < 1e-11 { return near }
        }
        return root
    }

    static func distinct(_ values: [Double], _ gap: Double) -> [Double] {
        var kept: [Double] = []
        for value in values.sorted() where kept.last.map({ abs($0 - value) > gap }) ?? true { kept.append(abs(value) < 1e-12 ? 0 : value) }
        return kept
    }

    /// An angle as a nice value if it's one: 30, or π/6.
    static func angle(_ value: Double) -> Expr {
        if MathSettings.angles == .degrees {
            if abs(value - value.rounded()) < 1e-8 { return .integer(Int(value.rounded())) }
            let tidy = (value * 60).rounded() / 60
            return .number(.real(abs(tidy - value) < 1e-9 ? tidy : value))
        }
        let turns = value / .pi
        for bottom in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 15, 16, 18, 20, 24, 30, 32, 36, 40, 45, 48, 60, 72, 90, 180] {
            let top = (turns * Double(bottom)).rounded()
            if abs(turns - top / Double(bottom)) < 1e-10 { return Simplify.multiply([.fraction(Int(top), bottom), .pi]) }
        }
        return .number(.real(value))
    }

    // MARK: The method

    /// sin, cos or tan of an angle equal to a number.
    struct Basic {
        var function: MathFunction
        var angle: Expr
        var value: Expr
    }

    struct Plan {
        var steps: [Step]
        var basics: [Basic]
    }

    /// Every angle in the range that has this sine, cosine or tangent, with the working.
    private static func every(_ basic: Basic, _ x: String, _ low: Double, _ high: Double, _ isInside: (Double) -> Bool, _ range: AngleRange?,
                              _ half: Double, place: Int? = nil) -> ([Double], [Step])? {
        guard let value = basic.value.evaluate(), let (slope, start) = linear(basic.angle, x) else { return nil }
        let turn = half * 2, isDegrees = half == 180, sign = isDegrees ? "°" : nil
        let name = basic.function.rawValue, written = Format.text(.function(basic.function, basic.angle)), number = Format.text(basic.value)
        if basic.function != .tan, abs(value) > 1 + 1e-12 {
            return ([], [Step("\(written) = \(number) has no solutions", "\(basic.function == .sin ? "Sine" : "Cosine") is never more than 1 or less than −1.", []).hinted("Look at \(written) = \(number)")])
        }
        let first = switch basic.function {
        case .sin: asin(max(-1, min(1, value))) / .pi * half
        case .cos: acos(max(-1, min(1, value))) / .pi * half
        default: atan(value) / .pi * half
        }
        let families = basic.function == .sin ? [first, half - first] : (basic.function == .cos ? [first, -first] : [first])
        let period = basic.function == .tan ? half : turn
        let ends = [slope * low + start, slope * high + start].sorted()
        var inner: [Double] = []
        for family in families {
            for n in Int(((ends[0] - family) / period).rounded(.down) - 1)...Int(((ends[1] - family) / period).rounded(.up) + 1) { inner.append(family + Double(n) * period) }
        }
        let kept = distinct(inner, turn * 1e-9).filter { isInside(($0 - start) / slope) }
        let angles = kept.map { ($0 - start) / slope }.sorted()
        let isPlain = basic.angle == .symbol(x)
        var steps = [Step("Find the first angle", "Undo the \(name) in \(written) = \(number) with the inverse \(name).", [MathLine(.function(basic.function.inverse!, basic.value), Self.angle(first), suffix: sign)])
            .hinted(place.map { "\($0 == 0 ? "Start with" : "Now solve") \(written) = \(number)" }, "\(name)⁻¹ undoes \(name). Use it on the other side to get one angle.")]
        let full = isDegrees ? "360°" : "2π", straight = isDegrees ? "180°" : "π"
        let rule = switch basic.function {
        case .sin: "An angle and \(straight) minus it have the same sine, and sine repeats every \(full)."
        case .cos: "An angle and minus that angle have the same cosine, and cosine repeats every \(full)."
        default: "Tangent repeats every \(straight)."
        }
        let inside = Format.text(basic.angle)
        if !isPlain, let range {
            let bounds = AngleRange(low: Self.angle(ends[0]), high: Self.angle(ends[1]), includesLow: slope > 0 ? range.includesLow : range.includesHigh,
                                    includesHigh: slope > 0 ? range.includesHigh : range.includesLow)
            steps.append(Step("Work out the range for \(inside)", "\(range.name == nil ? range.text(x) : "\(x) is \(range.text(x))") means \(bounds.text(inside)).", []).hinted(nil, "Do to both ends of the range what's done to \(x)."))
        }
        if kept.isEmpty {
            steps.append(Step("None of these are in the range", rule, []).hinted("Find every angle in the range", rule))
        } else {
            steps.append(Step("Find every angle in the range", rule, kept.map { MathLine(basic.angle, Self.angle($0), suffix: sign) }))
            if !isPlain { steps.append(Step("Work out \(x) from each one", undoing(basic.angle, x), angles.map { MathLine(.symbol(x), Self.angle($0), suffix: sign) })) }
        }
        return (angles, steps)
    }

    /// What gets x back out of 2x + 30: "Take 30° from each one, then divide by 2."
    private static func undoing(_ angle: Expr, _ x: String) -> String {
        guard let form = PolynomialForm(angle, in: x), form.degree == 1, let slope = form.coefficient(1).evaluate(), let start = form.coefficient(0).evaluate(), slope > 0 else { return "Undo what's done to \(x), the last thing first." }
        let sign = MathSettings.angles == .degrees ? "°" : "", size = form.coefficient(1)
        let first = start == 0 ? nil : (start > 0 ? "take \(Format.text(form.coefficient(0)))\(sign) from each one" : "add \(Format.text(Simplify.run(-form.coefficient(0))))\(sign) to each one")
        let second: String? = if size.isOne { nil } else if let part = size.number?.rational, part.numerator == 1 { "multiply \(first == nil ? "each one " : "")by \(part.denominator)" } else { "divide \(first == nil ? "each one " : "")by \(Format.text(size))" }
        let all = [first, second].compactMap { $0 }.joined(separator: ", then ")
        // (The numbers in a sentence of their own: one of them can be an answer too.)
        return "Undo what's done to \(x)\(first != nil && second != nil ? ", the last thing first" : ""). \(all.prefix(1).uppercased() + all.dropFirst())."
    }

    /// The letter that stands for the one sine, cosine or tangent an equation is written in.
    private static let stand = "§"

    static func plan(for equation: Equation, _ x: String) -> Plan? {
        let left = Simplify.run(equation.left), right = Simplify.run(equation.right)
        let whole = Simplify.run(left - right)
        // sin 2θ/(1 + cos 2θ) = 4: the left is tan θ, which is what it's there to show.
        if right.symbols.isEmpty, Engine.hasSymbolicDenominator(equation.left), TrigValues.functions(in: equation.left).count > 1, let (single, working) = TrigForms.simplified(equation.left), TrigValues.functions(in: single).count == 1,
           let plan = inOneFunction(Simplify.run(single - right), Equation(left: single, right: right), x) {
            return Plan(steps: working + [Step("Put that in place of the left side", "The two are always equal, so this is the same equation.", [MathLine(single, right)])] + plan.steps, basics: plan.basics)
        }
        return inOneFunction(whole, equation, x) ?? inSineAndCosine(whole, equation, x) ?? inFactors(equation, x)
    }

    /// (1 − 2 cos x)(tan x + 1) = 0: each bracket by itself, where they're not all in the one function.
    private static func inFactors(_ equation: Equation, _ x: String) -> Plan? {
        guard equation.right.isZero, case .multiply(let parts) = equation.left else { return nil }
        let factors = parts.filter { $0.contains(x) }.map { part -> Expr in if case .power(let base, let n) = part, (n.number?.integer ?? 0) > 0 { base } else { part } }
        guard factors.count > 1, factors.allSatisfy({ !Engine.hasSymbolicDenominator($0) }) else { return nil }
        var steps = [Step("Set each factor equal to zero", "If things multiply to make zero, one of them must be zero.", factors.map { MathLine($0, .zero) })], basics: [Basic] = []
        for factor in factors {
            guard let one = plan(for: Equation(left: factor, right: .zero), x) else { return nil }
            steps += one.steps
            basics += one.basics.filter { new in !basics.contains { $0.function == new.function && $0.angle == new.angle && $0.value == new.value } }
        }
        return basics.isEmpty ? nil : Plan(steps: steps, basics: basics)
    }

    /// How a sine or its like is left by itself on one side.
    private static func leaving(_ name: String) -> String { "Take everything else to the other side, then divide by what \(name) is multiplied by." }

    /// A quadratic or the like with its highest power more than 0, which is how it's written to be factorised.
    private static func upright(_ form: PolynomialForm) -> PolynomialForm {
        guard (form.coefficient(form.degree).evaluate() ?? 1) < 0 else { return form }
        return PolynomialForm(Simplify.add((0...form.degree).map { Simplify.multiply([.minusOne, form.coefficient($0), Simplify.power(.symbol(form.variable), .integer($0))]) }), in: form.variable) ?? form
    }

    private static func written(_ form: PolynomialForm) -> Expr { Simplify.add((0...form.degree).map { Simplify.multiply([form.coefficient($0), Simplify.power(.symbol(form.variable), .integer($0))]) }) }

    /// The functions of x in an expression, each with what's inside it and the powers it has.
    private static func functions(in expr: Expr, _ x: String) -> [(function: MathFunction, angle: Expr, isOdd: Bool)] {
        switch expr {
        case .number, .constant, .symbol: return []
        case .add(let parts), .multiply(let parts): return parts.flatMap { functions(in: $0, x) }
        case .power(.function(let function, let inside), let exponent) where function.takesAngle && inside.contains(x):
            return [(function, inside, (exponent.number?.integer ?? 1) % 2 != 0)]
        case .power(let base, let exponent): return functions(in: base, x) + functions(in: exponent, x)
        case .function(let function, let inside): return function.takesAngle && inside.contains(x) ? [(function, inside, true)] : functions(in: inside, x)
        }
    }

    /// Everything written in one function of one angle: 2sin²x + 3cos x = 0 in cos x.
    private static func inOneFunction(_ whole: Expr, _ equation: Equation, _ x: String) -> Plan? {
        let present = functions(in: whole, x)
        guard !present.isEmpty else { return nil }
        // (The smallest angle is the one to work in: cos 2x can be written in sin x, not the other way round.)
        guard let angle = present.map(\.angle).min(by: { abs(linear($0, x)?.slope ?? 99) < abs(linear($1, x)?.slope ?? 99) }), linear(angle, x) != nil else { return nil }
        var order: [MathFunction] = []
        for item in present.filter({ $0.isOdd && $0.angle == angle }) + present.filter({ !$0.isOdd && $0.angle == angle }) where !order.contains(item.function) { order.append(item.function) }
        // (tan rather than cot, where either would do.)
        let turned: Set<MathFunction> = [.sec, .csc, .cot]
        order = order.filter { !turned.contains($0) } + order.filter(turned.contains)
        for target in order {
            var used: [String] = []
            guard let written = rewrite(whole, angle, target, &used) else { continue }
            let together = Engine.hasSymbolicDenominator(written) ? Simplify.numeratorAndDenominator(Simplify.together(written)).0 : written
            guard let form = PolynomialForm(together, in: stand).map(upright), form.degree >= 1, form.degree <= 6, form.coefficients.values.allSatisfy({ $0.symbols.isEmpty }) else { continue }
            // (2 sin²x − √3 sin x = 0 has a factor to take out, which isn't looked for here.)
            if form.degree > 1, form.coefficient(0).isZero, Polynomial(Self.written(form), in: stand) == nil { continue }
            let subject = Expr.function(target, angle)
            var steps: [Step] = []
            if !used.isEmpty {
                steps.append(Step("Write everything in \(Format.text(subject))", "Use \(used.joined(separator: " and ")). Then \(Engine.hasSymbolicDenominator(written) ? "multiply to clear the fractions, and " : "")get everything on one side.", [MathLine(back(Self.written(form), subject), .zero)]))
            }
            // (2 sin x − 1)(sin x + 3) = 0 is in brackets already.
            let factors: [Expr] = if case .multiply(let parts) = equation.left { parts } else { [equation.left] }
            let isProduct = used.isEmpty && equation.right.isZero && equation.left.contains(x) && !{ if case .add = equation.left { true } else { false } }() && factors.allSatisfy { factor in
                var none: [String] = []
                let one: Expr = if case .power(let base, let n) = factor, (n.number?.integer ?? 0) > 0 { base } else { factor }
                return rewrite(one, angle, target, &none).flatMap { PolynomialForm($0, in: stand) }.map { $0.degree <= 1 } ?? false
            }
            guard let (values, working) = polynomial(form, subject, equation, isRewritten: !used.isEmpty, isProduct: isProduct) else { continue }
            steps += working
            let basics = values.compactMap { base(target, angle, $0) }
            if turned.contains(target), !basics.isEmpty {
                // cot x = −1/3 is tan x = −3.
                let plain = basics.contains { $0.function != .cos } || target == .sec ? (target == .sec ? MathFunction.cos : (target == .csc ? .sin : .tan)) : .cos, one = Format.text(.function(plain, angle))
                let nought = target == .cot && basics.contains { $0.function == .cos } ? "\(name(.cos, angle)) is 0 where \(name(.cot, angle)) is." : nil
                steps.append(Step("Turn \(Format.text(subject)) into \(one)", [target == .cot && plain == .cos ? nil : "\(one) is 1 divided by \(Format.text(subject)).", nought].compactMap { $0 }.joined(separator: " "),
                                  basics.map { MathLine(.function($0.function, $0.angle), $0.value) }))
            }
            return Plan(steps: steps, basics: basics)
        }
        return nil
    }

    private static func name(_ function: MathFunction, _ angle: Expr) -> String { Format.text(.function(function, angle)) }

    /// cosec x = 2 is sin x = 1/2.
    private static func base(_ function: MathFunction, _ angle: Expr, _ value: Expr) -> Basic? {
        switch function {
        case .sin, .cos, .tan: return Basic(function: function, angle: angle, value: value)
        case .sec, .csc: return value.isZero ? nil : Basic(function: function == .sec ? .cos : .sin, angle: angle, value: tidied(.one / value))
        // (cot x = 0 is where cos x is 0.)
        case .cot: return value.isZero ? Basic(function: .cos, angle: angle, value: .zero) : Basic(function: .tan, angle: angle, value: tidied(.one / value))
        default: return nil
        }
    }

    private static func back(_ expr: Expr, _ subject: Expr) -> Expr { expr.substituting(stand, with: subject) }

    /// A number with its roots collected and none on the bottom, where it's made of those.
    static func tidied(_ expr: Expr) -> Expr { Surd(expr)?.expr ?? Simplify.run(expr) }

    /// `expr` with each function of `angle` written in `target`, which `§` stands for.
    private static func rewrite(_ expr: Expr, _ angle: Expr, _ target: MathFunction, _ used: inout [String]) -> Expr? {
        let t = Expr.symbol(stand), square = Expr.power(t, .two)
        func note(_ words: String) { if !used.contains(words) { used.append(words) } }
        func name(_ function: MathFunction) -> String { Format.text(.function(function, angle)) }
        func squared(_ function: MathFunction) -> String { Format.text(.power(.function(function, angle), .two)) }
        /// The square of a function in terms of the target.
        func squareOf(_ function: MathFunction) -> Expr? {
            switch (function, target) {
            case (.sin, .cos), (.cos, .sin): note("\(squared(.sin)) + \(squared(.cos)) = 1"); return .one - square
            case (.sec, .tan): note("1 + \(squared(.tan)) = \(squared(.sec))"); return .one + square
            case (.tan, .sec): note("1 + \(squared(.tan)) = \(squared(.sec))"); return square - .one
            case (.csc, .cot): note("1 + \(squared(.cot)) = \(squared(.csc))"); return .one + square
            case (.cot, .csc): note("1 + \(squared(.cot)) = \(squared(.csc))"); return square - .one
            case (.tan, .sin): note("\(name(.tan)) = \(name(.sin))/\(name(.cos))"); note("\(squared(.sin)) + \(squared(.cos)) = 1"); return square / (.one - square)
            case (.tan, .cos): note("\(name(.tan)) = \(name(.sin))/\(name(.cos))"); note("\(squared(.sin)) + \(squared(.cos)) = 1"); return (.one - square) / square
            default: return nil
            }
        }
        /// The function itself, where it's the target or one over it.
        func plain(_ function: MathFunction) -> Expr? {
            if function == target { return t }
            switch (function, target) {
            case (.csc, .sin), (.sin, .csc): note("\(name(.csc)) = 1/\(name(.sin))"); return .power(t, .minusOne)
            case (.sec, .cos), (.cos, .sec): note("\(name(.sec)) = 1/\(name(.cos))"); return .power(t, .minusOne)
            case (.cot, .tan), (.tan, .cot): note("\(name(.cot)) = 1/\(name(.tan))"); return .power(t, .minusOne)
            default: return nil
            }
        }
        let doubled = Simplify.expand(.multiply([.two, angle]))
        // (√3 is a number like any other.)
        if expr.symbols.isEmpty { return expr }
        switch expr {
        case .number, .constant: return expr
        case .symbol: return nil
        case .add(let parts):
            let done = parts.compactMap { rewrite($0, angle, target, &used) }
            return done.count == parts.count ? .add(done) : nil
        case .multiply(let parts):
            let done = parts.compactMap { rewrite($0, angle, target, &used) }
            return done.count == parts.count ? .multiply(done) : nil
        case .power(.function(let function, let argument), let exponent) where Simplify.expand(argument) == Simplify.expand(angle):
            guard let n = exponent.number?.integer, n != 0 else { return nil }
            if let simple = plain(function) { return Simplify.power(simple, exponent) }
            guard n % 2 == 0, let two = squareOf(function) else { return nil }
            return n == 2 ? two : .power(two, .integer(n / 2))
        case .power(let base, let exponent):
            guard exponent.number?.integer != nil, let done = rewrite(base, angle, target, &used) else { return nil }
            return .power(done, exponent)
        case .function(let function, let argument):
            guard function.takesAngle else { return nil }
            if Simplify.expand(argument) == Simplify.expand(angle) { return plain(function) }
            guard function == .cos, Simplify.expand(argument) == doubled else { return nil }
            switch target {
            case .sin: note("\(Format.text(.function(.cos, doubled))) = 1 − 2\(squared(.sin))"); return .one - .two * square
            case .cos: note("\(Format.text(.function(.cos, doubled))) = 2\(squared(.cos)) − 1"); return .two * square - .one
            default: return nil
            }
        }
    }

    /// What a polynomial in one function comes to: 2c² − c − 1 = 0 gives c = 1 and c = −1/2.
    private static func polynomial(_ form: PolynomialForm, _ subject: Expr, _ equation: Equation, isRewritten: Bool, isProduct: Bool = false) -> ([Expr], [Step])? {
        let form = upright(form), name = Format.text(subject)
        let standard = Simplify.add((0...form.degree).map { Simplify.multiply([form.coefficient($0), Simplify.power(.symbol(stand), .integer($0))]) })
        let shown = MathLine(back(standard, subject), .zero)
        var steps: [Step] = []
        func same(_ line: MathLine) -> Bool { line.text == MathLine(equation.left, equation.right).text || line.text == MathLine(Simplify.run(equation.left), tidied(equation.right)).text || (isRewritten && line.text == shown.text) }
        if form.degree == 1 {
            let value = tidied(-form.coefficient(0) / form.coefficient(1))
            let line = MathLine(subject, value)
            // (sin x = cos 30° is by itself already: it's the other side that wants working out.)
            let isAlone = !isRewritten && Simplify.run(equation.left) == Simplify.run(subject) && !equation.right.contains(subject.symbols.first ?? "") && abs((equation.right.evaluate() ?? .nan) - (value.evaluate() ?? 0)) < 1e-12
            if isAlone, equation.right.containsTrig, !value.containsTrig { steps.append(Step("Work out \(Format.text(equation.right))", "", [line]).hinted(nil, TrigValues.recalling(TrigValues.functions(in: equation.right)))) }
            else if !isAlone, !same(line) { steps.append(Step("Get \(name) on its own", leaving(name), [line])) }
            return ([value], steps)
        }
        if form.coefficients.count == 2, let lowest = form.coefficients.keys.min(), lowest == 0 {
            // Only the one power: 4cos²x = 3.
            let value = tidied(-form.coefficient(0) / form.coefficient(form.degree))
            guard let size = value.evaluate() else { return nil }
            let power = Expr.power(subject, .integer(form.degree)), line = MathLine(power, value)
            if !same(line) { steps.append(Step("Get \(Format.text(power)) on its own", leaving(Format.text(power)), [line])) }
            if form.degree % 2 == 0, size < 0 {
                return ([], steps + [Step("No solutions", "A square is never less than 0.", [])])
            }
            let root = tidied(Simplify.power(value, .fraction(1, form.degree)))
            let both = form.degree % 2 == 0 && size > 0 ? [root, tidied(-root)] : [root]
            steps.append(Step(form.degree == 2 ? "Take the square root of both sides" : "Take the root of both sides",
                              both.count == 2 ? "The root can be positive or negative, so there are two equations to solve." : "", both.map { MathLine(subject, $0) }))
            return (both, steps)
        }
        var values: [Expr] = []
        guard let exact = Polynomial(standard, in: stand) else {
            guard form.degree == 2 else { return nil }
            // (Decimals or roots among the numbers: the formula.)
            let a = form.coefficient(2), b = form.coefficient(1), c = form.coefficient(0)
            let under = tidied(.power(b, .two) - .multiply([.integer(4), a, c]))
            guard let size = under.evaluate() else { return nil }
            if !same(shown) { steps.append(Step("Treat it as a quadratic in \(name)", "Get everything on one side.", [shown])) }
            if size < -1e-12 { return ([], steps + [Step("No solutions", "b² − 4ac is less than 0, so nothing works.", [MathLine(.symbol("b² − 4ac"), under)])]) }
            guard let bottom = a.evaluate(), let middle = b.evaluate() else { return nil }
            let root = max(0, size).squareRoot()
            // (Exact where it comes out exactly: 2 sin²x − √3 sin x = 0.)
            values = [root, -root].map { (-middle + $0) / (2 * bottom) }.map(recognised)
            if size.magnitude <= 1e-12 { values = [values[0]] }
            steps.append(Step("Use the quadratic formula", "\(name) = (−b ± √(b² − 4ac)) / 2a, with a, b and c from the quadratic.", values.map { MathLine(subject, $0) }))
            return (values, steps)
        }
        if !same(shown), !isProduct { steps.append(Step(form.degree == 2 ? "Treat it as a quadratic in \(name)" : "Get everything on one side", form.degree == 2 ? "Get everything on one side." : "Leave zero on the other, so that it can be factorised.", [shown])) }
        let rational = exact.rationalRoots
        var rest = exact
        var factors: [Expr] = []
        for root in rational {
            let factor = Polynomial([root.negated, Rational(1)].map { ($0 * Rational(root.denominator)) ?? $0 }, variable: stand)
            var times = 0
            while let (quotient, left) = rest.divided(by: factor), left.isZero { rest = quotient; times += 1; if rest.degree < 1 { break } }
            if times > 0 { factors.append(times == 1 ? factor.expr : .power(factor.expr, .integer(times))) }
        }
        values = rational.map { .number(.exact($0)) }
        if !factors.isEmpty {
            var pieces = factors
            if rest.degree >= 1 { pieces.append(rest.expr) } else if rest.leading != Rational(1) { pieces.insert(.number(.exact(rest.leading)), at: 0) }
            if pieces.count > 1 || rest.degree < 1, !isProduct || rest.degree >= 1 { steps.append(Step("Factorise", "As you would with a single letter in place of \(name).", [MathLine(back(.multiply(pieces), subject), .zero)]).hinted(nil, splitting(exact, name))) }
        }
        if rest.degree == 2 {
            let a = rest.coefficient(2), b = rest.coefficient(1), c = rest.coefficient(0)
            guard let bb = b * b, let ac = a * c, let four = ac * Rational(4), let under = bb - four else { return nil }
            if under.numerator < 0 {
                steps.append(Step("b² − 4ac is less than 0", factors.isEmpty ? "So there are no solutions." : "So \(Format.text(back(rest.expr, subject))) = 0 has no solutions.", []).hinted(factors.isEmpty ? "Work out b² − 4ac" : "Look at the bracket with the square in it", factors.isEmpty ? "A quadratic only has solutions if it isn't negative." : "Work out b² − 4ac for it. If that's negative, this bracket gives no solutions."))
            } else {
                let root = Expr.power(.number(.exact(under)), .half), bottom = Expr.multiply([.two, .number(.exact(a))])
                let more = (under.isZero ? [Expr.zero] : [root, -root]).map { tidied((.number(.exact(b.negated)) + $0) / bottom) }
                steps.append(Step("Use the quadratic formula", "\(name) = (−b ± √(b² − 4ac)) / 2a, with a, b and c from the quadratic.", more.map { MathLine(subject, $0) }))
                values += more
            }
        } else if rest.degree > 2 {
            values += rest.realRoots.map { .number(.real($0)) }
        } else if rest.degree == 1 {
            return nil
        }
        if !factors.isEmpty {
            let isAlone = factors.count == 1 && rest.degree < 1
            steps.append(isAlone ? Step(values[0].isZero ? "Take the root of both sides" : "Set the bracket equal to zero", "If a power of something is zero, the thing itself is zero." + (values[0].isZero ? "" : " Then get \(name) on its own."), values.map { MathLine(subject, $0) })
                         : Step("Set each factor equal to zero", "If things multiply to make zero, one of them must be zero. Then get \(name) on its own in each.", values.map { MathLine(subject, $0) }))
        }
        return (values, steps)
    }

    /// How 6s² − s − 2 is factorised, for whoever's doing it.
    private static func splitting(_ quadratic: Polynomial, _ name: String) -> String {
        guard quadratic.degree == 2, quadratic.coefficient(2).isInteger, quadratic.coefficient(1).isInteger, quadratic.coefficient(0).isInteger else { return "Do it as you would with a single letter in place of \(name)." }
        if quadratic.coefficient(0).isZero { return "\(name) is in both terms, so take it outside a bracket." }
        guard let product = quadratic.coefficient(2) * quadratic.coefficient(0) else { return "Do it as you would with a single letter in place of \(name)." }
        return "Think of \(name) as one letter. Find two numbers that multiply to \(Format.text(.number(.exact(product)))) and add to \(Format.text(.number(.exact(quadratic.coefficient(1)))))."
    }

    /// A decimal that is really a fraction or a root: 0.8660254… is √3/2.
    static func recognised(_ value: Double) -> Expr {
        guard value.isFinite, abs(value) < 1e6 else { return .number(.real(value)) }
        for bottom in 1...24 {
            let top = (value * Double(bottom)).rounded()
            if abs(value - top / Double(bottom)) < 1e-12 * max(1, abs(value)) { return .fraction(Int(top), bottom) }
        }
        let square = value * value
        for bottom in 1...48 {
            let top = (square * Double(bottom)).rounded()
            if top > 0, top < 5000, abs(square - top / Double(bottom)) < 1e-12 * max(1, square), let under = Rational.make(Int(top), bottom), let root = Surd.root(of: under) {
                return value < 0 ? tidied(-root.expr) : root.expr
            }
        }
        return .number(.real(value))
    }

    // MARK: In sine and cosine

    /// A sum of terms in s and c, the sine and cosine of one angle: keyed by the power of each.
    private struct Mixture {
        var terms: [[Int]: Expr] = [:]

        init(_ value: Expr) { if !value.isZero { terms[[0, 0]] = value } }
        init(sine: Int, cosine: Int, _ value: Expr = .one) { terms[[sine, cosine]] = value }

        func adding(_ other: Mixture) -> Mixture {
            var result = self
            for (key, value) in other.terms {
                let sum = TrigEquations.tidied((result.terms[key] ?? .zero) + value)
                result.terms[key] = abs(sum.evaluate() ?? 1) < 1e-13 ? nil : sum
            }
            return result
        }

        func multiplied(by other: Mixture) -> Mixture {
            var result = Mixture(.zero)
            for (a, x) in terms { for (b, y) in other.terms { result = result.adding(Mixture(sine: a[0] + b[0], cosine: a[1] + b[1], TrigEquations.tidied(x * y))) } }
            return result
        }

        func power(_ n: Int) -> Mixture { (0..<n).reduce(Mixture(.one)) { result, _ in result.multiplied(by: self) } }

        /// The same with every sin² written as 1 − cos² (or the other way round).
        func reduced(sine: Bool) -> Mixture {
            let place = sine ? 0 : 1
            var result = self
            while let (key, value) = result.terms.first(where: { $0.key[place] >= 2 }) {
                result.terms[key] = nil
                var lower = key
                lower[place] -= 2
                var other = lower
                other[1 - place] += 2
                var one = Mixture(.zero), two = Mixture(.zero)
                one.terms[lower] = value
                two.terms[other] = TrigEquations.tidied(-value)
                result = result.adding(one).adding(two)
            }
            return result
        }

        func expr(_ s: Expr, _ c: Expr) -> Expr {
            Simplify.add(terms.sorted { $0.key[0] + $0.key[1] != $1.key[0] + $1.key[1] ? $0.key[0] + $0.key[1] > $1.key[0] + $1.key[1] : $0.key[0] > $1.key[0] }.map {
                Simplify.multiply([$0.value, Simplify.power(s, .integer($0.key[0])), Simplify.power(c, .integer($0.key[1]))])
            })
        }
    }

    /// `whole` as a sum in the sine and cosine of one angle, over another, and the rules that took.
    private static func mixture(of whole: Expr, _ x: String, base: Expr? = nil) -> (top: Mixture, bottom: Mixture, angle: Expr, used: [String])? {
        // The angle they're all whole multiples of, give or take a number: x for sin 2x and cos(x + 30°).
        let present = functions(in: whole, x)
        guard present.count >= 1 else { return nil }
        let lines = present.compactMap { linear($0.angle, x) }
        guard lines.count == present.count else { return nil }
        var angle: Expr
        if let base { angle = base } else if Set(present.map { Simplify.expand($0.angle) }).count == 1 {
            angle = Simplify.expand(present[0].angle)
        } else {
            var divisor = Rational(0)
            for item in present {
                guard let slope = PolynomialForm(item.angle, in: x)?.coefficient(1).number?.rational else { return nil }
                divisor = shared(divisor, slope)
            }
            angle = Simplify.multiply([.number(.exact(divisor)), .symbol(x)])
        }
        guard let (slope, start) = linear(angle, x) else { return nil }
        let s = Expr.function(.sin, angle), c = Expr.function(.cos, angle)
        var used: [String] = []
        func note(_ words: String) { if !used.contains(words) { used.append(words) } }

        func sineAndCosine(_ inside: Expr, _ function: MathFunction) -> (Mixture, Mixture)? {
            guard let (own, begin) = linear(inside, x) else { return nil }
            let times = own / slope
            guard abs(times - times.rounded()) < 1e-9, abs(times) >= 1, abs(times) < 7 else { return nil }
            var sine = Mixture(sine: 1, cosine: 0), cosine = Mixture(sine: 0, cosine: 1)
            let one = (sine, cosine)
            for _ in 1..<max(1, Int(abs(times).rounded())) {
                (sine, cosine) = (sine.multiplied(by: one.1).adding(cosine.multiplied(by: one.0)),
                                  cosine.multiplied(by: one.1).adding(sine.multiplied(by: one.0).multiplied(by: Mixture(.minusOne))))
            }
            if times < 0 { sine = sine.multiplied(by: Mixture(.minusOne)) }
            // sin(x + 60°) = sin x cos 60° + cos x sin 60°
            let extra = begin - start * times
            if abs(extra) > 1e-12 {
                let (sign, other) = extra < 0 ? ("−", "+") : ("+", "−")
                if ![.cos, .sec].contains(function) { note("sin(A \(sign) B) = sin A cos B \(sign) cos A sin B") }
                if ![.sin, .csc].contains(function) { note("cos(A \(sign) B) = cos A cos B \(other) sin A sin B") }
                let more = Self.angle(extra)
                let ss = Mixture(tidied(Simplify.apply(.sin, more))), cc = Mixture(tidied(Simplify.apply(.cos, more)))
                (sine, cosine) = (sine.multiplied(by: cc).adding(cosine.multiplied(by: ss)), cosine.multiplied(by: cc).adding(sine.multiplied(by: ss).multiplied(by: Mixture(.minusOne))))
            }
            if abs(times) == 2 {
                if ![.cos, .sec].contains(function) { note("sin 2A = 2 sin A cos A") }
                if ![.sin, .csc].contains(function) { note("cos 2A = cos²A − sin²A") }
            } else if abs(times) > 2 { note("the rules for sin(A + B) and cos(A + B), one \(Format.text(angle)) at a time") }
            return (sine, cosine)
        }
        /// Top and bottom.
        func mixed(_ expr: Expr) -> (Mixture, Mixture)? {
            if !expr.contains(x) { return (Mixture(expr), Mixture(.one)) }
            switch expr {
            case .add(let parts):
                var total: (Mixture, Mixture) = (Mixture(.zero), Mixture(.one))
                for part in parts {
                    guard let (top, bottom) = mixed(part) else { return nil }
                    if bottom.terms == total.1.terms { total.0 = total.0.adding(top); continue }
                    total = (total.0.multiplied(by: bottom).adding(top.multiplied(by: total.1)), total.1.multiplied(by: bottom))
                }
                return total
            case .multiply(let parts):
                var total: (Mixture, Mixture) = (Mixture(.one), Mixture(.one))
                for part in parts {
                    guard let (top, bottom) = mixed(part) else { return nil }
                    total = (total.0.multiplied(by: top), total.1.multiplied(by: bottom))
                }
                return total
            case .power(let base, let exponent):
                guard let n = exponent.number?.integer, abs(n) <= 6, let (top, bottom) = mixed(base) else { return nil }
                return n > 0 ? (top.power(n), bottom.power(n)) : (bottom.power(-n), top.power(-n))
            case .function(let function, let inside):
                guard function.takesAngle, let (sine, cosine) = sineAndCosine(inside, function) else { return nil }
                let one = Mixture(.one)
                func name(_ function: MathFunction) -> String { Format.text(.function(function, inside)) }
                switch function {
                case .sin: return (sine, one)
                case .cos: return (cosine, one)
                case .tan: note("\(name(.tan)) = \(name(.sin))/\(name(.cos))"); return (sine, cosine)
                case .cot: note("\(name(.cot)) = \(name(.cos))/\(name(.sin))"); return (cosine, sine)
                case .sec: note("\(name(.sec)) = 1/\(name(.cos))"); return (one, cosine)
                case .csc: note("\(name(.csc)) = 1/\(name(.sin))"); return (one, sine)
                default: return nil
                }
            default: return nil
            }
        }
        guard let (top, bottom) = mixed(whole) else { return nil }
        return (top, bottom, angle, used)
    }

    /// An expression written with only the sine and cosine of one angle.
    static func inSineAndCosine(_ expr: Expr, _ x: String, base: Expr? = nil) -> (Expr, [String])? {
        guard let (top, bottom, angle, used) = mixture(of: Simplify.run(expr), x, base: base) else { return nil }
        let s = Expr.function(.sin, angle), c = Expr.function(.cos, angle)
        return (bottom.terms == Mixture(.one).terms ? top.expr(s, c) : top.expr(s, c) / bottom.expr(s, c), used)
    }

    /// Everything written in the sine and cosine of one angle, over a common denominator.
    private static func inSineAndCosine(_ whole: Expr, _ equation: Equation, _ x: String) -> Plan? {
        guard var (top, bottom, angle, used) = mixture(of: whole, x), !top.terms.isEmpty, top.terms.count <= 14 else { return nil }
        let s = Expr.function(.sin, angle), c = Expr.function(.cos, angle)
        // (What's on both the top and the bottom goes, a cos x left over from adding fractions.)
        for place in [0, 1] {
            while !bottom.terms.isEmpty, top.terms.keys.allSatisfy({ $0[place] > 0 }), bottom.terms.keys.allSatisfy({ $0[place] > 0 }) {
                func lowered(_ mixture: Mixture) -> Mixture {
                    var result = Mixture(.zero)
                    for (key, value) in mixture.terms { var key = key; key[place] -= 1; result.terms[key] = value }
                    return result
                }
                (top, bottom) = (lowered(top), lowered(bottom))
            }
        }
        var steps: [Step] = []
        let sum = MathLine(top.expr(s, c), .zero)
        if !used.isEmpty {
            steps.append(Step("Write everything in \(Format.text(s)) and \(Format.text(c))", "Use \(TrigValues.listed(used))." + (bottom.terms == Mixture(.one).terms ? " Then get everything on one side." : " Then multiply to clear the fractions, and get everything on one side."), [sum]))
        }
        guard let (more, basics) = zeros(of: top, s, c, angle, x, isShown: !used.isEmpty) else { return nil }
        return Plan(steps: steps + more, basics: basics)
    }

    /// The largest fraction that goes into both a whole number of times.
    private static func shared(_ a: Rational, _ b: Rational) -> Rational {
        if a.isZero { return b.numerator < 0 ? b.negated : b }
        let bottom = Rational.lcm(a.denominator, b.denominator) ?? 1
        let top = Rational.gcd(abs(a.numerator) * (bottom / a.denominator), abs(b.numerator) * (bottom / b.denominator))
        return Rational.make(top, bottom) ?? a
    }

    /// What makes a sum of sines and cosines come to nought.
    private static func zeros(of sum: Mixture, _ s: Expr, _ c: Expr, _ angle: Expr, _ x: String, isShown: Bool) -> ([Step], [Basic])? {
        var sum = sum
        var steps: [Step] = [], basics: [Basic] = []
        // Something in every term: sin x(2cos x − 1) = 0.
        var common: [Expr] = []
        for (place, function) in [(0, s), (1, c)] {
            let lowest = sum.terms.keys.map { $0[place] }.min() ?? 0
            guard lowest > 0 else { continue }
            common.append(Simplify.power(function, .integer(lowest)))
            basics.append(Basic(function: place == 0 ? .sin : .cos, angle: angle, value: .zero))
            var rest = Mixture(.zero)
            for (key, value) in sum.terms { var key = key; key[place] -= lowest; rest.terms[key] = value }
            sum = rest
        }
        if !common.isEmpty {
            let left = sum.expr(s, c)
            steps.append(Step("Take out the common factor", "\(common.map(Format.text).joined(separator: " and ")) \(common.count == 1 ? "is" : "are") in every term. Don't divide by \(common.count == 1 ? "it" : "them"), or you'd lose solutions.", [MathLine(.multiply(common + (left.symbols.isEmpty ? [] : [left])), .zero)]))
            steps.append(Step("Set each factor equal to zero", "If things multiply to make zero, one of them must be zero.",
                              (common.map { factor in if case .power(let base, _) = factor { base } else { factor } } + (left.symbols.isEmpty ? [] : [left])).map { MathLine($0, .zero) }))
            if left.symbols.isEmpty { return (steps, basics) }
        }
        /// In one of them alone.
        func alone(_ mixture: Mixture, _ place: Int) -> [Basic]? {
            guard mixture.terms.keys.allSatisfy({ $0[1 - place] == 0 }) else { return nil }
            let subject = place == 0 ? s : c
            let poly = Expr.add(mixture.terms.map { .multiply([$0.value, .power(.symbol(stand), .integer($0.key[place]))]) })
            guard let form = PolynomialForm(poly, in: stand), form.degree >= 1 else { return nil }
            let isNew = mixture.expr(s, c) != sum.expr(s, c)
            let line = MathLine((isNew && (form.coefficient(form.degree).evaluate() ?? 1) < 0 ? mixture.multiplied(by: Mixture(.minusOne)) : mixture).expr(s, c), .zero)
            let square = Format.text(.power(subject, .two)), other = Format.text(.power(place == 0 ? c : s, .two))
            if isNew { steps.append(Step("Write it all in \(Format.text(subject))", "\(other) + \(square) = 1, so put 1 − \(square) in place of \(other).", [line])) }
            guard let (values, working) = polynomial(form, subject, Equation(left: line.parts[0], right: .zero), isRewritten: true) else { return nil }
            steps += working
            return values.map { Basic(function: place == 0 ? .sin : .cos, angle: angle, value: $0) }
        }
        let inCosine = sum.reduced(sine: true), inSine = sum.reduced(sine: false)
        if let more = alone(inCosine, 1) ?? alone(inSine, 0) { return (steps, basics + more) }
        // One lot of sine and one of cosine: a sin x + b cos x = 0, or = k.
        func first(_ mixture: Mixture) -> (a: Expr, b: Expr, k: Expr)? {
            guard mixture.terms.keys.allSatisfy({ $0[0] + $0[1] <= 1 }), let a = mixture.terms[[1, 0]], let b = mixture.terms[[0, 1]] else { return nil }
            return (a, b, tidied(-(mixture.terms[[0, 0]] ?? .zero)))
        }
        if let (a, b, k) = first(sum) ?? first(inCosine) {
            if k.isZero {
                let value = tidied(-b / a)
                steps.append(Step("Divide both sides by \(Format.text(c))", "\(Format.text(s)) ÷ \(Format.text(c)) is \(Format.text(.function(.tan, angle))). Then get that on its own.", [MathLine(.function(.tan, angle), value)]))
                return (steps, basics + [Basic(function: .tan, angle: angle, value: value)])
            }
            guard let first = a.evaluate(), let second = b.evaluate() else { return nil }
            // R sin(x ± α) or R cos(x + α), whichever has R more than 0 and α acute. (Both of them negative: the signs all changed first.)
            let isTurned = first < 0 && second < 0
            let (a, b, k) = isTurned ? (tidied(-a), tidied(-b), tidied(-k)) : (a, b, k), (av, bv) = isTurned ? (-first, -second) : (first, second)
            let isCosine = av < 0, isMinus = bv < 0, function: MathFunction = isCosine ? .cos : .sin
            let (across, up) = isCosine ? (b, tidied(-a)) : (a, isMinus ? tidied(-b) : b)
            let size = tidied(Simplify.power(tidied(.power(a, .two) + .power(b, .two)), .half)), degrees = MathSettings.angles == .degrees
            let shift = Self.angle((isCosine ? atan2(-av, bv) : atan2(abs(bv), av)) * (degrees ? 180 / .pi : 1))
            let inside = Simplify.expand(isMinus ? angle - shift : angle + shift), value = tidied(k / size)
            let both = Simplify.add([Simplify.multiply([a, s]), Simplify.multiply([b, c])]), wave = Format.text(.function(function, inside))
            let α = x == "α" ? "β" : "α", R = Expr.symbol("R"), sine = Format.text(s), cosine = Format.text(c), form = "R \(function.rawValue)(\(Format.text(angle)) \(isMinus ? "−" : "+") \(α))"
            let opened = isCosine ? "R \(cosine) cos \(α) − R \(sine) sin \(α)" : "R \(sine) cos \(α) \(isMinus ? "−" : "+") R \(cosine) sin \(α)"
            steps.append(Step("Write it as \(form)", "\(form) is \(opened). Match that with \(Format.text(both)).", [MathLine(.symbol("R cos \(α)"), across), MathLine(.symbol("R sin \(α)"), up)]))
            steps.append(Step("Find R", "Square them both and add: cos²\(α) + sin²\(α) = 1.", [MathLine(R, .power(.add([.power(across, .two), .power(up, .two)]), .half), size)]))
            steps.append(Step("Find \(α)", "Divide one by the other: tan \(α) is sin \(α) over cos \(α).", [MathLine(.symbol("tan \(α)"), tidied(up / across)), MathLine(.symbol(α), shift, suffix: degrees ? "°" : nil)]))
            steps.append(Step("Get \(wave) on its own", "Put the single wave in place of \(Format.text(both)), then divide both sides by R.", [MathLine(.function(function, inside), value)]))
            return (steps, basics + [Basic(function: function, angle: inside, value: value)])
        }
        // 4 sin x cos x = 1 is 2 sin 2x = 1.
        if Set(sum.terms.keys) == [[1, 1], [0, 0]], let product = sum.terms[[1, 1]], let number = sum.terms[[0, 0]] {
            let twice = Simplify.expand(.multiply([.two, angle])), half = tidied(product / .two), value = tidied(-number / half), sine = Expr.function(.sin, twice)
            steps.append(Step("Use the double angle rule", "\(Format.text(sine)) = 2 \(Format.text(s)) \(Format.text(c)).", [MathLine(Simplify.multiply([half, sine]), tidied(-number))]))
            if !half.isOne { steps.append(Step("Get \(Format.text(sine)) on its own", leaving(Format.text(sine)), [MathLine(sine, value)])) }
            return (steps, basics + [Basic(function: .sin, angle: twice, value: value)])
        }
        // Every term the same size once 1 is written as sin² + cos²: a sin²x + b sin x cos x + d cos²x = 0, in tan x.
        if sum.terms.keys.allSatisfy({ [0, 2].contains($0[0] + $0[1]) }) {
            var even = sum
            if let number = even.terms.removeValue(forKey: [0, 0]) { even = even.adding(Mixture(sine: 2, cosine: 0, number)).adding(Mixture(sine: 0, cosine: 2, number)) }
            let subject = Expr.function(.tan, angle)
            let poly = Expr.add(even.terms.map { .multiply([$0.value, .power(.symbol(stand), .integer($0.key[0]))]) })
            if even.terms[[2, 0]] != nil, let form = PolynomialForm(poly, in: stand).map(upright), form.degree == 2 {
                steps.append(Step("Divide every term by \(Format.text(.power(c, .two)))", "sin² ÷ cos² is tan², and sin ÷ cos is tan." + (sum.terms[[0, 0]] == nil ? "" : " Write the number by itself as that many sin² + cos² first."),
                                  [MathLine(back(written(form), subject), .zero)]))
                guard let (values, working) = polynomial(form, subject, Equation(left: back(written(form), subject), right: .zero), isRewritten: true) else { return nil }
                steps += working
                return (steps, basics + values.map { Basic(function: .tan, angle: angle, value: $0) })
            }
        }
        // Two brackets: 2 sin x cos x − sin x − 2cos x + 1 = 0 is (2cos x − 1)(sin x − 1) = 0.
        for (mixture, place) in [(inCosine, 0), (inSine, 1)] {
            let with = mixture.terms.filter { $0.key[place] == 1 }, without = mixture.terms.filter { $0.key[place] == 0 }
            guard with.count == without.count, with.count + without.count == mixture.terms.count, let some = with.first else { continue }
            var plain = some.key
            plain[place] = 0
            guard let other = without[plain] else { continue }
            let scale = tidied(other / some.value)
            guard with.allSatisfy({ key, value in
                var key = key
                key[place] = 0
                guard let match = without[key]?.evaluate(), let a = value.evaluate(), let k = scale.evaluate() else { return false }
                return abs(match - a * k) < 1e-10
            }) else { continue }
            var inner = Mixture(.zero)
            for (key, value) in with { var key = key; key[place] = 0; inner.terms[key] = value }
            let lone = place == 0 ? s : c, bracket = Simplify.add([lone, scale])
            steps.append(Step("Factorise", "Take the terms in pairs. Each pair has the same bracket in it, so that comes outside.", [MathLine(.multiply([inner.expr(s, c), bracket]), .zero)]))
            guard let more = alone(inner, 1 - place) else { return nil }
            let value = tidied(-scale)
            steps.append(Step("The other bracket", "", [MathLine(lone, value)]).hinted("Now the other bracket", "Set it equal to zero and get \(Format.text(lone)) on its own."))
            return (steps, basics + more + [Basic(function: place == 0 ? .sin : .cos, angle: angle, value: value)])
        }
        return nil
    }
}
