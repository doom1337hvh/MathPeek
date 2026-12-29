import Foundation

/// What differentiation is used for: rates that depend on each other, velocity and acceleration,
/// greatest and least amounts, finding the letters in a curve's equation; and first principles.
extension Differentiation {
    // MARK: First principles

    /// Polynomials from the definition: (f(x + h) − f(x))/h as h goes to 0.
    static func principles(_ r: inout Reading) -> Found? {
        guard r.isFirstPrinciples, r.form == nil, r.terms.isEmpty, r.rounding == nil, r.respect == nil || r.respect == "x" else { return nil }
        var stated: Expr?, body: Expr?, c: Curve?, at: Expr?
        if let g = r.take(#"(?:show|prove|verify)(?: ,)*(?: that)?(?: ,)* (?:the )?(?:derivative|gradient function|differential) of «ED» is «EN»"#), let a = Int(g[1]), let b = Int(g[2]) {
            if case .expression(let e) = r.facts[a] { body = e } else if case .definition(_, _, let e) = r.facts[a] { body = e }
            if case .expression(let e) = r.facts[b] { stated = e } else { stated = r.number(g[2]) }
        } else if let g = r.take(#"(?:show|prove|verify)(?: ,)*(?: that)?(?: ,)* «HO»"#), let k = Int(g[1]) {
            if case .derivativeIs(let derivative, let value) = r.facts[k], derivative.order == 1 { stated = value }
            else if case .applied(let derivative, let e, let value?) = r.facts[k], derivative.order == 1 { body = e; stated = value } else { return nil }
        } else {
            guard r.take(#"(?:differentiate|(?:the )?(?:derivative|gradient function)(?: of)?|(?:an expression for )?«G»)"#) != nil || r.sees("«U»") || has(" gradient ", r.text) else { return nil }
            r.take(#"(?:differentiate|(?:the )?(?:derivative|gradient function)(?: of)?|«G»)"#)
            if let g = r.take(#"(?:the )?(?:value of )?«U»"#), let k = Int(g[1]), case .valueAt(_, 1, let value) = r.facts[k] { at = value }
        }
        if body == nil {
            r.take(#"(?:the )?gradient(?: of)?"#)
            guard let found = curve(&r) else { return nil }
            c = found; body = found.body
            if case .at(let spots, _) = place(&r, found) { guard spots.count == 1, at == nil else { return nil }; at = spots[0].x }
        }
        guard let body, let x = c?.x ?? (body.symbols.count == 1 ? body.symbols.first : nil), x != "h", let shape = Polynomial(body, in: x), shape.degree >= 1, shape.degree <= 4 else { return nil }
        let slope = Calculus.differentiated(Simplify.run(body), x)
        if let stated { guard isSame(slope, stated) else { return nil } }
        let h = Expr.symbol("h"), moved = body.substituting(x, with: Expr.symbol(x) + h)
        let opened = Simplify.expand(moved), change = Simplify.expand(opened - body), over = Simplify.expand(change / h)
        let name = c?.isFunction == true ? "\(c!.y)′(\(x))" : (c.map { $0.isUnnamed ? "derivative" : $0.derivativeName } ?? "derivative")
        var steps = [Step("Start from the definition", "The derivative is what (f(\(x) + h) − f(\(x))) ÷ h gets close to as h gets close to 0.", [MathLine(.symbol("f(\(x))"), body)]),
                     Step("Multiply out f(\(x) + h)", "Put \(x) + h where \(x) was.", [MathLine(.symbol("f(\(x) + h)"), moved, opened)]),
                     Step("Take away f(\(x))", "Everything without an h in it goes.", [MathLine(.symbol("f(\(x) + h) − f(\(x))"), change)]),
                     Step("Divide by h", "Every term left has an h in it, so take one h out of each.", [MathLine(over)]),
                     Step("Let h go to 0", "The terms with h still in them go to 0.", [MathLine(.symbol(name), slope)])]
        var found = Found(question: Format.text(body) + " from first principles")
        if let at {
            let there = neat(slope.substituting(x, with: at))
            steps.append(Step("Put in \(x) = \(Format.text(at))", "Put it into the derivative you've just found.", [MathLine(.symbol(name), there)]))
            let (answer, near) = value(there, r)
            found.answers = [MathLine(.symbol("gradient"), answer)]
            found.approximation = near
        } else { found.answers = [MathLine(.symbol(name == "derivative" ? "dy/d\(x)" : name), slope)] }
        found.steps = steps
        return found
    }

    /// lim h→0 ((x + h)² − x²)/h, first principles written as a limit: worked out by dividing by
    /// h, where every term can be.
    static func limit(_ input: String) -> Found? {
        guard input.contains("lim") else { return nil }
        var labels = 0
        let text = CalculusWords.plain(input, labels: &labels)
        guard let g = CalculusWords.groups(#"^(?:(?:find|evaluate|work out|calculate) )?(?:the )?(?:value of )?lim(?:it)? ?(?:as )?_?\(? ?([a-zδ]) ?(?:→|->|tends to) ?0 ?\)? ?(?:of )?(.+?) ?[=.]?$"#, text.replacingOccurrences(of: "\n", with: " "), [.caseInsensitive]),
              let whole = CalculusWords.expression(g[2]), whole.contains(g[1]) else { return nil }
        let h = g[1], (top, bottom) = Simplify.numeratorAndDenominator(Simplify.run(whole))
        guard bottom == .symbol(h) else { return nil }
        let opened = Simplify.expand(top)
        guard let form = PolynomialForm(opened, in: h), form.coefficient(0).isZero, form.degree >= 1 else { return nil }
        let over = Simplify.expand(opened / .symbol(h)), value = Simplify.run(form.coefficient(1))
        return Found(question: Format.text(whole) + " as \(h) goes to 0", answers: [MathLine(value)],
                     steps: [Step("Multiply out the top", "Then collect like terms: whatever has no \(h) in it should cancel.", [MathLine(top, opened)]), Step("Divide by \(h)", "Every term left has \(h) in it, so take one \(h) out of each.", [MathLine(over)]), Step("Let \(h) go to 0", "The terms with \(h) still in them go to 0.", [MathLine(value)])])
    }

    // MARK: The letters in a curve's equation

    /// "The curve y = x³ + ax² + bx has stationary points at x = 1 and x = 3. Find a and b."
    static func coefficients(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.respect == nil, r.form == nil, r.terms.isEmpty else { return nil }
        // What's wanted.
        var wanted: [String] = []
        if let g = r.take(#"(?:find|work out|calculate|determine|obtain|show that)(?: the)?(?: (?:exact|possible))?(?: values?)?(?: of)?(?: the)?(?: constants?)?((?: «L»(?: ,)?(?: and)?)+)"#) {
            wanted = Reading.places(in: g[1]).compactMap { r.letter(String($0)) }
        }
        guard !wanted.isEmpty, Set(wanted).isDisjoint(with: ["x", "y"]) else { return nil }
        r.constants.formUnion(wanted)
        // "The tangent to y = ax² + bx at (1, 5) is y = 8x − 3": the line has the curve's gradient there, and meets it.
        var touching: (line: Expr, place: Int)?
        if let g = CalculusWords.groups(#" (?:the )?(?:equation of (?:the )?)?tangent to (?:the )?(?:curve )?«D(\d+)» at (?:the )?(?:point )?(?:where |with |[A-Z] )?«[VP](\d+)» (?:is|has (?:the )?equation|is given by)(?: the line)? «D(\d+)»(?= )"#, r.text)
            ?? CalculusWords.groups(#" (?:the )?(?:line )?«D(\d+)» is (?:a|the) tangent to (?:the )?(?:curve )?«D(\d+)» at (?:the )?(?:point )?(?:where |with )?«[VP](\d+)»(?= )"#, r.text).map({ [$0[0], $0[2], $0[3], $0[1]] }),
           let own = Int(g[1]), let place = Int(g[2]), let other = Int(g[3]), case .definition("y", nil, let line) = r.facts[other], let shape = PolynomialForm(line, in: "x"), shape.degree <= 1, shape.coefficient(1).symbols.isEmpty, case .definition("y", nil, _) = r.facts[own] {
            touching = (line, place)
            r.text = r.text.replacingOccurrences(of: g[0], with: " the curve «D\(own)»")
            r.used.formUnion([place, other])
        }
        // "y = 2x + k is a normal to y = x²": where the curve's gradient is −1 divided by the line's.
        if let g = r.take(#"(?:the )?(?:line )?«D» (?:is a|is the|is|as a) normal to(?: the)?(?: curve)?"#), let k = Int(g[1]), case .definition("y", _, let line) = r.facts[k] {
            guard wanted.count == 1, let c = curve(&r), let body = c.body, let (steps, slope) = derived(c), let form = PolynomialForm(line, in: "x"), form.degree == 1 else { return nil }
            let k = wanted[0], m = form.coefficient(1)
            guard slope.symbols.isSubset(of: ["x"]), m.symbols.isEmpty, !m.isZero, line.symbols.union(body.symbols).subtracting(["x"]) == [k] else { return nil }
            let across = neat(-(.one / m))
            guard let roots = zeros(slope - across, "x", within: r.ranges), !roots.isEmpty, has(" values ", r.whole) || roots.count == 1 else { return nil }
            var found = Found(question: "\(k), where y = \(Format.text(line)) is a normal to \(c.written)", steps: steps)
            found.steps.append(Step("The curve's gradient is −1 divided by the normal's", "", [MathLine(slope, across)] + roots.map { MathLine(.symbol("x"), $0) })
                .hinted("Find where the curve has the right gradient", "The normal is at right angles, so turn its gradient upside down and change the sign. Put dy/dx equal to that."))
            for root in roots {
                let y = neat(body.substituting("x", with: root))
                guard let one = linear([line.substituting("x", with: root) - y], [k])?[k] else { return nil }
                found.steps.append(Step("The line goes through that point", "", [MathLine(line.substituting("x", with: root), y), MathLine(.symbol(k), one)])
                    .hinted("Put that point into the line", "The line and the curve meet there, so they have the same y."))
                found.answers.append(MathLine(.symbol(k), one))
            }
            return found
        }
        // The line that touches it: y = 2x + c is a tangent to y = x².
        if let g = r.take(#"(?:the )?(?:line )?«D» (?:is a|is the|is|as a) tangent to(?: the)?(?: curve)?"#), let k = Int(g[1]), case .definition("y", _, let line) = r.facts[k] {
            guard wanted.count == 1, let c = curve(&r), let body = c.body, let (steps, slope) = derived(c), let form = PolynomialForm(line, in: "x"), form.degree <= 1 else { return nil }
            let k = wanted[0], m = form.coefficient(1), b = form.coefficient(0)
            // y = mx touches y = x² + 4: put equal, there's one answer for x, so b² − 4ac is 0.
            if m.symbols.union(slope.symbols).subtracting(["x"]) == [k], line.symbols.union(body.symbols).subtracting(["x"]) == [k], let gap = PolynomialForm(Simplify.expand(body - line), in: "x"), gap.degree == 2, gap.coefficient(2).symbols.isEmpty, r.ranges.allSatisfy({ $0.letter == k }) {
                let test = Simplify.expand(gap.coefficient(1) * gap.coefficient(1) - Expr.integer(4) * gap.coefficient(2) * gap.coefficient(0))
                guard test.symbols == [k], let values = zeros(test, k, within: r.ranges), !values.isEmpty, has(" values ", r.whole) || values.count == 1 else { return nil }
                var found = Found(question: "\(k), where y = \(Format.text(line)) touches \(c.written)", steps: [
                    Step("Put the line equal to the curve", "Then bring everything to one side.", [MathLine(Simplify.expand(body - line), .zero)]),
                    Step("A tangent meets it once, so b² − 4ac = 0", "", [MathLine(test, .zero)] + values.map { MathLine(.symbol(k), $0) })
                        .hinted("Make b² − 4ac equal to 0", "A tangent meets the curve just once, so the quadratic has one repeated root.")])
                answers(&found, values, k, r)
                return found
            }
            guard slope.symbols.isSubset(of: ["x"]), m.symbols.isEmpty, b.symbols.union(body.symbols).subtracting(["x"]) == [k], let roots = zeros(slope - m, "x", within: r.ranges), !roots.isEmpty else { return nil }
            var found = Found(question: "\(k), where y = \(Format.text(line)) touches \(c.written)", steps: steps)
            found.steps.append(Step("The line and the curve have the same gradient where they touch", "", [MathLine(slope, m)] + roots.map { MathLine(.symbol("x"), $0) })
                .hinted("Put dy/dx equal to the line's gradient", "A tangent and its curve have the same gradient where they touch."))
            var values: [Expr] = []
            for root in roots {
                let y = neat(body.substituting("x", with: root))
                guard let one = linear([line.substituting("x", with: root) - y], [k])?[k] else { return nil }
                found.steps.append(Step("They have the same y there too", "", [MathLine(line.substituting("x", with: root), y), MathLine(.symbol(k), one)])
                    .hinted("Put the line equal to the curve there", "They touch, so they have the same y at that x as well."))
                values.append(one)
            }
            guard has(" values ", r.whole) || values.count == 1 else { return nil }
            found.answers = values.map { MathLine(.symbol(k), $0) }
            found.belongTogether = false
            return found
        }
        // The curve, whose own letter isn't one of those. ("The tangent at x = 1 is parallel to y = 5x.")
        let along = r.gradientOfLine(isNormal: false)
        r.lift()
        guard let c = curve(&r), let body = c.body, let (steps, slope) = derived(c), body.symbols.subtracting([c.x]) == Set(wanted) else { return nil }
        let second = Calculus.differentiated(Simplify.run(slope), c.x)
        // "y = x³ − 6x² + 9x + k touches the x-axis": it turns there, so a turning point's y is 0.
        if wanted.count == 1, !slope.contains(wanted[0]), let g = r.take(#"(?:(?:and|which|that|has|its|a|the|curve) )*(?:touch(?:es|ing)? (?:the )?xaxis|(?:(?:local )?(maximum|minimum) (?:turning )?|stationary |turning )points? (?:(?:lies|lying|is|which|that) )*on (?:the )?xaxis)"#) {
            guard slope.symbols == [c.x], let roots = zeros(slope, c.x, within: r.ranges) else { return nil }
            let there = roots.filter { root in let bend = second.substituting(c.x, with: root).evaluate() ?? 0; return abs(bend) > 1e-9 && (g[1].isEmpty || (bend > 0) == (g[1] == "minimum")) }
            if there.count == 1, there.count == roots.count, let (steps, value) = squared(body, c.x, wanted[0], .zero, "Make that y equal 0", "The turning point is on the x-axis, and y is 0 there.", r) {
                return Found(question: "\(wanted[0]), where \(c.written) touches the \(c.x)-axis", answers: [MathLine(.symbol(wanted[0]), value)], steps: steps)
            }
            guard there.count == roots.count || !g[1].isEmpty, !there.isEmpty, has(" values ", r.whole) || there.count == 1 else { return nil }
            var found = Found(question: "\(wanted[0]), where \(c.written) touches the \(c.x)-axis", steps: steps + Calculus.solving(slope, c.x, there.map { MathLine(.symbol(c.x), $0) }, "Find where the curve turns", "It only touches the axis, so the gradient is zero there."))
            for root in there {
                let level = neat(body.substituting(c.x, with: root))
                guard let one = linear([level], wanted)?[wanted[0]] else { return nil }
                found.steps.append(Step("At \(c.x) = \(Format.text(root)), \(c.y) is 0", "", [MathLine(level, .zero), MathLine(.symbol(wanted[0]), one)])
                    .hinted("Make \(c.y) zero at that \(c.x)", "It's on the axis there, so put \(c.x) into the curve and make it zero."))
                found.answers.append(MathLine(.symbol(wanted[0]), one))
            }
            return found
        }
        var conditions: [(Expr, String)] = [], checks: [(Expr, String)] = []
        /// The place in a condition: x, and y if it's a point.
        func spot(_ place: String) -> (x: Expr, y: Expr?)? {
            guard let k = Int(place) else { return nil }
            switch r.facts[k] {
            case .value(let name, let value): return name == c.x ? (value, nil) : nil
            case .point(_, let x, let y): return (x, y)
            case .number(let value): return (value, nil)
            default: return nil
            }
        }
        func through(_ p: (x: Expr, y: Expr?)) { if let y = p.y { conditions.append((body.substituting(c.x, with: p.x) - y, "It goes through (\(Format.text(p.x)), \(Format.text(y))).")) } }
        let at = #"(?: ?(?:at|when|where|with|for|of|is|the|point|points|which|xcoordinates?|and|,))*"#
        if let touching {
            guard let p = spot(String(touching.place)), let shape = PolynomialForm(touching.line, in: "x"), c.x == "x" else { return nil }
            conditions.append((slope.substituting(c.x, with: p.x) - shape.coefficient(1), "The tangent's gradient is \(Format.text(shape.coefficient(1))), so the curve's is too at \(c.x) = \(Format.text(p.x))."))
            let level = neat(touching.line.substituting("x", with: p.x))
            if let y = p.y, y.symbols.isEmpty { guard isSame(y, level) else { return nil } }
            conditions.append((body.substituting(c.x, with: p.x) - level, "The tangent goes through (\(Format.text(p.x)), \(Format.text(level))), and so does the curve."))
        }
        if let along {
            guard let g = r.take(#"(?:(?:the|a|its) )?(?:tangent|normal|gradient)(?: (?:to|of) (?:the )?curve)?"# + at + " «VP»"), let p = spot(g[1]) else { return nil }
            conditions.append((slope.substituting(c.x, with: p.x) - along.gradient, along.why)); through(p)
        }
        // "It has a maximum value of 7", where the letter is only a number on the end.
        if wanted.count == 1, !slope.contains(wanted[0]), let g = r.take(#"(?:(?:has|have|with|and) )*(?:a |its |the )*(?:local )?(maximum|minimum)(?: value)? (?:of|is|equal to|equals) «N»"#), let level = r.number(g[2]) {
            guard slope.symbols == [c.x], let roots = zeros(slope, c.x, within: r.ranges) else { return nil }
            let there = roots.filter { root in (second.substituting(c.x, with: root).evaluate() ?? 0) * (g[1] == "maximum" ? -1 : 1) > 1e-9 }
            guard there.count == 1 else { return nil }
            conditions.append((body.substituting(c.x, with: there[0]) - level, "The gradient is 0 at \(c.x) = \(Format.text(there[0])), a \(g[1]), so y is \(Format.text(level)) there."))
        }
        for _ in 0..<4 {
            if let g = r.take(#"(?:(?:has|have|with|and) )*(?:a |its |the |two )*(?:local )?(stationary|turning|minimum|maximum|critical) (?:points?|values?)"# + at + #" «VPN»(?:"# + at + #" «VPN»)?"#) {
                for place in g.dropFirst(2) where !place.isEmpty {
                    guard let p = spot(place) else { return nil }
                    conditions.append((slope.substituting(c.x, with: p.x), "The gradient is 0 at \(c.x) = \(Format.text(p.x))."))
                    through(p)
                    if g[1] == "minimum" || g[1] == "maximum" { checks.append((second.substituting(c.x, with: p.x), g[1])) }
                }
                continue
            }
            if let g = r.take(#"(?:(?:has|have|with|and|the|a) )*(?:gradient|slope)(?: of(?: (?:the )?(?:curve|tangent|tangent to (?:the )?curve))?)?"# + at + #" «VP»(?: ?(?:is|equals|equal to|of|the|has|gradient|and))* «N»"#), let p = spot(g[1]), let m = r.number(g[2]) {
                conditions.append((slope.substituting(c.x, with: p.x) - m, "The gradient is \(Format.text(m)) at \(c.x) = \(Format.text(p.x)).")); through(p); continue
            }
            // "When x = 1, dy/dx = 8 and y = 5."
            if let g = r.take(#"(?:when|at|where) «V»(?: ,)? «H»(?:(?: ,)?(?: and)? «V»)?"#), let i = Int(g[1]), let k = Int(g[2]), case .value(c.x, let a) = r.facts[i], case .derivativeIs(let derivative, let m) = r.facts[k], derivative.order <= 2, m.symbols.isEmpty {
                conditions.append(((derivative.order == 1 ? slope : second).substituting(c.x, with: a) - m, "\(derivative.name) = \(Format.text(m)) at \(c.x) = \(Format.text(a))."))
                if let j = Int(g[3]) { guard case .value(c.y, let b) = r.facts[j] else { return nil }; through((a, b)) }
                continue
            }
            // "When x = 1, y = 5 and dy/dx = 8."
            if let g = r.take(#"(?:when|at|where) «V»(?: ,)?(?: (?:and|then))? «V»(?:(?: ,)?(?: and)? «H»)?"#), let i = Int(g[1]), let j = Int(g[2]), case .value(c.x, let a) = r.facts[i], case .value(c.y, let b) = r.facts[j] {
                through((a, b))
                if let k = Int(g[3]) {
                    guard case .derivativeIs(let derivative, let m) = r.facts[k], derivative.order <= 2, m.symbols.isEmpty else { return nil }
                    conditions.append(((derivative.order == 1 ? slope : second).substituting(c.x, with: a) - m, "\(derivative.name) = \(Format.text(m)) at \(c.x) = \(Format.text(a))."))
                }
                continue
            }
            // "At the point where x = 2 the gradient is 11."
            if let g = r.take(#"(?:at |when |where )(?:the )?(?:point )?(?:where |when |with )?«VP»(?: ,)?(?: (?:the|its|curve|has|a))* (?:gradient|slope)(?: of (?:the )?(?:curve|tangent|tangent to (?:the )?curve))?(?: ?(?:is|equals|equal to|of))* «N»"#), let p = spot(g[1]), let m = r.number(g[2]) {
                conditions.append((slope.substituting(c.x, with: p.x) - m, "The gradient is \(Format.text(m)) at \(c.x) = \(Format.text(p.x)).")); through(p); continue
            }
            if let g = r.take(#"(?:(?:has|have|with|and|the|a|its) )*(?:gradient|slope)(?: of (?:the )?(?:curve|tangent|tangent to (?:the )?curve))?(?: ?(?:is|equals|equal to|of))* «N»"# + at + #" «VP»"#), let m = r.number(g[1]), let p = spot(g[2]) {
                conditions.append((slope.substituting(c.x, with: p.x) - m, "The gradient is \(Format.text(m)) at \(c.x) = \(Format.text(p.x)).")); through(p); continue
            }
            if let g = r.take(#"«H»"# + at + #" «VP»"#), let k = Int(g[1]), case .derivativeIs(let derivative, let m) = r.facts[k], derivative.order <= 2, m.symbols.isEmpty, let p = spot(g[2]) {
                conditions.append(((derivative.order == 1 ? slope : second).substituting(c.x, with: p.x) - m, "\(derivative.name) = \(Format.text(m)) at \(c.x) = \(Format.text(p.x)).")); through(p); continue
            }
            if let g = r.take("«W»"), let k = Int(g[1]), case .valueAtIs(let name, let order, let x, let m) = r.facts[k], name == c.y, order <= 2 {
                conditions.append((([body, slope, second][order]).substituting(c.x, with: x) - m, "\(name)\(primes(order))(\(Format.text(x))) = \(Format.text(m)).")); continue
            }
            if let g = r.take(#"(?:(?:and|it|curve|which|that|the) )*(?:passes|passing|goes|going) through(?: the)?(?: points?)? «P»(?: and «P»)?|(?:(?:and|the|points?) )*«P»(?: and «P»)?(?: (?:lies?|is|are) on(?: the)? curve)?"#) {
                for place in g.dropFirst() where !place.isEmpty { guard let p = spot(place) else { return nil }; through(p) }
                continue
            }
            break
        }
        let names = Array(Set(wanted)).sorted()
        guard conditions.count >= names.count, conditions.count <= 4, let answers = linear(conditions.map(\.0), names), names.allSatisfy({ answers[$0] != nil }) else { return nil }
        func filled(_ e: Expr) -> Expr { names.reduce(e) { $0.substituting($1, with: answers[$1]!) } }
        guard conditions.allSatisfy({ abs(filled($0.0).evaluate() ?? 1) < 1e-9 }) else { return nil }
        if checks.allSatisfy({ (filled($0.0).evaluate() ?? 0) * ($0.1 == "minimum" ? 1 : -1) > 1e-12 }), let steps = turned(body, c.x, conditions, answers, r) {
            return Found(question: c.written, answers: wanted.map { MathLine(.symbol($0), answers[$0]!) }, steps: steps)
        }
        for (bend, kind) in checks { guard let size = filled(bend).evaluate(), abs(size) > 1e-12, (size > 0) == (kind == "minimum") else { return nil } }
        var found = Found(question: c.written, steps: steps)
        found.steps.append(Step(conditions.count == 1 ? "Make an equation from what's given" : "Make equations from what's given", "Put what you're told into the curve or its derivative. " + conditions.map(\.1).joined(separator: " "), conditions.map { condition in
            // (Both sides as they come: k + 2 = 5, with nothing taken across yet.)
            if case .add(let sides) = condition.0, sides.count == 2, case .multiply(let minus) = sides[1], minus.count == 2, minus[0] == .minusOne { return MathLine(Simplify.run(sides[0]), Simplify.run(minus[1])) }
            return MathLine(Simplify.run(condition.0), .zero)
        }))
        found.steps.append(Step(names.count == 1 ? "Solve for \(names[0])" : "Solve them together", names.count == 1 ? "Get \(names[0]) on its own." : "Add or subtract them to lose a letter, or put one into the other.", wanted.map { MathLine(.symbol($0), answers[$0]!) }))
        found.answers = wanted.map { MathLine(.symbol($0), answers[$0]!) }
        return found
    }

    /// Whether it's a quadratic asked about without a word of calculus, so its turning point is a GCSE one.
    private static func isPlainQuadratic(_ body: Expr, _ x: String, _ r: Reading) -> Bool {
        x == "x" && PolynomialForm(body, in: x)?.degree == 2 && !has("differentiat|deriv|gradient|stationary|calculus|«S|d[a-z]/d", r.whole)
    }

    /// y = x² − 6x + k, with a minimum of 5: the square completed, then its last number made equal to 5.
    private static func squared(_ body: Expr, _ x: String, _ letter: String, _ level: Expr, _ title: String, _ why: String, _ r: Reading) -> (steps: [Step], value: Expr)? {
        guard isPlainQuadratic(body, x, r), let (_, _, q, steps) = GraphReader.completed(body), let value = linear([q - level], [letter])?[letter] else { return nil }
        return (steps + [Step(title, why, [MathLine(q, level)]), Step("Solve for \(letter)", "Get \(letter) on its own.", [MathLine(.symbol(letter), value)])], value)
    }

    /// The same for what's known of its turning point: where it is, or its height.
    private static func turned(_ body: Expr, _ x: String, _ conditions: [(Expr, String)], _ answers: [String: Expr], _ r: Reading) -> [Step]? {
        guard isPlainQuadratic(body, x, r), conditions[0].1.hasPrefix("The gradient is 0 at"), let form = PolynomialForm(body, in: x), form.coefficient(2).symbols.isEmpty else { return nil }
        let whole = answers.reduce(body) { $0.substituting($1.key, with: $1.value) }
        guard let (_, p, q, _) = GraphReader.completed(whole), p.symbols.isEmpty, q.symbols.isEmpty else { return nil }
        if conditions.count == 1, answers.count == 1, let letter = answers.keys.first { return squared(body, x, letter, q, "Make that y equal \(Format.text(q))", "The turning point's y is the greatest or least value.", r)?.steps }
        let ends = [form.coefficient(1), form.coefficient(0)]
        guard conditions.count == 2, conditions[1].1.hasPrefix("It goes through"), answers.count == 2, Set(ends) == Set(answers.keys.map { .symbol($0) }) else { return nil }
        return GraphReader.fromTurning(body, GraphReader.Point(x: p, y: q))?.steps
    }

    /// Letters from equations (each nought) that they're all in to the first power.
    static func linear(_ equations: [Expr], _ names: [String]) -> [String: Expr]? {
        var rows: [[Rational]] = []
        for equation in equations {
            var row: [Rational] = [], rest = Simplify.expand(equation)
            for name in names {
                guard let form = PolynomialForm(rest, in: name), form.degree <= 1, case .number(.exact(let k)) = Simplify.run(form.coefficient(1)) else { return nil }
                row.append(k)
                rest = Simplify.expand(form.coefficient(0))
            }
            guard case .number(.exact(let constant)) = rest, let negative = Rational(0) - constant else { return nil }
            rows.append(row + [negative])
        }
        for column in names.indices {
            guard let pivot = rows.indices.dropFirst(column).first(where: { !rows[$0][column].isZero }) else { return nil }
            rows.swapAt(column, pivot)
            for k in rows.indices where k != column && !rows[k][column].isZero {
                guard let times = rows[k][column] / rows[column][column] else { return nil }
                for j in rows[k].indices { guard let part = times * rows[column][j], let next = rows[k][j] - part else { return nil }; rows[k][j] = next }
            }
        }
        var found: [String: Expr] = [:]
        for (k, name) in names.enumerated() { guard let value = rows[k][names.count] / rows[k][k] else { return nil }; found[name] = .number(.exact(value)) }
        // (More equations than letters: the others have to agree.)
        guard rows.dropFirst(names.count).allSatisfy({ $0.allSatisfy(\.isZero) }) else { return nil }
        return found
    }

    // MARK: Connected rates

    private struct Measure { var word: String; var letter: String; var formula: Expr; var dimension: Int }
    /// What there is to know about each shape, by the one length it's made from.
    private static func measures(_ shape: String) -> (length: [String], letter: String, all: [Measure])? {
        let r = Expr.symbol("r"), x = Expr.symbol("x")
        switch shape {
        case "circle": return (["radius"], "r", [Measure(word: "area", letter: "A", formula: .pi * .power(r, .two), dimension: 2), Measure(word: "circumference", letter: "C", formula: .two * .pi * r, dimension: 1)])
        case "sphere": return (["radius"], "r", [Measure(word: "volume", letter: "V", formula: .fraction(4, 3) * .pi * .power(r, .integer(3)), dimension: 3), Measure(word: "surface area", letter: "A", formula: .integer(4) * .pi * .power(r, .two), dimension: 2)])
        case "cube": return (["side", "edge", "side length", "edge length", "length"], "x", [Measure(word: "volume", letter: "V", formula: .power(x, .integer(3)), dimension: 3), Measure(word: "surface area", letter: "A", formula: .integer(6) * .power(x, .two), dimension: 2)])
        case "square": return (["side", "side length", "length"], "x", [Measure(word: "area", letter: "A", formula: .power(x, .two), dimension: 2), Measure(word: "perimeter", letter: "P", formula: .integer(4) * x, dimension: 1)])
        default: return nil
        }
    }

    private static let grows = #"(?:is |are |be |its )?(?:increas(?:es|ing|e)|grow(?:s|ing)|expand(?:s|ing)|ris(?:es|ing))"#
    private static let shrinks = #"(?:is |are |be |its )?(?:decreas(?:es|ing|e)|shrink(?:s|ing)|contract(?:s|ing)|fall(?:s|ing))"#

    static func connected(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.form == nil, r.terms.isEmpty, r.respect == nil || r.respect == "t" || r.respect == "time" else { return nil }
        var rate: Expr?, rateOf = "", rateUnit: String?, asked = "", sign = 0
        var relation: (up: String, by: String, formula: Expr?, slope: Expr)?
        var names: [String: String] = [:], shape = "", steps: [Step] = []
        // dV/dt = 12, V = 4x³: find dx/dt.
        if r.facts.contains(where: { if case .derivative(let d, _) = $0 { d.by == "t" && d.order == 1 } else { false } }), r.facts.contains(where: { if case .derivativeIs(let d, _) = $0 { d.by == "t" } else { false } }) {
            var lengths: [(String, Expr)] = []
            for (place, fact) in r.facts.enumerated() where !r.used.contains(place) {
                if case .derivativeIs(let d, let value) = fact, d.order == 1, d.by == "t", value.symbols.isEmpty, let of = d.of, rate == nil { rate = value; rateOf = of; rateUnit = r.units[place]; r.use(place) }
            }
            guard rate != nil, let g = r.take(#"(?:the )?(?:value of |rate of change )?«G»"#), let k = Int(g[1]), case .derivative(let d, _) = r.facts[k], d.by == "t", let of = d.of else { return nil }
            asked = of
            guard asked != rateOf else { return nil }
            if let g = r.take("«H»"), let k = Int(g[1]), case .derivativeIs(let d, let slope) = r.facts[k], d.order == 1, let up = d.of, let by = d.by, by != "t" { relation = (up, by, nil, slope) }
            else if r.take(#"(?:the )?(?:volume|surface area|area|circumference)(?: of (?:a|an|the) [a-z]+(?: [a-z]+)?)?(?: ,)?(?: is)?(?= «D)"#) != nil || true, let c = curve(&r), let body = c.body, !c.isUnnamed { relation = (c.y, c.x, body, Calculus.differentiated(Simplify.run(body), c.x)) }
            guard let relation, Set([relation.up, relation.by]) == [asked, rateOf] else { return nil }
            for _ in 0..<2 { if let g = r.take(#"(?:when |at |where |the instant |and )*«V»"#), let k = Int(g[1]), case .value(let name, let value) = r.facts[k] { lengths.append((name, value)) } }
            guard lengths.count == 1 else { return nil }
            return chain(relation, rate!, rateOf, rateUnit, asked, 0, lengths[0], nil, r, steps, [:])
        }
        // A shape, and the words for what's changing.
        for (word, name) in [("circle|circular (?:disc|patch|pool|ripple|stain|oil slick|puddle|plate|ink blot|blot)", "circle"), ("sphere|(?:spherical )?(?:balloon|bubble|ball|snowball)|spherical (?:object|mass|drop|raindrop)", "sphere"), ("cube|(?:metal |ice )cube", "cube"), ("square", "square")] {
            if r.take("(?:the |a |an )?(?:\(word))(?: s)?(?= )") != nil {
                guard shape.isEmpty else { return nil }
                shape = name
                for _ in 0..<4 { if r.take("(?:the |a |an |its )?(?:\(word)|balloon|bubble|stain|disc|patch|ball)(?: s)?") == nil { break } }
            }
        }
        guard let (lengths, letter, all) = measures(shape) else { return nil }
        // "The balloon stays spherical": said, not asked.
        r.take(#"(?:which |that |and |it )*(?:remains?|stays?|is assumed to (?:be|remain)|is)(?: a)? (?:spherical|circular|sphere|circle|cube|square)(?: at all times| throughout)?"#)
        let long = lengths.sorted { $0.count > $1.count }.joined(separator: "|")
        let words = (all.map(\.word).sorted { $0.count > $1.count }.joined(separator: "|")) + "|" + long
        func kind(_ word: String) -> String { lengths.contains(word) ? letter : (all.first { $0.word == word }?.letter ?? "?") }
        let of = #"(?: ?(?:of|the|its|a|each|«L»|cm|mm|m|,))*"#
        // "The rate of change of the volume of a sphere with respect to its radius": how the formula changes.
        if let g = r.take(#"(?:the )?(?:exact )?rate of change of (?:the )?(volume|surface area|area|circumference|perimeter)(?: of)?(?: its)?(?: ,)? with respect to (?:the |its )?(radius|side length|side|edge length|edge|length)"#) {
            guard let measure = all.first(where: { $0.word == g[1] }), lengths.contains(g[2]), let w = r.take("(?:(?:when|at|the|its|where) )*(?:(?:\(long))\(of)(?: ?(?:is|equals|=))* «N»|«V»)"), let place = Reading.places(in: w[0]).last else { return nil }
            var at: Expr?
            if case .number(let value) = r.facts[place] { at = value }
            if case .value(letter, let value) = r.facts[place] { at = value }
            guard let at else { return nil }
            let slope = Calculus.differentiated(Simplify.run(measure.formula), letter), name = "d\(measure.letter)/d\(letter)"
            let there = neat(slope.substituting(letter, with: at)), (answer, near) = value(there, r)
            var found = Found(question: "\(name) when \(letter) = \(Format.text(at))", steps: [Step("Write the formula", "You need the \(measure.word) of a \(shape).", [MathLine(.symbol(measure.letter), measure.formula)]),
                Step("Differentiate with respect to \(letter)", Calculus.words([measure.formula], letter), [MathLine(.symbol(name), slope)]), Step("Put in \(letter) = \(Format.text(at))", "Put it into \(name), not into the formula you started with.", [MathLine(.symbol(name), shown(there))])])
            found.answers = [MathLine(.symbol(name), answer)]
            found.approximation = near
            return found
        }
        r.take(#"(?:is )?(?:expands|contracts|expanding|contracting|is heated|is cooled)(?: (?:when|as|and) (?:it )?(?:is |being )?(?:heated|cooled|warmed))?(?: (?:so|such))? that"#)
        r.take(#"(?:is )?being (?:inflated|deflated|blown up|filled|emptied|heated|cooled)(?= \.)"#)
        r.take(#"(?:is )?(?:grow(?:s|ing)|spread(?:s|ing)|expand(?:s|ing)|form(?:s|ed)|chang(?:es|ing)|melt(?:s|ing)|inflated)(?: (?:so|such|in such a way))? that"#)
        // "At time t seconds the radius of a sphere is r cm, and its volume is V cm³."
        if let g = r.take(#"(?:at|after) (?:time )?«L»(?: ,)?(?= (?:the|its|a) )"#), r.letter(g[1]) != "t" { return nil }
        for _ in 0..<3 {
            guard let g = r.take("(?:and |, )*(?:(?:the|its) )?(\(words)) (?:of )?(?:the |a |its )?(?:is )?«L»(?: ,)?(?: and)?(?= (?:\\.|the|its|,) )"), let name = r.letter(g[2]) else { break }
            names[kind(g[1])] = name
        }
        // Known: "the radius is increasing at a rate of 3 cm/s", "air is pumped in at 50 cm³/s".
        if let g = r.take("(?:(?:the|its|each) )*(\(words))\(of) (?:(\(grows))|(\(shrinks)))(?: ?(?:at|by|a|constant|steady|the|rate|of))* «N»") {
            guard let place = Reading.places(in: g[0]).last, case .number(let value) = r.facts[place] else { return nil }
            rate = g.contains { has("^(?:\(shrinks))$", $0) } ? neat(-value) : value
            rateOf = kind(g[1]); rateUnit = r.units[place]
            for k in Reading.places(in: g[0]).dropLast() { if case .letter(let name) = r.facts[k] { names[rateOf] = name } }
        } else if let g = r.take(#"(?:(?:air|gas|helium|water|it) )?(?:is )?(?:being )?(pumped into|blown into|inflated|blown up|pumped out of|released from|leaks (?:out )?(?:of|from)|leaking (?:out )?(?:of|from)|escapes from|escaping from|deflated)(?: ?(?:at|so|that|a|constant|steady|the|rate|of|it))* «N»"#), let value = r.number(g[2]) {
            guard shape == "sphere" else { return nil }
            rateOf = "V"; rateUnit = r.units[Int(g[2])!]
            rate = has("into|inflated|up", g[1]) ? value : neat(-value)
        }
        guard let rate else { return nil }
        // Asked: "the rate at which x increases", x being the side.
        if let g = r.take("(?:the )?(?:exact )?rate (?:at which «L» (?:(\(grows))|(\(shrinks))|(?:is )?chang(?:es|ing))|of (?:(increase)|(decrease)|change) (?:of|in) «L»)"), let name = r.letter(g[1]) ?? r.letter(g.last ?? "") {
            asked = names.first { $0.value == name }?.key ?? (name == letter || all.contains { $0.letter == name } ? name : "")
            sign = g.contains("increase") || g.contains { has("^(?:\(grows))$", $0) } ? 1 : (g.contains("decrease") || g.contains { has("^(?:\(shrinks))$", $0) } ? -1 : 0)
            guard !asked.isEmpty else { return nil }
        } else
        // "The rate at which the area is increasing", "the rate of increase of its volume".
        if let g = r.take("(?:the )?(?:exact )?rate (?:at which|that) (?:(?:the|its) )*(\(words))\(of) (?:(\(grows))|(\(shrinks))|(?:is )?chang(?:es|ing))") {
            asked = kind(g[1]); sign = g.contains { has("^(?:\(grows))$", $0) } ? 1 : (g.contains { has("^(?:\(shrinks))$", $0) } ? -1 : 0)
        } else if let g = r.take("(?:the )?(?:exact )?rate of (increase|decrease|change)(?: ?(?:of|in|the|its))* (\(words))(?: of)?") {
            asked = kind(g[2]); sign = ["increase": 1, "decrease": -1][g[1]] ?? 0
        }
        else if let g = r.take("how (?:fast|quickly) (?:is|does) (?:(?:the|its) )*(\(words))\(of) (?:(\(grows))|(\(shrinks))|chang(?:es?|ing))") {
            asked = kind(g[1]); sign = g.contains { has("^(?:\(grows))$", $0) } ? 1 : (g.contains { has("^(?:\(shrinks))$", $0) } ? -1 : 0)
        }
        else if let g = r.take(#"(?:the )?(?:value of )?«G»"#), let k = Int(g[1]), case .derivative(let d, _) = r.facts[k], d.by == "t", d.order == 1, let of = d.of {
            // "Find dx/dt when the side x is 8 cm."
            if r.sees("(?:\(long)) «L»") , let g = Patterns.expression(pattern: "(?:\(long)) «L(\\d+)»")?.firstMatch(in: r.text, range: NSRange(r.text.startIndex..., in: r.text)), let place = Swift.Range(g.range(at: 1), in: r.text), let name = r.letter(String(r.text[place])) { names[letter] = name }
            asked = names.first { $0.value == of }?.key ?? (of == letter || all.contains { $0.letter == of } ? of : (of == "S" && all.contains { $0.letter == "A" } ? "A" : ""))
        }
        guard !asked.isEmpty, asked != rateOf, asked == letter || rateOf == letter else { return nil }
        // When: "when the radius is 5 cm", "when r = 4".
        var when: (String, Expr)?, whenUnit: String?
        if let g = r.take("(?:(?:when|at|the|instant|its|time|moment|that|each) )*(\(words))\(of)(?: ?(?:is|equals|has|length|reaches|=))* «N»"), let place = Reading.places(in: g[0]).last, case .number(let value) = r.facts[place] { when = (kind(g[1]), value); whenUnit = r.units[place] }
        else if let g = r.take(#"(?:(?:when|at|the|instant|its|time|moment) )*«V»"#), let place = Int(g[1]), case .value(let name, let value) = r.facts[place] {
            guard name == letter || name == names[letter] || name == names[rateOf] || all.contains(where: { $0.letter == name }) else { return nil }
            when = (name == names[letter] ? letter : name, value); whenUnit = r.units[place]
        }
        guard let when else { return nil }
        let measure = all.first { $0.letter == (asked == letter ? rateOf : asked) }!
        let slope = Calculus.differentiated(Simplify.run(measure.formula), letter)
        // The answer's unit, from the ones given; they have to go together.
        var unit: String?
        if let rateUnit {
            let parts = rateUnit.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            let size = parts[0].filter { $0.isLetter }, power = parts[0].hasSuffix("³") ? 3 : (parts[0].hasSuffix("²") ? 2 : 1)
            guard power == (rateOf == letter ? 1 : measure.dimension) else { return nil }
            if let whenUnit { guard whenUnit.filter(\.isLetter) == size else { return nil } }
            unit = size + ["", "", "²", "³"][asked == letter ? 1 : measure.dimension] + "/" + parts[1]
        }
        steps.append(Step("Write the formula", "You need the \(measure.word) of a \(shape).", [MathLine(.symbol(measure.letter), measure.formula)]))
        return chain((measure.letter, letter, measure.formula, slope), rate, rateOf, nil, asked, sign, when, unit, r, steps, names)
    }

    private static func chain(_ relation: (up: String, by: String, formula: Expr?, slope: Expr), _ rate: Expr, _ rateOf: String, _ rateUnit: String?, _ asked: String, _ sign: Int, _ when: (String, Expr), _ unit: String?, _ r: Reading, _ lead: [Step], _ names: [String: String]) -> Found? {
        var steps = lead, place = when.1
        guard relation.slope.symbols.isSubset(of: [relation.by]) else { return nil }
        steps.append(Step("Differentiate with respect to \(relation.by)", relation.formula.map { Calculus.words([$0], relation.by) } ?? "", [MathLine(.symbol("d\(relation.up)/d\(relation.by)"), relation.slope)]))
        if when.0 == relation.up {
            // The amount is known, not the length it's made from.
            guard let formula = relation.formula, let roots = zeros(formula - when.1, relation.by, within: r.ranges + [Range(letter: relation.by, low: .zero)]), roots.count == 1 else { return nil }
            place = roots[0]
            steps.append(Step("Find \(relation.by) at that moment", "Put \(relation.up) into the formula and solve for \(relation.by).", [MathLine(formula, when.1), MathLine(.symbol(relation.by), place)]))
        } else if when.0 != relation.by { return nil }
        let there = neat(relation.slope.substituting(relation.by, with: place))
        guard let size = there.evaluate(), abs(size) > 1e-12 else { return nil }
        steps.append(Step("Put in \(relation.by) = \(Format.text(place))", "Put it into d\(relation.up)/d\(relation.by).", [MathLine(.symbol("d\(relation.up)/d\(relation.by)"), shown(there))]))
        let answer = neat(asked == relation.up ? there * rate : rate / there)
        let (up, by) = ("d\(relation.up)/dt", "d\(relation.by)/dt")
        steps.append(Step("Use the chain rule", asked == relation.up ? "\(up) = d\(relation.up)/d\(relation.by) × \(by)" : "\(by) = \(up) ÷ d\(relation.up)/d\(relation.by)",
                          [MathLine(.symbol("d\(asked)/dt"), .multiply(asked == relation.up ? [shown(there), rate] : [rate, .power(shown(there), .minusOne)]), shown(answer))]))
        guard let number = answer.evaluate() else { return nil }
        // Asked how fast it grows, when it's shrinking: the question was misread.
        if sign != 0, number != 0, (number > 0) != (sign > 0) { return nil }
        let (written, near) = value(sign < 0 ? neat(-answer) : answer, r)
        var found = Found(question: "d\(asked)/dt when \(when.0) = \(Format.text(when.1))", steps: steps)
        found.answers = [MathLine(sign < 0 ? .symbol("rate of decrease") : .symbol("d\(asked)/dt"), written, suffix: unit)]
        found.approximation = near
        return found
    }

    private static func largestRectangle(_ perimeter: Expr, _ unit: String?, _ r: Reading) -> Found? {
        guard let size = perimeter.evaluate(), size > 0 else { return nil }
        let x = Expr.symbol("x"), half = neat(perimeter / .two), area = Simplify.expand(x * (half - x)), slope = Calculus.differentiated(area, "x"), side = neat(perimeter / .integer(4)), most = neat(side * side)
        var found = Found(question: "largest area with perimeter \(Format.text(perimeter))")
        found.steps = [Step("Write the area with one letter", "If one side is x, the other is \(Format.text(half)) − x, as the two add up to half the perimeter.", [MathLine(.symbol("A"), x * (half - x), area)])
                           .hinted(nil, "Call one side x. The two different sides add up to half the perimeter, which gives you the other."),
                       Step("Differentiate and put it equal to 0", "At the greatest area the gradient is zero.", [MathLine(.symbol("dA/dx"), slope), MathLine(slope, .zero), MathLine(x, side)]),
                       Step("Check it's a maximum", "The second derivative is −2, which is negative.", []).hinted(nil, "Differentiate again: negative means a maximum."),
                       Step("Find the area", "Both sides are \(Format.text(side)), so it's a square.", [MathLine(.symbol("A"), most)]).hinted(nil, "Put x back into your formula for the area.")]
        let (answer, near) = value(most, r)
        found.answers = [MathLine(.symbol("area"), answer, suffix: unit.map { $0 + "²" })]
        found.approximation = near
        return found
    }

    // MARK: Rates joined by a formula that's given

    /// "The volume is V = 4h³/27. Water flows in at 8 cm³/s. How fast is the depth rising when h = 6?"
    static func flowing(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.form == nil, r.terms.isEmpty, r.respect == nil || r.respect == "t", has(#" (?:rate|fast|quickly|«G) ?"#, r.whole) || r.whole.contains("«G") else { return nil }
        let definitions = r.facts.compactMap { fact -> (String, Expr)? in if case .definition(let name, nil, let body) = fact { (name, body) } else { nil } }
        guard definitions.count == 1, let (up, body) = definitions.first, body.symbols.count == 1, let by = body.symbols.first, by != "t", up != "y", up != "t" else { return nil }
        let nouns = "surface area|cross sectional area|volume|area|radius|height|depth|side length|edge length|length|side|edge|width|circumference|perimeter"
        // What each noun's letter is, said somewhere: "the depth is h cm", "h is the depth", "the volume is V = …".
        func letter(called noun: String) -> String? {
            let after = #"(?: of (?:the |a |each )?[a-z]+(?: [a-z]+){0,3}?)?(?: ,)?(?: is| is given by)?(?: ,)? «[LD](\d+)»"#
            var found = Set<String>()
            for pattern in ["\\b\(noun)\(after)", "«[LD](\\d+)» (?:is|represents|denotes) (?:the )?\(noun)\\b"] {
                guard let regex = Patterns.expression(pattern: pattern) else { continue }
                for match in regex.matches(in: r.whole, range: NSRange(r.whole.startIndex..., in: r.whole)) {
                    guard let place = Swift.Range(match.range(at: 1), in: r.whole).flatMap({ Int(r.whole[$0]) }) else { continue }
                    switch r.facts[place] { case .letter(let name), .definition(let name, _, _): found.insert(name); default: break }
                }
            }
            if found.isEmpty, let usual = ["volume": ["V"], "area": ["A"], "surface area": ["S", "A"], "radius": ["r"], "height": ["h"], "depth": ["h", "d"]][noun]?.first(where: { [up, by].contains($0) }) { return usual }
            return found.count == 1 ? found.first : nil
        }
        let thing = "(?:(?:the |its )?(\(nouns))(?: of (?:the |a |its )?[a-z]+(?: [a-z]+){0,2}?)?(?: ,)?(?: «L»)?|«L»)"
        func name(_ noun: String, _ a: String, _ b: String) -> String? {
            let said = [r.letter(a), r.letter(b), noun.isEmpty ? nil : letter(called: noun)].compactMap { $0 }
            return Set(said).count == 1 ? said[0] : nil
        }
        // Known.
        var rate: Expr?, rateOf = "", rateUnit: String?
        if let g = r.take("(?:given that |if |and |, )*" + thing + " (?:(\(grows))|(\(shrinks)))(?: ?(?:at|by|a|constant|steady|the|rate|of))* «N»"), let place = Reading.places(in: g[0]).last, let value = r.number(String(place)), let of = name(g[1], g[2], g[3]) {
            rate = g[5].isEmpty ? value : neat(-value); rateOf = of; rateUnit = r.units[place]
        } else if let g = r.take(#"(?:(?:the )?(?:water|sand|oil|liquid|air|gas|paint|grain|milk|fuel|it|which|that|and|,) )*(?:is )?(?:being )?(?:(poured|pumped|flows|flowing|flow|drips|dripping|runs|running|added|fed)|(leaks|leaking|drains|draining|drained|escapes|escaping|emptied|evaporates|evaporating))((?: (?:in|into|out|out of|from|of|the|to|this|container|tank|cone|vessel|bowl|cylinder|trough|pool|through|a|small|hole|it|bottom|at the bottom))*)(?: at)?(?: ?(?:a|constant|steady|the|rate|of|so|that))* «N»"#), let place = Reading.places(in: g[0]).last, let value = r.number(String(place)) {
            guard let unit = r.units[place], unit.contains("³/") || unit.contains("l/") || unit.contains("litre"), let of = letter(called: "volume") ?? (up == "V" ? "V" : nil) else { return nil }
            let isOut = g[1].isEmpty || has(#"\b(?:out|from)\b"#, g[3])
            rate = isOut ? neat(-value) : value; rateOf = of; rateUnit = unit
        }
        guard let rate, [up, by].contains(rateOf) else { return nil }
        // Asked.
        var asked = "", sign = 0
        if let g = r.take("(?:the )?(?:exact )?rate at which " + thing + " (?:(\(grows))|(\(shrinks))|(?:is )?chang(?:es|ing))") {
            asked = name(g[1], g[2], g[3]) ?? ""; sign = g[4].isEmpty ? (g[5].isEmpty ? 0 : -1) : 1
        } else if let g = r.take("(?:the )?(?:exact )?rate of (increase|decrease|change)(?: of| in) " + thing) {
            asked = name(g[2], g[3], g[4]) ?? ""; sign = ["increase": 1, "decrease": -1][g[1]] ?? 0
        } else if let g = r.take("how (?:fast|quickly) (?:is|does) " + thing + " (?:(\(grows))|(\(shrinks))|chang(?:es?|ing))") {
            asked = name(g[1], g[2], g[3]) ?? ""; sign = g[4].isEmpty ? (g[5].isEmpty ? 0 : -1) : 1
        } else if let g = r.take(#"(?:the )?(?:value of )?«G»"#), let k = Int(g[1]), case .derivative(let d, _) = r.facts[k], d.by == "t", d.order == 1 { asked = d.of ?? "" }
        guard [up, by].contains(asked), asked != rateOf else { return nil }
        var when: (String, Expr)?, whenUnit: String?
        if let g = r.take("(?:when|at the instant when|at the moment when|at the instant|where) " + thing + " (?:is|equals|reaches) «N»"), let place = Reading.places(in: g[0]).last, let value = r.number(String(place)), let of = name(g[1], g[2], g[3]) {
            when = (of, value); whenUnit = r.units[place]
        } else if let g = r.take(#"(?:(?:when|at|the|instant|moment) )*«V»"#), let place = Int(g[1]), case .value(let of, let value) = r.facts[place] { when = (of, value); whenUnit = r.units[place] }
        guard let when, let c = curve(&r), let formula = c.body else { return nil }
        // What names the letters: "when the depth is h cm the volume is".
        for _ in 0..<4 {
            guard let g = r.take("(?:when |if |where |, |and )*(?:«L» (?:is|represents|denotes) (?:the )?(\(nouns))|(?:the |its )?(\(nouns))(?: of (?:the |a |its )?[a-z]+(?: [a-z]+){0,2}?)?(?: ,)?(?: is)? «L»)(?: ,)?") ?? r.take("(?:the |its )?(\(nouns))(?: of (?:the |a |its )?[a-z]+(?: [a-z]+){0,2}?)?(?: ,)? is(?= (?:\\.|,) )") else { break }
            guard Reading.places(in: g[0]).allSatisfy({ if case .letter(let name) = r.facts[$0] { [up, by].contains(name) } else { false } }) else { return nil }
        }
        r.take(#"(?:the )?(?:container|tank|cone|vessel|bowl|cylinder|trough)"#)
        // The answer's unit: the asked letter's own, over the time.
        var unit: String?
        if let rateUnit, let time = rateUnit.split(separator: "/", maxSplits: 1).last.map(String.init), rateUnit.contains("/") {
            func size(_ unit: String?) -> String? { unit.map { $0.filter(\.isLetter) } }
            let own = asked == up ? c.unit : (r.unit(of: by) ?? (when.0 == by ? whenUnit : nil))
            if let own { unit = own + "/" + time }
            if let whenUnit, let own { guard size(whenUnit) == size(own) else { return nil } }
        }
        return chain((up, by, formula, Calculus.differentiated(Simplify.run(formula), by)), rate, rateOf, nil, asked, sign, when, unit, r, [], [:])
    }

    // MARK: Velocity and acceleration

    static func moving(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.form == nil, r.isParametric == false, has(#" (?:velocity|speed|acceleration|rest|displacement|particle|instantaneously|travelled|thrown|projected|fired|launched) "#, r.whole) else { return nil }
        // How far it goes, back and forth: s at the ends and wherever it turns.
        var stretch: (Expr, Expr)?, wantsDistance = false
        if r.take(#"(?:the )?(?:total )?distance (?:travelled|moved|that (?:the |it )?(?:particle )?(?:travels|moves))(?: by (?:the |a )?(?:particle|it)(?: «L»)?)?"#) != nil {
            wantsDistance = true
            if let g = r.take(#"(?:in|during|over) (?:the )?first «N»(?: seconds)?"#), let k = Int(g[1]), let end = r.number(g[1]), r.units[k] == "s" { stretch = (.zero, end) }
            else if let g = r.take(#"(?:between|from) (?:the times? )?«V» (?:and|to|until) «V»"#), let i = Int(g[1]), let j = Int(g[2]), case .value("t", let a) = r.facts[i], case .value("t", let b) = r.facts[j] { stretch = (a, b) }
            else if let g = r.take(#"(?:in|during|over|for) (?:the )?(?:time |interval |time interval |period )*«I»"#), let k = Int(g[1]), case .range(let range) = r.facts[k], range.letter == "t", let a = range.low, let b = range.high { stretch = (a, b) }
            guard let stretch, let a = stretch.0.evaluate(), let b = stretch.1.evaluate(), a >= 0, b > a else { return nil }
        }
        // "…is s metres, where s = …", "when its velocity is zero", "the time taken to reach its greatest height".
        r.text = r.text.replacingOccurrences(of: #" is «L\d+» (?:metres |m )?(?:, )?(?:where|and) (?=«D)"#, with: " is ", options: .regularExpression)
            .replacingOccurrences(of: #" when (?:its |the )?velocity(?: of (?:the )?(?:particle|ball|stone|object|«L\d+»))? is (?:zero|0) "#, with: " when it is at rest ", options: .regularExpression)
            .replacingOccurrences(of: #" (?:the )?time (?:taken |it takes |needed )?(?:(?:for|by) (?:the )?(?:it|ball|stone|particle|object|rocket) )?(?:to reach|at which it reaches|when it reaches|when it is at) (?:its |the )?(?:maximum|greatest|highest) (?:height|point) "#, with: " the time when it is at rest ", options: .regularExpression)
        for place in r.facts.indices { if case .value("v", .zero) = r.facts[place], r.text.contains(" when «V\(place)» ") { r.text = r.text.replacingOccurrences(of: " when «V\(place)» ", with: " when it is at rest "); r.use(place) } }
        // (Dropped letters: s, already in the formula.)
        for place in r.facts.indices where !r.used.contains(place) && !r.text.contains("«L\(place)»") { if case .letter(let name) = r.facts[place], r.facts.contains(where: { if case .definition(name, _, _) = $0 { true } else { false } }) { r.use(place) } }
        // The scene, which changes nothing.
        for scene in [#"(?:(?:is|are|it) )*(?:thrown|projected|launched|fired|kicked|dropped)(?: vertically)?(?: upwards?| downwards?| up)?(?: into the air)?(?: from (?:the )?(?:ground(?: level)?|a point on the ground|the top of a (?:cliff|building|tower)))?(?: (?:so|such) that)?"#, "from «L»",
                      #"(?:a |the )?(?:particle|car|ball|object|body|toy|train|stone|bead)(?: «L»)?(?: (?:is )?mov(?:es|ing))?(?: (?:along|in|on) (?:a |the )?(?:horizontal |vertical )?(?:straight )?(?:line|xaxis|track|road))?(?: (?:so|such) that)?"#,
                      #"mov(?:es|ing)(?: (?:along|in|on) (?:a |the )?(?:horizontal |vertical )?(?:straight )?(?:line|xaxis|track|road))?(?: (?:so|such) that)?"#,
                      #"(?:from|relative to|passing through|of|past) (?:a |the )?(?:fixed )?(?:point|origin)(?: «L»)?(?: on the line)?"#,
                      #"(?:at|after) (?:a )?(?:time|the time)? ?(?:of )?«L» ?(?:seconds?)?(?: after (?:it )?(?:passing|leaving|passes|leaves) (?:the )?(?:origin|point)?(?: «L»)?)?"#, #"where «L» is (?:the )?(?:time )?(?:in seconds|measured in seconds|time in seconds)"#] {
            for _ in 0..<2 {
                guard let g = r.take(scene) else { break }
                for k in Reading.places(in: g[0]) { if case .letter(let name) = r.facts[k], !["t", "P", "Q", "O", "A", "B", "T"].contains(name) { return nil } }
            }
        }
        r.take(#"(?:the |its |a )?(?:particle|it)(?: s)?"#); r.take(#"(?:the |its |a )?(?:particle|it)(?: s)?"#); r.take("«L» s"); r.take("(?:metres|seconds)"); r.take("(?:metres|seconds)"); r.take(#"measured in"#)
        // "Find its displacement when it's at rest", "the velocity when the acceleration is zero": taken before
        // the words for what the formula is, which may be the same ones.
        var asked: (what: Int, zero: Int, said: String)?
        if let g = r.take(#"(?:find|calculate|determine|work out|what is|state|and)(?: the| its)* (displacement|velocity|acceleration)(?: of(?: (?:the )?(?:particle|«L»))?)?(?: from (?:«L»|the origin))?(?: ,)? (?:when|at (?:each of )?the (?:times?|instants?|moments?)(?: (?:when|that|at which))?|each time|whenever)(?: (?:the |it |particle |is |first |next |comes to |«L» )*(?:instantaneous(?:ly)? |momentarily )*(?:at )?rest| (?:its |the )?(velocity|acceleration)(?: of (?:the )?particle)? is (?:zero|0))"#) {
            let words = ["displacement", "velocity", "acceleration"]
            guard let what = words.firstIndex(of: g[1]) else { return nil }
            asked = (what, g.dropFirst(2).compactMap { words.firstIndex(of: $0) }.first ?? 1, g[0])
        }
        // What the function is.
        guard let definition = r.facts.first(where: { if case .definition = $0 { true } else { false } }), case .definition(let name, let variable, let body) = definition, let t = variable ?? body.symbols.subtracting(r.constants).first, t == "t" else { return nil }
        var level = 0
        if r.take(#"(?:its |the |a |has |has a |and )*(?:displacement|position|height(?: above (?:the )?ground)?)(?: is| of| at|(?: «L»)? ?is given by| given by)?"#) != nil || r.take(#"(?:its |the )?(?:distance)(?: is| given by)?"#) != nil || (name == "s" || name == "x" || name == "h") && !has(" (?:velocity|speed) (?:is |of [^.]*is )?«D", r.whole) { level = 0 }
        else if name == "v" { level = 1 } else if name == "a" { return nil } else { return nil }
        if name == "v" { guard level == 1 else { return nil }; r.take(#"(?:its |the |a |has |has a |and )*velocity(?: of (?:the |a )?(?:particle)?)?(?: is| at| given by| where| ,| «L»)*(?= «D)"#); r.take(#"velocity(?: is)?(?= [^.]*«D)"#) }
        guard let c = curve(&r), let shape = c.body else { return nil }
        r.take(#"(?:is )?given by"#)
        let base = (c.unit ?? (level == 0 ? r.unit(of: name).flatMap { ["m", "cm", "km", "mm"].contains($0) ? $0 : nil } : nil))?.replacingOccurrences(of: "/s", with: "")
        func unit(_ level: Int) -> String? { base.map { level == 0 ? $0 : (level == 1 ? $0 + "/s" : $0 + "/s²") } }
        if c.unit != nil, level == 1, c.unit?.hasSuffix("/s") != true { return nil }
        // v = ds/dt, a = dv/dt
        var levels: [Expr] = [shape], steps: [Step] = []
        let words = ["displacement", "velocity", "acceleration"], letters = ["s", "v", "a"]
        for k in (level + 1)..<3 {
            let (more, next) = Calculus.working(levels.last!, t, named: letters[k])
            steps += [Step("\(words[k].capitalizedFirst) is the rate of change of \(words[k - 1])", "Differentiate with respect to \(t).", more.flatMap(\.lines))
                .hinted("Differentiate to get the \(words[k])", "It's how fast the \(words[k - 1]) changes. " + Calculus.words([levels.last!], t))]
            levels.append(next)
        }
        func function(_ k: Int) -> Expr? { k >= level ? levels[k - level] : nil }
        var found = Found(question: c.written)
        if wantsDistance {
            // (Given v, it's an area: integration's.)
            guard level == 0, let (start, end) = stretch, let a = start.evaluate(), let b = end.evaluate(), let v = function(1), let all = zeros(v, t, within: r.ranges + [Range(letter: t, low: start, high: end, isLowIn: true, isHighIn: true)]) else { return nil }
            let turns = all.filter { root in let at = root.evaluate() ?? -1; return at > a + 1e-9 && at < b - 1e-9 }.sorted { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
            let times = [start] + turns + [end], places = times.map { neat(shape.substituting(t, with: $0)) }
            guard places.allSatisfy({ $0.evaluate() != nil && !hasLooseTrig($0) }) else { return nil }
            let legs = zip(places, places.dropFirst()).map { a, b in let gap = neat(b - a); return (gap.evaluate() ?? 0) < 0 ? neat(-gap) : gap }
            let total = neat(.add(legs + [.zero]))
            found.steps = Array(steps.prefix(1)) + [
                Step("Find where it turns round", turns.isEmpty ? "The velocity is never 0 in between, so it goes one way all the time." : "The velocity is 0 there.", turns.isEmpty ? [] : [MathLine(v, .zero)] + turns.map { MathLine(.symbol(t), $0) })
                    .hinted("When does it turn round?", "Make the velocity zero and solve. Only times between the two ends matter."),
                Step("Find where it is each time", "Put the start, any turning times and the end into \(name).", zip(times, places).map { MathLine(.symbol("\(t) = \(text($0))"), .symbol("\(name) = \(text($1))"), relation: ":") }),
                Step("Add up how far it goes each way", "Each stretch counts as positive, whichever way it goes.", [MathLine(.add(legs.count > 1 ? legs : legs + [.zero]), total)]),
            ]
            let (answer, near) = value(total, r)
            found.answers = [MathLine(.symbol("distance"), answer, suffix: unit(0))]
            found.approximation = near
            return found
        }
        // "Find the acceleration when the particle is at rest", or each of the times it is.
        if let asked {
            guard asked.what != asked.zero, let still = function(asked.zero), let wanted = function(asked.what), var roots = zeros(still, t, within: r.ranges + [Range(letter: t, low: .zero, isLowIn: true)]), !roots.isEmpty, !asked.said.contains(" next ") else { return nil }
            roots.sort { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
            if asked.said.contains(" first ") { guard roots[0].evaluate() ?? 0 > 1e-9 else { return nil }; roots = [roots[0]] }
            let values = roots.map { neat(wanted.substituting(t, with: $0)) }, name = asked.what == 0 ? c.y : letters[asked.what]
            guard values.allSatisfy({ $0.evaluate() != nil && !hasLooseTrig($0) }), r.rounding == nil || values.count == 1 else { return nil }
            found.steps = Array(steps.prefix(max(0, max(asked.what, asked.zero) - level))) + [
                Step(asked.zero == 1 ? "At rest the velocity is 0" : "Put the acceleration equal to 0", "", [MathLine(still, .zero)] + roots.map { MathLine(.symbol(t), $0) })
                    .hinted(asked.zero == 1 ? "Put the velocity equal to 0" : nil, (asked.zero == 1 ? "At rest it isn't moving. " : "") + Calculus.solvingWords(still, t)),
                Step("Put \(roots.count == 1 ? "that" : "each") into the \(words[asked.what])", "Use the formula for the \(words[asked.what]), with that \(t) in it.", zip(roots, values).map { MathLine(.symbol("\(name) at \(t) = \(text($0))"), shown($1)) })]
            if values.count == 1 { let (answer, near) = value(values[0], r); found.answers = [MathLine(.symbol(name), answer, suffix: unit(asked.what))]; found.approximation = near; return found }
            found.answers = zip(roots, values).map { MathLine(.symbol(name), $1, suffix: (unit(asked.what).map { $0 + " " } ?? "") + "at \(t) = \(text($0))") }
            found.belongTogether = true
            return found
        }
        // (Any other displacement asked for isn't a time or a velocity.)
        if has(#" (?:find|calculate|determine|work out|what is|state)(?: the| its)* (?:displacement|position|distance|height) "#, r.whole) { return nil }
        // Stationary is at rest; turning round is too, where the velocity changes sign.
        let turnsRound = r.text.contains(" direction ")
        r.text = r.text.replacingOccurrences(of: #" (?:is )?(?:instantaneously |momentarily )?(?:stationary|changes (?:its )?direction)(?: of motion)? "#, with: " is at rest ", options: .regularExpression)
        // At rest.
        if r.take(#"(?:the )?(?:times?|values? of «L»|when)(?:(?: ?(?:s|at|when|for|which|where|is|the|it|first|instantaneously|comes?|particle|momentarily|«L»))* (?:at |to )(?:instantaneous )?rest)|(?:when|at what times?)? ?(?:is )?(?:instantaneously |momentarily )?at (?:instantaneous )?rest"#) != nil {
            guard let v = function(1), var roots = zeros(v, t, within: r.ranges + [Range(letter: t, low: .zero, isLowIn: true)]) else { return nil }
            if turnsRound { roots = roots.filter { root in let at = root.evaluate() ?? 0; return at > 1e-9 && (v.evaluate([t: at - 1e-4]) ?? 0) * (v.evaluate([t: at + 1e-4]) ?? 0) < 0 } }
            // The first time, where it doesn't start from rest.
            if has(" first ", r.whole) {
                roots.sort { ($0.evaluate() ?? 0) < ($1.evaluate() ?? 0) }
                guard let first = roots.first, (first.evaluate() ?? 0) > 1e-9 else { return nil }
                roots = [first]
            }
            guard !roots.isEmpty, !has(" (?:next|second|last|again) ", r.whole) else { return nil }
            r.take("first"); r.take("(?:the )?(?:times?|values? of «L»)(?: (?:at|for) which| when)?")
            found.steps = Array(steps.prefix(max(0, 1 - level)))
            found.steps.append(Step("At rest the velocity is 0", "", [MathLine(v, .zero)] + roots.map { MathLine(.symbol(t), $0) }).hinted("Put the velocity equal to 0", "At rest it isn't moving. " + Calculus.solvingWords(v, t)))
            guard r.rounding == nil else { return nil }
            found.answers = roots.map { value($0, r) }.map { MathLine(.symbol(t), $0.answer) }
            found.belongTogether = false
            return found
        }
        // "Find the time when its acceleration is zero."
        if let g = r.take(#"(?:(?:the )?(?:times?|values? of «L») )?(?:when|at which|for which|where)(?: (?:the|its|particle|s|of))* (velocity|acceleration)(?: of (?:the )?particle)? is (?:(zero|0)|«N»)"#) {
            let k = g[2] == "velocity" ? 1 : 2
            if let place = Int(g[1]) { guard case .letter(t) = r.facts[place] else { return nil } }
            guard let target = g[4].isEmpty ? Expr.zero : r.number(g[4]), r.rounding == nil, let expr = function(k), let roots = zeros(expr - target, t, within: r.ranges + [Range(letter: t, low: .zero, isLowIn: true)]), !roots.isEmpty else { return nil }
            found.steps = Array(steps.prefix(max(0, k - level)))
            found.steps.append(Step("Put it equal to \(Format.text(target))", Calculus.solvingWords(expr - target, t), [MathLine(expr, target)] + roots.map { MathLine(.symbol(t), $0) }))
            found.answers = roots.map { value($0, r) }.map { MathLine(.symbol(t), $0.answer) }
            found.belongTogether = false
            return found
        }
        // "Find its velocity and acceleration when t = 2."
        if level == 0, r.take(#"(?:the |its |an? )?(?:expressions? for )?(?:the |its )?velocity and (?:the |its )?acceleration(?: of| at)?"#) != nil {
            guard let v = function(1), let a = function(2), r.rounding == nil, r.terms.isSubset(of: [t]) else { return nil }
            found.steps = steps
            guard let g = r.take(#"(?:when |at |after |the instant |time )*(?:«V»|«N»)"#) else {
                found.answers = [MathLine(.symbol("v"), v), MathLine(.symbol("a"), a)]
                return found
            }
            var spot: Expr?
            if let k = Int(g[1]), case .value(t, let value) = r.facts[k], r.units[k] == nil || r.units[k] == "s" { spot = value }
            if let k = Int(g[2]), r.units[k] == "s" { spot = r.number(g[2]) }
            guard let spot, (spot.evaluate() ?? -1) >= 0 else { return nil }
            let values = [v, a].map { neat($0.substituting(t, with: spot)) }
            guard values.allSatisfy({ $0.evaluate() != nil && !hasLooseTrig($0) }) else { return nil }
            found.steps.append(Step("Put in \(t) = \(Format.text(spot))", "Put it into both the velocity and the acceleration.", [MathLine(.symbol("v"), shown(values[0])), MathLine(.symbol("a"), shown(values[1]))]))
            found.answers = [MathLine(.symbol("v"), values[0], suffix: unit(1)), MathLine(.symbol("a"), values[1], suffix: unit(2))]
            return found
        }
        // "Find the maximum velocity": where the acceleration is 0, from t = 0 on.
        if let g = r.take(#"(?:the |its )?(?:(maximum|greatest)|(?:minimum|least)) (velocity|acceleration)(?: of)?"#) {
            let k = g[2] == "velocity" ? 1 : 2, kind = g[1].isEmpty ? "minimum" : "maximum"
            var ranges = r.ranges
            if !ranges.contains(where: { $0.letter == t }) { ranges.append(Range(letter: t, low: .zero, isLowIn: true)) }
            guard let expr = function(k) else { return nil }
            let c = Curve(shape: .explicit(expr), y: letters[k], x: t)
            guard let (more, all) = Differentiation.levels(c, ranges) else { return nil }
            let chosen = all.filter { $0.nature == kind }
            guard chosen.count == 1, isExtreme(c, chosen[0], kind, ranges) else { return nil }
            found.steps = Array(steps.prefix(max(0, k - level))) + more
            let (answer, near) = value(chosen[0].y, r)
            found.answers = [MathLine(.symbol("\(kind) \(g[2])"), answer, suffix: unit(k))]
            found.approximation = near
            return found
        }
        guard let g = r.take(#"(?:an? )?(?:expressions? for )?(?:the |its |an? )*(initial )?(velocity|acceleration)(?: of| at)?"#) else { return nil }
        let wanted = g[2] == "velocity" ? 1 : 2
        guard wanted > level, let expr = function(wanted) else { return nil }
        found.steps = Array(steps.prefix(wanted - level))
        r.take(#"(?:in terms of|at time) «L»"#)
        guard r.terms.isSubset(of: [t]) else { return nil }
        var spot: Expr?
        if g[1] == "initial " { spot = .zero } else if let g = r.take(#"(?:when |at |after |the instant |time )*(?:«V»|«N»)"#) {
            if let k = Int(g[1]), case .value(let letter, let value) = r.facts[k], letter == t { spot = value; if let u = r.units[k], u != "s" { return nil } }
            else if let k = Int(g[2]), let value = r.number(g[2]), r.units[k] == "s" { spot = value } else { return nil }
        }
        guard let spot else {
            guard r.rounding == nil else { return nil }
            found.answers = [MathLine(.symbol(letters[wanted]), expr)]
            return found
        }
        let there = neat(expr.substituting(t, with: spot))
        guard let size = spot.evaluate(), size >= 0, there.evaluate() != nil, r.ranges.filter({ $0.letter == t }).allSatisfy({ $0.contains(size) }) else { return nil }
        found.steps.append(Step("Put in \(t) = \(Format.text(spot))", "Put it into the formula for the \(words[wanted]).", [MathLine(.symbol(letters[wanted]), shown(there))]))
        let (answer, near) = value(there, r)
        found.question = "\(words[wanted]) when \(t) = \(Format.text(spot)), \(c.written)"
        found.answers = [MathLine(.symbol(letters[wanted]), answer, suffix: unit(wanted))]
        found.approximation = near
        return found
    }

    // MARK: The most and the least

    static func optimum(_ r: inout Reading) -> Found? {
        guard !r.isFirstPrinciples, r.form == nil, r.terms.isEmpty, r.respect == nil else { return nil }
        // A rectangle with a fixed perimeter.
        if let g = r.take(#"(?:a |the )?rectangle (?:has|with)(?: a| the)?(?: fixed)? perimeter(?: of)? «N»"#) ?? r.take(#"(?:the )?perimeter of (?:a|the) rectangle is «N»"#), let perimeter = r.number(g[1]), let place = Int(g[1]) {
            guard r.take(#"(?:the )?(?:(?:maximum|greatest|largest)(?: possible)? area|area)(?: of (?:the |this )?rectangle)?"#) != nil, has(" (?:maximum|greatest|largest) ", r.whole), let size = perimeter.evaluate(), size > 0 else { return nil }
            return largestRectangle(perimeter, r.units[place], r)
        }
        // Fencing round a rectangle is its perimeter.
        if !has(#" (?:wall|river|hedge) "#, r.text), let g = r.take(#"(?:(?:a|the) (?:farmer|gardener) )?(?:has|uses|with)? ?«N» of (?:fencing|fence|wire|rope|string|ribbon)(?: is used| (?:he|she|and) (?:uses|wants) (?:it|this|to use it))? to (?:make|form|enclose|build|create|surround|fence off) (?:a|the) rectangular (?:pen|enclosure|field|garden|area|region|shape|plot|lawn|run)"#), let perimeter = r.number(g[1]), let place = Int(g[1]) {
            guard r.take(#"(?:the )?(?:maximum|greatest|largest)(?: possible)? area(?: (?:of|that) (?:the |this )?(?:pen|enclosure|field|garden|region|plot|lawn|run|rectangle|(?:he|she|it) can (?:enclose|make)|can be enclosed))?"#) != nil else { return nil }
            return largestRectangle(perimeter, r.units[place], r)
        }
        // "A rectangular pen is made from 60 m of fencing, with a wall as one side."
        if has(" rectangular ", r.text), has(#" (?:wall|river|hedge) "#, r.text), let g = r.take(#"(?:a|the) rectangular (?:pen|enclosure|field|garden|area|region|plot|lawn|run) is (?:to be )?(?:made|formed|built|constructed|fenced off|enclosed) (?:from|using|with|out of|by) «N» of (?:fencing|fence|wire|rope)"#)
            ?? r.take(#"(?:(?:a|the) (?:farmer|gardener) )?(?:has|uses|with)? ?«N» of (?:fencing|fence|wire|rope)(?: (?:he|she|and) (?:uses|wants) (?:it|this|to use it))? to (?:make|form|enclose|build|create|fence off) (?:a|the) rectangular (?:pen|enclosure|field|garden|area|region|plot|lawn|run)"#), let length = r.number(g[1]), let place = Int(g[1]) {
            guard r.take(#"(?:, )?(?:against|alongside|next to|beside|along|with|using) (?:a |an |the )?(?:existing |long |straight |stone |brick )*(?:wall|river|hedge)(?: (?:(?:as|for|on|along|forms|forming|which forms|that forms) )*(?:one|the fourth|the other)(?: long)?(?: side| of (?:the|its) sides)(?: of (?:it|the (?:pen|enclosure|garden|field|rectangle)))?)?"#) != nil,
                  !has(#" (?:wall|river|hedge) "#, r.text), let size = length.evaluate(), size > 0,
                  r.take(#"(?:the )?(?:maximum|greatest|largest)(?: possible)? area(?: (?:of|that) (?:the |this )?(?:pen|enclosure|field|garden|region|plot|lawn|run|rectangle|(?:he|she|it) can (?:enclose|make)|can be enclosed))?"#) != nil else { return nil }
            let x = Expr.symbol("x"), at = neat(length / .integer(4)), area = Simplify.expand(x * (length - .two * x)), slope = Calculus.differentiated(area, "x"), most = neat(area.substituting("x", with: at)), (answer, near) = value(most, r)
            return Found(question: "largest area against a wall with \(Format.text(length)) of fence", answers: [MathLine(.symbol("area"), answer, suffix: r.units[place].map { $0 + "²" })], steps: [
                Step("Write the area with one letter", "The fence makes three sides. If the two next to the wall are x, the third is \(Format.text(length)) − 2x.", [MathLine(.symbol("A"), x * (length - .two * x), area)])
                    .hinted(nil, "Call each of the two sides next to the wall x. What's left of the fence is the third side."),
                Step("Differentiate and put it equal to 0", "At the greatest area the gradient is zero.", [MathLine(.symbol("dA/dx"), slope), MathLine(slope, .zero), MathLine(x, at)]),
                Step("Check it's a maximum", "The second derivative is −4, which is negative.", []).hinted(nil, "Differentiate again: negative means a maximum."),
                Step("Find the area", "Put x back into your formula for the area.", [MathLine(.symbol("A"), most)])], approximation: near)
        }
        // "The sum of two positive numbers is 20. Find the greatest value of their product."
        if let g = r.take(#"(?:the )?sum of two (?:positive |real )?numbers is «N»"#) ?? r.take(#"two (?:positive |real )?numbers (?:have (?:a )?sum(?: of)?|add up to|add to|that add up to|whose sum is|with (?:a )?sum(?: of)?) «N»"#), let sum = r.number(g[1]), sum.evaluate() ?? 0 > 0 {
            let isNumbers = r.take(#"(?:and )?(?:(?:whose|the|their|its|such that|so that) )*product (?:is )?(?:a maximum|as (?:large|great|big) as possible|the greatest(?: possible)?|(?:a )?maximum)"#) != nil
            guard isNumbers || r.take(#"(?:the )?(?:maximum|greatest|largest)(?: possible)?(?: value)?(?: of)?(?: (?:the|their|its))? product(?: of (?:the |these )?(?:two )?numbers)?"#) != nil else { return nil }
            let x = Expr.symbol("x"), half = neat(sum / .two), most = neat(half * half), product = Simplify.expand(x * (sum - x)), slope = Calculus.differentiated(product, "x")
            if isNumbers { guard has(#" find (?:the )?(?:two )?(?:positive )?(?:numbers )?"#, r.whole) else { return nil }; r.take(#"(?:the )?(?:two )?(?:positive )?numbers"#) }
            var found = Found(question: "greatest product with sum \(Format.text(sum))", steps: [
                Step("Write the product with one letter", "If one number is x, the other is \(Format.text(sum)) − x.", [MathLine(.symbol("P"), x * (sum - x), product)])
                    .hinted(nil, "Call one number x. What they add up to gives you the other."),
                Step("Differentiate and put it equal to 0", "At the greatest product the gradient is zero.", [MathLine(.symbol("dP/dx"), slope), MathLine(slope, .zero), MathLine(x, half)]),
                Step("Check it's a maximum", "The second derivative is −2, which is negative.", []).hinted(nil, "Differentiate again: negative means a maximum."),
                Step("The numbers", "Both are \(Format.text(half)).", [MathLine(.symbol("P"), most)]).hinted("Find both numbers and their product", "Put x back into what you called the other number.")])
            let (answer, near) = value(isNumbers ? half : most, r)
            found.answers = isNumbers ? [MathLine(.symbol("both numbers"), answer)] : [MathLine(.symbol("product"), answer)]
            found.approximation = near
            return found
        }
        // "A rectangle has length (20 − 2x) cm and width x cm. Find its greatest area."
        if let g = r.take(#"(?:a |the )?rectangle (?:has|with|of|is)(?: a)?(?: (?:sides|length|width|dimensions|lengths))?(?: of)? «EL» (?:and|by)(?: a)?(?: (?:width|length|height|breadth))?(?: of)? «EL»"#), let i = Int(g[1]), let j = Int(g[2]) {
            func side(_ k: Int) -> Expr? { switch r.facts[k] { case .expression(let e): e; case .letter(let name): .symbol(name); default: nil } }
            guard let a = side(i), let b = side(j), r.units[i] == r.units[j], a.symbols.union(b.symbols).count == 1, let x = a.symbols.union(b.symbols).first, let shape = Polynomial(Simplify.expand(a * b), in: x), shape.degree == 2, (shape.coefficient(2).double) < 0 else { return nil }
            let isWhere = r.take(#"(?:the )?value of «L» (?:that|which|for which|when|to)(?: (?:gives?|makes?|the|maximi[sz]es?|its|area|of|rectangle|a|is|has|maximum|greatest|largest|possible))+"#)
            if let isWhere { guard r.letter(isWhere[1]) == x, has("maxi|greatest|largest", isWhere[0]), has("area", isWhere[0]) else { return nil } }
            guard isWhere != nil || r.take(#"(?:the |its )?(?:maximum|greatest|largest)(?: possible)? area(?: of (?:the |this )?rectangle)?"#) != nil else { return nil }
            let area = Simplify.expand(a * b), slope = Calculus.differentiated(area, x)
            guard let roots = zeros(slope, x, within: []), let at = roots.first, roots.count == 1, a.substituting(x, with: at).evaluate() ?? 0 > 0, b.substituting(x, with: at).evaluate() ?? 0 > 0 else { return nil }
            let most = neat(area.substituting(x, with: at)), (answer, near) = value(isWhere != nil ? at : most, r)
            return Found(question: "largest area with sides \(Format.text(a)) and \(Format.text(b))", answers: [isWhere != nil ? MathLine(.symbol(x), answer) : MathLine(.symbol("area"), answer, suffix: r.units[i].map { $0 + "²" })], steps: [
                Step("Write the area", "Multiply the two sides, then multiply out the bracket.", [MathLine(.symbol("A"), a * b, area)]),
                Step("Differentiate and put it equal to 0", "At the greatest area the gradient is zero.", [MathLine(.symbol("dA/d\(x)"), slope), MathLine(slope, .zero), MathLine(.symbol(x), at)]),
                Step("Check it's a maximum", "The x² term is negative, so the turning point is the top.", [MathLine(.symbol("A"), most)])
                    .hinted("Find the area there", "Put \(x) back into your formula. The squared term is negative, so the turning point is the top.")], approximation: near)
        }
        // "h = 20t − 5t² metres. Find the maximum height."
        let nouns = #"height|area|volume|profit|cost|speed|velocity|temperature|depth|length|surface area|population|value|distance|displacement"#
        guard let g = r.take("(?:the |its )?(?:exact )?(maximum|minimum|greatest|least|largest|smallest|highest|lowest)(?: possible)? (\(nouns))(?: (?:reached|of|it reaches|that it reaches|attained)(?: by)?)?") else { return nil }
        let kind = ["maximum", "greatest", "largest", "highest"].contains(g[1]) ? "maximum" : "minimum"
        guard let c = curve(&r), !c.isUnnamed, let first = g[2].first, c.y.lowercased() == String(first) || (g[2] == "displacement" && c.y == "s") || g[2] == "value" else { return nil }
        for scene in [#"(?:(?:a|the|its|ball|stone|particle|firework|rocket|object|s) )*(?:«L» )?(?:\#(nouns))(?: above (?:the )?ground)?(?: of (?:a |the )?(?:ball|stone|particle|firework|rocket|object))?"#,
                      #"(?:a |the )?(?:ball|stone|particle|firework|rocket|object)(?: s)?(?: is)?(?: thrown| fired| launched| projected)?(?: vertically)?(?: upwards?)?(?: into the air)?(?: from (?:the )?ground(?: level)?)?(?: so that)?"#,
                      #"(?:is )?given by"#, #"(?:after|at time|at) «L»(?: seconds)?(?: after (?:it is )?(?:being )?(?:thrown|fired|launched|projected))?"#, "metres", "seconds", #"above (?:the )?ground"#, #"(?:the )?(?:ball|stone|particle|firework|rocket|object)"#] {
            r.take(scene)
        }
        guard let (steps, all) = levels(c, r.ranges + (c.x == "t" ? [Range(letter: "t", low: .zero, isLowIn: true)] : [])) else { return nil }
        let chosen = all.filter { $0.nature == kind }
        guard chosen.count == 1, isExtreme(c, chosen[0], kind, r.ranges + (c.x == "t" ? [Range(letter: "t", low: .zero, isLowIn: true)] : [])) else { return nil }
        let (answer, near) = value(chosen[0].y, r)
        return Found(question: c.written, answers: [MathLine(.symbol("\(kind) \(g[2])"), answer, suffix: c.unit)], steps: steps, approximation: near)
    }
}
