import Foundation

/// What an amount is, beyond its unit. A length may be how far a spring has stretched or how long it is now, how high something
/// was lifted or how far it slid down a slope, a whole wavelength or half of one. A formula takes an amount only when the words
/// say it's the one the formula means.
extension Science.Question {
    /// Which part of the letter's own amount this is: 1 where it's the very thing, 2 where it's half of it, and nil where it's something else.
    func fits(_ amount: Science.Amount, _ letter: String, _ rule: Rule) -> (times: Double, why: String)? {
        guard amount.kind == "length" else { return (1, "") }
        switch letter {
        case "e": return isStretch(amount) ? (1, "") : nil
        case "h": return rule.unit == "Pa" || rule.sum.contains("ρ") || isHeight(amount) ? (1, "") : nil
        case "λ": return wavelengths(amount).map { ($0, $0 == 1 ? "" : "From a crest to the next trough is half a wavelength, so double it.") }
        case "d": return arm(amount).map { ($0, $0 == 1 ? "" : "It turns about its middle, so the end is half the length away.") }
        default: return (1, "")
        }
    }

    /// How much longer a spring has got, and not how long it is.
    func isStretch(_ way: Science.Amount) -> Bool {
        if way.place.isEmpty { return true }
        if ScienceReading.has(#"\b(?:length|long|original|natural|unstretched)\b[^.]*$|\b(?:is now|to|from|becomes) (?:a |an |its )?(?:new |total )?(?:length of )?$"#, way.before), !ScienceReading.has(#"\bby (?:a length of |a further |an? extra |about )?$|\bextension (?:of |is |= ?)?$"#, way.before) { return false }
        return ScienceReading.has(#"\bby (?:a length of |a distance of |a further |an? extra |about )?$|\bexten(?:sion|ds?|ded)\b[^.]*$|\bcompress\w*\b[^.]*$|\bstretch(?:es|ed|ing)? (?:it |the spring |a spring |a distance of |through )?$|\bstretch(?:es|ed)\b(?:(?! to\b)[^.])*$|\be ?= ?$|\bx ?= ?$"#, way.before)
            || ScienceReading.has(#"^ (?:extension|longer|of extension|stretch|compression)\b"#, way.after)
    }

    /// Straight up or down, and not along a slope or the ground.
    func isHeight(_ way: Science.Amount) -> Bool {
        let near = way.before + " | " + way.after
        if ScienceReading.has(#"\bhorizontal|\balong\b"#, near), !ScienceReading.has(#"\bvertical|\bheight\b"#, near) { return false }
        // (Beside a slope, only what's said to be the height is.)
        if has(#"\bramps?\b|\bhills?\b|\bslopes?\b|\bincline\b|\bescalator\b|\bslides?\b|\bski|\broads?\b|\btracks?\b|\bpath\b|\bmountain\b|\broller ?coaster\b|\bsledge|\bstaircase\b|\bplank\b"#) {
            return ScienceReading.has(#"\bvertical\w*\b[^.]*$|\bheight\b[^.]*$|\b(?:rises|raised|lifted|falls|drops|climbs) (?:by |through |up )?$"#, way.before) || ScienceReading.has(#"^ (?:high|tall|higher|lower|above|below|vertically|in height|up\b(?! (?:a|the) (?:ramp|slope|hill)))\b"#, way.after)
        }
        return true
    }

    /// How many of it make a wavelength.
    func wavelengths(_ way: Science.Amount) -> Double? {
        if ScienceReading.has(#"\bamplitude\b[^.]*$|\bheight\b[^.]*$|\btravels?\b[^.]*$|\bdeep\b"#, way.before) || ScienceReading.has(#"^ (?:high|deep|tall|away)\b|^ (?:of )?amplitude\b"#, way.after), !ScienceReading.has(#"\bwavelength\b[^.]*$"#, way.before) { return nil }
        let top = "(?:crests?|peaks?|compressions?)", bottom = "(?:troughs?|rarefactions?)", near = way.before + " | " + way.after
        if ScienceReading.has(#"\bhalf (?:a|the|of (?:a|the|one)) wavelength\b"#, near) { return 2 }
        if ScienceReading.has("\\b\(top)\\b[^.|]*\\b\(bottom)\\b|\\b\(bottom)\\b[^.|]*\\b\(top)\\b", near) {
            return ScienceReading.has(#"\b(?:next|nearest|adjacent|neighbouring|following|closest|consecutive)\b"#, near) && !ScienceReading.has(#"\bvertical|\bnext but\b"#, near) ? 2 : nil
        }
        if ScienceReading.has(#"\bwavelengths?\b[^.]*$|\bλ ?(?:=|is|of) ?$|\bwaves? (?:are |is )?of length $|\bwaves? (?:is|are) $"#, way.before) || ScienceReading.has(#"^ (?:wavelength|long|apart)\b"#, way.after) { return 1 }
        let same = "(?:crests?|peaks?|troughs?|wavefronts?|waves?|ripples?|compressions?|rarefactions?)"
        if ScienceReading.has("\\b(?:adjacent|successive|consecutive|neighbouring|next|nearest)\\b[^.|]*\\b\(same)\\b|\\b(?:one|a|each) \(same) (?:and|to) the next\\b|\\b\(same) (?:and|to) (?:the )?next\\b", near), !ScienceReading.has(#"\bnext but\b"#, near) { return 1 }
        return nil
    }

    /// How far a force is from what it turns: 1 where it's told, a half where the whole length is and the pivot's in the middle.
    func arm(_ way: Science.Amount) -> Double? {
        let near = way.before + " | " + way.after
        if ScienceReading.has(#"^ from (?:one|the|its|either|the other|an?) (?:other |far |left |right |left-hand |right-hand )?end\b"#, way.after) { return nil }
        let isWhole = ScienceReading.has(#"^ (?:long|in length|(?:\w+ )?(?:beam|plank|rod|ruler|see-?saw|bar|pole))\b"#, way.after) || ScienceReading.has(#"\b(?:total |whole )?length (?:is |of |= ?)?$"#, way.before)
        let isMiddle = has(#"\b(?:pivot\w*|balanced?|hinged|supported|fulcrum|turns?|rotates?)\b[^.]*\b(?:centre|center|middle|mid-?point|half-?way)\b|\b(?:centre|center|middle|mid-?point) of (?:the |a )?\w+ (?:is|has) (?:a |the )?pivot"#)
        guard isMiddle, isWhole, !ScienceReading.has(#"\bfrom the (?:pivot|centre|center|middle|fulcrum)\b"#, near) else { return 1 }
        return has(#"\b(?:at|on|to) (?:one|the|an|its|either|each|one of the|the other|the far) (?:very )?ends?\b"#) ? 0.5 : nil
    }

    /// Whether an amount is of the thing asked about alone, and not of what it's in as well: "the beaker and the liquid in it".
    func isAlone(_ mass: Science.Amount) -> Bool {
        let holder = #"(?:beaker|bottle|jug|flask|cylinder|container|cup|bucket|tank|jar|dish|crucible|tube|bag|basin|pan|bowl|vase|bath|can|carton)"#
        if ScienceReading.has("\\b\(holder)\\b[^.;]{0,30}\\b(?:and|with|containing|full|filled|plus)\\b[^.;]*$|\\b(?:full|filled|and (?:the|its|a)) (?:\\w+ )?\(holder)\\b[^.;]*$|\\bmass of (?:a |an |the )?(?:\\w+ )?\(holder) (?:of|and|with|plus)\\b[^.;]*$", mass.before), !ScienceReading.has(#"\bmass of (?:the |its )?(?:liquid|contents|water|oil|milk|solution)\b[^.;]*$"#, mass.before) { return false }
        return !ScienceReading.has("^ (?:when|with) (?:it is |it's )?(?:full|filled)|^,? (?:including|with) the \(holder)", mass.after)
    }

    // MARK: Percentages

    /// Whether the answer's to be a percentage.
    static func wantsPercentage(_ small: String) -> Bool { ScienceReading.has(#"\bpercentage\b|\bper ?cent\b(?! of)|\bin %|\bas a %"#, small) }

    /// An efficiency the way it's asked for: 0.75, or 75%.
    static func asPercentage(_ working: Science.Working, _ small: String) -> Science.Working {
        guard working.unit == nil, working.sign == nil else { return working }
        var working = working
        if wantsPercentage(small) {
            working.sum = "(\(working.sum))*100"; working.formula += " × 100%"; working.sign = "%"; working.isSettled = true; working.also = nil
        } else if working.also == nil, let value = Parser.expression(working.sum)?.evaluate(), let near = Science.rounded(value * 100, 4) { working.also = "As a percentage, \(Science.shown(ScienceReading.tidy(near)))%." }
        return working
    }

    // MARK: Questions the numbers don't answer

    /// Words that say the numbers told aren't the ones a formula needs.
    var isBeyond: Bool {
        if name == "density" || name == "volume", Science.weighsMore(small) { return true }
        if ["density", "volume", "mass"].contains(name), has(#"\bhollow\b|\bhas a hole\b|\bpart(?:ly|ially) (?:full|filled)\b"#) { return true }
        // A time that isn't how long the journey took.
        if ["speed", "time", "distance"].contains(name), has(#"\blate\b|\bdelay\w*|\bearl(?:y|ier)\b|\bbehind schedule\b|\bahead of (?:schedule|time)\b|\blocal time\b|\btime (?:zones?|difference)\b|\boverdue\b|\b(?:minutes?|hours?|mins?|h|s|seconds?) (?:after|before) (?:her|his|their|its|the (?:first|other|second)|another)\b|\blater than\b|\bhead start\b|\bset off (?:first|later|before|after)\b"#) { return true }
        // A mass or a volume of more than what's asked about.
        if name == "density" || name == "volume", let mass = one("mass"), !isAlone(mass) { return true }
        return false
    }

    /// Nothing moves, or it ends up where it was: the answer is nought, whatever the numbers.
    func stillness() -> Science.Working? {
        let ask = which + " " + reading.ask
        var none: [String] = []
        if name == "speed", ScienceReading.has(#"\bvelocity\b"#, ask), let time = one("time"), all("length").count == 1, amounts.count == 2, ScienceReading.has(#"\baverage\b|\bmean\b"#, ask) {
            guard has(#"\b(?:one|a|1|complete|full|single|whole) (?:complete |full |whole )?laps?\b|\blap of\b|\b(?:back|returns?|returning) (?:to|at) (?:the |its |her |his |where )?(?:start\w*|same (?:point|place))"#), !has(#"\bhalf\b|\bquarter\b|\bthird of\b"#) else { return nil }
            return .init(formula: "average velocity = displacement ÷ time", why: "It ends where it started, so the displacement is 0 m, however far it went. Use", sum: "0/\(Science.typed(size(time, in: Measure("s"), &none)))", unit: Science.Question.measure("m/s"))
        }
        if ["momentum", "kinetic energy"].contains(name), !asksChange, ScienceReading.has(#"\b(?:after|once|when) (?:it (?:has |is )?(?:stop|come|at rest)|the (?:crash|collision|impact|car has stopped)|it stops|stopping)"#, reading.ask), has(#"\bstops?\b|\bstopped\b|\bto rest\b|\bto a (?:stop|halt|standstill)\b"#), let mass = one("mass"), all("mass").count == 1 {
            let m = Science.typed(size(mass, in: Measure("kg"), &none))
            return name == "momentum" ? .init(formula: "momentum = mass × velocity", why: "It has stopped, so its velocity is 0 m/s. Use", sum: "\(m)*0", unit: Science.Question.measure("kg m/s"))
                : .init(formula: "kinetic energy = ½ × mass × speed²", why: "It has stopped, so its speed is 0 m/s. Use", sum: "0.5*\(m)*0^2", unit: Measure("J"))
        }
        if name == "work done", let force = one("force"), amounts.allSatisfy({ ["force", "length", "time"].contains($0.kind) }) {
            let push = Science.typed(size(force, in: Measure("N"), &none))
            if ScienceReading.has(#"\b(?:hold|holds|holding|held)\b|\bwhile (?:it is|it's) (?:held|still|at rest|not moving)\b"#, reading.ask) || has(#"\b(?:does not|doesn't|did not|didn't) move\b"#) { return .init(formula: "work done = force × distance moved", why: "It doesn't move while it's held, so the distance is 0 m. Use", sum: "\(push)*0", unit: Measure("J")) }
            if has(#"\bhorizontal"#), ScienceReading.has(#"\bweigh"#, force.before + force.after), ScienceReading.has(#"\blift|\bagainst gravity\b|\bby gravity\b|\bagainst (?:its|the) weight\b"#, reading.ask) { return .init(formula: "work done = force × distance moved in its direction", why: "The weight acts straight down and it only moves sideways, so it's lifted 0 m. Use", sum: "\(push)*0", unit: Measure("J")) }
        }
        return nil
    }

    /// Whether the force told does any work in the way told: nothing held still or carried along does.
    var isMoved: Bool { !has(#"\bheld\b|\bholds?\b|\bholding\b|\bat rest\b|\bstationary\b|\bdoes(?:n't| not) move\b"#) && !(has(#"\bcarr(?:y|ies|ied|ying)\b"#) && has(#"\bhorizontal|\balong\b|\bacross\b"#)) }
}

extension Science {
    /// Whether the mass told is of a container as well as what's in it, so it isn't the mass whose density is wanted: "a bottle containing
    /// 500 cm³ of oil has a mass of 450 g", with nothing said about the bottle by itself.
    static func weighsMore(_ text: String) -> Bool {
        let holder = #"(?:beaker|bottle|jug|flask|measuring cylinder|container|cup|bucket|tank|jar|dish|crucible|test tube|basin|pan|bowl|vase|carton)"#
        guard ScienceReading.has("\\b\(holder)\\b", text), !ScienceReading.has(#"\bempty\b|\bby itself\b|\bon its own\b|\bwithout\b"#, text), ScienceReading.matches(#"\d ?(?:kg|g|grams|kilograms|tonnes)\b(?! ?(?:/|per))"#, text).count == 1 else { return false }
        return ScienceReading.has("\\bmass of (?:a |an |the )?(?:\\w+ )?\(holder) (?:and|with|full|plus|of|containing)\\b|\\b\(holder) (?:full|filled|and (?:the|its)|with|containing|of|together) [^.]{0,40}\\b(?:mass|weighs?)\\b|\\bmass of (?:the |a )?[a-z]+ (?:and|with|plus) (?:the |its |a )?\(holder)\\b", text)
    }
}
