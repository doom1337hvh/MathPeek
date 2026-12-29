import Foundation

/// One steady acceleration over two stretches, with how long and how far each was: "It takes 2 s to travel from A to B and 4 s from B to C, where AB = 22 m and
/// BC = 104 m", "travels 22 m in the first 2 s and 104 m in the next 4 s". Two equations, for the speed at the start and the acceleration.
enum Stretches {
    static func problem(_ input: String) -> Problem? {
        guard input.count <= 600, input.range(of: #"accelerat|decelerat|retard"#, options: [.regularExpression, .caseInsensitive]) != nil, input.range(of: #"\bnext\b|\b[A-Z]{2} ?=|\b[A-Z] (?:and|to) (?:then )?(?:to )?[A-Z]\b"#, options: .regularExpression) != nil else { return nil }
        var question = PaperText(input)
        question.drop(PaperText.forms)
        guard !question.has(PaperText.argued), question.has(#"\b(?:constant|uniform|steady) (?:acceleration|deceleration|retardation)\b|\b(?:accelerat|decelerat|retard)\w+ (?:uniformly|constantly|steadily|is constant)\b|\buniformly (?:accelerat|decelerat)"#),
              !question.has(#"\brest\b|\bvertical\w*|\bgravity\b|\bconstant (?:speed|velocity)\b|\b(?:mass|kg|force|two (?:cars|trains|particles|cyclists)|slope|hill)\b"#) else { return nil }
        let N = PaperText.number
        var text = question.rest.replacingOccurrences(of: "¦", with: " ").replacingOccurrences(of: " +", with: " ", options: .regularExpression)
        guard let start = text.range(of: #"(?:^|(?<=[.?!,;:] )|(?<=\band ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        var ask = PaperText.piece(String(text[start.upperBound...]))
        text = String(text[..<start.lowerBound])
        guard !ask.isLeft(PaperText.asking) else { return nil }
        var story = PaperText.piece(text), names = ["A", "B", "C"]
        var far: [Expr?] = [nil, nil], time: [Expr?] = [nil, nil], total: Expr?
        func amount(_ s: String) -> Expr? { PaperText.value(s).flatMap { Paper.size($0) > 0 ? $0 : nil } }

        if let m = story.take(#"\b(?:travels|moves|covers|goes)(?: a distance of)? \#(N) m in (?:the |its )?first \#(N) s(?: of (?:its |the )?motion)?,? (?:and|then|and then) (?:a further |another )?\#(N) m in the (?:next|following) \#(N) s\b"#) {
            far = [amount(m[1]), amount(m[3])]; time = [amount(m[2]), amount(m[4])]; names = []
        } else if let m = story.take(#"\bin (?:the |its )?first \#(N) s(?: of (?:its |the )?motion)?,? (?:it |the \w+ )?(?:travels|moves|covers) \#(N) m,? (?:and|then|and then) in the (?:next|following) \#(N) s,? (?:it |the \w+ )?(?:travels |moves |covers )?\#(N) m\b"#) {
            far = [amount(m[2]), amount(m[4])]; time = [amount(m[1]), amount(m[3])]; names = []
        } else {
            // Three points in a line, in the order they're passed.
            guard let m = story.take(#"\b(?:(?:the|three|points?|signals?|posts?|markers?|cones?|telegraph|poles?|lamp|bus|stops?|straight|line|passes|through|past|on|a|road|at|passing) )+(?:(?:points?|signals?|posts?|markers?|cones?|poles?) )?(?-i:([A-Z])),? (?:and )?(?-i:([A-Z])),? and (?-i:([A-Z]))\b(?:,? in (?:that|this) order,?)?"#)
                    .map({ [$0[1], $0[2], $0[3]] }) ?? PlaceNames.order(question.text) else { return nil }
            names = m
            guard Set(names).count == 3 else { return nil }
            let pairs = [names[0] + names[1], names[1] + names[2]], whole = names[0] + names[2]
            // "AB = BC = 50 m."
            if let m = story.take(#"\b(?-i:\#(pairs[0])) ?= ?(?-i:\#(pairs[1])) ?= ?\#(N) m\b"#) { far = [amount(m[1]), amount(m[1])] }
            for (i, pair) in pairs.enumerated() where far[i] == nil {
                if let m = story.take(#"\b(?:the )?(?:distance )?(?-i:\#(pair)|from \#(pair.prefix(1)) to \#(pair.suffix(1))) ?(?:=|is) ?\#(N) m\b"#) { far[i] = amount(m[1]) }
            }
            if let m = story.take(#"\b(?:the )?(?:distance )?(?-i:\#(whole)) ?(?:=|is) ?\#(N) m\b"#) { total = amount(m[1]) }
            for i in 0...1 {
                let from = #"(?:the point )?(?-i:\#(names[i]))"#, to = #"(?:the point )?(?-i:\#(names[i + 1]))"#, how = #"(?:(?:travel|move|go|get|pass|drive|run) )?"#
                if let m = story.take(#"\b(?:(?:it|the \w+) )?(?:takes |took )?(?:a (?:further )?)?\#(N) s (?:to )?\#(how)(?:from )?\#(from) to \#(to)\b"#) ?? story.take(#"\b(?:travels |moves |goes )?from \#(from) to \#(to) (?:takes |in )?\#(N) s\b"#) { time[i] = amount(m[1]) }
            }
            // "4 s later it's at B, and 2 s after that at C."
            if let total {
                if far[0] == nil, let d = far[1] { far[0] = Paper.worked(total - d) } else if far[1] == nil, let d = far[0] { far[1] = Paper.worked(total - d) } else { return nil }
            }
        }
        guard let s1 = far[0], let s2 = far[1], let t1 = time[0], let t2 = time[1], Paper.size(s1) > 0, Paper.size(s2) > 0 else { return nil }
        story.drop(#"\b(?:constant|uniform|steady|straight|horizontal|line|its|acceleration|deceleration|accelerat\w+|decelerat\w+|uniformly|is|are|takes?|time)\b"#)
        guard !story.hasNumbersLeft, !story.isLeft(#"\b(?:then|before|after|speed|velocity|second|third|half|twice|distance|equal|same|brakes?|stops|mps|mpss|initial\w*|further|later|rate)\b|[=<>°]"#), !ask.hasNumbersLeft else { return nil }

        // s = ut + ½at² for the first stretch, and for both together.
        let T = Paper.worked(t1 + t2), S = Paper.worked(s1 + s2)
        let a = Paper.worked(.two * (S / T - s1 / t1) / t2), u = Paper.worked(s1 / t1 - .half * a * t1)
        // (It would have turned round on the way: how far isn't where it is then.)
        guard Paper.size(u) >= 0, Paper.size(u + a * T) >= 0, a != .zero else { return nil }
        let v1 = Paper.worked(u + a * t1), v2 = Paper.worked(u + a * T)
        func n(_ e: Expr) -> Expr { Paper.shown(e) }
        func line(_ s: Expr, _ t: Expr) -> MathLine { let half = Paper.worked(.half * t * t); return MathLine(n(s), .add([.multiply([n(t), .symbol("u")]), .multiply([n(half), .symbol("a")])])) }
        func result(_ name: String, _ e: Expr) -> MathLine { MathLine(.symbol(name), Engine.presentNumber(e, decimals: true).0, relation: e.number?.rational == nil ? "≈" : "=") }
        var steps = [Step("Use s = ut + ½at² for the first stretch", "u is its speed at \(names.first ?? "the start").", [line(s1, t1)]),
                     Step("Use it again for the two together", "The same u, with \(Paper.text(S)) m in \(Paper.text(T)) s.", [line(S, T)]),
                     Step("Solve the two equations", "", [result("a", a), result("u", u)])]
        let isSlowing = Paper.size(a) < 0
        func asks(_ pattern: String) -> Bool { ask.take(#"^[ ¦]*(?:the |its )?(?:value of (?:the |its )?)?(?:constant )?"# + pattern + #"(?: of (?:it|the \w+|(?-i:[A-Z])))?[ .?¦]*$"#) != nil }
        if asks("deceleration|retardation") { return isSlowing ? Paper.told("deceleration", Paper.worked(-a), unit: "m/s²", decimals: true, steps, text: input) : nil }
        if asks("acceleration") { return Paper.told("acceleration", a, unit: "m/s²", decimals: true, steps, text: input) }
        if asks("(?:initial|starting) (?:speed|velocity)|(?:speed|velocity) (?:at the start|with which it starts)") { return names.isEmpty ? Paper.told("initial speed", u, unit: "m/s", decimals: true, steps, text: input) : nil }
        guard !names.isEmpty, let m = ask.take(#"^[ ¦]*(?:the |its )?(?:speed|velocity)(?: of (?:it|the \w+))? (?:at|when (?:it|the \w+) (?:passes|reaches|is at)|as (?:it|the \w+) (?:passes|reaches))(?: through)? (?:the )?(?:point )?(?-i:([A-Z]))[ .?¦]*$"#), let i = names.firstIndex(of: m[1]) else { return nil }
        let speed = [u, v1, v2][i]
        if i > 0 { steps.append(Step("Then v = u + at", "", [MathLine(.symbol("v"), .add([n(u), .multiply([n(a), n(i == 1 ? t1 : T)])])), result("v", speed)])) }
        return Paper.told("speed at \(m[1])", speed, unit: "m/s", decimals: true, steps, text: input)
    }

    /// Three points, from the two stretches between them: AB and BC.
    private enum PlaceNames {
        static func order(_ text: String) -> [String]? {
            let pairs = text.matches(#"(?<![A-Za-z])[A-Z]{2}(?= ?(?:=|is))"#)
            for one in pairs { for other in pairs where one != other && one.last == other.first && one.first != other.last { return [String(one.first!), String(one.last!), String(other.last!)] } }
            return nil
        }
    }
}
