import Foundation

/// A beam on two supports with something about it to find that isn't a reaction: a load or its place when the beam's about to tilt, or where the
/// centre of mass is. One thing unknown, and every mass and length with its place on the beam.
extension Turning.Parts {
    func tipping() -> Problem? {
        guard question.has(#"\b(?:beam|rod|plank|bar|pole)\b"#), question.has(#"\b(?:supports?|supported|pivots?|trestles|strings|ropes|cables|rests?)\b"#), !question.has(#"°|\bangle\b|\bsee-?saw\b|\bhinged\b"#) else { return nil }
        let isTilting = question.has(#"\b(?:tilt|tilts|tilting|tip|tips|tipping|topple\w*)\b"#), seeksCentre = ask.isLeft(#"^(?:distance|(?:how )?far)\b[^.]*\bcentre of mass\b"#)
        guard isTilting || seeksCentre else { return nil }
        let N = Self.N
        var all = PaperText.piece(story.rest), ask = ask
        let ends = question.text.matches(#"(?<=\b(?:beam|plank|pole) )[A-Z]{2}\b|(?<=\b(?:rod|bar) )[A-Z]{2}\b"#).first.map { $0.map(String.init) } ?? ["A", "B"]
        let start = ends[0], end = ends[1]
        guard let m = all.take(#"\b(?:of |has |with |and )*(?:a )?length (?:of |is )?\#(N) m\b"#) ?? all.take(#"\b(?-i:\#(start)\#(end)) (?:is|=|has length) ?\#(N) m(?: long)?\b"#) ?? all.take(#"\b\#(N) m long\b"#), let L = PaperText.value(m[1]), Paper.size(L) > 0 else { return nil }
        let isUneven = all.take(#"\bnon-? ?uniform\b"#) != nil, isUniform = !isUneven && all.take(#"\buniform\b"#) != nil
        /// A point's place: an end, or a distance said from one ("AC = 1 m", "C is 1 m from A").
        func place(_ name: String) -> Expr? {
            if name == start { return .zero }
            if name == end { return L }
            func along(_ far: String, _ from: String) -> Expr? {
                guard let far = PaperText.value(far), Paper.size(far) >= 0, Paper.size(far) <= Paper.size(L) else { return nil }
                return from == start ? far : (from == end ? Paper.worked(L - far) : nil)
            }
            if let m = all.take(#"\b(?-i:(\#(start)\#(name)|\#(name)\#(start)|\#(name)\#(end)|\#(end)\#(name))) ?(?:=|is) ?\#(N) m\b"#) { return along(m[2], m[1].contains(start) ? start : end) }
            if let m = all.take(#"\b(?-i:\#(name)),? (?:is |which is |where it is )?\#(N) m from (?:the end )?(?-i:([A-Z]))\b"#) { return along(m[1], m[2]) }
            return nil
        }

        // The support it turns about, or the reaction that's given.
        var tiltsAt: String?
        if isTilting {
            guard let m = all.take(#"\b(?:(?:and |when |but |so that )?(?:the )?(?:beam|plank|rod|pole|it) )?(?:is |begins |starts )?(?:now |just |then )*(?:on the point of|about to|on the verge of|in limiting equilibrium and about to)(?: (?:tilt|tilting|tip|tipping|topple|toppling))(?: (?:about|around|at) (?:the support (?:at )?)?(?-i:([A-Z])))?\b"#) else { return nil }
            tiltsAt = m[1].isEmpty ? nil : m[1]
        }
        // The supports.
        guard let held = all.take(#"\b(?:rests?|resting|supported|held|placed|suspended)(?: (?:horizontally|horizontal|in|a|position|on|two|vertical|smooth|by|light|inextensible|strings|supports|ropes|cables|trestles|pivots|equilibrium|and|to|at|the|points|point))* (?-i:([A-Z])) and (?-i:([A-Z]))\b"#), held[1] != held[2], let one = place(held[1]), let two = place(held[2]), one != two else { return nil }
        let supports = [(name: held[1], at: one), (name: held[2], at: two)]

        // Its own weight, with a letter for where that acts when it isn't known.
        var own: (mass: Expr?, weight: Expr, at: Expr?)?
        var loads: [(mass: Expr?, weight: Expr?, at: Expr?)] = []
        let things = #"(?:load|particle|block|man|woman|child|boy|girl|box|person|object|mass|weight|crate|stone|painter|gymnast|student|dog|cat)"#
        let does = #"(?: (?:is|and|which|who|then|now|placed|attached|stands|standing|sits|sitting|hangs|hung|suspended|fixed|put|on|the|it|beam|rod|plank))*"#
        /// A load's size: a mass in kg, or a weight in N. A letter for one of them is what's to be found.
        func add(_ size: String, _ unit: String, _ at: Expr) { let known = PaperText.value(size); loads.append((unit == "kg" ? known : nil, known.map { unit == "kg" ? Paper.worked($0 * g) : $0 }, at)) }
        for m in all.takeAll(#"\b(?:a |an |the )?\#(things)(?: (?-i:[A-Z]))?(?: (?:of|has|with))?(?: a)?(?: mass| weight)?(?: of)? ?(?:(?:\#(N)|(?-i:[MWm])) (kg|N)\b)?\#(does) (?:at|from) (?:a point |the end |the point |end )?(?-i:([A-Z]))\b(?! and (?-i:[A-Z])\b)"#) {
            guard let at = place(m[3]) else { return nil }
            add(m[1], m[2], at)
        }
        for m in all.takeAll(#"\b(?:a |an |the )?\#(things)(?: (?-i:[A-Z]))? (?:of |has |with )?(?:a )?(?:mass|weight) (?:of )?\#(N) (kg|N)\#(does) (?:at (?:a point )?)?\#(N) m from (?:the end )?(?-i:([A-Z]))\b"#) {
            guard let far = PaperText.value(m[3]), m[4] == start || m[4] == end, Paper.size(far) <= Paper.size(L) else { return nil }
            add(m[1], m[2], m[4] == start ? far : Paper.worked(L - far))
        }
        if let m = all.take(#"\b(?:of |has |with |and |a )*(?:mass|weight) (?:of |is )?\#(N) (kg|N)\b"#) ?? all.take(#"\b\#(N) (kg) (?=(?:beam|rod|plank|bar))"#), let size = PaperText.value(m[1]) {
            own = (m[2] == "kg" ? size : nil, m[2] == "kg" ? Paper.worked(size * g) : size, isUniform ? Paper.worked(L * .half) : nil)
            if own?.at == nil, let c = all.take(#"\bcentre of mass (?:of the \w+ )?(?:is |at |which is )*(?:a distance )?(?:of )?\#(N) m from (?-i:([A-Z]))\b"#), let far = PaperText.value(c[1]) { guard isUneven, c[2] == start || c[2] == end else { return nil }; own?.at = c[2] == start ? far : Paper.worked(L - far) }
        }
        guard let own, isUniform || isUneven else { return nil }
        // A reaction that's said, for finding the centre of mass.
        var said: (name: String, size: Expr)?
        if !isTilting, let m = all.take(#"\b(?:the )?(?:magnitude of the )?(?:normal )?(?:reaction|tension|force)(?: force)?(?: (?:exerted|on|the|beam|rod|plank|in|support|string|rope|by))* (?:at|attached to) (?-i:([A-Z])) (?:is |= ?|has magnitude )\#(N) N\b"#), let size = PaperText.value(m[2]) { said = (m[1], size) }
        all.drop(#"\b(?:in )?equilibrium\b|\bhorizontal(?:ly)?\b|\b(?:smooth|vertical|light|two|supports?|strings?)\b|\bposition\b|\bmass\b(?= ¦)"#)
        guard Self.isDone(all) else { return nil }

        // The point to take moments about.
        let pivot: (name: String, at: Expr)
        if let tiltsAt { guard let found = supports.first(where: { $0.name == tiltsAt }) else { return nil }; pivot = found }
        else if let said { guard supports.contains(where: { $0.name == said.name }), let found = supports.first(where: { $0.name != said.name }) else { return nil }; pivot = found }
        else { return nil }
        func arm(_ at: Expr) -> Expr { Paper.worked(at - pivot.at) }
        func turning(_ mass: Expr?, _ weight: Expr, _ arm: Expr) -> Expr { .multiply((mass.map { [n($0), n(g)] } ?? [n(weight)]) + [n(Paper.size(arm) < 0 ? Paper.worked(-arm) : arm)]) }
        let why = isTilting ? "About to tilt, it's leaving the other support: there's no force there. " : "The force at \(pivot.name) has no moment there. "

        if seeksCentre {
            guard isUneven, own.at == nil, loads.allSatisfy({ $0.weight != nil && $0.at != nil }), let m = ask.take(#"^(?:distance|(?:how )?far)(?: (?:of|from|is|the|centre of mass|beam|rod|plank|pole|its))* from (?:the end )?(?-i:([A-Z]))\b"#), m[1] == start || m[1] == end, !ask.isLeft(#"[A-Za-z0-9]"#) else { return nil }
            var total = loads.reduce(Expr.zero) { $0 + $1.weight! * arm($1.at!) }
            if let said, let at = supports.first(where: { $0.name == said.name })?.at { total = total - said.size * arm(at) }
            // own × (c − pivot) + total = 0
            let c = Paper.worked(pivot.at - total / own.weight)
            guard Paper.size(c) >= 0, Paper.size(c) <= Paper.size(L) else { return nil }
            let far = m[1] == start ? c : Paper.worked(L - c), d = Paper.worked(c - pivot.at), across = Paper.size(d) < 0 ? Paper.worked(-d) : d
            var known: [Expr] = loads.map { turning($0.mass, $0.weight!, arm($0.at!)) }
            if let said, let at = supports.first(where: { $0.name == said.name })?.at { known.append(.multiply([n(said.size), n(Paper.size(arm(at)) < 0 ? Paper.worked(-arm(at)) : arm(at))])) }
            guard known.count == 1 else { return nil }
            var steps = [Step("Take moments about \(pivot.name)", why + "Call the distance from \(pivot.name) to the centre of mass d. " + (own.mass != nil ? gravity : ""), [MathLine(.multiply((own.mass.map { [n($0), n(g)] } ?? [n(own.weight)]) + [.symbol("d")]), known[0]), result("d", across)])]
            if far != across { steps.append(Step("Measure it from \(m[1])", "\(pivot.name) is \(Paper.text(m[1] == start ? pivot.at : Paper.worked(L - pivot.at))) m from \(m[1]).", [result("distance", far)])) }
            return told("distance from \(m[1])", far, "m", steps)
        }
        // A load to find, at a place that's known.
        guard isTilting, let at = own.at, loads.filter({ $0.weight == nil }).count == 1, let unknown = loads.first(where: { $0.weight == nil }), let there = unknown.at,
              let m = ask.take(#"^(mass|weight|value of (?-i:[MWm])|(?-i:[MWm]))\b(?: of (?:the |this )?\#(things)(?: (?-i:[A-Z]))?)?"#), !ask.isLeft(#"[A-Za-z0-9]"#) else { return nil }
        let rest = loads.filter { $0.weight != nil }, total = rest.reduce(own.weight * arm(at)) { $0 + $1.weight! * arm($1.at!) }, reach = arm(there)
        guard reach != .zero else { return nil }
        let W = Paper.worked(.zero - total / reach)
        guard Paper.size(W) > 0 else { return nil }
        let isWeight = m[1].lowercased() == "weight" || m[1].hasSuffix("W"), mass = Paper.worked(W / g), letter = isWeight ? "W" : "M"
        // Those that turn it one way against those that turn it the other.
        let side = Paper.size(reach) > 0
        var with: [Expr] = [.multiply((isWeight ? [.symbol("W")] : [.symbol("M"), n(g)]) + [n(side ? reach : Paper.worked(-reach))])], against: [Expr] = []
        for load in [(mass: own.mass, weight: own.weight, at: at)] + rest.map({ (mass: $0.mass, weight: $0.weight!, at: $0.at!) }) where arm(load.at) != .zero {
            let term = turning(load.mass, load.weight, arm(load.at))
            if (Paper.size(arm(load.at)) > 0) == side { with.append(term) } else { against.append(term) }
        }
        guard !against.isEmpty else { return nil }
        return told(isWeight ? "weight" : "mass", isWeight ? W : mass, isWeight ? "N" : "kg", [Step("Take moments about \(pivot.name)", why + (isUniform ? "The weight of a uniform beam acts at its middle. " : "") + gravity, [MathLine(with.count == 1 ? with[0] : .add(with), against.count == 1 ? against[0] : .add(against)), result(letter, isWeight ? W : mass)])])
    }
}
