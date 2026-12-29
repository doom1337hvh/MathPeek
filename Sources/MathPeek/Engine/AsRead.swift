import Foundation

/// A line as it was read off a page, put the way the same question is typed. Reading closes up the gaps round letters and
/// signs and opens others: "xcos 2x", "10tsin 30°", "Solvesin x", "andy= x+1", "f( − 3)", "1/(32)", "3 X 4". Whatever reads
/// the line after this, a sum picked out of it or a question in words, sees one way of writing it.
/// Each character keeps the place it had in the line, so that where a sum stands on the page is still known.
struct AsRead: Sendable {
    private(set) var text: [Character]
    /// The place in the line that each character came from.
    private(set) var from: [Int]

    private static let known = Memo<AsRead>()
    /// Stands where a line can be read two ways: nothing is made of a sum with it in (LineMender.unreadable, which the engine alone hasn't got).
    private static let unreadable: Character = "\u{FFFD}"

    static func evened(_ line: String) -> String {
        let text = String(read(line).text)
        // ("to 3s . f.": the gap read on the wrong side.)
        guard text.contains(" . ") else { return text }
        return text.replacingOccurrences(of: #"(?<=\d) ?([sd]) ?\. ?([fp])\b"#, with: " $1.$2", options: .regularExpression)
    }

    static func read(_ line: String) -> AsRead {
        known.value(for: line) {
            var read = AsRead(text: Array(line), from: Array(0..<line.count))
            read.even()
            return read
        }
    }

    /// The place in the line as it was handed over of a stretch of the evened one.
    func place(_ range: Range<Int>) -> Range<Int> {
        guard !range.isEmpty, range.upperBound <= from.count else { return range }
        return from[range.lowerBound]..<(from[range.upperBound - 1] + 1)
    }

    // MARK: Changing a line

    private mutating func insertSpace(at index: Int) {
        guard index > 0, index < text.count, text[index] != " ", text[index - 1] != " " else { return }
        text.insert(" ", at: index)
        from.insert(from[index], at: index)
    }

    private mutating func remove(_ range: Range<Int>) {
        text.removeSubrange(range)
        from.removeSubrange(range)
    }

    /// Goes over every match of a pattern from the last to the first, with the places of its groups (empty where a group has none).
    private mutating func each(_ pattern: String, _ change: (inout AsRead, [Range<Int>]) -> Void) {
        let line = String(text)
        guard let regex = Patterns.expression(pattern: pattern) else { return }
        for match in regex.matches(in: line, range: NSRange(line.startIndex..., in: line)).reversed() {
            let places = (0..<match.numberOfRanges).map { group -> Range<Int> in
                guard let range = Range(match.range(at: group), in: line) else { return 0..<0 }
                let start = line.distance(from: line.startIndex, to: range.lowerBound)
                return start..<(start + line.distance(from: range.lowerBound, to: range.upperBound))
            }
            change(&self, places)
        }
    }

    // MARK: Evening out

    private mutating func even() {
        guard text.count <= 600 else { return }
        takeOffMarks()
        spaceWords()
        if text.contains("−") || text.contains("+") { spaceSigns() }
        if text.contains(where: { "=<>≤≥".contains($0) }) { spaceEquals() }
        if text.contains("—") { each(#"(?<=[\w)²³°])\s?(—)\s?(?=[\w(√])"#) { $0.text[$1[1].lowerBound] = "−" } }
        closeBrackets()
        sameShapes()
        if text.contains(where: { "xX×".contains($0) }) { timesSigns() }
        if text.contains("(") { unbracket() }
        // "sin^2 x" is sin^2x, and "sin^2 (30)" sin^2(30).
        if text.contains("^") { each(#"(?<![A-Za-z])(?:sin|cos|tan|sec|cosec|cot)\^\d( )(?=[a-zθα-ω](?![A-Za-z]))"#) { $0.remove($1[1]) } }
        if text.contains("^") { each(#"(?:sin|cos|tan)\^(?:\d|\([-−]?\d\))( )(?=\([^()]*\)(?!\s*[/^]))"#) { $0.remove($1[1]) } }
        // "½/at2^2", "3^1/½": bits of a power or a fraction read twice over. A letter isn't followed by a number to a power, nor ½ by a bar.
        if text.contains("^") { each(#"(?<![A-Za-z\d])[a-z]{1,2}(\d)\^\d"#) { $0.text[$1[1].lowerBound] = Self.unreadable } }
        if text.contains("/") { each(#"\d\^\d/([½¼¾⅓⅔])|([½¼¾⅓⅔])/(?=[a-z])"#) { $0.text[max($1[1].lowerBound, $1[2].lowerBound)] = Self.unreadable } }
        // A closing brace with nothing that opened it is something else misread, up against the maths.
        if !text.contains("{") { each(#"(?:(?<=[=+−×÷(/])|(?<=[=+−×÷/] ))(\})(?=[\w(√π])"#) { $0.text[$1[1].lowerBound] = Self.unreadable } }
    }

    /// The marks a question is worth, and what's left of them where the edge of the area cut them, "(4".
    private mutating func takeOffMarks() {
        guard text.contains(where: { "([".contains($0) }) else { return }
        each(#"\s*[\[(]\s*\d{1,2}\s*marks?\s*[\])]\s*$"#) { $0.remove($1[0]) }
        each(#"^\s*\[\s*\d{1,2}\s*\]?\s*$"#) { $0.remove($1[0]) }
        guard text.lastIndex(of: "(") ?? -1 > text.lastIndex(of: ")") ?? -1 else { return }
        each(#"^\s*\(\s*\d{1,2}(?:\s*m[ark]{0,3}s?)?\s*$"#) { $0.remove($1[0]) }
        guard String(text).range(of: #"[A-Za-z]{4}"#, options: .regularExpression) != nil else { return }
        each(#"(?<=[\w°²³).?])(\s+\(\d{1,2}(?:\s*m[ark]{0,3}s?)?\s*)$"#) { $0.remove($1[1]) }
    }

    // MARK: Words and letters run together

    /// Function names, the longest first where one starts another.
    private static let functions = ["arcsin", "arccos", "arctan", "cosec", "sinh", "cosh", "tanh", "sin", "cos", "tan", "sec", "csc", "cot", "log", "ln"].map(Array.init)
    /// Instructions, and the words between one piece of maths and the next.
    private static let commands = ["differentiate", "factorise", "factorize", "integrate", "calculate", "evaluate", "simplify", "expand", "solve", "find"].map(Array.init)
    private static let joiners = ["where", "when", "that", "then", "and", "for", "of", "if", "at", "is"].map(Array.init)
    /// Words, and names of their own, that have a function's name inside them.
    private static let notFunctions: Set<String> = [
        "bisect", "octant", "mutant", "extant", "botany", "scott", "stank",
        "asin", "acos", "atan", "asinh", "acosh", "atanh", "cotan", "coth", "sech", "csch", "arcsinh", "arccosh", "arctanh", "arcsec", "arccot", "arccosec",
        "basin", "resin", "rosin", "blog", "clog", "flog", "slog", "vlog", "kiln", "titan", "satan", "stan", "scot", "ascot", "insect", "tacos", "locos", "ecos",
        "msec", "nsec", "usec", "psec", "octan", "costa", "costar", "tansy",
    ]
    /// Other words a function's name is run on to: "Work outsin 1.2", "terms ofcos 2x", "Expresscos^2x".
    private static let leads = ["approximate", "estimate", "express", "form", "given", "using", "terms", "value", "out", "use"].map(Array.init)
    private static let notJoined: Set<String> = ["form", "fora", "ford", "fore", "fort", "fork", "atm", "finds", "findr", "solver", "solved", "solves", "expands", "thens", "thats"]
    /// Words too, unless an = comes next: "the subject oft = 3s + 2".
    private static let seldomJoined: Set<String> = ["off", "oft", "ofa", "ate", "ata", "ats", "ifs", "ism", "iss", "isn", "ist"]

    /// Letters integrals are done in.
    private static let variables = Set("xyztuvwrsθ")

    /// Whether a character can be the start of what a function is of: sin 2x, sin(x), sin²x, sin √x, sin −30°, sin θ.
    private func startsAngle(_ index: Int) -> Bool {
        var i = index
        while i < text.count, text[i] == " " { i += 1 }
        guard i < text.count else { return false }
        if text[i].isNumber || "(^√|π⁻".contains(text[i]) { return true }
        if "-−".contains(text[i]) { return i + 1 < text.count && (text[i + 1].isNumber || text[i + 1].isLetter || "(√".contains(text[i + 1])) }
        guard text[i].isLetter else { return false }
        var end = i
        while end < text.count, text[end].isLetter, text[end] != "π" { end += 1 }
        if end - i == 1 || (end - i == 3 && text[i + 1] == "d" && text.contains("∫")) { return true }
        // (sin xcos x: the letter with the next function run on to it. ln xdx.)
        return Self.cuts(in: Array(text[i..<end]).map(Self.lower), afterNumber: false, isIntegral: text.contains("∫")) != nil
    }

    private static func lower(_ character: Character) -> Character { character.isUppercase ? (character.lowercased().first ?? character) : character }

    /// Where a run of letters is to be parted if it's functions and letters run together, "xcos", "tsin", "mgcosθ", "sinxcosx", "xlnxdx". Nil if it's anything else.
    private static func cuts(in run: [Character], afterNumber: Bool, isIntegral: Bool) -> [Int]? {
        guard run.count >= 3, run.count <= 24, !notFunctions.contains(String(run)) else {
            // "xdx" at the end of an integral
            return nil
        }
        var cuts: [Int] = [], at = 0, names = 0, letters = 0
        while at < run.count {
            if let name = functions.first(where: { run[at...].starts(with: $0) }) {
                if at > 0 { cuts.append(at) }
                at += name.count
                names += 1
                letters = 0
                continue
            }
            // (dx at the end of an integral)
            if isIntegral, at + 2 == run.count, run[at] == "d", variables.contains(run[at + 1]), at > 0 {
                cuts.append(at)
                break
            }
            letters += 1
            // Before a function up to two letters multiply it (three after a number); after it there's one it's of.
            if letters > (names == 0 ? (afterNumber ? 3 : 2) : 2) { return nil }
            if names > 0, letters == 1, !"abcxyztuvwnkrpqθαβγφϕω".contains(run[at]) { return nil }
            at += 1
        }
        // (sin xy is of both letters: only what's before the next function can be two.)
        guard names > 0, !(names == 1 && letters > 1) else { return nil }
        return cuts
    }

    private mutating func spaceWords() {
        // (Every rule here needs letters against letters, or a number against them.)
        let isIntegral = text.contains("∫") || String(text).range(of: "ntegra") != nil
        var index = 0
        var hasCoefficients = false
        while index < text.count {
            guard text[index].isLetter, text[index] != "π" else { index += 1; continue }
            var end = index
            while end < text.count, text[end].isLetter, text[end] != "π" { end += 1 }
            let before = index > 0 ? text[index - 1] : " "
            var places = parted(index..<end, isIntegral: isIntegral)
            // What's hard up against the word on either side: "4and2x", "0for0°", "Expand(x + 1)", "Work out2^10".
            let word = Array(text[index..<end]).map(Self.lower)
            let isJoiner = Self.joiners.contains(word) || places.contains(where: { Self.joiners.contains(Array(word[..<($0 - index)])) })
            // ("of 7anda range", "12andangle A")
            if !isJoiner, word.count > 3, before.isNumber, word.starts(with: Array("and")) { places = [index, index + 3] }
            if isJoiner, before.isNumber || ")°%²³⁴".contains(before) { places.insert(index, at: 0) }
            // (dx after a power or a number: "5t^4dt".)
            if isIntegral, word.count == 2, word[0] == "d", Self.variables.contains(word[1]), before.isNumber || ")²³⁴⁵⁶⁷⁸⁹ˣ".contains(before) { places.insert(index, at: 0) }
            if end < text.count, text[end].isNumber || "(√∫−£".contains(text[end]), Self.joiners.contains(word) || Self.commands.contains(word) || word == Array("out"),
               text[end] != "−" || (end + 1 < text.count && (text[end + 1].isNumber || text[end + 1].isLetter)) { places.append(end) }
            if places.contains(where: { $0 > index && $0 < end }) { hasCoefficients = hasCoefficients || word.count <= 4 }
            for place in places.reversed() where place > 0 && place < text.count && text[place - 1] != " " {
                insertSpace(at: place)
                end += 1
            }
            index = end
        }
        // "asin x + bcos x": where another function has its letter run into it, the a is a letter too. (On its own, asin
        // is what calculators call the inverse.) An angle in degrees is what a sine is of, never an arcsine.
        if String(text).range(of: #"(?<![A-Za-z])a(?:sin|cos|tan)(?![A-Za-z]{2})"#, options: .regularExpression) != nil {
            let isLetter = hasCoefficients
            each(#"(?<![A-Za-z])a((?:sin|cos|tan))(?![A-Za-z]{2}|h)(?=[ (]?\d+(?:\.\d+)?\)?(°)?|)"#) { line, places in
                if isLetter || !places[2].isEmpty { line.insertSpace(at: places[1].lowerBound) }
            }
        }
    }

    /// Where a run of letters is to be parted, as places in the line.
    private func parted(_ run: Range<Int>, isIntegral: Bool) -> [Int] {
        guard run.count >= 3 else { return [] }
        let word = Array(text[run]).map(Self.lower)
        let after = run.upperBound
        let isAfterNumber = run.lowerBound > 0 && (text[run.lowerBound - 1].isNumber || "½¼¾)²³".contains(text[run.lowerBound - 1]))
        func isAngle(_ cuts: [Int]) -> Bool {
            // With nothing after its name the angle has to come next.
            Self.functions.contains(where: { word.suffix($0.count).elementsEqual($0) }) ? startsAngle(after) : true
        }
        if let cuts = Self.cuts(in: word, afterNumber: isAfterNumber, isIntegral: isIntegral), isAngle(cuts) { return cuts.map { run.lowerBound + $0 } }
        // An integral's dx on its letter: "xdx", "2udu".
        if isIntegral, word.count == 3, word[1] == "d", Self.variables.contains(word[2]) { return [run.lowerBound + 1] }
        guard !Self.notJoined.contains(String(word)) else { return [] }
        for front in Self.leads where word.count > front.count + 1 && word.starts(with: front) && Self.functions.contains(Array(word[front.count...])) && startsAngle(after) { return [run.lowerBound + front.count] }
        // An instruction or a joining word run into what comes after it.
        for front in Self.commands + Self.joiners where word.count > front.count && word.starts(with: front) {
            let rest = Array(word[front.count...]), cut = run.lowerBound + front.count
            if Self.functions.contains(where: { rest.starts(with: $0) }) {
                if Self.functions.contains(rest), startsAngle(after) { return [cut] }
                if let cuts = Self.cuts(in: rest, afterNumber: false, isIntegral: isIntegral), isAngle(cuts) { return [cut] + cuts.map { cut + $0 } }
                if rest.count >= 4, Self.functions.contains(Array(rest.dropLast())), "xyztθαβ".contains(rest.last!) { return [cut] }
            }
            // "60andthen"
            if front == Array("and"), [Array("then"), Array("find"), Array("hence"), Array("when"), Array("that")].contains(rest) { return [cut] }
            guard rest.count == 1, let letter = rest.first else { continue }
            var next = after
            while next < text.count, text[next] == " " { next += 1 }
            // "andy = x + 1", "ofy = x²", "Solvex^2 + …", "whenx_1", and at the end of what's said "forx".
            if next >= text.count { return "xyzθ".contains(letter) ? [cut] : [] }
            if text[next] == "=" { return [cut] }
            // "andg(x) = …"
            if text[next] == "(", "fgh".contains(letter), next + 2 < text.count, text[next + 1].isLetter || text[next + 1].isNumber || "-−".contains(text[next + 1]) { return [cut] }
            if Self.seldomJoined.contains(String(word)) { return [] }
            if "<>≤≥⩽⩾^²³₀₁₂₃₄₅₆₇₈₉_".contains(text[next]) { return [cut] }
            if "+−-".contains(text[next]), front.count > 2 || "xyzθabpqn".contains(letter) { return [cut] }
            if ".,?".contains(text[next]), "xyzθ".contains(letter) { return [cut] }
            if Self.commands.contains(front), "/(".contains(text[next]), "xyzθ".contains(letter) { return [cut] }
        }
        // "the values of xandy"
        if word.count == 5, String(word[1...3]) == "and", ["xy", "yx", "ab", "pq", "mc", "mn"].contains(String([word[0], word[4]])) { return [run.lowerBound + 1, run.lowerBound + 4] }
        return []
    }

    // MARK: Spaces

    /// "1 −cos 2x", "a^2 +b^2", "sin x−cos x" and "x+3": the sign between two things has room on both sides, where it can't be the
    /// sign of a number. "in the interval−90° < x": a word doesn't have a number taken from it.
    private mutating func spaceSigns() {
        let line = String(text)
        let functions = "(?:sin|cos|tan|sec|cosec|cot|ln|log)"
        func both(_ line: inout AsRead, _ places: [Range<Int>]) {
            line.insertSpace(at: places[1].upperBound)
            line.insertSpace(at: places[1].lowerBound)
        }
        if line.contains(" −") || line.contains(" +") {
            // (In "y x −y" the x may be a times sign, and the minus y's own.)
            each(#"(?:(?<=[\d)²³⁴⁵⁶⁷⁸⁹°])|(?<=(?<![A-Za-z])[a-wyzA-WYZθ])|(?<=(?<![\w)²³] |[A-Za-z])x)|(?<=\b"# + functions + #" x)) ([−+])(?=(?:sin|cos|tan|sec|cosec|cot|ln|log)\b|[a-zA-Zθ](?![A-Za-z]))"#, both)
            each(#"(?:(?<=[\d)²³⁴⁵⁶⁷⁸⁹°])|(?<=(?<![A-Za-z])(?!of|is|by|to|or|at|in|as|on|be|up)[a-zA-Z]{1,2})) (\+)(?=[\d(√]|[a-zA-Z](?![A-Za-z]))"#, both)
        }
        if hasTight(line) {
            each(#"(?<=[\d)²³⁴⁵⁶⁷⁸⁹°a-zθ])([−+])(?="# + functions + #"\b)"#, both)
            each(#"(?:(?<=[)²³⁴⁵⁶⁷⁸⁹°]|\^\d)|(?<=(?<![A-Za-z])[a-df-zA-DF-Zθ]{1,2}))([−+])(?=[\d(√π]|[a-zA-Zθ]{1,2}(?![A-Za-z]))"#, both)
            each(#"(?<=\d)([−+])(?=[(√π]|[a-zA-Zθ]{1,2}(?![A-Za-z]))"#, both)
        }
        each(#"(?<![A-Za-z])(?!arc|cosec)[A-Za-z]{4,}(−)(?=[\dπ]|[a-zθ](?![A-Za-z]))"#) { $0.insertSpace(at: $1[1].lowerBound) }
    }

    private func hasTight(_ line: String) -> Bool { line.range(of: #"[^\s(\[{=<>≤≥^,/×÷+−][−+][^\s]"#, options: .regularExpression) != nil }

    /// "y=2x + 1" is y = 2x + 1.
    private mutating func spaceEquals() {
        var index = text.count - 1
        while index >= 0 {
            // (And "0<α<π/2".)
            if "=<>≤≥".contains(text[index]), !(index > 0 && "<>!=:≤≥−-".contains(text[index - 1])), !(index + 1 < text.count && "<>=".contains(text[index + 1])) {
                insertSpace(at: index + 1)
                insertSpace(at: index)
            }
            index -= 1
        }
    }

    /// "( x + 1 )" is (x + 1), and "x = − 3" is x = −3: a minus with nothing before it to take away from belongs to its number.
    private mutating func closeBrackets() {
        var index = 0
        while index < text.count {
            if text[index] == "(", index + 1 < text.count, text[index + 1] == " " { remove((index + 1)..<(index + 2)); continue }
            if text[index] == " ", index > 0, index + 1 < text.count, text[index + 1] == ")", text[index - 1] != "(" { remove(index..<(index + 1)); index = max(index - 1, 0); continue }
            if "-−–".contains(text[index]), index + 2 < text.count, text[index + 1] == " ", text[index + 2].isNumber || text[index + 2].isLetter || "(√.".contains(text[index + 2]) {
                var back = index - 1
                while back >= 0, text[back] == " " { back -= 1 }
                // (Not after a ×: "3 × − 8" may be 3x − 8.)
                if back >= 0, "(=<>≤≥⩽⩾,÷/^".contains(text[back]) { remove((index + 1)..<(index + 2)); continue }
            }
            index += 1
        }
    }

    /// "S = ut − ½gt², … Find s": a letter that looks the same in both sizes is the one asked for.
    private mutating func sameShapes() {
        guard let first = text.firstIndex(where: \.isLetter), "CPSUVWZ".contains(text[first]), first + 2 < text.count, text[first + 1] == " ", text[first + 2] == "=" else { return }
        let capital = text[first], small = Self.lower(capital), line = String(text)
        func count(_ letter: Character) -> Int { text.indices.filter { text[$0] == letter && !($0 > 0 && text[$0 - 1].isLetter) && !($0 + 1 < text.count && text[$0 + 1].isLetter) }.count }
        guard count(capital) == 1, count(small) == 1, line.range(of: "(?i:find|work out|calculate) \(small)(?![A-Za-z])", options: .regularExpression) != nil else { return }
        text[first] = small
    }

    // MARK: Times signs

    private mutating func timesSigns() {
        // A capital X with room round it between two things that can be multiplied, or tight between numbers and π.
        if text.contains("X") {
            each(#"(?:(?<=[\d)\]}|□?²³⁴⁵⁶⁷⁸⁹°%π½¼¾])|(?<=(?<![A-Za-z])[a-zA-Zθ])|(?<=\d ?(?:cm|mm|km|kg|ml|cm²|m²|m/s))) ?(X) ?(?=[\d(\[{|□?£√π½¼¾]|(?:sin|cos|tan)\b|[a-zA-Zθ](?![A-Za-z])|[-−][\da-zA-Z(√])"#) { line, places in
                let at = places[1].lowerBound
                let isSpaced = line.text[at - 1] == " " && at + 1 < line.text.count && line.text[at + 1] == " "
                let before = line.text[at - 1], after = at + 1 < line.text.count ? line.text[at + 1] : " "
                if isSpaced || ((before.isNumber || " )π²³".contains(before)) && (after.isNumber || " (√π".contains(after))) { line.text[at] = "×" }
            }
        }
        if text.contains("×") {
            // "5 kg ×3 m/s²": a sign with room before it has the same after it.
            each(#"(?<=[A-Za-z\d)²³°%π] )×(?=[\d(])"#) { line, places in line.insertSpace(at: places[0].upperBound) }
            // "8 cm×5 cm": hard up against a unit it isn't a letter x.
            each(#"(?<=[\d/·])( ?)([A-Za-zΩ°]{1,3}|°C)(?:\^\d|[²³])?(×)(?=[\d(])"#) { line, places in
                guard Quantities.isUnit(String(line.text[places[2]])) || !places[1].isEmpty else { return }
                line.insertSpace(at: places[3].upperBound)
                line.insertSpace(at: places[3].lowerBound)
            }
            timesNegative()
        }
        if text.contains("x") { lettersOrTimes() }
    }

    /// A × before a minus is a times sign or an x that was read as one: "3 ×−8" and "3x − 8" can come out the same.
    private mutating func timesNegative() {
        guard zip(text, text.dropFirst()).contains(where: { $0.0 == "×" && "-− ".contains($0.1) }) else { return }
        // Where another × on the line is between numbers and no letter x is, that's what the line writes for times.
        let line = String(text)
        let isTimes = line.range(of: #"[\d)] ?× ?[\d(]"#, options: .regularExpression) != nil && line.range(of: #"(?<![A-Za-z])x(?![A-Za-z])"#, options: .regularExpression) == nil
        each(#"(?<=[\d)]) (×) [-−]( )(?=[\d(√.])"#) { line, places in
            // (With room all round there's no telling: nothing is made of it.)
            if isTimes { line.remove(places[2]) } else { line.text[places[1].lowerBound] = Self.unreadable }
        }
        if isTimes { each(#"(?<=[\d)])(×)(?=[-−][\d(√.])"#) { line, places in
            line.insertSpace(at: places[1].upperBound)
            line.insertSpace(at: places[1].lowerBound)
        } }
    }

    /// The words round a sum in numbers. With any other word or letter on the line an x may be an unknown.
    private static let aboutNumbers: Set<String> = [
        "work", "out", "calculate", "evaluate", "compute", "find", "the", "value", "of", "what", "is", "give", "giving", "your", "answer", "answers", "as", "a", "an", "in", "its", "simplest", "form",
        "fraction", "decimal", "mixed", "number", "exact", "exactly", "and", "correct", "to", "significant", "figures", "figure", "standard", "place", "places", "nearest", "whole", "integer", "use", "using", "calculator",
        "sin", "cos", "tan", "sqrt", "pi", "s", "f", "dp", "sf", "marks", "mark", "e",
    ]

    /// Which x's are times signs typed or read as the letter.
    private mutating func lettersOrTimes() {
        let line = String(text)
        // Beside a π, "1/3xπx10": nobody writes a letter before it.
        if line.contains("xπ") { each(#"(?<![A-Za-z])(x)(?=π)"#) { $0.text[$1[1].lowerBound] = "×" } }
        if line.contains("πx") { each(line.contains("xπ") ? #"π(x)(?=\d)"# : #"π(x)(?=10\^)"#) { $0.text[$1[1].lowerBound] = "×" } }
        // "1/2x8 cm", "√5x2√10": the number after it has its own unit, or its own root.
        each(#"(?<=\d)(x)(?=\d+(?:\.\d+)? ?(?:cm|mm|km|kg|ml)\b)"#) { $0.text[$1[1].lowerBound] = "×" }
        each(#"√\(?\d+\)?(x)(?=\d+√)"#) { $0.text[$1[1].lowerBound] = "×" }
        // "40/360x2 × π × 9": with ×'s written on the line, an x2 under a fraction may be × 2 or x².
        if line.contains(" × ") { each(#"/\d+(x)\d(?![\d^])(?= ×)"#) { $0.text[$1[1].lowerBound] = Self.unreadable } }
        if line.contains(" x ") { spacedTimes() }
        // "2x5x8xcos 110°": after others between numbers.
        each(#"\dx\d+(?:\.\d+)?(x)(?= ?(?:sin|cos|tan) ?\(?\d)"#) { $0.text[$1[1].lowerBound] = "×" }
        // A number too long to be a power, or with a point in it: "(n − 2)x180", "60x1.5".
        var isTimes = false
        each(#"(?<=[\d)])(x)(?=\d{3,}(?!\w)|\d+\.\d)"#) { $0.text[$1[1].lowerBound] = "×"; isTimes = true }
        // (Then so is every other one between two numbers, where there's no x but those: "60x1.5 + 50x2".)
        if isTimes, String(text).range(of: #"(?<![A-Za-z\d)])x(?![A-Za-z])|(?<![A-Za-z])x(?![A-Za-z\d(])"#, options: .regularExpression) == nil { each(#"(?<=[\d)])(x)(?=\d)"#) { $0.text[$1[1].lowerBound] = "×" } }
        // Between letters with room all round, "p x q", "x^5 x x^2": a letter is written hard up against what it multiplies.
        if line.contains(" x ") {
            each(#"(?<=[\d)]) (x) (?=\[)"#) { $0.text[$1[1].lowerBound] = "×" }
            each(#"(?:(?<=[\d)²³⁴⁵⁶⁷⁸⁹])|(?<=(?<![A-Za-z])[a-zA-Z])) (x) (?=x(?![A-Za-z]))"#) { $0.text[$1[1].lowerBound] = "×" }
            each(#"(?<=(?<![A-Za-z])[a-wyzA-WYZ]) (x) (?=[-−]?[a-wyzA-WYZ](?![A-Za-z]))"#) { $0.text[$1[1].lowerBound] = "×" }
        }
        guard line.range(of: #"[\d)%!] ?x ?[\d(]"#, options: .regularExpression) != nil else { return }
        let isExpanding = line.range(of: #"(?i)expand|multiply out|factori[sz]e"#, options: .regularExpression) != nil
        // 3x2^x, 2x10^4: a power on the number after it, so that number isn't the x's own.
        each(#"(?<=[\d)]) ?(x) ?(?=\d+(?:\.\d+)?(?:\^|[²³⁴⁵⁶⁷⁸⁹⁻]))"#) { $0.text[$1[1].lowerBound] = "×" }
        // 5x(3 + 4), 8x(1/2)^9: nobody has an unknown times a bracket of numbers with a sum in it. And (a + b)x(c + d).
        if !isExpanding { each(#"(?<=[\d)%!])(x)(?=\((?!\d+\))[^()A-Za-z]*\d[^()A-Za-z]*\))"#) { $0.text[$1[1].lowerBound] = "×" } }
        each(#"(?<=\))(x)(?=\()"#) { $0.text[$1[1].lowerBound] = "×" }
        // 10^(−3)x4, (2 + 3)^2x2: after a number to a power.
        each(#"(?:(?<![\w.^])\d+(?:\.\d+)?|\([^()A-Za-z]*\))\^(?:\d|\([-−\d/. ]+\)) ?(x) ?(?=[\d(])"#) { $0.text[$1[1].lowerBound] = "×" }
        // Over and over, "4x2x4", "x^2x4x^3", or with a power of ten among them: times signs. (Once, between single digits, "2x3" may be 2x³ with
        // its power on the line.)
        let hasTen = line.range(of: #"\d ?x ?10 ?(?:\^|[⁻⁰¹²³⁴⁵⁶⁷⁸⁹])"#, options: .regularExpression) != nil
        each(hasTen ? #"(?<=[\d)]) ?(x) ?(?=[\d(])"# : #"(?<=[\d)])(x)(?=\d+(?:\.\d+)?x)"#) { $0.text[$1[1].lowerBound] = "×" }
        each(#"(?<=×)\d+(?:\.\d+)?(x)(?=\d)"#) { $0.text[$1[1].lowerBound] = "×" }
        let isLeft = String(text).range(of: #"[\d)]x\d"#, options: .regularExpression) != nil
        guard isLeft, text.contains("^") || text.contains(where: { "²³".contains($0) }) || line.range(of: #"(?i)\b(?:work out|calculate|evaluate|calculator)\b"#, options: .regularExpression) != nil
            || line.range(of: #"x[4-9](?!\d)[^=]*=[^=]*\d"#, options: .regularExpression) != nil else { return }
        // Nothing but numbers on the line, and every x between two of them.
        let isNumbers = isAllNumbers()
        if isNumbers { each(#"(?<=[\d)])(x)(?=\d)"#) { $0.text[$1[1].lowerBound] = "×" } }
        // Otherwise, where the line writes its powers with a ^, "x3" isn't x³ and may not be × 3.
        else if text.contains("^") { each(#"(?<=[\d)])x(\d)(?!\d)"#) { $0.text[$1[1].lowerBound] = Self.unreadable } }
    }

    /// "8 cm x 5 cm", "0.5 x m x 10^2", "1/2 x x x 12": an x with room on both sides, an amount before it and a number after it, is a
    /// times sign. Then so are the others standing the same way, as long as none on the line is written as an unknown, "3x" or "x + 2".
    private mutating func spacedTimes() {
        var words: [Range<Int>] = [], start: Int?
        for index in 0...text.count {
            if index < text.count, text[index] != " " { start = start ?? index } else if let from = start { words.append(from..<index); start = nil }
        }
        let isX = words.map { $0.count == 1 && text[$0.lowerBound] == "x" }
        func isLetter(_ word: Int) -> Bool { words[word].count == 1 && text[words[word].lowerBound].isLetter && !isX[word] }
        func isAmount(_ word: Int) -> Bool {
            guard words.indices.contains(word), let last = words[word].last.map({ text[$0] }), !isX[word] else { return false }
            if last.isNumber || ")°²³⁴π%".contains(last) || isLetter(word) || (last == "|" && words[word].count > 1) { return true }
            // (A unit on its number, "5cm", or after it.)
            let unit = String(text[words[word]].drop(while: { $0.isNumber || ".,£−-".contains($0) }))
            guard unit.first?.isLetter == true || unit.first == "°", unit == "p" || unit.replacingOccurrences(of: "°C", with: "").split(separator: "/").allSatisfy({ Quantities.isUnit(String($0.prefix(while: { $0 != "^" }))) }) else { return false }
            return words[word].count > unit.count || (word > 0 && text[words[word - 1].upperBound - 1].isNumber)
        }
        /// "|−3|"
        func isSize(_ word: Int) -> Bool { text[words[word]].first == "|" && text[words[word]].dropFirst().first(where: { !"-−".contains($0) })?.isNumber == true }
        func isStart(_ word: Int) -> Bool {
            guard words.indices.contains(word), !isX[word] else { return false }
            let first = text[words[word].lowerBound]
            return first.isNumber || "(√£π".contains(first) || isSize(word) || isLetter(word) || Self.functions.contains(where: { text[words[word]].starts(with: $0) })
        }
        // "8 3 9 x 5 7": numbers in a row are a list, and the x in it is the one to be found.
        func isBare(_ word: Int) -> Bool { words.indices.contains(word) && text[words[word]].allSatisfy(\.isNumber) }
        if words.indices.contains(where: { isX[$0] && ((isBare($0 - 1) && isBare($0 - 2)) || (isBare($0 + 1) && isBare($0 + 2))) }) { return }
        var times: [Int] = [], sure: [Int] = [], isUnknown = false
        for word in words.indices where isX[word] {
            if word > 1, isX[word - 1], isX[word - 2] || (words.indices.contains(word + 1) && isX[word + 1]) {
                // (The middle and the last of "1/2 x x x 12".)
                if isX[word - 2], isStart(word + 1) { times.append(word); sure.append(word) }
            } else if words.indices.contains(word + 2), isX[word + 1], isX[word + 2], isAmount(word - 1), isStart(word + 3) {
                times.append(word)
                sure.append(word)
            } else if isAmount(word - 1), isStart(word + 1) {
                times.append(word)
                // (After one that is, "2 x 20^2 x cos 45°", it's another.)
                if text[words[word + 1].lowerBound].isNumber || "√£".contains(text[words[word + 1].lowerBound]) || isSize(word + 1) || (word > 1 && sure.last == word - 2) { sure.append(word) }
            } else { isUnknown = true }
        }
        if String(text).range(of: #"(?<![A-Za-z ])x(?![A-Za-z])|(?<![A-Za-z])x(?![A-Za-z ])"#, options: .regularExpression) != nil { isUnknown = true }
        for word in sure.isEmpty || isUnknown ? sure : times { text[words[word].lowerBound] = "×" }
    }

    /// Whether every letter belongs to a word about a sum in numbers, a unit or an x between numbers.
    private func isAllNumbers() -> Bool {
        // What it's said to come to: only with a power nobody sets after the x, "7x8 = 54".
        let sides = String(text).split(separator: "=", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        if sides.count > 1, let last = sides.last, last.contains(where: \.isNumber), String(text).range(of: #"x[23](?!\d)"#, options: .regularExpression) != nil { return false }
        var index = 0
        while index < text.count {
            guard text[index].isLetter, text[index] != "π" else { index += 1; continue }
            var end = index
            while end < text.count, text[end].isLetter, text[end] != "π" { end += 1 }
            let word = String(text[index..<end])
            if word == "x" {
                guard index > 0, end < text.count, text[index - 1].isNumber || text[index - 1] == ")", text[end].isNumber || text[end] == "(" else { return false }
            } else if !Self.aboutNumbers.contains(word.lowercased()) {
                guard index > 0, text[index - 1].isNumber || text[index - 1] == " " || text[index - 1] == "/", word.count <= 3, word != "y", Quantities.isUnit(word), String(text).contains("×") else { return false }
            }
            index = end
        }
        return true
    }

    // MARK: Brackets round one thing

    /// A stacked fraction or a root sign is read with a bracket round each part: "1/(32)", "(dy)/(dx)", "√(5)".
    private mutating func unbracket() {
        let hasOver = text.contains("/")
        // The d of a stacked dy/dx taken for something raised, "(^dy)/(dx)": there's nothing before it to raise it from.
        if hasOver, text.contains("^") { each(#"\((\^)(?=d(?:\^\(?\d\)?)?[a-zA-Z]?\) ?/)"#) { $0.remove($1[1]) } }
        if hasOver, text.contains("d") {
            // "(dy)/dx", with the bracket on one side only.
            each(#"(?<![A-Za-z\d)])(\()(d(?:\^\(?\d\)?|[²³])?[a-zA-Z]?)(\))(?= ?/ ?d[a-zθ](?![a-z]))"#) { line, places in
                line.remove(places[3])
                line.remove(places[1])
            }
            each(#"(?:(\()(d(?:\^\(?\d\)?|[²³])?[a-zA-Z]?)(\))|(?<![A-Za-z])d(?:\^\(?\d\)?|[²³])?[a-zA-Z]?) ?/ ?(\()(d[a-zA-Zθ](?:\^\(?\d\)?|[²³])?)(\))"#) { line, places in
                for group in [6, 4, 3, 1] where !places[group].isEmpty { line.remove(places[group]) }
            }
        }
        if text.contains("√") {
            // "√(6)1/4": a number hard up against a root is never set so. Something between them, or raised, was lost.
            each(#"√\(\d+(?:\.\d+)?\)(\d)"#) { $0.text[$1[1].lowerBound] = Self.unreadable }
            each(#"√(\()(\d+(?:\.\d+)?|[a-zA-Zπθ])(\))(?=\s|$|[+\-−=×÷*/),.;:?<>≤≥])"#) { line, places in
                line.remove(places[3])
                line.remove(places[1])
            }
        }
        if hasOver {
            // Under the bar.
            each(#"(?<=/)(\()(\d+(?:\.\d+)?|[a-zA-Zπθ])(\))(?=\s|$|[+\-−=×÷*),.;:?<>≤≥%])"#) { line, places in
                line.remove(places[3])
                line.remove(places[1])
            }
            // "600 N/(0.03) m²": the same between units.
            each(#"\d ?([A-Za-zΩ]{1,3}) ?/ ?(\()(\d+(?:\.\d+)?)(\)) ?([A-Za-z]{1,3})(?![A-Za-z])"#) { line, places in
                guard Quantities.isUnit(String(line.text[places[1]])), Quantities.isUnit(String(line.text[places[5]])) else { return }
                line.remove(places[4])
                line.remove(places[2])
            }
            // Over it. (Straight after a whole number it's the fraction of a mixed number, "2 (1)/(4)": nobody writes 2 times a
            // quarter so. After a letter or a bracket it multiplies, and keeps its own.)
            each(#"(?:^|(?<=[=+\-−–×÷*(<>≤≥,;:])|(?<=\s))(\()(\d+(?:\.\d+)?|[a-zA-Zπθ])(\))/(\d+)?"#) { line, places in
                var back = places[1].lowerBound - 1
                while back >= 0, line.text[back] == " " { back -= 1 }
                if back >= 0, back < places[1].lowerBound - 1 {
                    if line.text[back].isNumber {
                        var first = back
                        while first >= 0, line.text[first].isNumber { first -= 1 }
                        guard first < 0 || !".^/,".contains(line.text[first]), let top = Int(String(line.text[places[2]])), let bottom = Int(String(line.text[places[4]])), top < bottom else { return }
                    } else if line.text[back].isLetter {
                        guard back > 0, line.text[back - 1].isLetter else { return }
                    } else if ")²³⁴⁵⁶⁷⁸⁹°%π!".contains(line.text[back]) {
                        // (The angle whose tan is a fraction, "tan^(−1) (3)/(4)".)
                        guard String(line.text[...back]).range(of: #"(?:sin|cos|tan)\^\([-−]1\)$"#, options: .regularExpression) != nil else { return }
                    }
                }
                line.remove(places[3])
                line.remove(places[1])
            }
        }
    }
}
