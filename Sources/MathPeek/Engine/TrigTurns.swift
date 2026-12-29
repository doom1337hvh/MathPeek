import Foundation

/// Revolutions as angles, and speeds of turning: "Convert 1.25 revolutions to radians", "A wheel turns at 45 revolutions per minute.
/// Write this in radians per second", "through how many degrees does it turn in 4 seconds".
enum TrigTurns {
    private static let unit = #"(revolutions?|turns?|rotations?|revs?|radians?|rads?|degrees?|°)"#, time = #"(seconds?|sec|s|minutes?|mins?|min|hours?|h)"#
    private static let words: Set<String> = ["convert", "change", "express", "a", "wheel", "disc", "disk", "record", "fan", "motor", "engine", "blade", "blades", "turntable", "shaft", "gear", "drum", "tyre", "carousel", "roundabout", "propeller", "spins", "spin", "spinning", "speed",
                                             "turns", "turning", "rotates", "rotating", "rotate", "revolves", "at", "angular", "rate", "constant", "steady", "makes", "through", "how", "many", "does", "turn", "its", "it", "find", "makes", "make", "completes", "complete", "spun", "equivalent", "same", "there", "full", "complete"]

    static func read(_ input: String) -> WordedTrig.Reading? {
        guard WordedTrig.has(#"\b(?:revolutions?|rotations?|rpm|revs?|turns?)\b|(?:radians?|rads?|degrees?|°) ?(?:per|/) ?[a-z]"#, input) else { return nil }
        var text = input.replacingOccurrences(of: #"\brpm\b|\brev/min\b"#, with: "revolutions per minute", options: [.regularExpression, .caseInsensitive])
        func take(_ pattern: String) -> [String]? {
            guard let (range, parts) = WordedTrig.groups(pattern, in: text) else { return nil }
            text.replaceSubrange(range, with: " ")
            return parts
        }
        // (What's turning, and how big it is, says nothing about how fast: "A pulley of radius 5 cm makes …". How far its rim goes is another question.)
        if !WordedTrig.has(#"\b(?:rim|edge|distance|far|linear|arc)\b"#, text) {
            text = text.replacingOccurrences(of: #"^\s*(?:an?|the) (?:[a-z]+(?:['’]s)? ){1,3}(?:(?:of|with|has|having) (?:an? )?(?:radius|diameter) (?:of )?\d+(?:\.\d+)? ?(?:cm|mm|m|metres|centimetres)\b ?,?(?: and)? ?)?(?=(?:is |are )?(?:turns?|turning|spins?|spinning|rotates?|rotating|revolves?|revolving|makes?|making|completes?|goes)\b)"#, with: "", options: [.regularExpression, .caseInsensitive])
        }
        /// The size of one: in turns, and in seconds.
        func turns(_ word: String) -> (size: Expr, name: String) {
            let word = word.lowercased()
            if word.hasPrefix("rad") { return (.one / .multiply([.two, .pi]), "radians") }
            return word.hasPrefix("deg") || word == "°" ? (.fraction(1, 360), "degrees") : (.one, "revolutions")
        }
        func seconds(_ word: String) -> (size: Int, name: String)? { word.isEmpty ? nil : (word.lowercased().hasPrefix("h") ? (3600, "hour") : (word.lowercased().hasPrefix("m") ? (60, "minute") : (1, "second"))) }
        let wantsPi = take(#",?\s*\b(?:(?:in|as)\s+)?(?:an?\s+)?(?:exact\s+)?(?:terms|multiples?) of (?:π|pi\b)"#) != nil
        let rate = #"(?:\s?(?:per|/|a|each|every)\s?\#(time)(?![a-z]))"#
        // What it's to be in, before what's given: "how many radians is 3 revolutions".
        guard let to = take(#"\bhow many \#(unit)(?![a-z])\#(rate)?"#) ?? take(#"\b(?:to|into|in|as)\s+\#(unit)(?![a-z])\#(rate)?"#),
              let from = take(#"(?<![\w.])(-?\d+(?:\.\d+)?(?:\s?/\s?\d+)?|½|¼|¾|\d*(?:\.\d+)?\s?π(?:\s?/\s?\d+)?)\s?(?:full |complete |of a )*\#(unit)(?![a-z])\#(rate)?"#), let amount = Parser.expression(from[1]) else { return nil }
        let (start, end) = (turns(from[2]), turns(to[1]))
        // (A plain angle from degrees to radians has a reader already.)
        guard start.name != end.name || seconds(from[3])?.name != seconds(to[2])?.name, start.name == "revolutions" || end.name == "revolutions" || !from[3].isEmpty || !to[2].isEmpty else { return nil }
        // "turns through 540° in 3 seconds": so much in that long.
        var taking: (Expr, Int, String)?
        if seconds(from[3]) == nil, seconds(to[2]) != nil, let found = take(#"\b(?:in|every|each)\s+(\d+(?:\.\d+)?|½)\s?\#(time)(?![a-z])"#), let size = seconds(found[2]), let long = Parser.expression(found[1]) { taking = (long, size.size, size.name) }
        // "… does it turn in 4 seconds": how long for.
        var lasting: (Expr, Int, String)?
        if seconds(from[3]) != nil, seconds(to[2]) == nil {
            guard let found = take(#"\b(?:in|after|during|for|every|each)\s+(?:(\d+(?:\.\d+)?|½|one|a)\s?)?\#(time)(?![a-z])"#), let size = seconds(found[2]), let long = found[1].isEmpty || ["one", "a"].contains(found[1].lowercased()) ? .one : Parser.expression(found[1]) else { return .refused }
            lasting = (long, size.size, found[1].isEmpty ? size.name : "\(found[1]) \(size.name)\(long == .one ? "" : "s")")
        } else if taking == nil, (seconds(from[3]) == nil) != (seconds(to[2]) == nil) { return .refused }
        var question = WordedTrig.Question(text: text)
        WordedTrig.takeRounding(&question)
        let (said, maths) = WordedTrig.split(question.text)
        guard maths.isEmpty, !question.isBroken, said.allSatisfy({ WordedTrig.plain.contains($0) || words.contains($0) }) else { return .refused }
        return MathSettings.$angles.withValue(end.name == "degrees" ? .degrees : .radians) {
            var value = amount, steps: [Step] = []
            func line(_ expr: Expr, _ name: String, _ every: String?) -> MathLine { MathLine(expr, suffix: name + (every.map { " per " + $0 } ?? "")) }
            func tidy(_ expr: Expr) -> Expr { let done = TrigValues.tidy(Simplify.expand(expr)); return done.number?.rational.map { $0.isInteger || $0.denominator > 99 } ?? true ? done : (done.evaluate().map { abs($0 * 1000 - ($0 * 1000).rounded()) < 1e-9 ? .number(.real($0)) : done } ?? done) }
            var every = seconds(from[3])
            let wanted = seconds(to[2])
            if let taking {
                value = tidy(value / taking.0)
                every = (taking.1, taking.2)
                steps.append(Step("Divide by the time", "That's how far it turns every \(taking.2).", [line(value, start.name, taking.2)]))
            }
            if start.name != end.name {
                value = tidy(.multiply([value, start.size / end.size]))
                let whole = end.name == "revolutions" ? start.name : end.name, one = whole == "radians" ? "2π radians" : "360°"
                steps.append(Step(end.name == "revolutions" ? "Divide by \(whole == "radians" ? "2π" : "360")" : (start.name == "revolutions" ? "Multiply by \(whole == "radians" ? "2π" : "360")" : "Change the angle to \(end.name)"), start.name == "revolutions" || end.name == "revolutions" ? "One revolution is \(one)." : "180° is π radians.", [line(value, end.name, every?.name)]))
            }
            if let every, let wanted, every.size != wanted.size {
                value = tidy(every.size > wanted.size ? value / .integer(every.size / wanted.size) : .multiply([value, .integer(wanted.size / every.size)]))
                steps.append(Step("Change it to every \(wanted.name)", "\(every.size > wanted.size ? "There are \(every.size / wanted.size) \(wanted.name)s in \(every.name == "hour" ? "an" : "a") \(every.name), so divide." : "There are \(wanted.size / every.size) \(every.name)s in \(wanted.name == "hour" ? "an" : "a") \(wanted.name), so multiply.")", [line(value, end.name, wanted.name)]))
            }
            if let every, let lasting {
                value = tidy(.multiply([value, lasting.0, .fraction(lasting.1, every.size)]))
                steps.append(Step("Multiply by the time", "It turns this far in \(lasting.2).", [line(value, end.name, nil)]))
            }
            guard let double = value.evaluate(), double.isFinite else { return .refused }
            // (So many turns is a plain number; only an angle in radians is left with π in it.)
            if end.name == "revolutions", !wantsPi, !question.wantsExact { value = value.number?.isExact == true ? value : .number(.real(double)) }
            let isWhole = value.number?.rational?.isInteger == true, hasPi = Format.text(value).contains("π")
            if wantsPi, !hasPi { return .refused }
            let shown: Expr = if let rounding = question.rounding, !isWhole, !wantsPi { .symbol(rounding.text(double)) } else { value }
            let suffix = end.name == "degrees" && wanted == nil ? "°" : end.name + (wanted.map { " per " + $0.name } ?? "")
            return WordedTrig.told([MathLine(shown, suffix: suffix)], steps, close: hasPi && (question.rounding == nil || wantsPi) ? "≈ " + TrigForms.close(double) : nil)
        }
    }
}
