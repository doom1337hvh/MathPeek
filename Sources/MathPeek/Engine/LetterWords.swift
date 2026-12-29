import Foundation

/// "A car accelerates from u m/s to 20 m/s… Find the value of u": an amount that's only a letter with its unit. The letter's taken out and what it stands
/// for is asked for by name ("the initial speed"), so the rules for those words answer it. The letter has to be there just once, and be the only one.
enum LetterWords {
    static func problem(_ input: String, by solve: (String) -> Problem?) -> Problem? {
        guard input.count <= 700, input.range(of: #"\b(?:[Ff]ind|[Cc]alculate|[Ww]ork out|[Dd]etermine|[Ww]hat is|[Ss]tate) (?:the )?(?:exact )?(?:value of )?[A-Za-zμµ]\b(?![A-Za-z'])"#, options: .regularExpression) != nil else { return nil }
        let question = PaperText(input)
        guard !question.has(PaperText.argued) else { return nil }
        var text = question.text.replacingOccurrences(of: PaperText.forms, with: "", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: "µ", with: "μ")
        guard let ask = groups(#"\b(?:hence )?(?:find|calculate|work out|determine|what is|state) (?:the )?(?:exact )?(?:value of )?((?-i:[A-Za-zμ])) ?[.?]? ?$"#, text) else { return nil }
        let X = ask.parts[1]
        text = String(text[..<ask.all.lowerBound]).replacingOccurrences(of: #"\b(?:given that|hence),? ?$"#, with: "", options: [.regularExpression, .caseInsensitive])
        // "(u < 34)": a check on the answer.
        var limits: [(isLess: Bool, size: Double)] = []
        while let m = groups(#",? ?\(? ?(?:\b(?:where|with) )?(?<![A-Za-z'])\#("(?-i:" + X + ")") ?([<>]) ?(\d+(?:\.\d+)?)(?: mps)? ?\)?"#, text), let size = Double(m.parts[2]) { limits.append((m.parts[1] == "<", size)); text.replaceSubrange(m.all, with: "") }
        // (A second question before it, or another letter to find as well.)
        guard text.range(of: PaperText.asking, options: [.regularExpression, .caseInsensitive]) == nil, count(place(X), text) == 1 else { return nil }
        for (story, wanted, unit) in named(X, in: text) {
            guard count(place(X), story) == 0, count(#"(?<![A-Za-z'\d.] ?)(?<![A-Za-z'])[A-Za-z] (?:mpss|mps|kmph|kg|N|newtons|seconds|metres)\b|\b[b-hj-zB-HJ-Z] [ms]\b"#, story) == 0 else { continue }
            let tidy = story.replacingOccurrences(of: #" +([.,])"#, with: "$1", options: .regularExpression).replacingOccurrences(of: #"[,.]+(?=\.)"#, with: "", options: .regularExpression).replacingOccurrences(of: #",(?=,)"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: "  +", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            guard var problem = solve(tidy + (tidy.hasSuffix(".") ? "" : ".") + " Find the \(wanted)."), case .worded(_, let answers) = problem.kind, answers.count == 1, var line = answers.first, line.suffix == unit else { continue }
            guard let value = line.parts.last?.evaluate(), limits.allSatisfy({ $0.isLess ? value < $0.size : value > $0.size }) else { continue }
            // (The unit's written after the letter in the question, so it isn't part of the letter's value.)
            line.suffix = nil
            problem.kind = .worded(question: X, answers: [line])
            if let unit { problem.approximation = problem.approximation.map { $0.hasSuffix(unit) ? String($0.dropLast(unit.count)).trimmingCharacters(in: .whitespaces) : $0 } }
            problem.text = input
            return problem
        }
        return nil
    }

    private static func groups(_ pattern: String, _ text: String) -> (all: Range<String.Index>, parts: [String])? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let all = Range(match.range, in: text) else { return nil }
        return (all, (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
    }

    /// The letter by itself. (An "a" is mostly a word: only one with its unit is the acceleration.)
    private static func place(_ X: String) -> String { X == "a" ? #"(?<![A-Za-z'])a(?= mpss\b)"# : #"(?<![A-Za-z'])\#(X)(?![A-Za-z'])"# }

    private static func count(_ pattern: String, _ text: String) -> Int { Patterns.expression(pattern: pattern)?.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) ?? 0 }

    /// The story without the letter, what the letter stands for, and the unit that has. Where it can be put two ways, both.
    private static func named(_ letter: String, in text: String) -> [(story: String, wanted: String, unit: String?)] {
        let X = "(?-i:\(letter))"
        func without(_ m: (all: Range<String.Index>, parts: [String]), _ put: String = " ") -> String { text.replacingCharacters(in: m.all, with: put) }
        if letter == "μ" {
            guard let m = groups(#",? ?(?:\b(?:with|and|where|given that) )?\b(?:a |the )?coefficient of friction(?: between [^.,;]{3,70}?)? (?:is |of |= ?)?μ"#, text) else { return [] }
            return [(without(m), "coefficient of friction", nil)]
        }
        // Speeds.
        if groups(#"\b\#(X) mps\b"#, text) != nil {
            // "It passes A with speed u."
            if let m = groups(#"\b((?:passes|passing|leaves|reaches|is at|arrives at)(?: through)? (?:the |a )?(?:point |station |post )?(?-i:([A-Z])))\b,? (?:with|at) (?:a )?(?:(?:speed|velocity)(?: of)? )?\#(X) mps\b"#, text) { return [(without(m, m.parts[1]), "speed at \(m.parts[2])", "m/s")] }
            if let m = groups(#"\bfrom (?:an? )?(?:initial )?(?:(?:speed|velocity) of )?\#(X) mps (?=to\b)"#, text) { return [(without(m), "initial speed", "m/s")] }
            if let m = groups(#"\b(hits|strikes|reaches) the (ground|sea|water|floor) (?:with|at) (?:a )?(?:speed|velocity)(?: of)? \#(X) mps\b"#, text) { return [(without(m), "speed with which it hits the \(m.parts[2])", "m/s")] }
            if let m = groups(#",? ?(?:\b(?:and|until|when) )?(?:\b(?:it|he|she|the \w+) )?\b(?:reaching|reaches|attaining|attains|to|(?:its |the )?final (?:speed|velocity) is) (?:a )?(?:maximum |final |top )?(?:(?:speed|velocity) (?:of )?)?\#(X) mps\b"#, text) { return [(without(m), "final speed", "m/s")] }
            if let m = groups(#"\b(?:with|at|has) (?:an? )?(?:constant )?(?:initial )?(?:(?:speed|velocity) (?:of )?)?\#(X) mps\b"#, text) { return [(without(m), "initial speed", "m/s")] }
            return []
        }
        if let m = groups(#",? ?\b(?:(?:and )?(?:its |the |a |an )?(?:constant |uniform )?(accelerat|decelerat|retard)\w+(?: (?:uniformly|of (?:the \w+|it)))? (?:is|of) |(?:at|with|of) (?:an? )?(?:constant |uniform )?(?:(?:rate|acceleration|deceleration) (?:of )?)?)\#(X) mpss\b"#, text) {
            let isSlowing = text.range(of: #"\bdecelerat|\bretard|\bslow|\bbrak"#, options: [.regularExpression, .caseInsensitive]) != nil, isSpeeding = text.range(of: #"\baccelerat(?:es|ing|ed)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
            guard !(isSlowing && isSpeeding) else { return [] }
            return [(without(m, " uniformly "), isSlowing ? "deceleration" : "acceleration", "m/s²"), (without(m), isSlowing ? "deceleration" : "acceleration", "m/s²")]
        }
        if let m = groups(#",? ?(?:\b(?:and|it|the \w+|then) )*\b(?:hits|reaches|strikes|lands on|returns to) the (ground|sea|water|floor) (?:after |in )(?:a time (?:of )?)?\#(X) (?:seconds|s)\b(?: later)?"#, text) { return [(without(m), "time taken to hit the \(m.parts[1])", "seconds")] }
        if let m = groups(#",? ?\b(?:for|in|after|during|takes|taking|lasting) (?:a |the )?(?:further )?(?:(?:time|period) (?:of )?)?\#(X) (?:seconds|s)\b(?: later)?"#, text) {
            let isLanding = groups(#"\b(?:hits|reaches|strikes|lands on) the (?:ground|sea|water|floor)$"#, String(text[..<m.all.lowerBound])) != nil || groups(#"^ to (?:hit|reach|fall to|strike) the (?:ground|sea|water|floor)"#, String(text[m.all.upperBound...])) != nil
            return [(without(m), isLanding ? "time taken to hit the ground" : "time taken", "seconds")]
        }
        // Heights and distances.
        if let m = groups(#"\b(?:from|at) (?:a |the )?(?:point (?:at )?)?(?:a )?(?:vertical )?height (?:of )?\#(X) (?:metres|m)\b(?: above(?: the)?(?: horizontal| level)? (?:ground|floor|sea|water))?"#, text) { return [(without(m, "from the top of a cliff"), "height of the cliff", "m")] }
        if let m = groups(#"\b(cliff|tower|building|bridge)(?:,? (?:of height|which is|that is|is))? \#(X) (?:metres|m)\b(?: high| tall)?"#, text) { return [(without(m, m.parts[1]), "height of the \(m.parts[1])", "m")] }
        if let m = groups(#",? ?(?:\b(?:and|to) )?(?:\bit )?\b(?:reach(?:es|ing)?|rises to) (?:a |its )?(?:greatest |maximum )height (?:of )?\#(X) (?:metres|m)\b(?: above (?:the ground|its starting point|the point of projection))?"#, text) { return [(without(m), "greatest height", "m")] }
        if let m = groups(#",? ?(?:\b(?:and|while|in|over) )?(?:\bit )?\b(?:travels|travelling|covers|covering|moves|moving|over|in|for|of|through) (?:a )?(?:total )?(?:distance (?:of )?)?\#(X) (?:metres|m)\b"#, text) { return [(without(m), "distance travelled", "m")] }
        if let m = groups(#",? ?\b(?:(?:of|has|with|whose) )?(?:a )?mass (?:of |is )?\#(X) kg\b"#, text) { return [(without(m), "mass", "kg")] }
        // A force: said without its size, or not said at all.
        if let m = groups(#"((?:\b(?:a|an|the|by|of|and|with|its|against|has) )*)\b((?:horizontal |vertical |constant |driving |braking |resultant |frictional |air |total |normal |upward |resistive |single )*(force|tension|thrust|reaction|resistance|friction)(?: in (?:the|each) \w+| of the engine)?(?: to (?:its |the )?motion)?),? ?(?:(?:of|is|has|with|a|constant|magnitude) )*\#(X) (?:N|newtons)\b"#, text) {
            let name = m.parts[3].lowercased(), full = m.parts[2].replacingOccurrences(of: #"\b(?:constant|total|single) "#, with: "", options: [.regularExpression, .caseInsensitive]).lowercased()
            return [(without(m, m.parts[1] + m.parts[2]), name == "force" ? "magnitude of the \(full)" : full, "N"), (without(m), name == "force" ? "magnitude of the \(full)" : full, "N")]
        }
        return []
    }
}
