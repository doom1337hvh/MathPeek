import Foundation

/// Geometry asked in words alone: shapes and solids from their measurements, triangles, polygons,
/// similar shapes, vectors. Each kind crosses out the words it has understood, and answers only
/// when nothing that says something is left: a number, a condition or a second question that isn't
/// accounted for means no answer.
enum Geometry {
    private static let known = Memo<Problem?>()

    /// (Angles in degrees, whatever the calculator is set to: a triangle's always are.)
    static func problem(_ input: String) -> Problem? { known.value(for: input) { MathSettings.$angles.withValue(.degrees) { read(input) } } }

    /// One of these is in every question answered here.
    private static let signs = ["triang", "minute hand", "model ", "hour hand", "a frame", "a border", "a path", "circ", "sector", "cylind", "cone", "conical", "spher", "cube", "cuboid", "prism", "pyramid", "rectang", "square", "trapezi",
                                "parallelogram", "rhombus", "kite", "gon", "quadrilateral", "similar", "enlarge", "scale", "ladder", "elevation", "depression", "hypotenuse",
                                "vector", "magnitude", "north", "south", "east", "west", "bearing", "ring", "sine rule", "/sin", "/ sin", "bc cos", "bccos", "sin a", "pythagoras", "a² + b²", "a^2 + b^2", "a²+b²", "distance between", "line segment", "line joining", "wheel", "pizza", "photo", "string", "ramp", "horizontal", "angles of", "angles in", "angles are", "angles around", "angles round", "at a point", "at the point", "around a point", "round a point", "angles at", "angles on", "one angle", "screen", "field", "garden", "poster", "page", "paper", "flag", "pitch", "chord", "shadow", "climb", " hill", "straight line", "interior angle", "exterior angle", "mapped", "translat", " map", "model", "tank", " box", "container", "block", "pool", "roller", "tyre", "drawing", "∆", "△", "Δ"]

    private static func read(_ input: String) -> Problem? {
        guard input.count <= 900 else { return nil }
        let lower = input.lowercased()
        var found: Problem?
        if signs.contains(where: { lower.contains($0) }) || (lower.contains("ngle ") && GeometryWords.namesAngle(input)), let words = GeometryWords(input) {
            let kinds: [(GeometryWords) -> Problem?] = [GeometryAlgebra.problem, GeometryShapes.problem, GeometryTriangles.problem, GeometryPolygons.problem, GeometrySimilar.problem, GeometryBearings.problem, GeometryMixed.problem, GeometryInside.problem, GeometryJoined.problem, GeometryBoxes.problem, GeometryFigure.problem, GeometryLinked.problem]
            for kind in kinds {
                if let problem = kind(words) { found = problem; break }
            }
        }
        // (A floor's or a wall's cost needs no shape's name.)
        if found == nil, lower.contains("£") || lower.contains("cover") || lower.contains("cost") || lower.contains("tile") || lower.contains("slab"), let words = GeometryWords(input) { found = GeometryCosts.problem(words) }
        // (Vectors are pairs in brackets, often with no word that says so.)
        if found == nil, input.contains("("), let words = GeometryWords(input) { found = GeometryVectors.problem(words) }
        if found == nil { found = GeometryRatios.problem(input) }
        if found == nil { found = GeometryEquations.problem(input) }
        found?.text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return found
    }
}

/// What a length, an area or a volume is measured in.
struct GeometryUnit: Equatable {
    /// "cm", "litres": as it's written, without its power.
    var name: String
    /// How many powers of ten of a millimetre (or square or cubic millimetre) one is. Nil for inches, miles or plain "units".
    var tens: Int?
    /// 1 for a length, 2 for an area, 3 for a volume.
    var power: Int

    static let lengths: [String: Int] = ["mm": 0, "cm": 1, "m": 3, "km": 6]

    init?(_ name: String, power: Int = 1) {
        switch name.lowercased() {
        case "mm", "cm", "m", "km":
            self.name = name.lowercased()
            tens = Self.lengths[self.name].map { $0 * power }
            self.power = power
        case "ml": (self.name, tens, self.power) = ("ml", 3, 3)
        case "litre", "litres": (self.name, tens, self.power) = ("litres", 6, 3)
        case "inch", "inches": (self.name, tens, self.power) = ("inches", nil, power)
        case "foot", "feet", "ft": (self.name, tens, self.power) = ("feet", nil, power)
        case "mile", "miles": (self.name, tens, self.power) = ("miles", nil, power)
        case "yard", "yards": (self.name, tens, self.power) = ("yards", nil, power)
        case "unit", "units": (self.name, tens, self.power) = ("units", nil, power)
        default: return nil
        }
    }

    var isCapacity: Bool { name == "litres" || name == "ml" }
    var text: String { isCapacity || power == 1 ? name : name + (power == 2 ? "²" : "³") }
    /// The same unit for a length, an area or a volume: cm for cm².
    func raised(_ power: Int) -> GeometryUnit? { isCapacity ? nil : GeometryUnit(name, power: power) }
}

/// A size worked out: exact while it can be, and as a decimal.
struct GeometryValue {
    var exact: Expr
    var size: Double

    init?(_ expr: Expr) {
        let tidy = Simplify.run(expr)
        guard let size = tidy.evaluate(), size.isFinite else { return nil }
        exact = tidy
        self.size = size
        // A decimal that is only a whole number with rounding noise on it.
        if case .number(.real) = tidy, abs(size - size.rounded()) < 1e-9 * max(1, abs(size)), abs(size) < 1e12 { exact = .integer(Int(size.rounded())); self.size = size.rounded() }
    }

    init?(decimal size: Double) {
        guard size.isFinite else { return nil }
        self.init(.number(.real(Double(String(format: "%.13g", size)) ?? size)))
    }

    /// Whether the exact form is one a person would write: 40, 1/3, 25π, 3√5, 10 + 5π.
    var isNeat: Bool {
        func isRoot(_ expr: Expr) -> Bool {
            if case .power(let base, let exponent) = expr, exponent == .half, let n = base.number?.rational, n.isInteger, n.numerator > 0 { return true }
            return false
        }
        func isTerm(_ expr: Expr) -> Bool {
            switch expr {
            case .number(.exact), .constant(.pi): return true
            case .power: return isRoot(expr)
            case .multiply(let parts):
                return parts.allSatisfy { if case .number(.exact) = $0 { true } else { $0 == .pi || isRoot($0) } } && parts.count <= 3
            default: return false
            }
        }
        if case .add(let parts) = exact { return parts.count <= 3 && parts.allSatisfy(isTerm) }
        return isTerm(exact)
    }

    var hasPi: Bool { Self.hasPi(exact) }

    private static func hasPi(_ expr: Expr) -> Bool {
        switch expr {
        case .constant(.pi): true
        case .add(let parts), .multiply(let parts): parts.contains(where: hasPi)
        case .power(let base, let exponent): hasPi(base) || hasPi(exponent)
        case .function(_, let inside): hasPi(inside)
        default: false
        }
    }

    var hasRoot: Bool {
        func look(_ expr: Expr) -> Bool {
            switch expr {
            case .power(_, let exponent): exponent.number?.rational?.isInteger == false
            case .add(let parts), .multiply(let parts): parts.contains(where: look)
            default: false
            }
        }
        return look(exact)
    }

    /// The exact form with fractions that end written as decimals: 12.25π, not 49π/4.
    /// (With a root beside it the fraction stays: √91/2.)
    var written: Expr { hasRoot ? exact : Self.decimals(exact) }

    private static func decimals(_ expr: Expr) -> Expr {
        switch expr {
        case .number(.exact(let value)) where !value.isInteger:
            var bottom = value.denominator
            while bottom % 2 == 0 { bottom /= 2 }
            while bottom % 5 == 0 { bottom /= 5 }
            let size = value.double
            return bottom == 1 && abs(size * 10000 - (size * 10000).rounded()) < 1e-7 ? .number(.real(size)) : expr
        case .add(let parts): return .add(parts.map(decimals))
        case .multiply(let parts): return .multiply(parts.map(decimals))
        default: return expr
        }
    }

    /// Whether it's a whole number or a decimal that stops, with nothing more to say of its size.
    var ends: Bool {
        guard case .number(let value) = written else { return false }
        return value.rational?.isInteger ?? true
    }

    /// For the middle of a sum: 5, 2.5, (25π), 4.3702… where it goes on.
    var inSum: String {
        guard isNeat else { return Self.short(size) }
        let text = Format.text(written).replacingOccurrences(of: "/", with: "∕")
        if case .number(let value) = written, value.rational?.isInteger ?? true { return text }
        if case .constant = exact { return text }
        return "(\(text))"
    }

    static func short(_ size: Double) -> String {
        let text = String(format: "%.5g", size)
        guard let near = Double(text), abs(near - size) > 1e-9 * max(1, abs(size)) else { return Format.decimal(size) }
        return (text.contains("e") ? Format.decimal(near) : text).replacingOccurrences(of: "-", with: "−") + "…"
    }
}

/// A whole number or fraction, kept exact. A sum too big to hold comes to nothing that passes a check, rather than to something wrong.
struct GeometryExact: Comparable {
    let rational: Rational?

    init(_ rational: Rational?) { self.rational = rational }
    init(_ whole: Int) { rational = Rational(whole) }
    static func parse(_ text: String) -> GeometryExact? { Rational.parse(text).map { GeometryExact($0) } }

    var double: Double { rational?.double ?? .nan }
    var isInteger: Bool { rational?.isInteger ?? false }
    var numerator: Int { rational?.numerator ?? 0 }
    var expr: Expr { rational.map { .number(.exact($0)) } ?? .number(.real(.nan)) }

    private static func both(_ a: GeometryExact, _ b: GeometryExact, _ join: (Rational, Rational) -> Rational?) -> GeometryExact {
        guard let x = a.rational, let y = b.rational else { return GeometryExact(nil) }
        return GeometryExact(join(x, y))
    }
    static func + (a: GeometryExact, b: GeometryExact) -> GeometryExact { both(a, b) { $0 + $1 } }
    static func - (a: GeometryExact, b: GeometryExact) -> GeometryExact { both(a, b) { $0 - $1 } }
    static func * (a: GeometryExact, b: GeometryExact) -> GeometryExact { both(a, b) { $0 * $1 } }
    static func / (a: GeometryExact, b: GeometryExact) -> GeometryExact { both(a, b) { $1.isZero ? nil : $0 / $1 } }
    static func < (a: GeometryExact, b: GeometryExact) -> Bool { a.double < b.double }
}

/// How the answer is to be written.
struct GeometryForm {
    var places: Int?
    var figures: Int?
    /// "To the nearest metre": how many powers of ten of a millimetre a metre is.
    var nearestTens: Int?
    var said = ""
    /// "To the nearest gram": what the answer has to be in for that to be how it's rounded.
    var nearestIn: String?
    var unit: GeometryUnit?
    var inPi = false
    var asSurd = false
    var isExact = false
    /// The number to use for π, where the question gives one.
    var pi: Expr?

    var isRounded: Bool { places != nil || figures != nil || nearestTens != nil }

    /// The answer, its decimal value where it's exact, and the step that rounds it.
    func write(_ value: GeometryValue, unit: GeometryUnit?, suffix: String? = nil) -> (line: MathLine, approximation: String?, step: Step?)? {
        let suffix = suffix ?? unit?.text
        func line(_ expr: Expr) -> MathLine { MathLine(expr, suffix: suffix) }
        func also(_ text: String) -> String { "≈ " + text + (suffix.map { $0 == "°" ? $0 : " " + $0 } ?? "") }
        if inPi {
            guard value.isNeat, value.hasPi, !isRounded else { return nil }
            return (line(value.written), also(Format.decimal(value.size)), nil)
        }
        if asSurd || isExact {
            guard value.isNeat, !isRounded else { return nil }
            return (line(value.written), value.ends ? nil : also(Format.decimal(value.size)), nil)
        }
        if isRounded {
            guard value.size != 0 else { return (line(.zero), nil, nil) }
            var decimals: Int
            if let places { decimals = places }
            else if let figures {
                decimals = figures - 1 - Int(floor(log10(abs(value.size))))
                // (9.996 to 3 figures is 10.0: one more figure in front of the point.)
                let near = (abs(value.size) * pow(10, Double(decimals))).rounded(.toNearestOrAwayFromZero) / pow(10, Double(decimals))
                decimals = figures - 1 - Int(floor(log10(near) + 1e-12))
            }
            else if let nearestTens, let unit, unit.power == 1, let tens = unit.tens { decimals = tens - nearestTens }
            else { return nil }
            // A whole number is already as short as it gets.
            if let whole = value.exact.number?.integer, decimals >= 0 { return (line(.integer(whole)), nil, nil) }
            let scale = pow(10, Double(decimals))
            let near = (value.size * scale * (1 + 1e-13)).rounded(.toNearestOrAwayFromZero) / scale
            let text = String(format: "%.\(max(decimals, 0))f", near).replacingOccurrences(of: "-", with: "−")
            let step = Step("Round to \(said)", "", [MathLine(value.isNeat && value.size < 1e9 ? value.written : .number(.real(value.size)), .symbol(text), relation: "≈", suffix: suffix)])
            return (line(.symbol(text)), nil, step)
        }
        if value.isNeat {
            return (line(value.written), value.ends ? nil : also(Format.decimal(value.size)), nil)
        }
        return (line(.number(.real(value.size))), nil, nil)
    }
}

/// A question's words, crossed out as they're understood. A crossed-out piece leaves a bar, so that
/// what stood either side of it isn't read together.
struct GeometryWords {
    /// The whole question, made plain.
    let text: String
    private(set) var rest: String
    var form = GeometryForm()
    /// The answers to choose from, under "Circle your answer".
    private(set) var offered: [Double] = []

    init?(_ input: String) {
        var text = Self.plain(input)
        guard !text.isEmpty, Self.first(#"\b(?:prove|show that|explain|give (?:a |one |two |your )?reasons?|draw|sketch|construct|tick|criticis\w+|comment|describe|estimate|bounds?|error interval)\b"#, in: text) == nil else { return nil }
        // A part's own letter in front, and nothing that is two parts in one.
        text = text.replacingOccurrences(of: #"^(?:\d{1,2}[.)]? )?\(?(?:[a-h]|i{1,3}|iv|v)\) "#, with: "", options: .regularExpression)
        // (One label is the part's own, after what the whole question tells.)
        let label = #"(?<=[ .?])\((?:[a-h]|i{1,3}|iv|v)\) (?=(?-i:[A-Z]))"#
        if let parts = Patterns.expression(pattern: label)?.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)), parts == 1, Self.first(#"^\(?(?:[a-h]|i{1,3}|iv|v)\) "#, in: text, exactly: true) == nil { text = text.replacingOccurrences(of: label, with: "", options: .regularExpression) }
        guard Self.first(#"(?:^|[ .?])\((?:[a-h]|i{1,3}|iv|v)\) (?=[A-Z])"#, in: text, exactly: true) == nil else { return nil }
        self.text = text
        rest = text
        change(#"\b\#(Self.verb) (?=how (?:far|high|long|tall|deep|wide|many|much)\b)"#, to: "")
        readChoices()
        guard Self.first(#"\bcircle (?:the|your|one|two)\b|\bwhich (?:of|one)\b"#, in: rest) == nil else { return nil }
        readForm()
    }

    // MARK: Plain words

    private static func plain(_ input: String) -> String {
        // The page's margin and answer line aren't part of the question; but the answer line says what the answer is in.
        var lines: [String] = []
        for piece in input.components(separatedBy: "\n") {
            let line = piece.trimmingCharacters(in: .whitespaces)
            if line.range(of: #"^(?:do not(?: write)?.{0,20}|outside(?: the)?(?: box)?|the box|box|bo[:s]?|write|not drawn|accurately|turn over\b.*)$"#, options: [.regularExpression, .caseInsensitive]) != nil { continue }
            // ("Answer", or only the dots to write on, perhaps with a name in front and the marks after: "AC = ........ cm  (3)")
            if line.range(of: #"^(?:answer\b|(?:[A-Za-z]{1,3} ?[=:] ?)?(?:[._…·] ?){4,})"#, options: [.regularExpression, .caseInsensitive]) != nil {
                let ending = line.replacingOccurrences(of: #"\s*[\[(]\s*\d{1,2}\s*(?:marks?)?\s*[\])]\s*$"#, with: "", options: .regularExpression)
                if let unit = ending.range(of: #"(?<![A-Za-z])(?:mm|cm|km|m|litres)[²³23]?$"#, options: .regularExpression) { lines.append("Give your answer in \(ending[unit]).") }
                continue
            }
            lines.append(line)
        }
        // (Letters from another alphabet read for ones that look the same.)
        let alike: [Character: Character] = ["а": "a", "А": "A", "В": "B", "С": "C", "с": "c", "Е": "E", "е": "e", "Н": "H", "К": "K", "М": "M", "О": "O", "о": "o", "Р": "P", "р": "p", "Т": "T", "Х": "X", "х": "x", "у": "y", "п": "π", "П": "π", "л": "π"]
        var raw = String(lines.joined(separator: "\n").map { alike[$0] ?? $0 })
        for (from, to) in [("–", "-"), ("−", "-"), ("—", "-"), ("\u{00A0}", " "), ("\u{2009}", " "), ("\u{202F}", " "), ("\t", " "), ("’", "'"), ("‘", "'"), ("“", "\""), ("”", "\""),
                           ("²", "^2"), ("³", "^3"), ("º", "°"), ("˚", "°"), ("∆", " triangle "), ("△", " triangle "), ("Δ", " triangle "), ("∠", " angle "), ("∶", ":"), ("·", "."), ("\n", " ")] {
            raw = raw.replacingOccurrences(of: from, with: to)
        }
        let changes: [(String, String)] = [
            (#"\bpi\b"#, "π"), (#"\bcentimet(?:re|er)s?\b"#, "cm"), (#"\bmillimet(?:re|er)s?\b"#, "mm"), (#"\bkilomet(?:re|er)s?\b"#, "km"), (#"\bmet(?:re|er)s?\b"#, "m"),
            (#"\bmillilit(?:re|er)s?\b"#, "ml"), (#"\blit(?:er|re)s?\b"#, "litres"), (#"\bcenter\b"#, "centre"),
            (#"\b(?:square|sq\.?) (mm|cm|km|m)\b"#, "$1^2"), (#"\bcubic (mm|cm|km|m)\b"#, "$1^3"), (#"\b(mm|cm|km|m) ?squared\b"#, "$1^2"), (#"\b(mm|cm|km|m) ?cubed\b"#, "$1^3"),
            (#"(?<=[\d ])(mm|cm|km|m)([23])\b"#, "$1^$2"), (#"\b(mm|cm|km|m) \^"#, "$1^"), (#"\^\(([23])\)"#, "^$1"), (#"(?<=\d) ?degrees\b"#, "°"), (#"(?<=\d) °"#, "°"),
            // 45 000 and 45,000 are one number.
            (#"(?<![\d.,])(\d{1,3})[ ,](\d{3})[ ,](\d{3})(?![\d])"#, "$1$2$3"), (#"(?<![\d.,])(\d{1,3})[ ,](\d{3})(?![\d])"#, "$1$2"),
            // Marks, and what pages say round their questions.
            (#"\[ ?\d+ ?(?:marks?)? ?\]|\(\d+ marks?\)|(?<=[.?]) ?\(\d\)(?= |$)|\(total for question[^)]*\)"#, " "),
            (#"\b(?:the )?(?:diagram|figure|shape|picture)s? (?:is |are )?not (?:drawn )?(?:accurately|to scale)(?: drawn)?\b|\bnot (?:drawn )?(?:accurately drawn|accurately|to scale)\b"#, " "),
            (#"\b(?:you must )?show (?:all )?(?:of )?(?:your|each stage of your) working(?: out)?(?: clearly)?\b|\byou (?:may|can|should|must) use (?:a|your) calculator\b|\buse the π (?:button|key) on your calculator\b|\bdo not use a calculator\b"#, " "),
            // A formula quoted from the front of the paper, for a solid whose formula is known here.
            (#"(?:the )?(?:curved |total )*(?:surface area|volume) of (?:a |the )?(?:sphere|cone) ?(?:=|is|:) ?[\d/⅓ ×x*()]*π ?r[\^\dhl×x* ]*?(?:,? ?\(?where r is the radius(?: and [hl] is the (?:perpendicular |vertical |slant )*height)?(?: of the (?:cone|sphere))?\)?)?(?:\.|,|;|(?= [A-Z]))"#, " "),
            (#"¦+"#, " "), (#"^\s*(?:question|q) ?\d{1,2}[.:)]? "#, ""), (#"^\s*\d{1,2}[.)] (?=[A-Z])"#, ""), (#"^\s*\d{1,2} (?=[A-Z])"#, ""), (#"(?:\banswer:? ?)?(?:[_…]{2,}|\.{4,}|(?:\. ){4,}) ?(mm|cm|km|m|litres)(\^[23])?(?![A-Za-z\d^])"#, ". Give your answer in $1$2."), (#"[_…]+|\.{3,}"#, " "), (#"\s+"#, " "),
        ]
        for (pattern, new) in changes { raw = raw.replacingOccurrences(of: pattern, with: new, options: [.regularExpression, .caseInsensitive]) }
        return raw.trimmingCharacters(in: .whitespaces)
    }

    // MARK: Crossing out

    private static func first(_ pattern: String, in text: String, exactly: Bool = false) -> NSTextCheckingResult? {
        Patterns.expression(pattern: pattern, options: exactly ? [] : [.caseInsensitive])?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func groups(_ match: NSTextCheckingResult, in text: String) -> [String] {
        (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    /// The first place the pattern is found, crossed out. (Capitals where only they will do: `(?-i:[A-Z])`.)
    mutating func take(_ pattern: String) -> [String]? {
        guard let match = Self.first(pattern, in: rest), let range = Range(match.range, in: rest) else { return nil }
        let found = Self.groups(match, in: rest)
        rest.replaceSubrange(range, with: " | ")
        rest = rest.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return found
    }

    /// Every place, crossed out one after another.
    mutating func takeAll(_ pattern: String) -> [[String]] {
        var all: [[String]] = []
        while all.count < 12, let found = take(pattern) { all.append(found) }
        return all
    }

    /// Words changed for plainer ones, throughout.
    mutating func change(_ pattern: String, to new: String) {
        rest = rest.replacingOccurrences(of: pattern, with: new, options: [.regularExpression, .caseInsensitive])
    }

    /// The same question with something said again in plainer words.
    func adding(_ words: String) -> GeometryWords { var more = self; more.rest += words; return more }

    func has(_ pattern: String) -> Bool { Self.first(pattern, in: rest) != nil }
    func said(_ pattern: String) -> Bool { Self.first(pattern, in: text) != nil }
    func groups(_ pattern: String) -> [String]? { Self.first(pattern, in: rest).map { Self.groups($0, in: rest) } }

    /// Words that carry nothing a question's answer depends on.
    /// "Angle ABC": by its three letters, with or without a triangle named.
    static func namesAngle(_ input: String) -> Bool { first(#"(?-i:[Aa]ngle [A-Z]{3}\b)"#, in: input) != nil }

    private static let filler: Set<String> = ["a", "an", "the", "this", "that", "these", "which", "it", "its", "it's", "is", "are", "was", "has", "have", "having", "with", "and", "of", "to", "in", "on", "for",
                                              "here", "there", "be", "as", "where", "shown", "diagram", "shows", "show", "below", "above", "correct", "give", "giving", "your", "answer", "answers", "given",
                                              "hence", "also", "then", "now", "so", "measuring", "measures", "measure", "whose", "write", "leave", "leaving", "express", "you", "i", "drawn", "working", "please",
                                              "exactly", "form", "at", "units", "include", "following"]

    /// Whether everything that says something has been crossed out: no digits, no sign, and no word but
    /// the ones above and those the asker knows of.
    func isUsedUp(_ allowed: String = "", line: Int = #line, file: String = #fileID) -> Bool {
        var left = rest
        if !allowed.isEmpty { left = left.replacingOccurrences(of: "\\b(?:\(allowed))\\b", with: " ", options: [.regularExpression, .caseInsensitive]) }
        guard left.range(of: #"[^A-Za-z '|.,;:?!()"-]"#, options: .regularExpression) == nil else { return false }
        for word in left.split(whereSeparator: { !$0.isLetter && $0 != "'" }) {
            if word.count == 1, word != "a", word != "A", word != "I" { return false }
            // ("A" is a point's name in the middle of a sentence.)
            guard Self.filler.contains(word.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "'"))) else { return false }
        }
        return true
    }

    // MARK: Measurements

    static let unitNames = "mm|cm|km|m|inches|inch|feet|foot|ft|yards|miles|mile|units|litres|ml"
    /// A number with its unit, in four groups: the number, a π, the unit, its power.
    static let quantity = #"(\d+(?:\.\d+)?(?:/\d+)?|\d*√\d+)( ?π)?(?: ?(\#(unitNames)|°)(\^[23])?(?![A-Za-z^\d]))?(?![\d.]*\d)"#

    /// A measurement read off those four groups.
    struct Measure {
        var value: GeometryValue
        var unit: GeometryUnit?
        var isAngle: Bool
    }

    static func measure(_ found: ArraySlice<String>) -> Measure? {
        let parts = Array(found)
        guard parts.count == 4, let number = Parser.expression(parts[0]) else { return nil }
        guard var exact = parts[0].contains("√") || parts[0].contains("/") ? number : Rational.parse(parts[0]).map({ Expr.number(.exact($0)) }) else { return nil }
        if !parts[1].isEmpty { exact = .multiply([exact, .pi]) }
        guard let value = GeometryValue(exact) else { return nil }
        if parts[2] == "°" { return parts[3].isEmpty ? Measure(value: value, unit: nil, isAngle: true) : nil }
        let power = parts[3].isEmpty ? 1 : (parts[3].hasSuffix("2") ? 2 : 3)
        guard parts[2].isEmpty || GeometryUnit(parts[2], power: power) != nil else { return nil }
        return Measure(value: value, unit: parts[2].isEmpty ? nil : GeometryUnit(parts[2], power: power), isAngle: false)
    }

    // MARK: Answers to choose from

    /// "Circle the volume … 40π 80π 200π 1600π": the row of answers at the end is taken off, to hold the answer to.
    private mutating func readChoices() {
        guard Self.first(#"\bcircle (?:the|your)\b"#, in: rest) != nil else { return }
        // Up to four at the end, all of one kind: "8 cm 40π 80π 200π 1600π" is a height and then the answers.
        let one = #"(?:^|(?<= ))(\d+(?:\.\d+)?(?:/\d+)?)(π)?( ?(?:mm|cm|km|m)(?:\^[23])?|°)?,?$"#
        var left = rest, found: [Double] = [], kind: String?
        while found.count < 4, let last = Self.first(one, in: left), let range = Range(last.range, in: left) {
            let parts = Self.groups(last, in: left), this = parts[2] + parts[3].trimmingCharacters(in: .whitespaces)
            guard kind == nil || kind == this, let size = Parser.expression(parts[1] + parts[2])?.evaluate() else { break }
            kind = this
            found.append(size)
            left = String(left[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        guard found.count >= 3 else { return }
        offered = found
        rest = left
        if kind?.contains("π") ?? false { form.inPi = true }
        change(#"\bcircle your answer\b\.?"#, to: " ")
        change(#"\bcircle (?=the\b)"#, to: "work out ")
    }

    /// Whether an answer is one of those to choose from, where there are some.
    func offers(_ size: Double) -> Bool { offered.isEmpty || offered.contains { abs($0 - size) < 1e-6 * max(1, abs(size)) } }

    // MARK: How to write the answer

    static let verb = #"(?:work out|calculate|find|determine|what is|what's|what will be|write down|state|evaluate|compute|give)"#

    private static let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5]

    private mutating func readForm() {
        if let found = take(#"\b(?:use|using|take|taking) (?:the value of |the value )?π(?: ?(?:=|as|to be|is|equal to) ?| )(\d\.\d+|22 ?/ ?7)(?! ?π)"#) {
            form.pi = found[1].contains("/") ? .fraction(22, 7) : Rational.parse(found[1]).map { .number(.exact($0)) }
        }
        if let found = take(#"\b(?:correct |rounded |accurate )*to (\d|one|two|three|four|five) (?:decimal places?|d\.? ?p\b\.?)"#), let n = Int(found[1]) ?? Self.counts[found[1].lowercased()] {
            form.places = n
            form.said = "\(n) decimal place\(n == 1 ? "" : "s")"
        } else if let found = take(#"\b(?:correct |rounded |accurate )*to (\d|one|two|three|four|five) (?:significant figures?|significant digits?|sig\.? ?figs?\.?|s\.? ?f\b\.?)"#), let n = Int(found[1]) ?? Self.counts[found[1].lowercased()] {
            form.figures = n
            form.said = "\(n) significant figure\(n == 1 ? "" : "s")"
        } else if let found = take(#"\b(?:correct |rounded |accurate )*to the nearest (whole number|integer|degree|tenth|hundredth|ten|hundred|thousand|1000|100|10|mm|cm|km|m)\b(?!\^)( of a (?:degree|cm|m)\b)?"#) {
            let name = found[1].lowercased()
            let places = ["whole number": 0, "integer": 0, "degree": 0, "tenth": 1, "hundredth": 2, "ten": -1, "10": -1, "hundred": -2, "100": -2, "thousand": -3, "1000": -3]
            if let n = places[name] { form.places = n } else { form.nearestTens = GeometryUnit.lengths[name] }
            form.said = "the nearest \(found[1])"
        }
        if !form.isRounded { readNearest() }
        if take(#"\bin terms of ?π|\bas a multiple of π|\bin the form [a-z]?π(?:,? where [a-z] is (?:an integer|a number|a constant))?"#) != nil { form.inPi = true }
        if take(#"\bas an? (?:simplified |exact )?surd\b|\bin (?:simplified |its simplest )?surd form\b|\bin the form [a-z]?√\(?(?:\d+|[a-z])\)?(?:,? where [a-z](?: and [a-z])? (?:is|are) (?:an |positive )?(?:integers?|prime|whole numbers?)(?: to be found)?)?"#) != nil { form.asSurd = true }
        if take(#"\b(?:(?:as|in|leave) )?(?:an )?exact (?:value|answer|form)\b(?! of (?:the )?(?:total |curved )*(?:surface )?(?:area|volume|perimeter|circumference)\b)|\bin exact form\b"#) != nil { form.isExact = true }
        _ = take(#"\bin (?:its|the|their) simplest(?: possible)? form\b|\bas simply as possible\b|\bto a (?:suitable|sensible|appropriate) degree of accuracy\b"#)
        if let found = take(#",? ?\b(?:answer |answers )?in (mm|cm|km|m|litres|ml)(\^[23])?(?![A-Za-z^\d])(?: and)?,?"#) { form.unit = GeometryUnit(found[1], power: found[2].isEmpty ? 1 : (found[2].hasSuffix("2") ? 2 : 3)) }
        if form.asSurd || form.isExact || form.inPi, form.isRounded { form.asSurd = false; form.inPi = false; form.isExact = false; form.places = nil; form.figures = nil; form.nearestTens = nil; rest += " both ways" }
    }

    /// "To the nearest litre", "to the nearest cm²", "to the nearest gram": a whole number of them.
    private mutating func readNearest() {
        guard let found = take(#"\b(?:correct |rounded |accurate )*to the nearest (?:whole )?(litres?|ml|(?:mm|cm|km|m)\^[23]|kg|kilograms?|grams?|g|seconds?|minutes?|hours?)(?![A-Za-z^\d])"#) else { return }
        let name = found[1].lowercased()
        form.places = 0
        form.said = "the nearest \(found[1].replacingOccurrences(of: "^2", with: "²").replacingOccurrences(of: "^3", with: "³"))"
        if name.hasPrefix("litre") || name == "ml" { form.unit = GeometryUnit(name == "ml" ? "ml" : "litres") }
        else if name.contains("^") { form.unit = GeometryUnit(String(name.dropLast(2)), power: name.hasSuffix("2") ? 2 : 3) }
        else { form.nearestIn = ["kilogram": "kg", "kilograms": "kg", "gram": "g", "grams": "g"][name] ?? (name.count > 2 && !name.hasSuffix("s") ? name + "s" : name) }
    }

    // MARK: The question it comes to

    /// The answer in the form asked for, with the working to it.
    func problem(_ question: String, _ value: GeometryValue, unit: GeometryUnit?, suffix: String? = nil, name: String? = nil, steps: [Step]) -> Problem? {
        var value = value, steps = steps
        if let pi = form.pi, value.hasPi {
            guard let size = GeometryUnits.replacing(value.exact, pi: Simplify.run(pi)).evaluate(), let new = GeometryValue(decimal: size) else { return nil }
            steps.append(Step("Use the value given for π", "", [MathLine(.symbol("π"), Simplify.run(pi))]))
            value = new
        }
        guard form.nearestIn == nil || form.nearestIn == suffix else { return nil }
        guard offers(value.size), let written = form.write(value, unit: unit, suffix: suffix) else { return nil }
        var line = written.line
        if let name { line = MathLine(.symbol(name), line.parts[0], suffix: line.suffix) }
        return Geometry.told(question, [line], approximation: written.approximation, steps + (written.step.map { [$0] } ?? []))
    }
}

extension Geometry {
    static func told(_ question: String, _ answers: [MathLine], approximation: String? = nil, _ steps: [Step]) -> Problem {
        var problem = Problem(kind: .worded(question: question, answers: answers), text: "", usesDecimals: false)
        problem.lead = steps
        problem.approximation = approximation
        return problem
    }
}
