import Foundation

/// Motion in a straight line with constant acceleration, told in words: a car that brakes, a journey in stages, a ball thrown up.
/// Three of u, v, a, s and t are said, however they're worded, and one of the others is asked for.
/// Every number has to be one of them, and anything that would change the motion (a second
/// car, a slope, a bounce, the last second of it) means no answer rather than one to a simpler question.
enum StraightLine {
    static func problem(_ input: String) -> Problem? {
        let lower = input.lowercased()
        guard ["accelerat", "decelerat", "retard", "brak", "dropped", "thrown", "projected", "from rest", "to rest", "falls", "falling", "slow", "speeds up", "speeding up", "gravity", "vertically", "released"].contains(where: { lower.contains($0) }),
              lower.contains(where: \.isNumber) else { return nil }
        let question = PaperText(input)
        guard !question.has(PaperText.argued), question.has(#"\d ?(?:mpss|mps|kmph|m|s)\b"#) else { return nil }
        if let found = vertical(question, input) ?? alongALine(question, input) ?? plainly(input).flatMap({ alongALine(PaperText($0), input) }) { return found }
        // Told by the letters of the points on the way.
        guard let plain = PointWords.plainly(input) else { return nil }
        let told = PaperText(plain)
        guard var problem = vertical(told, plain) ?? alongALine(told, plain) else { return nil }
        problem.text = input
        return problem
    }

    /// The same said the usual way: "speeds up" for accelerates, "is slowing down" for decelerates, "while travelling 30 m" for over 30 m.
    private static func plainly(_ input: String) -> String? {
        // (On one line, but for the marks on a line of their own.)
        var text = input.replacingOccurrences(of: #"[ \t]*\n[ \t]*(?!\(\d)"#, with: " ", options: .regularExpression)
        // "Passes O with speed 3 m/s and 6 s later has speed 15 m/s… its distance from O": one point, and that's where it starts.
        if text.range(of: #"\bdecelerat|\bretard|\bslow|\bbrak|\breturns?\b"#, options: [.regularExpression, .caseInsensitive]) == nil, let m = text.range(of: #"\bpasses (?:through )?(?:a |the )?(?:fixed )?(?:point )?[A-Z]\b,? (?=(?:with|at) )"#, options: .regularExpression), let point = text[m].last(where: \.isUppercase),
           text.range(of: #"\b(?:point |passes (?:through )?|reaches |to |at )(?!\#(point)\b)[A-Z]\b(?! (?:car|train|particle))"#, options: .regularExpression) == nil {
            text = text.replacingOccurrences(of: #"\bdistance (?:of [^.?]{1,20} )?from (?:the point )?\#(point)(?: (?:at (?:this|that) (?:time|instant|moment)|then))?(?=[ .?]*$)"#, with: "distance travelled", options: .regularExpression)
            text.replaceSubrange(text.range(of: String(text[m])) ?? m, with: "starts ")
            text = text.replacingOccurrences(of: #",?(?: and|\.)? (\d+(?:\.\d+)?) ?(?:s|seconds) later,? (?:it )?(?:has|is moving with|is travelling at|is moving at)(?: a)?(?: speed| velocity)?(?: of)? (\d+(?:\.\d+)? ?m)"#, with: " and accelerates uniformly for $1 s to $2", options: [.regularExpression, .caseInsensitive])
            text = text.replacingOccurrences(of: #"\b(?:Its|The) acceleration is (?:constant|uniform)\.|(?<=\w) (?:in a straight line )?with (?:constant|uniform) acceleration(?=\.)"#, with: "", options: .regularExpression)
        }
        for (said, usual) in [(#"(?:,? (?:and|when|and then))? (?:the driver|he|she|the \w+) (?:applies|puts on|uses) (?:the |his |her )?brakes ?(?:\.|,? and) (?:it|the \w+) (?=(?:then )?(?:decelerat|slow))|(?:,? (?:and|when|and then))? the brakes are (?:applied|put on) ?(?:\.|,? and) (?:it|the \w+) (?=(?:then )?(?:decelerat|slow))"#, " and "),
                              (#"\b(?:is |was )?(?:speeds|speeding) up\b|\b(?:is )?(?:gains|gaining) speed\b"#, "accelerates"), (#"\b(?:is |was )?(?:slows|slowing)(?: down)?\b|\bretards\b|\b(?:is )?(?:loses|losing) speed\b"#, "decelerates"),
                              (#"\b(?:is|was) (accelerat|decelerat)ing\b"#, "$1es"), (#"\bwhile (?:it )?(?:travell?ing|travels|covering|covers) (?=\d)"#, "over "), (#"\bat a (?:constant|uniform|steady) (?=\d)"#, "at "),
                              (#"\bspeed at the end of (?:this|that|the) (?:time|period|motion)\b"#, "final speed"), (#"\bhow fast is (?:it|he|she|the \w+) (?:then )?(?:moving|going|travell?ing)(?: then)?(?=[?.]|$)"#, "what is its final speed"),
                              (#"\bis (?:moving|travelling) at (\d+(?:\.\d+)? ?m[^.]{0,8})\. (?:It|He|She) (?=accelerat|decelerat)"#, "travelling at $1 "), (#"\bhas (?:an )?initial (?:speed|velocity) (?:of )?(\d+(?:\.\d+)? ?m[^.,]{0,8}?),? and (?=accelerat|decelerat)"#, "travelling at $1 ")] {
            text = text.replacingOccurrences(of: said, with: usual, options: [.regularExpression, .caseInsensitive])
        }
        return text == input ? nil : text
    }

    /// A question about motion with an acceleration or gravity in it, whoever answers it: with something in it that wasn't
    /// accounted for (a bounce, a second car), an equation for the plainest case would give a wrong answer.
    static func isItsKind(_ input: String) -> Bool {
        let question = PaperText(input)
        return question.has(#"\b(?:accelerat|decelerat|retardation)|\bbrak(?:es|ing)\b|\b(?:thrown|projected|dropped|falls) (?:\w+ ){0,3}?(?:vertically|upwards?|downwards?|horizontally|from)\b"#)
            && question.has(#"\d ?(?:mpss|mps|kmph)\b"#) && question.has(PaperText.asking) && !question.has(#"\b(?:force|mass|kg|graph|reaction time|(?:stopping|thinking|braking) distance)\b"#)
    }

    // MARK: The five amounts

    /// What's known about one stage of the motion.
    struct Stage {
        var u: Expr?, v: Expr?, a: Expr?, s: Expr?, t: Expr?

        var known: Int { [u, v, a, s, t].filter { $0 != nil }.count }

        subscript(_ letter: String) -> Expr? {
            get { switch letter { case "u": u; case "v": v; case "a": a; case "s": s; default: t } }
            set { switch letter { case "u": u = newValue; case "v": v = newValue; case "a": a = newValue; case "s": s = newValue; default: t = newValue } }
        }

        /// Keeps an amount, unless something different was already said for it.
        mutating func set(_ letter: String, _ value: Expr) -> Bool {
            guard self[letter] == nil || self[letter] == value else { return false }
            self[letter] = value
            return true
        }

        /// Any one of the five from three others, with the equation that has just those four in it. `firstTime`: of two times, the earlier.
        func finding(_ wanted: String) -> (value: Expr, steps: [Step])? {
            func has(_ letters: String) -> Bool { letters.allSatisfy { self[String($0)] != nil } }
            func n(_ value: Expr?) -> Expr { Paper.shown(value ?? .zero) }
            let U = u ?? .zero, V = v ?? .zero, A = a ?? .zero, S = s ?? .zero, T = t ?? .zero
            let letter = Expr.symbol(wanted)
            /// The equation, the numbers in it, and what comes out.
            func by(_ name: String, _ line: MathLine, _ value: Expr) -> (Expr, [Step])? {
                let value = Paper.worked(value)
                guard Paper.size(value).isFinite else { return nil }
                let result = Engine.presentNumber(value, decimals: true).0
                let missing = ["u", "v", "a", "s", "t"].first { !name.contains($0) } ?? ""
                return (value, [Step("Use \(name)", missing.isEmpty ? "" : "It's the one without \(missing).", [line, MathLine(letter, result, relation: value.number == nil ? "≈" : "=")])
                    // (The 2 in the equation's name would be the answer.)
                    .hinted(abs(Paper.size(value)) == 2 && name.contains("²") && !missing.isEmpty ? "Use the equation without \(missing)" : nil, abs(Paper.size(value)) == 2 && name.contains("²") && !missing.isEmpty ? "It joins the three you know to \(wanted)." : nil)])
            }
            switch wanted {
            case "v":
                if has("uat") { return by("v = u + at", MathLine(letter, .add([n(u), .multiply([n(a), n(t)])])), U + A * T) }
                if has("ust") { return by("s = ½(u + v)t", MathLine(n(s), .multiply([.half, .add([n(u), letter]), n(t)])), .two * S / T - U) }
                if has("uas") { return by("v² = u² + 2as", MathLine(.power(letter, .two), .add([.power(n(u), .two), .multiply([.two, n(a), n(s)])])), (U * U + .two * A * S).squareRoot()) }
                if has("ast") { return by("s = vt − ½at²", MathLine(n(s), .add([.multiply([n(t), letter]), .multiply([.minusOne, .multiply([.half, n(a), .power(n(t), .two)])])])), (S + .half * A * T * T) / T) }
            case "u":
                if has("vat") { return by("v = u + at", MathLine(n(v), .add([letter, .multiply([n(a), n(t)])])), V - A * T) }
                if has("vst") { return by("s = ½(u + v)t", MathLine(n(s), .multiply([.half, .add([letter, n(v)]), n(t)])), .two * S / T - V) }
                if has("vas") { return by("v² = u² + 2as", MathLine(.power(n(v), .two), .add([.power(letter, .two), .multiply([.two, n(a), n(s)])])), (V * V - .two * A * S).squareRoot()) }
                if has("ast") { return by("s = ut + ½at²", MathLine(n(s), .add([.multiply([n(t), letter]), .multiply([.half, n(a), .power(n(t), .two)])])), (S - .half * A * T * T) / T) }
            case "a":
                if has("uvt") { return by("v = u + at", MathLine(n(v), .add([n(u), .multiply([n(t), letter])])), (V - U) / T) }
                if has("uvs") { return by("v² = u² + 2as", MathLine(.power(n(v), .two), .add([.power(n(u), .two), .multiply([.two, n(s), letter])])), (V * V - U * U) / (.two * S)) }
                if has("ust") { return by("s = ut + ½at²", MathLine(n(s), .add([.multiply([n(u), n(t)]), .multiply([.half, .power(n(t), .two), letter])])), .two * (S - U * T) / (T * T)) }
                if has("vst") { return by("s = vt − ½at²", MathLine(n(s), .add([.multiply([n(v), n(t)]), .multiply([.minusOne, .multiply([.half, .power(n(t), .two), letter])])])), .two * (V * T - S) / (T * T)) }
            case "s":
                if has("uvt") { return by("s = ½(u + v)t", MathLine(letter, .multiply([.half, .add([n(u), n(v)]), n(t)])), .half * (U + V) * T) }
                if has("uvas".replacingOccurrences(of: "s", with: "")) { return by("v² = u² + 2as", MathLine(.power(n(v), .two), .add([.power(n(u), .two), .multiply([.two, n(a), letter])])), (V * V - U * U) / (.two * A)) }
                if has("uat") { return by("s = ut + ½at²", MathLine(letter, .add([.multiply([n(u), n(t)]), .multiply([.half, n(a), .power(n(t), .two)])])), U * T + .half * A * T * T) }
                if has("vat") { return by("s = vt − ½at²", MathLine(letter, .add([.multiply([n(v), n(t)]), .multiply([.minusOne, .multiply([.half, n(a), .power(n(t), .two)])])])), V * T - .half * A * T * T) }
            default:
                if has("uva") { return by("v = u + at", MathLine(n(v), .add([n(u), .multiply([n(a), letter])])), (V - U) / A) }
                if has("uvs") { return by("s = ½(u + v)t", MathLine(n(s), .multiply([.half, .add([n(u), n(v)]), letter])), .two * S / (U + V)) }
                // (By way of the speed it starts with, which is the forward one: it speeds up or slows down along the way.)
                if has("vas"), Paper.size(V) >= 0, Paper.size(S) > 0, Paper.size(A) != 0, let first = finding("u"), Paper.size(first.value) >= 0 {
                    var whole = self
                    whole.u = first.value; whole.s = nil
                    return whole.finding("t").flatMap { Paper.size($0.value) > 0 ? ($0.value, first.steps + $0.steps) : nil }
                }
                if has("uas") {
                    let line = MathLine(n(s), .add([.multiply([n(u), letter]), .multiply([.half, n(a), .power(letter, .two)])]))
                    if Paper.size(A) == 0 { return by("s = ut", MathLine(n(s), .multiply([n(u), letter])), S / U) }
                    let root = (U * U + .two * A * S).squareRoot(), up = Paper.worked((root - U) / A), down = Paper.worked((-root - U) / A)
                    let times = [up, down].filter { Paper.size($0) > 1e-12 }.sorted { Paper.size($0) < Paper.size($1) }
                    guard let first = times.first else { return nil }
                    let result = Engine.presentNumber(first, decimals: true).0
                    let why = Paper.size(U) == 0 ? "" : (times.count == 2 ? "This is a quadratic in t. The first of its two answers is when it gets there; the second is when it comes back." : "This is a quadratic in t. The time has to be positive.")
                    return (first, [Step("Use s = ut + ½at²", "It's the one without v." + (why.isEmpty ? "" : " " + why), [line, MathLine(letter, result)])])
                }
            }
            return nil
        }

        /// The five, as they're set down before starting.
        func written(_ wanted: String = "") -> Step {
            let lines = ["s", "u", "v", "a", "t"].compactMap { letter in self[letter].map { MathLine(.symbol(letter), Paper.shown($0)) } }
            let isOneLeft = lines.count == 3 && ["s", "u", "v", "a", "t"].contains(wanted) && self[wanted] == nil
            return Step("Write down what's known", wanted.isEmpty ? "" : isOneLeft ? "You want \(wanted). One of s, u, v, a and t is neither told nor wanted, so pick the equation without it." : "\(wanted) is wanted.", lines)
        }
    }

    // MARK: Reading a stage

    private static let N = PaperText.number
    private static let speedOf = #"(?:a )?(?:constant |steady |uniform |maximum |final |top |new )?(?:speed|velocity) (?:of |is |= ?|was )?"#

    private static let slowing = #"\b(?:decelerat\w*|retard\w*|slow(?:s|ed|ing)|brak(?:es|ed|ing)|los(?:es|ing) speed)\b"#

    /// Reads what's said about one stage out of the text. False where two things said don't agree.
    static func read(_ text: inout PaperText, _ stage: inout Stage) -> Bool {
        func value(_ written: String) -> Expr? { PaperText.value(written) }
        var agrees = true
        func set(_ letter: String, _ written: String, minus: Bool = false) {
            guard let amount = value(written) else { agrees = false; return }
            if !stage.set(letter, minus ? Paper.worked(-amount) : amount) { agrees = false }
        }
        // "After 20 s it has a speed of 11 mps", "5 s later its speed is 11 mps"
        if let m = text.take(#"\b(?:after|when t ?=) ?\#(N) s,? (?:the \w+|it|its|his|her|she|he)(?: \w+){0,3}? (?:speed|velocity) (?:of |is |= ?|was )\#(N) mps\b"#)
            ?? text.take(#"\b\#(N) s later,? (?:the \w+|it|its|his|her|she|he)(?: \w+){0,3}? (?:speed|velocity) (?:of |is |= ?|was |has (?:increased|decreased|risen|fallen|dropped) to )\#(N) mps\b"#) { set("t", m[1]); set("v", m[2]) }
        // "passes A with speed 6 mps and B with speed 14 mps"
        if let m = text.take(#"\b(?:pass(?:es|ed|ing)?|leaves|through|at) (?:through )?(?:the )?(?:points? )?(?-i:[A-Z]),? (?:with|at)(?: a)? (?:speed|velocity)?(?: of)? ?\#(N) mps(?: and| ?,)(?: then)?(?: it)?(?: \w+)?(?: through| at)?(?: the)?(?: point)? (?-i:[A-Z]),? (?:with|at)(?: a)? (?:speed|velocity)?(?: of)? ?\#(N) mps\b"#) { set("u", m[1]); set("v", m[2]) }
        // "passes a point A at 10 mps and a point B, 100 m further on, at 20 mps"
        if let m = text.take(#"\bpass(?:es|ed|ing)? (?:through )?(?:a |the )?(?:points? )?(?-i:[A-Z]),? (?:with|at)(?: a)?(?: speed| velocity)?(?: of)? ?\#(N) mps,? and(?: then)?(?: passes)?(?: through)?(?: a| the)?(?: point)? (?-i:[A-Z])(?:,? (?:which is )?\#(N) m (?:further on|away|further along|beyond (?-i:[A-Z])|from (?-i:[A-Z])))?,? (?:with|at)(?: a)?(?: speed| velocity)?(?: of)? ?\#(N) mps\b"#) { set("u", m[1]); set("v", m[3]); if !m[2].isEmpty { set("s", m[2]) } }
        // "Its speed at A is 4 mps and at B is 16 mps"
        if let m = text.take(#"\b(?:its |the )?(?:speed|velocity) (?:at|when it passes) (?:the )?(?:point )?(?-i:[A-Z]) (?:is|was) \#(N) mps,? and(?: (?:its |the )?(?:speed|velocity))? at (?:the )?(?:point )?(?-i:[A-Z])(?: (?:is|was|it is))? \#(N) mps\b"#) { set("u", m[1]); set("v", m[2]) }
        // "from 10 mps to 25 mps", "from rest to 20 mps"
        if let m = text.take(#"\bfrom (?:\#(speedOf))?\#(N)(?: mps)? to (?:\#(speedOf))?\#(N) mps\b"#) { set("u", m[1]); set("v", m[2]) }
        if let m = text.take(#"\bfrom (?:\#(speedOf))?\#(N) mps to rest\b"#) { set("u", m[1]); set("v", "0") }
        if let m = text.take(#"\bfrom (?:a |an )?(?:\#(speedOf))?\#(N) mps\b"#) { set("u", m[1]) }
        // The acceleration, a minus where it's slowing down.
        for m in text.takeAll(#"\b(accelerat\w+|decelerat\w+|retard\w+|slow\w* down|brak\w+)(?: (?:uniformly|constantly|steadily))?( from rest)?(?: at (?:a point |the point |station )?(?-i:[A-Z])\b)?(?: in a straight line)?,?(?: along \w+(?: straight)? \w+)? (?:at|with|of|by|is|=)(?: an?)?(?: constant| uniform| steady)?(?: rate| acceleration| deceleration| retardation)?(?: of)?(?: magnitude)? ?\#(N) mpss\b"#) {
            set("a", m[3], minus: !m[1].lowercased().hasPrefix("acc"))
            if !m[2].isEmpty { set("u", "0") }
        }
        for m in text.takeAll(#"\b(acceleration|deceleration|retardation) (?:\w+ ){0,3}?(?:of |is |= ?|was |, )?(?:magnitude )?\#(N) mpss\b"#) { set("a", m[2], minus: !m[1].lowercased().hasPrefix("acc")) }
        // ("Decelerates from 20 mps at 2 mpss": the word for which way it goes is further back.)
        if let m = text.take(#"\b(?:accelerat\w+ )?at (?:a )?(?:constant |uniform |steady )*(?:rate )?(?:of )?\#(N) mpss\b"#) {
            let slows = text.has(Self.slowing), speeds = text.has(#"\baccelerat(?:es|ed|ing)\b|\b(?:speeds?|speeding|picks?|picking) up\b|\b(?:gains?|gaining|gathers?) speed\b"#)
            // (Both said of one stage: which it goes with isn't plain.)
            if slows, speeds, !m[0].lowercased().contains("accelerat") { agrees = false }
            set("a", m[1], minus: slows && !m[0].lowercased().hasPrefix("accelerat"))
        }
        // The end of the stage.
        if text.take(#"\b(?:before |and |until |when |then )?(?:it |she |he |they |the \w+ )?(?:com(?:es|ing) to (?:rest|a (?:complete )?(?:stop|halt|standstill))|(?:is |are |being )?brought to (?:rest|a (?:complete )?(?:stop|halt|standstill))|to (?:rest|a (?:complete )?(?:stop|halt|standstill))|stops|stopping|to stop|is at rest again)\b"#) != nil { set("v", "0") }
        for m in text.takeAll(#"\b(?:final|end) (?:speed|velocity) (?:of |is |= ?|was )?\#(N) mps\b"#) { set("v", m[1]) }
        for m in text.takeAll(#"\b(?:reach(?:es|ing|ed)|attain(?:s|ing|ed)|until (?:it (?:reaches|is (?:travelling|moving) at)|(?:its|the|his|her)(?: \w+)?|he reaches|she reaches)|(?:increases?|decreases?|reduces?|increasing|reducing|rising|falling|falls|rises)(?: its| his| her)?(?: speed| velocity)?(?: uniformly)? to|to)(?: a)? (?:\#(speedOf))?(?:is )?\#(N) mps\b"#) { set("v", m[1]) }
        // The start of it.
        if text.take(#"\b(?:which |that )?(?:is |was )?(?:initially |starts |starting |started |begins |moves off |sets off |released |moving |moves )?(?:from |at |stationary|is )(?:rest)?\b(?<=rest|stationary)(?: at (?:a point |the point )?(?-i:[A-Z])\b)?"#) != nil { set("u", "0") }
        for m in text.takeAll(#"\b(?:initial|starting) (?:speed|velocity) (?:of |is |= ?|was |, )?\#(N) mps\b"#) { set("u", m[1]) }
        if let m = text.take(#"\b(?:is |was )?(?:initially )?(?:travell?ing|moving|driving|cycling|running|going|driven|riding|flying|travels|moves|is|sliding|rolling)(?: \w+){0,7}? (?:at|with)(?: a)? (?:\#(speedOf))?\#(N) mps\b"#) { set("u", m[1]) }
        if stage.u == nil || stage.v == nil, let m = text.take(#"\b(?:with|at|has|of|its|whose)(?: an?)? (?:\#(speedOf))?\#(N) mps\b"#) { set(stage.u == nil ? "u" : "v", m[1]) }
        // The time and the distance.
        for m in text.takeAll(#"\b(?:for|in|over|takes?|taking|took|during|lasting|after|of|is|within|t ?=|(?:for|in|during) (?:the |a |these )?(?:first |next |time |period |further )?(?:of )?)(?: a)?(?: total)?(?: time)?(?: of)? ?\#(N) s\b(?: later)?"#) { set("t", m[1]) }
        for m in text.takeAll(#"\b(?:travels|covers|moves|goes|travell?ing|covering|moving|travelled|covered|moved|over|in|for|after|through|of|is|to travel|to cover|has travelled|has moved|within|s ?=)(?: a)?(?: further| total)?(?: straight)?(?: distance)?(?: of)? ?\#(N) m\b(?: apart)?"#) { set("s", m[1]) }
        for m in text.takeAll(#"(?-i:\b[A-Z]{2}) (?:is|=) ?\#(N) m\b|(?-i:\b[A-Z]) and (?-i:[A-Z])(?: \w+){0,3}? \#(N) m apart\b|(?-i:\b[A-Z]) (?:is|and is) \#(N) m from (?-i:[A-Z])\b|\b(?:runway|track|road|hill|slope|ramp|corridor|tunnel)(?: \w+){0,2}? \#(N) m long\b"#) { set("s", m[1...].first { !$0.isEmpty } ?? "") }
        return agrees
    }

    /// What changes the motion, or asks for something else.
    private static let traps = #"\b(?:half|halfway|mid-?point|twice|double|triple|times as|another|second (?:car|particle|stone|ball|train|cyclist|stage|part|half)|other|two (?:cars|particles|balls|stones|trains|cyclists|runners|vehicles)|both|overtak\w*|catch\w*|meets?|collid\w*|each|remaining|rest of|last|final (?:second|\d)|average|mean|resist\w*|bounc\w*|rebound\w*|rough|friction\w*|string|forces?|mass|kg|tension|graph|show|variable|not|never|same|later|before|delay|react\w*|thinking|respectively|percentage|per ?cent|ratio|third|quarter|fifth|slip\w*|minimum|least|range|angle|horizontally|momentum|energy|work done|power|differ\w*|constant speed|constant velocity|steady speed|then|velocity is given|displacement is given|upwards?|downwards?|up|down)\b|=|°"#

    /// Speeds in km/h written in m/s, with the step that says so.
    static func inMetres(_ text: inout PaperText) -> Step? {
        guard let regex = Patterns.expression(pattern: #"(?<![\w.])(\d+(?:\.\d+)?) ?kmph\b"#) else { return nil }
        var lines: [MathLine] = []
        for match in regex.matches(in: text.rest, range: NSRange(text.rest.startIndex..., in: text.rest)).reversed() {
            guard let whole = Range(match.range, in: text.rest), let amount = Range(match.range(at: 1), in: text.rest), let speed = Rational.parse(String(text.rest[amount])),
                  let changed = speed * Rational.make(5, 18)! else { return nil }
            lines.insert(MathLine(.multiply([.symbol(String(text.rest[amount]) + " × 1000"), .power(.integer(3600), .minusOne)]), Paper.shown(.number(.exact(changed))), suffix: "m/s"), at: 0)
            text.rest.replaceSubrange(whole, with: PaperText.written(changed) + " mps")
        }
        return lines.isEmpty ? nil : Step("Change km/h to m/s", "Multiply by 1000 for metres, and divide by 3600 for seconds.", lines)
    }

    // MARK: Along a line

    private static func alongALine(_ question: PaperText, _ input: String) -> Problem? {
        guard question.has(#"\b(?:uniform\w*|constant(?:ly)?|steady|steadily)\b|\b(?:acceleration|deceleration|retardation) (?:of )?\d|\b(?:accelerat|decelerat)\w+ (?:\w+ ){0,2}?(?:at|with|from|to|of|in|for|over|until|through)\b|\bbrak\w+|\bslows"#),
              !question.has(#"\bgravity\b|\bvertical|\bprojected\b|\bthrown\b|\bdropped\b|\bfalls\b|\bvariable (?:acceleration|force)\b|\bforces?\b|\bmass\b|\bkg\b"#) || question.has(#"\bconstant acceleration of \d[^.]*\b(?:up|down)wards\b"#) else { return nil }
        var text = question
        text.rest = text.rest.replacingOccurrences(of: #"\b(?:modelled as|(?:along|in|on) a (?:long )?(?:straight|horizontal)[^.,]{0,20}?(?:road|track|line|path|runway|railway line|railway|rail|motorway|section of track))\b"#, with: " ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "  ", with: " ")
        // "Accelerates at 0.5 mpss to B, 28 m away": that's how far it goes, and "at B" is at the end.
        if let place = text.rest.matches(#"(?<=\bto (?:a )?(?:point )?)[A-Z](?=,? (?:which is )?\d+(?:\.\d+)? m (?:away|further on|further along)\b)"#).first {
            text.rest = text.rest.replacingOccurrences(of: #"\bto (?:a )?(?:point )?\#(place),? (?:which is )?(\d+(?:\.\d+)?) m (?:away|further on|further along)\b(?: from [A-Z]\b)?"#, with: "over a distance of $1 m", options: .regularExpression)
                .replacingOccurrences(of: #"\bspeed (?:(?:of the \w+ )?(?:at|as it (?:passes|reaches)|when it (?:passes|reaches|gets to))) \#(place)\b"#, with: "final speed", options: .regularExpression)
                .replacingOccurrences(of: #"\btime (?:taken )?(?:(?:to (?:travel|go|get|move)|it takes to (?:travel|go|get)) )?(?:from [A-Z] )?to (?:reach )?\#(place)\b"#, with: "time taken", options: .regularExpression)
        }
        // Speeds in km/h go with metres and seconds as m/s.
        var lead: [Step] = []
        let inHours = text.has(#"\d ?kmph\b"#)
        if inHours {
            guard let step = inMetres(&text) else { return nil }
            lead = [step]
        }
        // Of a journey in stages: what's said of the whole of it, and which of its amounts only has a letter.
        // ("Slows to rest" is slowing down, and "for a time" says nothing.)
        text.rest = text.rest.replacingOccurrences(of: #"\bslows(?: down)?(?= (?:uniformly |steadily )?to (?:rest|a (?:stop|halt)))"#, with: "decelerates", options: [.regularExpression, .caseInsensitive]).replacingOccurrences(of: #"\bfor (?:a|some) (?:time|while|period)\b(?! of)"#, with: "", options: [.regularExpression, .caseInsensitive])
            // "Decelerates to rest at 1 mpss": the 1 goes with the slowing down.
            .replacingOccurrences(of: #"\bdecelerates (?:uniformly |steadily )?(to (?:rest|a (?:stop|halt))) ((?:at|with) (?:a )?(?:constant |uniform |steady )*(?:rate |deceleration |retardation )?(?:of )?\#(N) mpss)\b"#, with: "decelerates $2 $1", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\bbrak(?:es|ing) (?=(?:uniformly )?to rest\b)"#, with: "decelerating ", options: [.regularExpression, .caseInsensitive])
        var journey = text
        let whole = Whole(&journey)
        if let ask = Ask(&journey) {
            let stages = split(journey.rest)
            guard stages.count <= 4 else { return nil }
            if stages.count > 1 {
                // (Something else about all of it: not to be taken for one stage's.)
                guard whole.isSound, !journey.isLeft(#"\b(?:total|whole|entire|overall|altogether|apart|journey (?:takes|lasts|is))\b"#) else { return nil }
                return inStages(stages, ask, question, lead, input, whole)
            }
        }
        // What's asked is taken off the end: its own words may hold one of the amounts ("after 5 s").
        guard let ask = Ask(&text), split(text.rest).count == 1 else { return nil }
        var stage = Stage(), ending = ask.rest
        // Which way each is, where both are said: a velocity up and an acceleration down have opposite signs.
        var isOpposed = false
        let up = #"\b(?:vertically )?upwards?\b|\bup (?:a|the) (?:\w+ )?(?:slope|hill|plane|incline|ramp)\b"#, down = #"\b(?:acting )?(?:vertically )?downwards?\b|\bdown (?:a|the) (?:\w+ )?(?:slope|hill|plane|incline|ramp)\b"#
        text.rest = text.rest.replacingOccurrences(of: #"\bslow(s|ing|ed)? down\b"#, with: "decelerates", options: [.regularExpression, .caseInsensitive])
        let ups = text.rest.range(of: up, options: [.regularExpression, .caseInsensitive]), downs = text.rest.range(of: down, options: [.regularExpression, .caseInsensitive])
        if let ups, let downs {
            // (The motion up said first, and the acceleration down after.)
            guard ups.lowerBound < downs.lowerBound, question.has(#"\bacceleration\b[^.]*\b(?:down|downwards)\b"#), !question.has(#"\bdecelerat"#) else { return nil }
            isOpposed = true
        } else if ups != nil || downs != nil {
            guard !question.has(#"\bdecelerat|\bretard"#) else { return nil }
        }
        text.drop(up); text.drop(down)
        guard read(&text, &stage), read(&ending, &stage) else { return nil }
        guard ask.isAccounted(ending) else { return nil }
        if isOpposed { guard let a = stage.a else { return nil }; stage.a = Paper.worked(-a) }
        text.drop(#"\b(?:constant|uniform) (?:acceleration|deceleration)\b"#)
        guard !text.hasNumbersLeft, !text.isLeft(traps) else { return nil }
        return single(stage, ask, question, lead, input, isUpAndDown: isOpposed)
    }

    /// One stage, three amounts known, one wanted.
    private static func single(_ given: Stage, _ ask: Ask, _ question: PaperText, _ lead: [Step], _ input: String, isUpAndDown: Bool = false) -> Problem? {
        var stage = given
        let decimals = question.has(#"\d\.\d"#), slowing = stage.a.map { Paper.size($0) < 0 } ?? false
        if ask.second != nil { return inOneSecond(given, ask, decimals: decimals, slowing: slowing, lead, input) }
        guard stage.known == 3 else { return nil }
        // (An average speed isn't the speed at the end.)
        if ask.wanted.contains(where: { $0.isAverage && $0.letter != "a" }) { return average(given, ask, decimals: decimals, lead, input) }
        // A time, a distance: more than nothing. Speeds are said without a sign.
        for letter in ["t", "s"] { if let value = stage[letter], Paper.size(value) <= 0 { return nil } }
        var steps = lead, answers: [(String, Expr, String)] = []
        for (index, wanted) in ask.wanted.enumerated() {
            if ask.wanted.count > 1, stage[wanted.letter] != nil { return nil }
            guard stage[wanted.letter] == nil else { return nil }
            // ("Its greatest speed" while it slows down is the one it starts with.)
            if wanted.letter == "v", slowing, question.has(#"\b(?:maximum|greatest|highest|top) speed\b"#) { return nil }
            if index == 0 { steps.append(stage.written(ask.wanted.map(\.letter).joined(separator: " and "))) }
            guard let found = stage.finding(wanted.letter), Paper.size(found.value).isFinite else { return nil }
            var value = found.value, more = found.steps
            let size = Paper.size(value)
            switch wanted.letter {
            case "t": guard size > 0 else { return nil }
            case "u": guard size >= 0 else { return nil }
            case "s", "v":
                // Slowing down for longer than it takes to stop: it turns round and comes back.
                let turning = stage.u.flatMap { u in stage.a.map { Paper.worked(-u / $0) } }
                if slowing, let turning, let t = stage.t, Paper.size(turning) > 0, Paper.size(turning) < Paper.size(t) - 1e-12 {
                    // (A car, a train or a runner stops there.)
                    guard question.has(#"\b(?:particle|ball|stone|object|body|point|bead|puck|block|marble|parcel|(?-i:P|Q))\b"#), !question.has(#"\bbrak\w+"#), let u = stage.u, let a = stage.a else { return nil }
                    if wanted.isFromStart {
                        more.append(Step("The distance is its size", size < 0 ? "It has turned round and gone back past where it started, so s is negative." : "It has turned round and come some of the way back, and s says where it is now.", [MathLine(Paper.shown(size < 0 ? Paper.worked(-value) : value))]))
                        if size < 0 { value = Paper.worked(-value) }
                    } else if wanted.letter == "s", !wanted.isDisplacement {
                        let there = Paper.worked(u * turning * .half), back = Paper.worked(.half * a * (t - turning) * (t - turning))
                        value = Paper.worked(there - back)
                        func n(_ e: Expr) -> Expr { Paper.shown(e) }
                        more = [Step("When does it stop?", "Use v = u + at with v = 0. It turns round then, before the \(Paper.text(t)) seconds are up.", [MathLine(.zero, .add([n(u), .multiply([n(a), .symbol("t")])])), MathLine(.symbol("t"), n(turning))]),
                                Step("How far until then", "Use s = ½(u + v)t.", [MathLine(.symbol("s"), .multiply([.half, .add([n(u), .zero]), n(turning)]), n(there))]),
                                Step("How far back in the time that's left", "It starts from rest now, for \(Paper.text(Paper.worked(t - turning))) seconds.", [MathLine(.symbol("s"), .multiply([.half, n(Paper.worked(-a)), .power(n(Paper.worked(t - turning)), .two)]), n(Paper.worked(-back)))]),
                                Step("Add the two distances", "The whole distance counts both ways.", [MathLine(.add([n(there), n(Paper.worked(-back))]), n(value))])]
                    } else if wanted.letter == "v", wanted.isSpeed {
                        value = Paper.worked(-value)
                        more.append(Step("The speed is its size", "The minus sign says it's moving back the other way.", [MathLine(Paper.shown(value))]))
                    }
                } else if size < 0 { return nil }
            default: break
            }
            stage[wanted.letter] = found.value
            if wanted.isDeceleration {
                guard Paper.size(value) < 0 else { return nil }
                value = Paper.worked(-value)
                more.append(Step("Write it as a deceleration", "a is negative because it's slowing down, so the deceleration is its size.", [MathLine(Paper.shown(value))]))
            }
            // (Within the nth second: what it had covered by the end of it, less by the start.)
            steps += more
            answers.append((wanted.name, value, wanted.unit))
        }
        return finish(answers, decimals: decimals, inHours: ask.inHours, steps, input)
    }

    /// The average speed of one stretch: with a constant acceleration it's half-way between the speeds at its two ends.
    private static func average(_ given: Stage, _ ask: Ask, decimals: Bool, _ lead: [Step], _ input: String) -> Problem? {
        guard ask.wanted.count == 1, let wanted = ask.wanted.first, wanted.letter == "v", ["t", "s"].allSatisfy({ letter in given[letter].map { Paper.size($0) > 0 } ?? true }) else { return nil }
        var stage = given, steps = lead, isWritten = false
        for letter in ["u", "v"] where stage[letter] == nil {
            if !isWritten { steps.append(stage.written(letter)); isWritten = true }
            guard let found = stage.finding(letter), Paper.size(found.value).isFinite else { return nil }
            steps += found.steps
            stage[letter] = found.value
        }
        // (One that turns round goes further than it ends up, so half-way won't do.)
        guard let u = stage.u, let v = stage.v, Paper.size(u) >= 0, Paper.size(v) >= 0 else { return nil }
        let value = Paper.worked((u + v) * .half)
        steps.append(Step("Average the speeds at the two ends", "The speed changes steadily, so the average is half-way between them.", [MathLine(.multiply([.half, .add([Paper.shown(u), Paper.shown(v)])]), Paper.shown(value))]))
        return finish([("average speed", value, "m/s")], decimals: decimals, inHours: ask.inHours, steps, input)
    }

    /// "in the third second", "in the last second" (0): how far by the end of it, less how far by its start.
    private static func inOneSecond(_ given: Stage, _ ask: Ask, decimals: Bool, slowing: Bool, _ lead: [Step], _ input: String) -> Problem? {
        guard let second = ask.second, ask.wanted.count == 1, ask.wanted[0].letter == "s", !ask.inHours, given.s == nil, let u = given.u, !slowing else { return nil }
        // (From two speeds and the time between them, the acceleration first.)
        var lead = lead, found = given.a
        if let v = given.v {
            guard given.a == nil, let t = given.t, Paper.size(t) > 0 else { return nil }
            let a = Paper.worked((v - u) / t)
            found = a
            lead.append(Step("Find the acceleration", "Use v = u + at.", [MathLine(.symbol("a"), .multiply([.add([Paper.shown(v), .multiply([.minusOne, Paper.shown(u)])]), .power(Paper.shown(t), .minusOne)]), Paper.shown(a))]))
        }
        guard let a = found, Paper.size(a) > 0 || Paper.size(u + a * .integer(max(second, 1))) >= 0 else { return nil }
        let n: Expr
        if second == 0 { guard let t = given.t, Paper.size(t) >= 1 else { return nil }; n = t } else {
            n = .integer(second)
            if let t = given.t { guard Double(second) <= Paper.size(t) + 1e-9 else { return nil } }
        }
        let before = Paper.worked(n - .one)
        func far(_ t: Expr) -> Expr { Paper.worked(u * t + .half * a * t * t) }
        func line(_ t: Expr) -> MathLine { MathLine(.symbol("s"), .add([.multiply([Paper.shown(u), Paper.shown(t)]), .multiply([.half, Paper.shown(a), .power(Paper.shown(t), .two)])]), Paper.shown(far(t))) }
        let value = Paper.worked(far(n) - far(before))
        let steps = lead + [Step("How far by the end of that second", "Use s = ut + ½at² with t = \(Paper.text(n)).", [line(n)]), Step("How far by the start of it", "The same with t = \(Paper.text(before)).", [line(before)]),
                            Step("Take one from the other", "What's left is what it covers in that second.", [MathLine(.add([Paper.shown(far(n)), .multiply([.minusOne, Paper.shown(far(before))])]), Paper.shown(value))])]
        return finish([("distance", value, "m")], decimals: decimals, inHours: false, steps, input)
    }

    private static func finish(_ answers: [(String, Expr, String)], decimals: Bool, inHours: Bool, _ steps: [Step], _ input: String) -> Problem? {
        guard let first = answers.first else { return nil }
        if answers.count == 1 {
            if inHours {
                guard first.2 == "m/s" else { return nil }
                let hours = Paper.worked(first.1 * .fraction(18, 5))
                return Paper.told(first.0, hours, unit: "km/h", decimals: decimals, steps + [Step("Change m/s to km/h", "Multiply by 3600 for hours, and divide by 1000 for kilometres.", [MathLine(.multiply([Paper.shown(first.1), .number(.real(3.6))]), Paper.shown(hours))])], text: input)
            }
            return Paper.told(first.0, first.1, unit: first.2, decimals: decimals, steps, text: input)
        }
        guard !inHours else { return nil }
        let lines = answers.map { MathLine(.symbol($0.0), Paper.answer($0.1, decimals: true).value, suffix: $0.2) }
        return Paper.told(answers.map(\.0).joined(separator: " and "), lines, steps, text: input)
    }

    // MARK: What's asked for

    private struct Wanted {
        var letter: String, name: String, unit: String
        /// How far it is from where it started, whichever way that is: not as far as it's gone, once it's turned round.
        var isFromStart = false
        var isDisplacement = false, isSpeed = false, isDeceleration = false, isTotal = false, isAverage = false
    }

    private struct Ask {
        var wanted: [Wanted] = []
        /// The words of the question less what it asks for: "after 5 s".
        var rest: PaperText
        /// "in the third second" (0 for the last).
        var second: Int?
        var inHours = false

        /// Whether what's left of the question is only words that say nothing more: "for the car to stop" does, "halfway" doesn't.
        func isAccounted(_ left: PaperText) -> Bool {
            var left = left
            left.drop(#"\b(?:the|its?|an?|of|for|to|this|that|these|time|times|motion|journey|and|in|during|when|as|at|has|have|is|are|was|does|do|did|will|would|be|been|he|she|they|his|her|on|with|which|over|from|between|before|until|after|by|while|if|so|(?:travel|move|stop|cover|take|reach|pass|accelerat|decelerat|brak|slow)\w*|down|instant|moment|point|points|required|needed|car|train|particle|lorry|cyclist|bus|van|truck|motorbike|motorcycle|motorcyclist|runner|sprinter|athlete|skier|race|trip|tram|lift|sledge|rocket|tractor|coach|taxi|boat|horse|jogger|skater|swimmer|bike|bicycle|plane|aeroplane|aircraft|object|ball|stone|body|vehicle|driver|woman|man|girl|boy|(?-i:[A-Z][A-Z]?))\b"#)
            return !left.isLeft(#"[a-z0-9=°]"#)
        }

        init?(_ text: inout PaperText) {
            // From the first instruction to the end of it.
            guard let start = text.rest.range(of: #"(?:^|(?<=[.?!¦,;:] )|(?<=\band )|(?<=\bhence ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
            var asked = String(text.rest[start.lowerBound...])
            text.rest = String(text.rest[..<start.lowerBound])
            // Words after the question about how to give the answer, or what to take for granted.
            asked = asked.replacingOccurrences(of: #",? ?(?:\(|\b)?(?:giv(?:e|ing)|correct|write|leave|round) (?:your answers? |to |it )[^.?]*(?:[.?]|$)"#, with: ".", options: [.regularExpression, .caseInsensitive])
            if asked.range(of: #"\bin kmph\b"#, options: .regularExpression) != nil { inHours = true; asked = asked.replacingOccurrences(of: #",? ?\bin kmph\b"#, with: "", options: .regularExpression) }
            asked = asked.replacingOccurrences(of: #",? ?\bin (?:mps|mpss|metres|seconds)\b"#, with: "", options: [.regularExpression, .caseInsensitive])
            // One instruction, about one thing or two ("the acceleration and the distance travelled").
            let sentences = asked.components(separatedBy: CharacterSet(charactersIn: ".?")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.contains(where: \.isLetter) }
            guard (1...2).contains(sentences.count) else { return nil }
            var left = PaperText.piece(sentences.joined(separator: " . "))
            for _ in 0..<sentences.count {
                guard left.take(PaperText.asking) != nil else { return nil }
            }
            let second = left.take(#"\b(?:in|during) (?:the|its) (last|final|first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth) second\b(?: of (?:the|its) (?:motion|journey))?"#)
            if let second {
                guard let place = ["last", "first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "final"].firstIndex(of: second[1].lowercased()) else { return nil }
                self.second = place == 11 ? 0 : place
            }
            let things = #"(?:(?:the|its|his|her|their|how|a|this)\b ?)*(?:car|train|particle|lorry|cyclist|bus|van)?(?:'s)? ?(total |magnitude of the |size of the |initial |final |constant |average |uniform |maximum )*(time|how long|long|distance|displacement|far|how far|speed|velocity|fast|acceleration|deceleration|retardation)\b(?: (?:travelled|taken|covered|moved|gone|reached|(?:does|will|did|is|has) (?:it|he|she|the \w+)(?: (?:then|now))?(?: (?:take|travel|go|cover|move|moving|travelling|going|travelled))?|(?:it|he|she|the \w+) (?:takes?|travels|covers|moves|goes|has travelled|is travelling|is moving|will take)|of (?:the )?(?:car|train|particle|lorry|cyclist|bus|van|motorbike|runner|sprinter|object|ball|stone|body|(?-i:[A-Z]))(?!\w)|needed|required))*"#
            var found: [(Int, Wanted)] = []
            while let m = left.take(things) {
                let words = m[0].lowercased(), said = m[2].lowercased()
                var one: Wanted
                switch said {
                case "time", "how long", "long": one = Wanted(letter: "t", name: "time", unit: "seconds")
                case "distance", "displacement", "far", "how far": one = Wanted(letter: "s", name: said == "displacement" ? "displacement" : "distance", unit: "m", isDisplacement: said == "displacement")
                case "speed", "velocity", "fast":
                    let isFirst = words.contains("initial") || words.contains("original")
                    one = Wanted(letter: isFirst ? "u" : "v", name: isFirst ? "initial speed" : (said == "velocity" ? "velocity" : "speed"), unit: "m/s", isSpeed: said != "velocity")
                default:
                    one = Wanted(letter: "a", name: said, unit: "m/s²", isDeceleration: said != "acceleration" )
                }
                one.isTotal = words.contains("total")
                one.isFromStart = said != "displacement" && one.letter == "s" && asked.range(of: #"\b(?:distance|far)\b[^.?]*\bfrom (?:(?:the )?(?:fixed )?(?:point )?(?-i:[A-Z])\b(?! to\b)|(?:its|the) (?:starting|original|initial) (?:point|position|place)|where it (?:started|began|was)|the start\b)"#, options: [.regularExpression, .caseInsensitive]) != nil
                one.isAverage = words.contains("average")
                found.append((found.count, one))
                // (More than one thing only where they're joined: "the time taken to reach a speed of 20" asks for the time.)
                guard left.rest.range(of: #"¦ (?:travelled |taken |covered )?(?:and|,)(?: also)? (?:the|its|how|hence|find|¦)"#, options: [.regularExpression, .caseInsensitive]) != nil || sentences.count == 2 else { break }
            }
            guard (1...2).contains(found.count), found.count >= sentences.count else { return nil }
            wanted = found.map(\.1)
            guard Set(wanted.map(\.letter)).count == wanted.count else { return nil }
            left.drop(#"\b(?:travelled|taken|covered|and|it takes|it takes for|takes)\b"#)
            rest = left
        }
    }

    // MARK: A journey in stages

    /// The journey cut where each stage starts: at each verb that says how it moves next.
    /// The distance and the time of a whole journey ("The total distance is 750 m", "stations 3 km apart"), taken out so that no one stage gets them.
    private struct Whole {
        var s: Expr?, t: Expr?
        /// Each said once.
        var isSound = true
        /// Asked for: how long it kept its steady speed ("for T s"), or that speed ("reaches V mps").
        var wantsSteadyTime = false, wantsTopSpeed = false, wantsSteadyDistance = false

        init(_ text: inout PaperText) {
            let all = #"(?:total|whole|entire|overall|complete)"#
            for m in text.takeAll(#"\b(?:the |a |its )?\#(all) (?:distance|length)(?: (?:travelled|covered|moved|run|of|by|for|between|the|it|car|train|\w*cycle|cyclist|tram|bus|runner|lift|journey|motion|race|two|stations|stops|travels|covers|moves))*? (?:is|was|=|of) ?\#(N) m\b"#)
                + text.takeAll(#"\b(?:the )?distance (?:between|from) (?:the )?(?:two |bus |train |tram |railway )*(?:stations|stops|points|sets of (?:traffic )?lights|traffic lights|(?-i:[A-Z]) (?:and|to) (?-i:[A-Z])) (?:is|=) ?\#(N) m\b"#)
                + text.takeAll(#"\b(?:which |that )?(?:are |is )?(?:a distance of )?\#(N) m apart\b"#) + text.takeAll(#"\bfor the (?:rest|remainder) of (?:a |the )\#(N) m(?: race)?\b"#)
                + text.takeAll(#"\buntil (?:it|she|he|the \w+) has (?:travelled|covered|run|gone|moved) (?:a total (?:distance )?of )?\#(N) m\b(?: in total| altogether)?"#)
                + text.takeAll(#"\b(?:travels|covers|goes|moves) (?:a )?total(?: distance)? of \#(N) m\b"#) {
                if s != nil { isSound = false }
                s = PaperText.value(m[1])
            }
            for m in text.takeAll(#"\b(?:the |its )?\#(all) (?:journey|motion|race|time|trip)(?: (?:time|taken|of|for|the|it|journey|motion|race|trip))*? (?:takes|lasts|is|was|took|=|of) ?\#(N) s\b"#) + text.takeAll(#"\b(?:the |its )?(?:journey|trip) (?:takes|lasts|took)(?: a total of)? \#(N) s\b(?: in total| altogether)?"#) + text.takeAll(#"\b(?:takes |taking |in )?a total (?:time )?of \#(N) s\b"#) {
                if t != nil { isSound = false }
                t = PaperText.value(m[1])
            }
            // ("Two stops" are places, not when it stops.)
            if s != nil { text.drop(#"\b(?:travels|moves|goes|runs|drives) (?:in a straight line )?(?:between|from) (?:the |two |bus |train |tram |railway )*(?:stations|stops|points|sets of (?:traffic )?lights|traffic lights)\b"#) }
            func rewrite(_ pattern: String, _ with: String) -> Bool {
                let new = text.rest.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive])
                defer { text.rest = new }
                return new != text.rest
            }
            let find = #"(find|calculate|work out|determine) (?:the )?(?:value of )?"#
            // "The distance between A and B" is all of it, where it goes from the one to the other.
            if text.has(#"\b(?:leaves|starts from|starts at|from rest at|departs from) (?:the )?(?:station |point |bus stop |stop )?A\b"#), text.has(#"\b(?:rest|stops|stop|halt)(?: at)? (?:the )?(?:station |point |bus stop |stop )?B\b"#) || text.text.matches(#"\bB\b"#).count == 1 && text.has(#"\bto (?:rest|a (?:stop|halt))\b"#) || text.has(#"\b(?:travels|moves|journey|runs|drives) (?:from A )?to (?:the )?(?:station |point |bus stop |stop )?B\b"#) {
                _ = rewrite(find + #"(?:total )?distance (?:(?:between|from) (?:station |point )?(?-i:A) (?:and|to) (?:station |point )?(?-i:B)|(?-i:AB))(?= ?(?:[.?]|$))"#, "$1 the total distance")
            } else { _ = rewrite(find + #"(?:total )?distance between (?:the )?(?:two )?(?:stations|stops|bus stops|sets of (?:traffic )?lights|traffic lights)(?= ?(?:[.?]|$))"#, "$1 the total distance") }
            if text.has(#"\bfor (?:a (?:further )?time (?:of )?)?(?-i:[Tt]) (?:s|seconds)\b"#), rewrite(find + #"(?-i:[Tt])(?= ?(?:[.?]|$))"#, "$1 the time") {
                _ = rewrite(#"\bfor (?:a (?:further )?time (?:of )?)?(?-i:[Tt]) (?:s|seconds)\b"#, " "); wantsSteadyTime = true
            } else if rewrite(#"\btime(?: taken| spent)?(?: for which| during which| that| when)?(?: (?:it|the \w+))?(?: is| was)? ?(?:travels|travelling|moves|moving|spent|spends|runs)?(?: travelling| moving)? at (?:a |the |this |its |that )?(?:constant|steady|maximum|top) speed(?= ?(?:[.?]|$))"#, "time") { wantsSteadyTime = true }
            if rewrite(find + #"distance(?: (?:it|the \w+))?(?: is)?(?: travelled| travels| covered| moved| travelling)? (?:at|with) (?:a |the |this |its |that )?(?:constant|steady|maximum|top) speed(?= ?(?:[.?]|$))"#, "$1 the distance") { wantsSteadyDistance = true }
            if text.has(#"\b(?-i:V) mps\b"#), rewrite(find + #"(?-i:V)(?= ?(?:[.?]|$))"#, "$1 the speed") {
                _ = rewrite(#"\b(?:to |until it reaches )?(?:a )?(?:maximum |constant |top |steady )?(?:speed )?(?:of )?(?-i:V) mps\b"#, " "); wantsTopSpeed = true
            } else if rewrite(find + #"(?:maximum|greatest|top|constant|steady) speed\b(?: (?:of the \w+|reached|it reaches|attained))?(?= ?(?:[.?]|$))"#, "$1 the speed") { wantsTopSpeed = true }
        }
    }

    private static func split(_ text: String) -> [String] {
        let verbs = #"\b(?:accelerates?|accelerating|decelerates?|decelerating|slows? down|brakes|(?:(?:travels?|moves?|runs?|continues?|drives?|cycles?|goes|proceeds?|walks?|flies|rides?|travell?ing|moving|starts?|starting)(?: on)?(?: \w+){0,2}? (?:at|with)|maintains?|keeps?|holds?)(?: \w+){0,3}? (?:\d+(?:\.\d+)?(?:/\d+)? mps|(?:constant|steady|same|uniform) (?:speed|velocity|acceleration|deceleration)|(?:this|that) (?:constant |steady )?(?:speed|velocity)))"#
        guard let regex = Patterns.expression(pattern: verbs, options: [.caseInsensitive]) else { return [text] }
        let places = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text)?.lowerBound }
        guard places.count > 1 else { return [text] }
        var pieces: [String] = [], from = text.startIndex
        for cut in places.dropFirst() + [text.endIndex] {
            let piece = String(text[from..<cut])
            // Only how fast it was going to start with ("It is travelling at 30 mps when it brakes"): that's the start of what comes next.
            // (After another stage it's one of its own, however long: "It then travels at 20 mps before slowing down".)
            if cut != text.endIndex, piece.range(of: #"\d (?:mpss|s|m)\b|accelerat|decelerat|slow|brak|constant (?:speed|velocity)"#, options: .regularExpression) == nil, pieces.isEmpty || piece.range(of: #"\b(?:when|as)\b"#, options: .regularExpression) != nil { continue }
            pieces.append(piece)
            from = cut
        }
        return pieces
    }

    private static func inStages(_ pieces: [String], _ ask: Ask, _ question: PaperText, _ lead: [Step], _ input: String, _ whole: Whole) -> Problem? {
        guard !question.has(#"\b(?:up|down)wards?\b|\bvertical"#), ask.second == nil, !ask.inHours else { return nil }
        var stages: [Stage] = [], isSteady: [Bool] = [], left = "", total: (letter: String, value: Expr)? = whole.s.map { ("s", $0) }
        for piece in pieces {
            var text = PaperText.piece(piece), stage = Stage()
            // "until she has covered 100 m", "a total of 100 m": of the whole journey.
            if let m = text.take(#"\buntil (?:it|she|he|the \w+) has (?:travelled|covered|run|gone|moved) (?:a total (?:distance )?of )?\#(N) m\b(?: in total| altogether)?"#) { guard total == nil else { return nil }; total = PaperText.value(m[1]).map { ("s", $0) } }
            let steady = text.has(#"\b(?:constant|steady|same|uniform|this|that) (?:constant |steady )?(?:speed|velocity)\b"#) || !text.has(#"accelerat|decelerat|slow|brak"#)
            if steady {
                stage.a = .zero
                if let m = text.take(#"\b(?:(?:a )?(?:constant |steady |same |this |that )*(?:speed|velocity) of|at|=) ?\#(N) mps\b"#) { guard let speed = PaperText.value(m[1]) else { return nil }; stage.u = speed; stage.v = speed }
                text.drop(#"\b(?:constant|steady|same|uniform|this|that) (?:constant |steady )?(?:speed|velocity)\b"#)
                // "for the same time": as long as the stage before.
                if text.take(#"\bfor the same (?:amount of |length of )?(?:time|period|duration)\b"#) != nil { guard let t = stages.last?.t else { return nil }; stage.t = t }
            }
            // (What this stage starts at is what the one before ended at: "from this speed".)
            text.drop(#"\bfrom (?:this|that|its) speed\b"#)
            guard read(&text, &stage) else { return nil }
            stages.append(stage); isSteady.append(steady)
            left += " " + text.rest
        }
        // Each starts at the speed the last one ended.
        func link() -> Bool {
            for index in stages.indices.dropFirst() {
                if let end = stages[index - 1].v { guard stages[index].set("u", end) else { return false } }
                if let start = stages[index].u { guard stages[index - 1].set("v", start) else { return false } }
            }
            for index in stages.indices where isSteady[index] {
                if let speed = stages[index].u ?? stages[index].v { guard stages[index].set("u", speed), stages[index].set("v", speed) else { return false } }
            }
            return true
        }
        guard link(), link() else { return nil }
        // Travelling at a steady speed before it starts to change says only how fast it was going.
        if isSteady[0], stages[0].s == nil, stages[0].t == nil { stages.removeFirst(); isSteady.removeFirst() }
        var rest = PaperText.piece(left)
        var ending = ask.rest
        // One stage after all ("travelling at 30 mps, it slows down at 5 mpss"): the question may say more about it.
        if stages.count == 1 { guard read(&ending, &stages[0]) else { return nil } }
        if let m = ending.take(#"\b(?:for|in|of|over) (?:the )?(?:whole|entire|total|complete) (?:of the )?(?:journey|motion|time|race)\b|\b(?:for|in) total\b|\baltogether\b"#) { _ = m }
        guard ask.isAccounted(ending) else { return nil }
        // (Said again: "at 20 mps" of a stage that already has it.)
        rest.drop(#"\b(?:then|it|its|before)\b"#)
        guard !rest.hasNumbersLeft, !rest.isLeft(traps), ask.wanted.count == 1, let wanted = ask.wanted.first else { return nil }
        if stages.count == 1 { return total == nil && whole.t == nil && !whole.wantsSteadyTime && !whole.wantsTopSpeed && !whole.wantsSteadyDistance ? single(stages[0], ask, question, lead, input) : nil }
        // The whole journey, or the one stage with what's asked for: anything less plain isn't answered.
        let decimals = question.has(#"\d\.\d"#), names = ["first", "second", "third", "fourth"]
        var steps = lead
        /// One amount of one stage, worked out if three others are known.
        func fill(_ index: Int, _ letter: String) -> Bool {
            if stages[index][letter] != nil { return true }
            if isSteady[index], let u = stages[index].u {
                func n(_ e: Expr) -> Expr { Paper.shown(e) }
                if letter == "s", let t = stages[index].t {
                    let s = Paper.worked(u * t); stages[index].s = s
                    steps.append(Step("The \(names[index]) stage: steady speed", "Distance is speed × time.", [MathLine(.symbol("s"), .multiply([n(u), n(t)]), n(s))])); return true
                }
                if letter == "t", let s = stages[index].s, Paper.size(u) > 0 {
                    let t = Paper.worked(s / u); stages[index].t = t
                    steps.append(Step("The \(names[index]) stage: steady speed", "Time is distance ÷ speed.", [MathLine(.symbol("t"), .multiply([n(s), .power(n(u), .minusOne)]), n(t))])); return true
                }
                return false
            }
            guard stages[index].known >= 3, let found = stages[index].finding(letter), Paper.size(found.value) > 0 || letter == "a" else { return false }
            stages[index][letter] = found.value
            steps += found.steps.map { Step("The \(names[index]) stage: \($0.title.prefix(1).lowercased() + $0.title.dropFirst())", $0.explanation, $0.lines) }
            // (Twice: through a steady stage and on to the one after it.)
            return link() && link()
        }
        func sum(_ letter: String) -> Expr? {
            for index in stages.indices { guard fill(index, letter) else { return nil } }
            let all = stages.compactMap { $0[letter] }, value = Paper.worked(.add(all))
            steps.append(Step(letter == "s" ? "Add the distances" : "Add the times", "Every stage counts.", [MathLine(.add(all.map(Paper.shown)), Paper.shown(value))]))
            return value
        }
        // The speed each stage ends at is the one the next starts at.
        for index in stages.indices.dropLast() where stages[index].v == nil && !isSteady[index] { _ = fill(index, "v") }
        // The stage whose time is only known from the whole's.
        if let long = whole.t {
            let open = stages.indices.filter { stages[$0].t == nil && !fill($0, "t") }
            guard open.count == 1, let index = open.first else { return nil }
            let others = stages.indices.filter { $0 != index }.compactMap { stages[$0].t }, left = Paper.worked(long - .add(others))
            guard Paper.size(left) > 0 else { return nil }
            steps.append(Step("How long that leaves", "Take the times of the other stages from the whole time.", [MathLine(.add([Paper.shown(long)] + others.map { .multiply([.minusOne, Paper.shown($0)]) }), Paper.shown(left))]))
            stages[index].t = left
        }
        // Up from rest to a speed that isn't said, perhaps along at it, and down to rest: the whole distance gives it.
        if whole.wantsTopSpeed {
            guard let total, wanted.letter == "v", !wanted.isAverage, stages.count == 2 || stages.count == 3, stages.first?.u == .zero, stages.last?.v == .zero || isSteady.last == true, !isSteady[0], stages.count == 2 || isSteady[1],
                  stages.allSatisfy({ $0.s == nil && $0.t != nil }), stages.indices.allSatisfy({ isSteady[$0] ? stages[$0].u == nil : stages[$0].a == nil }), stages[0].v == nil else { return nil }
            let V = Expr.symbol("V"), times = stages.compactMap(\.t), shares = stages.indices.map { isSteady[$0] ? times[$0] : Paper.worked(.half * times[$0]) }
            let share = Paper.worked(.add(shares)), value = Paper.worked(total.value / share)
            steps.append(Step("The distance of each stage", "s = ½(u + v)t where the speed changes, and speed × time where it doesn't.", stages.indices.map { MathLine(.symbol("s"), .multiply([Paper.shown(shares[$0]), V])) }))
            steps.append(Step("They add up to the whole distance", "Add them, put that equal to the distance, and solve for V.", [MathLine(.multiply([Paper.shown(share), V]), Paper.shown(total.value)), MathLine(V, Paper.shown(value))]))
            return finish([("speed", value, "m/s")], decimals: decimals, inHours: false, steps, input)
        }
        // The stage whose length is only known from the whole: what's left after the others.
        if let total {
            let open = stages.indices.filter { stages[$0].s == nil && !fill($0, "s") }
            guard open.count == 1, let index = open.first else { return nil }
            let others = stages.indices.filter { $0 != index }.compactMap { stages[$0].s }
            let left = Paper.worked(total.value - .add(others))
            guard Paper.size(left) > 0 else { return nil }
            steps.append(Step("How far that leaves", "Take the distances of the other stages from the whole distance.", [MathLine(.add([Paper.shown(total.value)] + others.map { .multiply([.minusOne, Paper.shown($0)]) }), Paper.shown(left))]))
            stages[index].s = left
        }
        let isWhole = wanted.isTotal || question.has(#"\b(?:find|calculate|work out|determine) (?:the )?(?:distance (?:it )?(?:travelled|covered|travels)|how far)\b[^.?]{0,12}[.?]?$"#) || question.has(#"\b(?:whole|entire|complete) (?:journey|motion|race)\b"#)
            || question.has(#"\bhow far (?:does|did|has) (?:it|he|she|the \w+) (?:travel|travelled|go|gone|move|moved|run)(?: altogether| in total)?[.?]?$"#)
            || question.has(#"\bfrom (?-i:([A-Z])) to (?-i:([A-Z]))\b[^?]*\bdistance (?:(?:from|between) )?\1(?: and | to )?\2[.?]?$"#) || question.has(#"\bdistance between the (?:two )?(?:stations|stops|sets of traffic lights|traffic lights|towns|points)\b"#)
        switch wanted.letter {
        case "t" where whole.wantsSteadyTime:
            guard isSteady.filter({ $0 }).count == 1, let index = isSteady.firstIndex(of: true), stages[index].t == nil || whole.t != nil, fill(index, "t"), let t = stages[index].t else { return nil }
            return finish([("time", t, "seconds")], decimals: decimals, inHours: false, steps, input)
        case "s" where whole.wantsSteadyDistance:
            guard isSteady.filter({ $0 }).count == 1, let index = isSteady.firstIndex(of: true), fill(index, "s"), let s = stages[index].s else { return nil }
            return finish([("distance", s, "m")], decimals: decimals, inHours: false, steps, input)
        case "v" where !wanted.isAverage && question.has(#"\b(?:final|end) (?:speed|velocity)\b"#) && !isSteady[stages.count - 1]:
            guard let last = stages.last, last.v == nil, fill(stages.count - 1, "v"), let v = stages.last?.v, Paper.size(v) >= 0 else { return nil }
            return finish([("final speed", v, "m/s")], decimals: decimals, inHours: false, steps, input)
        case "s" where isWhole && !wanted.isDisplacement:
            guard let value = sum("s") else { return nil }
            return finish([("total distance", value, "m")], decimals: decimals, inHours: false, steps, input)
        case "t" where isWhole:
            guard let value = sum("t") else { return nil }
            return finish([("total time", value, "seconds")], decimals: decimals, inHours: false, steps, input)
        case "v" where wanted.isAverage:
            guard let far = sum("s"), let long = sum("t") else { return nil }
            let value = Paper.worked(far / long)
            steps.append(Step("Divide the total distance by the total time", "That's what average speed means, whatever the speeds were on the way.", [MathLine(.multiply([Paper.shown(far), .power(Paper.shown(long), .minusOne)]), Paper.shown(value))]))
            return finish([("average speed", value, "m/s")], decimals: decimals, inHours: false, steps, input)
        case "a":
            // Only one stage speeds up, or only one slows down.
            let which = stages.indices.filter { index in
                guard !isSteady[index] else { return false }
                guard let u = stages[index].u, let v = stages[index].v else { return stages[index].a == nil }
                return wanted.isDeceleration ? Paper.size(v) < Paper.size(u) : Paper.size(v) > Paper.size(u)
            }
            guard which.count == 1, let index = which.first, stages[index].a == nil, fill(index, "a"), let a = stages[index].a else { return nil }
            let value = wanted.isDeceleration ? Paper.worked(-a) : a
            guard Paper.size(value) > 0 else { return nil }
            return finish([(wanted.name, value, "m/s²")], decimals: decimals, inHours: false, steps, input)
        default:
            return nil
        }
    }
}

// MARK: - Under gravity

extension StraightLine {
    /// Up and down under gravity: thrown up, thrown down, dropped.
    static func vertical(_ given: PaperText, _ input: String) -> Problem? {
        // (Under gravity alone the mass makes no difference.)
        var question = given
        if !question.has(#"\b(?:forces?|resist\w*|weight|momentum|energy|work|power|impulse|reaction|tension|plane|slope|string|pulley|two|drag)\b"#) {
            question = PaperText(input.replacingOccurrences(of: #"(?:,? (?:of|with|which has|has))?(?: a)? mass (?:of )?\d+(?:\.\d+)? ?k?g\b,?"#, with: "", options: [.regularExpression, .caseInsensitive]))
        }
        if question.has(#"\bhighest point\b"#) { question = PaperText.piece(question.text.replacingOccurrences(of: #"\b(?:reach(?:es)?|get(?:s)? to|gets?) (?:its |the )highest point(?: (?:of|in|on) (?:its|the) (?:path|motion|flight))?\b"#, with: "reach its maximum height", options: [.regularExpression, .caseInsensitive])) }
        // ("The distance it falls in the first 3 s" is how far in 3 s.)
        if question.has(#"\bdistance (?:it|the \w+) (?:falls|travels|has fallen|drops) (?:in|during) (?:the|its) first \d"#) { question = PaperText.piece(question.text.replacingOccurrences(of: #"\b(?:in|during) (?:the|its) first (?=\d+(?:\.\d+)? s\b)"#, with: "in ", options: [.regularExpression, .caseInsensitive])) }
        guard question.has(#"\bvertical|\bdropped\b|\bfalls?\b|\bfalling\b|\bupwards?\b|\bthrown (?:straight )?up\b|\bthrown down|\bdownwards?\b|\breleased from rest\b"#),
              question.has(#"\b(?:ball|stone|particle|rock|object|coin|brick|pebble|bullet|projectile|key|keys|firework|arrow|marble|package|parcel|body|dart|apple|tile|(?-i:[PQAB]))\b"#),
              !question.has(#"\b(?:slope|plane|angle|horizontal(?:ly)? (?:speed|with|at)|projected horizontally|thrown horizontally|rough|kg|mass|resist(?:ance|s)? (?:of|is) \d|string|bounc\w*|rebound\w*|another|second (?:ball|stone|particle)|two (?:balls|stones|particles)|other|balloon|rocket|lift|collid\w*|meets?|both|respectively|average|half|halfway|twice|speed of sound|sound|parachut\w*|kmph)\b|°|\bi\b"#),
              // (Something later is something else, unless it's the landing: "it hits the sea 3 s later".)
              !question.has(#"\blater\b"#) || question.has(#"\b(?:hits|reaches|strikes|enters|lands(?: on| in)?|returns to) [^.;¦\d]{2,30} \d+(?:\.\d+)? s later\b|\d s later,? (?:it )?(?:hits|reaches|strikes|enters|lands|returns)\b"#),
              // (An acceleration that isn't gravity's is said as one: "a constant acceleration of 2 mpss".)
              !question.has(#"\bdecelerat|\bretard|\bbrak"#) else { return nil }
        var text = question
        text.rest = text.rest.replacingOccurrences(of: #"\bfor how long\b"#, with: "how long", options: [.regularExpression, .caseInsensitive])
        text.drop(#"\b(?:the \w+|it|(?-i:[A-Z])) (?:then )?(?:falls|moves) (?:vertically |freely |under gravity )*until it (?:hits|reaches|strikes) the ground ?(?=\.)"#)
        // How strong gravity is.
        var g = Expr.number(.exact(Rational.make(49, 5)!)), isUsual = true
        if let m = text.take(#"[(\[]?(?:,? ?\b(?:take|taking|use|using|assume|assuming|where|with|let) )?(?:the )?(?:acceleration due to gravity|acceleration of free[- ]fall|gravity|(?-i:\bg))(?:,? ?(?-i:g),?)? ?(?:=|to be|as|is|of) ?(\d+(?:\.\d+)?) ?(?:mpss)?(?! ?s\b)[)\]]?"#) {
            guard let said = PaperText.value(m[1]), (1...30).contains(Paper.size(said)) else { return nil }
            g = said; isUsual = false
        } else if let m = text.take(#"\b(?:it has )?(?:an? )?(?:constant |uniform )?acceleration (?:of |is |= ?)(\d+(?:\.\d+)?) mpss,?(?: acting)?(?: vertically)? downwards?\b"#) {
            guard let said = PaperText.value(m[1]) else { return nil }
            g = said; isUsual = false
        } else if question.has("mpss") || question.has(#"\baccelerat"#) { return nil }
        text.drop(#"\b(?:freely )?under gravity\b|\bmoves freely\b|\bfreely\b|\b(?:air resistance (?:can be|is|may be) (?:ignored|neglected|negligible)|(?:ignore|ignoring|neglect|neglecting) air resistance)\b|\bmodelled as a particle(?: moving)?\b"#)

        // What's asked.
        guard let start = text.rest.range(of: #"(?:^|(?<=[.?!¦,;:] )|(?<=\band ))"# + PaperText.asking, options: [.regularExpression, .caseInsensitive]) else { return nil }
        var ask = PaperText.piece(String(text.rest[start.lowerBound...])
            .replacingOccurrences(of: #",? ?\b(?:giv(?:e|ing)|correct|write|leave|round) (?:your answers? |to |it )[^.?]*(?:[.?]|$)"#, with: ".", options: [.regularExpression, .caseInsensitive]))
        text.rest = String(text.rest[..<start.lowerBound])
        ask.rest = ask.rest.replacingOccurrences(of: #",? ?\bin (?:mps|metres|seconds)\b"#, with: "", options: [.regularExpression, .caseInsensitive])
        // ("How far", "how high" stay: they say what's wanted.)
        guard ask.isLeft(#"^ ?how\b"#) || ask.take(PaperText.asking) != nil, !ask.isLeft(#"(?<!¦ )(?<!^)(?<!\bto )"# + #"\b(?:find|work out|calculate|determine|how)\b"#) || ask.isLeft(#"\bhow (?:high|long|far|fast)\b"#) else { return nil }

        // Where it starts, how fast, and which way. Up is positive.
        let N = PaperText.number
        var u: Expr?, start0: Expr?, isThrownUp = false
        text.drop(#"(?<!\d m )\b(?:above|over) (?:horizontal|level) ground\b"#)
        func amount(_ written: String) -> Expr? { PaperText.value(written) }
        if let m = text.take(#"\b(?:from|at)?(?: a point| a window| a balcony| a bridge| a roof| a platform| the top of| the roof of| a cliff| the edge of| rest)*(?: an?)?(?: \w+){0,3}? ?\#(N) m (?:above|over|from)(?: the)?(?: horizontal| level)?(?: (?:ground|sea|water|floor|river|beach|street))(?: level| below)?"#)
            ?? text.take(#"\b(?:from )?(?:a|the) height (?:of |is )\#(N) m(?: above(?: the)?(?: horizontal| level)? (?:ground|floor|sea|water))?"#)
            ?? text.take(#"\b(?:top of |edge of |from |off )+(?:an? |the )?(?:\w+ )?(?:cliff|building|tower|bridge|wall|ledge|house)(?:,? (?:which is|that is|of height|is))? ?\#(N) m(?: high| tall| above(?: the)? \w+)?\b"#)
            ?? text.take(#"\b(?:top of |edge of |from |off )+(?:an? |the )?\#(N) m (?:high |tall )?(?:cliff|building|tower|bridge|wall|ledge)\b"#) {
            guard let h = amount(m[1]), Paper.size(h) > 0 else { return nil }
            start0 = h
        }
        // "Dropped from a bridge into a river 20 m below."
        if start0 == nil, let m = text.take(#"\b(?:from|off) (?:the (?:top|edge) of )?(?:an? |the )?(?:\w+ )?(?:bridge|cliff|building|tower|balcony|window|platform|ledge|wall)(?: in)?to (?:an? |the )?(?:river|sea|lake|water|canal|ground|beach|street|pool)(?:,? (?:which is|that is))? \#(N) m below(?: it)?\b"#) {
            guard let h = amount(m[1]), Paper.size(h) > 0 else { return nil }
            start0 = h
        }
        // "It hits the ground with speed 14 mps."
        var impact: Expr?
        if let m = text.take(#"\b(?:and )?(?:it |the \w+ )?(?:hits|reaches|strikes|lands on|lands in|enters) (?:the )?(?:(?:horizontal |level )?ground|floor|sea|water|river|lake|beach|street) (?:with|at) (?:a )?(?:(?:speed|velocity) (?:of )?)?\#(N) mps\b"#) { impact = amount(m[1]) }
        let up = #"(?:vertically upwards?|straight up(?:wards?)?|upwards? vertically|vertically up|upwards?|up(?: into the air)?|into the air|up in the air)"#, down = #"(?:vertically downwards?|straight down(?:wards?)?|vertically down|downwards?|down)"#
        if text.take(#"\b(?:is |was )?(?:dropped|released|let go|falls?|falling)(?: vertically)?(?: from rest| freely| off)?\b(?: from rest)?"#) != nil {
            u = .zero
        } else if text.take(#"\b(?:is |was )?(?:thrown|projected|fired|launched|hit|kicked|tossed|shot|moving|throws|moves|travelling)?(?: a \w+)? ?\#(down)\b"#) != nil {
            guard let m = text.take(#"\b(?:with|at)(?: an?)?(?: initial)?(?: speed| velocity)?(?: of)? ?\#(N) mps\b"#), let speed = amount(m[1]) else { return nil }
            u = Paper.worked(-speed)
        } else if text.take(#"\b(?:is |was )?(?:thrown|projected|fired|launched|hit|kicked|tossed|shot|moving|throws|moves|travelling)?(?: a \w+)? ?\#(up)(?: \#(up))?"#) != nil {
            isThrownUp = true
            if let m = text.take(#"\b(?:with|at)(?: an?)?(?: initial)?(?: speed| velocity)?(?: of)? ?(\#(PaperText.number)|u) mps\b"#), let speed = amount(m[1]) { u = speed }
        } else { return nil }
        text.drop(#"\bfrom rest\b|\b(?:from|at) (?:(?:horizontal |level )?ground(?: level)?|the ground|a point (?:on|at) (?:the|horizontal|level) ground(?: level)?)\b"#)
        let isFromGround = question.has(#"\b(?:from|at) (?:horizontal |level |the )*ground(?: level)?\b|\bpoint (?:on|at) (?:the |horizontal |level )*ground\b"#)
        guard !(isFromGround && start0 != nil) else { return nil }

        // What's said about the end of it, in the question or in what comes before.
        var end = PaperText.piece(text.rest + " ‖ " + ask.rest)
        var time: Expr?, highest: Expr?, isAtGround = false, fallen: Expr?, height: Expr?
        if let m = end.take(#"\b(?:reaches|rises to|to reach|reaching|and reaches)(?: a)? (?:maximum|greatest) height(?: of| is)? ?\#(N) m\b(?: above (?:the ground|its (?:point of projection|starting point)|the point of projection))?"#) {
            // (Above where it started, or above the ground it started over: only the plain one.)
            guard start0 == nil, let h = amount(m[1]) else { return nil }
            highest = h
        }
        let ground = #"(?:the )?(?:(?:horizontal |level )?ground|floor|sea|water|river|lake|canal|beach|street|foot of the (?:cliff|tower|building)|bottom(?: of the \w+)?)\b(?: below| again)?"#
        if let m = end.take(#"\b(?:it )?(?:hits|reaches|strikes|lands on|lands in|to hit|to reach|to strike|returns to|falls back to|is back on) \#(ground) (?:after|in) ?\#(N) s\b"#) ?? end.take(#"\b(?:it )?takes \#(N) s to (?:hit|reach|fall to|land on|strike) \#(ground)"#) ?? end.take(#"\b\#(N) s later (?:it )?(?:hits|reaches|strikes|lands on|lands in|enters) \#(ground)"#) ?? end.take(#"\b(?:it )?(?:hits|reaches|strikes|lands on|lands in|enters) \#(ground) \#(N) s later\b"#) {
            isAtGround = true; time = amount(m.dropFirst().first { !$0.isEmpty } ?? "")
        }
        // ("Returns to its starting point after 3 s" is the same as back at the ground, from the ground.)
        if !isAtGround, start0 == nil, let m = end.take(#"\b(?:it )?(?:and )?(?:returns to|falls back to|is back at|comes back to) (?:its|the) (?:starting (?:point|position)|original position|point of projection|thrower'?s? hand|point (?:from which )?it was (?:thrown|projected)(?: from)?) (?:after|in) ?\#(N) s\b"#) ?? end.take(#"\b\#(N) s later (?:it )?(?:returns to|is back at) (?:its|the) (?:starting (?:point|position)|original position|point of projection)\b"#) {
            isAtGround = true; time = amount(m[1])
        }
        // The thing asked for.
        var goal: String?
        func asks(_ pattern: String, _ name: String) { if goal == nil, end.take(pattern) != nil { goal = name } }
        asks(#"‖[^‖]*?\btotal distance\b(?: (?:that )?(?:(?:is )?travelled|moved|covered|it (?:travels|moves|covers)))?(?: by (?:the \w+|it))? (?:before|when|by the time|until) (?:it |the \w+ )?(?:hits|reaches|returns to|lands on|strikes|hitting|reaching|returning to|landing on) \#(ground)"#, "total distance")
        asks(#"‖[^‖]*?\b(?:maximum|greatest) height\b(?: (?:of the \w+ )?above (?:the )?(?:ground|sea|water)(?: level)?(?! (?:it|the|reached))|(?: that)?(?: the \w+| it)? ?(?:reached|reaches|attained|above the ground reached))?(?: by the \w+)?(?: above (?:the ground|the point of projection|its starting point))?"#, end.isLeft(#"‖[^‖]*?\btime\b|‖[^‖]*?\bhow long\b|‖[^‖]*?\bspeed\b[^‖]*\bmust\b"#) ? "time to top" : "greatest height")
        asks(#"‖[^‖]*?\bhow high\b(?: (?:does|will) (?:it|the \w+) (?:go|rise|reach|travel))?"#, "greatest height")
        asks(#"‖[^‖]*?\b(?:height|how high|depth) (?:of )?(?:the )?(?:cliff|building|tower|bridge|well|wall)\b(?: is| the \w+ is)?"#, "start")
        asks(#"‖[^‖]*?\b(?:total )?time (?:of flight|(?:it |the \w+ )?(?:is )?in the air|before it (?:hits|lands on|reaches) \#(ground))|‖[^‖]*?\bhow long (?:is )?(?:it|the \w+) (?:is )?in the air\b"#, "time to ground")
        asks(#"‖[^‖]*?\b(?:the )?(?:total )?(?:time|how long)\b[^‖]*?\b(?:hits?|reach(?:es)?|strikes?|lands?(?: on| in)?|falls? to|returns? to)\b (?:\#(ground)|its (?:starting|original) (?:point|position)|the (?:point of projection|thrower'?s? hand))"#, "time to ground")
        asks(#"‖[^‖]*?\b(?:speed|velocity|fast)\b[^‖]*?\b(?:hits?|reach(?:es)?|strikes?|lands?|enters?|impact)\b(?: on| in| with)?(?: \#(ground))?"#, "speed at ground")
        asks(#"‖[^‖]*?\b(?:the )?(?:length of |total )?time\b(?: \w+){0,6}? (?:above|at least|more than|higher than)(?: a height of)? (?=\d)|‖[^‖]*?\b(?:for )?how long (?!does|will it take)(?:is |was |will |it |the \w+ |be |remains? |stays? |spends? )+(?:above|at least|more than|higher than)(?: a height of)? (?=\d)"#, "time above")
        asks(#"‖[^‖]*?\b(?:the )?(?:initial )?(?:speed|velocity) (?:with which (?:it|the \w+) (?:is|was) (?:thrown|projected)|of projection)\b|‖[^‖]*?\b(?:initial (?:speed|velocity)|(?:value of )?u)\b"#, "u")
        asks(#"‖[^‖]*?\bspeed\b"#, "speed")
        asks(#"‖[^‖]*?\bvelocity\b"#, "velocity")
        asks(#"‖[^‖]*?\bhow fast\b"#, "speed")
        asks(#"‖[^‖]*?\b(?:distance|how far)\b(?: (?:does )?(?:it|the \w+)?(?: has| have)?(?: fallen| falls?| falls)| fallen| it falls)"#, "fallen")
        asks(#"‖[^‖]*?\bheight\b(?: of the \w+)?(?: above (?:the )?(?:ground|sea|water)(?: level)?)?"#, "height")
        asks(#"‖[^‖]*?\b(?:displacement)\b"#, "displacement")
        asks(#"‖[^‖]*?\b(?:the )?(?:time|how long)\b"#, "time")
        guard let goal else { return nil }
        // (Above where it was thrown from, the height of the cliff doesn't come into it.)
        if goal == "greatest height", start0 != nil, question.has(#"\bheight\b[^.?]*\babove (?:the (?:point of projection|point (?:from which|where) it|(?:top of the )?(?:cliff|building|tower|bridge|balcony|roof|window|platform))|its (?:starting point|point of projection|original position)|(?-i:[A-Z])\b)"#) { start0 = nil }
        // ("More than 15 m" is a stretch of time, not a moment.)
        guard goal != "time" || !end.has(#"\b(?:more|higher) than\b|\bat least\b"#) else { return nil }
        // The moment asked about.
        if time == nil, let m = end.take(#"\b(?:after|for|when t ?=|at t ?=|in|during)(?: the)?(?: first)? ?\#(N) s\b(?: of its (?:motion|fall))?"#) ?? end.take(#"\b\#(N) s after (?:it (?:is|was) )?(?:being |it is )?(?:thrown|dropped|released|projected|projection)\b"#) { time = amount(m[1]) }
        if goal != "fallen", let m = end.take(#"\b(?:fallen|falls|falling|dropped|through|fall|(?:after|has|having) (?:falling|fallen))(?: through)?(?: a distance of)? ?\#(N) m\b"#) { fallen = amount(m[1]) }
        if let m = end.take(#"\b(?:when it is|at a height of|to reach a height of|it is|reaches a height of|at|above a height of|above|(?=\d))(?: at)?(?: a height of)?(?: more than| at least| higher than)? ?\#(N) m\b(?: or more)?(?: (?:above|over|from|below)(?: (?:the )?(?:ground|its (?:point of projection|starting point)|the point of projection)))?"#) {
            guard !m[0].contains("below"), !(m[0].range(of: #"projection|starting"#, options: .regularExpression) != nil && start0 != nil), let h = amount(m[1]) else { return nil }
            height = h
        }
        // Everything has to be one of those.
        end.drop(#"\b(?:it|the|its|a|an|of|is|was|ball|stone|particle|rock|object|coin|brick|pebble|that|when|taken|taken|takes?|for|to|and|on|by|with|which|as|instant|just|before|motion|does|has|travels?|moving|will|be|in|until|reaches|at|then|total|person|boy|girl|man|child|travelled|throws?|from|point|rest|above|air|fall|falls|initial|(?-i:[A-Z]))\b"#)
        guard !end.hasNumbersLeft, !end.isLeft(#"\b(?!¦)[a-z]{3,}\b|="#) || !end.isLeft(#"\b(?:hits?|lands?|up|down|first|last|second|third|again|another|same|passes|returns?|below|max\w*|greatest|least|each|total|average|if|must|never|velocity|speed|height|distance|time|displacement|respectively)\b|="#), !end.hasNumbersLeft else { return nil }

        if let impact {
            guard time == nil, highest == nil, fallen == nil, height == nil, !isFromGround else { return nil }
            return landing(at: impact, goal, u: u, isThrownUp: isThrownUp, height: start0, g: g, isUsual: isUsual, input)
        }
        return Falling(u: u, start: start0, g: g, isUsual: isUsual, isThrownUp: isThrownUp, isFromGround: isFromGround, time: time, highest: highest, isAtGround: isAtGround, fallen: fallen, height: height)
            .answer(goal, decimals: true, input)
    }
}

extension StraightLine {
    /// From the speed it lands with: how high it started, how fast, or how long it took.
    private static func landing(at w: Expr, _ goal: String, u: Expr?, isThrownUp: Bool, height: Expr?, g: Expr, isUsual: Bool, _ input: String) -> Problem? {
        let gravity = isUsual ? "Using g = 9.8 m/s²." : "Using g = \(Paper.text(g)) m/s²."
        func n(_ e: Expr) -> Expr { Paper.shown(e) }
        func result(_ name: String, _ e: Expr) -> MathLine { MathLine(.symbol(name), Engine.presentNumber(e, decimals: true).0, relation: e.number == nil ? "≈" : "=") }
        let square = MathLine(.power(n(w), .two), .add([.power(u.map(n) ?? .symbol("u"), .two), .multiply([.two, n(g), height.map(n) ?? .symbol("h")])]))
        switch goal {
        case "start", "height", "fallen":
            guard let u, height == nil else { return nil }
            let h = Paper.worked((w * w - u * u) / (.two * g))
            guard Paper.size(h) > 0 else { return nil }
            let start = u == .zero ? "It starts from rest. " : (isThrownUp ? "Going up and coming back to where it started, it has the same speed, now downwards. " : "Down is taken as positive. ")
            return Paper.told("height", h, unit: "m", decimals: true, [Step("Use v² = u² + 2as", start + gravity, [square, result("h", h)])], text: input)
        case "u":
            guard u == nil, let height else { return nil }
            let square1 = Paper.worked(w * w - .two * g * height)
            guard Paper.size(square1) >= 0 else { return nil }
            let first = Paper.worked(square1.squareRoot())
            return Paper.told("initial speed", first, unit: "m/s", decimals: true, [Step("Use v² = u² + 2as", (isThrownUp ? "Back at the height it started from, it has the speed it was thrown with, now downwards. " : "Down is taken as positive. ") + gravity, [square, result("u", first)])], text: input)
        case "time to ground", "time":
            guard let u, height == nil else { return nil }
            // (Up is positive in u: it's −w when it lands.)
            let t = Paper.worked((u + w) / g)
            guard Paper.size(t) > 0, Paper.size(w) >= abs(Paper.size(u)) else { return nil }
            return Paper.told("time", t, unit: "seconds", decimals: true, [Step("Use v = u + at", "Up is taken as positive, so it lands with −\(Paper.text(w)). " + gravity, [MathLine(.multiply([.minusOne, n(w)]), .add((u == .zero ? [] : [n(u)]) + [.multiply([.minusOne, n(g), .symbol("t")])])), result("t", t)])], text: input)
        default: return nil
        }
    }
}

/// Moving up and down under gravity, up taken as positive.
private struct Falling {
    var u: Expr?, start: Expr?, g: Expr, isUsual: Bool, isThrownUp: Bool, isFromGround: Bool
    var time: Expr?, highest: Expr?, isAtGround: Bool, fallen: Expr?, height: Expr?

    private func n(_ value: Expr) -> Expr { Paper.shown(value) }
    private var minusG: Expr { Paper.worked(-g) }

    /// The amounts that were said, counted, so that none is left out of the answer.
    private var said: Int { [time, highest, fallen, height].filter { $0 != nil }.count }

    func answer(_ goal: String, decimals: Bool, _ input: String) -> Problem? {
        let why = isUsual ? "Take g as 9.8 m/s². " : ""
        func told(_ name: String, _ value: Expr, _ unit: String, _ steps: [Step], note: String? = nil) -> Problem? {
            Paper.told(name, value, unit: unit, decimals: decimals, note: note, steps, text: input)
        }
        func line(_ left: Expr, _ right: Expr) -> MathLine { MathLine(left, right) }
        let V = Expr.symbol("v"), S = Expr.symbol("s"), T = Expr.symbol("t"), U = Expr.symbol("u")
        func result(_ letter: Expr, _ value: Expr) -> MathLine { let value = Paper.worked(value); return MathLine(letter, Engine.presentNumber(value, decimals: true).0, relation: value.number == nil ? "≈" : "=") }
        let upwards = why + "Take up as positive, so a = −\(Paper.text(g))."

        // The speed it was thrown at, from how high it got or how long it took.
        if goal == "u" {
            guard u == nil, isThrownUp, start == nil, said == 1 else { return nil }
            if let highest {
                let speed = Paper.worked((.two * g * highest).squareRoot())
                return told("initial speed", speed, "m/s", [Step("Use v² = u² + 2as", upwards + " At the greatest height v = 0.", [line(.zero, .add([.power(U, .two), .multiply([.two, n(minusG), n(highest)])])), result(U, speed)])])
            }
            if let time, isAtGround {
                let speed = Paper.worked(.half * g * time)
                return told("initial speed", speed, "m/s", [Step("Use s = ut + ½at²", upwards + " Back on the ground s = 0.", [line(.zero, .add([.multiply([n(time), U]), .multiply([.half, n(minusG), .power(n(time), .two)])])), result(U, speed)])])
            }
            return nil
        }
        // "Returns to its starting point after 3 s. Find the greatest height": half of the time is spent going up.
        if goal == "greatest height", u == nil, isThrownUp, start == nil, highest == nil, let time, isAtGround, said == 1 {
            let half = Paper.worked(time * .half), rise = Paper.worked(.half * g * half * half)
            return told("greatest height", rise, "m", [Step("Half the time is going up", "It takes as long to go up as to come back down.", [line(T, n(half))]), Step("Falling back takes the other half", "It falls from rest, so s = ½gt². " + why, [line(S, .multiply([.half, n(g), .power(n(half), .two)])), result(S, rise)])])
        }
        guard let u, highest == nil || goal != "greatest height" else { return nil }
        let size = Paper.size(u)
        func square(_ s: Expr) -> Expr { Paper.worked(u * u - .two * g * s) }

        switch goal {
        case "greatest height":
            guard size > 0, said == 0 else { return nil }
            let rise = Paper.worked(u * u / (.two * g))
            var steps = [Step("Use v² = u² + 2as", upwards + " At the greatest height v = 0.", [line(.zero, .add([.power(n(u), .two), .multiply([.two, n(minusG), S])])), result(S, rise)])]
            guard let start else {
                // (Not said to be from the ground: how high it goes is from where it was thrown.)
                return told("greatest height", rise, "m", steps, note: isFromGround ? nil : "That's above the point it was thrown from.")
            }
            let top = Paper.worked(rise + start)
            steps.append(Step("Add the height it started at", "s is only measured from where it was thrown.", [line(.add([Engine.presentNumber(rise, decimals: true).0, n(start)]), Engine.presentNumber(top, decimals: true).0)]))
            return told("greatest height above the ground", top, "m", steps)
        case "total distance":
            // (Up, then all the way down.)
            guard said == 0, start != nil || isFromGround || size > 0 else { return nil }
            if size <= 0 { return start.flatMap { told("distance", $0, "m", [Step("It only goes down", "So the distance is the height it starts at.", [line(S, n($0))])]) } }
            let rise = Paper.worked(u * u / (.two * g)), whole = Paper.worked(.two * rise + (start ?? .zero)), up = Engine.presentNumber(rise, decimals: true).0
            return told("total distance", whole, "m", [Step("How far up does it go?", "v² = u² + 2as. " + upwards + " At the greatest height v = 0.", [line(.zero, .add([.power(n(u), .two), .multiply([.two, n(minusG), S])])), result(S, rise)]),
                                                       Step("Up, then all the way down", start.map { "Coming down it goes the \(Paper.text($0)) m from where it started as well." } ?? "", [MathLine(.add([up, up] + (start.map { [n($0)] } ?? [])), Engine.presentNumber(whole, decimals: true).0)])])
        case "time to top":
            guard size > 0, said == 0 else { return nil }
            let t = Paper.worked(u / g)
            return told("time", t, "seconds", [Step("Use v = u + at", upwards + " At the greatest height v = 0.", [line(.zero, .add([n(u), .multiply([n(minusG), T])])), result(T, t)])])
        case "start":
            guard start == nil, let time, isAtGround || u == .zero, said == 1 else { return nil }
            let s = Paper.worked(u * time - .half * g * time * time), h = Paper.worked(-s)
            guard Paper.size(h) > 0 else { return nil }
            return told("height", h, "m", [Step("Use s = ut + ½at²", upwards, [line(S, .add([.multiply([n(u), n(time)]), .multiply([.half, n(minusG), .power(n(time), .two)])])), result(S, s)]),
                                           Step("It ends below where it started", "So the height is the size of s.", [MathLine(Engine.presentNumber(h, decimals: true).0)])])
        case "time to ground":
            // (Thrown from the ground, or from a height that was said. From somewhere else, only back to where it was thrown.)
            guard said == 0, start != nil || size > 0 else { return nil }
            let down = start ?? .zero
            let t = Paper.worked((u + (u * u + .two * g * down).squareRoot()) / g)
            if start == nil {
                return told("time", t, "seconds", [Step("Use s = ut + ½at²", upwards + " Back where it started s = 0.", [line(.zero, .add([.multiply([n(u), T]), .multiply([.half, n(minusG), .power(T, .two)])])), result(T, t)])])
            }
            return told("time", t, "seconds", [Step("Use s = ut + ½at²", upwards + " The ground is \(Paper.text(down)) m below the start, so s = −\(Paper.text(down)).",
                                                    [line(n(Paper.worked(-down)), size == 0 ? .multiply([.half, n(minusG), .power(T, .two)]) : .add([.multiply([n(u), T]), .multiply([.half, n(minusG), .power(T, .two)])]))]),
                                               Step(size == 0 ? "Solve for t" : "Solve the quadratic", size == 0 ? "Get t² on its own, then take the square root." : "The time has to be positive.", [result(T, t)])])
        case "speed at ground":
            if let start, said == 0 {
                let v = Paper.worked((u * u + .two * g * start).squareRoot())
                return told("speed", v, "m/s", [Step("Use v² = u² + 2as", upwards + " The ground is \(Paper.text(start)) m below the start, so s = −\(Paper.text(start)).",
                                                     [line(.power(V, .two), .add([.power(n(u), .two), .multiply([.two, n(minusG), n(Paper.worked(-start))])])), result(V, v)])])
            }
            if let time, said == 1, start == nil {
                let v = Paper.worked(g * time - u)
                guard Paper.size(v) > 0 else { return nil }
                return told("speed", v, "m/s", [Step("Use v = u + at", upwards, [line(V, .add([n(u), .multiply([n(minusG), n(time)])])), result(V, Paper.worked(-v))]), Step("The speed is its size", "It's moving down, so v is negative.", [MathLine(Engine.presentNumber(v, decimals: true).0)])])
            }
            guard said == 0, start == nil, size > 0, isFromGround else { return nil }
            return told("speed", u, "m/s", [Step("Use v² = u² + 2as", upwards + " Back at the ground s = 0.", [line(.power(V, .two), .add([.power(n(u), .two), .multiply([.two, n(minusG), .zero])])), line(V, n(u))])])
        case "speed", "velocity":
            guard said == 1 else { return nil }
            if let time {
                // (It has to be still in the air.)
                if let start, Paper.size(u * time - .half * g * time * time + start) < -1e-9 { return nil }
                if start == nil, isFromGround, Paper.size(u * time - .half * g * time * time) < -1e-9 { return nil }
                let v = Paper.worked(u - g * time)
                var steps = [Step("Use v = u + at", upwards, [line(V, .add([n(u), .multiply([n(minusG), n(time)])])), result(V, v)])]
                if Paper.size(v) >= 0 { return told(goal, v, "m/s", steps, note: size > 0 ? "It's still moving up." : nil) }
                let speed = Paper.worked(-v)
                if goal == "speed" || size <= 0 {
                    steps.append(Step("The speed is its size", "The minus sign says it's moving down.", [MathLine(Engine.presentNumber(speed, decimals: true).0)]))
                    return told(goal == "speed" ? "speed" : "velocity (downwards)", speed, "m/s", steps, note: "It's moving down.")
                }
                return told("velocity", v, "m/s", steps, note: "The minus sign says it's moving down.")
            }
            guard let s = fallen.map({ Paper.worked(-$0) }) ?? height.map({ h in Paper.worked(h - (start ?? .zero)) }), Paper.size(square(s)) >= 0, goal == "speed" || size <= 0 else { return nil }
            let v = Paper.worked(square(s).squareRoot())
            return told(goal, v, "m/s", [Step("Use v² = u² + 2as", upwards, [line(.power(V, .two), .add([.power(n(u), .two), .multiply([.two, n(minusG), n(s)])])), result(V, v)])])
        case "fallen":
            guard let time, said == 1, size <= 0 else { return nil }
            let s = Paper.worked(.half * g * time * time - u * time)
            if let start, Paper.size(s) > Paper.size(start) + 1e-9 { return nil }
            let down = Paper.worked(-u)
            return told("distance", s, "m", [Step("Use s = ut + ½at²", why + "It only goes down, so take down as positive.", [line(S, .add([.multiply([n(down), n(time)]), .multiply([.half, n(g), .power(n(time), .two)])])), result(S, s)])])
        case "height", "displacement":
            guard let time, said == 1 else { return nil }
            let s = Paper.worked(u * time - .half * g * time * time)
            var steps = [Step("Use s = ut + ½at²", upwards, [line(S, .add([.multiply([n(u), n(time)]), .multiply([.half, n(minusG), .power(n(time), .two)])])), result(S, s)])]
            guard goal == "height", let start else {
                guard goal == "displacement" || (size > 0 && Paper.size(s) >= 0) else { return nil }
                return told(goal, s, "m", steps, note: goal == "height" && !isFromGround ? "That's above the point it was thrown from." : nil)
            }
            let h = Paper.worked(s + start)
            guard Paper.size(h) >= 0 else { return nil }
            steps.append(Step("Add the height it started at", "s is only measured from where it was thrown.", [line(.add([Engine.presentNumber(s, decimals: true).0, n(start)]), Engine.presentNumber(h, decimals: true).0)]))
            return told("height above the ground", h, "m", steps)
        case "time", "time above":
            guard said == 1 else { return nil }
            if goal == "time", let fallen, size <= 0 {
                let t = Paper.worked((u + (u * u + .two * g * fallen).squareRoot()) / g)
                return told("time", t, "seconds", [Step("Use s = ut + ½at²", upwards, [line(n(Paper.worked(-fallen)), .add([.multiply([n(u), T]), .multiply([.half, n(minusG), .power(T, .two)])])), result(T, t)])])
            }
            guard let height, size > 0 else { return nil }
            let s = Paper.worked(height - (start ?? .zero)), under = square(s)
            guard Paper.size(s) > 0, Paper.size(under) > 0 else { return nil }
            let root = under.squareRoot(), first = Paper.worked((u - root) / g), second = Paper.worked((u + root) / g)
            let steps = [Step("Use s = ut + ½at²", upwards, [line(n(s), .add([.multiply([n(u), T]), .multiply([.half, n(minusG), .power(T, .two)])]))]),
                         Step("Solve the quadratic", "It passes that height going up, and again coming down.", [result(T, first), result(T, second)])]
            if goal == "time above" {
                let long = Paper.worked(second - first)
                return told("time", long, "seconds", steps + [Step("Take one from the other", "It's that high from the first time until the second.", [line(.add([Engine.presentNumber(second, decimals: true).0, .multiply([.minusOne, Engine.presentNumber(first, decimals: true).0])]), Engine.presentNumber(long, decimals: true).0)])])
            }
            let lines = [first, second].map { MathLine(.symbol("t"), Engine.presentNumber($0, decimals: true).0, suffix: "seconds") }
            var both = Paper.told("times", lines, steps, text: input)
            both.isTogether = false
            return both
        default: return nil
        }
    }
}
