import Foundation

/// The phrases `GraphReader` knows, each made of others: a point can be the midpoint of a line, a line can be the one through that point.
extension GraphReader {
    // MARK: Sentences

    func take(_ sentence: [Token]) throws {
        t = sentence
        i = 0
        if let name = excluded() { wanted.append(.excluded(name)); return }
        if eat("qask") { try ask(); return }
        if eat("qsolve") {
            eat("equation")
            guard let raw = mathsHere, isCall(raw), Self.sides(raw) != nil else { throw Stuck() }
            i += 1
            wanted.append(.solve(raw, nil))
            guard isDone else { throw Stuck() }
            return
        }
        if eat("qwhere") {
            guard let place = attempt({ self.crossing(isAsked: true) }), isDone else { throw Stuck() }
            wanted.append(place)
            return
        }
        if eat("howmany") {
            if let pair = attempt({ () -> ShapePair? in self.eat("the"); let pair = self.meetingPair(); return self.isDone ? pair : nil }) { wanted.append(.number(.meetings(pair))); return }
            eat("curve"); eat("of")
            guard let graph = attempt({ self.curve(bare: true) }) ?? attempt({ self.equated() }) else { throw Stuck() }
            if eat("meets") { guard eat("x-axis") else { throw Stuck() } } else { eat("with") }
            guard isDone else { throw Stuck() }
            wanted.append(.number(.count(graph)))
            return
        }
        // "Explain why L does not pass through (1, 6)."
        if eat("explain") { guard see("why") else { throw Stuck() }; t[i] = .word("show") }
        if eat("describe") || (see("qask") && see(at: 1, "transformation") && { i += 1; return true }()) {
            eat("transformation", "how")
            // Of the graph that was said to become another.
            if isDone, let becomes, let becomesFrom { wanted.append(.transformation(becomesFrom, becomes)); return }
            if let from = attempt({ self.curve() }) {
                guard eat("becomes"), let to = curve(), isDone else { throw Stuck() }
                wanted.append(.transformation(from, to))
                return
            }
            guard eat("maps", "transforms", "takes", "from", "changes"), let from = curve(), eat("onto", "to", "into", "on"), let to = curve(), isDone else { throw Stuck() }
            wanted.append(.transformation(from, to))
            return
        }
        if see("is", "are", "does", "do", "qwhether", "show", "prove", "verify") {
            showing = see("show", "prove", "verify")
            i += 1
            guard let claim = attempt({ self.claim() }), isDone else { throw Stuck() }
            wanted.append(.check(claim))
            return
        }
        if describes() { return }
        // "The point C is such that …": what comes next says where it is.
        if t.count <= 3, case .word("is")? = t.last, t.contains(where: { if case .name = $0 { true } else { false } }) { return }
        while !isDone {
            eat("and")
            guard fact() else { throw Stuck() }
        }
        lastFact = t
    }

    /// "State the value of x that cannot be included in any domain of f": the name of the function.
    private func excluded() -> String? {
        let words = t.compactMap { if case .word(let word) = $0 { word } else { nil } }
        guard words.first == "qask", words.contains(where: { ["excluded", "exclude", "cannot", "undefined", "can't"].contains($0) }) else { return nil }
        let known: Set<String> = ["qask", "value", "values", "of", "must", "be", "excluded", "exclude", "cannot", "can't", "included", "in", "from", "any", "domain", "function", "is", "undefined", "for", "used", "put", "into", "needs", "to", "should", "not", "has", "with", "number", "input", "as", "an", "such"]
        guard words.allSatisfy({ known.contains($0) }) else { return nil }
        var name: String?
        for token in t {
            guard case .maths(let raw) = token else { if case .name = token { return nil }; continue }
            let head = Self.tight(raw)
            if let letter = head.first, rules[letter] != nil, head.count == 1 || head == "\(letter)(\(rules[letter]!.letter))" { guard name == nil || name == String(letter) else { return nil }; name = String(letter) }
            else if !rules.values.contains(where: { $0.letter == head }) { return nil }
        }
        return name ?? (rules.count == 1 ? rules.keys.first.map(String.init) : nil)
    }

    /// "The functions f and g are such that f(x) = 2x − 3 and g(x) = x² + 1", "f(x) = √x, x ≥ 0".
    private func describes() -> Bool {
        let filler: Set<String> = ["function", "functions", "is", "are", "defined", "by", "as", "here", "for", "all", "values", "value", "of", "real", "numbers", "and", "where", "two", "with", "domain", "three", "some", "such", "to", "be", "on", "any", "here"]
        var found: [(Character, Rule)] = [], limits: [String] = [], other: [String] = []
        for token in t {
            switch token {
            case .word(let word): guard filler.contains(word) else { return false }
            case .name, .stop: return false
            case .maths(let raw):
                if raw.count == 1, let name = raw.first, functions.contains(name) || raw == "x" { continue }
                // "g(x) = f(x + 3)", once f is known.
                if t.count == 1, let (left, right) = Self.sides(raw), isCall(right), let head = GraphWords.groups(#"^([a-z]) ?\( ?([a-z]) ?\)$"#, in: left), let name = head[1].first, rules[name] == nil {
                    var trace: [MathLine] = []
                    guard !GraphWords.has("(?<![a-z])" + head[1] + #" ?\("#, right), let body = value(right, &trace), body.symbols == [head[2]] else { return false }
                    found.append((name, Rule(letter: head[2], body: Self.tidy(body))))
                    continue
                }
                if let (left, right) = Self.sides(raw), let head = GraphWords.groups(#"^([a-zA-Z]) ?\( ?([a-zθ]) ?\)$"#, in: left), let name = head[1].first, functions.contains(name), rules[name] == nil,
                   !found.contains(where: { $0.0 == name }), !isCall(right) {
                    guard let body = Self.expression(right) else { return false }
                    // (f(x) = 5 where nothing has said what f is: an equation, and the rule wasn't read.)
                    guard body.contains(head[2]) || t.count == 1 else { return false }
                    found.append((name, Rule(letter: head[2], body: body)))
                } else if raw.contains(where: { "<>≤≥≠∈".contains($0) }) {
                    limits.append(raw)
                } else if Self.sides(raw) != nil, isCall(raw) {
                    other.append(raw)
                } else { return false }
            }
        }
        guard !found.isEmpty else {
            // "The functions f and g are such that": what they are comes next.
            if limits.isEmpty, other.isEmpty, t.contains(where: { $0 == .word("function") || $0 == .word("functions") }) { i = t.count; return true }
            // Only what x can be: "x > 0", said on its own.
            guard !limits.isEmpty, other.isEmpty, !rules.isEmpty else { return false }
            if wanted.isEmpty, rules.count == 1 { i = t.count; return limits.allSatisfy { limit($0, on: rules.keys.first!) } }
            for raw in limits {
                guard let (letter, low, high) = Self.range(raw) else { return false }
                self.limits[letter] = (low, high, false)
            }
            i = t.count
            return true
        }
        for (name, rule) in found { rules[name] = rule }
        for raw in limits { guard limit(raw, on: found.count == 1 ? found[0].0 : nil) else { return false } }
        said += other
        i = t.count
        return true
    }

    /// "x ≥ 0": which of two values the inverse gives.
    private func limit(_ raw: String, on name: Character?) -> Bool {
        let tight = Self.tight(raw)
        if tight.contains("≠") || tight.contains("∈") { return true }
        guard let (letter, low, high) = Self.range(raw) else { return false }
        // (Of two functions, which one it's said of isn't clear.)
        guard let name, rules[name] != nil else { limits[letter] = (low, high, false); return true }
        rules[name]?.low = low
        rules[name]?.written = Self.tight(raw)
        rules[name]?.high = high
        return true
    }

    /// "x ≥ 0", "0 < x < 5": the letter, and between what.
    static func range(_ raw: String) -> (String, Rational?, Rational?)? {
        let tight = tight(raw)
        func number(_ text: String) -> Rational? { expression(text).flatMap(rational) }
        if let found = GraphWords.groups(#"^(-?[\d./]+)[<≤]([a-z])[<≤](-?[\d./]+)$"#, in: tight), let a = number(found[1]), let b = number(found[3]) { return (found[2], a, b) }
        guard let found = GraphWords.groups(#"^([a-z])([<≤>≥])(-?[\d./]+)$"#, in: tight), let a = number(found[3]) else { return nil }
        return "<≤".contains(found[2]) ? (found[1], nil, a) : (found[1], a, nil)
    }

    /// "x² − 6x + 9 = 0", as the curve whose roots its solutions are.
    private func equated() -> CurveWords? {
        eat("equation")
        guard let raw = mathsHere, !isCall(raw), let equation = Self.equation(raw) else { return nil }
        let rule = Self.tidy(equation.left - equation.right)
        guard rule.symbols.contains("x"), !rule.contains("y"), !Self.isLinear(rule) else { return nil }
        i += 1
        return .equation(rule)
    }

    // MARK: Facts

    private func fact() -> Bool {
        attempt { () -> Bool? in
            // "f(3) = 19", "x = 4", "m = 3".
            guard let raw = self.mathsHere, let (left, right) = Self.sides(raw), Self.point(raw) == nil else { return nil }
            guard self.isCall(raw) || (left.count == 1 && Self.expression(right)?.symbols.isEmpty == true) else { return nil }
            if left == "y", self.isCall(raw) { return nil }
            self.i += 1
            guard self.isDone || self.see("and") || self.mathsHere != nil else { return nil }
            self.said.append(raw)
            return true
        } ?? attempt { self.nameHere != nil && self.see(at: 1, "is") && self.see(at: 2, "circle") && self.circle() != nil ? true : nil } ?? attempt { self.shapeFact() } ?? attempt { self.pointFact() } ?? attempt { self.namelessPoint() } ?? attempt { self.linesFact() } ?? attempt { self.numberFact() } ?? attempt { self.meetingFact() } ?? attempt { self.see("circle") && self.circle() != nil && self.isDone ? true : nil } ?? attempt { self.lineFact() } ?? attempt { self.curveFact() } ?? false
    }

    /// "ABCD is a rhombus", "Angle ABC = 90°".
    private func shapeFact() -> Bool? {
        if eat("angle") {
            guard let name = nameHere, name.count == 3 else { return nil }
            i += 1
            guard eat("rightangle") else { return nil }
            let c = name.map(String.init)
            say(c[1] + c[0], c[1] + c[2], isParallel: false)
            return true
        }
        // "AB is a diameter of a circle", "A(2, 3) and B(8, 11) are the ends of a diameter of a circle".
        if t.contains(.word("diameter")), let across = attempt({ () -> Ends? in
            self.eat("points", "point")
            guard let ends = self.ends(), self.eat("is", "are") else { return nil }
            if self.eat("ends") { guard self.eat("of") else { return nil } }
            return self.eat("diameter") ? ends : nil
        }) {
            var key = "#"
            if eat("of") { guard eat("circle") else { return nil }; if let name = nameHere, name.count == 1 { key = name; i += 1 } }
            circles[key] = CircleFacts(diameter: across)
            return true
        }
        // "Triangle ABC has vertices A(1, 1), B(4, 5) and C(8, 2)."
        if let shape = ["triangle", "rectangle", "square", "rhombus", "parallelogram", "kite", "quadrilateral"].first(where: { see($0) }), case .name(let name)? = peek(1), name.count >= 3, see(at: 2, "with"), see(at: 3, "corners") {
            i += 4
            eat("at")
            let c = name.map(String.init)
            var count = 0
            while let place = attempt({ () -> PointWords? in self.eat("and"); return self.point() }) {
                guard count < c.count else { return nil }
                if case .at = place { points[c[count]] = place } else if case .name(let own) = place, own != c[count] { return nil }
                count += 1
            }
            guard count == c.count else { return nil }
            return shape == "quadrilateral" || isShape(shape, c) ? true : nil
        }
        eat("shape", "quadrilateral")
        guard let name = nameHere, name.count == 3 || name.count == 4, see(at: 1, "is") else { return nil }
        i += 2
        guard case .word(let shape)? = peek() else { return nil }
        i += 1
        return isShape(shape, name.map(String.init)) ? true : nil
    }

    /// What's known of two sides, whichever way round they're named.
    private func say(_ one: String, _ other: String, isParallel: Bool) {
        for (a, b) in [(one, other), (other, one)] {
            var facts = sides[Self.side(a)] ?? LineFacts()
            if isParallel { facts.parallel.append(.key(Self.side(b))) } else { facts.perpendicular.append(.key(Self.side(b))) }
            sides[Self.side(a)] = facts
        }
    }

    /// AB and BA are one line.
    static func side(_ name: String) -> String { name.count == 2 && name.allSatisfy({ $0.isLetter }) ? String(name.sorted()) : name }

    /// What a shape's name says of its sides and its diagonals.
    private func isShape(_ shape: String, _ c: [String]) -> Bool {
        if shape == "triangle" { return c.count == 3 }
        guard c.count == 4, Set(c).count == 4, ["rectangle", "square", "rhombus", "parallelogram", "kite"].contains(shape) else { return false }
        if ["rectangle", "square"].contains(shape) { for k in 0..<4 { say(c[k] + c[(k + 1) % 4], c[(k + 1) % 4] + c[(k + 2) % 4], isParallel: false) } }
        if ["rhombus", "square", "kite"].contains(shape) { say(c[0] + c[2], c[1] + c[3], isParallel: false) }
        if shape != "kite" {
            say(c[0] + c[1], c[3] + c[2], isParallel: true); say(c[1] + c[2], c[0] + c[3], isParallel: true)
            diagonals = c
            // (They cut each other in half.)
            for (one, other) in [([c[0], c[2]], [c[1], c[3]]), ([c[1], c[3]], [c[0], c[2]])] {
                let key = Self.side(one[0] + one[1])
                var facts = sides[key] ?? LineFacts()
                facts.points.append(.middle(.two(.name(other[0]), .name(other[1]))))
                sides[key] = facts
            }
        }
        return true
    }

    /// What a point is, or that it's on a line.
    private func pointFact() -> Bool? {
        eat("coordinates"); eat("of")
        eat("points", "point")
        // "A, B and C are on a straight line."
        if let on = attempt({ () -> Bool? in
            var all: [PointWords] = []
            while let name = self.nameHere, name.count == 1 || (all.isEmpty && name.count <= 4) { all += name.map { .name(String($0)) }; self.i += 1; self.eat("and") }
            guard !all.isEmpty, self.eat("on") || (self.eat("is") && self.eat("on")) else { return nil }
            // ("P on C has x-coordinate 4": C can be a curve.)
            if let name = self.nameHere, self.curves[name]?.rule != nil { return nil }
            guard let line = self.line(nested: false) else { return nil }
            let key = self.commit(line)
            self.lines[key]?.points += all
            // "P lies on the line y = x + 1 and on the line 2x + y = 10."
            if self.see("and"), self.see(at: 1, "on") {
                self.i += 2
                guard let second = self.line(nested: false) else { return nil }
                self.lines[self.commit(second)]?.points += all
                return self.isDone ? true : nil
            }
            if all.count == 1, let name = Self.called(all[0]), self.points[name] == nil { self.eat("and"); self.halfPoint(name) }
            return true
        }) { return on }
        // "O is the origin", "A is (1, 2)", "A has coordinates (1, 2)".
        var names: [String] = []
        let start = i
        while let name = nameHere, name.count == 1, see(at: 1, "is", "are", "with", "and", "at") || (peek(1).map { if case .name = $0 { true } else { false } } ?? false) {
            names.append(name); i += 1
            if see("and"), case .name(let next)? = peek(1), next.count == 1 { i += 1 } else if nameHere != nil { continue } else { break }
        }
        // "A has x-coordinate 1", "P, with x-coordinate 4, is on C".
        if names.count == 1, points[names[0]] == nil, halfPoint(names[0]) {
            currentPoint = .name(names[0])
            if eat("on") || (eat("is") && eat("on")) { return isOn([.name(names[0])]) ? true : nil }
            return isDone || see("and") ? true : nil
        }
        // "P is the point on the line 2x + 3y = 12 with x-coordinate 3."
        if names.count == 1, points[names[0]] == nil, see("is"), see(at: 1, "point"), see(at: 2, "on") {
            i += 3
            guard isOn([.name(names[0])]), halfPoint(names[0]) else { return nil }
            currentPoint = .name(names[0])
            return isDone ? true : nil
        }
        if names.isEmpty || !see("is", "are", "with", "at") { names = []; i = start }
        if !names.isEmpty, eat("is", "are", "with", "at") {
            eat("at"); eat("the"); eat("points", "point"); eat("with"); eat("coordinates"); eat("of", "at", "is", "are")
            for (index, name) in names.enumerated() {
                if index > 0 { eat("and") }
                if see("on") { return nil }
                // (A point halfway along whose ends aren't both known says where the other end is.)
                if points[name] != nil, eat("midpoint") {
                    eat("of")
                    guard let ends = ends() else { return nil }
                    middles.append((.name(name), ends))
                    continue
                }
                guard let point = point() else { return nil }
                points[name] = point
                currentPoint = .name(name)
            }
            return isDone || see("and") || nameHere != nil || mathsHere != nil ? true : nil
        }
        // "The midpoint of AB is (1, 5)."
        if see("midpoint") {
            i += 1
            guard eat("of", "between"), let ends = ends(), eat("is", "with", "at") else { return nil }
            eat("at", "with"); eat("coordinates", "point")
            guard let middle = point() else { return nil }
            middles.append((middle, ends))
            return true
        }
        // "(1, 5) is the midpoint of AB."
        if let first = point() {
            currentPoint = first
            if see("becomes") { return becomesPoint(first) ? true : nil }
            // "Point A(2, 5) is reflected in the x-axis."
            if see("is"), see(at: 1, "translated", "reflected") {
                i += 1
                guard let way = way() else { return nil }
                let end = PointWords.shifted(first, across: way.across, up: way.up, mirror: way.mirror)
                if eat("becoming", "to") { eat("point"); guard let name = nameHere, name.count == 1 else { return nil }; i += 1; points[name] = end }
                moves = (first, end)
                return isDone ? true : nil
            }
            if eat("is"), eat("midpoint") {
                eat("of")
                guard let ends = ends() else { return nil }
                middles.append((first, ends))
                return true
            }
            var all = [first]
            while let next = attempt({ () -> PointWords? in self.eat("and"); return self.point() }) { all.append(next) }
            eat("both", "all")
            // "A(1, 2), B(3, 5) and C(4, k) are the vertices of a triangle."
            if all.count >= 3, eat("are"), eat("corners") {
                guard eat("of"), case .word(let shape)? = peek() else { return nil }
                i += 1
                var corners = all.compactMap { if case .name(let name) = $0 { name } else { nil } }
                if let name = nameHere, name.count == all.count { i += 1; corners = name.map(String.init) }
                return isShape(shape, corners) ? true : nil
            }
            if eat("on") {
                if let key = attempt({ self.see("circle") || (self.nameHere.map { self.circles[$0] != nil } ?? false) ? self.circle() : nil }) {
                    if circles[key]?.equation != nil { onCircles += all.map { ($0, key) } } else if circles[key]?.radius == nil, circles[key]?.through == nil, all.count == 1 { circles[key]?.through = all[0] } else { return nil }
                    return true
                }
                guard isOn(all) else { return nil }
                // "… on the line y = x + 1 and on the line 2x + y = 10."
                if see("and"), see(at: 1, "on") { i += 2; guard isOn(all) else { return nil } }
                if all.count == 1, case .name(let name) = first, points[name] == nil {
                    let start = i
                    eat("and")
                    if !halfPoint(name) { i = start }
                }
                if see("becomes") { return all.count == 1 && becomesPoint(all[0]) ? true : nil }
                return true
            }
            // "Here are the points A(1, 2) and B(3, 4)."
            return isDone && all.count > 0 && points.count >= all.count ? true : nil
        }
        return nil
    }

    /// The line or curve that comes next, with these points on it.
    private func isOn(_ all: [PointWords]) -> Bool {
        let isCurve = nameHere.map { curves[$0]?.rule != nil } ?? false
        if !isCurve, let line = attempt({ self.line(nested: false) }) { let key = commit(line); lines[key]?.points += all; return true }
        guard let curve = curve(), let key = commit(curve) else { return false }
        curves[key]?.points += all
        return true
    }

    /// "… with x-coordinate 4": how much is said of where a point is.
    @discardableResult private func halfPoint(_ name: String) -> Bool {
        attempt { () -> Bool? in
            self.eat("with")
            guard let axis = ["x", "y"].first(where: { self.eat("\($0)-coordinate", "\($0)-value") }) else { return nil }
            self.eat("of", "is")
            guard let raw = self.mathsHere, Self.point(raw) == nil, let value = self.number(), self.halfKnown[name] == nil else { return nil }
            self.halfKnown[name] = (axis, value)
            return true
        } ?? false
    }

    /// "The point with x-coordinate 3 is on the line y = 4x − 5", "A point on the line y = 3x − 2 has y-coordinate 13": one that
    /// isn't given a name.
    private func namelessPoint() -> Bool? {
        let name = "?"
        eat("point")
        guard points[name] == nil, halfKnown[name] == nil else { return nil }
        halfPoint(name)
        guard eat("on") else { return nil }
        guard isOn([.name(name)]) else { return nil }
        if halfKnown[name] == nil { halfPoint(name) }
        guard halfKnown[name] != nil, isDone else { return nil }
        currentPoint = .name(name)
        return true
    }

    /// "… is mapped to the point P on the graph of y = −f(x + 3)": what a point is called where it ends up.
    private func becomesPoint(_ from: PointWords) -> Bool {
        guard eat("becomes") else { return false }
        eat("point")
        guard let name = nameHere, name.count == 1 else { return false }
        i += 1
        var graph = becomes
        if eat("on") { guard let found = curve() else { return false }; graph = found }
        guard let graph else { return false }
        points[name] = .image(from, graph)
        return true
    }

    /// Two lines said to be parallel or perpendicular.
    private func linesFact() -> Bool? {
        // "The two lines meet at C."
        if lines.count == 2, attempt({ self.eat("two"); return self.eat("lines") && self.eat("meets") && self.eat("at") ? true : nil }) != nil {
            eat("point")
            guard let name = nameHere, name.count == 1, points[name] == nil else { return nil }
            let keys = lines.keys.sorted()
            i += 1
            points[name] = .meeting(.key(keys[0]), .key(keys[1]))
            return true
        }
        guard eat("lines") || see("line", "aline") || mathsHere != nil || nameHere != nil, let first = line(nested: true) else { return nil }
        guard eat("and"), let second = line(nested: true) else { return nil }
        if eat("meets") {
            guard eat("at") else { return nil }
            eat("point")
            guard let name = nameHere, name.count == 1 else { return nil }
            i += 1
            points[name] = .meeting(.key(commit(first)), .key(commit(second)))
            return true
        }
        guard eat("is", "are"), see("parallel", "perpendicular") else { return nil }
        let isParallel = see("parallel")
        i += 1
        if eat("to") { guard eat("each"), eat("other") else { return nil } }
        relations.append((.key(commit(first)), .key(commit(second)), isParallel))
        return true
    }

    /// "The gradient of line L is 3", "the distance between A and B is 5".
    private func numberFact() -> Bool? {
        if eat("equation") {
            guard eat("of") else { return nil }
            guard let line = attempt({ self.line(nested: true) }) else { return nil }
            if isDone, case .facts(let facts) = line, facts.equation != nil { commit(line); return true }
            if eat("is"), let raw = mathsHere, let equation = self.lineEquation(raw), Self.isLine(equation) {
                i += 1
                let key = commit(line)
                lines[key]?.equation = equation
                return true
            }
            return nil
        }
        guard case .word(let word)? = peek(), ["gradient", "gradients", "y-intercept", "x-intercept", "distance", "length", "x-coordinate", "y-coordinate"].contains(word), let first = number(), eat("is", "of") else { return nil }
        guard let second = number() else { return nil }
        // "The x-coordinate of P is 5": with what P's on, that says where it is.
        for (axis, words) in [("x", first), ("y", first)] {
            let point: PointWords? = switch words { case .across(let of) where axis == "x": of; case .up(let of) where axis == "y": of; default: nil }
            if case .name(let name)? = point, points[name] == nil, halfKnown[name] == nil { halfKnown[name] = (axis, second); return true }
        }
        // "The gradient of a line is 4": a line that hasn't been spoken of before.
        if case .gradient(.facts(let facts)) = first, facts.isEmpty { lines[commit(.facts(facts))]?.gradient = second; return true }
        switch first { case .gradient(.key(let key)), .yCut(.key(let key)): if lines[key] == nil { commit(.key(key)) }; default: break }
        if case .gradient(.key(let key)) = first, lines[key]?.gradient == nil { lines[key]?.gradient = second; return true }
        if case .yCut(.key(let key)) = first, lines[key]?.yCut == nil { lines[key]?.yCut = second; return true }
        equalities.append((first, second))
        return true
    }

    private func lineFact() -> Bool? {
        // (y = 3x + 2 and nothing else in the sentence.)
        guard let found = line(nested: false) else { return nil }
        let key = commit(found)
        // Moved: "The line y = 3x + 2 is translated 4 units up."
        if see("is"), see(at: 1, "translated", "reflected"), let rule = lines[key]?.equation.flatMap(Self.curveRule) { return movement(rule, nil) ? true : nil }
        while true {
            let start = i
            eat("and"); eat("it"); eat("with")
            guard meets(key) else { i = start; break }
        }
        return isDone || see("and") ? true : nil
    }

    /// "… crosses the x-axis at A and the y-axis at B", "… meets the axes at A and B".
    private func meets(_ key: String) -> Bool {
        guard eat("meets") || see("x-axis", "y-axis") else { return false }
        func at() -> Bool { eat("at") }
        if eat("axes") {
            guard at() else { return false }
            eat("points", "point")
            guard let a = nameHere, a.count <= 2 else { return false }
            i += 1; eat("and")
            var names = a.map(String.init)
            if names.count == 1 { guard let b = nameHere, b.count == 1 else { return false }; names.append(b); i += 1 }
            points[names[0]] = .meeting(.key(key), .axis("x"))
            points[names[1]] = .meeting(.key(key), .axis("y"))
            eitherWay = Set(names)
            return true
        }
        for axis in ["x", "y"] where eat("\(axis)-axis") {
            guard at() else { return false }
            eat("points", "point")
            if let name = nameHere, name.count == 1 { i += 1; points[name] = .meeting(.key(key), .axis(axis)); return true }
            if let raw = mathsHere, let place = Self.point(raw) {
                i += 1
                if let name = place.name { points[name] = .at(place.x, place.y) }
                lines[key]?.points.append(.at(place.x, place.y))
                return true
            }
            // "… at x = 4".
            if let raw = mathsHere, let (letter, right) = Self.sides(raw), letter == (axis == "x" ? "x" : "y"), Self.expression(right) != nil {
                i += 1
                if axis == "y" { lines[key]?.yCut = .value(right) } else { lines[key]?.xCut = .value(right) }
                return true
            }
            guard let value = number() else { return false }
            if axis == "y" { lines[key]?.yCut = value } else { lines[key]?.xCut = value }
            return true
        }
        guard let other = attempt({ self.line(nested: true) }), at() else { return false }
        eat("point", "points")
        guard let name = nameHere, name.count == 1 else { return false }
        i += 1
        points[name] = .meeting(.key(key), other)
        return true
    }

    /// Puts what's said about a line with what's known of it, and says what it's kept under.
    @discardableResult func commit(_ line: LineWords) -> String {
        switch line {
        case .key(let key):
            if lines[key] == nil { lines[key] = facts(of: line) ?? LineFacts() }
            return key
        case .axis(let axis):
            let key = "\(axis)-axis"
            lines[key] = LineFacts(equation: Equation(left: .symbol(axis == "x" ? "y" : "x"), right: .zero))
            return key
        case .facts(let facts):
            let key = "#\(lines.count)"
            lines[key] = facts
            currentLine = key
            return key
        }
    }

    // MARK: Lines

    /// (y = f(x) isn't y = fx.)
    private func lineEquation(_ raw: String) -> Equation? { isCall(raw) ? nil : Self.equation(raw) }

    /// A line, however it's described. Inside another phrase only as much is taken as says which way it goes:
    /// "perpendicular to the line through A and B, and passes through C" is a line through C.
    func line(nested: Bool) -> LineWords? {
        attempt { () -> LineWords? in
            var facts = LineFacts(), key: String?, isNew = false
            if let raw = self.mathsHere {
                guard let equation = self.lineEquation(raw), Self.isLine(equation, alone: !nested) else { return nil }
                self.i += 1
                facts.equation = equation
                if nested { return .facts(facts) }
            } else if self.see("x-axis", "y-axis") {
                let axis = self.see("x-axis") ? "x" : "y"
                self.i += 1
                return .axis(axis)
            } else if self.see("perpendicular"), self.see(at: 1, "bisector") {
                self.i += 2; self.eat("of")
                guard let ends = self.ends() else { return nil }
                facts.bisects = ends
            } else if self.see("radius"), self.see(at: 1, "from", "to") {
                // "the radius from the centre of x² + y² = 29 to the point (5, 2)": the line between them.
                self.i += 1
                var key: String?
                if self.eat("from") { guard self.eat("centre", "center") else { return nil }; if self.eat("of") { key = self.circle() } }
                if key == nil, self.circles.count == 1 { key = self.circles.keys.first }
                guard let key, self.eat("to"), { self.eat("point"); return true }(), let end = self.point() else { return nil }
                facts.points = [.centre(key), end]
            } else if self.eat("tangent") {
                guard let touch = self.touching() else { return nil }
                facts.touches = touch
            } else if let name = self.nameHere {
                self.i += 1
                if name.count == 2, !name.hasPrefix("L") || !name.dropFirst().allSatisfy(\.isNumber) {
                    key = Self.side(name)
                    if nested { return .key(key!) }
                    if self.lines[key!] == nil { facts.points = name.map { .name(String($0)) } }
                } else {
                    guard name.count == 1 || name.hasPrefix("L") else { return nil }
                    // "L1: y = 3x + 2".
                    if self.see(":"), case .maths(let raw)? = self.peek(1), let equation = self.lineEquation(raw), Self.isLine(equation) {
                        self.i += 2
                        self.lines[name, default: LineFacts()].equation = equation
                        if nested { return .key(name) }
                    }
                    if !nested, self.lines[name] == nil {
                        // A letter on its own is a line only where what's said of it is said of lines.
                        var j = 0
                        while self.see(at: j, "is", "with", "and") { j += 1 }
                        guard self.see(at: j, "gradient", "perpendicular", "parallel", "through", "joining", "equation", "y-intercept") else { return nil }
                    }
                    key = name
                }
            } else if self.eat("it") {
                guard let current = self.currentLine else { return nil }
                key = current
            } else if self.see("line", "aline", "new", "curve", "acurve") {
                // (The graph of y = 2x + 3 is a line too.)
                if self.see("curve", "acurve") {
                    var j = 1
                    while self.see(at: j, "with", "equation", "of", "is") { j += 1 }
                    guard case .maths(let raw)? = self.peek(j), let equation = self.lineEquation(raw), Self.isLine(equation, alone: true) else { return nil }
                    self.i += j + 1
                    facts.equation = equation
                    if nested { return .facts(facts) }
                } else {
                    if self.eat("new") { guard self.eat("line") else { return nil }; return self.lines["new"] == nil ? nil : .key("new") }
                    isNew = self.eat("aline")
                    if !isNew { self.eat("line") }
                    if let name = self.nameHere, name.count <= 2 {
                        self.i += 1
                        if name.count == 2, !name.dropFirst().allSatisfy(\.isNumber) { facts.points = name.map { .name(String($0)) } }
                        key = Self.side(name)
                    } else if let raw = self.mathsHere, raw.count == 1, "lmnpqrst".contains(raw) {
                        self.i += 1
                        key = raw
                    }
                }
            } else { return nil }
            if nested, key != nil { return .key(key!) }
            let isBare = facts.isEmpty
            // ("The line y = 7 − 2x crosses …" after another line's equation is a second line.)
            let isAnother = self.currentLine.flatMap { self.lines[$0]?.equation } != nil && (self.mathsHere.flatMap { self.lineEquation($0) }.map { Self.isLine($0) } ?? false)
            if key == nil, isBare, !isNew, !nested, !isAnother, let current = self.currentLine, self.isStating { key = current }
            if let key, let known = self.lines[key] { facts = known }
            let before = self.i
            while !(nested && facts.hasDirection), self.adds(to: &facts) {}
            if let key {
                // Nothing said of a line that nothing's known of: it isn't a line's name.
                if self.lines[key] == nil, facts.isEmpty { self.lines[key] = LineFacts() }
                self.lines[key] = facts
                self.currentLine = key
                return .key(key)
            }
            // "the line" is the one being talked of, where there is one.
            if self.i == before, isBare, !isNew, let current = self.currentLine { return .key(current) }
            return .facts(facts)
        }
    }

    /// Whether the sentence says something, rather than asking.
    private var isStating: Bool { if case .word(let word)? = t.first { return !["qask", "qwhere", "qwhether", "is", "are", "does", "do", "show"].contains(word) }; return true }

    /// "to the circle x² + y² = 25 at the point (3, 4)", from where the circle and the point come.
    private func touching() -> (circle: String, at: PointWords)? {
        // "The tangent at P", with only one circle there.
        if circles.count == 1, let key = circles.keys.first, let place = attempt({ self.eat("at") ? { self.eat("point"); return self.point() }() : nil }) { return (key, place) }
        guard eat("to"), let key = circle(), eat("at"), let point = point() else { return nil }
        return (key, point)
    }

    func circle() -> String? {
        if let raw = mathsHere, let equation = Self.equation(raw), raw.contains("y"), raw.contains("x"), PolynomialForm(equation.left - equation.right, in: "y")?.degree == 2 {
            i += 1
            circles["#"] = CircleFacts(equation: equation)
            return "#"
        }
        var key = "#"
        // "The tangent to C at P", where C is a circle, and "L is the circle with equation …".
        if let name = nameHere, circles[name] != nil, !see(at: 1, "is") { i += 1; return name }
        if let name = nameHere, name.count == 1, see(at: 1, "is"), see(at: 2, "circle") { i += 2; key = name }
        guard eat("circle") else { return nil }
        if key == "#", let name = nameHere, name.count == 1 { i += 1; key = name }
        let start = i
        eat("with"); eat("equation"); eat("of", "is")
        if let raw = mathsHere, let equation = Self.equation(raw) { i += 1; circles[key] = CircleFacts(equation: equation); return key }
        i = start
        eat("with")
        if eat("centre", "center") {
            eat("at"); eat("of")
            if let centre = point() {
                var facts = CircleFacts(centre: centre)
                let after = i
                eat("and"); eat("with")
                if eat("radius") { eat("of"); if let radius = number() { facts.radius = radius } else { i = after } }
                else if eat("diameter") { eat("of"); if let across = number() { facts.radius = .scaled(Rational.make(1, 2)!, across, "Halve the diameter") } else { i = after } }
                else if eat("through") { eat("point"); if let place = point() { facts.through = place } else { i = after } }
                else { i = after }
                circles[key] = facts
                return key
            }
        }
        if eat("radius") {
            eat("of")
            if let radius = number(), eat("and") || !isDone, { eat("with"); return true }(), eat("centre", "center"), { eat("at", "of"); return true }(), let centre = point() {
                circles[key] = CircleFacts(centre: centre, radius: radius)
                return key
            }
        }
        i = start
        return circles[key] == nil ? nil : key
    }

    /// One more thing said of a line: which way it goes, what it goes through.
    private func adds(to facts: inout LineFacts) -> Bool {
        let start = i
        eat("and"); eat("it"); eat("is"); eat("with", "of"); eat("line")
        if eat("equation") {
            eat("of", "is")
            guard let raw = mathsHere, let equation = self.lineEquation(raw), Self.isLine(equation), facts.equation == nil else { i = start; return false }
            i += 1; facts.equation = equation
            return true
        }
        if let raw = mathsHere, facts.isEmpty, i > 0, let equation = self.lineEquation(raw), Self.isLine(equation) { i += 1; facts.equation = equation; return true }
        if see("gradient") {
            i += 1; eat("of", "is")
            if facts.gradient == nil, let value = number(ofLine: true) { facts.gradient = value; return true }
        } else if see("y-intercept", "x-intercept") {
            let isY = see("y-intercept")
            i += 1; eat("of", "is"); eat("at")
            var value: NumberWords?
            if let raw = mathsHere, let place = Self.point(raw) { i += 1; facts.points.append(.at(place.x, place.y)); return true }
            value = number()
            if let value { if isY { facts.yCut = value } else { facts.xCut = value }; return true }
        } else if eat("samecut") {
            if let other = line(nested: true) { facts.yCut = .yCut(other); return true }
        } else if see("parallel", "perpendicular") {
            let isParallel = see("parallel")
            i += 1
            if eat("to"), let other = line(nested: true) { if isParallel { facts.parallel.append(other) } else { facts.perpendicular.append(other) }; return true }
        } else if eat("through") {
            eat("both"); eat("points", "point"); if see("with"), see(at: 1, "coordinates") { i += 2 } else { eat("coordinates", "at") }
            if let first = point() {
                facts.points.append(first)
                while true {
                    let here = i
                    eat("and"); eat("through"); eat("point")
                    guard let next = point() else { i = here; break }
                    // "through (1, 2) and A is …": the next thing said, not another point.
                    // ("The gradient of the line through A and B is 4": that's the gradient.)
                    if see("is", "on"), !{ if case .maths(let raw)? = peek(1) { return raw.contains("=") || Self.point(raw) == nil }; return false }() { i = here; break }
                    facts.points.append(next)
                }
                return true
            }
        } else if see("joining", "between", "from", "ends") {
            i += 1; eat("at")
            if case .two(let first, let second)? = meetingEnds() { facts.points += [first, second]; return true }
            eat("points", "point")
            if let first = point(), eat("and", "to"), { eat("point"); return true }(), let second = point() { facts.points += [first, second]; return true }
        } else if eat("tangent") {
            if let touch = touching() { facts.touches = touch; return true }
        } else if see("meets"), see(at: 1, "x-axis", "y-axis"), see(at: 2, "at") {
            // "… parallel to L which crosses the y-axis at (0, −4)"
            let isY = see(at: 1, "y-axis")
            i += 3; eat("points", "point")
            if let raw = mathsHere, let place = Self.point(raw), place.name == nil { i += 1; facts.points.append(.at(place.x, place.y)); return true }
            if mathsHere != nil, let value = number() { if isY { facts.yCut = value } else { facts.xCut = value }; return true }
        }
        i = start
        return false
    }

    /// The two ends of a line: "AB", "the line joining (2, 5) and (8, 11)", "(2, 5) and (8, 11)".
    func ends() -> Ends? {
        attempt { () -> Ends? in
            if let name = self.nameHere, name.count == 2 { self.i += 1; return .two(.name(String(name.first!)), .name(String(name.last!))) }
            if self.see("line") {
                if case .name(let name)? = self.peek(1), name.count == 2 { self.i += 2; return .two(.name(String(name.first!)), .name(String(name.last!))) }
                return self.line(nested: false).map { .line($0) }
            }
            self.eat("joining", "between")
            if let ends = self.meetingEnds() { return ends }
            self.eat("points", "point")
            guard let first = self.point(), self.eat("and", "to"), let second = self.point() else { return nil }
            return .two(first, second)
        }
    }

    // MARK: Points

    func point() -> PointWords? {
        attempt { () -> PointWords? in
            if let raw = self.mathsHere, let place = Self.point(raw) {
                self.i += 1
                if let name = place.name { self.points[name] = .at(place.x, place.y); return .name(name) }
                return .at(place.x, place.y)
            }
            if self.eat("origin") { return .at(.zero, .zero) }
            if let name = self.nameHere {
                guard name.count == 1 else { return nil }
                self.i += 1
                // "A with coordinates (1, 2)", "A at (1, 2)", inside a longer phrase.
                let start = self.i
                self.eat("with")
                if self.eat("coordinates") || self.eat("at"), let raw = self.mathsHere, let place = Self.point(raw), place.name == nil {
                    self.i += 1
                    self.points[name] = .at(place.x, place.y)
                } else { self.i = start }
                return .name(name)
            }
            if self.eat("midpoint") {
                self.eat("of", "between")
                if self.isDone { return self.currentLine.map { .middle(.line(.key($0))) } }
                return self.ends().map { .middle($0) }
            }
            self.eat("new")
            if self.see("turningpoint", "minpoint", "maxpoint") {
                let isNew = self.i > 0 && self.t[self.i - 1] == .word("new")
                let least: Bool? = self.see("turningpoint") ? nil : self.see("minpoint")
                self.i += 1
                if isNew { return .turning(.named("new"), isLeast: least) }
                if self.eat("of", "on") { return self.curve(bare: true).map { .turning($0, isLeast: least) } }
                return .turning(.current, isLeast: least)
            }
            if self.eat("centre", "center") {
                if self.isDone || self.see("and"), self.circles.count == 1, let key = self.circles.keys.first { return .centre(key) }
                self.eat("of"); return self.circle().map { .centre($0) }
            }
            if self.eat("intersection") {
                self.eat("of", "between"); self.eat("lines", "both"); self.eat("two")
                if self.isDone, self.lines.count == 2 { let keys = self.lines.keys.sorted(); return .meeting(.key(keys[0]), .key(keys[1])) }
                guard let first = self.line(nested: true), self.eat("and", "with"), let second = self.line(nested: true) else { return nil }
                return .meeting(first, second)
            }
            if self.see("pointwhere") {
                self.i += 1
                guard case .points(let found)? = self.crossing(isAsked: false), found.count == 1 else { return nil }
                return found[0]
            }
            if self.eat("image") {
                self.eat("of")
                var from = self.currentPoint
                if self.see("point"), !(self.peek(1).map { if case .maths = $0 { true } else { false } } ?? false) { self.i += 1 } else if let named = self.point() { from = named }
                guard let from else { return nil }
                if let graph = self.attempt({ self.eat("on", "under", "after") ? self.curve() : nil }) { return .image(from, graph) }
                if self.eat("under", "after") { self.eat("translated", "reflected") }
                guard self.isDone || self.see("and") else { return nil }
                if let moves = self.moves { return Self.called(moves.from) == Self.called(from) ? moves.to : nil }
                return self.curves["new"]?.moved != nil ? .image(from, .named("new")) : self.becomes.map { .image(from, $0) }
            }
            if self.eat("point", "coordinates") {
                self.eat("of"); self.eat("with"); self.eat("coordinates")
                if let named = self.point() { return named }
                return self.currentPoint
            }
            return nil
        }
    }

    static func called(_ point: PointWords) -> String? {
        switch point {
        case .name(let name): name
        case .at(let x, let y): written(Point(x: x, y: y))
        default: nil
        }
    }

    /// "the line y = 2x − 8 crosses the y-axis", for where.
    private func crossing(isAsked: Bool) -> Wanted? {
        if eat("lines") {
            if see("meets"), lines.count == 2 { i += 1; let keys = lines.keys.sorted(); return .points([.meeting(.key(keys[0]), .key(keys[1]))]) }
            guard let first = line(nested: true), eat("and"), let second = line(nested: true), eat("meets") else { return nil }
            return .points([.meeting(first, second)])
        }
        if let first = attempt({ self.line(nested: true) }) {
            if eat("and") { guard let second = line(nested: true), eat("meets") else { return nil }; eat("each"); eat("other"); return .points([.meeting(first, second)]) }
            guard eat("meets") else { return nil }
            if eat("axes") { return .points([.meeting(first, .axis("x")), .meeting(first, .axis("y"))]) }
            guard let second = line(nested: true) else { return nil }
            return .points([.meeting(first, second)])
        }
        guard let graph = curve(), eat("meets") else { return nil }
        if eat("x-axis") { return .roots(graph, asPoints: true) }
        if eat("y-axis") { return .points([.height(graph)]) }
        if eat("axes") { return .onAxes(graph) }
        return nil
    }

    // MARK: Curves

    /// `bare`: an expression without "y =" will do ("the minimum value of x² − 4x + 9").
    func curve(bare: Bool = false) -> CurveWords? {
        attempt { () -> CurveWords? in
            func rule(_ raw: String) -> CurveWords? {
                if let moved = self.moved(raw) { return .moved(moved) }
                if self.isCall(raw) {
                    // "y = f(x) + 3", "f(x)", with f given.
                    let body = Self.sides(raw).map { $0.0 == "y" ? $0.1 : ($0.1 == "y" ? $0.0 : "") } ?? raw
                    var lines: [MathLine] = []
                    return body.isEmpty ? nil : self.value(body, &lines).map { .equation($0) }
                }
                if let equation = Self.equation(raw) { return Self.curveRule(equation).flatMap { Self.isLinear($0) && !bare ? nil : .equation($0) } }
                guard bare, let expr = Self.expression(raw), expr.contains("x"), !expr.contains("y"), !Self.isLinear(expr) else { return nil }
                return .equation(expr)
            }
            if self.eat("new") { guard self.eat("curve", "equation", "turningpoint") else { return nil }; return .named("new") }
            if self.eat("it") { return .current }
            if let name = self.nameHere, self.curves[name]?.rule != nil { self.i += 1; return .named(name) }
            self.eat("expression")
            if let raw = self.mathsHere { if bare, raw == "y" { self.i += 1; return .current }; guard let found = rule(raw) else { return nil }; self.i += 1; return found }
            guard self.eat("curve", "acurve", "function") else { return nil }
            var name: String?
            if let found = self.nameHere, found.count == 1 { self.i += 1; name = found }
            let start = self.i
            self.eat("with"); self.eat("equation"); self.eat("of", "is")
            if let raw = self.mathsHere {
                if raw.count == 1, let letter = raw.first, let known = self.rules[letter] { self.i += 1; return .equation(known.body) }
                if let found = rule(raw) {
                    self.i += 1
                    if let name, case .equation(let expr) = found { self.curves[name] = CurveFacts(rule: expr); return .named(name) }
                    return found
                }
            }
            self.i = start
            if let name { if self.curves[name] == nil { self.curves[name] = CurveFacts() }; return .named(name) }
            return .current
        }
    }

    /// What a curve is kept under, so that more can be said of it.
    @discardableResult func commit(_ curve: CurveWords) -> String? {
        switch curve {
        case .current:
            if currentCurve == nil { currentCurve = "#0"; curves["#0"] = CurveFacts() }
        case .named(let name): currentCurve = name
        case .equation(let rule):
            let key = "#\(curves.count)"
            curves[key] = CurveFacts(rule: rule)
            currentCurve = key
        case .moved(let moved):
            // Only the graph of y = f(x) itself has things said of it.
            guard moved == Moved() else { return nil }
            if curves["f"] == nil { curves["f"] = CurveFacts(moved: moved) }
            currentCurve = "f"
        }
        return currentCurve
    }

    private func curveFact() -> Bool? {
        // "The equation of a curve is y = f(x)."
        if eat("equation") {
            guard eat("of"), see("curve", "acurve") else { return nil }
            i += 1
            var name: String?
            if let found = nameHere, found.count == 1 { name = found; i += 1 }
            guard eat("is"), mathsHere != nil, let graph = curve() else { return nil }
            if let name, case .equation(let rule) = graph { curves[name] = CurveFacts(rule: rule); commit(.named(name)); return true }
            return commit(graph) == nil ? nil : true
        }
        // "The turning point of the curve y = x² + ax + b is (3, −4)", "The coordinates of the maximum point are (4, 3)".
        if see("coordinates"), see(at: 1, "of"), see(at: 2, "turningpoint", "minpoint", "maxpoint") { i += 2 }
        if see("turningpoint", "minpoint", "maxpoint") {
            let least: Bool? = see("turningpoint") ? nil : see("minpoint")
            i += 1
            var graph = CurveWords.current
            if eat("of", "on") { guard let found = curve(bare: true) else { return nil }; graph = found }
            guard eat("is", "are", "with", "at"), { eat("at"); eat("coordinates"); eat("point"); return true }(), let key = commit(graph) else { return nil }
            if eat("on") { guard eat("x-axis") else { return nil }; curves[key]?.turnsOnAxis = true; return true }
            // "The minimum point of the curve is M": what it's called, not where it is.
            if let name = nameHere, name.count == 1, points[name] == nil, i == t.count - 1 { i += 1; points[name] = .turning(.named(key), isLeast: least); return true }
            guard let place = point() else { return nil }
            curves[key]?.turning = (place, least)
            return true
        }
        if see("minvalue", "maxvalue") {
            let isLeast = see("minvalue")
            i += 1
            guard eat("of"), let graph = curve(bare: true), eat("is"), let value = number(), let key = commit(graph) else { return nil }
            curves[key]?.least = value; curves[key]?.isLeast = isLeast
            return true
        }
        if eat("symmetry") {
            guard eat("of"), let graph = curve(bare: true), eat("is"), let raw = mathsHere, let place = Self.sides(raw), place.0 == "x", let value = Self.expression(place.1), let key = commit(graph) else { return nil }
            i += 1; curves[key]?.symmetry = value
            return true
        }
        guard let graph = curve(), let key = commit(graph) else { return nil }
        if see("is"), see(at: 1, "translated", "reflected") { return movement(curves[key]?.rule, curves[key]?.moved) ? true : nil }
        // "The graph of y = f(x) is transformed to give the graph of y = −f(x + 3)."
        if eat("becomes") {
            guard curves[key]?.moved == Moved() || curves[key]?.rule != nil, let end = curve(), isDone else { return nil }
            becomes = end; becomesFrom = .named(key)
            return true
        }
        while true {
            let start = i
            eat("and"); eat("it"); eat("is"); eat("with")
            if see("turningpoint", "minpoint", "maxpoint") {
                let least: Bool? = see("turningpoint") ? nil : see("minpoint")
                i += 1
                if eat("on") { guard eat("x-axis") else { return nil }; curves[key]?.turnsOnAxis = true; continue }
                eat("at", "of", "is"); eat("coordinates", "point")
                if let name = nameHere, name.count == 1, points[name] == nil, !(peek(1).map { if case .maths = $0 { true } else { false } } ?? false) { i += 1; points[name] = .turning(.named(key), isLeast: least); continue }
                guard let place = point() else { return nil }
                curves[key]?.turning = (place, least)
            } else if see("minvalue", "maxvalue") {
                let isLeast = see("minvalue")
                i += 1; eat("of", "is")
                guard let value = number() else { return nil }
                curves[key]?.least = value; curves[key]?.isLeast = isLeast
            } else if eat("symmetry") {
                eat("of", "is"); eat("at")
                guard let raw = mathsHere, let place = Self.sides(raw), place.0 == "x", let value = Self.expression(place.1) else { return nil }
                i += 1; curves[key]?.symmetry = value
            } else if eat("y-intercept") {
                eat("of", "at", "is")
                if let raw = mathsHere, let place = Self.point(raw) { i += 1; curves[key]?.points.append(.at(place.x, place.y)) }
                else if let raw = mathsHere, let height = Self.expression(raw) { i += 1; curves[key]?.points.append(.at(.zero, height)) } else { return nil }
            } else if eat("roots") {
                eat("at", "of")
                var roots: [Expr] = []
                while let raw = mathsHere {
                    guard let root = Self.expression(Self.sides(raw).map { $0.0 == "x" ? $0.1 : "" } ?? raw) else { return nil }
                    roots.append(root); i += 1
                    if see("and"), case .maths? = peek(1) { i += 1 }
                }
                guard !roots.isEmpty, roots.count <= 2 else { return nil }
                curves[key]?.roots = roots
            } else if eat("through") {
                eat("points", "point")
                guard let first = point() else { return nil }
                curves[key]?.points.append(first)
                currentPoint = first
                while let next = attempt({ () -> PointWords? in self.eat("and"); self.eat("through"); return self.point() }) { curves[key]?.points.append(next); currentPoint = nil }
            } else if eat("meets") || see("x-axis", "y-axis") {
                if eat("y-axis") {
                    guard eat("at") else { return nil }
                    eat("point")
                    if let place = point() { curves[key]?.points.append(place) } else if let raw = mathsHere, curves[key]?.rule == nil, let height = Self.expression(raw) { i += 1; curves[key]?.points.append(.at(.zero, height)) } else if let value = number() { equalities.append((.curveCut(.named(key)), value)) } else { return nil }
                } else {
                    guard eat("x-axis"), eat("at") else { return nil }
                    eat("points", "point")
                    var roots: [Expr] = [], names: [String] = []
                    repeat {
                        if let raw = mathsHere {
                            if let place = Self.point(raw) { guard Self.tidy(place.y).isZero else { return nil }; roots.append(place.x); if let name = place.name { points[name] = .at(place.x, place.y) } }
                            else if let (x, value) = Self.sides(raw), x == "x", let expr = Self.expression(value) { roots.append(expr) }
                            else if let expr = Self.expression(raw) { roots.append(expr) } else { return nil }
                            i += 1
                        } else if let name = nameHere, name.count == 1 { names.append(name); i += 1 } else { return nil }
                        // ("… at A and B and has its turning point at C": the second "and" starts something else.)
                        if see("and"), case .word? = peek(1) { break }
                        guard eat("and") || mathsHere != nil || nameHere != nil else { break }
                    } while !isDone
                    if !names.isEmpty {
                        guard roots.isEmpty, names.count == 2 else { return nil }
                        for (index, name) in names.enumerated() { points[name] = .root(.named(key), index) }
                        eitherWay = Set(names)
                    }
                    curves[key]?.roots = roots
                }
            } else { i = start; break }
        }
        return isDone || see("and") ? true : nil
    }

    // MARK: A graph moved

    /// "is translated 3 units right and 4 units down", "is reflected in the x-axis".
    private func movement(_ rule: Expr?, _ base: Moved?) -> Bool {
        eat("is")
        guard let (across, up, flip) = way() else { return false }
        guard isDone || see("to", "becoming") else { return false }
        if eat("to", "becoming") { eat("give", "get", "form", "make"); guard eat("new", "acurve", "aline"), isDone || eat("curve", "line") else { return false } }
        var facts = CurveFacts()
        if let rule {
            let x = Expr.symbol("x")
            facts.was = (rule, flip)
            if let flip {
                let turned = flip == "x" ? Expr.multiply([.minusOne, rule]) : rule.substituting("x", with: .multiply([.minusOne, x]))
                facts.rule = Self.tidy(turned)
                facts.steps = [flip == "x"
                    ? Step("Change y to −y", "Reflecting in the x-axis swaps up and down, so the whole of it changes sign.", [MathLine(.symbol("y"), turned)])
                    : Step("Change x to −x", "Reflecting in the y-axis swaps left and right, so every x becomes −x.", [MathLine(.symbol("y"), turned)])]
            } else {
                let inner = across.isZero ? x : Simplify.run(x - across)
                let shifted = rule.substituting("x", with: inner)
                facts.rule = Self.isLinear(rule) ? Self.tidy(shifted + up) : (up.isZero ? shifted : Simplify.run(shifted + up))
                var words: [String] = []
                if !across.isZero { words.append("Moving it \(Self.size(across)) \(Self.isNegative(across) ? "left" : "right") puts \(Self.wordy(inner)) in place of x.") }
                if !up.isZero { words.append("Moving it \(Self.size(up)) \(Self.isNegative(up) ? "down" : "up") \(Self.isNegative(up) ? "takes \(Self.size(up)) off" : "adds \(Self.size(up)) to") every y.") }
                facts.steps = [Step("Move the graph", words.joined(separator: " "), [MathLine(.symbol("y"), facts.rule!)])
                    .hinted(nil, "Moving right by a puts x − a in place of x, and left puts x + a. Moving up adds to the whole, and down takes away.")]
            }
        } else if base != nil {
            // f itself isn't known, only its graph: where its points go is.
            var moved = Moved()
            if let flip { if flip == "x" { moved.a = Rational(-1) } else { moved.b = Rational(-1) } } else {
                guard let right = Self.rational(across), let high = Self.rational(up) else { return false }
                moved.c = right.negated; moved.d = high
            }
            facts.moved = moved
        } else { return false }
        curves["new"] = facts
        currentCurve = "new"
        if let rule = facts.rule, Self.isLinear(rule) { lines["new"] = LineFacts(equation: Equation(left: .symbol("y"), right: rule)); currentLine = "new" }
        return true
    }

    /// "translated by the vector (3, −1)", "translated 2 units left and 4 up", "reflected in the x-axis".
    private func way() -> (across: Expr, up: Expr, mirror: String?)? {
        var across = Expr.zero, up = Expr.zero, flip: String?
        if eat("translated") {
            eat("by")
            // ("translated by (0, −3)", with or without the word vector.)
            if eat("vector") || mathsHere.map({ Self.point($0) != nil }) ?? false {
                guard let raw = mathsHere, let place = Self.point(raw), place.name == nil else { return nil }
                i += 1; across = place.x; up = place.y
            } else {
                var count = 0
                while true {
                    let start = i
                    eat("and"); eat("by"); eat("translated")
                    guard let raw = mathsHere, let size = Self.expression(raw), size.symbols.subtracting(["a", "b", "k", "p", "q"]).isEmpty, see(at: 1, "right", "left", "up", "down") else { i = start; break }
                    i += 1
                    if eat("right") { across = across + size } else if eat("left") { across = across - size } else if eat("up") { up = up + size } else if eat("down") { up = up - size }
                    count += 1
                }
                guard count > 0 else { return nil }
            }
        } else if eat("reflected") {
            guard eat("in"), see("x-axis", "y-axis") else { return nil }
            flip = see("x-axis") ? "x" : "y"
            i += 1
        } else { return nil }
        return (Self.tidy(across), Self.tidy(up), flip)
    }

    static func isNegative(_ expr: Expr) -> Bool { expr.number?.isNegative ?? Format.text(expr).hasPrefix("−") }
    static func size(_ expr: Expr) -> String { wordy(isNegative(expr) ? Simplify.run(.multiply([.minusOne, expr])) : expr) }
    static func wordy(_ expr: Expr) -> String { Format.text(expr).replacingOccurrences(of: "/", with: "∕") }

    // MARK: Numbers

    /// `ofLine`: "a gradient half that of the line …": what's halved is the line's gradient.
    func number(ofLine: Bool = false) -> NumberWords? {
        attempt { () -> NumberWords? in
            if let raw = self.mathsHere {
                guard Self.point(raw) == nil, !raw.contains(where: { "<>≤≥".contains($0) }) else { return nil }
                self.i += 1
                if let (left, right) = Self.sides(raw) { guard left.count == 1, "mck".contains(left), !self.isCall(right) else { return nil }; return .value(right) }
                if self.eat("times"), let times = Self.expression(raw).flatMap(Self.rational) {
                    self.eat("of")
                    guard let of = self.number() ?? (ofLine ? self.line(nested: true).map { .gradient($0) } : nil) else { return nil }
                    return .scaled(times, of, "\(raw) times")
                }
                // "2 more than the gradient of line A".
                if self.see("more", "greater", "less"), self.see(at: 1, "than") {
                    let isLess = self.see("less")
                    self.i += 2; self.eat("of")
                    guard let size = Self.expression(raw).flatMap(Self.rational), let of = self.number() ?? (ofLine ? self.line(nested: true).map { .gradient($0) } : nil) else { return nil }
                    return .sum(of, .value(Format.text(.number(.exact(isLess ? size.negated : size))).replacingOccurrences(of: "−", with: "-")))
                }
                return .value(raw)
            }
            let times: [(String, Rational)] = [("half", .make(1, 2)!), ("twice", Rational(2)), ("double", Rational(2))]
            for (word, factor) in times where self.eat(word) {
                self.eat("of", "as")
                guard let of = self.number() ?? (ofLine ? self.line(nested: true).map { .gradient($0) } : nil) else { return nil }
                return .scaled(factor, of, word)
            }
            if self.see("sum", "difference", "product") {
                guard case .word(let how)? = self.peek() else { return nil }
                self.i += 1
                guard self.eat("of", "between", "in") else { return nil }
                if self.see("roots", "solutions") {
                    self.i += 1; self.eat("of"); 
                    guard let graph = self.attempt({ self.curve(bare: true) }) ?? self.attempt({ self.equated() }) else { return nil }
                    return .roots(graph, how)
                }
                var pair: (NumberWords, NumberWords)?
                if self.eat("gradients") {
                    guard self.eat("of") else { return nil }
                    self.eat("lines")
                    if let a = self.line(nested: true), self.eat("and"), let b = self.line(nested: true) { pair = (.gradient(a), .gradient(b)) }
                } else if let a = self.number(), self.eat("and"), let b = self.number() { pair = (a, b) }
                guard let pair else { return nil }
                return how == "sum" ? .sum(pair.0, pair.1) : how == "product" ? .product(pair.0, pair.1) : .difference(pair.0, pair.1)
            }
            if self.see("negreciprocal", "reciprocal") {
                let negative = self.see("negreciprocal")
                self.i += 1
                guard self.eat("of"), let of = self.number() else { return nil }
                return .flipped(of, negative: negative)
            }
            if self.eat("gradient") {
                if self.eat("of") { return self.line(nested: true).map { .gradient($0) } }
                return self.currentLine.map { .gradient(.key($0)) }
            }
            for axis in ["y", "x"] where self.eat("\(axis)-intercept") {
                if self.eat("of") {
                    if let line = self.line(nested: true) { return axis == "y" ? .yCut(line) : .xCut(line) }
                    guard axis == "y", let graph = self.curve() else { return nil }
                    return .curveCut(graph)
                }
                if let key = self.currentLine { return axis == "y" ? .yCut(.key(key)) : .xCut(.key(key)) }
                return axis == "y" && self.currentCurve != nil ? .curveCut(.current) : nil
            }
            for axis in ["x", "y"] where self.eat("\(axis)-coordinate", "\(axis)-value") {
                // ("Find its y-coordinate.")
                if self.isDone, let point = self.currentPoint, case .name(let name) = point, self.halfKnown[name] != nil { return axis == "x" ? .across(point) : .up(point) }
                guard self.eat("of", "at") else { return nil }
                return self.point().map { axis == "x" ? .across($0) : .up($0) }
            }
            if self.eat("distance") {
                if let ends = self.attempt({ self.eat("between", "from") ? self.meetingEnds() : nil }) { return .distance(ends) }
                guard self.eat("between", "from", "of") else { return nil }
                self.eat("points", "point")
                guard let first = self.point(), self.eat("and", "to", "from"), let second = self.point() else { return nil }
                return .distance(.two(first, second))
            }
            if self.see("radius") || (self.see("length") && self.see(at: 1, "of") && self.see(at: 2, "radius")) {
                self.i += self.see("radius") ? 1 : 3
                if self.isDone || self.see("and") { return self.circles.count == 1 ? .radius(self.circles.keys.first!) : nil }
                guard self.eat("of") else { return nil }
                return self.circle().map { .radius($0) }
            }
            if self.eat("length") {
                self.eat("of")
                if self.isDone { return self.currentLine.map { .distance(.line(.key($0))) } }
                // "The line meets the circle at two points. Work out the length of the chord."
                if self.see("chord"), self.i + 1 == self.t.count, let pair = self.currentPair { self.i += 1; return .distance(.two(.common(pair, 0), .common(pair, 1))) }
                return self.ends().map { .distance($0) }
            }
            if self.see("minvalue", "maxvalue") {
                let least = self.see("minvalue")
                self.i += 1
                if self.eat("of") { return self.curve(bare: true).map { graph in if case .equation = graph, self.currentCurve == nil { self.commit(graph) }; return .best(graph, isLeast: least) } }
                return self.currentCurve == nil ? nil : .best(.current, isLeast: least)
            }
            if self.eat(all: ["area", "of", "triangle"]) {
                if self.eat("enclosed") {
                    // "… by the lines y = x, y = 6 − x and the x-axis."
                    if let sides = self.attempt({ () -> [LineWords]? in
                        self.eat("lines")
                        var all: [LineWords] = []
                        while !self.isDone { self.eat("and"); guard let line = self.line(nested: true) else { return nil }; all.append(line) }
                        return all.count == 3 ? all : nil
                    }) { return .triangle([.meeting(sides[0], sides[1]), .meeting(sides[1], sides[2]), .meeting(sides[2], sides[0])]) }
                    let line = self.line(nested: true)
                    self.eat("and")
                    guard let line = line ?? self.line(nested: true) else { return nil }
                    self.eat("and")
                    guard self.eat("axes") || (self.eat("x-axis") && { self.eat("and"); return self.eat("y-axis") }()) else { return nil }
                    return .corner(line)
                }
                // "the triangle with vertices (0, 0), (3, 0) and (3, 4)"
                if let corners = self.attempt({ () -> [PointWords]? in
                    self.eat("with")
                    guard self.eat("corners") else { return nil }
                    self.eat("at")
                    var all: [PointWords] = []
                    while !self.isDone { self.eat("and"); guard let point = self.point() else { return nil }; all.append(point) }
                    return all.count == 3 ? all : nil
                }) { return .triangle(corners) }
                guard let name = self.nameHere, name.count == 3 else { return nil }
                self.i += 1
                return .triangle(name.map { .name(String($0)) })
            }
            // "the area of the circle", "its circumference".
            if self.see("area", "circumference") {
                let isArea = self.see("area")
                self.i += 1
                self.eat("of")
                let key = self.isDone || self.see("interms") ? (self.circles.count == 1 ? self.circles.keys.first : nil) : self.circle()
                return key.map { .disc($0, isArea: isArea) }
            }
            if self.eat("value"), self.eat("of") { return self.number() }
            return nil
        }
    }

    // MARK: Questions

    private func claim() -> Claim? {
        eat("true"); eat("why")
        // "Show that angle ABC is a right angle."
        if eat("angle") {
            guard let name = nameHere, name.count == 3, see(at: 1, "rightangle") else { return nil }
            i += 2
            let c = name.map(String.init)
            return .perpendicular(.key(Self.side(c[1] + c[0])), .key(Self.side(c[1] + c[2])))
        }
        // "Show that triangle ABC is isosceles", "Is ABC right-angled?"
        if let shape = attempt({ () -> Claim? in
            self.eat("triangle")
            guard let name = self.nameHere, name.count == 3 else { return nil }
            self.i += 1
            self.eat("is")
            let corners = name.map { PointWords.name(String($0)) }
            return self.eat("isosceles") ? .isosceles(corners) : self.eat("squarecorner") ? .rightAngled(corners) : nil
        }) { return shape }
        // "Does (3, 5) lie inside or outside the circle x² + y² = 36?"
        if let place = attempt({ () -> Claim? in
            self.eat("point")
            guard let place = self.point() else { return nil }
            var words: [String] = []
            while case .word(let word)? = self.peek(), ["inside", "outside", "on", "or"].contains(word) { words.append(word); self.i += 1 }
            guard !words.isEmpty, let key = self.circle(), self.isDone else { return nil }
            if words.contains("inside"), words.contains("outside") { return .inCircle(place, "", isAsked: true) }
            guard words.count == 1 else { return nil }
            return .inCircle(place, words[0], isAsked: key.isEmpty)
        }) { return place }
        // "Show that the points (1, 1), (3, 5) and (6, 11) are on a straight line."
        if let row = attempt({ () -> [PointWords]? in
            self.eat("points")
            var all: [PointWords] = []
            if let name = self.nameHere, name.count >= 3 { self.i += 1; all = name.map { .name(String($0)) }; self.eat("is") }
            while let place = self.attempt({ () -> PointWords? in self.eat("and"); return self.point() }) { all.append(place) }
            guard all.count >= 3, self.eat("on"), self.eat("aline", "line"), self.isDone else { return nil }
            return all
        }) { return .row(row) }
        // "Are the lines parallel?", of the two that have been talked of.
        if eat("two") || see("lines"), eat("lines") {
            let keys = lines.keys.filter { lines[$0]?.isEmpty == false }.sorted(), start = i
            eat("is", "are")
            if see("parallel", "perpendicular"), i == t.count - 1 || see(at: 1, "to") {
                guard keys.count == 2 else { return nil }
                let isParallel = eat("parallel") || !eat("perpendicular")
                if eat("to") { guard eat("each"), eat("other") else { return nil } }
                return isParallel ? .parallel(.key(keys[0]), .key(keys[1])) : .perpendicular(.key(keys[0]), .key(keys[1]))
            }
            if eat("meets"), isDone { return keys.count == 2 ? .meet(.key(keys[0]), .key(keys[1])) : nil }
            i = start
        }
        // "Show that C and L have exactly one point in common", "Show that y = 6x − 9 is a tangent to y = x²."
        if t.contains(.word("meetsonce")) { return meetingPair("meetsonce").flatMap { isDone ? .touches($0) : nil } }
        // "Show that the line y = x + 9 does not meet the circle x² + y² = 4."
        if t.contains(.word("misses")) { return meetingPair("misses").flatMap { isDone ? .misses($0) : nil } }
        // "Show that the line y = x + 1 meets the curve y = x² − 3 at two points."
        if t.contains(.word("meets")), let pair = attempt({ self.meetingPair() }) {
            if isDone, !showing { return .misses(pair) }
            guard eat("at"), { eat("exactly"); return eat("two") }(), { eat("distinct", "different", "separate"); return eat("points", "places") }(), isDone else { return nil }
            return .meetsTwice(pair)
        }
        if let raw = mathsHere, isCall(raw), let (left, right) = Self.sides(raw), t.count == i + 1 {
            i += 1
            return .same(left, right)
        }
        eat("why")
        if let graph = attempt({ self.curve() }) {
            eat("does"); if eat("not") { isDenied = true }
            if eat("meets"), eat("x-axis"), isDone { return .crosses(graph) }
            if eat("through") { eat("point"); return point().map { .onCurve($0, graph) } }
            return nil
        }
        if let (found, denied) = attempt({ () -> (Claim, Bool)? in
            guard let place = self.point() else { return nil }
            self.eat("does", "is")
            let denied = self.eat("not")
            guard self.eat("on") else { return nil }
            if let line = self.attempt({ self.line(nested: true) }) { return (.on(place, line), denied) }
            return self.curve().map { (.onCurve(place, $0), denied) }
        }) {
            isDenied = denied
            return found
        }
        // "Decide whether the gradient of the line 2y = 6x + 5 is 6."
        if see("gradient", "y-intercept", "x-intercept", "length", "distance", "x-coordinate", "y-coordinate", "radius"),
           let (one, other, denied) = attempt({ () -> (NumberWords, NumberWords, Bool)? in
               guard let one = self.number(), self.eat("is") else { return nil }
               let denied = self.eat("not")
               return self.number().flatMap { self.isDone ? (one, $0, denied) : nil }
           }) {
            isDenied = denied
            return .equal(one, other)
        }
        // "Decide whether the midpoint of (2, 3) and (6, 9) is (4, 6)."
        // "Decide whether the line 2y + x = 5 has a gradient of 2", "Show that the line through A and B has gradient −3/2."
        if let (one, other) = attempt({ () -> (NumberWords, NumberWords)? in
            guard let line = self.line(nested: true), self.eat("with") else { return nil }
            let isSlope = self.see("gradient")
            guard self.eat("gradient", "y-intercept") else { return nil }
            self.eat("of", "is")
            return self.number().flatMap { self.isDone ? (isSlope ? .gradient(line) : .yCut(line), $0) : nil }
        }) { return .equal(one, other) }
        if t.contains(where: { [.word("midpoint"), .word("turningpoint"), .word("minpoint"), .word("maxpoint")].contains($0) }),
           let (place, x, y, denied) = attempt({ () -> (PointWords, Expr, Expr, Bool)? in
               self.eat("coordinates"); self.eat("of")
               guard let place = self.point(), self.eat("is", "are", "at") else { return nil }
               let denied = self.eat("not")
               self.eat("at")
               guard let raw = self.mathsHere, let there = Self.point(raw), there.name == nil else { return nil }
               self.i += 1
               return self.isDone ? (place, there.x, there.y, denied) : nil
           }) {
            isDenied = denied
            return .at(place, x, y)
        }
        guard let first = line(nested: true) else { return nil }
        if eat("and") {
            guard let second = line(nested: true) else { return nil }
            if eat("meets"), isDone { return .meet(first, second) }
            eat("is", "are"); if eat("not") { isDenied = true }
            if eat("parallel") { if eat("to") { guard eat("each"), eat("other") else { return nil } }; return .parallel(first, second) }
            if eat("perpendicular") { if eat("to") { guard eat("each"), eat("other") else { return nil } }; return .perpendicular(first, second) }
            return nil
        }
        eat("does"); if eat("not") { isDenied = true }
        if eat("through"), { eat("point"); return true }(), let place = point() { return .on(place, first) }
        eat("is", "are"); if eat("not") { isDenied = true }
        if eat(all: ["parallel", "to"]) { return line(nested: true).map { .parallel(first, $0) } }
        if eat(all: ["perpendicular", "to"]) { return line(nested: true).map { .perpendicular(first, $0) } }
        return nil
    }

    private func ask() throws {
        var isFirst = true
        while !isDone {
            if !isFirst { guard eat("and") else { throw Stuck() } }
            isFirst = false
            letters()
            guard let target = attempt({ self.target() }) else { throw Stuck() }
            wanted.append(contentsOf: target)
            letters()
        }
        guard !isFirst else { throw Stuck() }
    }

    /// "in terms of a and b".
    private func letters() {
        guard eat("interms") else { return }
        eat("of")
        var letters: Set<String> = []
        // (y = f(x − 3) is "in terms of f" as it is.)
        while let raw = mathsHere, raw.count == 1 { if !(functions.contains(raw.first!) && rules[raw.first!] == nil) { letters.insert(raw) }; i += 1; eat("and") }
        if !letters.isEmpty { inTermsOf = letters }
    }

    /// "the gradient and y-intercept of the line …": two things, both of the one line.
    private func several() -> [Wanted]? {
        let start = i
        // "Write down the coordinates of the centre and the radius of the circle."
        if let both = attempt({ () -> [Wanted]? in
            var isCentreFirst: Bool?
            for _ in 0..<2 {
                self.eat("coordinates"); self.eat("of")
                if isCentreFirst != false, self.eat("centre", "center") { if isCentreFirst == nil { isCentreFirst = true } else { return nil } }
                else if isCentreFirst != true || self.see("radius"), self.eat("radius") { if isCentreFirst == nil { isCentreFirst = false } }
                else if isCentreFirst == false, self.eat("centre", "center") {} else { return nil }
                if self.eat("and") { continue } else { break }
            }
            guard let isCentreFirst, self.t[..<self.i].contains(.word("radius")), self.t[..<self.i].contains(where: { $0 == .word("centre") || $0 == .word("center") }) else { return nil }
            let key: String? = self.eat("of") ? self.circle() : self.circles.count == 1 ? self.circles.keys.first : nil
            return key.map { isCentreFirst ? [.points([.centre($0)]), .number(.radius($0))] : [.number(.radius($0)), .points([.centre($0)])] }
        }) { return both }
        var names: [String] = []
        while case .word(let word)? = peek(), ["gradient", "y-intercept", "x-intercept", "length", "midpoint"].contains(word) { names.append(word); i += 1; if eat("coordinates") { eat("of") }; guard eat("and") else { break }; eat("coordinates"); eat("of") }
        guard names.count >= 2, Set(names).count == names.count, eat("of"), let line = line(nested: false) else { i = start; return nil }
        return names.map { name -> Wanted in
            switch name {
            case "gradient": .number(.gradient(line))
            case "y-intercept": .number(.yCut(line))
            case "x-intercept": .number(.xCut(line))
            case "length": .number(.distance(.line(line)))
            default: .points([.middle(.line(line))])
            }
        }
    }

    private func target() -> [Wanted]? {
        if let several = several() { return several }
        if let coordinates = meetingCoordinates() { return [coordinates] }
        // "State the range of f."
        if eat("range") {
            eat("of"); eat("function")
            guard let name = mathsHere.map(Self.tight)?.first ?? (isDone && rules.count == 1 ? rules.keys.first : nil), let rule = rules[name] else { return nil }
            if let raw = mathsHere { guard [String(name), "\(name)(\(rule.letter))"].contains(Self.tight(raw)) else { return nil }; i += 1 }
            return [.range(name)]
        }
        if eat("positive") { sign = 1 } else if eat("negative"), !see("reciprocal") { sign = -1 }
        eat("possible")
        if eat("value", "values") { guard eat("of") else { return nil } }
        // "Express x² − 6x + 1 in the form (x − a)² + b."
        if let raw = mathsHere, let form = notes.form, Self.isSquareForm(form), !isCall(raw), let expr = Self.expression(raw), expr.symbols == ["x"] { i += 1; return [.completed(expr)] }
        if let raw = mathsHere {
            // "a", "a and b", "x".
            if raw.count == 1 {
                var letters = [raw]
                i += 1
                while see("and") || mathsHere != nil {
                    let start = i
                    eat("and")
                    if eat("value") { eat("of") }
                    guard let next = mathsHere, next.count == 1 else { i = start; break }
                    letters.append(next); i += 1
                }
                guard letters.allSatisfy({ $0.first!.isLetter }) else { return nil }
                return [.letters(letters)]
            }
            // "f⁻¹(x) =", with the space for the answer after it.
            let text = raw.hasSuffix("=") ? String(raw.dropLast()).trimmingCharacters(in: .whitespaces) : raw
            if isCall(text), Self.sides(raw) == nil, !raw.dropLast().contains("=") { i += 1; return [.expression(text)] }
            if let equation = self.lineEquation(raw), Self.isLine(equation, alone: true), let form = notes.form, GraphWords.has(#"^y ?="#, form) { i += 1; return [.rearranged(equation)] }
            // "g⁻¹", with no bracket after it.
            if let found = GraphWords.groups(#"^([a-z]) ?(?:\^ ?\(? ?-1 ?\)?|⁻¹)$"#, in: raw), let name = found[1].first, let rule = rules[name] { i += 1; return [.expression("\(name)⁻¹(\(rule.letter))")] }
            return nil
        }
        if eat("inverse") {
            eat("function"); eat("of"); eat("function")
            guard let raw = mathsHere else { return rules.count == 1 && isDone ? [.expression("\(rules.keys.first!)⁻¹(\(rules.values.first!.letter))")] : nil }
            i += 1
            if raw.count == 1, let name = raw.first, let rule = rules[name] { return [.expression("\(name)⁻¹(\(rule.letter))")] }
            if isCall(raw), Self.sides(raw) == nil, let name = raw.first, let rule = rules[name], Self.tight(raw) == "\(name)(\(rule.letter))" || GraphWords.has("⁻¹|\\^", raw) { return [.expression("\(name)⁻¹(\(rule.letter))")] }
            guard let (left, right) = Self.sides(raw), let body = Self.expression(right) else { return nil }
            if left == "y", body.symbols == ["x"] { return [.inverseOf(body, "x")] }
            guard let head = GraphWords.groups(#"^([a-z]) ?\( ?([a-z]) ?\)$"#, in: left), let name = head[1].first, rules[name] == nil else { return nil }
            rules[name] = Rule(letter: head[2], body: body)
            return [.expression("\(name)⁻¹(\(head[2]))")]
        }
        if eat("coordinates") {
            eat("of"); eat("points")
            if see("pointwhere"), let found = attempt({ () -> Wanted? in self.i += 1; return self.crossing(isAsked: true) }) { return [found] }
            return pointsAsked()
        }
        if see("points", "point", "midpoint", "intersection", "image", "centre", "origin") || nameHere != nil {
            if eat("points") { } 
            return pointsAsked()
        }
        if see("pointwhere") { i += 1; return crossing(isAsked: true).map { [$0] } }
        if see("turningpoint", "minpoint", "maxpoint") || (see("new") && see(at: 1, "turningpoint", "minpoint", "maxpoint")) {
            guard case .turning(let graph, let least)? = point() else { return nil }
            return [.turning(graph, isLeast: least)]
        }
        if eat("roots", "root", "solutions", "zeros") {
            eat("of"); eat("equation")
            if let graph = curve(bare: true) ?? attempt({ self.equated() }) { return [.roots(graph, asPoints: false)] }
            guard let raw = mathsHere, isCall(raw) else { return nil }
            i += 1
            return [.solve(raw, nil)]
        }
        if eat("equation") || eat(all: ["new", "equation"]) {
            if isDone, i > 1, t[i - 2] == .word("new") { return [.curveEquation(.named("new"))] }
            eat("of", "for")
            if let key = attempt({ self.see("circle") ? self.circle() : nil }) { return [.circleEquation(key)] }
            if eat("symmetry") { if eat("of") { return curve(bare: true).map { [.symmetry($0)] } }; return [.symmetry(.current)] }
            if let line = attempt({ self.line(nested: false) }) {
                if case .key("new") = line { return [.curveEquation(.named("new"))] }
                return [.equation(line)]
            }
            if isDone {
                // ("A circle has centre P and radius 5. Find its equation": not one of the lines that made P.)
                if lastFact.contains(.word("circle")) { return circles.count == 1 ? [.circleEquation(circles.keys.first!)] : nil }
                if lines.isEmpty, curves.isEmpty, circles.count == 1, let key = circles.keys.first { return [.circleEquation(key)] }
                if currentCurve == "new" { return [.curveEquation(.named("new"))] }
                if let currentLine { return currentCurve == nil ? [.equation(.key(currentLine))] : nil }
                return currentCurve.map { [.curveEquation(.named($0))] }
            }
            guard let graph = curve() else { return nil }
            if case .named = graph { return [.curveEquation(graph)] }
            if case .current = graph, let currentCurve { return [.curveEquation(.named(currentCurve))] }
            return nil
        }
        if eat("symmetry") { if eat("of") { return curve(bare: true).map { [.symmetry($0)] } }; return [.symmetry(.current)] }
        return number().map { [.number($0)] }
    }

    static func isSquareForm(_ form: String) -> Bool { GraphWords.has(#"^\(?[a-z]?\(x[+-][a-z]\)(?:²|\^2)(?:[+-][a-z])?$|^[a-z]-(?:[a-z])?\(x[+-][a-z]\)(?:²|\^2)$"#, tight(form)) }

    private func pointsAsked() -> [Wanted]? {
        var found: [PointWords] = []
        // "the coordinates of the turning point" is asked about a curve.
        if see("turningpoint", "minpoint", "maxpoint", "new") { guard case .turning(let graph, let least)? = point() else { return nil }; return [.turning(graph, isLeast: least)] }
        repeat {
            eat("and"); eat("point")
            guard let next = point() else { return nil }
            found.append(next)
        } while see("and") && !see(at: 1, "gradient", "equation", "length")
        return [.points(found)]
    }
}
