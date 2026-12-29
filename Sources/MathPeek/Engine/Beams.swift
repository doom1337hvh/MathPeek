import Foundation

/// A beam held up at two places, told the way exam papers tell it: "One support is at C, where AC = 1 m, and the other is at the end B. A man of mass 80 kg
/// stands on the beam at P, where AP = 4 m. The reaction at C is twice the reaction at D." Every point, load and reaction is read into its place first,
/// then what's asked is found from the two rules: up = down, and the moments balance. Anything left over and there's no answer.
extension Turning.Parts {
    private struct Load {
        var name: String, size: Expr?, isMass: Bool, letter: String?, at: String?
    }

    private static let things = #"load|particle|block|man|woman|child|boy|girl|box|person|object|mass|weight|crate|stone|painter|gymnast|student|bag|parcel|workman|builder|diver"#
    private static let spot = #"(?:(?:the |its |a )?(?:(?:end|point) )?)"#
    private static let onIt = #"(?: (?:of|on|along) (?:the beam|it))?"#

    private static func groups(_ pattern: String, _ text: String) -> (all: Range<String.Index>, parts: [String])? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let all = Range(match.range, in: text) else { return nil }
        return (all, (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
    }

    /// The same words for the same things: a girder's a beam, and what it's made of doesn't matter.
    private static func plain(_ given: String) -> String {
        var t = given.replacingOccurrences(of: "¦", with: " ")
        for (from, to) in [(#"\b(?:girder|rod|plank|bar|bridge|shelf|pole|bench|log|scaffold board|board)\b"#, "beam"), (#"\b(?:steel|wooden|metal|iron|long|straight|rigid|thin|narrow|horizontal|smooth|vertical|small|inextensible|knife[- ]edge|heavy) (?=[a-z])"#, ""),
                           (#"\b(?:steel|wooden|metal|rigid|thin|light inextensible|light) (?=(?:strings?|ropes?|cables?|wires?|beam (?:and|or)\b))"#, ""), (#"\bnewtons\b"#, "N"), (#"\bmetres\b"#, "m"), (#" +"#, " ")] {
            t = t.replacingOccurrences(of: from, with: to, options: [.regularExpression, .caseInsensitive])
        }
        return t
    }

    func onTwoSupports() -> Problem? {
        guard question.has(#"\b(?:supports?|supported|pivots|strings|ropes|cables|wires|trestles)\b"#), question.has(#"\b(?:beam|girder|rod|plank|bar|bridge|shelf|pole|bench|board|log)\b"#),
              !question.has(#"°|\bangles?\b|\bsee-?saw\b|\bhing\w*|\bremoved\b|\bbreaks?\b|\bmoves?\b|\bwalks?\b|\binclined\b|\bstrings? (?:breaks?|snaps?)\b|\b(?:upward|downward|horizontal) force\b|\bmaximum\b|\bminimum\b|\bgreatest\b|\bleast\b|\brange\b"#) else { return nil }
        let isUniform = question.has(#"(?<!non-)(?<!non)(?<!non )\buniform\b"#) && !question.has(#"\bnon-? ?uniform\b"#), isUneven = question.has(#"\bnon-? ?uniform\b"#), isLight = question.has(#"\blight (?:horizontal |straight )?(?:rod|beam|plank|bar)\b"#)
        let N = #"(\d+(?:\.\d+)?(?:/\d+)?)"#, X = #"((?-i:[A-Z]))"#
        var t = Self.plain(story.rest), asked = Self.plain(ask.rest)
        func cut(_ m: (all: Range<String.Index>, parts: [String]), _ put: String) { t.replaceSubrange(m.all, with: put); t = t.replacingOccurrences(of: " +", with: " ", options: .regularExpression) }

        // Which way round.
        let ends = Self.groups(#"\bbeam,? (?-i:([A-Z])([A-Z]))\b"#, t)
        let start = ends?.parts[1] ?? "A", end = ends?.parts[2] ?? "B"
        guard start != end else { return nil }
        // Distances between points, a letter for one of them at most.
        var segments: [(String, String, Expr)] = [], far: (from: String, to: String, letter: String)?, L: Expr?
        if let m = Self.groups(#"\b(?:(?:of|has|with|and|a|is) )*(?:length (?:of |is )?\#(N) m|\#(N) m long|\#(N) m in length)\b"#, t) { L = PaperText.value(m.parts[1...].first { !$0.isEmpty } ?? ""); cut(m, " ") }
        while let m = Self.groups(#",? ?(?:\b(?:where|and|so that|such that|with|given that|is such that) )*(?:\bthe )?(?:distance )?\b((?:(?-i:[A-Z]{2}) ?= ?)*(?-i:[A-Z]{2})) ?(?:=|is) ?(?:\#(N)|((?-i:[a-z]))) m\b(?! (?:from|long)\b),?"#, t) {
            for name in m.parts[1].components(separatedBy: "=").map({ $0.trimmingCharacters(in: .whitespaces) }) {
                let one = String(name.prefix(1)), other = String(name.suffix(1))
                guard one != other else { return nil }
                if let d = PaperText.value(m.parts[2]), !m.parts[2].isEmpty { segments.append((one, other, d)) } else { guard far == nil, !m.parts[3].isEmpty else { return nil }; far = (one, other, m.parts[3]) }
            }
            cut(m, " ")
        }
        // "C is 1 m from A", "at P, 2 m from B".
        while let m = Self.groups(#"\b\#(X),? (?:(?:where|which|and|it|is|lies|at|a|distance|of|(?-i:\1)) )*(?:\#(N)|((?-i:[a-z]))) m from (?:the )?(?:end |point )?\#(X)\b"#, t), m.parts[1] != m.parts[4] {
            if m.parts[2].isEmpty { guard far == nil else { return nil }; far = (m.parts[4], m.parts[1], m.parts[3]) } else if let d = PaperText.value(m.parts[2]) { segments.append((m.parts[4], m.parts[1], d)) }
            cut(m, m.parts[1])
        }
        // Places with no letter of their own get one that nobody uses: "placed 1 m from A".
        var spare = "ZYXWVUTSRQ".map(String.init).filter { name in !question.text.contains { String($0) == name } }, made: Set<String> = []
        while let m = Self.groups(#"\b(?:at )?(?:a )?(?:point )?(?:(?:a )?(?:which is )?(?:distance )?(?:of )?)(?:\#(N)|((?-i:[a-z]))) m from (?:the )?(?:end |point )?\#(X)\b"#, t) {
            guard let name = spare.popLast() else { return nil }
            made.insert(name)
            if m.parts[1].isEmpty { guard far == nil else { return nil }; far = (m.parts[3], name, m.parts[2]) } else if let d = PaperText.value(m.parts[1]) { segments.append((m.parts[3], name, d)) }
            cut(m, "at \(name)")
        }
        if let i = segments.firstIndex(where: { Set([$0.0, $0.1]) == Set([start, end]) }) { guard L == nil || L == segments[i].2 else { return nil }; L = segments[i].2; segments.remove(at: i) }
        guard let L, Paper.size(L) > 0 else { return nil }
        while let m = Self.groups(#"\b(?:at|to) (?:the |its )?(?:midpoint|mid-point|centre|middle)(?: of (?:the beam|it|(?-i:\#(start)\#(end))))?\b"#, t) {
            guard let name = spare.popLast() else { return nil }
            made.insert(name)
            segments.append((start, name, Paper.worked(L * .half)))
            cut(m, "at \(name)")
        }
        // Where every point is, from the first end.
        var at: [String: Expr] = [start: .zero, end: L]
        func isOn(_ e: Expr) -> Bool { Paper.size(e) >= 0 && Paper.size(e) <= Paper.size(L) }
        for _ in 0...segments.count {
            for (one, other, d) in segments {
                for (known, new) in [(one, other), (other, one)] {
                    guard let from = at[known], at[new] == nil else { continue }
                    let places = [Paper.worked(from + d), Paper.worked(from - d)].filter(isOn)
                    guard places.count == 1 else { continue }
                    at[new] = places[0]
                }
            }
        }
        for (one, other, d) in segments { guard let a = at[one], let b = at[other], abs(abs(Paper.size(a) - Paper.size(b)) - Paper.size(d)) < 1e-9 else { return nil } }

        // What's said of the reactions, or the tensions.
        let force = #"(?:the )?(?:magnitudes? of )?(?:the )?(?:normal )?(?:reactions?|tensions?|forces?)(?: forces?)?(?: (?:(?:exerted|acting) )?(?:on|by|in|from|of) (?:the )?(?:beam|supports?|pivots?|strings?|ropes?|cables?|wires?))*(?: attached)?"#
        var told: [String: Expr] = [:], ratio: (one: String, times: Expr, other: String)?, areEqual = false, R: (letter: String, at: String?)?
        while let m = Self.groups(#"\b(?:given that )?\#(force) (?:at|to) \#(Self.spot)\#(X) (?:is|has magnitude|has a magnitude of) (?:\#(N)|((?-i:[A-Z]))) N\b"#, t) {
            if let v = PaperText.value(m.parts[2]), !m.parts[2].isEmpty { guard told[m.parts[1]] == nil else { return nil }; told[m.parts[1]] = v } else { guard R == nil else { return nil }; R = (m.parts[3], m.parts[1]) }
            cut(m, " ")
        }
        if let m = Self.groups(#"\b(?:given that )?\#(force) (?:at|to) \#(Self.spot)\#(X) (?:is|has(?: a)? magnitude)(?: equal)?(?: in magnitude)? (to|the same as|twice|double|half|three times|four times|five times|\#(N) times)(?: (?:the )?(?:magnitude of )?(?:that|\#(force)))? (?:at|to) \#(Self.spot)\#(X)\b"#, t) {
            let times: [String: Expr] = ["to": .one, "the same as": .one, "twice": .two, "double": .two, "half": .half, "three times": .number(.exact(Rational(3))), "four times": .number(.exact(Rational(4))), "five times": .number(.exact(Rational(5)))]
            guard let k = times[m.parts[2].lowercased()] ?? PaperText.value(m.parts[3]), Paper.size(k) > 0 else { return nil }
            ratio = (m.parts[1], k, m.parts[4])
            cut(m, " ")
        } else if let m = Self.groups(#"\b(?:given that )?\#(force)(?: (?:(?:at|to) (?:each of )?(?:the )?(?:two )?(?:points )?(?:(?:(?-i:[A-Z]) and (?:at )?(?-i:[A-Z]))|supports?|pivots?)|in (?:the )?(?:two )?(?:strings|ropes|cables|wires)))? (?:is|are|have|has) (?:each )?(?:equal|the same|of equal|an equal)(?: in)?(?: magnitudes?)?(?: to each other)?(?: to (?:\#(N)|((?-i:[A-Z]))) N)?(?= ?[.,¦]| and\b| when\b|$)"#, t) {
            areEqual = true
            if !m.parts[1].isEmpty { return nil }
            if !m.parts[2].isEmpty { guard R == nil else { return nil }; R = (m.parts[2], nil) }
            cut(m, " ")
        }

        // What holds it.
        var held: [String] = []
        let holder = #"(?:supports?|supported|pivots|strings|ropes|cables|wires|trestles|rests|resting|held|suspended|hung|hangs)"#
        if let m = Self.groups(#"\b(?:with )?one(?: (?:support|pivot|string|rope|cable|wire|trestle|of (?:the|these) \w+))?(?: (?:is|attached|placed|positioned|fixed))* (?:at|to) \#(Self.spot)\#(X)\#(Self.onIt),? ?(?:and |, )?(?:the other|one)(?: (?:support|pivot|string|rope|cable|wire|trestle))?(?: (?:is|attached|placed|positioned|fixed))* (?:at|to) \#(Self.spot)\#(X)\b\#(Self.onIt)"#, t) {
            held = [m.parts[1], m.parts[2]]; cut(m, " ")
        } else if let m = Self.groups(#"\b(\#(holder)\b[^.]*?)(?: (?:at|to|on))?(?: the)?(?: (?:supports|points|ends|pivots))? \#(X)\#(Self.onIt),? and (?:at |to )?\#(Self.spot)\#(X)\b\#(Self.onIt)"#, t) {
            held = [m.parts[2], m.parts[3]]; cut(m, m.parts[1] + " ")
        } else if let m = Self.groups(#"\b(\#(holder)\b[^.]*?) (?:at|to) (?:each end|its ends|the ends|both ends|each of its ends|either end)\b"#, t) { held = [start, end]; cut(m, m.parts[1] + " ") }
        guard held.count == 2, held[0] != held[1], var p1 = at[held[0]], var p2 = at[held[1]], p1 != p2 else { return nil }
        if Paper.size(p1) > Paper.size(p2) { swap(&p1, &p2); held.reverse() }
        // (Said again: "The supports are at P and Q".)
        while let m = Self.groups(#"\b(?:the )?(?:two )?supports (?:are )?(?:at )?\#(X) and \#(X)\b"#, t) { guard Set([m.parts[1], m.parts[2]]) == Set(held) else { return nil }; cut(m, " ") }

        // The loads, each with its place, or without one if that's what's asked.
        var loads: [Load] = []
        while let m = Self.groups(#"\b(?:a|an|the|another|when a|if a) (?:second |further )?(\#(Self.things))(?: (?-i:([A-Z])))?(?:,? ?(?:(?:of|has|with|whose|and|weighing|which has|a) )*(?:(mass|weight) )?(?:of |is )?(?:\#(N)|((?-i:[A-Za-z]))) (kg|N)\b)?,?((?: (?:is|are|and|who|which|that|now|then|attached|placed|stands|standing|sits|sitting|fixed|hung|hangs|suspended|positioned|put|rests|resting|on|to|the|beam|from|it|remains|still|in|equilibrium))*)(?: at \#(Self.spot)\#(X)\b\#(Self.onIt))?(?=[ .,;]|$)"#, t) {
            let what = m.parts[1].lowercased(), hasAmount = !m.parts[6].isEmpty, place = m.parts[8].isEmpty ? nil : m.parts[8]
            if hasAmount || !m.parts[7].isEmpty || place != nil {
                if !hasAmount, let i = loads.firstIndex(where: { $0.name == what }) {
                    if let place { guard loads[i].at == nil || loads[i].at == place else { return nil }; loads[i].at = place }
                } else {
                    guard !loads.contains(where: { $0.name == what }) || m.parts[0].lowercased().contains("second") || m.parts[0].lowercased().contains("another") else { return nil }
                    let size = m.parts[4].isEmpty ? nil : PaperText.value(m.parts[4])
                    guard !hasAmount || m.parts[3].isEmpty || (m.parts[3].lowercased() == "mass") == (m.parts[6].lowercased() == "kg") else { return nil }
                    loads.append(Load(name: what, size: size, isMass: hasAmount ? m.parts[6].lowercased() == "kg" : asked.range(of: #"\bmass\b"#, options: .regularExpression) != nil, letter: m.parts[5].isEmpty ? nil : m.parts[5], at: place))
                }
            }
            cut(m, " ")
        }
        // Its own weight, at the middle or where it's said to be.
        var middle: String?
        if let m = Self.groups(#"\b(?:the |its )?centre of (?:mass|gravity)(?: of the beam)? (?:is |lies )?at \#(Self.spot)\#(X)\b"#, t) { middle = m.parts[1]; cut(m, " ") }
        if let m = Self.groups(#"\b(?:(?:of|has|with|and|a|its|is) )*(mass|weight) (?:of |is )?(?:\#(N)|((?-i:[A-Za-z]))) (kg|N)\b"#, t) {
            guard !isLight, (m.parts[1].lowercased() == "mass") == (m.parts[4].lowercased() == "kg") else { return nil }
            if isUniform { guard middle == nil, let name = spare.popLast() else { return nil }; made.insert(name); at[name] = Paper.worked(L * .half); middle = name }
            loads.insert(Load(name: "beam", size: m.parts[2].isEmpty ? nil : PaperText.value(m.parts[2]), isMass: m.parts[1].lowercased() == "mass", letter: m.parts[3].isEmpty ? nil : m.parts[3], at: middle), at: 0)
            cut(m, " ")
        } else if !isLight {
            // (Asked for, it's never said.)
            guard isUniform || middle != nil, let want = Self.groups(#"^(mass|weight) of (?:the )?beam\b"#, asked) else { return nil }
            if isUniform { guard let name = spare.popLast() else { return nil }; made.insert(name); at[name] = Paper.worked(L * .half); middle = name }
            loads.insert(Load(name: "beam", size: nil, isMass: want.parts[1].lowercased() == "mass", letter: nil, at: middle), at: 0)
        }
        guard !loads.isEmpty else { return nil }

        // Nothing else may be left that matters.
        var rest = PaperText.piece(t)
        rest.drop(#"\b(?:in )?(?:a )?(?:horizontal )?(?:position|equilibrium)\b|\bhorizontal(?:ly)?\b|\b(?:light|uniform|non-? ?uniform|vertical|two|inextensible)\b|\b(?:supports?|supported|strings?|ropes?|cables?|wires?|pivots?|trestles?)\b|\b(?:suspended|held|by|at)\b|\b(?:remains?|still|now|then)\b"#)
        rest.rest = rest.rest.replacingOccurrences(of: #"\b(?:beam|on|the|this|rests?|resting|is|it|its|(?-i:\#(start)\#(end))|consists?|of|a|an|attached|and|which|that|has|to|are|when|in|smoothly|given|modelled|as|placed|by|with|(?-i:[A-Z]))\b"#, with: " ", options: [.regularExpression, .caseInsensitive])
        guard !rest.hasNumbersLeft, !Self.hasWords(rest.rest) else { return nil }

        // What's unknown: one weight or one place at most.
        func weight(_ load: Load) -> Expr? { load.size.map { load.isMass ? Paper.worked($0 * g) : $0 } }
        func place(_ load: Load) -> Expr? { load.at.flatMap { at[$0] } }
        let heavy = loads.indices.filter { loads[$0].size == nil }, lost = loads.indices.filter { place(loads[$0]) == nil }
        guard heavy.count + lost.count <= 1 else { return nil }
        for load in loads { if let name = load.at, at[name] == nil { guard far?.from == name || far?.to == name || asked.range(of: #"\b(?:[A-Z]\#(name)|\#(name)[A-Z])\b"#, options: .regularExpression) != nil else { return nil } } }
        if let far { guard lost.count == 1, let name = loads[lost[0]].at, name == far.from || name == far.to else { return nil } }
        guard told.keys.allSatisfy({ held.contains($0) }), told.count + (ratio != nil ? 1 : 0) + (areEqual ? 1 : 0) == heavy.count + lost.count else { return nil }
        if let ratio { guard Set([ratio.one, ratio.other]) == Set(held) else { return nil } }

        // The sums of what's known.
        let unknown = heavy.first ?? lost.first
        var S = Expr.zero, T = Expr.zero
        for (i, load) in loads.enumerated() where i != unknown { guard let w = weight(load), let p = place(load) else { return nil }; S = Paper.worked(S + w); T = Paper.worked(T + w * p) }
        var r1 = Expr.zero, r2 = Expr.zero, found: Expr?
        // The first reaction is k of the second.
        let k: Expr? = areEqual ? .one : ratio.map { $0.one == held[0] ? $0.times : Paper.worked(.one / $0.times) }
        if let i = heavy.first {
            guard let x = place(loads[i]) else { return nil }
            let W: Expr
            if let k {
                let c = Paper.worked((k * p1 + p2) / (.one + k)), arm = Paper.worked(x - c)
                guard Paper.size(arm) != 0 else { return nil }
                W = Paper.worked((c * S - T) / arm)
            } else {
                guard let (name, v) = told.first else { return nil }
                let pivot = name == held[0] ? p2 : p1, by = name == held[0] ? p1 : p2, arm = Paper.worked(x - pivot)
                guard Paper.size(arm) != 0 else { return nil }
                W = Paper.worked((v * (by - pivot) - (T - S * pivot)) / arm)
            }
            guard Paper.size(W) > 0 else { return nil }
            S = Paper.worked(S + W); T = Paper.worked(T + W * x)
            found = loads[i].isMass ? Paper.worked(W / g) : W
        } else if let i = lost.first {
            guard let w = weight(loads[i]) else { return nil }
            S = Paper.worked(S + w)
            if let k { r2 = Paper.worked(S / (.one + k)); r1 = Paper.worked(S - r2) } else if let v = told[held[0]] { r1 = v; r2 = Paper.worked(S - v) } else if let v = told[held[1]] { r2 = v; r1 = Paper.worked(S - v) }
            let x = Paper.worked((r1 * p1 + r2 * p2 - T) / w)
            guard isOn(x) else { return nil }
            T = Paper.worked(T + w * x)
            found = x
        }
        r2 = Paper.worked((T - S * p1) / (p2 - p1)); r1 = Paper.worked(S - r2)
        guard Paper.size(r1) > 0, Paper.size(r2) > 0 else { return nil }

        return answer(asked: asked, held: held, places: [p1, p2], forces: [r1, r2], loads: loads, at: at, made: made, unknown: unknown, isPlace: !lost.isEmpty, found: found, far: far.map { ($0.from, $0.to, $0.letter) }, told: told, ratio: k, R: R, isUniform: isUniform, start: start, end: end, total: S)
    }

    /// Whether any word of a sentence nobody's read is left.
    private static func hasWords(_ text: String) -> Bool { text.range(of: #"[A-Za-z°=<>]{2,}|[=<>°]"#, options: .regularExpression) != nil }

    // MARK: What's asked, and the working

    private func answer(asked: String, held: [String], places: [Expr], forces: [Expr], loads: [Load], at: [String: Expr], made: Set<String>, unknown: Int?, isPlace: Bool, found: Expr?, far: (from: String, to: String, letter: String)?, told: [String: Expr], ratio k: Expr?, R: (letter: String, at: String?)?, isUniform: Bool, start: String, end: String, total: Expr) -> Problem? {
        let isHung = question.has(#"\btensions?\b"#), called = isHung ? "tension" : "reaction", F = isHung ? "T" : "R"
        func weightTerm(_ i: Int) -> [Expr] {
            let load = loads[i]
            guard let size = load.size else { return load.isMass ? [.symbol(load.letter ?? "m"), n(g)] : [.symbol(load.letter ?? "W")] }
            return load.isMass ? [n(size), n(g)] : [n(size)]
        }
        func sum(_ terms: [Expr]) -> Expr { terms.count == 1 ? terms[0] : .add(terms) }
        func product(_ parts: [Expr]) -> Expr { parts.count == 1 ? parts[0] : .multiply(parts) }
        let usesG = loads.contains(where: \.isMass)
        let ownWeight = isUniform && loads.first?.name == "beam" ? "The weight of a uniform beam acts at its middle. " : ""
        /// Moments about one of the places it's held, for the force at the other.
        func moments(_ i: Int, _ size: Expr?) -> MathLine? {
            let pivot = places[1 - i], sign = i == 1 ? Expr.one : .minusOne
            var terms: [Expr] = []
            for (j, load) in loads.enumerated() {
                guard let there = load.at.flatMap({ at[$0] }) else { return nil }
                let arm = Paper.worked((there - pivot) * sign)
                if arm != .zero { terms.append(Paper.size(arm) > 0 ? .multiply(weightTerm(j) + [n(arm)]) : .multiply([.minusOne] + weightTerm(j) + [n(Paper.worked(-arm))])) }
            }
            guard !terms.isEmpty else { return nil }
            return MathLine(.multiply([size.map(n) ?? .symbol(F), n(Paper.worked((places[i] - pivot) * sign))]), sum(terms))
        }
        func pivotName(_ i: Int) -> String { made.contains(held[i]) ? "the other support" : held[i] }
        let words = asked.trimmingCharacters(in: CharacterSet(charactersIn: " .?"))

        // The force at one of them, or both.
        if words.range(of: #"^(?:normal |vertical )?(?:reactions?|tensions?|force)\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            let tail = #"^(?:normal |vertical )?(?:reactions?|tensions?|force)(?: forces?)?(?: (?:exerted|acting|on|by|in|from|of|the|beam|supports?|pivots?|strings?|ropes?|cables?|wires?|attached|to|at|each|both|two|point|end))*"#
            if let m = Self.groups(tail + #" (?-i:([A-Z]))$"#, words), let i = held.firstIndex(of: m.parts[1]) {
                if unknown == nil, let line = moments(i, nil) {
                    return self.told(called, forces[i], "N", [Step("Take moments about \(pivotName(1 - i))", "The force there has no moment, so it drops out. " + ownWeight + (usesG ? gravity : ""), [line, result(F, forces[i])])])
                }
                return nil
            }
            guard unknown == nil, Self.groups(tail + #"(?: (?-i:([A-Z])) and (?:at )?(?-i:([A-Z])))?$"#, words).map({ $0.parts[1].isEmpty ? words.range(of: #"\b(?:each|both|two|reactions|tensions)\b"#, options: [.regularExpression, .caseInsensitive]) != nil : Set($0.parts[1...]) == Set(held) }) == true, !held.contains(where: made.contains), let line = moments(1, nil) else { return nil }
            let names = held.map { F + "_" + $0 }
            return Paper.told(isHung ? "tensions" : "reactions", [0, 1].map { let v = Engine.presentNumber(forces[$0], decimals: true).0; return MathLine(.symbol(names[$0]), v, suffix: "N") }, [
                Step("Take moments about \(held[0])", "The force there has no moment, so it drops out. " + ownWeight + (usesG ? gravity : ""), [MathLine(.multiply([.symbol(names[1]), n(Paper.worked(places[1] - places[0]))]), line.parts[1]), result(names[1], forces[1])]),
                Step("Balance the forces up and down", "The two together hold up the whole weight.", [MathLine(.symbol(names[0]), .add([n(total), .multiply([.minusOne, n(forces[1])])])), result(names[0], forces[0])])], text: input)
        }
        // Each reaction, when they're the same: "each equal to R newtons".
        if let R, words == R.letter {
            guard let k, k == .one, R.at == nil else {
                guard unknown == nil, let name = R.at, let i = held.firstIndex(of: name), let line = moments(i, nil) else { return nil }
                return lettered(R.letter, forces[i], [Step("Take moments about \(pivotName(1 - i))", "The force there has no moment, so it drops out. " + ownWeight + (usesG ? gravity : ""), [line, result(R.letter, forces[i])])])
            }
            guard isPlace else { return nil }
            return lettered(R.letter, forces[0], [Step("Balance the forces up and down", "The two reactions together hold up the whole weight. " + (usesG ? gravity : ""), [MathLine(.multiply([.two, .symbol(R.letter)]), sum(loads.indices.map { product(weightTerm($0)) })), result(R.letter, forces[0])])])
        }

        guard let unknown, let found else { return nil }
        let load = loads[unknown]
        // The two forces first, or as letters when they aren't known yet.
        func sharing(_ total: Expr?) -> Step {
            let all = sum(loads.indices.map { product(weightTerm($0)) })
            if let k {
                let parts: [Expr] = k == .one ? [.symbol(F), .symbol(F)] : (Paper.size(k) > 1 ? [.multiply([n(k), .symbol(F)]), .symbol(F)] : [.symbol(F), .multiply([n(Paper.worked(.one / k)), .symbol(F)])])
                let small = Paper.size(forces[0]) <= Paper.size(forces[1]) ? forces[0] : forces[1]
                return Step("Balance the forces up and down", (k == .one ? "The two \(called)s are the same, so call each one \(F). " : "Call the smaller \(called) \(F). ") + (usesG ? gravity : ""), [MathLine(.add(parts), all)] + (total == nil ? [] : [result(F, small)]))
            }
            let i = told[held[0]] != nil ? 1 : 0
            return Step("Balance the forces up and down", "The two together hold up the whole weight. " + (usesG ? gravity : ""), [MathLine(.add([n(forces[1 - i]), .symbol(F)]), all), result(F, forces[i])])
        }
        if isPlace {
            // From which point: the one the letter's measured from, or the one said.
            var from: String?, letter: String?
            if let far, words == far.letter { from = load.at == far.to ? far.from : far.to; letter = far.letter }
            else if let m = Self.groups(#"^(?:distance|how far)(?: (?:of|is|does|from))? (?:the |its )?(centre of (?:mass|gravity)|\#(Self.things))(?: of the beam)?(?: (?:is|stands|sits|stand|sit|placed))* (?:from|of) (?:the )?(?:end |point )?(?-i:([A-Z]))$"#, words) { guard (load.name == "beam") == m.parts[1].lowercased().hasPrefix("centre"), load.name == "beam" || load.name == m.parts[1].lowercased() else { return nil }; from = m.parts[2] }
            else if let m = Self.groups(#"^distance (?:from|between) (?:the )?(?:end |point )?(?-i:([A-Z])) (?:to|and) (?:the |its )?(centre of (?:mass|gravity)|\#(Self.things))(?: of the beam)?$"#, words) { guard (load.name == "beam") == m.parts[2].lowercased().hasPrefix("centre"), load.name == "beam" || load.name == m.parts[2].lowercased() else { return nil }; from = m.parts[1] }
            else if let there = load.at, let m = Self.groups(#"^(?:(?:the )?(?:distance|length) (?:of )?)?(?-i:([A-Z])([A-Z]))$"#, words), m.parts[1] == there || m.parts[2] == there { from = m.parts[1] == there ? m.parts[2] : m.parts[1] }
            guard let from, let zero = at[from], from == start || from == end else { return nil }
            func away(_ p: Expr) -> Expr { let d = Paper.worked(p - zero); return Paper.size(d) < 0 ? Paper.worked(-d) : d }
            let x = Expr.symbol(letter ?? "x"), value = away(found)
            guard Paper.size(value) > 0 else { return nil }
            var down: [Expr] = [], up: [Expr] = []
            for (i, one) in loads.enumerated() {
                if i == unknown { down.append(.multiply(weightTerm(i) + [x])); continue }
                guard let p = one.at.flatMap({ at[$0] }) else { return nil }
                if away(p) != .zero { down.append(.multiply(weightTerm(i) + [n(away(p))])) }
            }
            for i in 0...1 where away(places[i]) != .zero { up.append(.multiply([n(forces[i]), n(away(places[i]))])) }
            let steps = [sharing(total), Step("Take moments about \(from)", "Clockwise and anticlockwise moments are equal, with x m from \(from) to \(load.name == "beam" ? "the centre of mass" : "the " + load.name).".replacingOccurrences(of: "with x m", with: "with \(letter ?? "x") m") + (ownWeight.isEmpty || load.name == "beam" ? "" : " " + ownWeight), [MathLine(sum(up), sum(down)), result(letter ?? "x", value)])]
            if let letter { return lettered(letter, value, steps) }
            return self.told("distance from \(from)", value, "m", steps)
        }
        // How heavy something is.
        let isLetter = load.letter.map { words == $0 } ?? false
        guard isLetter || Self.groups(#"^(mass|weight) of (?:the )?(beam|\#(Self.things))$"#, words).map({ ($0.parts[1].lowercased() == "mass") == load.isMass && $0.parts[2].lowercased() == load.name }) == true else { return nil }
        let name = load.letter ?? (load.isMass ? "m" : "W")
        var steps: [Step] = []
        if k == nil {
            guard let i = told[held[0]] != nil ? 0 : (told[held[1]] != nil ? 1 : nil), let line = moments(i, forces[i]) else { return nil }
            steps = [Step("Take moments about \(pivotName(1 - i))", "The force there has no moment, so it drops out. " + ownWeight + (usesG ? gravity : ""), [line, result(name, found)])]
        } else if let k {
            guard let there = load.at.flatMap({ at[$0] }) else { return nil }
            _ = there
            var down: [Expr] = []
            for (i, one) in loads.enumerated() { guard let p = one.at.flatMap({ at[$0] }) else { return nil }; if p != .zero { down.append(.multiply(weightTerm(i) + [n(p)])) } }
            let parts: [Expr] = k == .one ? [.symbol(F), .symbol(F)] : (Paper.size(k) > 1 ? [.multiply([n(k), .symbol(F)]), .symbol(F)] : [.symbol(F), .multiply([n(Paper.worked(.one / k)), .symbol(F)])])
            var up: [Expr] = []
            for i in 0...1 where places[i] != .zero { up.append(.multiply([parts[i], n(places[i])])) }
            guard !up.isEmpty, !down.isEmpty else { return nil }
            steps = [sharing(nil), Step("Take moments about \(start)", "Clockwise and anticlockwise moments are equal. " + ownWeight, [MathLine(sum(up), sum(down))]), Step("Solve the two together", "Put \(F) from the first into the second.", [result(name, found)])]
        }
        if isLetter { return lettered(name, found, steps) }
        return self.told(load.isMass ? "mass" : "weight", found, load.isMass ? "kg" : "N", steps)
    }

    /// A letter's value: its unit's written after it in the question, so it isn't part of the answer.
    private func lettered(_ letter: String, _ value: Expr, _ steps: [Step]) -> Problem? {
        let value = Paper.worked(value)
        guard Paper.size(value).isFinite, Paper.size(value) > 0 else { return nil }
        return Paper.told(letter, value, unit: nil, decimals: true, steps, text: input)
    }
}
