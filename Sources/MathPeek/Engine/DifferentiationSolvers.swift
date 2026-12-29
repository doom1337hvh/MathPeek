import Foundation

/// The questions about one curve: its derivative, its gradient at a point, tangents and normals,
/// where it's level, and where it goes up.
extension Differentiation {
    // MARK: dy/dx

    static let derivativeSymbol = Expr.symbol("dy/dx")

    /// The derivative of a curve however it's given, with the working. For an equation in x and y
    /// it has both letters in it; for a parameter, that letter.
    /// dy/dx and d²y/dx², for a question that asks for them along the way.
    private static func slopes(_ c: Curve) -> (of: String, name: String, first: Expr, secondName: String, second: Expr?)? {
        guard let (_, slope) = derived(c) else { return nil }
        let second: Expr? = c.body == nil ? nil : Calculus.differentiated(Simplify.run(slope), c.x)
        return (c.y, c.name(order: 1), slope, c.name(order: 2), second)
    }

    static func derived(_ c: Curve) -> (steps: [Step], slope: Expr)? {
        switch c.shape {
        case .slope(let expr): return ([], expr)
        case .explicit(let body):
            let (steps, slope) = Calculus.working(body, c.x, named: c.derivativeName, keepsProducts: c.isRuleNamed)
            return (c.steps + (Calculus.isReached(c.steps, c.derivativeName, slope) ? [] : steps), slope)
        case .parametric(let across, let up, let t):
            let dx = Calculus.differentiated(Simplify.run(across), t), dy = Calculus.differentiated(Simplify.run(up), t)
            guard !dx.isZero else { return nil }
            let slope = quotient(dy, dx)
            return ([Step("Differentiate x and y", "Do each one with respect to \(t). " + Calculus.words([across, up], t), [MathLine(.symbol("dx/d\(t)"), dx), MathLine(.symbol("dy/d\(t)"), dy)]),
                     Step("Divide one by the other", "dy/dx = dy/d\(t) ÷ dx/d\(t).", [MathLine(derivativeSymbol, .multiply([dy, .power(dx, .minusOne)]), slope)])], slope)
        case .implicit(let left, let right):
            let (l, r) = (Simplify.expand(left), Simplify.expand(right))
            func parts(_ e: Expr) -> (Expr, Expr) { (Calculus.tidy(Calculus.derivative(e, "x")), Calculus.tidy(Calculus.derivative(e, "y"))) }
            let (lx, ly) = parts(l), (rx, ry) = parts(r)
            func side(_ a: Expr, _ b: Expr) -> Expr {
                let turned: Expr? = if b.isZero { nil } else if b.isOne { derivativeSymbol } else if case .multiply(let factors) = b { .multiply(factors + [derivativeSymbol]) } else { .multiply([b, derivativeSymbol]) }
                if a.isZero { return turned ?? .zero }
                return turned.map { .add([a, $0]) } ?? a
            }
            let bottom = Simplify.expand(ly - ry), top = Simplify.expand(rx - lx)
            guard !bottom.isZero else { return nil }
            let slope = quotient(top, bottom)
            func terms(_ e: Expr) -> [Expr] { if case .add(let parts) = e { parts } else { [e] } }
            let areMixed = (terms(l) + terms(r)).contains { $0.contains("x") && $0.contains("y") }
            return ([Step("Differentiate every term with respect to x", "A term in y is differentiated with respect to y, then multiplied by dy/dx." + (areMixed ? " A term with x and y in it uses the product rule." : ""), [MathLine(side(lx, ly), side(rx, ry))]),
                     Step("Collect the terms in dy/dx", "Get them all on one side and everything else on the other, then take dy/dx out as a factor.", [MathLine(.multiply([bottom, derivativeSymbol]), top)]),
                     Step("Divide to get dy/dx on its own", "Divide both sides by whatever multiplies dy/dx.", [MathLine(derivativeSymbol, slope)])], slope)
        }
    }

    /// One over the other as a single fraction, with what's common to both cancelled and no minus
    /// sign in front of the bottom.
    static func quotient(_ top: Expr, _ bottom: Expr) -> Expr {
        let plain = Simplify.run(top / bottom)
        var (a, b) = (Simplify.expand(top), Simplify.expand(bottom))
        guard b.number == nil else { return Solver.tidiest([plain, Simplify.expand(plain)]) }
        func terms(_ e: Expr) -> [Expr] { if case .add(let parts) = e { parts } else { [e] } }
        // The whole numbers every term can be divided by.
        let numbers = (terms(a) + terms(b)).map { ($0.number ?? Simplify.splitCoefficient($0).0).rational }
        if numbers.allSatisfy({ $0 != nil }) {
            var up = 0, down = 1
            for value in numbers.compactMap({ $0 }) where !value.isZero { up = gcd(up, abs(value.numerator)); down = Rational.lcm(down, value.denominator) ?? down }
            var scale = Rational.make(down, max(up, 1)) ?? Rational(1)
            if (Simplify.splitCoefficient(terms(b)[0]).0.double) < 0 { scale = Rational(0) - scale ?? scale }
            a = Simplify.expand(.number(.exact(scale)) * a)
            b = Simplify.expand(.number(.exact(scale)) * b)
        }
        // A letter in every term of both, x²y over xy.
        let cancelled = Simplify.cancel(a, b)
        return Solver.tidiest([Simplify.run(a / b), cancelled, plain])
    }

    static func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }

    /// The letters that make one expression the same as another, where it has them to the first
    /// power: a and b in (ax + b)/(x + 1)². Found with numbers put in, and then tried.
    static func fitting(_ shape: Expr, to whole: Expr, _ letters: [String]) -> [String: Expr]? {
        guard letters.count <= 4, let x = whole.symbols.first ?? shape.symbols.subtracting(letters).first, whole.symbols.union(shape.symbols).subtracting(letters) == [x] else { return nil }
        let none = Dictionary(uniqueKeysWithValues: letters.map { ($0, 0.0) })
        var rows: [[Double]] = []
        for k in 0..<40 where rows.count < letters.count {
            let at = 0.37 + 0.61 * Double(k)
            var values = none
            values[x] = at
            guard let target = whole.evaluate([x: at]), let start = shape.evaluate(values) else { continue }
            var row: [Double] = [], isLine = true
            for letter in letters {
                values = none; values[x] = at; values[letter] = 1
                guard let one = shape.evaluate(values) else { isLine = false; break }
                values[letter] = 2
                guard let two = shape.evaluate(values), abs(two - start - 2 * (one - start)) < 1e-7 * max(1, abs(two)) else { return nil }
                row.append(one - start)
            }
            if isLine { rows.append(row + [target - start]) }
        }
        guard rows.count == letters.count else { return nil }
        for i in letters.indices {
            guard let pivot = rows.indices.dropFirst(i).max(by: { abs(rows[$0][i]) < abs(rows[$1][i]) }), abs(rows[pivot][i]) > 1e-9 else { return nil }
            rows.swapAt(i, pivot)
            for j in rows.indices where j != i { let times = rows[j][i] / rows[i][i]; for k in rows[j].indices { rows[j][k] -= times * rows[i][k] } }
        }
        var found: [String: Expr] = [:]
        for (i, letter) in letters.enumerated() {
            let value = rows[i][letters.count] / rows[i][i]
            guard let bottom = (1...60).first(where: { abs(value * Double($0) - (value * Double($0)).rounded()) < 1e-6 }), abs(value) < 1e6 else { return nil }
            found[letter] = .fraction(Int((value * Double(bottom)).rounded()), bottom)
        }
        return isSame(letters.reduce(shape) { $0.substituting($1, with: found[$1]!) }, whole) ? found : nil
    }

    /// The one set of letters that makes an expression in x and y nought everywhere, when it has
    /// them to the first power.
    static func fitting(both expr: Expr, _ letters: [String], _ names: [String]) -> [String: Expr]? {
        let none = Dictionary(uniqueKeysWithValues: letters.map { ($0, 0.0) })
        var rows: [[Double]] = []
        for (a, b) in [(0.3, 1.7), (1.1, -0.6), (-2.3, 0.9), (3.7, 2.2), (0.9, 4.1)] {
            var values = none
            values[names[0]] = a; values[names[1]] = b
            guard let start = expr.evaluate(values) else { return nil }
            var row: [Double] = []
            for letter in letters {
                values[letter] = 1
                guard let one = expr.evaluate(values) else { return nil }
                values[letter] = 2
                guard let two = expr.evaluate(values), abs(two - start - 2 * (one - start)) < 1e-7 * max(1, abs(two)) else { return nil }
                values[letter] = 0
                row.append(one - start)
            }
            rows.append(row + [-start])
        }
        for i in letters.indices {
            guard let pivot = rows.indices.dropFirst(i).max(by: { abs(rows[$0][i]) < abs(rows[$1][i]) }), abs(rows[pivot][i]) > 1e-9 else { return nil }
            rows.swapAt(i, pivot)
            for j in rows.indices where j != i { let times = rows[j][i] / rows[i][i]; for k in rows[j].indices { rows[j][k] -= times * rows[i][k] } }
        }
        guard rows.dropFirst(letters.count).allSatisfy({ abs($0[letters.count]) < 1e-7 }) else { return nil }
        var found: [String: Expr] = [:]
        for (i, letter) in letters.enumerated() {
            let value = rows[i][letters.count] / rows[i][i]
            guard let bottom = (1...60).first(where: { abs(value * Double($0) - (value * Double($0)).rounded()) < 1e-6 }), abs(value) < 1e6 else { return nil }
            found[letter] = .fraction(Int((value * Double(bottom)).rounded()), bottom)
        }
        return found
    }

    /// Two expressions that are the same whatever their letters are, tried with numbers.
    static func isSame(_ a: Expr, _ b: Expr) -> Bool {
        let letters = a.symbols.union(b.symbols).sorted()
        var tried = 0
        // (Small ones as well: √(1 − x²) has nothing past 1.)
        for seed in 0..<20 {
            var values: [String: Double] = [:]
            for (k, letter) in letters.enumerated() {
                values[letter] = seed < 12 ? 0.31 + 0.377 * Double(seed) * (1 + 0.23 * Double(k)) + 0.17 * Double(k) : 0.07 + 0.083 * Double(seed - 12) * (1 + 0.19 * Double(k)) + 0.043 * Double(k)
            }
            guard let p = a.evaluate(values), let q = b.evaluate(values) else { continue }
            guard abs(p - q) <= 1e-7 * max(1, abs(p)) else { return false }
            tried += 1
        }
        return tried >= 3
    }

    // MARK: Where on the curve

    struct Spot { var x: Expr; var y: Expr?; var t: Expr? }
    enum Placed { case nowhere, unclear, at([Spot], [Step]) }

    /// The point, or points, of the curve a question names: by a coordinate, both coordinates, or
    /// what the curve does there.
    static func place(_ r: inout Reading, _ c: Curve) -> Placed {
        var found: [Spot]?, steps: [Step] = []
        func height(_ x: Expr) -> Expr? { c.body.map { neat($0.substituting(c.x, with: x)) } }
        func set(_ spots: [Spot]?, _ why: [Step] = []) -> Bool {
            guard found == nil, let spots, !spots.isEmpty else { return false }
            found = spots
            steps = why
            return true
        }
        r.take(#"(?:with|has|having) parameter(?= «V)"#)
        let subject = #"(?:(?:it|curve|graph|function|which|that) )"#
        let points = #"(?:(?:at )?(?:the )?(?:two )?points? (?:where|at which|in which) )?(?:the )?"#
        if r.take(points + subject + #"(?:crosses|cuts|meets|intersects)(?: with)? (?:the )?yaxis"#) != nil {
            guard c.x == "x", let y = height(.zero), y.evaluate() != nil, set([Spot(x: .zero, y: y)], [Step("Find where it crosses the y-axis", "On the y-axis x is zero, so put that into the curve.", [MathLine(.symbol("x"), .zero), MathLine(.symbol("y"), y)])]) else { return .unclear }
        }
        if r.take(points + subject + #"(?:crosses|cuts|meets|intersects)(?: with)? (?:the )?xaxis"#) != nil {
            guard let body = c.body, let roots = zeros(body, c.x, within: r.ranges),
                  set(roots.map { Spot(x: $0, y: .zero) }, [Step("Find where it crosses the x-axis", "On the x-axis y is zero, so make the curve zero and solve. " + Calculus.solvingWords(body, c.x), roots.map { MathLine(.symbol(c.x), $0) })]) else { return .unclear }
        }
        if r.take(#"(?:at|when|for|where|its|curve s) (?:its |the |a )?(stationary|turning|minimum|maximum) point"#) != nil {
            guard let (_, slope) = derived(c), let body = c.body, let roots = zeros(slope, c.x, within: r.ranges), roots.count == 1,
                  set([Spot(x: roots[0], y: neat(body.substituting(c.x, with: roots[0])))], Calculus.solving(slope, c.x, [MathLine(.symbol(c.x), roots[0])], "Find the turning point first", "The gradient is zero there.")) else { return .unclear }
        }
        if r.take(#"(?:at|through) (?:the )?origin"#) != nil {
            guard set([Spot(x: .zero, y: .zero)]), isOn(c, found![0]) else { return .unclear }
        }
        // x-coordinate 3
        if let g = r.take(#"([xyt])(?:coordinate|value)(?: of (?:the )?point)? (?:is |of |equal to )?(?:«N»|«V»)"#) {
            guard let value = r.number(g[2]) ?? { if let k = Int(g[3]), case .value(let name, let e) = r.facts[k], name == g[1] { return e }; return nil }() else { return .unclear }
            guard let spots = spots(c, g[1], value, r.ranges), set(spots) else { return .unclear }
        }
        for _ in 0..<4 {
            guard let g = r.take(#"(?:at |when |where |if |for |with |and |, )*(?:the )?(?:points? )?(?:where |when |at which |on (?:the )?curve (?:where|when|at which) )?«V»"#) else { break }
            guard let k = Int(g[1]), case .value(let name, let value) = r.facts[k] else { return .unclear }
            if let already = found, name == c.x, already.allSatisfy({ $0.y != nil }), let more = spots(c, name, value, r.ranges), !already.contains(where: { $0.x == value }) {
                // "at x = 1 and x = 2"
                found = already + more
                continue
            }
            if let already = found {
                // (x = 2, y = 5: the second has to be so at the first.)
                guard already.count == 1, name == "y", let y = already[0].y?.evaluate(), let said = value.evaluate(), abs(y - said) < 1e-6 else { return .unclear }
                continue
            }
            guard let spots = spots(c, name, value, r.ranges), set(spots) else { return .unclear }
        }
        // "after 10 hours", where t is in hours
        if c.x == "t", found == nil, let g = r.take(#"(?:after|at|when) (?:exactly )?«N»"#) {
            guard let k = Int(g[1]), let value = r.number(g[1]), let unit = r.units[k], ["s", "min", "h", "days", "weeks", "months", "years", "day", "week", "month", "year"].contains(unit) else { return .unclear }
            guard r.unit(of: "t") == Reading.oneOf(unit), let spots = spots(c, "t", value, r.ranges), set(spots) else { return .unclear }
        }
        if let g = r.take(#"(?:at |through |on )?(?:the )?(?:point |points )?(?:with )?(?:coordinates )?«P»"#) {
            guard let k = Int(g[1]), case .point(_, let x, let y) = r.facts[k] else { return .unclear }
            var spot = Spot(x: x, y: y)
            if case .parametric(let across, _, let t) = c.shape {
                // Which t it is.
                guard let all = zeros(across - x, t, within: r.ranges) else { return .unclear }
                let fitting = all.filter { isOn(c, Spot(x: x, y: y, t: $0)) }
                guard fitting.count == 1 else { return .unclear }
                spot.t = fitting[0]
            }
            guard isOn(c, spot) else { return .unclear }
            if let already = found {
                guard already.count == 1, let a = already[0].x.evaluate(), let b = x.evaluate(), abs(a - b) < 1e-9 else { return .unclear }
            } else { found = [spot] }
        }
        guard let found else { return .nowhere }
        return .at(found, steps)
    }

    /// The points where one letter has a value.
    private static func spots(_ c: Curve, _ letter: String, _ value: Expr, _ ranges: [Range]) -> [Spot]? {
        guard value.evaluate() != nil || value.symbols.isEmpty == false else { return nil }
        switch c.shape {
        case .slope: return letter == c.x ? [Spot(x: value)] : nil
        case .explicit(let body):
            if letter == c.x {
                if let number = value.evaluate(), !ranges.filter({ $0.letter == c.x }).allSatisfy({ $0.contains(number) }) { return nil }
                // (No ln x at x = −1, and so no gradient there, whatever 1/x says.)
                let y = neat(body.substituting(c.x, with: value))
                guard y.evaluate() != nil || !y.symbols.isEmpty else { return nil }
                return [Spot(x: value, y: y)]
            }
            guard letter == c.y, let roots = zeros(body - value, c.x, within: ranges), roots.count == 1 else { return nil }
            return [Spot(x: roots[0], y: value)]
        case .parametric(let across, let up, let t):
            var all = [value]
            if letter == "x" { all = zeros(across - value, t, within: ranges) ?? [] } else if letter == "y" { all = zeros(up - value, t, within: ranges) ?? [] } else if letter != t { return nil }
            guard all.count == 1 else { return nil }
            return [Spot(x: neat(across.substituting(t, with: all[0])), y: neat(up.substituting(t, with: all[0])), t: all[0])]
        case .implicit(let left, let right):
            let other = letter == "x" ? "y" : "x"
            guard letter == "x" || letter == "y", let roots = zeros((left - right).substituting(letter, with: value), other, within: ranges), roots.count == 1 else { return nil }
            return [letter == "x" ? Spot(x: value, y: roots[0]) : Spot(x: roots[0], y: value)]
        }
    }

    /// Whether a point is on the curve: one that isn't was misread.
    static func isOn(_ c: Curve, _ spot: Spot) -> Bool {
        guard let y = spot.y else { return false }
        func same(_ a: Double?, _ b: Double?) -> Bool { if let a, let b { abs(a - b) < 1e-6 * max(1, abs(a)) } else { false } }
        switch c.shape {
        case .slope: return true
        case .explicit(let body): return same(body.substituting(c.x, with: spot.x).evaluate(), y.evaluate())
        case .implicit(let left, let right):
            func at(_ e: Expr) -> Double? { e.substituting("x", with: spot.x).substituting("y", with: y).evaluate() }
            return same(at(left), at(right))
        case .parametric(let across, let up, let t):
            guard let value = spot.t else { return false }
            return same(across.substituting(t, with: value).evaluate(), spot.x.evaluate()) && same(up.substituting(t, with: value).evaluate(), y.evaluate())
        }
    }

    /// The gradient at a point.
    static func value(of slope: Expr, _ c: Curve, at spot: Spot) -> Expr? {
        var there = slope
        switch c.shape {
        case .parametric(_, _, let t): guard let value = spot.t else { return nil }; there = slope.substituting(t, with: value)
        case .implicit: guard let y = spot.y else { return nil }; there = slope.substituting("x", with: spot.x).substituting("y", with: y)
        default: there = slope.substituting(c.x, with: spot.x)
        }
        let value = neat(there)
        // (Nothing to divide by: the tangent goes straight up.)
        guard value.evaluate() != nil || !value.symbols.isEmpty else { return nil }
        return value
    }

    /// "x = 2", or "(3, 4)", as it's put in.
    static func said(_ c: Curve, _ spot: Spot) -> String {
        switch c.shape {
        case .parametric(_, _, let t): return "\(t) = \(Format.text(spot.t ?? .zero))"
        case .implicit: return "x = \(Format.text(spot.x)) and y = \(Format.text(spot.y ?? .zero))"
        default: return "\(c.x) = \(Format.text(spot.x))"
        }
    }

    // MARK: Asked for dy/dx, or the gradient

    static func derivative(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples else { return nil }
        var orders = Set<Int>(), named: [CalculusWords.Derivative] = [], stated: Expr?, claimed: Expr?, isValue = false, isRate = false, applied: Expr?, by: String?
        // Show that dy/dx = …
        if let g = r.take(#"(?:show|prove|verify|deduce)(?: that)?(?: ,)? «HO»"#), let k = Int(g[1]) {
            switch r.facts[k] {
            case .derivativeIs(let derivative, let value):
                named.append(derivative); orders.insert(derivative.order)
                // "Show that dy/dx = 5 at P(4, 4)" is a number at a place.
                if value.symbols.isEmpty, has("«[VP]", r.text) { guard r.rounding == nil else { return nil }; claimed = value } else { stated = value }
            case .applied(let derivative, let body, let value?): applied = body; by = derivative.by; orders.insert(derivative.order); stated = value
            default: return nil
            }
        } else if let g = r.take(#"(?:show|prove|verify)(?: that)? (?:the )?derivative of «E»(?: with respect to «L»)? is «E»"#), let a = Int(g[1]), let b = Int(g[3]), case .expression(let body) = r.facts[a], case .expression(let value) = r.facts[b] {
            applied = body; stated = value; by = r.letter(g[2]); orders.insert(1)
        } else if let g = r.take(#"«O»"#), let k = Int(g[1]), case .applied(let derivative, let body, let value) = r.facts[k] {
            // (A line of working, d/dx (x²) = 2x, asks nothing.)
            guard value == nil else { return nil }
            applied = body; by = derivative.by; orders.insert(derivative.order)
        }
        // "Show that the gradient at P is −6."
        let claims = r.take(#"(?:show|prove|verify)(?: that)?(?= (?:at [^«.]*(?:«[PV]\d+»)?[^«.]*)?(?:the )?(?:gradient|slope|rate of change))"#) != nil
        let asksTwice = r.take(#"twice"#) != nil
        for _ in 0..<3 {
            guard let g = r.take(#"(?:the )?(first |second |third )?(?:order )?(?:derivatives?|derived function|gradient function|differential)(?: function)?(?: (?:of|for)(?: «L»)?)?"#) else { break }
            if let name = r.letter(g[2]) { named.append(.init(order: ["second ": 2, "third ": 3][g[1]] ?? 1, of: name, by: r.respect)) }
            orders.insert(["second ": 2, "third ": 3][g[1]] ?? 1)
        }
        for _ in 0..<2 {
            guard r.take(#"differentiat(?:e|ing)(?: (?:both sides|each (?:side|term|one|function|of)|the function|all of))?"#) != nil else { break }
            orders.insert(1)
        }
        for _ in 0..<4 {
            guard let g = r.take(#"(?:(?:an?|the) )?(?:(?:exact )?values? (?:of|for) )?(?:expressions? for )?«G»(?: ?=)?"#), let k = Int(g[1]), case .derivative(let derivative, _) = r.facts[k] else { break }
            named.append(derivative); orders.insert(derivative.order)
        }
        if let g = r.take(#"«J»(?: of)?"#), let k = Int(g[1]), case .bareOperator(let derivative) = r.facts[k] { by = derivative.by; orders.insert(derivative.order) }
        let wantsFunction = !orders.isEmpty
        var at: Expr?
        if let g = r.take(#"(?:the )?(?:exact )?(?:value of )?«U»"#), let k = Int(g[1]), case .valueAt(let name, let order, let value) = r.facts[k] {
            guard order > 0 else { return nil }
            named.append(.init(order: order, of: name, isPrimed: true)); orders.insert(order); at = value
        }
        var line: String?
        if let g = r.take(#"(?:the )?(?:exact )?(?:value of (?:the )?)?(?:gradients?|slopes?|steepness)(?: of)?(?: (?:the|a) (tangent|normal)(?: line)?(?: to| of)?)?"#) {
            isValue = true; line = g[1].isEmpty ? "tangent" : g[1]; orders.insert(1)
        } else if let g = r.take(#"(?:the )?(?:instantaneous )?rate of change (?:of|in)(?: «L»)?"#) {
            orders.insert(1)
            if let name = r.letter(g[1]) { named.append(.init(order: 1, of: name, by: r.respect)) }
        }
        // "the rate at which N is increasing when t = 10"
        var direction = 0
        if orders.isEmpty, let g = r.take(#"(?:the )?rate (?:at which (?:«L»|(?:the |its )?(?:number|population|temperature|mass|value|volume|area|height|depth|amount|concentration|radius|cost|level|substance|tea|coffee|liquid|water|drink|body|bacteria|cup)(?: of [a-z]+(?: [a-z]+){0,2}?)?)(?: is| was| will be)? (increasing|growing|rising|decreasing|falling|cooling|decaying|changing)|of (increase|growth|decrease|decay|cooling|change)(?= (?:when|at|after|«V|,|\.))|of (increase|growth|decrease|decay|cooling|change) (?:of|in) (?:«L»|(?:the |its )?(?:number|population|temperature|mass|value|volume|area|height|depth|amount|concentration|cost|level)(?: of [a-z]+(?: [a-z]+){0,2}?)?))"#) {
            if let name = r.letter(g[1]) ?? r.letter(g[5]) { named.append(.init(order: 1, of: name, by: r.respect)) }
            let way = g[2] + g[3] + g[4]
            direction = ["increasing", "growing", "rising", "increase", "growth"].contains(way) ? 1 : (["changing", "change"].contains(way) ? 0 : -1)
            orders.insert(1)
            isRate = true
        }
        guard !orders.isEmpty else { return nil }
        if claims {
            guard let g = r.take(#"(?:is|equals|=)(?: equal to)? «N»"#), let value = r.number(g[1]), r.rounding == nil else { return nil }
            claimed = value
        }
        // "Differentiate 5", "y = 3. Find dy/dx.": nothing changes.
        if applied == nil, stated == nil, at == nil, !isValue, orders == [1], r.facts.indices.filter({ !r.used.contains($0) }).count == 1, let k = r.facts.indices.first(where: { !r.used.contains($0) }) {
            var number: Expr?
            if case .number(let n) = r.facts[k], r.units[k] == nil { number = n }
            if case .value(let name, let n) = r.facts[k], name == "y", named.allSatisfy({ $0.of == nil || $0.of == "y" }) { number = n }
            if case .expression(let e) = r.facts[k], e.symbols.isEmpty { number = e }
            if case .definition(let name, let x, let e) = r.facts[k], e.symbols.isEmpty, x == nil || x == "x", named.allSatisfy({ $0.of == nil || $0.of == name }) { number = e }
            if let number {
                r.use(k)
                return Found(question: Format.text(number), answers: [MathLine(.symbol("dy/dx"), .zero)], steps: [Step("It's a constant", "It doesn't change with x, so its derivative is 0.", [MathLine(.symbol("dy/dx"), .zero)])])
            }
        }
        if asksTwice { guard orders == [1] else { return nil }; orders = [2] }
        // The function.
        let wanted = by ?? named.compactMap(\.by).first ?? r.respect
        if let respect = r.respect, let wanted, wanted != respect { return nil }
        var c: Curve
        if let applied {
            guard let x = wanted ?? (applied.symbols.subtracting(r.constants).count == 1 ? applied.symbols.subtracting(r.constants).first : nil), applied.contains(x) || applied.symbols.isEmpty else { return nil }
            c = Curve(shape: .explicit(applied), x: x, isUnnamed: true)
        } else {
            guard let found = curve(&r, by: wanted) else { return nil }
            c = found
        }
        // (Differentiating by a letter that isn't there: something was misread.)
        if case .explicit(let body) = c.shape, !body.symbols.isEmpty, !body.contains(c.x) { return nil }
        // (Whether y changes with x, the question would have to say.)
        if case .explicit(let body) = c.shape, c.x == "x", body.contains("y"), !r.constants.contains("y") { return nil }
        if let wanted, wanted != c.x { return nil }
        for derivative in named where !c.isUnnamed {
            guard derivative.of == nil || derivative.of == c.y else { return nil }
            if derivative.isPrimed { c.isFunction = derivative.of != "y" }
        }
        if r.isImplicit { guard case .implicit = c.shape else { return nil } }
        if r.isParametric { guard case .parametric = c.shape else { return nil } }
        // "x = sin y. Find dy/dx in terms of x."
        if case .implicit(.symbol("x"), let across) = c.shape, across.symbols == ["y"], r.terms == ["x"] || stated.map({ $0.symbols == ["x"] }) ?? false, orders == [1], !isValue, !isRate, at == nil, r.form == nil, r.rounding == nil {
            return turnedRound(across, stated, r)
        }
        var placed = place(&r, c)
        if let at { guard case .nowhere = placed else { return nil }; placed = .at([Spot(x: at)], []) }
        if case .unclear = placed { return nil }
        // What's worked out is the derivative of what's given, unless that's dy/dx already.
        let given: Int = if case .slope = c.shape { 1 } else { 0 }
        let all = orders.sorted()
        guard let highest = all.last, highest <= 4 else { return nil }
        var steps: [Step] = [], current: Expr, functions: [Int: Expr] = [:], done = 0
        if case .explicit(let body) = c.shape { current = body } else {
            guard let (first, slope) = derived(c) else { return nil }
            steps = first; current = slope; functions[1] = slope; done = 1
        }
        if highest > 1, done == 1 {
            // d²y/dx² by a parameter or from an equation takes another rule.
            guard given == 1 else { return nil }
        }
        if claimed != nil, placed.isNowhere { return nil }
        let isPlain = placed.isNowhere && all.count == 1 && stated == nil && given == 0 && r.form == nil
        if isRate, placed.isNowhere { return nil }
        if r.isOneFraction { guard isPlain, case .explicit(let body) = c.shape, let next = Optional(Calculus.working(body, c.x).1), next.isOneFraction else { return nil } }
        if isPlain, case .explicit(let body) = c.shape {
            guard !isValue, r.rounding == nil, r.terms.isSubset(of: [c.x]), body.contains(c.x) || c.isUnnamed == false else { return nil }
            var found = Found(steps: c.steps)
            found.derivative = (body, c.x, highest, c.isUnnamed ? nil : c.derivativeName)
            return found
        }
        while done < highest {
            let (more, next) = Calculus.working(current, c.x, named: c.name(order: done + 1), isAgain: done > 0, keepsProducts: c.isRuleNamed)
            if done == 0 { steps += c.steps }
            if done > 0 || !Calculus.isReached(c.steps, c.name(order: 1), next) { steps += more }
            current = next; done += 1; functions[done] = next
        }
        // "…in the form (ax + b)/(x + 1)², where a and b are to be found": the letters that make it so.
        var shape = stated
        if let form = r.form { 
            guard stated == nil else { return nil }
            switch form { case .expression(let e), .derivativeIs(_, let e), .definition(_, _, let e): shape = e; default: return nil }
        }
        if let shape, let slope = functions[highest], !shape.symbols.subtracting(slope.symbols).subtracting([c.x, "y"]).isEmpty {
            let letters = shape.symbols.subtracting(slope.symbols).subtracting([c.x, "y"]).sorted()
            guard placed.isNowhere, all.count == 1, r.rounding == nil, r.form != nil || Set(letters).isSubset(of: r.constants), let values = fitting(shape, to: slope, letters) else { return nil }
            let whole = letters.reduce(shape) { $0.substituting($1, with: values[$1]!) }
            steps.append(Step("Match it to the form asked for", "Line it up with the form in the question and read off each letter.", letters.map { MathLine(.symbol($0), values[$0]!) } + [MathLine(.symbol(c.name(order: highest)), Simplify.run(whole))]))
            return Found(question: c.written, answers: [MathLine(.symbol(c.name(order: highest)), Simplify.run(whole))] + letters.map { MathLine(.symbol($0), values[$0]!) }, steps: steps)
        }
        guard r.form == nil else { return nil }
        // "Show that d²y/dx² = 4y": y is what it was given as.
        if let there = stated, there.contains(c.y), !c.isFunction, let body = c.body, there.symbols.isSubset(of: [c.x, c.y]) {
            guard placed.isNowhere, all.count == 1, let slope = functions[highest], r.rounding == nil else { return nil }
            let whole = there.substituting(c.y, with: body)
            guard isSame(slope, whole) else { return nil }
            let plain = Simplify.run(there)
            steps.append(Step("Write it the way the question does", "\(c.y) = \(Format.text(body)).", [MathLine(.symbol(c.name(order: highest)), slope, plain)]))
            return Found(question: c.written, answers: [MathLine(.symbol(c.name(order: highest)), plain)], steps: steps)
        }
        if let stated {
            guard placed.isNowhere, all.count == 1, let slope = functions[highest], r.rounding == nil else { return nil }
            guard stated.symbols.isSubset(of: slope.symbols.union([c.x, "y"])), isSame(slope, stated) else { return nil }
            steps.append(Step("Write it the way the question does", "Factorise or put it over one bottom until it matches.", [MathLine(.symbol(c.name(order: highest)), slope, stated)]))
            return Found(question: c.written, answers: [MathLine(.symbol(c.name(order: highest)), stated)], steps: steps)
        }
        var found = Found(question: c.written, steps: steps)
        guard case .at(let spots, let why) = placed else {
            guard !isValue || !r.terms.isEmpty, r.rounding == nil else { return nil }
            found.answers = all.compactMap { order in functions[order].map { MathLine(.symbol(c.name(order: order)), $0) } }
            guard found.answers.count == all.count, let last = functions[highest] else { return nil }
            let letters: Set<String> = switch c.shape { case .parametric(_, _, let t): [t]; case .implicit: ["x", "y"]; default: [c.x] }
            guard r.terms.isEmpty || last.symbols.subtracting(r.constants).isSubset(of: r.terms), r.terms.isSubset(of: letters.union(r.constants)) else { return nil }
            return found
        }
        // At a point: the last derivative asked for is the one it's of.
        guard r.terms.isEmpty, all.count == 1, let slope = functions[highest] else { return nil }
        found.steps += why
        var values: [(Spot, Expr)] = []
        for spot in spots {
            guard var value = value(of: slope, c, at: spot) else { return nil }
            found.steps.append(Step("Put in \(said(c, spot))", "Put it into \(c.name(order: highest)), not into \(c.place).", [MathLine(.symbol(c.name(order: highest)), shown(value))]))
            if line == "normal" {
                guard highest == 1, value.number.map({ !$0.isZero }) ?? false else { return nil }
                value = neat(-(.one / value))
                found.steps.append(Step("Turn it round for the normal", "The normal is at right angles to the tangent, so turn the gradient upside down and change its sign.", [MathLine(value)]))
            }
            values.append((spot, value))
        }
        if let claimed { guard values.count == 1, let a = values[0].1.evaluate(), let b = claimed.evaluate(), abs(a - b) < 1e-9 * max(1, abs(b)) else { return nil } }
        let name = at != nil ? Expr.symbol("\(c.y)\(primes(highest))(\(Format.text(at!)))") : (isValue ? .symbol("gradient") : .symbol(c.name(order: highest)))
        // "Find dy/dx, and hence the gradient at x = 2": both.
        if wantsFunction, isValue && at == nil || at != nil && named.count > 1 { found.answers.append(MathLine(.symbol(c.name(order: highest)), slope)) }
        for (spot, value) in values {
            var value = value
            if direction != 0 {
                // Asked how fast it falls when it's rising: something was misread.
                guard let size = value.evaluate(), size != 0, (size > 0) == (direction > 0) else { return nil }
                if direction < 0 { value = neat(-value) }
            }
            let (answer, near) = self.value(value, r)
            if r.isExact, case .number(.real) = answer { return nil }
            // (How fast a named thing changes has units: °C per minute.)
            let per = isRate ? r.unit(of: c.y).flatMap { up in r.unit(of: c.x).map { "\(up)/\($0)" } } : nil
            found.answers.append(MathLine(direction < 0 ? .symbol("rate of decrease") : name, answer, suffix: values.count > 1 ? "at \(c.x) = \(Format.text(spot.x))" : per))
            if values.count == 1 { found.approximation = near }
        }
        found.question = (isValue ? "gradient of " : "") + c.written + (values.count == 1 ? " at " + said(c, values[0].0) : "")
        return found
    }

    /// x = a sin(by): dx/dy, one over it, and the y taken out with sin² + cos² = 1 (or sec² = 1 + tan²).
    private static func turnedRound(_ across: Expr, _ stated: Expr?, _ r: Reading) -> Found? {
        let (number, rest) = Simplify.splitCoefficient(Simplify.run(across))
        let a = Expr.number(number), x = Expr.symbol("x")
        // x = 3e^(2y): dx/dy is twice x.
        if case .power(.constant(.e), let angle) = rest, let line = PolynomialForm(angle, in: "y"), line.degree == 1, line.coefficient(1).evaluate() != nil {
            let down = Calculus.differentiated(Simplify.run(across), "y"), slope = Simplify.run(.one / (line.coefficient(1) * x))
            if let stated { guard isSame(slope, stated) else { return nil } }
            return Found(question: "x = \(Format.text(across))", answers: [MathLine(derivativeSymbol, stated ?? slope)], steps: [
                Step("Differentiate x with respect to y", Calculus.words([across], "y"), [MathLine(.symbol("dx/dy"), down)]),
                Step("Write it with x", "The power of e is still there, so it's a number of times x.", [MathLine(.symbol("dx/dy"), Simplify.run(line.coefficient(1) * x))]),
                Step("Turn it over", "dy/dx is one divided by dx/dy.", [MathLine(derivativeSymbol, slope)]),
            ])
        }
        guard case .function(let function, let angle) = rest, let line = PolynomialForm(angle, in: "y"), line.degree == 1, let size = a.evaluate(), size > 0 else { return nil }
        let b = Calculus.differentiated(Simplify.run(angle), "y")
        guard let turn = b.evaluate(), turn > 0 else { return nil }
        let down = Calculus.differentiated(Simplify.run(across), "y"), square = Simplify.run(.power(a, .two))
        // Where y is said to lie, the angle has to be where the square root is the positive one.
        let mine = r.ranges.filter { $0.letter == "y" }
        func isWithin(_ low: Double, _ high: Double) -> Bool {
            mine.allSatisfy { range in
                guard range.not == nil, let l = range.low?.evaluate(), let h = range.high?.evaluate(), let p = angle.evaluate(["y": l]), let q = angle.evaluate(["y": h]) else { return false }
                return p >= low - 1e-9 && q <= high + 1e-9
            }
        }
        let slope: Expr, why: String, line2: MathLine
        switch function {
        case .sin, .cos:
            guard function == .sin ? isWithin(-Double.pi / 2, Double.pi / 2) : isWithin(0, Double.pi) else { return nil }
            let root = Expr.power(Simplify.run(square - .power(x, .two)), .half), other: MathFunction = function == .sin ? .cos : .sin
            slope = Simplify.run((function == .sin ? .one : .minusOne) / (b * root))
            why = "cos² + sin² = 1, so \(Format.text(a * .function(other, angle))) = \(Format.text(root))."
            line2 = MathLine(Simplify.run(a * .function(other, angle)), root)
        case .tan:
            guard isWithin(-Double.pi / 2, Double.pi / 2) else { return nil }
            slope = Simplify.run(a / (b * (square + .power(x, .two))))
            why = "sec² = 1 + tan², and tan is x\(a.isOne ? "" : " ÷ \(Format.text(a))")."
            line2 = MathLine(.power(.function(.sec, angle), .two), Simplify.run(.one + .power(x / a, .two)))
        default: return nil
        }
        // (Tried with a number in it, as anything worked out by a rule can be.)
        for y in [0.2, 0.5] {
            guard let at = across.evaluate(["y": y / turn]), let one = slope.evaluate(["x": at]), let two = down.evaluate(["y": y / turn]) else { return nil }
            guard abs(one * two - 1) < 1e-6 else { return nil }
        }
        if let stated { guard isSame(slope, stated) else { return nil } }
        return Found(question: "x = \(Format.text(across))", answers: [MathLine(derivativeSymbol, stated ?? slope)], steps: [
            Step("Differentiate x with respect to y", Calculus.words([across], "y"), [MathLine(.symbol("dx/dy"), down)]),
            Step("Turn it over", "dy/dx is one divided by dx/dy.", [MathLine(derivativeSymbol, .one / down)]),
            Step("Write it with x", why, [line2, MathLine(derivativeSymbol, slope)]),
        ])
    }

    // MARK: How many stationary points

    /// "Find the values of k for which y = x³ + kx² + 3x has two stationary points": how many roots
    /// the derivative has, which its discriminant says.
    static func counting(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.respect == nil, r.form == nil, r.terms.isEmpty, r.rounding == nil,
              let g = r.take(#"(?:has|have|there (?:are|is))(?: got)? (no|two|2|exactly one|only one|exactly two|two distinct|two different|(?:just )?one)(?: real)? (?:stationary|turning) points?(?: on)?"#) else { return nil }
        r.lift()
        guard let asked = r.take(#"(?:the |all |exact |set |range |possible )*(?:of )?(?:the )?(?:possible )?(?:values?|range|set)(?: of)?(?: values)?(?: (?:of|for))? «L»(?: (?:for|of) which| such that| if| when| given that| where)?"#) ?? r.take(#"find «L»"#), let k = r.letter(asked[1]) else { return nil }
        r.take(#"(?:where |and )?«L» is (?:an? |the )?(?:real |positive |negative )?constant"#)
        guard let c = curve(&r), let body = c.body, body.symbols == [c.x, k], c.x != k, let (steps, slope) = derived(c), let form = PolynomialForm(slope, in: c.x), form.degree == 2, r.ranges.isEmpty else { return nil }
        let A = form.coefficient(2), B = form.coefficient(1), C = form.coefficient(0)
        guard let lead = A.evaluate(), abs(lead) > 1e-9, let gap = Polynomial(Simplify.expand(B * B - .integer(4) * A * C), in: k), (1...2).contains(gap.degree) else { return nil }
        let isNone = g[1] == "no", isOne = g[1].hasSuffix("one"), top = gap.coefficient(gap.degree).double
        guard let roots = zeros(of: gap) else { return nil }
        let name = Expr.symbol(k), sign = isNone ? "<" : (isOne ? "=" : ">")
        var found = Found(question: c.written, steps: steps)
        found.steps.append(Step("Count the roots of dy/dx = 0", "A quadratic has two roots when b² − 4ac is more than 0, one when it's 0 and none when it's less.", [MathLine(.symbol("b² − 4ac"), gap.expr), MathLine(gap.expr, .zero, relation: sign)]))
        let places = roots.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
        if isOne {
            guard !places.isEmpty else { return nil }
            found.answers = places.map { MathLine(name, $0) }
        } else if gap.degree == 1 {
            guard places.count == 1 else { return nil }
            found.answers = [MathLine(name, places[0], relation: (top > 0) == !isNone ? ">" : "<")]
        } else {
            guard places.count == 2 else { return nil }
            found.answers = (top > 0) == !isNone ? [MathLine(name, places[0], relation: "<"), MathLine(name, places[1], relation: ">")] : [MathLine(parts: [places[0], name, places[1]], relation: "<")]
        }
        found.steps.append(Step("Solve it for \(k)", isOne ? Calculus.solvingWords(gap.expr, k) : "Find where it's zero, then try a value on each side.", found.answers))
        return found
    }

    // MARK: Tangents and normals

    static func tangent(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.respect == nil, has(#" (?:tangent|normal)s? "#, r.text) else { return nil }
        let isNormal = has(" normal ", r.text)
        // "…which is parallel to y = 4x": the gradient, and so where.
        let along = r.gradientOfLine(isNormal: isNormal)
        guard !has(" (?:parallel|perpendicular) ", r.text) else { return nil }
        // "The line L is a tangent to…": L is the tangent. "Where does L cross the y-axis?"
        r.text = r.text.replacingOccurrences(of: #" (?:the |this )?line(?: ,)?(?: which)? is (?:a|the) (tangent|normal) (?=to|at)"#, with: " the $1 ", options: .regularExpression)
            .replacingOccurrences(of: #" where does (?:the |this )?(line|tangent|normal|it) (cross|meet|cut|intersect) "#, with: " find where the $1 $2s ", options: .regularExpression)
            .replacingOccurrences(of: " the it ", with: " , it ").replacingOccurrences(of: #"(?<= )(crosse?|meet|cut|intersect)s(?= )"#, with: "$1s", options: .regularExpression).replacingOccurrences(of: " crosss ", with: " crosses ").replacingOccurrences(of: " crosses ", with: " meets ")
        // Both lines at one point.
        let areBoth = isNormal && r.take(#"(?:the )?equations? of (?:the )?tangent(?: to (?:the )?curve)?(?: at (?:this|the|that) point)? and (?:the )?(?:equation of (?:the )?)?normal"#, leaving: "equations of normal") != nil
        guard !(isNormal && has(" tangents? ", r.text)) else { return nil }
        let areSeveral = has(" (?:tangents|normals) ", r.text)
        r.lift()
        // Both the axes are "the axes", or "the coordinate axes".
        r.text = r.text.replacingOccurrences(of: #"\b(?:the )?(?:coordinate )?axes\b"#, with: "xaxis and yaxis", options: .regularExpression)
        // "Show that the equation of the normal is x + 2y = 3."
        var claimed: (Expr, Expr)?
        if let g = r.take(#"(?:show|prove|verify)(?: that)? "#.trimmingCharacters(in: .whitespaces) + #"(?= (?:an?|the|its) (?:cartesian )?equation of (?:the )?(?:tangent|normal)\b)"#) != nil ? r.take(#"(?:is|can be written as|may be written as|is given by|has equation)(?: curve)?(?= \.| ,|$)"#) : nil, !g.isEmpty {
            // (The line is the last of the equations; the curve is the other one.)
            guard let k = r.facts.indices.last(where: { switch r.facts[$0] { case .definition, .equation: true; default: false } }), r.facts.indices.filter({ switch r.facts[$0] { case .definition, .equation: true; default: false } }).count == 2 else { return nil }
            switch r.facts[k] {
            case .definition("y", _, let body): claimed = (.symbol("y"), body)
            case .equation(let a, let b): claimed = (a, b)
            default: return nil
            }
            r.use(k)
            r.text = r.text.replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
            if claimed != nil, r.form != nil { return nil }
        }
        // What the line does next: "meets the x-axis at A".
        var crossings: [String] = []
        for _ in 0..<2 {
            guard let g = r.take(#"(?:(?:the |this |a )?(?:tangent|normal|line)(?: to (?:the )?curve)?(?: at (?:the )?(?:point ?)?(?:«P»|(?:where |when )?«V»)?)?(?: (?:to|of) (?:the )?curve)?(?: ,)?|and|, it|\. it)(?: then)? (?:crosses|cuts|meets|intersects)(?: the)? (xaxis|yaxis|curve again)(?: at(?: the)? points?(?: and point)?)?"#)
                ?? (crossings.isEmpty ? nil : r.take(#"and (?:the )?(yaxis)(?: at(?: the)? points?(?: and point)?)?"#)) else { break }
            // (The point in the middle is still where the line touches.)
            for g in g.dropFirst() { if let k = Int(g) { r.text += "at point «\(r.facts[k].code)\(k)» "; r.used.remove(k) } }
            crossings.append(g.last { $0.hasSuffix("axis") || $0 == "curve again" } ?? "")
        }
        // "the triangle bounded by the tangent and the axes"
        if crossings.isEmpty, let g = r.take(#"triangle (?:which is |that is )?(?:formed|bounded|enclosed|made) (?:by|between) (?:the |this )?(?:tangent|normal|line)(?: (?:to|of) (?:the )?curve)?(?: at (?:the )?(?:point ?)?(?:«P»|(?:where |when )?«V»)?)?(?: ,)?(?: (?:the )?xaxis)?(?: ,)? and (?:the )?(?:xaxis and )?yaxis"#, leaving: "triangle oab") {
            for g in g.dropFirst() { if let k = Int(g) { r.text += "at point «\(r.facts[k].code)\(k)» "; r.used.remove(k) } }
            crossings = ["xaxis", "yaxis"]
        }
        let area = r.take(#"(?:the )?(?:exact )?area of (?:the )?triangle o[a-z]{2}(?: ,? ?where o is (?:the )?origin)?"#) != nil
        r.text = r.text.replacingOccurrences(of: #" tangents? (?:from|through) (?:the )?(origin|(?:point )?«P\d+») to (?:the )?curve "#, with: " tangents to curve through $1 ", options: .regularExpression)
        // "…that passes through the origin": where it touches is what has to be found.
        var outside: (x: Expr, y: Expr)?
        if along == nil, crossings.isEmpty, claimed == nil, let g = r.take(#"(tangents?)(?: line)?(?: (?:to|of) (?:the )?curve)?(?: (?:that|which|and))?(?: also)? (?:(?:pass|passes|passing|goes|go|going|drawn) )?(?:through|from) (?:the )?(?:origin|(?:point )?«P»)"#, leaving: "tangent to curve") {
            guard !isNormal else { return nil }
            if let k = Int(g[2]) { guard case .point(_, let a, let b) = r.facts[k] else { return nil }; outside = (a, b) } else { outside = (.zero, .zero) }
        }
        let hasEquation = has(" equations? (?:of|for) ", r.text)
        // (The point where it's parallel to a line is another question.)
        guard along == nil || hasEquation && !has(" (?:coordinates|find (?:the )?points?) ", r.whole) else { return nil }
        let wantsLine = r.take(#"(?:(?:an?|the|its) )?(?:cartesian )?equations? (?:of|for)(?= (?:the |a |this |both |each )?(?:tangents?|normals?|line))"#) != nil || crossings.isEmpty
        let wantsX = !crossings.isEmpty && r.take(#"(?:the )?(?:exact )?xcoordinate(?: of)?"#) != nil
        let wantsPoint = r.take(#"(?:the )?(?:exact )?coordinates(?: of)?|find where|find (?:the )?points? (?:where|at which)"#) != nil || wantsX
        guard r.take(#"(?:the |a |both |each )?(?:tangents?|normals?)(?: line)?(?: to| of| at)?"#) != nil || !crossings.isEmpty else { return nil }
        r.take(#"(?:the |a )?(?:tangent|normal)(?: line)?(?: to| of| at)?"#)
        r.take(#"(?:the |this )?line"#)
        r.take(#"(?:the |this )?line"#)
        guard crossings.isEmpty == !(wantsPoint || area) else { return nil }
        guard let c = curve(&r), c.x == "x" || c.isFunction else { return nil }
        guard let (steps, slope) = derived(c), r.terms.isEmpty else { return nil }
        var spots: [Spot], why: [Step]
        switch place(&r, c) {
        case .at(let found, let steps):
            guard along == nil, outside == nil else { return nil }
            (spots, why) = (found, steps)
        case .nowhere where outside != nil:
            guard let outside, let body = c.body, body.symbols == [c.x], let on = neat(body.substituting(c.x, with: outside.x) - outside.y).evaluate() ?? .some(.nan), !(abs(on) < 1e-9) else { return nil }
            // The gradient there is also the gradient of the line to the point.
            let gap = body + slope * (outside.x - x0(c)) - outside.y
            guard let roots = zeros(Simplify.expand(gap), c.x, within: r.ranges), !roots.isEmpty, areSeveral || roots.count == 1 else { return nil }
            spots = roots.map { Spot(x: $0, y: neat(body.substituting(c.x, with: $0))) }
            why = [Step("Find where it touches", "The tangent at \(c.x) goes through (\(text(outside.x)), \(text(outside.y))), so y₁ − y = m(x₁ − x) with that point put in.", [MathLine(outside.y - body, slope * (outside.x - x0(c)))] + roots.map { MathLine(x0(c), $0) })]
        case .nowhere:
            guard let along, let body = c.body, crossings.isEmpty, let roots = zeros(slope - along.gradient, c.x, within: r.ranges), !roots.isEmpty, areSeveral || roots.count == 1 else { return nil }
            spots = roots.map { Spot(x: $0, y: neat(body.substituting(c.x, with: $0))) }
            why = Calculus.solving(slope, to: along.gradient, c.x, roots.map { MathLine(x0(c), $0) }, "Find where it touches", along.why)
        case .unclear: return nil
        }
        // (More than one only where that's what was asked for.)
        guard spots.count == 1 || crossings.isEmpty && areSeveral else { return nil }
        let x = Expr.symbol(c.x)
        var found = Found(question: (isNormal ? "normal to " : "tangent to ") + c.written + (spots.count == 1 ? " at \(said(c, spots[0]))" : ""), steps: steps + why)
        found.slope = slopes(c)
        var line: Expr?
        guard !areBoth || spots.count == 1 && crossings.isEmpty else { return nil }
        for (spot, isNormal) in areBoth ? [(spots[0], false), (spots[0], true)] : spots.map({ ($0, isNormal) }) {
            guard var one = self.line(spot, c, slope, isNormal, r, &found) else { return nil }
            line = one.line
            if areBoth { one.written.suffix = isNormal ? "(normal)" : "(tangent)" }
            if wantsLine { found.answers.append(one.written) }
        }
        if let (a, b) = claimed {
            // The same line, whatever it's been multiplied by.
            guard spots.count == 1, !areBoth, crossings.isEmpty, let line, a.symbols.union(b.symbols) == [c.x, "y"], isSame((a - b).substituting("y", with: line), .zero),
                  let one = (a - b).evaluate([c.x: 0.3, "y": 77]), abs(one) > 1e-9 else { return nil }
            found.steps.append(Step("Write it the way the question does", "Multiply out, clear any fractions, then move the terms to match.", [MathLine(a, b)]))
            found.answers = [MathLine(a, b)]
            return found
        }
        if areBoth { found.question = found.question.replacingOccurrences(of: "normal to", with: "tangent and normal to") }
        let spot = spots[0]
        guard !crossings.isEmpty else {
            guard r.rounding == nil else { return nil }
            return found
        }
        guard let line, r.rounding == nil else { return nil }
        var points: [(Expr, Expr)] = []
        for crossing in crossings {
            switch crossing {
            case "yaxis":
                points.append((.zero, neat(line.substituting(c.x, with: .zero))))
                found.steps.append(Step("Find where it meets the y-axis", "Put x = 0 into the line.", [MathLine(pair(points.last!.0, points.last!.1))]))
            case "xaxis":
                guard let roots = zeros(line, c.x), roots.count == 1 else { return nil }
                points.append((roots[0], .zero))
                found.steps.append(Step("Find where it meets the x-axis", "Put y = 0 into the line.", [MathLine(line, .zero), MathLine(x, roots[0])]))
            default:
                guard let body = c.body, let roots = zeros(body - line, c.x, within: r.ranges), let here = spot.x.evaluate() else { return nil }
                let others = roots.filter { abs(($0.evaluate() ?? here) - here) > 1e-9 }
                guard others.count == 1 else { return nil }
                points.append((others[0], neat(body.substituting(c.x, with: others[0]))))
                found.steps.append(Step("Find where it meets the curve again", "Put the line equal to the curve and solve. You already know one answer: the point you started from.", [MathLine(body, line), MathLine(x, others[0])]))
            }
        }
        if area {
            guard points.count == 2, Set(crossings) == ["xaxis", "yaxis"], let a = points.first(where: { $0.1.isZero })?.0, let b = points.first(where: { $0.0.isZero })?.1, let size = neat(a * b * .half).evaluate(), !wantsPoint else { return nil }
            let value = size < 0 ? neat(-(a * b * .half)) : neat(a * b * .half)
            found.steps.append(Step("Find the area of the triangle", "Half the base times the height. The axes are at right angles, so the two crossing points give both.", [MathLine(.symbol("area"), value)]))
            let (answer, near) = self.value(value, r)
            found.answers.append(MathLine(.symbol("area"), answer))
            found.approximation = near
            return found
        }
        if wantsX {
            guard points.count == 1 else { return nil }
            let (answer, near) = self.value(points[0].0, r)
            found.answers.append(MathLine(x, answer))
            found.approximation = near
            return found
        }
        found.answers += points.map { MathLine(pair($0.0, $0.1)) }
        found.approximation = pairApproximation(points)
        return found
    }

    private static func x0(_ c: Curve) -> Expr { .symbol(c.x) }

    /// The tangent or the normal at one point, with its working put on the end of what's there.
    private static func line(_ spot: Spot, _ c: Curve, _ slope: Expr, _ isNormal: Bool, _ r: Reading, _ found: inout Found) -> (line: Expr?, written: MathLine)? {
        guard let y = spot.y, y.symbols.isEmpty, spot.x.symbols.isEmpty else { return nil }
        let x = Expr.symbol(c.x)
        var line: Expr?, upright = false
        if let there = value(of: slope, c, at: spot) {
            guard there.symbols.isEmpty else { return nil }
            var gradient = there
            found.steps.append(Step("Find the gradient there", "Put \(said(c, spot)) into the derivative.", [MathLine(.symbol(c.derivativeName), shown(there))]))
            // (The question often gives it: "at the point (1, 0)".)
            let isGiven = r.facts.contains { if case .point(_, let a, let b) = $0 { a == spot.x && b == y } else { false } } || found.steps.contains { $0.lines.contains { $0.parts == [.symbol("y"), y] } || $0.title == "Find where it crosses the x-axis" }
            if c.body != nil, !isGiven { found.steps.append(Step("Find the point", "Put \(said(c, spot)) into \(c.place) to get y.", [MathLine(.symbol("("  + text(spot.x) + ", " + text(y) + ")"))])) }
            if isNormal {
                if there.isZero { upright = true } else {
                    gradient = neat(-(.one / there))
                    found.steps.append(Step("Find the gradient of the normal", "It's at right angles to the tangent, so turn the tangent's gradient upside down and change its sign.", [MathLine(gradient)]))
                }
            }
            if !upright {
                // (sin 2 and its like as decimals: nothing exact can be made of them.)
                guard !hasLooseTrig(gradient), !hasLooseTrig(y), !hasLooseTrig(spot.x) else { return nil }
                let constant = neat(y - gradient * spot.x)
                line = Simplify.run(gradient * x + constant)
                let across = Simplify.run(x - spot.x)
                found.steps.append(Step("Use y − y₁ = m(x − x₁)", "m is the gradient. The line goes through (\(Format.text(spot.x)), \(Format.text(y))).",
                                        [MathLine(Simplify.run(.symbol("y") - y), gradient.isOne ? across : .multiply([gradient, across]))]))
            }
        } else {
            // Straight up: the slope has nought on the bottom.
            guard case .explicit = c.shape else { return nil }
            return nil
        }
        var written: MathLine
        if let line {
            guard let shape = form(line, x: c.x, r) else { return nil }
            written = shape
            found.steps.append(Step("Write the equation", r.form == nil ? "Multiply out the bracket, then get y on its own." : "Multiply out, clear any fractions, then arrange it in the form asked for.", [written]))
        } else {
            guard r.form == nil, let value = Optional(spot.x) else { return nil }
            written = MathLine(x, value)
            found.steps.append(Step("Write the equation", "The tangent is level there, so the normal goes straight up.", [written]))
        }
        return (line, written)
    }

    /// A line in the form asked for: y = mx + c unless it says otherwise.
    static func form(_ line: Expr, x name: String, _ r: Reading) -> MathLine? {
        let x = Expr.symbol(name), y = Expr.symbol("y")
        switch r.form {
        case nil: return MathLine(y, line)
        case .definition("y", _, let body)?:
            guard let shape = PolynomialForm(body, in: name), shape.degree == 1 else { return nil }
            return MathLine(y, line)
        case .equation(let left, let right)? where !(left.contains(name) && left.contains("y") && !right.contains(name) && !right.contains("y")):
            // ay = x + b, where a and b are found: the same line, so a number times y less the line.
            let letters = left.symbols.union(right.symbols).subtracting([name, "y"]).sorted()
            guard !letters.isEmpty, letters.count <= 3, !letters.contains("k0") else { return nil }
            let gap = left - right, scaled = Expr.symbol("k0") * (y - line)
            guard let values = fitting(both: gap - scaled, letters + ["k0"], [name, "y"]), values["k0"]?.isZero == false else { return nil }
            func put(_ side: Expr) -> Expr { Simplify.run(letters.reduce(side) { $0.substituting($1, with: values[$1]!) }) }
            return MathLine(put(left), put(right))
        case .equation(let left, let right)?:
            guard left.contains(name), left.contains("y"), !right.contains(name), !right.contains("y"), let exact = Polynomial(line, in: name) else { return nil }
            let scale = [exact.coefficient(0), exact.coefficient(1)].reduce(1) { Rational.lcm($0, $1.denominator) ?? $0 }
            // ax + by + c = 0, in whole numbers with the first of them positive.
            guard var a = (exact.coefficient(1) * Rational(-scale)).map({ $0 }), var c = (exact.coefficient(0) * Rational(-scale)).map({ $0 }) else { return nil }
            var b = Rational(scale)
            if a.numerator < 0, let na = Rational(0) - a, let nb = Rational(0) - b, let nc = Rational(0) - c { (a, b, c) = (na, nb, nc) }
            let isAllLeft = right.isZero
            guard isAllLeft || right.symbols.count == 1 else { return nil }
            let start = Simplify.run(.add([.number(.exact(a)) * x, .number(.exact(b)) * y]))
            if isAllLeft { return MathLine(ordered([.number(.exact(a)) * x, .number(.exact(b)) * y, .number(.exact(c))]), .zero) }
            guard let minus = Rational(0) - c else { return nil }
            return MathLine(start, .number(.exact(minus)))
        default: return nil
        }
    }

    private static func ordered(_ terms: [Expr]) -> Expr {
        let kept = terms.map(Simplify.run).filter { !$0.isZero }
        return kept.count == 1 ? kept[0] : .add(kept)
    }

    // MARK: Where the gradient is something

    /// "Find the least gradient of the curve": the stationary points of the gradient itself.
    static func steepest(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.respect == nil, r.form == nil, r.terms.isEmpty else { return nil }
        r.lift()
        var kind = "", isPlace = false
        if let g = r.take(#"(?:the )?(?:(maximum|greatest|largest)|minimum|least|smallest) (?:possible )?(?:value of (?:the )?)?gradient(?: of| on)?"#) { kind = g[1].isEmpty ? "minimum" : "maximum" }
        else if let g = r.take(#"(?:the )?(?:coordinates of )?(?:the )?point (?:on (?:the )?curve )?(?:at which|where) (?:the )?gradient(?: of (?:the )?curve)? is (?:a |at its |its )?(?:(maximum|greatest|largest)|minimum|least|smallest)"#) { kind = g[1].isEmpty ? "minimum" : "maximum"; isPlace = true }
        guard !kind.isEmpty, let c = curve(&r), let body = c.body, let (steps, slope) = derived(c) else { return nil }
        r.keepToWhereItIs(c)
        var gradient = Curve(shape: .explicit(slope), y: "gradient", x: c.x)
        gradient.isUnnamed = true
        guard let (_, all) = levels(gradient, r.ranges) else { return nil }
        let chosen = all.filter { $0.nature == kind }
        guard chosen.count == 1, isExtreme(gradient, chosen[0], kind, r.ranges) else { return nil }
        let (again, second) = Calculus.working(slope, c.x, named: c.name(order: 2), isAgain: true)
        var found = Found(question: "\(kind) gradient of \(c.written)", steps: steps + again)
        found.steps += Calculus.solving(second, c.x, [MathLine(.symbol(c.x), chosen[0].x)], "Put that equal to 0", "The gradient is \(kind == "minimum" ? "least" : "greatest") where its own derivative is zero.")
        found.steps.append(Step("Put it into the gradient", "Put \(c.x) into \(c.derivativeName), not into \(c.place).", [MathLine(.symbol(c.derivativeName), shown(chosen[0].y))]))
        if isPlace {
            guard r.rounding == nil else { return nil }
            let y = neat(body.substituting(c.x, with: chosen[0].x))
            found.answers = [MathLine(pair(chosen[0].x, y))]
            found.approximation = pairApproximation([(chosen[0].x, y)])
        } else {
            let (answer, near) = value(chosen[0].y, r)
            found.answers = [MathLine(.symbol("\(kind) gradient"), answer)]
            found.approximation = near
        }
        return found
    }

    /// "Show that f is an increasing function", "Show that the curve has no stationary points", "Show
    /// that it has a stationary point at x = 2": what's to be shown, with the working that shows it.
    static func proof(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.respect == nil, r.form == nil, r.terms.isEmpty, r.rounding == nil, r.take(#"(?:show|prove|verify|explain why|confirm)(?: that)?"#) != nil else { return nil }
        r.lift()
        let everywhere = #"(?: functions?)?(?: (?:for|at|over|on))?(?: (?:all|every|any))?(?: (?:real|the))?(?: (?:values?|numbers?|points?))?(?: of)?(?: «L»)?(?: in its domain)?"#
        if let g = r.take(#"(?:is )?(?:always |strictly )*(?:an? )?(?:always |strictly )*(increasing|decreasing)"# + everywhere) ?? r.take(#"(?:has|have|there are|there is) (no) (?:stationary|turning) points?(?: on)?"#) {
            guard let c = curve(&r), let (steps, slope) = derived(c), slope.symbols.isSubset(of: [c.x]), r.ranges.allSatisfy({ $0.letter == c.x }) else { return nil }
            if let k = Int(g.last ?? ""), case .letter(let name) = r.facts[k], name != c.x { return nil }
            guard let form = Polynomial(Simplify.run(slope), in: c.x), form.degree >= 0, c.body.flatMap({ Polynomial($0, in: c.x) }) != nil else { return nil }
            var found = Found(question: c.written, steps: steps)
            let wantsUp = g[1] == "increasing"
            // A quadratic never as low as 0, by completing the square; or even powers and a number, all of one sign.
            let a = form.coefficient(form.degree)
            if form.degree == 2, !form.coefficient(1).isZero {
                guard let half = form.coefficient(1) / (Rational(2) * a ?? a), let square = half * half, let part = a * square, let left = form.coefficient(0) - part, !left.isZero, (left.numerator > 0) == (a.numerator > 0) else { return nil }
                let shape = Simplify.run(.number(.exact(a)) * .power(.symbol(c.x) + .number(.exact(half)), .two)) + .number(.exact(left))
                found.steps.append(Step("Complete the square", "A square is never negative, so this is \(a.numerator > 0 ? "at least" : "at most") \(Format.text(.number(.exact(left)))) whatever \(c.x) is.", [MathLine(.symbol(c.derivativeName), shape)]).hinted(nil, "A square is never negative, so then you can see whether it's always \(a.numerator > 0 ? "positive" : "negative")."))
            } else {
                let numbers = (0...form.degree).map(form.coefficient)
                guard numbers.enumerated().allSatisfy({ $0.offset % 2 == 0 || $0.element.isZero }), numbers.allSatisfy({ $0.isZero || ($0.numerator > 0) == (a.numerator > 0) }), !numbers[0].isZero else { return nil }
                if form.degree > 0 { found.steps.append(Step("Look at its sign", "Even powers of \(c.x) are never negative, so this is \(a.numerator > 0 ? "at least" : "at most") \(Format.text(.number(.exact(numbers[0])))) whatever \(c.x) is.", [MathLine(.symbol(c.derivativeName), slope)]).hinted(nil, "Even powers of \(c.x) are never negative. What does that say about each term?")) }
            }
            let isUp = a.numerator > 0
            guard g[1] == "no" || isUp == wantsUp else { return nil }
            found.answers = [MathLine(parts: [.symbol(c.derivativeName), slope, .zero], relation: "=")]
            found.answers = [MathLine(parts: [.symbol(c.derivativeName), .zero], relation: isUp ? ">" : "<", suffix: "for all \(c.x)")]
            found.note = g[1] == "no" ? "The gradient is never 0, so there are no stationary points." : "The gradient is always \(isUp ? "positive" : "negative"), so it's \(g[1])."
            return found
        }
        guard let g = r.take(#"(?:has|have|there is|there s)(?: a| an| its)? (stationary|turning|local maximum|local minimum|maximum|minimum)(?: points?| value)?(?: on)?|(?:«P»|the point «P»|point) is (?:a|the|an) (stationary|turning|local maximum|local minimum|maximum|minimum) points?(?: of| on)?"#) else { return nil }
        let kind = (g[1] + g[3]).replacingOccurrences(of: "local ", with: "")
        if let k = Int(g[2]) { r.text += "at point «P\(k)» "; r.used.remove(k) }
        // (And, as often as not, "determine its nature".)
        let wantsNature = r.take(#"(?:and |, |\. )*(?:determine|find|state|establish|justify)?(?: whether| the)*(?: nature of| nature| it is| this is| its nature)+(?: (?:this|the|that|it|stationary|turning|point|a|is))*(?: (?:maximum|minimum) or(?: a)? (?:maximum|minimum)(?: point)?)?"#) != nil
        guard let c = curve(&r), c.body != nil, let (_, all) = levels(c, r.ranges), let (steps, slope) = derived(c), case .at(let spots, _) = place(&r, c), spots.count == 1, let here = spots[0].x.evaluate(),
              let level = all.first(where: { abs(($0.x.evaluate() ?? .nan) - here) < 1e-9 }) else { return nil }
        guard ["stationary", "turning"].contains(kind) || level.nature == kind, !(kind == "turning" && level.nature.contains("inflection")) else { return nil }
        var found = Found(question: c.written, steps: steps)
        found.slope = slopes(c)
        found.steps.append(Step("Put in \(c.x) = \(Format.text(level.x))", "Put it into \(c.derivativeName). At a stationary point the gradient is zero.", [MathLine(.symbol(c.derivativeName), slope), MathLine(.symbol(c.derivativeName), .zero)]))
        if wantsNature || !["stationary", "turning"].contains(kind), let bend = level.bend {
            found.steps.append(Step("Maximum or minimum?", bend.isZero ? "Look at the gradient either side." : "Differentiate again and put \(c.x) in. It's positive at a minimum and negative at a maximum.", [MathLine(.symbol(c.name(order: 2)), Calculus.differentiated(Simplify.run(slope), c.x)), MathLine(.symbol(c.name(order: 2)), shown(bend))]))
        }
        found.answers = [MathLine(.symbol(c.derivativeName), .zero, suffix: "at \(c.x) = \(Format.text(level.x))")]
        found.note = "(\(Format.text(level.x)), \(Format.text(level.y))) is a \(level.nature)."
        return found
    }

    static func wherever(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.respect == nil, r.form == nil, r.terms.isEmpty else { return nil }
        var target: Expr?, order = 1, why = ""
        // "Where the tangent is parallel to the y-axis": there it's the bottom of dy/dx that's 0.
        if has(" (?:vertical|(?:parallel|perpendicular) to (?:the )?[xy]axis) ", r.text) { r.lift() }
        let isUpright = r.take(#"(?:the )?tangents? (?:to (?:the )?curve )?(?:at (?:the )?points? )?(?:(?:is|are|which is|which are|that is|that are) )?(?:vertical|parallel to (?:the )?yaxis|perpendicular to (?:the )?xaxis)"#) != nil
        let along = isUpright ? nil : r.gradientOfLine(isNormal: false)
        if along == nil { r.lift() }
        func number(_ g: [String]) -> Expr? { g.dropFirst().compactMap { r.number($0) }.first }
        r.take(#"(?:the )?tangent(?: to (?:the )?curve)?(?: at (?:the )?point)?(?= (?:has|with) (?:a )?gradient)"#)
        if isUpright { target = .zero } else if along == nil, let g = r.take(#"(?:the )?(?:gradient of (?:the )?normal(?: to (?:the )?curve)?(?: at (?:the )?point)?(?: is| equals)|normal(?: to (?:the )?curve)?(?: at (?:the )?point)? (?:has|with|having) (?:a )?gradient(?: of| equal to)?) «N»"#), let value = r.number(g[1]) {
            guard !value.isZero else { return nil }
            target = neat(-(.one / value))
            why = "The normal's gradient is \(text(value)), so the curve's is −1 divided by that."
        } else if let g = r.take(#"(?:(?:the|a|its|with|has|have|and) )*(?:gradient|slope)(?: of (?:the )?(?:curve|graph|function|tangent(?: to (?:the )?curve)?))?(?: at (?:the )?point(?= is))?(?: (?:is|equals?|of|equal|to|has|the|value|are|be|=))* «N»"#), let value = number(g) { target = value } 
        else if let g = r.take(#"(?:solve |that |the equation )*«H»"#), let k = Int(g[1]), case .derivativeIs(let derivative, let value) = r.facts[k], value.symbols.isEmpty { target = value; order = derivative.order }
        else if let along {
            target = along.gradient
            why = along.why
            r.take(#"(?:the )?(?:tangents?|normals?)(?: to (?:the )?curve)?(?: at (?:the )?points?)?(?: is| are)?"#)
        } else if r.take(#"(?:(?:the )?tangents? (?:to (?:the )?curve )?(?:at (?:the )?points? )?(?:is |are )?)horizontal"#) != nil { target = .zero }
        guard let target, order <= 2, let level = target.evaluate() else { return nil }
        r.lift()
        // What of the points is asked for.
        let isX = r.take(#"(?:the )?(?:exact )?(?:possible )?(?:(xcoordinates?)(?: of)?|(values?) of «L»)"#)
        if let k = isX.flatMap({ Int($0[3]) }), case .letter(let name) = r.facts[k], name.count > 1 { return nil }
        let isPoints = isX == nil && r.take(#"(?:the )?(?:exact )?coordinates(?: of)?"#) != nil
        let isPlural = has(#" (?:xcoordinates|values|points|coordinates of (?:the )?points) "#, r.whole) || (isX == nil && !isPoints)
        r.take("points"); r.take("solve")
        guard let c = curve(&r), var (steps, slope) = derived(c) else { return nil }
        if order == 2 {
            // "Solve f″(x) = 0."
            switch c.shape { case .explicit, .slope: break; default: return nil }
            guard slope.contains(c.x) else { return nil }
            let (more, second) = Calculus.working(slope, c.x, named: c.name(order: 2), isAgain: true)
            steps += more
            slope = second
        }
        if isUpright { switch c.shape { case .parametric, .implicit: break; default: return nil } }
        if case .parametric(let across, let up, let t) = c.shape {
            // By the parameter: which t first, then the point.
            if isUpright {
                let dx = Calculus.differentiated(Simplify.run(across), t), dy = Calculus.differentiated(Simplify.run(up), t)
                guard isX == nil, dx.symbols == [t], r.rounding == nil, let roots = zeros(dx, t, within: r.ranges), !roots.isEmpty, isPlural || roots.count == 1, placeless(r),
                      roots.allSatisfy({ abs(dy.substituting(t, with: $0).evaluate() ?? 0) > 1e-9 }) else { return nil }
                let points = roots.map { (neat(across.substituting(t, with: $0)), neat(up.substituting(t, with: $0))) }
                var found = Found(question: c.written + ", tangent parallel to the y-axis", steps: steps)
                found.steps += Calculus.solving(dx, t, roots.map { MathLine(.symbol(t), $0) }, "Put the bottom of dy/dx equal to 0", "A tangent parallel to the y-axis has no gradient, which is where dx/d\(t) is zero.")
                found.steps.append(Step("Find the point", "Put \(t) into both x and y.", points.map { MathLine(pair($0.0, $0.1)) }))
                found.answers = points.map { MathLine(pair($0.0, $0.1)) }
                found.approximation = pairApproximation(points)
                found.belongTogether = true
                return found
            }
            guard isX == nil || isX?[1].isEmpty == true, slope.symbols == [t], r.rounding == nil, let roots = zeros(slope - target, t, within: r.ranges), !roots.isEmpty, isPlural || roots.count == 1, placeless(r) else { return nil }
            if let k = isX.flatMap({ Int($0[3]) }) { guard case .letter(t) = r.facts[k] else { return nil } }
            var found = Found(question: c.written + ", gradient \(Format.decimal(level))", steps: steps)
            found.steps += Calculus.solving(slope, to: target, t, roots.map { MathLine(.symbol(t), $0) }, "Put the gradient equal to \(Format.text(target))", why)
            if isX != nil { answers(&found, roots, t, r); return found }
            let points = roots.map { (neat(across.substituting(t, with: $0)), neat(up.substituting(t, with: $0))) }
            found.steps.append(Step("Find the point", "Put \(t) into both x and y.", points.map { MathLine(pair($0.0, $0.1)) }))
            found.answers = points.map { MathLine(pair($0.0, $0.1)) }
            found.approximation = pairApproximation(points)
            found.belongTogether = true
            return found
        }
        if case .implicit(let left, let right) = c.shape {
            // The top of dy/dx is 0 on a line (or the top is m times the bottom), and the line meets the curve.
            guard target.symbols.isEmpty, r.rounding == nil, isX == nil || isX?[1].isEmpty == false, r.ranges.isEmpty else { return nil }
            let (over, under) = Simplify.numeratorAndDenominator(Simplify.together(slope))
            let top = isUpright ? under : (target.isZero ? over : Simplify.expand(over - target * under)), bottom = isUpright ? over : under
            var points: [(Expr, Expr)]?, line: MathLine?, put: [MathLine] = []
            for (name, other) in [("y", "x"), ("x", "y")] {
                guard points == nil, let form = PolynomialForm(top, in: name), form.degree == 1, form.coefficient(1).symbols.isEmpty else { continue }
                let there = neat(-(form.coefficient(0) / form.coefficient(1)))
                let gap = Simplify.expand((left - right).substituting(name, with: there))
                guard let roots = zeros(gap, other) else { return nil }
                line = MathLine(.symbol(name), there)
                put = [MathLine(Simplify.run(gap), .zero)] + roots.map { MathLine(.symbol(other), $0) }
                points = roots.map { root in let value = neat(there.substituting(other, with: root)); return name == "y" ? (root, value) : (value, root) }
            }
            guard let points, let line, !points.isEmpty, isPlural || points.count == 1, placeless(r),
                  points.allSatisfy({ a, b in abs(bottom.substituting("x", with: a).substituting("y", with: b).evaluate() ?? 0) > 1e-9 && isOn(c, Spot(x: a, y: b)) }) else { return nil }
            let sorted = points.sorted { ($0.0.evaluate() ?? 0) < ($1.0.evaluate() ?? 0) }
            var found = Found(question: c.written + (isUpright ? ", tangent parallel to the y-axis" : ", gradient \(Format.decimal(level))"), steps: steps)
            if isUpright { found.steps.append(Step("Put the bottom of dy/dx equal to 0", "A tangent parallel to the y-axis has no gradient, which is where the bottom of dy/dx is zero.", [MathLine(top, .zero), line])) }
            else if target.isZero { found.slope = slopes(c); found.steps.append(Step("Put the top of dy/dx equal to 0", "A fraction is zero when its top is.", [MathLine(top, .zero), line])) }
            else { found.steps.append(Step("Put the gradient equal to \(Format.text(target))", why, [MathLine(slope, target), MathLine(over, Simplify.run(target * under)), line])) }
            found.steps.append(Step("Put that into the curve", "That leaves an equation in one letter to solve.", put))
            if isX != nil { answers(&found, sorted.map(\.0), "x", r); return found }
            found.answers = sorted.map { MathLine(pair($0.0, $0.1)) }
            found.approximation = pairApproximation(sorted)
            found.belongTogether = true
            return found
        }
        guard slope.symbols == [c.x] else { return nil }
        if let isX, let k = Int(isX[3]), case .letter(let name) = r.facts[k], name != c.x { return nil }
        guard isX != nil || isPoints || has(" (?:solve|points?) ", r.whole), let roots = zeros(slope - .number(.real(0)) - target, c.x, within: r.ranges), !roots.isEmpty, isPlural || roots.count == 1 else { return nil }
        guard placeless(r) else { return nil }
        if order == 2 {
            var found = Found(question: c.written + ", second derivative \(Format.decimal(level))", steps: steps)
            guard isX != nil || has(" solve ", r.whole) else { return nil }
            found.steps += Calculus.solving(slope, to: target, c.x, roots.map { MathLine(.symbol(c.x), $0) }, "Put it equal to \(Format.text(target))", "It's the second derivative the question wants, not the first.")
            answers(&found, roots, c.x, r)
            return found
        }
        var found = Found(question: c.written + ", gradient \(Format.decimal(level))", steps: steps)
        found.slope = slopes(c)
        found.steps += Calculus.solving(slope, to: target, c.x, roots.map { MathLine(.symbol(c.x), $0) }, "Put the gradient equal to \(Format.text(target))", why.isEmpty ? "\(c.derivativeName) is the gradient at any point on the curve." : why)
        found.belongTogether = isPoints
        if isPoints || (isX == nil && has(" points? ", r.whole)) {
            guard let body = c.body, r.rounding == nil else { return nil }
            let points = roots.map { ($0, neat(body.substituting(c.x, with: $0))) }
            guard points.allSatisfy({ !hasLooseTrig($0.1) }) else { return nil }
            found.steps.append(Step("Find y", "Put \(roots.count == 1 ? "it" : "each") back into the curve.", points.map { MathLine(pair($0.0, $0.1)) }))
            found.answers = points.map { MathLine(pair($0.0, $0.1)) }
            found.approximation = pairApproximation(points)
        } else { answers(&found, roots, c.x, r) }
        return found
    }

    private static func placeless(_ r: Reading) -> Bool { !r.text.contains("«") }

    /// x = −1, x = 3.
    static func answers(_ found: inout Found, _ roots: [Expr], _ x: String, _ r: Reading) {
        let values = roots.map { value($0, r) }
        found.answers = values.map { MathLine(.symbol(x), $0.answer) }
        found.belongTogether = false
        let near = values.compactMap(\.approximation)
        if near.count == 1 { found.approximation = near[0] } else if !near.isEmpty {
            found.approximation = "≈ " + roots.compactMap { $0.evaluate() }.map { Format.decimal(($0 * 1e4).rounded() / 1e4) }.joined(separator: ", ")
        }
    }

    // MARK: Stationary points

    struct Level { var x: Expr; var y: Expr; var nature: String; var bend: Expr?; var isMaximum: Bool { nature == "maximum" } }

    /// The stationary points with what each is, by the second derivative or the gradient either side.
    static func levels(_ c: Curve, _ ranges: [Range]) -> (steps: [Step], all: [Level])? {
        guard let body = c.body, body.symbols == [c.x], let (steps, slope) = derived(c), let roots = zeros(slope, c.x, within: ranges) else { return nil }
        let second = Calculus.differentiated(Simplify.run(slope), c.x)
        var all: [Level] = []
        for root in roots {
            let y = neat(body.substituting(c.x, with: root))
            guard let x = root.evaluate(), y.evaluate() != nil else { return nil }
            let bend = neat(second.substituting(c.x, with: root))
            var nature = ""
            if let size = bend.evaluate(), abs(size) > 1e-9 { nature = size > 0 ? "minimum" : "maximum" } else {
                let near = 1e-3 * max(1, abs(x))
                guard let before = slope.evaluate([c.x: x - near]), let after = slope.evaluate([c.x: x + near]), abs(before) > 1e-15, abs(after) > 1e-15 else { return nil }
                nature = before * after > 0 ? "point of inflection" : (before < 0 ? "minimum" : "maximum")
            }
            all.append(Level(x: root, y: y, nature: nature, bend: bend))
        }
        var working = steps
        working += Calculus.solving(slope, c.x, roots.map { MathLine(.symbol(c.x), $0) }, "Put \(c.isUnnamed ? "dy/d\(c.x)" : c.derivativeName) equal to 0", "At a stationary point the gradient is zero.")
        working.append(Step(roots.count == 1 ? "Find \(c.isUnnamed ? "the value" : c.y) there" : "Find \(c.isUnnamed ? "the value" : c.y) at each", "Put \(c.x) back into \(c.place).", all.map { MathLine(.symbol(c.isUnnamed ? "value" : (c.isFunction ? "\(c.y)(\(Format.text($0.x)))" : c.y)), shown($0.y)) }))
        let name = c.isUnnamed ? "d²y/d\(c.x)²" : c.name(order: 2)
        working.append(Step("Maximum or minimum?", "Differentiate again and put \(c.x) in. Where \(name) is positive it's a minimum, and where it's negative a maximum." + (all.contains { $0.bend?.isZero == true } ? " Where it's zero, look at the gradient either side." : ""),
                            [MathLine(.symbol(name), second)] + all.map { MathLine(parts: [.symbol("\(c.x) = \(text($0.x))"), shown($0.bend ?? .zero)], relation: ":", suffix: $0.nature) }))
        return (working, all)
    }

    /// "The tangents at x = 1 and x = 3 meet at P. Find the coordinates of P."
    static func meeting(_ r: inout Reading) -> Found? {
        guard has(" (?:tangents?|normals?) ", r.text), has(" (?:meets?|intersects?|cross(?:es)?) ", r.text), !r.isFirstPrinciples, r.respect == nil, r.form == nil, r.terms.isEmpty, r.rounding == nil else { return nil }
        r.lift()
        let kinds = "tangents?|normals?"
        guard let g = r.take("(?:the )?(\(kinds))(?: to (?:the )?curve)? (?:(?:at|where|the|points?|when) )+«VP» and (?:(?:at|the|where|points?|when) )*(?:(\(kinds)) (?:to (?:the )?curve )?(?:(?:at|where|the|points?|when) )+)?«VP»(?: (?:to|on) (?:the )?curve)?(?: ,)? (?:meets?|intersects?|cross(?:es)?)(?: each other)?(?: at)?(?: (?:the )?points?)?"),
              r.take(#"(?:the )?(?:exact )?coordinates of(?: (?:the )?points?(?: of intersection)?)?(?: (?:where|at which) (?:they|these (?:lines|tangents|normals)|the (?:tangents|normals)) (?:meet|intersect|cross))?"#) != nil || r.take(#"(?:the )?points?(?: of intersection)?(?= (?:\.|,) )"#) != nil,
              let c = curve(&r), let body = c.body, body.symbols == [c.x], let (steps, slope) = derived(c), g.count > 4 else { return nil }
        var lines: [(x: Expr, y: Expr, m: Expr, line: Expr)] = []
        for (place, kind) in [(g[2], g[1]), (g[4], g[3].isEmpty ? g[1] : g[3])] {
            guard let k = Int(place) else { return nil }
            let x: Expr
            switch r.facts[k] {
            case .value(c.x, let value): x = value
            case .point(_, let a, let b): guard isSame(body.substituting(c.x, with: a), b) else { return nil }; x = a
            default: return nil
            }
            let y = neat(body.substituting(c.x, with: x))
            var m = neat(slope.substituting(c.x, with: x))
            guard y.evaluate() != nil, m.evaluate() != nil else { return nil }
            if kind.hasPrefix("normal") { guard !m.isZero else { return nil }; m = neat(-(.one / m)) }
            lines.append((x, y, m, neat(Simplify.expand(m * (.symbol(c.x) - x) + y))))
        }
        let (one, two) = (lines[0], lines[1])
        guard let gap = (one.m - two.m).evaluate(), abs(gap) > 1e-9 else { return nil }
        let x = neat((two.y - one.y + one.m * one.x - two.m * two.x) / (one.m - two.m)), y = neat(one.m * (x - one.x) + one.y)
        guard let a = x.evaluate(), let b = y.evaluate(), let other = two.line.evaluate([c.x: a]) ?? two.line.evaluate(), abs(other - b) < 1e-6 * max(1, abs(b)) else { return nil }
        var found = Found(question: c.written, steps: steps)
        for (line, name) in zip(lines, ["first", "second"]) {
            found.steps.append(Step("The \(name) line", "Through (\(Format.text(line.x)), \(Format.text(line.y))) with gradient \(Format.text(line.m)).", [MathLine(.symbol(c.y), line.line)])
                .hinted("Find the equation of the \(name) line", "Put its \(c.x) into the curve for the point and into \(c.derivativeName) for the gradient, then use y − y₁ = m(x − x₁)."))
        }
        found.steps.append(Step("Find where they meet", "Put the two equal to find \(c.x), then put that into either line.", [MathLine(one.line, two.line), MathLine(.symbol(c.x), x), MathLine(.symbol(c.y), y)]))
        found.answers = [MathLine(pair(x, y))]
        found.approximation = pairApproximation([(x, y)])
        return found
    }

    /// "Show that the x-coordinate of the turning point is (ln 2)/3": found, and only shown if it's that.
    static func stationary(_ r: inout Reading) -> Found? {
        r.lift()
        // "The points A and B are the stationary points of C. Find the coordinates of A and B."
        r.text = r.text.replacingOccurrences(of: #" (?:the )?points points are (?:the )?(?:two )?(stationary|turning) points (?:of|on) (?:the )?curve \. (find|calculate|determine|work out) (?:the )?(?:exact )?coordinates of (?:the )?points(?= [.,])"#, with: " $2 the coordinates of the $1 points of curve", options: .regularExpression)
        guard let g = CalculusWords.groups(#" show that (the [xy]coordinate of (?:the )?(?:(?:only|local) )?(?:stationary |turning |maximum |minimum )?(?:turning )?point(?: (?:of|on) (?:the )?curve)?) (?:is|equals|is equal to|is given by) «N(\d+)»"#, r.text), let k = Int(g[2]), let claimed = r.number(g[2])?.evaluate(), !r.used.contains(k) else { return stationaryPoints(&r) }
        r.text = r.text.replacingOccurrences(of: g[0], with: " find " + g[1])
        r.use(k)
        guard r.rounding == nil, let found = stationaryPoints(&r), found.answers.count == 1, found.answers[0].parts.count == 2, let value = found.answers[0].parts[1].evaluate(), abs(value - claimed) < 1e-9 * max(1, abs(claimed)) else { return nil }
        return found
    }

    private static func stationaryPoints(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.respect == nil, r.form == nil, r.terms.isEmpty else { return nil }
        // "…and determine their nature", "…whether it is a maximum or a minimum".
        var wantsNature = false
        for pattern in [#"(?:and |, |by )*(?:(?:determin\w+|stat\w+|find\w*|establish\w*|identify\w*|giv\w+|justify\w*|investigat\w+) )?(?:(?:the|its|their) )*natures?(?: of)?(?: (?:each|this|these|the|them|it|points?|one|of|stationary|turning))*"#,
                        #"(?:and |, )*classify(?:ing)?(?: (?:each|this|these|the|them|it|points?|one|of|stationary|turning|nature))*"#,
                        #"(?:and |, )*(?:determin\w+|stat\w+|find|decide|establish|say|show|distinguish)?(?: whether| if)(?: (?:it|they|each|this|these|the|point|points|one|of|them|stationary|turning|is|are))* (?:a )?(?:local )?(?:maximum|minimum|maxima|minima)(?: points?)?(?: ,)? or (?:a )?(?:local )?(?:maximum|minimum|maxima|minima)(?: points?)?(?: ,? ?or (?:a )?points? of inflection)?"#,
                        #"(?:and |, )*distinguish(?:ing)? between (?:them|(?:the )?(?:maximum|minimum|maxima|minima)(?: points?)?(?: and (?:the )?(?:maximum|minimum|maxima|minima)(?: points?)?)?)"#] {
            if r.take(pattern) != nil { wantsNature = true; break }
        }
        // "…using d²y/dx²", "…by considering the second derivative".
        if wantsNature { r.take(#"(?:by |and |, )*(?:using|use|considering|consider|calculating|finding|evaluating|with)(?: the)? (?:second derivative(?: test)?|«G»)(?: to)?"#) }
        // "f has a stationary point where x = 2. Given f″(x) = 6x − 8, determine its nature."
        if wantsNature, let k = r.facts.indices.first(where: { if case .derivativeIs(let d, _) = r.facts[$0] { d.order == 2 } else { false } }), case .derivativeIs(let d, let bend) = r.facts[k],
           !r.facts.contains(where: { switch $0 { case .definition, .equation, .expression: true; default: false } }) {
            r.take("(?:the )?(?:curve )?«A»")
            guard let g = r.take(#"(?:(?:the )?curve |it |f )?(?:has |there is )?(?:a |its )?(?:stationary|turning) point(?: on (?:the )?curve)?(?: (?:at|when|where|for|which|with|the|point|is))* «V»"#), let j = Int(g[1]), case .value(let x, let at) = r.facts[j], bend.symbols.isSubset(of: [x]), d.by == nil || d.by == x else { return nil }
            r.use(k)
            r.text = r.text.replacingOccurrences(of: "«H\(k)»", with: "").replacingOccurrences(of: #"(?:stationary|turning) points?"#, with: "", options: .regularExpression).replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
            let there = neat(bend.substituting(x, with: at))
            guard let size = there.evaluate(), abs(size) > 1e-9 else { return nil }
            let nature = size > 0 ? "minimum" : "maximum"
            return Found(question: "\(d.name) = \(Format.text(bend))", answers: [MathLine(.symbol(nature))], steps: [
                Step("Put \(x) = \(Format.text(at)) into the second derivative", "Its sign says which way the curve bends there.", [MathLine(.symbol(d.name), shown(there))]),
                Step("Maximum or minimum?", size > 0 ? "It's positive, so the curve bends upwards there: a minimum." : "It's negative, so the curve bends downwards there: a maximum.", []).hinted(nil, "Positive means it bends upwards, a minimum. Negative means it bends downwards, a maximum.")], note: "\(x) = \(Format.text(at)) is a \(nature).")
        }
        // "The value of d²y/dx² at each of the stationary points."
        if let g = r.take(#"(?:the )?values? of «G» at (?:each of )?(?:the |its |these |each )*(?:stationary|turning) points?(?: of| on| for)?"#), let k = Int(g[1]) {
            guard case .derivative(let d, _) = r.facts[k], d.order == 2, let c = curve(&r), let body = c.body, body.symbols == [c.x], d.of == nil || d.of == c.y, r.rounding == nil,
                  let (steps, all) = levels(c, r.ranges), !all.isEmpty, all.count == 1 || has(" points ", r.whole) || has(" each ", r.whole) else { return nil }
            let second = Calculus.differentiated(Simplify.run(Calculus.differentiated(Simplify.run(body), c.x)), c.x), name = c.name(order: 2)
            let values = all.map { neat(second.substituting(c.x, with: $0.x)) }
            guard values.allSatisfy({ $0.evaluate() != nil && !hasLooseTrig($0) }) else { return nil }
            r.text = r.text.replacingOccurrences(of: #" (?:and )?(?:hence )?(?:(?:stationary|turning) points?) "#, with: " ", options: .regularExpression)
            var found = Found(question: c.written, steps: steps)
            found.answers = zip(all, values).map { MathLine(.symbol(name), $1, suffix: all.count > 1 ? "at \(c.x) = \(text($0.x))" : nil) }
            found.belongTogether = true
            found.note = all.map { "\(c.x) = \(Format.text($0.x)) is a \($0.nature)" }.joined(separator: ", ") + "."
            return found
        }
        // "A has a local maximum at the point A and a local minimum at the point B. Find the coordinates of A and B."
        r.text = r.text.replacingOccurrences(of: #" has (?:a |its )?(?:local )?(maximum|minimum) (?:turning )?(?:points? )?(?:at (?:the )?)?point and (?:a |its )?(?:local )?(?!\1)(maximum|minimum) (?:turning )?(?:points? )?(?:at (?:the )?)?point(?: respectively)?(?: \.)? (?:find|determine|calculate|work out) (?:the )?coordinates of (?:the )?points "#, with: " . find the coordinates of the $1 point and the $2 point ", options: .regularExpression)
        // "The maximum point and the minimum point": each of them.
        let areBoth = r.take(#"(?:the |its |a )?(?:local )?(?:maximum(?: points?)? and (?:the |its |a )?(?:local )?minimum|minimum(?: points?)? and (?:the |its |a )?(?:local )?maximum) points?(?: of| on)?"#) != nil
        var kind: String?, wantsValue = false, isLocal = false, isPlural = has(" (?:points|values|coordinates of the points) ", r.whole) || areBoth
        // The value of x for which A is a minimum.
        var givesX = false, subject: String?, asked: String?, howMany: Int?
        if let g = r.take(#"(?:the )?(?:exact )?values? of «L» (?:for which|at which|when|where|that|which|so that|such that) (?:the )?(?:«L»|curve|graph|function|«K»)? ?(?:is|has|gives?|makes?|takes?|to be|reaches|is at)(?: its| a| an| the)?(?: «L»)? ?(?:stationary points?|(local )?(maximum|minimum|stationary|least|greatest|turning)(?: values?| points?| height| profit| area| volume| cost)?)(?: of| for)?"#) {
            guard r.letter(g[1]) != nil else { return nil }
            givesX = true
            kind = ["least": "minimum", "greatest": "maximum", "maximum": "maximum", "minimum": "minimum"][g[6]]
            subject = r.letter(g[2]) ?? r.letter(g[4])
            isPlural = g[0].contains(" values ") || g[0].hasPrefix("values") || g[0].contains("points")
        }
        // "the value of v that minimises the cost"
        if !givesX, let g = r.take(#"(?:the )?(?:exact )?value of «L» (?:that|which|to) (?:will |would )?(minimise|maximise|minimize|maximize)s?(?: (?:the|its|this))?(?: «L»| (?:total |surface )?(area|volume|cost|profit|perimeter|height|temperature|length))(?: of [a-z]+(?: [a-z]+){0,2}?)?(?= [.,])"#) {
            guard r.letter(g[1]) != nil else { return nil }
            givesX = true
            kind = g[2].hasPrefix("min") ? "minimum" : "maximum"
            subject = r.letter(g[3])
            asked = g[4].isEmpty ? nil : g[4]
        }
        // "the number of items that minimises the cost", x being how many are made.
        var isCount = false
        if !givesX, has(#" (?:makes?|sells?|produces?|manufactures?|made|when|if) «L\d+» (?:[a-z]+ ){0,2}?[a-z]+s\b| «L\d+» (?:is|represents|denotes) the number of "#, r.whole), !has(#" (?:hundreds?|thousands?|millions?|dozens?|tens) "#, r.whole),
           let g = r.take(#"(?:(?:the )?number of|how many) [a-z]+(?: [a-z]+){0,2}? (?:(?:that |which )?(?:(?:must|should|needs? to) be |it (?:must|should|needs to) |they (?:must|should|need to) )?(?:made|sold|produced|make|sell|produce) (?:to |that |which )|that |which |to )(?:will |would )?(?:(minimise|maximise|minimize|maximize)s?|give?s? (?:the |a )?(minimum|least|lowest|maximum|greatest|highest))(?: (?:the|its|this))?(?: «L»| (?:total |daily |weekly |monthly |annual )?(cost|profit|revenue|income))(?: per [a-z]+)?(?= [.,])"#) {
            givesX = true; isCount = true
            kind = g[1].hasPrefix("min") || ["minimum", "least", "lowest"].contains(g[2]) ? "minimum" : "maximum"
            asked = g[3].isEmpty ? nil : g[3]
        }
        // "…and the minimum value of A"
        var alsoValue = false
        if givesX, let g = r.take(#"(?:and |, |hence |\. )+(?:hence )?(?:find |calculate |determine |state |work out )?(?:the )?(?:corresponding |(?:minimum|least|smallest)|(?:maximum|greatest|largest))? ?value of «L»(?= [.,])"#) {
            guard let name = r.letter(g[1]), subject == nil || name == subject, kind == nil || !has(kind == "minimum" ? "maximum|greatest|largest" : "minimum|least|smallest", g[0]) else { return nil }
            subject = name; alsoValue = true
        }
        // "…and the value of x for which it occurs"
        let alsoX = !givesX && r.take(#"(?:(?:and |, )+(?:find |state |write down )?(?:the )?|(?:find |state |write down )(?:the )?|(?:the )?(?=corresponding ))(?:corresponding )?value of «L»(?: (?:for|at) which (?:it|this)(?: (?:minimum|maximum))?(?: value| area| volume| profit| cost)? occurs| where it occurs| that gives (?:it|this)(?: value)?)?(?= [.,])"#) != nil
        // "the minimum surface area", where S is that.
        if !givesX, let g = r.take(#"(?:the |its )?(exact )?(?:(minimum|least|smallest|lowest)|(maximum|greatest|largest|highest)) (?:possible )?(?:value of (?:the )?)?((?:surface |total |cross sectional |daily |weekly |monthly |annual )?(?:area|volume|cost|profit|perimeter|population|temperature|mass|length|number|concentration|amount|depth|revenue|power|current))(?: of [a-z]+(?: [a-z]+){0,2}?)?(?= (?:[.,]|and) )"#) {
            wantsValue = true
            asked = g[4]
            if !g[1].isEmpty { r.isExact = true }
            kind = g[2].isEmpty ? "maximum" : "minimum"
        }
        for _ in 0..<3 {
            if let g = r.take(#"(?:the )?(two|three)(?= (?:stationary|turning) points)"#) { howMany = g[1] == "two" ? 2 : 3 }
            guard let g = r.take(#"(?:the |an? |its |any |all |both |each )*(local |possible |exact )?(stationary|turning|critical|minimum|maximum|min|max|least|greatest|largest|smallest)(?: possible)? (points?|values?|turning points?)(?: of| on| for)?"#) else { break }
            isLocal = isLocal || g[1].hasPrefix("local")
            if g[1].hasPrefix("exact") { r.isExact = true }
            let which = ["minimum": "minimum", "min": "minimum", "least": "minimum", "smallest": "minimum", "maximum": "maximum", "max": "maximum", "greatest": "maximum", "largest": "maximum"][g[2]]
            if let which { if let kind, kind != which { return nil }; kind = which }
            if g[3].hasPrefix("value") { wantsValue = true }
            if g[3].hasSuffix("s") { isPlural = true }
        }
        if wantsNature, has(" each (?:of )?(?:the |these |its )?(?:stationary|turning) ", r.whole) { isPlural = true }
        guard kind != nil || wantsValue || givesX || isPlural || has(" (?:maximum|minimum) (?:of|for|on) ", r.text) || has(" (?:stationary|turning|critical) ", r.whole) else { return nil }
        // "Find the maximum of y = 5 − 2x − x²."
        if kind == nil, !wantsValue, !givesX, let g = r.take(#"(?:the )?(maximum|minimum)(?= (?:of|for|on) (?:the )?curve\b)"#) { kind = g[1] }
        // Which letter is wanted.
        var part = ""
        if let g = r.take(#"(?:the )?(?:exact )?(?:(xcoordinates?|ycoordinates?)|values? of «L»|(coordinates))(?: of| at| for| (?:for|at) which| where)?"#) {
            if !g[1].isEmpty { part = String(g[1].prefix(1)) } else if g[3].isEmpty { part = r.letter(g[2]) ?? "?" } else { part = "both" }
        }
        r.take("points?"); r.take("(?:stationary|turning) points?"); r.take("both|all|any")
        guard let c = curve(&r), subject == nil || subject == c.y else { return nil }
        r.keepToWhereItIs(c)
        // "The minimum value of A", A being the curve's own letter.
        if wantsValue { for place in r.facts.indices { if case .letter(c.y) = r.facts[place], r.text.contains("«L\(place)»"), !r.used.contains(place) { r.use(place); r.text = r.text.replacingOccurrences(of: "«L\(place)»", with: "") } } }
        // (The greatest volume, when the formula's for the surface area, is another question.)
        if let asked { guard let place = r.facts.indices.first(where: { if case .letter(c.y) = r.facts[$0] { true } else { false } }), has("\\b\(asked.split(separator: " ").last!)(?: ,)?(?: of [a-z]+(?: [a-z]+){0,3})?(?: ,)? «L\(place)»", r.whole) else { return nil } }
        if case .slope(let slope) = c.shape {
            guard part == c.x || givesX || part == "x" || part.isEmpty && has(" xcoordinates? | values? ", r.whole), r.rounding == nil, !alsoValue, var roots = zeros(slope, c.x, within: r.ranges) else { return nil }
            if let kind {
                let bend = Calculus.differentiated(Simplify.run(slope), c.x)
                guard roots.allSatisfy({ abs(bend.substituting(c.x, with: $0).evaluate() ?? 0) > 1e-9 }) else { return nil }
                roots = roots.filter { (bend.substituting(c.x, with: $0).evaluate() ?? 0 > 0) == (kind == "minimum") }
                wantsNature = true
            }
            guard !roots.isEmpty, isPlural || roots.count == 1 else { return nil }
            var found = Found(question: c.written, steps: Calculus.solving(slope, c.x, roots.map { MathLine(.symbol(c.x), $0) }, "Put it equal to 0", "At a stationary point the gradient is zero."))
            answers(&found, roots, c.x, r)
            found.belongTogether = true
            if wantsNature {
                let second = Calculus.differentiated(Simplify.run(slope), c.x)
                let natures = roots.compactMap { root -> String? in
                    guard let bend = second.substituting(c.x, with: root).evaluate(), abs(bend) > 1e-9 else { return nil }
                    return bend > 0 ? "minimum" : "maximum"
                }
                guard natures.count == roots.count else { return nil }
                found.steps.append(Step("Maximum or minimum?", "Differentiate again and put \(c.x) in. Where \(c.name(order: 2)) is positive it's a minimum, and where it's negative a maximum.",
                                        [MathLine(.symbol(c.name(order: 2)), second)] + zip(roots, natures).map { MathLine(.symbol("\(c.x) = \(text($0))"), neat(second.substituting(c.x, with: $0)), relation: ":", suffix: $1) }))
                found.note = zip(roots, natures).map { "\(c.x) = \(Format.text($0)) is a \($1)" }.joined(separator: ", ") + "."
            }
            return found
        }
        // A length or a time isn't negative.
        if let unit = r.unit(of: c.x), !unit.contains("°"), !r.ranges.contains(where: { $0.letter == c.x }) { r.ranges.append(Range(letter: c.x, low: .zero)) }
        let isAnywhere = !r.ranges.contains { $0.letter == c.x && $0.high != nil }
        guard var (steps, all) = levels(c, r.ranges) else { return nil }
        // (The turning point of a quadratic is a GCSE question, done by completing the square, unless it asks for calculus.)
        if r.ranges.isEmpty, c.y == "y" || c.isUnnamed, !wantsNature, c.steps.isEmpty, !has("differentiat|deriv|gradient|stationary|calculus|«S|d[a-z]/d", r.whole), let body = c.body, let plain = Formulas.turning(body) { steps = plain }
        if case .at(let spots, _) = place(&r, c) {
            // "The curve has a stationary point at x = 2. Find its nature."
            guard wantsNature, part.isEmpty, spots.count == 1, let here = spots[0].x.evaluate(), let level = all.first(where: { abs(($0.x.evaluate() ?? .nan) - here) < 1e-9 }) else { return nil }
            return Found(question: c.written, answers: [MathLine(.symbol(level.nature))], steps: steps, note: "\(c.x) = \(Format.text(level.x)) is a \(level.nature).")
        }
        // The greatest value between two ends may be at an end.
        if wantsValue, let kind, !isLocal, part.isEmpty, let range = r.ranges.first(where: { $0.letter == c.x }), r.ranges.count == 1, range.isLowIn, range.isHighIn, let low = range.low, let high = range.high, let body = c.body {
            var places = all.map { ($0.x, $0.y) }
            for end in [low, high] where !places.contains(where: { abs(($0.0.evaluate() ?? .nan) - (end.evaluate() ?? 0)) < 1e-9 }) { places.append((end, neat(body.substituting(c.x, with: end)))) }
            guard places.allSatisfy({ $0.1.evaluate() != nil }), let best = places.max(by: { (a, b) in let (p, q) = (a.1.evaluate()!, b.1.evaluate()!); return kind == "maximum" ? p < q : p > q }) else { return nil }
            // (Looked at all along: 1/x between −1 and 1 has no greatest value.)
            guard let top = best.1.evaluate(), let a = low.evaluate(), let b = high.evaluate(), (0...2000).allSatisfy({ k in
                guard let y = body.evaluate([c.x: a + (b - a) * Double(k) / 2000]) else { return false }
                return kind == "maximum" ? y <= top + 1e-9 * max(1, abs(top)) : y >= top - 1e-9 * max(1, abs(top))
            }) else { return nil }
            var found = Found(question: c.written, steps: steps)
            found.steps.append(Step("Try the ends as well", "The \(kind == "maximum" ? "greatest" : "least") value is at a stationary point or at an end, so put both ends into \(c.place) too.", places.map { MathLine(.symbol("\(c.x) = \(text($0.0))"), shown($0.1), relation: ":") }))
            let (answer, near) = value(best.1, r)
            found.answers = [MathLine(.symbol(kind), answer, suffix: c.unit)]
            found.approximation = near
            if alsoX { found.answers.append(MathLine(.symbol(c.x), best.0)) }
            return found
        }
        guard !all.isEmpty else { return nil }
        if let howMany { guard all.count == howMany, kind == nil else { return nil } }
        if areBoth { guard kind == nil, Set(all.map(\.nature)) == ["maximum", "minimum"] else { return nil } }
        var chosen = all
        if let kind { chosen = all.filter { $0.nature == kind }; guard !chosen.isEmpty else { return nil } }
        if givesX { part = "x" }
        // One was asked for, and there are more: something in the question was missed.
        guard isPlural || chosen.count == 1 else { return nil }
        guard part.isEmpty || part == "both" || part == c.x || part == c.y || part == "x" && c.x != "y" || part == "y" else { return nil }
        let isUpDown = part == c.y || part == "y" || (wantsValue && part != c.x && part != "x" && part != "both")
        if wantsValue || givesX, let kind, !isLocal {
            // The least of all, not just the least nearby.
            // (The volume of a box grows without end past where there's a box, so for a named
            // quantity the turning point is what's meant.)
            let isQuantity = !c.isFunction && !c.isUnnamed && c.y != "y" && isAnywhere && (chosen.first?.x.evaluate() ?? 0) > 0
            guard chosen.count == 1, isQuantity || isExtreme(c, chosen[0], kind, r.ranges) else { return nil }
        }
        var found = Found(question: c.written, steps: steps)
        found.slope = slopes(c)
        let isX = part == c.x || (part == "x" && !isUpDown)
        if isX {
            // (So many items is a whole number.)
            if isCount { guard chosen.count == 1, let n = chosen[0].x.evaluate(), n > 0, abs(n - n.rounded()) < 1e-9 else { return nil } }
            answers(&found, chosen.map(\.x), c.x, r); found.belongTogether = true
            if alsoValue {
                guard chosen.count == 1, let kind, !r.isExact else { return nil }
                found.answers.append(MathLine(.symbol("\(kind) \(c.y)"), value(chosen[0].y, r).answer, suffix: c.unit))
                found.approximation = r.rounding == nil ? pairApproximation([(chosen[0].x, chosen[0].y)]).map { $0.filter { !"()".contains($0) } } : nil
            }
        } else if isUpDown {
            for level in chosen {
                let (answer, near) = value(level.y, r)
                if r.isExact, case .number(.real) = answer { return nil }
                found.answers.append(MathLine(.symbol(kind ?? "value"), answer, suffix: c.unit))
                if chosen.count == 1 { found.approximation = near }
                if alsoX {
                    found.answers.append(MathLine(.symbol(c.x), value(level.x, r).answer))
                    found.approximation = r.rounding == nil && chosen.count == 1 ? pairApproximation([(level.y, level.x)]).map { $0.filter { !"()".contains($0) } } : nil
                }
            }
        } else {
            guard r.rounding == nil, chosen.allSatisfy({ !hasLooseTrig($0.y) }) else { return nil }
            let points = chosen.map { ($0.x, $0.y) }
            found.answers = points.map { MathLine(pair($0.0, $0.1)) }
            found.approximation = pairApproximation(points)
        }
        guard isUpDown || !alsoX else { return nil }
        // (With y found that's the whole answer, unless which is a maximum and which a minimum is wanted, or there are some to choose from.)
        if !isX, !wantsNature, !areBoth, !alsoX, r.rounding == nil, kind == nil || all.count == 1, let k = found.steps.lastIndex(where: { $0.title.hasPrefix("Find ") && $0.explanation.hasPrefix("Put \(c.x) back") }) { found.steps[k].lines = found.answers }
        if !isUpDown || wantsNature {
            found.note = chosen.map { level in (isX ? "\(c.x) = \(Format.text(level.x))" : "(\(Format.text(level.x)), \(Format.text(level.y)))") + " is a \(level.nature)" }.joined(separator: ", ") + "."
        }
        found.plot = Engine.plot(of: [(c.isFunction || c.isUnnamed ? "f(\(c.x))" : c.y, c.body!)], marks: chosen.compactMap { $0.x.evaluate() })
        return found
    }

    /// Whether a maximum is the greatest value anywhere allowed, not only nearby.
    static func isExtreme(_ c: Curve, _ level: Level, _ kind: String, _ ranges: [Range]) -> Bool {
        guard let body = c.body, let best = level.y.evaluate() else { return false }
        let mine = ranges.filter { $0.letter == c.x }
        let low = mine.compactMap { $0.low?.evaluate() }.max() ?? -200, high = mine.compactMap { $0.high?.evaluate() }.min() ?? 200
        guard low < high else { return false }
        for k in 0...4000 {
            // (Close in as well as far out.)
            let t = low + (high - low) * Double(k) / 4000
            for x in [t, t / 40] where x >= low && x <= high && mine.allSatisfy({ $0.contains(x) }) {
                guard let y = body.evaluate([c.x: x]) else { continue }
                if kind == "maximum" ? y > best + 1e-9 * max(1, abs(best)) : y < best - 1e-9 * max(1, abs(best)) { return false }
            }
        }
        return true
    }

    // MARK: Points of inflection

    static func inflection(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.respect == nil, r.form == nil, r.terms.isEmpty, r.rounding == nil, let g = r.take(#"(?:the |a |its |any )*(points?) of inflection(?: of| on| for)?"#) else { return nil }
        var isX = r.take(#"(?:the )?(xcoordinates?)(?: of)?"#) != nil
        if !isX, let g = r.take(#"(?:the )?values? of «L»(?: (?:at|for) which| where)?"#) { isX = r.letter(g[1]) == "x"; guard isX else { return nil } }
        if !isX { r.take(#"(?:the )?(?:exact )?coordinates(?: of)?"#) }
        r.take("points?")
        guard let c = curve(&r), let body = c.body, body.symbols == [c.x], let (steps, slope) = derived(c) else { return nil }
        let second = Calculus.differentiated(Simplify.run(slope), c.x)
        guard let roots = zeros(second, c.x, within: r.ranges) else { return nil }
        // The curve has to bend the other way after it.
        let points = roots.compactMap { root -> (Expr, Expr)? in
            guard let x = root.evaluate(), let a = second.evaluate([c.x: x - 1e-3 * max(1, abs(x))]), let b = second.evaluate([c.x: x + 1e-3 * max(1, abs(x))]), a * b < 0 else { return nil }
            return (root, neat(body.substituting(c.x, with: root)))
        }
        guard !points.isEmpty, g[1] == "points" || points.count == 1, points.allSatisfy({ !hasLooseTrig($0.1) }) else { return nil }
        var found = Found(question: c.written, steps: steps)
        found.slope = slopes(c)
        found.steps += Calculus.working(slope, c.x, named: c.isUnnamed ? "d²y/d\(c.x)²" : c.name(order: 2), isAgain: true).steps
        found.steps += Calculus.solving(second, c.x, points.map { MathLine(.symbol(c.x), $0.0) }, "Put that equal to 0", "The curve changes the way it bends where the second derivative is zero and changes sign.")
        if isX { answers(&found, points.map(\.0), c.x, r); found.belongTogether = true; return found }
        found.steps.append(Step("Find y", "Put \(points.count == 1 ? "it" : "each") back into \(c.place), not into a derivative.", points.map { MathLine(pair($0.0, $0.1)) }))
        found.answers = points.map { MathLine(pair($0.0, $0.1)) }
        found.approximation = pairApproximation(points)
        return found
    }

    // MARK: Going up, going down

    static func changing(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.respect == nil, r.form == nil, r.terms.isEmpty, r.rounding == nil else { return nil }
        guard let g = r.take(#"(?:is |are |be )?(?:an? |strictly )*(increasing|decreasing|convex|concave)(?: functions?)?(?: of «L»)?"#) else { return nil }
        guard let asked = r.take(#"(?:the |all |exact |set |range |interval |of |possible )*(?:values? of «L»|(?:set|range|interval)(?: of)?(?: values)?(?: for «L»)?)(?: (?:for|in|on) which| where| such that| when)?"#) else { return nil }
        guard let c = curve(&r), let body = c.body ?? derived(c)?.slope, body.symbols == [c.x], let (steps, slope) = derived(c) else { return nil }
        if let k = Int(asked[1]), case .letter(let name) = r.facts[k], name != c.x { return nil }
        // "…for which y is decreasing"
        for place in r.facts.indices { if case .letter(let name) = r.facts[place], name == c.y, !r.used.contains(place) { r.use(place) } }
        if let k = Int(g[2]), case .letter(let name) = r.facts[k], name != c.x { return nil }
        r.keepToWhereItIs(c)
        let isBend = g[1].hasPrefix("con")
        let deciding = isBend ? Calculus.differentiated(Simplify.run(slope), c.x) : slope
        let isUp = g[1] == "increasing" || g[1] == "convex"
        let mine = r.ranges.filter { $0.letter == c.x }
        guard let roots = zeros(deciding, c.x, within: mine), mine.allSatisfy({ $0.not == nil }) || mine.count == 1 else { return nil }
        // A break in the curve, 1/x at 0, is an end as well.
        let bottom = Simplify.numeratorAndDenominator(Simplify.together(deciding)).1
        var ends = roots
        if bottom.contains(c.x) {
            guard let breaks = zeros(bottom, c.x, within: mine) else { return nil }
            ends += breaks
        }
        let range = mine.first { $0.not == nil }
        var marks: [Expr?] = [range?.low]
        marks += ends.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }.filter { e in range?.low?.evaluate() != e.evaluate() && range?.high?.evaluate() != e.evaluate() }.map { Optional($0) }
        marks.append(range?.high)
        var pieces: [(Expr?, Expr?)] = []
        for (a, b) in zip(marks, marks.dropFirst()) {
            let middle: Double = switch (a?.evaluate(), b?.evaluate()) {
            case (let a?, let b?): (a + b) / 2
            case (let a?, nil): a + 1
            case (nil, let b?): b - 1
            default: 0.123
            }
            guard let sign = deciding.evaluate([c.x: middle]) else {
                // (Nothing there: ln x left of 0.)
                continue
            }
            if (sign > 0) == isUp { pieces.append((a, b)) }
        }
        // ln x starts at 0 though nothing says so.
        guard !pieces.isEmpty, pieces.count <= 2, pieces.allSatisfy({ $0.0 != nil || $0.1 != nil }), pieces.allSatisfy({ low, high in
            let probe = low.flatMap { $0.evaluate() }.map { $0 + 1e-4 } ?? ((high?.evaluate() ?? 0) - 40)
            return body.evaluate([c.x: probe]) != nil && deciding.evaluate([c.x: probe]) != nil
        }) else { return nil }
        let x = Expr.symbol(c.x)
        var found = Found(question: c.written, steps: steps)
        found.slope = slopes(c)
        if isBend { found.steps += Calculus.working(slope, c.x, named: c.isUnnamed ? "d²y/d\(c.x)²" : c.name(order: 2), isAgain: true).steps }
        found.steps.append(Step(isBend ? "\(g[1] == "convex" ? "Convex" : "Concave") where that's \(isUp ? "positive" : "negative")" : "\(g[1].capitalizedFirst) where the gradient is \(isUp ? "positive" : "negative")", roots.isEmpty ? "" : "Find where it's zero, then try a value on each side to see its sign.",
                                [MathLine(parts: [deciding, .zero], relation: isUp ? ">" : "<")] + roots.map { MathLine(parts: [x, $0], relation: "=", suffix: "makes it 0") }))
        found.answers = pieces.map { low, high in
            switch (low, high) {
            case (let a?, let b?): MathLine(parts: [a, x, b], relation: "<")
            case (let a?, nil): MathLine(parts: [x, a], relation: ">")
            case (nil, let b?): MathLine(parts: [x, b], relation: "<")
            default: MathLine(x)
            }
        }
        found.belongTogether = false
        return found
    }
}

extension Differentiation.Placed {
    var isNowhere: Bool { if case .nowhere = self { true } else { false } }
}
