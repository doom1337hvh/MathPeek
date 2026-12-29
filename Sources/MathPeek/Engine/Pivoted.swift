import Foundation

/// A uniform rod or plank balanced on one pivot that isn't at its middle, with loads on it: its own weight turns it one way
/// and the loads turn it the other. One thing's missing: how heavy something is, or where it (or the pivot) has to be.
extension Turning.Parts {
    func onOnePivot() -> Problem? {
        guard question.has(#"\b(?:rod|beam|plank|pole|bar|see-?saw|ruler)\b"#), question.has(#"\b(?:pivot\w*|support(?:ed)?|balance[sd]?|balancing)\b"#), question.has(#"\bequilibrium\b|\bbalanc\w+|\bhorizontal(?:ly)?\b"#),
              question.has(#"\buniform\b"#), !question.has(#"\bnon-? ?uniform\b|\bsupports\b|\btrestles?\b|\bstrings?\b|\bropes?\b|\bcables?\b|\bhinged?\b|°|\bangle\b|\btwo (?:supports|pivots)\b|\btilt\w*"#) else { return nil }
        var all = PaperText.piece(story.rest + " ‖ " + ask.rest)
        let N = Self.N, ends = question.text.matches(#"(?<=\b(?:beam|plank|pole|ruler) )[A-Z]{2}\b|(?<=\b(?:rod|bar) )[A-Z]{2}\b"#).first.map { $0.map(String.init) } ?? ["A", "B"]
        let start = ends[0], end = ends[1]
        guard let m = all.take(#"\b(?:of |has |with |and |is )*(?:a )?length (?:of |is )?\#(N) m\b"#) ?? all.take(#"\b(?-i:\#(start)\#(end)) (?:is|=|has length) ?\#(N) m(?: long)?\b"#) ?? all.take(#"\b(?:is )?\#(N) m long\b"#),
              let L = PaperText.value(m[1]), Paper.size(L) > 0 else { return nil }
        /// How far along from the first end.
        func place(_ far: String, _ from: String) -> Expr? {
            guard let far = PaperText.value(far), Paper.size(far) >= 0, Paper.size(far) <= Paper.size(L) else { return nil }
            return from == start ? far : (from == end ? Paper.worked(L - far) : nil)
        }

        // The pivot, and where it is if that's said.
        var pivot = "C", at: Expr?
        let held = #"\b(?:(?:is |are |and |which |that |it |smoothly |freely )*(?:pivoted|supported|balanced|balances|rests?|resting)(?: (?:horizontally|horizontal|in|equilibrium|a|position|on|by|smooth|single|small|fixed|pivot|support))*|(?:on )?a (?:smooth |single |fixed )?(?:pivot|support)(?: is)?(?: placed)?)"#
        if let m = all.take(held + #"(?: at)?(?: (?:a|the) point)? (?-i:([A-Z]))\b(?: (?:of|on) (?:the|it)(?: \w+)?)?"#), m[1] != start, m[1] != end {
            pivot = m[1]
            if let m = all.take(#"\b(?-i:(\#(start)\#(pivot)|\#(pivot)\#(start)|\#(pivot)\#(end)|\#(end)\#(pivot))) ?(?:=|is) ?\#(N) m\b"#) { at = place(m[2], m[1].contains(start) ? start : end); if at == nil { return nil } }
            else if let m = all.take(#"\b(?:(?-i:\#(pivot)),? )?(?:is |which is |where it is )?\#(N) m from (?:the end )?(?-i:([A-Z]))\b"#) { at = place(m[1], m[2]); if at == nil { return nil } }
        } else if let m = all.take(held + #"(?: at)?(?: (?:a|the) point| which is)? \#(N) m from (?:the end )?(?-i:([A-Z]))\b"#) { at = place(m[1], m[2]); pivot = ""; if at == nil { return nil } }
        else { return nil }

        // Everything with weight. A letter for one that isn't known.
        struct Load { var name: String, size: Expr?, letter: String, unit: String, at: Expr? }
        var loads: [Load] = []
        let amount = #"(?:(?:of |has |with |and |which )*(?:a )?(?:mass|weight) (?:of |is )?|weighing |weighs |of )?(?:\#(N)|(?-i:([A-Za-z]))) ?(kg|N)\b"#
        let things = #"\b(?:a |an |the )?(load|particle|block|man|woman|child|boy|girl|box|person|object|mass|weight|crate|stone|bag|bucket)(?: (?-i:[A-Z]))? "#
        let links = #"(?: (?:is|and|which|who|placed|attached|stands|standing|sits|sitting|hangs|hung|hanging|suspended|fixed|at|on|the|it|to|from|rod|beam|plank|a|point|distance|of|end))*?"#
        for m in all.takeAll(things + amount + links + #" \#(N) m from (?:the end )?(?-i:([A-Z]))\b"#) {
            guard let there = place(m[5], m[6]) else { return nil }
            loads.append(Load(name: m[1].lowercased(), size: m[2].isEmpty ? nil : PaperText.value(m[2]), letter: m[3], unit: m[4], at: there))
        }
        for m in all.takeAll(things + amount + links + #" (?-i:(\#(start)|\#(end)))\b(?! ?=)"#) {
            guard let there = place("0", m[5]) else { return nil }
            loads.append(Load(name: m[1].lowercased(), size: m[2].isEmpty ? nil : PaperText.value(m[2]), letter: m[3], unit: m[4], at: there))
        }
        // One whose place isn't said, and is what's asked.
        // ("Mass 2 kg" by itself is the rod's own.)
        for m in all.takeAll(things.replacingOccurrences(of: "|mass|weight|", with: "|") + amount) {
            loads.append(Load(name: m[1].lowercased(), size: m[2].isEmpty ? nil : PaperText.value(m[2]), letter: m[3], unit: m[4], at: nil))
        }
        // Its own weight, at the middle.
        guard let own = all.take(#"\b(?:of |has |with |and |a )*(?:mass|weight) (?:of |is )?(?:\#(N)|(?-i:([A-Za-z]))) ?(kg|N)\b"#) ?? all.take(#"\b\#(N)() ?(kg) (?=(?:uniform )?(?:beam|rod|plank|bar))"#) else { return nil }
        loads.insert(Load(name: "rod", size: own[1].isEmpty ? nil : PaperText.value(own[1]), letter: own[2], unit: own[3], at: Paper.worked(L * .half)), at: 0)
        guard loads.count >= 2, loads.count <= 4 else { return nil }
        // (With one of each unit, everything goes in newtons.)
        let isAllMass = loads.allSatisfy { $0.unit == "kg" }
        func weight(_ load: Load) -> Expr? { load.size.map { isAllMass || load.unit == "N" ? $0 : Paper.worked($0 * g) } }
        func shown(_ load: Load) -> [Expr] { isAllMass || load.unit == "N" ? [n(load.size ?? .zero)] : [n(load.size ?? .zero), n(g)] }

        // What's asked for.
        var asked = ask
        let unknown = loads.indices.filter { loads[$0].size == nil }, unplaced = loads.indices.filter { loads[$0].at == nil }
        guard unknown.count + unplaced.count + (at == nil ? 1 : 0) == 1 else { return nil }
        /// The turning of everything but one of them about a point, with the terms for each side.
        func turning(about c: Expr, but index: Int?) -> (sum: Expr, plus: [Expr], minus: [Expr]) {
            var sum = Expr.zero, plus: [Expr] = [], minus: [Expr] = []
            for (i, load) in loads.enumerated() where i != index {
                guard let w = weight(load), let x = load.at else { continue }
                let arm = Paper.worked(x - c)
                sum = Paper.worked(sum + w * arm)
                if Paper.size(arm) > 0 { plus.append(.multiply(shown(load) + [n(arm)])) } else if Paper.size(arm) < 0 { minus.append(.multiply(shown(load) + [n(Paper.worked(-arm))])) }
            }
            return (sum, plus, minus)
        }
        func total(_ terms: [Expr]) -> Expr { terms.count == 1 ? terms[0] : .add(terms) }
        let middle = "The weight of a uniform rod acts at its middle, \(Paper.text(Paper.worked(L * .half))) m from \(start)."
        let because = "The two ways of turning are equal. " + (isAllMass ? "Each weight has the same g in it, so the masses do." : (loads.contains { $0.unit == "kg" } ? gravity : ""))
        func done(_ extra: String = "") -> Bool {
            all.rest = all.rest.components(separatedBy: "‖").first ?? ""
            all.drop(#"\b(?:in )?equilibrium\b|\bhorizontal(?:ly)?\b|\b(?:so|such) that\b|\buniform\b|\bwhen\b|\bwhere\b|\bdistance\b|\bsmooth\b|\bthe end\b|\bpivot\b(?= (?:is|at|¦))|\bbalances?\b"# + extra)
            return Self.isDone(all) && !all.isLeft(#"\b(?:then|now|also|removed|instead|replaced|moved|cut|breaks)\b"#)
        }

        // How heavy something is.
        if let k = unknown.first, let c = at, let x = loads[k].at {
            let load = loads[k], isRod = k == 0, name = load.unit == "kg" ? "mass" : "weight"
            let words = isRod ? #"(?:rod|beam|plank|pole|bar)"# : load.name
            guard asked.take(#"^ ?(?:value of )?(?-i:\#(NSRegularExpression.escapedPattern(for: load.letter)))\b"#) != nil || asked.take(#"^ ?\#(name) of the \#(words)\b"#) != nil, !asked.isLeft(#"[A-Za-z0-9]"#), done() else { return nil }
            let arm = Paper.worked(x - c), rest = turning(about: c, but: k)
            guard arm != .zero else { return nil }
            let value = Paper.worked(-(rest.sum) / arm)
            guard Paper.size(value) > 0 else { return nil }
            let mine = Expr.multiply([.symbol(load.letter)] + [n(Paper.size(arm) < 0 ? Paper.worked(-arm) : arm)])
            let own = Paper.size(arm) > 0
            let left = [mine] + (own ? rest.plus : rest.minus), right = own ? rest.minus : rest.plus
            guard !right.isEmpty else { return nil }
            return told(name, value, load.unit, [Step("Balance the moments about \(pivot.isEmpty ? "the pivot" : pivot)", middle + " " + because, [MathLine(total(left), total(right)), result(load.letter, value)])])
        }
        // Where the pivot has to be.
        let from = #"(?:(?:the )?(?:end )?(?-i:([A-Z])))"#
        if at == nil, unknown.isEmpty, unplaced.isEmpty {
            var origin = ""
            if let m = asked.take(#"^ ?(?:distance |length (?:of )?)?(?-i:(\#(start)|\#(end))\#(pivot))\b"#) ?? asked.take(#"^ ?(?:distance |length (?:of )?)?(?-i:\#(pivot)(\#(start)|\#(end)))\b"#) ?? asked.take(#"^ ?distance (?:of |from )(?:the (?:pivot|support)|(?:the point )?(?-i:\#(pivot)))(?: is)? (?:from|to) \#(from)\b"#) ?? asked.take(#"^ ?distance (?:from|between) \#(from) (?:to|and) (?:the (?:pivot|support)|(?-i:\#(pivot)))\b"#) { origin = m[1] }
            guard origin == start || origin == end, !asked.isLeft(#"[A-Za-z0-9]"#), done() else { return nil }
            var weights = Expr.zero, turn = Expr.zero, terms: [Expr] = [], sizes: [Expr] = []
            for load in loads {
                guard let w = weight(load), let x = load.at else { return nil }
                let far = origin == start ? x : Paper.worked(L - x)
                weights = Paper.worked(weights + w); turn = Paper.worked(turn + w * far)
                sizes.append(shown(load).count == 1 ? shown(load)[0] : .multiply(shown(load)))
                if far != .zero { terms.append(.multiply(shown(load) + [n(far)])) }
            }
            let value = Paper.worked(turn / weights)
            guard Paper.size(value) > 0, Paper.size(value) < Paper.size(L) else { return nil }
            return told("distance", value, "m", [Step("Take moments about \(origin)", middle + " The pivot holds up all of the weight, and balances the turning. " + (isAllMass ? "Each weight has the same g in it, so the masses do." : gravity), [MathLine(.multiply([.add(sizes), .symbol("d")]), total(terms)), result("d", value)])])
        }
        // Where one of the loads has to be.
        if let k = unplaced.first, let c = at, let w = weight(loads[k]) {
            guard let m = asked.take(#"^ ?distance (?:of |from )(?:the )?\#(loads[k].name)(?: is)? (?:from|to) (?:the |its )?(?:end )?(?:(pivot|support)|(?-i:([A-Z])))\b"#) ?? asked.take(#"^ ?(?:how )?far from (?:the |its )?(?:end )?(?:(pivot|support)|(?-i:([A-Z])))(?: is| must| should| does| can| will)*(?: the)? \#(loads[k].name)(?: is| be| sit| stand| placed| to| ¦)*"#), !asked.isLeft(#"[A-Za-z0-9]"#), done() else { return nil }
            let rest = turning(about: c, but: k), arm = Paper.worked(-(rest.sum) / w), x = Paper.worked(c + arm)
            guard Paper.size(x) >= 0, Paper.size(x) <= Paper.size(L), arm != .zero else { return nil }
            let far = Paper.size(arm) < 0 ? Paper.worked(-arm) : arm, mine = Expr.multiply(shown(loads[k]) + [.symbol("d")])
            let left = [mine] + (Paper.size(arm) > 0 ? rest.plus : rest.minus), right = Paper.size(arm) > 0 ? rest.minus : rest.plus
            guard !right.isEmpty else { return nil }
            let steps = [Step("Balance the moments about \(pivot.isEmpty ? "the pivot" : pivot)", middle + " " + because, [MathLine(total(left), total(right)), result("d", far)])]
            if !m[1].isEmpty || (m[2] == pivot && !pivot.isEmpty) { return told("distance", far, "m", steps) }
            guard m[2] == start || m[2] == end else { return nil }
            let value = m[2] == start ? x : Paper.worked(L - x)
            let pivotFar = m[2] == start ? c : Paper.worked(L - c), isFurther = Paper.size(value) > Paper.size(pivotFar)
            return told("distance", value, "m", steps + [Step("Measure it from \(m[2])", "The pivot is \(Paper.text(pivotFar)) m from \(m[2]).", [MathLine(.add([n(pivotFar), isFurther ? n(far) : .multiply([.minusOne, n(far)])]), n(value))])])
        }
        return nil
    }
}
