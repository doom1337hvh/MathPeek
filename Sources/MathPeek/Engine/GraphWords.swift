import Foundation

/// The words of a question about lines, curves and functions, made plain enough to be read as phrases inside phrases:
/// the many ways of saying one thing become one word, and each piece of maths stays whole. `GraphQuestions` reads what comes out.
enum GraphWords {
    enum Token: Equatable {
        case word(String)
        /// A piece of maths as it's written: "3x + 2", "f(4)", "y = 2x - 1", "A(2, 3)".
        case maths(String)
        /// What a point or a line is called: A, AB, L1.
        case name(String)
        case stop
    }

    /// What the question says about the answer or its letters, taken out of its sentences.
    struct Notes {
        /// "y = mx + c", as it's written.
        var form: String?
        /// Decimal places, or significant figures.
        var places: Int?
        var figures: Int?
        var asDecimal = false
        var asSurd = false
        /// Letters said to be more than 0, or less.
        var positive: Set<String> = []
        var negative: Set<String> = []
        var usesDecimals = false
        /// "… and state whether it is a maximum or a minimum."
        var saysWhichTurn = false
        var isTrueOrFalse = false
    }

    // MARK: One way of saying each thing

    /// In this order: later ones count on what the earlier ones made.
    private static let phrases: [(String, String)] = [
        (#"\bco-? ?ordinates?\b"#, "coordinates"), (#"\bmid-? ?points?\b"#, "midpoint"), (#"\bend-? ?points?\b"#, "ends"),
        (#"\b([xy])[- ]?(axis|coordinate|intercept|value)s?\b"#, "$1-$2"), (#"\b([xy])-coordinates\b"#, "$1-coordinate"),
        (#"\b(?:the )?(?:both |two |coordinate )?axes\b"#, "axes"),
        (#"\b(?:line segment|straight line segment|segment|straight line graph|straight line|line graph)(s?)\b"#, "line$1"),
        (#"\bintercepts? (?:on|with|at|of) (?:the )?([xy])-axis\b"#, "$1-intercept"),
        (#"\b(?:turning point|vertex|stationary point|turning-point)\b"#, "turningpoint"),
        (#"\b(?:minimum|lowest|min) (?:turning ?)?point\b"#, "minpoint"), (#"\b(?:maximum|highest|max) (?:turning ?)?point\b"#, "maxpoint"),
        (#"\ba (?:local )?minimum(?= (?:at|on|when|of \())"#, "minpoint"), (#"\ba (?:local )?maximum(?= (?:at|on|when|of \())"#, "maxpoint"),
        // (That there's only one is no more than the rest says.)
        // "… have exactly one point in common", "… is a tangent to the curve".
        (#"\b(?:have|has|with) (?:exactly |only |just )?one point (?:in common|of intersection)\b|\b(?:intersect|meet|touch|cross)(?:es)? (?:at |in )?(?:exactly |only |just )?(?:once|one point)(?: only)?(?= ?(?:[.\n]|$))"#, "meetsonce"),
        (#"\bis an? tangent to (?=(?:the )?(?:curve|graph|parabola|[A-Z]\b|y ?=))"#, "meetsonce "),
        (#"\b(?:is an? tangent to|touch(?:es)?) (?=(?:the |a )?circle\b(?![^.?\n]*\bat\b))|\btouch(?:es)? (?=(?:the )?curve\b(?![^.?\n]*\bat\b))"#, "meetsonce "),
        (#"\b(?:do not|does not|don't|doesn't|never|will not|won't|will never) (?:intersect|meet|cross|touch)(?=e?s? (?:the )?(?:circle|curve|graph)\b)"#, "misses"),
        (#"\b(?:intersects?|meets?|cross(?:es)?|cuts?) (?=(?:each other )?(?:at |in )?(?:exactly )?two (?:distinct |different |separate )?(?:points|places)\b)"#, "meets "),
        (#"\b(?:has|with) (?:exactly |only |just )?(?:one|a single) (?:maxpoint|minpoint|turningpoint)(?: only)?(?= ?(?:[.\n]|$))"#, ""),
        (#"\b(?:its|the|their) new coordinates of\b|\bnew coordinates of\b"#, "coordinates of image of"), (#"\b(?:its|the|their) new coordinates\b"#, "coordinates of image"),
        (#"\bto (?:give|get|make|form|obtain) (?=(?:the |an? )?(?:new |transformed |translated |reflected |shifted )?(?:point|image|curve|graph|line|function|[A-Z]\b))"#, "becoming "),
        (#"\bcoordinates of (?:the )?(?:point )?([A-Z]) (?:after|under|following) (?:the |a )?transformation(?: to| of)?(?=,? ?(?:the )?(?:graph|curve|y ?=))"#, "coordinates of image of $1 on"),
        (#"\bcentre (?=the origin\b|O\b|\()"#, "centre at "), (#"\blines? ([1-4]) and (?:line )?([1-4])\b"#, "lines L$1 and L$2"), (#"\bline ([1-4])\b"#, "line L$1"),
        (#"\bangle (?-i:([A-Z]{3})) (?:a |the )?right[- ]angle\b"#, "angle $1 rightangle"),
        (#"\bwhen (?:the |this )?(?:graph|curve) is (?:transformed|changed|moved|mapped) (?:onto|into|to)\b"#, "on"),
        (#"\b(?:is|are) (?:transformed|mapped|moved|changed|taken|sent) (?:becoming|onto|on to|to|into)\b"#, "becomes"),
        (#"\bwhich point (?:must|will) (?:also )?(?:be|lie) on\b"#, "qask image on"), (#"\bcorresponding point\b"#, "image"),
        // Lines that never meet are parallel.
        (#"\b(?:do not|don't|never|will not|won't|will never|cannot|can't) (?:intersect|meet|cross|touch)(?: each other| one another)?(?= ?(?:[.\n,]|$))"#, "are parallel"),
        (#"\btwo (?=(?:possible )?values of\b)"#, ""), (#"\b(?:has|have|with) (?:the |a )?same gradient as\b"#, "is parallel to"), (#"\b(?:the |a )?same y-intercept as\b"#, "samecut"), (#"\bcollinear\b"#, "on a straight line"), (#",? ?\bfor (?:all|every)(?: real)?(?: values?(?: of)?)? x\b"#, ""),
        (#"\btriangle (?:between|formed by|made by|bounded by)\b"#, "triangle enclosed"), (#"\b(?:the )?constant (?=[a-z]\b)"#, ""),
        (#"\b(?:axis|line) of symmetry\b"#, "symmetry"), (#"\b(?:minimum|least|smallest|lowest) value\b"#, "minvalue"), (#"\b(?:maximum|greatest|largest|highest) value\b"#, "maxvalue"),
        (#"\b(?:minimum|least) (?=of (?:the )?(?:curve|graph|function|quadratic))"#, "minpoint "),
        (#"\bpoints? of intersection\b|\bintersection points?\b"#, "intersection"),
        (#"\bnegative reciprocal\b"#, "negreciprocal"), (#"\bequidistant\b"#, "equidistant"),
        // Finding.
        (#"\b(?:determine|state|decide|find out|work out|check|say|find|show) (?:whether|if)(?: or not)?\b"#, "qwhether"),
        (#"\b(?:find|work out|state|write down|determine|calculate) (?:the )?(?:points? |coordinates (?:of (?:the )?points? )?)?where (?=(?:the |it |this |[A-Z]\b))"#, "qwhere "),
        (#"\b(?:the )?value of x (?:for|at|when|where) (?:which )?(?:it|this)(?: value)? (?:occurs?|happens?|is)\b"#, "x-coordinate of turningpoint"),
        (#"\b(?:the )?number of (?:points?|times|places) (?:where|at which|that|in which)\b|\bhow many (?:points|places|times) (?:do|does|will)\b"#, "howmany"),
        (#"\bhow many (?:real )?(?:roots|solutions) (?:does|do|are there (?:to|of|for)|has|have)\b|\bnumber of (?:real )?(?:roots|solutions) (?:of|to|for)\b"#, "howmany"), (#"\bhow many times (?:does|do|will)\b"#, "howmany"),
        (#"\btouch(?:es|ing)? the x[- ]axis\b(?! at)|\bhas (?:exactly |only )?one (?:real |repeated )?(?:root|solution)\b|\bhas (?:two )?equal roots\b|\bhas a repeated root\b"#, "with turningpoint on x-axis"),
        (#"\bhow far (?:is it |apart )?(?:is |are )?(?:it )?(?=from\b|between\b)"#, "qask distance "), (#"\bhow far apart are\b"#, "qask distance between"),
        (#"\bhow far is (.{1,30}?) from\b"#, "qask distance from $1 to"), (#"\bhow long is\b"#, "qask length of"),
        (#"\bwhat (?:is|are|was|will be|would be|must be|must)\b|\bwhat's\b"#, "qask"), (#"\bfor (?:what|which) values? of\b"#, "qask value of"),
        (#"\bwhat (?=value|gradient|equation|coordinates|number)"#, "qask "),
        (#"\bwhich value of ([a-z]) (?=(?:can|must|is|has|should|cannot))"#, "qask value of $1 that "),
        (#"\b(?:find|work out|working out|calculate|determine|evaluate|write down|write out|write|state|compute|obtain|deduce|identify|express|give|simplify|rewrite|rearrange)\b"#, "qask"),
        (#"\bsolve\b"#, "qsolve"), (#"\bqask (?:an? |the )?(?:simplified )?expressions? for\b"#, "qask"),
        (#"\bwhere (?:does|do|will|would)\b|\bat (?:what|which) points? (?:does|do|will)\b"#, "qwhere"),
        (#"\b(?:on|at) (?:what|which) (?:point|coordinates) (?:does|do)\b"#, "qwhere"),
        (#"\b(?:for|at) which\b|\b(?:so|such) that\b|\bprovided(?: that)?\b"#, "such"),
        // Joining things.
        (#"\b(?:passes|pass|passing|goes|go|going|runs|running|drawn|cuts|travels) through\b"#, "through"), (#"\bcontains? (?=(?:the )?points?\b)"#, "through "),
        (#"\b(?:joins|joining|join|connects|connecting|joined by)\b"#, "joining"),
        (#"\bat right[- ]angles to\b|\bnormal to\b"#, "perpendicular to"), (#"\bthat bisects .{0,20}at right[- ]angles\b"#, "bisectsright"),
        (#"\b(?:lies?|lying|is|are|is a point|are points|a point|points) on\b"#, "on"),
        (#"\b(?:cross(?:es|ing)?|cuts?|cutting|intersects?|intersecting|meets?|meeting|hits?|touch(?:es)?|intercepts)\b"#, "meets"),
        (#"\bis (?:equal to|the same as)\b|\bequals\b|\bis given by\b|\bis defined by\b|\bis equal\b"#, "is"), (#"\bequal to\b"#, "of"),
        (#"\bwhere the bracket\b"#, "wherebracket"), (#"\bpoints? (?:where|at which|in which)\b|\bcoordinates (?:where|at which)\b|\bplace where\b"#, "pointwhere"),
        (#"\bpointwhich\b"#, "pointwhere"),
        (#"\b(?:has|have|having|with|whose)\b"#, "with"), (#"\bin terms of\b"#, "interms"),
        (#"\b(?:slope|steepness)\b"#, "gradient"),
        // What's only said of the picture.
        (#",? ?\b(?:is|are) (?:drawn|shown|sketched|plotted)(?: below| above| here)?(?=\s*(?:[.\n,]|$))"#, ""), (#"\bthis line\b(?! (?:segment|graph))"#, "it"),
        (#"\b(?:the |this )?(?:diagram|graph|sketch|grid|picture)s? (?:below |above |opposite )?shows? (?:a sketch of |part of |some of )*"#, ""), (#"\bhere (?:is|are) (?:a sketch of |the graph of )?"#, ""),
        (#",? ?(?:is |are |has been |as )?(?:drawn|shown|plotted|sketched|marked)(?: accurately)? (?:on|in) (?:the |a )?(?:centimetre |coordinate |square )?(?:grid|axes|diagram|sketch|graph|paper)(?: below)?"#, ""),
        // Shapes on axes.
        (#"\b(?:is )?(?:formed|enclosed|bounded|made) (?:by|between)\b"#, "enclosed"), (#"\bis (?:an? )?right[- ]angled(?: triangle)?\b"#, "is squarecorner"), (#"\bright[- ]angled? (?=triangle)"#, ""), (#"\bis an isosceles triangle\b"#, "is isosceles"), (#"\b(?:lies?|lying|is) (?=(?:inside|outside)\b)"#, ""), (#"\bis (?:90 ?°|(?:a |the )?right[- ]angle\b|90 degrees)|= ?90 ?°"#, "rightangle"), (#"\b(?:corners|vertices)\b"#, "corners"),
        (#"\bdiagonals? (?=(?-i:[A-Z]{2})\b)|\bsides? (?=(?-i:[A-Z]{2})\b)|\b(?:base|height|radius|diameter) (?=(?-i:[A-Z]{2})\b)"#, ""),
        // Straight up, straight across.
        (#"\b(?:the |a )?vertical (?=line\b)(line)"#, "line parallel to y-axis"), (#"\b(?:the |a )?horizontal (?=line\b)(line)"#, "line parallel to x-axis"),
        // Moving a graph.
        (#"\b(?:translation|translated|shifted|moved|translate|shift|move)\b"#, "translated"), (#"\b(?:reflection|reflected|reflect)\b"#, "reflected"),
        (#"\b(?:units? |squares? )?(?:to the |in the )?(?:right|positive x[- ]direction)\b|\bunits? parallel to the x-axis\b|\bunits? (?:in the )?x[- ]direction\b"#, "right"),
        (#"\b(?:units? |squares? )?(?:to the |in the )?(?:left|negative x[- ]direction)\b"#, "left"),
        (#"\b(?:units? |squares? )?(?:upwards?|up|vertically up|in the positive y[- ]direction)\b|\bunits? parallel to the y-axis\b|\bunits? (?:in the )?y[- ]direction\b"#, "up"),
        (#"\b(?:units? |squares? )?(?:downwards?|down|vertically down|in the negative y[- ]direction)\b"#, "down"),
        (#"\b(?:by |through )?(?:a |the )?(?:column )?vector\b"#, "vector"),
        // Which one.
        (#"\b(?:a|another|one|a second|a third|a fourth|a different) line\b"#, "aline"), (#"\b(?:this|that|its|whole) (?=line|curve|graph|function)"#, ""),
        (#"\b(?:a|another) (?:curve|graph|parabola)\b"#, "acurve"), (#"\b(?:quadratic (?:curve|graph|function)|parabola|graph|curve)\b"#, "curve"),
        (#"\b(?:new|transformed|translated|reflected|resulting) (?=curve|line|graph)"#, "new "),
        (#"\b(?:image|new position)\b"#, "image"),
    ]

    /// Said for politeness, or already clear from the rest.
    private static let dropped: Set<String> = ["the", "an", "straight", "following", "exact", "given", "please", "hence", "therefore", "then", "now", "also", "both", "find", "that", "which", "so", "below",
                                               "respective", "respectively", "possible", "simplified", "your", "shown", "simply", "fully", "let", "if", "using", "algebra", "algebraic", "algebraically", "its", "corresponding", "this", "these", "those", "single"]

    /// Short English words: never letters multiplied together.
    private static let short: Set<String> = ["of", "or", "on", "in", "is", "it", "if", "to", "at", "by", "as", "an", "be", "do", "so", "no", "he", "we", "up", "us", "me", "my", "the", "and", "for", "are", "has", "its",
                                             "can", "how", "one", "two", "cut", "let", "set", "say", "new", "not", "any", "all", "get", "see", "out", "you", "but", "was", "had", "off", "did", "who", "why", "way", "use",
                                             "per", "via", "due", "mid", "end", "top", "ten", "six", "her", "his", "she", "him", "our", "led", "for", "ask", "ans", "max", "min"]
    private static let maths: Set<String> = ["sin", "cos", "tan", "log", "ln", "sqrt", "pi"]

    static func has(_ pattern: String, _ text: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }

    static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    static func every(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = Patterns.expression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    // MARK: Reading

    /// The question with its signs made plain, and its number, its marks and its part letter taken off.
    static func plain(_ input: String) -> String {
        var text = input
        // A mixed number is a sum, not a product: 1¼ is 1 + 1/4.
        for (sign, value) in [("½", "1/2"), ("¼", "1/4"), ("¾", "3/4"), ("⅓", "1/3"), ("⅔", "2/3"), ("⅕", "1/5"), ("⅖", "2/5"), ("⅗", "3/5"), ("⅘", "4/5"), ("⅛", "1/8"), ("⅜", "3/8")] where text.contains(sign) {
            text = text.replacingOccurrences(of: "(\\d+) ?" + sign, with: "($1+\(value))", options: .regularExpression)
        }
        for (from, to) in [("–", "-"), ("−", "-"), ("—", "-"), ("‒", "-"), ("﹣", "-"), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("\t", " "), ("¦", "\n"), ("\u{FFFC}", " "), ("’", "'"), ("‘", "'"),
                           ("⩽", "≤"), ("⩾", "≥"), ("<=", "≤"), (">=", "≥"), ("⅓", "(1/3)"), ("⅔", "(2/3)"), ("⅕", "(1/5)"), ("⅖", "(2/5)"), ("⅗", "(3/5)"), ("⅘", "(4/5)"), ("⅛", "(1/8)"), ("⅜", "(3/8)"),
                           ("½", "(1/2)"), ("¼", "(1/4)"), ("¾", "(3/4)"), ("{", "("), ("}", ")"), ("⟶", "→"), ("⟼", "→"), ("↦", "→"), ("|→", "→"), ("->", "→"), ("∶", ":"), ("º", "°")] {
            if text.contains(from) { text = text.replacingOccurrences(of: from, with: to) }
        }
        if text.unicodeScalars.contains(where: { (0x0400...0x04FF).contains($0.value) }) { text = String(text.map { Parser.lookalikes[$0] ?? $0 }) }
        let tidied: [(String, String)] = [
            (#"\[ ?\d+ ?(?:marks?)? ?\]|\(\d+ marks?\)|\(Total[^)]*\)"#, " "), (#"(?m)\s\(\d\)\s*$"#, ""), (#"(?m)^\s*(?:Q(?:uestion)? ?)?\d{1,2} ?[.:)] ?(?=\S)"#, ""),
            (#"(?m)^\s*(?:\d{1,2} ?)?\((?:[a-h]|i{1,3}|iv|v)\) (?=[A-Za-z])"#, ""), (#"(?m)^\s*Answer\b.*$"#, ""), (#"(?m)^\s*\d{1,2} (?=[A-Z][a-z]+ )"#, ""), (#"^\s*\d{1,2}\s+(?=(?-i:[A-Z]))"#, ""),
            (#"(?m)^\s*Diagram not (?:accurately )?drawn.*$|\byou must show (?:all )?(?:your |the )?(?:stages of your )?working\b\.?|\bshow (?:all )?(?:your )?working(?: out)?(?: clearly)?\b\.?|\bnot (?:accurately )?drawn(?: to scale| accurately)?\b"#, " "),
            (#"[,.]? ?\b(?:(?:you )?(?:must|should) )?(?:give|with) (?:a )?reasons?(?: (?:for|to support) your answers?)?\b\.?|[,.]? ?\b(?:justify|explain) your answers?\b\.?|\buse (?:the information|this information|your answer)[^.?]{0,40}? to (?=find|work|show)"#, ". "),
            (#"\n[^\n=]{0,14}=\s*$"#, ""),
            // "f⁻¹(x) = ................": the place for the answer.
            (#"(?m)^[^\n=]{0,14}=\s*(?:[_…]{2,}|\.{3,}|…)[^\n]*$"#, ""), (#"[_…]{2,}|\.{3,}"#, " "),
            // One part letter in the middle of it is only a label (more than one is more than one question: `GraphQuestions` has seen to that).
            (#"(?<=[.)\dx²³]) \((?:a|i)\) (?=[A-Z][a-z]+)"#, ". "),
            // "f : x → 3x − 4" says what f(x) is.
            (#"\b([a-zA-Z]) ?: ?([a-zθ]) ?→ ?"#, "$1($2) = "),
            // Two functions set side by side with nothing between them.
            (#"(?<=[\w)²³]) +(?=[a-z] ?\([a-zθ]\) ?= )"#, ", "),
        ]
        // L₂ read as L squared, in a question with an L₁.
        if text.contains("²") || text.contains("¹"), has(#"(?<![a-z])l ?[1₁¹](?![\d.])"#, text) {
            text = text.replacingOccurrences(of: #"(?<![A-Za-z])([Ll])²"#, with: "$12", options: .regularExpression).replacingOccurrences(of: #"(?<![A-Za-z])([Ll])¹"#, with: "$11", options: .regularExpression)
        }
        for (pattern, to) in tidied { text = text.replacingOccurrences(of: pattern, with: to, options: [.regularExpression, .caseInsensitive]) }
        // (That comma isn't wanted after a word: "given that, f(x) = …" reads the same either way.)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// How the answer is to be given and what its letters are, taken out of the text. Nil where it asks for something not known here.
    static func notes(_ text: inout String) -> Notes? {
        var notes = Notes()
        notes.usesDecimals = has(#"\d\.\d"#, text)
        // "where a, b and c are integers", "a and b are positive constants".
        let letters = #"((?:[a-zA-Z](?:, ?| and | or |, and )?){1,5})"#
        let kind = #"(?:all )?(?:an? )?((?:positive |negative |non-zero |real |rational |different )*)(?:integers?|constants?|whole numbers?|numbers?|fractions?|prime numbers?)(?: to be (?:found|determined))?"#
        // (Not the d of "6x + d, c and d are constants".)
        let said = #"(?:,? ?(?:\(|\b)(?:where|and|such that|given that)?\s*(?:the )?(?<![a-z])(?<![-+*/^=×÷(])(?<![-+*/^=×÷(] )"# + letters + #"\s*(?:is|are) "# + kind + #"\)?(?=[.,;)?\n]|\s*$| ?(?:find|work out))\.?)"#
        while let found = groups(said, in: text) {
            guard !found[2].lowercased().contains("negative") else { return nil }
            if found[2].lowercased().contains("positive") { notes.positive.formUnion(found[1].filter { $0.isLetter }.map(String.init).filter { $0.count == 1 && !"nd".contains($0) || found[1].count == 1 }) }
            text = text.replacingOccurrences(of: found[0], with: ". ")
        }
        for found in every(#"(?:,? ?(?:where|and|given that|with))? ?(?<![\w(])([a-zA-Z]) ?> ?0(?!\.?\d)"#, in: text) where !"xy".contains(found[1]) {
            notes.positive.insert(found[1])
            text = text.replacingOccurrences(of: found[0], with: " ")
        }
        if let found = groups(#"[,.]? ?(?:and )?(?:state|say|determine|write down|decide)(?: also)? (?:whether|if) (?:it|this|the (?:turning )?point)(?: point)? is an? (?:maximum|minimum)(?: point)? or (?:an? )?(?:maximum|minimum)(?: point)?\b\.?"#, in: text) {
            notes.saysWhichTurn = true
            text = text.replacingOccurrences(of: found[0], with: ". ")
        }
        if text.hasSuffix(". True or false.") { notes.isTrueOrFalse = true; text = String(text.dropLast(15)) }
        // (Exact answers keep their π.)
        if let found = groups(#"[,.]? ?\b(?:give|leave|write) your (?:final )?answers? (?:in terms of|as a multiple of) (?:π|pi)\b\.?|[,.]? ?\b(?:give|leave|write) your (?:final )?answers? (?:in terms of|as a multiple of) π\.?"#, in: text) { text = text.replacingOccurrences(of: found[0], with: ". ") }
        // Rounded.
        let count = #"(\d|one|two|three|four)"#
        let rounding = #",? ?(?:(?:give|giving|write|round|leave)(?: each)?(?: of)?(?: your| the)? (?:final )?(?:answers?|values?|coordinates?|solutions?)?(?: as a decimal)? ?|each )?(?:correct |rounded |accurate )?to (?:the nearest (?:whole number|integer)|"# + count
            + #" ?(decimal places?|d\.? ?p\.?|significant figures?|s\.? ?f\.?))\.?"#
        if let found = groups(rounding, in: text) {
            if found[1].isEmpty { notes.places = 0 } else {
                let number = Int(found[1]) ?? ["one": 1, "two": 2, "three": 3, "four": 4][found[1].lowercased()] ?? 0
                if found[2].lowercased().hasPrefix("d") { notes.places = number } else { notes.figures = number }
            }
            text = text.replacingOccurrences(of: found[0], with: ". ")
            guard groups(rounding, in: text) == nil else { return nil }
        }
        for found in every(#"(?:,? ?(?:where|and|given that|with))? ?(?<![\w(])([a-zA-Z]) ?< ?0(?!\.?\d)"#, in: text) where !"xy".contains(found[1]) {
            notes.negative.insert(found[1])
            text = text.replacingOccurrences(of: found[0], with: " ")
        }
        for found in every(#",? ?(?:(?:where|and|given that) )?(?<![A-Za-z])((?-i:[a-wz])) is (?:always )?(positive|negative)\b(?! (?:int|num|con|whole))"#, in: text) {
            if found[2].lowercased() == "positive" { notes.positive.insert(found[1]) } else { notes.negative.insert(found[1]) }
            text = text.replacingOccurrences(of: found[0], with: " ")
        }
        // "Give your answer in the form …", "in the form …".
        let answer = #"(?:,? ?(?:\b(?:give|giving|write|writing|leave|leaving|express|expressing|state|stating)\b)(?: each)?(?: of)?(?: your| the)? (?:final )?(?:answers?|equation|solutions?|expression|it) )"#
        if let found = groups("(?:" + answer + #"|\b)(?:in|into|using) (?:the |its )?form (?:of )?(\(?[^.?;\n]*?)(?= ?(?:[.?;\n]|, where|,? ?where|$))"#, in: text) {
            notes.form = found[1].trimmingCharacters(in: .whitespaces)
            text = text.replacingOccurrences(of: found[0], with: " ")
        }
        let simplest = answer + #"?(?:as simply as possible|in (?:its |their |the )?(?:simplest|lowest) (?:surd |exact |possible )?(?:form|terms)|as an? (?:simplified |exact )?(?:surd|fraction|coordinates?|coordinate pair|single number|exact value)(?: in (?:its )?(?:simplest|lowest) (?:form|terms))?|in (?:exact|surd) form|as an? (?:exact )?(?:integer|whole number))\.?"#
        if let found = groups(simplest, in: text) {
            notes.asSurd = has("surd|exact", found[0])
            text = text.replacingOccurrences(of: found[0], with: " ")
        }
        if let found = groups(answer + #"?as a decimal\.?"#, in: text) { notes.asDecimal = true; text = text.replacingOccurrences(of: found[0], with: " ") }
        return notes
    }

    /// The names of the functions a question says something about: f, g and h, and any it defines.
    static func functionNames(in text: String) -> Set<Character> {
        var names: Set<Character> = ["f", "g", "h"]
        // (A small letter: E(X) and P(A) are chances and averages.)
        for found in every(#"(?<![A-Za-z])((?-i:[a-z])) ?\( ?((?-i:[a-zθ])) ?\) ?="#, in: text) { if let name = found[1].first { names.insert(name) } }
        return names
    }

    static func sentences(_ text: String, functions: Set<Character>) -> [[Token]] {
        var text = text
        // A line that starts with a capital starts a sentence, whether or not the one before it had its full stop.
        // So do these words, where the lines have run together.
        let starts = #"(?:The|Find|Work|Write|Calculate|Show|State|Given|Hence|Give|Here|Determine|Prove|Describe|Explain|Solve|It|What|Which|Where|Does|Is|Are)\b"#
        text = text.replacingOccurrences(of: #"(?<=[\w)²³])\s*\n\s*(?=[A-Z][a-z]+\b|[A-Z] (?:is|has|passes|goes|lies|crosses|meets|intersects|cuts) )"#, with: ".\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?<=[A-Za-z\d)²³]) (?="# + starts + ")", with: ". ", options: .regularExpression)
        for (pattern, to) in phrases { text = text.replacingOccurrences(of: pattern, with: to, options: [.regularExpression, .caseInsensitive]) }
        var all: [[Token]] = [], current: [Token] = []
        func close() { if !current.isEmpty { all.append(current) }; current = [] }
        for token in tokens(text, functions: functions) {
            switch token {
            case .stop: close()
            // "Find an expression for fg(x) and hence solve …": two instructions.
            case .word("qsolve"), .word("qask"):
                if current.count > 2, current.last == .word("and"), current.first == .word("qask") { current.removeLast() }
                close(); current = [token]
            // "Write down the number of roots of …" is the one question.
            case .word("howmany") where current == [.word("qask")]: current = [token]
            // An instruction starts a sentence of its own, wherever it comes; so does what an instruction is subject to.
            case .word(let word) where ["qask", "qsolve", "qwhere", "qwhether", "howmany"].contains(word): close(); current = [token]
            case .word(let word) where ["given", "if", "when", "such", "where"].contains(word): close()
            case .word(let word) where dropped.contains(word): break
            case .word("and") where current.isEmpty: break
            default: current.append(token)
            }
        }
        close()
        return all
    }

    private static func tokens(_ text: String, functions: Set<Character>) -> [Token] {
        let c = Array(text), n = c.count
        var out: [Token] = []
        func isLetter(_ j: Int) -> Bool { j >= 0 && j < n && (c[j].isASCII && c[j].isLetter || c[j] == "θ") }
        func isDigit(_ j: Int) -> Bool { j >= 0 && j < n && c[j].isASCII && c[j].isNumber }
        func word(_ j: Int) -> String { var k = j; while isLetter(k) { k += 1 }; return j < k ? String(c[j..<k]) : "" }
        func skip(_ j: Int) -> Int { var k = j; while k < n, c[k] == " " || c[k] == "\n" { k += 1 }; return k }
        func before(_ j: Int) -> Character? { var k = j - 1; while k >= 0, c[k] == " " { k -= 1 }; return k >= 0 ? c[k] : nil }
        let signs = Set("+-*/^(=√∛×÷·<>≤≥")
        /// "a line": not the letter a.
        func isArticle(_ j: Int) -> Bool {
            guard c[j] == "a" || c[j] == "A", word(j).count == 1, j + 1 < n, c[j + 1] == " " else { return false }
            let next = word(skip(j + 1)).lowercased()
            guard next.count >= 2, !maths.contains(next), !(next.allSatisfy { functions.contains($0) }) else { return false }
            var stops: Set<String> = ["and", "or", "is", "in", "such", "for", "when", "if", "given", "so", "as", "from", "to", "by", "are", "where", "satisfies", "satisfying", "that", "which", "interms", "qask", "on", "at", "with",
                                      "of", "does", "could", "can", "must", "to"]
            if c[j] == "A" { stops.formUnion(["has", "have", "meets", "through", "joining", "perpendicular", "parallel"]) }
            return !stops.contains(next)
        }
        /// Letters that belong to maths though there are two or more of them: sin, mx, fg before a bracket.
        func isMaths(_ word: String, _ j: Int) -> Bool {
            let lower = word.lowercased()
            if maths.contains(lower) { return true }
            let end = j + word.count, next = skip(end) < n ? c[skip(end)] : " "
            if word.allSatisfy({ functions.contains($0) }), "(^⁻)∘".contains(next) || (before(j) == "(" && next == ")") { return true }
            guard word.count <= 3, word == lower else { return false }
            if isDigit(j - 1) { return true }
            if let last = before(j), signs.contains(last), !(last == "-" && c[j - 1] == " " && short.contains(lower)) || last == "=" { return !["qask"].contains(lower) && (!short.contains(lower) || next == "+" || next == "=" || next == "-") }
            return !short.contains(lower) && "+=^²³*/-".contains(next)
        }
        func startsMaths(_ j: Int) -> Bool { isDigit(j) || "+-(√∛|∞≤≥<>".contains(c[j]) || (c[j] == "." && isDigit(j + 1)) }
        /// The maths from here on, and where it ends.
        func run(_ start: Int) -> (String, Int) {
            var j = start, depth = 0, text = ""
            func last() -> Character? { text.last { $0 != " " } }
            while j < n {
                let ch = c[j]
                if ch == "\n" {
                    let next = skip(j)
                    guard depth > 0 || last().map({ signs.contains($0) && $0 != ")" }) == true || (next < n && "+-=*/×÷".contains(c[next])) else { break }
                    text += " "; j += 1
                } else if ch == " " {
                    text += " "; j += 1
                } else if isLetter(j) {
                    let letters = word(j)
                    if letters.count == 1 {
                        if depth == 0, isArticle(j) { break }
                        // A capital with nothing to join it to what's before is the name of something else.
                        if depth == 0, c[j].isUppercase, !text.isEmpty, let last = last(), !signs.contains(last), c[j - 1] == " " || c[j - 1] == "\n" { break }
                        text.append(ch); j += 1
                    } else if isMaths(letters, j) || (depth > 0 && letters.count <= 2 && letters.lowercased() == letters && !short.contains(letters)) {
                        text += letters; j += letters.count
                    } else { break }
                } else if isDigit(j) || (ch == "." && isDigit(j + 1)) {
                    // Two numbers with only a space between them aren't one piece of maths.
                    if depth == 0, let last = last(), last.isNumber, last.isASCII, c[j - 1] == " " || c[j - 1] == "\n" { break }
                    while isDigit(j) || (j < n && c[j] == "." && isDigit(j + 1)) { text.append(c[j]); j += 1 }
                } else if ch == "(" || ch == "[" {
                    // Two points side by side: (1, 2) (3, 4).
                    if depth == 0, last() == ")", text.contains(",") { break }
                    depth += 1; text.append("("); j += 1
                } else if ch == ")" || ch == "]" {
                    guard depth > 0 else { break }
                    depth -= 1; text.append(")"); j += 1
                } else if ch == "," {
                    guard depth > 0 else { break }
                    text.append(ch); j += 1
                } else if "+-*/^=√∛×÷·≤≥<>²³⁴⁵⁰¹⁶⁷⁸⁹⁻ⁿˣ|°π∘%'≠≡₀₁₂₃₄₅₆₇₈₉ₙ₊".contains(ch) {
                    text.append(ch); j += 1
                } else { break }
            }
            return (text.trimmingCharacters(in: .whitespaces), j)
        }
        var i = 0
        while i < n {
            let ch = c[i]
            if ch == " " || ch == "\n" || ch == "," || ch == "\"" || ch == "'" { i += 1; continue }
            if ch == "." && !isDigit(i + 1) || ch == "?" || ch == ";" || ch == "!" { out.append(.stop); i += 1; continue }
            if ch == ":" { if let last = before(i), last.isLetter, i + 1 < n, c[i + 1] == " " || c[i + 1] == "\n" { i += 1; continue }; out.append(.word(":")); i += 1; continue }
            if isLetter(i) {
                let letters = word(i), end = i + letters.count
                // x-axis and the like stay in one piece.
                if letters.count == 1, "xyXY".contains(ch), end < n, c[end] == "-", ["axis", "coordinate", "intercept", "value"].contains(word(end + 1)) {
                    out.append(.word(letters.lowercased() + "-" + word(end + 1))); i = end + 1 + word(end + 1).count; continue
                }
                if letters.count == 1, isArticle(i) { i += 1; continue }
                let small = ["₁": "1", "₂": "2", "₃": "3", "₄": "4", "1": "1", "2": "2", "3": "3", "4": "4"]
                // L₁, l₂: a line's name.
                if letters.count == 1, "lL".contains(ch), end < n, let digit = small[String(c[end])], !isDigit(end + 1) { out.append(.name("L" + digit)); i = end + 1; continue }
                if letters == letters.uppercased(), letters.count <= 4, letters.allSatisfy(\.isASCII), !short.contains(letters.lowercased()) || letters.count == 1 {
                    let next = skip(end), follows = next < n ? c[next] : " "
                    // A capital is what something's called, unless it's a point's, "A(2, 3)", or has a sign after it.
                    if letters.count > 1 && !(isMaths(letters, i)) || !("(".contains(follows) || "=+*/^²³".contains(follows) || (follows == "-" && next == end)) {
                        out.append(.name(letters)); i = end; continue
                    }
                }
                if letters.count >= 2, !isMaths(letters, i) {
                    var whole = letters.lowercased(), stop = end
                    while stop + 1 < n, c[stop] == "-", word(stop + 1).count >= 2 { whole += "-" + word(stop + 1).lowercased(); stop += 1 + word(stop + 1).count }
                    out.append(.word(whole)); i = stop; continue
                }
            } else if !startsMaths(i), ch != "π", ch != "θ" {
                // Something that isn't a word or maths: whatever it is, it isn't understood.
                out.append(.word(String(ch))); i += 1; continue
            }
            let (text, end) = run(i)
            guard end > i, !text.isEmpty else { out.append(.word(String(ch))); i += 1; continue }
            out.append(.maths(text)); i = end
        }
        return out
    }
}
