import Foundation

/// Motion told by the letters of the points on the way: "passes A with speed 5 m/s and 4 s later it passes B, where AB = 50 m", "thrown up from A. The point
/// A is 17.5 m above the ground". Put the plain way, with no letters, it's a question the straight-line rules know. Any letter that's left means it wasn't.
enum PointWords {
    static func plainly(_ input: String) -> String? {
        guard input.count <= 600, input.range(of: #"\b(?:points?|signal|post|marker|cone) [A-Z]\b|\b(?:passes|through|at|from|to|leaves|reaches) [A-Z]\b|\b[A-Z]{2} ?=|\b[a-z] (?:m|metres) above\b|\bfrom when\b|\bbetween the \w+ being\b|\btakes [\d.]+ ?s(?:econds)? to (?:return|reach|hit|fall|get back)\b"#, options: .regularExpression) != nil else { return nil }
        let text = PaperText(input).text
        return aboveTheGround(text) ?? betweenTwo(text)
    }

    private static let N = #"(\d+(?:\.\d+)?)"#

    private static func groups(_ pattern: String, _ text: String) -> (all: Range<String.Index>, parts: [String])? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), let all = Range(match.range, in: text) else { return nil }
        return (all, (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
    }

    private static func swap(_ text: inout String, _ pattern: String, _ with: String) {
        text = text.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive])
    }

    // MARK: Up and down

    private static func aboveTheGround(_ given: String) -> String? {
        guard given.range(of: #"\b(?:vertical\w*|upwards?|downwards?|dropped|falls)\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        var text = given
        let ground = #"(?:the |a )?(?:horizontal |level )*(?:ground(?: level)?|floor|sea(?: level)?|water|beach)"#
        // "The point A is 17.5 m above horizontal ground."
        if let m = groups(#",? ?(?:\b(?:where|and) )?\b(?:the )?(?:point )?((?-i:[A-Z])),? (?:is|which is) (?:at a height of |a (?:vertical )?(?:height|distance) of )?"# + N + #" m (?:vertically )?above "# + ground + #"(?= ?[.,;¦]|$)"#, text) {
            text.replaceSubrange(m.all, with: "")
            guard let start = groups(#"\b(?:from|at) (?:a |the )?(?:fixed )?(?:point )?(?-i:\#(m.parts[1]))\b"#, text) else { return nil }
            text.replaceSubrange(start.all, with: "from a point \(m.parts[2]) m above the ground")
            swap(&text, #"\. ?\."#, ".")
            swap(&text, #"\babove (?:the point )?(?-i:\#(m.parts[1]))\b"#, "above the point of projection")
        } else if let m = groups(#"\bfrom (?:a |the )?(?:fixed )?(?:point )?(?:(?-i:[A-Z]),? )?(?:which is |at a height of |at a height )?((?-i:[a-zH])) (?:m|metres) (?:vertically )?above "# + ground + #"(?= ?[.,;¦]|\b)"#, text) {
            // "From a point h m above the ground… Find the value of h."
            text.replaceSubrange(m.all, with: "from the top of a cliff")
            guard let ask = groups(#"\b(?:the )?(?:value of )?(?-i:\#(m.parts[1]))(?= ?[.?]? ?$)"#, text) else { return nil }
            text.replaceSubrange(ask.all, with: "the height of the cliff")
        }
        // "The time from when it is thrown to when it hits the ground."
        swap(&text, #"\btime (?:(?:that )?(?:elapses|it takes|taken) )?(?:from (?:when|the (?:instant|moment)(?: when| that)?)|between(?: when)?) (?:the \w+|it) (?:is|was|being) (?:thrown|projected|released|dropped)(?: from [^.?]{1,20}?)? (?:to|until|and) (?:(?:the (?:instant|moment) )?(?:when|that) )?(?:the \w+|it)?(?: first)? ?(?:hits|hitting|reaches|reaching|strikes|striking) "#, "time taken to hit ")
        // "The ball takes 4 s to return to the ground."
        swap(&text, #"\b(?:the \w+|it) takes "# + N + #" s to (?:return to|reach|hit|fall to|get back to) (?:the )?(ground|floor|sea|water)(?: level)?(?: again)?(?= ?[.,;]|$)"#, "it hits the $2 after $1 s")
        guard text != given, text.range(of: #"\b(?:point )?(?!I\b|A (?:ball|stone|particle|coin|rock|key|small|cricket|tennis|brick|pebble|marble|student|boy|girl|man|woman|child|person)\b)[B-HJ-Z]\b(?! (?:is|has|moves))"#, options: .regularExpression) == nil else { return nil }
        return text
    }

    // MARK: From one point to another

    private static func betweenTwo(_ given: String) -> String? {
        var text = given
        let L = #"((?-i:[A-Z]))"#, point = #"(?:the |a )?(?:fixed )?(?:(?:points?|signals?|posts?|markers?|cones?) )?"#, on = #",? ?(?:\b(?:and|where|given that|such that) )?(?:\bthe )?"#
        // How far apart: said once.
        var P = "", Q = "", far: String?
        for pattern in [on + #"(?:distance )?\b"# + L + L + #" (?:is|=) ?"# + N + #" m\b"#, on + #"distance (?:between|from) "# + L + " (?:and|to) " + L + #" (?:is|=) ?"# + N + #" m\b"#, on + #"(?:points )?\b"# + L + " and " + L + " are (?:a distance )?" + N + #" m apart\b"#] {
            while let m = groups(pattern, text) {
                guard far == nil else { return nil }
                P = m.parts[1]; Q = m.parts[2]; far = m.parts[3]
                text.replaceSubrange(m.all, with: "")
            }
        }
        if far == nil, let m = groups(on + point + #"\b"# + L + #" (?:is|lies) "# + N + #" m (?:from|beyond|away from) "# + point + L + #"\b"#, text) { P = m.parts[3]; Q = m.parts[1]; far = m.parts[2]; text.replaceSubrange(m.all, with: "") }
        // Which comes first: the one it's at with something said before the other.
        if far == nil, let m = groups(#"\bfrom "# + point + L + " to " + point + L + #"\b"#, text) ?? groups(#"\bpass(?:es|ed|ing)? (?:through )?"# + point + L + #"\b[^.]*?\blater,? (?:it |the \w+ )?(?:passes|reaches|is at|arrives at) (?:through )?"# + point + L + #"\b"#, text) { P = m.parts[1]; Q = m.parts[2] }
        guard !P.isEmpty, P != Q else { return nil }
        let first = #"(?-i:\#(P))"#, last = #"(?-i:\#(Q))"#, speed = #"(?:with|at)(?: an?| its)?(?: (?:constant )?(?:speed|velocity))?(?: of)? ?"# + N + " mps", it = #"(?:it |the \w+ )?"#
        let gone = far.map { "travels \($0) m" } ?? "travels"
        var isGoneSaid = false
        // The time between them.
        for pattern in [#",?(?: and)?(?: then)? "# + N + " s later,? " + it + "(?:passes|passed|reaches|is at|arrives at|passes through|is passing) (?:through )?" + point + last + #"\b(?: (with|at)(?: a)? (?:speed|velocity)(?: of)? "# + N + " mps)?",
                        #",?(?: and)? "# + it + "(?:passes|reaches|arrives at) (?:through )?" + point + last + " " + N + #" s later\b()()"#,
                        #",?(?: and)? "# + it + "(?:takes|took) " + N + " s to (?:travel|move|go|get) from " + point + first + " to " + point + last + #"\b()()"#,
                        #",?(?: and)? "# + it + "(?:travels|moves|goes) from " + point + first + " to " + point + last + " in " + N + #" s\b()()"#] {
            guard let m = groups(pattern, text) else { continue }
            guard !isGoneSaid else { return nil }
            isGoneSaid = true
            let end = m.parts.count > 3 && !m.parts[3].isEmpty ? " and has a final speed of \(m.parts[3]) mps" : ""
            text.replaceSubrange(m.all, with: " and \(gone) in \(m.parts[1]) s\(end)")
        }
        // (Nothing's said of the first but that it's there.)
        if isGoneSaid { swap(&text, #"\b(?:passes|starts at|starts from|is at|leaves)(?: through)? "# + point + first + #"\b,?(?= and (?:travels|then))"#, "moves") }
        // How fast at each.
        for (at, name) in [(first, "initial"), (last, "final")] {
            if let m = groups(#"\b(?:pass(?:es|ed|ing)?|leaves|is|reaches|reaching|and)(?: through| at| past)? "# + point + at + #",? "# + speed + #"\b"#, text) { text.replaceSubrange(m.all, with: "has \(name) speed \(m.parts[1]) mps") }
            else if let m = groups(#"(?:\b(?:its|the|her|his) )?(?:speed|velocity)(?: of (?:the \w+|it|(?-i:[A-Z])))? (?:at|when (?:it|the \w+) (?:passes|is at|reaches)|as (?:it|the \w+) (?:passes|reaches)) (?:through )?"# + point + at + #" (?:is|was) "# + N + #" mps\b"#, text) { text.replaceSubrange(m.all, with: "it has \(name) speed \(m.parts[1]) mps") }
            swap(&text, #"\b(?:the |its )?(?:speed|velocity)(?: of (?:the \w+|it|(?-i:[A-Z])))? (?:at|when (?:it|the \w+) (?:passes|is at|reaches|arrives at)|as (?:it|the \w+) (?:passes|reaches)|with which (?:it|the \w+) (?:passes|reaches|leaves)) (?:through )?"# + point + at + #"\b"#, "the \(name) speed")
        }
        swap(&text, #"\btime (?:taken|it takes)?(?: (?:for|by) (?:it|the \w+))? ?(?:to (?:travel|move|go|get) )?(?:from|between) "# + point + first + " (?:to|and) " + point + last + #"\b"#, "time taken")
        if !isGoneSaid, let far { swap(&text, #"\b(?:travels|moves|goes) from "# + point + first + " to " + point + last + #"\b"#, "travels \(far) m"); isGoneSaid = text.contains("travels \(far) m")
            if !isGoneSaid, let m = groups(#"\bhas (?:initial|final) speed \d[^ ]* mps"#, text) { text.replaceSubrange(m.all, with: m.parts[0] + ", travels \(far) m"); isGoneSaid = true } }
        guard text != given, isGoneSaid || far == nil else { return nil }
        if far == nil { swap(&text, #"\b(?:the )?(?:distance )(?:(?:between|from) "# + point + first + " (?:and|to) " + point + last + "|" + first + last + #")\b|\b(?:the )?length of "# + first + last + #"\b"#, "the distance travelled") }
        // Two letters for the points it goes between, with nothing more to say.
        swap(&text, #"\b(?:the )?points? "# + first + "(?: and " + last + #")?(?= on\b)"#, "points")
        swap(&text, #"\b(?:on a [a-z ]{0,30}road|along a [a-z ]{0,40}(?:road|track|line))\b(?= ?\.)"#, "")
        guard text.range(of: #"\b(?:\#(P)|\#(Q)|\#(P)\#(Q))\b(?! (?:car|train|particle|lorry|cyclist|bus|van|truck|motorcyclist|runner|stone|ball|motorbike|tram)\b)"#, options: .regularExpression) == nil else { return nil }
        return text
    }
}
