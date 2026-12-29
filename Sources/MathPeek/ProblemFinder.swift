import Foundation

/// Finds the maths in a line of recognised text: the whole line if it's a problem ("Solve
/// 2x + 3 = 11"), or the runs of maths between the words of a sentence.
enum ProblemFinder {
    /// Words that can be part of maths. Any other word of two or more letters ends a run.
    private static let mathsWords: Set<String> = [
        "sin", "cos", "tan", "sec", "csc", "cosec", "cot", "asin", "acos", "atan", "arcsin", "arccos", "arctan",
        "sinh", "cosh", "tanh", "ln", "log", "sqrt", "cbrt", "exp", "abs", "pi",
        // A recurring decimal as the reader writes it: rec(0.1,5) is 0.1555…
        "rec",
        // Run together, as some pages set them and text recognition often reads them.
        "sinx", "cosx", "tanx", "lnx", "logx", "secx", "cotx", "sinhx", "coshx", "tanhx", "siny", "tany", "lny",
    ]

    /// Words that start a problem: "Solve", "Differentiate".
    static let commandWords: Set<String> = [
        "solve", "simplify", "expand", "factorise", "factorize", "factor", "differentiate", "integrate", "evaluate", "calculate",
    ]

    static func isInstruction(_ word: String) -> Bool { commandWords.contains(word.lowercased()) }

    /// Problems found in `line`, each with the range of characters it came from.
    /// Units written hard up against a number: "12cm", "3kg", "the 2nd".
    private static let units: Set<String> = ["mm", "cm", "km", "kg", "mg", "ml", "cl", "dl", "ft", "in", "yd", "lb", "oz", "st", "hr", "hrs", "min", "sec",
                                             "mph", "kph", "kmh", "am", "pm", "th", "nd", "rd", "cc", "kb", "mb", "gb", "kj", "kw", "hz", "mol", "rad", "deg"]

    /// What's round a sum on a worksheet and isn't part of it, blanked out (every character
    /// stays where it is): a label cut short by the edge of the area, "j)v = 20 …", "5 P = …"
    /// for "Q5 P = …"; marks and answer lines run on to the end, "= 0(", "125 − 68_", "=[2";
    /// junk Vision writes for a mark at the start, "›", "¡". A decimal point read with a space
    /// after it, "+ 4. 25", is closed up (after a sign only: "4. 7 × 8" is question 4).
    static func withoutClutter(_ line: String) -> [Character] {
        var characters = Array(line)
        func blank(_ pattern: String, group: Int = 1) {
            let text = String(characters)
            guard let regex = Patterns.expression(pattern: pattern) else { return }
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range(at: group), in: text) else { continue }
                let start = text.distance(from: text.startIndex, to: range.lowerBound), length = text.distance(from: range.lowerBound, to: range.upperBound)
                for i in start..<min(start + length, characters.count) { characters[i] = " " }
            }
        }
        // Junk at the start, then a label cut short: ")", "j)", "1)", "}", "4.", "H.".
        // (Not a point before a digit: that may be what's left of a number.)
        blank(#"^(\s*(?:[›‹•¡§¿'"“”‘’:;,·*~]|\.(?!\d))+)"#)
        // (…and a border at the edge of the area, "|3 2/5 ÷ 4 1/6", with no bar to pair with.)
        blank(#"^(\s*\|)(?=[^|]*$)"#)
        // (Not hard up against another bracket or before a take-away: "3)(x + 1) = 0" is what's left of
        // "(x − 3)(x + 1) = 0".)
        blank(#"^(\s*[A-Za-z0-9]{0,2}[)\]}])(?=\s*[A-Za-z0-9√]|\s+\(|\s+[−-][\d(x])"#)
        // "(b)-60÷2": a letter alone in brackets, first on the line, is the part of the question.
        blank(#"^(\s*\((?:[a-h]|i{1,3}|iv|vi{0,3})\))(?=\s*[−-]\s?[\d(√])"#)
        blank(#"^(\s*[A-Za-z]{1,2}\.)(?=\s)"#)
        // A lone letter before a number, the end of a word the area cut ("t 40% of 350" from
        // "Work out"). (Not x, y, z or n: "x 2" may be x² with its power read apart.)
        blank(#"^(\s*[A-MO-Wa-mo-w])\s+(?=[\d√])"#)
        // A question's number before the name of a quantity with its numbers put in:
        // "5 P = 2400 ÷ 60 =" (Q5), "5Q = 2 × 60 =".
        blank(#"^(\s*\d{1,2})\s*(?=[A-Za-z]{1,12}\s*=[^=]*\d[^=]*=\s*$)"#)
        // At the end, after a sum: an answer line or marks run on with no space, "= 0(",
        // "= ___", "125 − 68_", "=[2", "= (1", "3|".
        // (Not a single minus after a number: the sum may go on past the edge.)
        blank(#"(?<=[=\d)a-zA-Z²³])\s*(_+[_\-–—.]*|[\-–—]{2,}_*)\s*$"#)
        blank(#"(?<==)\s*([_\-–—.…·|]+)\s*$"#)
        blank(#"(?<=[\d)a-zA-Z²³])\s*(\.{2,}|…+)\s*$"#)
        blank(#"(?<=[=\d)²³])\s*([(\[]\s*(?:\d{1,2}\s*(?:m[a-z]{0,4})?|[IlJi]|m[a-z]{0,4})?\.?)\s*$"#)
        // A bracket of the marks read as l or I against the last number, or on its own after
        // it: "−24 ÷ 6l", "x^2 + 8x + 15 l".
        // (Not where it's one of the sum's own letters: "P = 2w + 2l", "5l − 6 = 3l".)
        if isLNotALetter(characters) {
            blank(#"(?<=\d)([lI])\s*$"#)
            blank(#"(?<=[\d)²³])\s+([lI])\s*$"#)
        }
        blank(#"(?<=[\d)²³])\s+(\[)\s*$"#)
        // …or as a 1 before them: "+ 1 12 n", "= 3 12 r" for "[2 marks]".
        blank(#"(?<=[\d)=])\s+([1lI|\[(]\d\s+[mnr][a-z]{0,4}\.?)\s*$"#)
        // A lone letter at the end after a power, that isn't one of the sum's letters: what's
        // left of the marks ("a^3 × a^4 p").
        let text0 = String(characters)
        if let match = text0.range(of: #"(?<=[\^²³⁴⁵⁶⁷⁸⁹]\d?|[²³⁴⁵⁶⁷⁸⁹])\s+[a-z]\s*$"#, options: .regularExpression),
           let letter = text0[match].first(where: \.isLetter),
           // (Counted where it stands as a letter of the maths, not inside a word: "Simplify".)
           Array(text0).enumerated().filter({ $0.element == letter && ($0.offset == 0 || !Array(text0)[$0.offset - 1].isLetter) }).count == 1 {
            let start = text0.distance(from: text0.startIndex, to: match.lowerBound)
            for i in start..<characters.count { characters[i] = " " }
        }
        // (A bar at the end with no partner.)
        if let last = characters.lastIndex(where: { $0 != " " }), characters[last] == "|",
           characters.filter({ $0 == "|" }).count % 2 == 1 { characters[last] = " " }
        // "4. 25": the space moves to after the number.
        let text = String(characters)
        if let regex = Patterns.expression(pattern: #"(?<=[+\-−×÷=*/(]\s?)(\d{1,4})\. (\d{1,4})(?![\d.])"#) {
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range, in: text) else { continue }
                let start = text.distance(from: text.startIndex, to: range.lowerBound), length = text.distance(from: range.lowerBound, to: range.upperBound)
                let joined = Array(String(text[range]).replacingOccurrences(of: ". ", with: ".") + " ")
                guard joined.count == length else { continue }
                for i in 0..<length { characters[start + i] = joined[i] }
            }
        }
        return characters
    }

    /// Whether a bracket that's just closed holds a sum in numbers, "(4 + 6)8": 8 lots of it as it stands, or its 8th power
    /// with the power dropped onto the line. Which can't be told. ((−2)4, (1/2)5 and (2 − √3)4 have a power: nothing else is written that way.)
    private static func isAfterSum(_ front: some StringProtocol) -> Bool {
        guard let open = front.lastIndex(of: "(") else { return false }
        return front[open...].range(of: #"^\([^A-Za-z√]*\d\s*[+\-−×÷*]\s*\d[^A-Za-z√]*\)$"#, options: .regularExpression) != nil
    }

    /// A line as the question is read from it: without the marks for its question ("[2 marks]",
    /// "(2 marks)", "(1)" at the end), an answer line after an = ("= ……", "= ___"), and a power
    /// read as a full-size digit or a half after a bracket, "(x − 3)2", "(x − 3)½".
    static func withoutMarks(_ line: String) -> String {
        var line = line
        // ("(4", "[5", "[2 ma" on a line of its own: marks cut through by the edge of the area.)
        if line.count < 10, line.range(of: #"^\s*[\[(]\s*\d{1,2}\s*(?:m[a-z]{0,4})?\s*$"#, options: .regularExpression) != nil { return "" }
        if let regex = Patterns.expression(pattern: #"\)([2-9½])(?=$|[\s+\-−=×÷)])"#) {
            let text = line
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                guard let range = Range(match.range(at: 1), in: line) else { continue }
                let digit = line[range] == "½" ? 2 : Int(line[range])!
                if digit > 3, isAfterSum(line[..<range.lowerBound]) {
                    line.replaceSubrange(range, with: String(LineMender.unreadable))
                    continue
                }
                line.replaceSubrange(range, with: String(["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"][digit]))
            }
        }
        return line.replacingOccurrences(of: #"=\s*[._…·\-–—]{2,}\s*$"#, with: "=", options: .regularExpression)
            // ("[2 m", "[1", "[2 marl": marks the area cut through.)
            .replacingOccurrences(of: #"(?<=[\w)=²³⁴⁵⁶⁷⁸⁹%°])\s*\[\s*[\dIl]{0,2}\s*(?:m[\w^(). ;:]{0,9})?[\])|]?\s*$"#, with: "", options: .regularExpression)
            // (What's left of an answer line, or a border, a space after the sum: "18√4 _", "6b + 4b |".)
            .replacingOccurrences(of: #"(?<=[\w)=²³⁴⁵⁶⁷⁸⁹%°])\s+[_|…·.\-–—]+\s*$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^\s*[|_]+\s*(?=[A-Za-z]{3})"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s*[\[(|]\s*\d{1,2}\s*marks?\s*[\])|]?"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s+\(\d{1,2}\)\s*$"#, with: "", options: .regularExpression)
    }

    /// `pointed`: the line is one that was pointed at, not one of a whole screen's being looked
    /// over for sums to point out. Then what looks like the size of a screen (1920 × 1080), a
    /// number written as a fraction or a root, or a sum in money or with units is a sum.
    static func problems(in line: String, pointed: Bool = false) -> [(text: String, range: Range<Int>)] {
        found.value(for: (pointed ? "+" : "-") + line) {
            let read = AsRead.read(line)
            return Differentiation.whole(search(String(read.text), pointed: pointed), of: String(read.text)).map { ($0.text, read.place($0.range)) }
        }
    }

    private static let found = Memo<[(text: String, range: Range<Int>)]>()

    private static func search(_ line: String, pointed: Bool) -> [(text: String, range: Range<Int>)] {
        // A sum with a gap in it is one sum, and what's either side of the gap isn't one by itself: "3/5 = □/20".
        if SumLines.hasGap(line) { return SumLines.problem(line) == nil ? [] : [(line.trimmingCharacters(in: .whitespaces), 0..<line.count)] }
        // "Add 3 to 4 × 5", "Subtract 7 from 2 × 9": what's in the sum the words make isn't the answer by itself.
        if line.range(of: #"^\W*(?:\(?[a-z0-9]{1,2}[.)]\s*)*(?:add(?! brackets)|subtract|take|divide|multiply(?! out)|double|halve|increase|decrease|reduce|raise|share|square|cube)\b[^.?\n]*\d[^.?\n]*\b(?:to|from|by|and)\b[^.?\n]*\d"#, options: [.regularExpression, .caseInsensitive]) != nil { return [] }
        // (So with "the sum of 3 × 4 and 5", "4 more than 3 × 5", and "Work out 12 + 8 and 5 × 4" asks for two.)
        if line.range(of: #"\d\s+(?:more|less|fewer|greater|bigger|smaller|higher|lower)\s+than\s+[-−(√]*\d|\b(?:sum|product|total|difference|quotient|mean|average)\s+(?:of|between)\s+[-−(√\d][^.?\n]*\band\b|^\W*(?:\(?[a-z0-9]{1,2}[.)]\s*)?(?:work out|calculate|find|evaluate)\s+[^a-z\n]*\d\s*[+\-−×÷*/]\s*[^a-z\n]*\s+and\s+[^a-z\n]*\d\s*[+\-−×÷*/]\s*[\d(√][^a-z\n]*$"#, options: [.regularExpression, .caseInsensitive]) != nil { return [] }
        if line.range(of: #"\broot of\#(SumWords.sumAfterRoot)"#, options: [.regularExpression, .caseInsensitive]) != nil { return [] }
        // "10 C 3", "nCr(10,3) × 0.5³", "(5 choose 2)", "£1.5 million ÷ 6": the letters are part of the sum.
        if pointed, let sum = SumText.sumWithWords(line), isWorthShowing(sum.text, pointed: true) { return [sum] }
        // Letters from another alphabet stuck to a number mean Vision couldn't read the number,
        // and what's left of it would be a different sum.
        var raw = withoutClutter(line)
        // An integral is taken whole, from its sign to its dx: an x in it is never a times sign. One that can't be read has nothing in it to work out.
        if raw.contains("∫") { return IntegralReading.found(in: raw).map { [$0] } ?? [] }
        // (So do such letters standing in the maths after a sign, "= ąłś": Vision writes them
        // where it can't make out what's at the edge of a picture, a 2 or a 6.)
        func isForeign(_ character: Character) -> Bool {
            character.isLetter && !character.isASCII && Parser.lookalikes[character] == nil && Parser.superscripts[character] == nil && Parser.subscripts[character] == nil
                && !character.unicodeScalars.allSatisfy({ (0x370...0x3FF).contains($0.value) })
        }
        func isMathsMark(_ character: Character) -> Bool { character.isNumber || "=+-−×÷*/^(".contains(character) }
        for index in raw.indices where isForeign(raw[index]) {
            let before = index > 0 ? raw[index - 1] : " ", after = index + 1 < raw.count ? raw[index + 1] : " "
            var back = index - 1
            while back >= 0, raw[back] == " " || isForeign(raw[back]) || raw[back] == LineMender.unreadable { back -= 1 }
            if before.isNumber || after.isNumber || (back >= 0 && isMathsMark(raw[back])) { raw[index] = LineMender.unreadable }
        }
        // A line that asks about differentiation is one question, all of it, as it stands.
        // (A bare "Differentiate 3x²" is picked out as any sum is.)
        switch Differentiation.outcome(line) {
        case .answer where Differentiation.isSum(line): break
        case .answer: return [(text: line, range: 0..<line.count)]
        case .refused: return []
        case .none: break
        }
        // A point with no digit before it, ".3/5 of 45": sums on screen write 0.3, and a dot
        // there is more likely a mark from the line above (the foot of a y, a full stop) than
        // a decimal point. What the number is can't be told.
        for index in raw.indices where raw[index] == "." && index + 1 < raw.count && raw[index + 1].isNumber {
            var back = index - 1
            while back >= 0, raw[back] == " " { back -= 1 }
            if back < 0 || (!raw[back].isNumber && !raw[back].isLetter && raw[back] != ")") { raw[index] = LineMender.unreadable }
        }
        // A number written with a nought in front, "= 012" (a 0 run into the "[2" of the marks
        // after it), or a point straight before a slash, "8./5" (a 7 read as a slash): what the
        // number is can't be told. (45 027 is a number written in groups of three.)
        func isGroup(_ index: Int) -> Bool {
            index >= 2 && raw[index - 1] == " " && raw[index - 2].isNumber && index + 2 < raw.count && raw[index + 2].isNumber && (index + 3 >= raw.count || !raw[index + 3].isNumber)
                && raw[..<(index - 1)].reversed().prefix(while: \.isNumber).count <= 3
        }
        for index in raw.indices.dropLast() where "0Oo".contains(raw[index]) && raw[index + 1].isNumber && raw[index + 1] != "0"
            && (index == 0 || !(raw[index - 1].isNumber || ".,·".contains(raw[index - 1]))) && !isGroup(index) {
            raw[index] = LineMender.unreadable
        }
        for index in raw.indices.dropLast() where raw[index] == "." && raw[index + 1] == "/" { raw[index] = LineMender.unreadable }
        var characters = fixSlips(String(raw))
        // The end of a word the area cut through, "e x² + 2x − 15 = 0" ("Solve") or "d (x + 3)²"
        // ("Expand"), isn't something to multiply by.
        var isStartCut = false
        if let first = characters.firstIndex(where: { $0 != " " }), "edt".contains(characters[first]),
           case let rest = String(characters[(first + 1)...]), !rest.contains(characters[first]),
           rest.range(of: #"^ +(?:[a-z][ ^²³+=−-]|\([^()]*[+−-])"#, options: .regularExpression) != nil {
            characters[first] = " "
            isStartCut = true
        }
        let fixed = String(characters)
        // (Not a sentence with its time of day blanked out: what's left tells only half of it.)
        let hasClock = line.range(of: #"(?<![\d.:])\d{1,2}:\d{2}(?![\d.:])"#, options: .regularExpression) != nil
        if !hasClock, let sentence = sentenceProblem(in: fixed) { return [trimmed(sentence, characters)] }
        // "Express log₂ 45 in terms of p and q": the numbers alone aren't what's asked for.
        let isInTerms = fixed.range(of: "in terms of", options: .caseInsensitive) != nil
        var found: [(String, Range<Int>)] = []
        // Each stretch between question numbers and wide gaps, if it's nothing but a problem.
        var stretch = 0
        for end in characters.indices.filter({ characters[$0] == "¦" }) + [characters.count] {
            let text = String(characters[stretch..<end]).trimmingCharacters(in: .whitespaces)
            if !text.isEmpty, isWorthShowing(text, pointed: pointed), !containsProse(text) || (pointed && (Quantities.sum(text) != nil || isAllTerms(text))) { found.append((text, stretch..<end)) }
            stretch = end + 1
        }
        // Runs of maths between other words, with a command word just before kept on.
        var runStart: Int?
        var commandStart: Int?
        // Where a run starts on the name of a quantity, "Ep = 15 × 9.8 × 1.2 =": kept only if
        // the whole is a quantity with its numbers put in, else the run starts after the name.
        var nameEnd: Int?
        var index = 0
        func endRun(at end: Int) {
            if let after = nameEnd, let start = runStart {
                nameEnd = nil
                let whole = String(characters[start..<end]).trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".,:;?!")))
                if Parser.namedQuantity(String(fixSlips(whole))) == nil { runStart = after }
            }
            guard let start = runStart else { return }
            // A number stuck to the end of a word is part of a code, not the start of a
            // sum: the foot of an exam page reads "IB/M/Jun24/8300/3H".
            // (Unless the word is an instruction that Vision ran into the maths: "Work out2^10".)
            var wordStart = start
            while wordStart > 0, characters[wordStart - 1].isLetter { wordStart -= 1 }
            let wordBefore = String(characters[wordStart..<start]).lowercased()
            let isInstruction = ["out", "calculate", "evaluate", "simplify", "expand", "factorise", "factorize", "solve", "of"].contains(wordBefore)
            if commandStart == nil, start > 0, characters[start].isNumber, characters[start - 1].isLetter, !isInstruction {
                runStart = nil
                return
            }
            // What's left of a sum whose front couldn't be made out, "− 4x − 12" of "x² − 4x − 12".
            if commandStart == nil, "-−–".contains(characters[start]), wordBefore.count <= 2 {
                var back = start - 1
                while back >= 0, characters[back] == " " { back -= 1 }
                // (Nothing is missing after "Work out", with its question's number in front or not.)
                let isAsked = back >= 6 && String(characters[(back - 6)...back]).lowercased().hasSuffix("ork out")
                if back >= 0, !isAsked, characters[back].isLetter || characters[back].isNumber || ")²³".contains(characters[back]) || characters[back] == LineMender.unreadable {
                    runStart = nil
                    return
                }
            }
            let from = commandStart ?? start
            var text = String(characters[from..<end]).trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".,:;?!")))
            // "… look at J x² dx and …": an integral sign read as a letter, in a sentence.
            if let first = text.first, "JS".contains(first), text.dropFirst().first.map({ !$0.isLetter }) ?? false,
               text.range(of: #"\bd[a-z]$"#, options: .regularExpression) != nil {
                text = "∫" + text.dropFirst()
            }
            // "dx" from the end of an integral that wasn't read as far as its sign isn't d times x.
            if characters.contains("∫"), !text.contains("∫"), text.range(of: #"d[a-zθ]$"#, options: .regularExpression) != nil {
                runStart = nil
                commandStart = nil
                return
            }
            if isInTerms, text.contains("log"), Parser.expression(text)?.symbols.isEmpty ?? false {
                runStart = nil
                commandStart = nil
                return
            }
            // (What's before a "dx" is to be integrated, and its sign wasn't read: "1/(x − 1)dx" isn't d times x.)
            if !characters.contains("∫"), text.range(of: #"[\w)²³⁴⁵⁶⁷⁸⁹]\s*(?<![A-Za-z/])d\s?[xyztuθ]$|[A-Za-z)]d[xθ]$"#, options: .regularExpression) != nil,
               text.range(of: #"(?i)integra|d\s?[a-z]\s*[=/]|/\s*d|=|°"#, options: .regularExpression) == nil {
                runStart = nil
                commandStart = nil
                return
            }
            // (Nothing after the =: what it equals was lost, and "x² + 2x − 15 =" by itself isn't to be factorised.)
            if commandStart == nil, isStartCut, text.hasSuffix("="), text.contains(where: { $0.isLetter && $0 != "π" }) {
                runStart = nil
                return
            }
            // "the rate of change of V = 4πr² when r = 2": with words in front of it, it isn't just V that's wanted.
            if commandStart == nil, from > 0, text.range(of: #"=.+ (?:when|if|where|for|with|given that) [a-zA-Z] ?="#, options: .regularExpression) != nil,
               String(characters[..<from]).range(of: #"\b[A-Za-z]{2,}\b"#, options: .regularExpression) != nil {
                runStart = nil
                return
            }
            if isWorthShowing(text, pointed: pointed) { found.append((text, from..<end)) }
            if let command = commandStart {
                let bare = String(characters[start..<end]).trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".,:;?!")))
                // ("Solve 3(x − 4) =" with what it equals lost isn't "expand 3(x − 4)".)
                let isSolveCutShort = String(characters[command..<start]).lowercased().hasPrefix("solve") && bare.hasSuffix("=")
                if isWorthShowing(bare, pointed: pointed), !isSolveCutShort { found.append((bare, start..<end)) }
            }
            runStart = nil
            commandStart = nil
        }
        /// Whether an = follows, and then a number: "Ep = 15 …", not "==" or "= x".
        func isNameBeforeEquals(after position: Int) -> Bool {
            var i = position
            while i < characters.count, characters[i] == " " { i += 1 }
            guard i + 1 < characters.count, characters[i] == "=", characters[i + 1] != "=" else { return false }
            i += 1
            while i < characters.count, characters[i] == " " { i += 1 }
            return i < characters.count && (characters[i].isNumber || "(−-.√π∛".contains(characters[i]) || (pointed && "£$€".contains(characters[i])))
        }
        func nextWordIsLetter(after position: Int) -> Bool {
            var i = position
            while i < characters.count, characters[i] == " " { i += 1 }
            guard i < characters.count, characters[i].isLetter else { return false }
            return i + 1 >= characters.count || !characters[i + 1].isLetter
        }
        while index < characters.count {
            let character = characters[index]
            // (π is a number, not part of a word: πr².)
            if character.isLetter, character != "π" {
                var end = index
                while end < characters.count, characters[end].isLetter, characters[end] != "π" { end += 1 }
                var word = String(characters[index..<end])
                // (Vₚ and logₐ are V and log with something lowered after them, not words.)
                let onTheLine = word.filter { Parser.superscripts[$0] == nil && Parser.subscripts[$0] == nil }
                if !onTheLine.isEmpty { word = onTheLine }
                var lower = word.lowercased()
                // A command word read with I or 1 for its l ("SoIve"), or run into the letter
                // after it ("Solvex^2 …"): the command, and the letter starts the maths.
                let command = lower.replacingOccurrences(of: "i", with: "l", options: [], range: nil)
                if let known = commandWords.first(where: { known in
                    let plainKnown = known.replacingOccurrences(of: "i", with: "l")
                    return command == plainKnown || (command.count == plainKnown.count + 1 && command.hasPrefix(plainKnown) && "xyabn".contains(command.last!))
                }), word.count >= 5, !commandWords.contains(lower) {
                    if word.count == known.count {
                        lower = known
                    } else {
                        // "Solvex": the command, then the x.
                        endRun(at: index)
                        commandStart = index
                        runStart = index + known.count
                        index = end
                        continue
                    }
                    word = known
                }
                // "26 cm + 9 cm", "180 km ÷ 12 h": a unit after its number is part of the sum.
                if pointed, runStart != nil, Quantities.isUnit(word) {
                    var back = index - 1
                    while back >= 0, characters[back] == " " { back -= 1 }
                    if back >= 0, characters[back].isNumber || (characters[back] == "/" && back > 0 && characters[back - 1].isLetter) {
                        index = end
                        continue
                    }
                }
                let isDifferential = word.count == 2 && word.first == "d"
                // A lone letter starting the maths with a space and then a number after it,
                // "t 40% of 350": the end of a word the edge of the area cut ("Work out").
                // Nobody writes a letter and then a number to multiply it by.
                var after = end
                while after < characters.count, characters[after] == " " { after += 1 }
                // (Not x, y, z or n: "x 2" may be x² with its power read as a word of its own.)
                let isCutWord = word.count == 1 && !"xyznXYZN".contains(word) && runStart == nil && after > end && after < characters.count
                    && (characters[after].isNumber || characters[after] == "√")
                if isCutWord {
                    endRun(at: index)
                    commandStart = nil
                } else if word.count == 1 || mathsWords.contains(lower) || isDifferential {
                    if runStart == nil { runStart = index }
                } else if word.count <= 12, isNameBeforeEquals(after: end) {
                    // "Ep = …", "Speed = …": the name of what's being worked out.
                    if runStart != nil { endRun(at: index) }
                    runStart = index
                    nameEnd = end
                } else if commandWords.contains(lower) {
                    endRun(at: index)
                    commandStart = index
                    runStart = nil
                } else if ["for", "when", "if", "where"].contains(lower), runStart != nil, nextWordIsLetter(after: end) {
                    // "… for x", "… when x = 4" carry on.
                } else if lower == "for", runStart != nil, Patterns.expression(pattern: #"^\s*[-−]?\s*(?:\d+(?:\.\d+)?π?|π)(?:/\d+)?\s?°?\s*[<≤⩽]\s*[A-Za-zθ]\s*[<≤⩽]"#)?
                    .firstMatch(in: String(characters[end...]), range: NSRange(location: 0, length: String(characters[end...]).utf16.count)) != nil {
                    // "cos x = 0.3 for −π ≤ x ≤ π": which answers are wanted, and in radians. Without it others are given.
                } else if lower == "of", let start = runStart,
                          String(characters[start..<index]).range(of: #"(?:\d\s*/\s*\d+|\d ?%|[½¼¾⅓⅔⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞⅐⅑⅒])\s*$"#, options: .regularExpression) != nil,
                          String(characters[end...]).range(of: #"^\s*(?:£|\$|€)?\s*[\d√(]"#, options: .regularExpression) != nil {
                    // "2/5 of 90", "15% of 60": the 2/5 isn't a sum by itself.
                } else if ["from", "to"].contains(lower), runStart != nil,
                          case let before = String(characters[(commandStart ?? runStart!)..<index]).lowercased(), before.contains("∫") || before.contains("integra")
                            || (commandStart != nil && String(characters[end...]).range(of: #"^\s*[-−]?\s*[\dπ√∞]"#, options: .regularExpression) != nil) {
                    // "integrate … from 0 to 3" (and not "Simplify 8x + 4 to its simplest form", where it's a word)
                } else {
                    // Two or three small letters hard up against the number before them are a
                    // product of letters where the last has a power, "½at²". Without a power
                    // there's no telling a product from a word, and what's before it isn't the
                    // sum that's written ("s = 1/2" from s = ½at): it's dropped, unless the
                    // letters are a unit, "12cm".
                    let isGlued = runStart != nil && index > 0 && (characters[index - 1].isNumber || ")²³".contains(characters[index - 1]))
                        && word.count <= 3 && word.allSatisfy(\.isLowercase)
                    let hasPower = end < characters.count && "^²³⁴⁵⁶⁷⁸⁹".contains(characters[end])
                    // "π × 5 cm × 5 cm": what comes before the first unit is only the start of the sum.
                    let isInTheMiddle = runStart != nil && Quantities.isUnit(word) && characters[..<index].last(where: { $0 != " " })?.isNumber ?? false
                        && String(characters[end...].prefix(12)).range(of: #"^[²³]?\s*(?:[×÷*+−]|/\s*\d)\s*[\d(]"#, options: .regularExpression) != nil
                    if isGlued, hasPower {
                        // Part of the run.
                    } else if isGlued && !units.contains(lower) || isInTheMiddle {
                        runStart = nil
                        commandStart = nil
                    } else {
                        endRun(at: index)
                        commandStart = nil
                    }
                }
                index = end
                continue
            }
            let isMaths = character.isNumber || " .+-*/^%()=√∛π°'|_,!<>≤≥∫×÷−–·⋅∗[]{}²³⁴⁵⁶⁷⁸⁹⁰¹⁻⁺½¼¾⅓⅔⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞⅐⅑⅒₀₁₂₃₄₅₆₇₈₉".contains(character)
                || character == LineMender.unreadable || (pointed && "£$€".contains(character))
            if isMaths {
                if runStart == nil && character != " " { runStart = index }
            } else {
                endRun(at: index)
            }
            index += 1
        }
        endRun(at: characters.count)
        // "17 × 24 = 408. Work out 408 ÷ 2.4", "23 × 17 = 391 so 2.3 × 1.7 =": what's told comes first, and what's asked after it.
        if found.count > 1, let told = found.first, told.0.range(of: #"^[^=]*\d\s*[+\-−×÷*/]\s*\d[^=]*=\s*[-−]?[\d,.]*\d$"#, options: .regularExpression) != nil,
           let asked = found.dropFirst().first(where: { $0.1.lowerBound >= told.1.upperBound }),
           fixed.range(of: #"=\s*[-−]?[\d,.]*\d[\s.,;]*(?:so|hence|therefore|work out|calculate|find|write down|what is|use this)\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
            found = found.filter { $0.1.lowerBound >= asked.1.lowerBound }
        }
        return found.map { trimmed($0, characters) }
    }

    /// A problem with its range drawn in to the maths itself: no question number or spaces
    /// before it, no full stop after.
    private static func trimmed(_ found: (text: String, range: Range<Int>), _ characters: [Character]) -> (text: String, range: Range<Int>) {
        var lower = found.range.lowerBound, upper = min(found.range.upperBound, characters.count)
        while lower < upper, " ¦".contains(characters[lower]) { lower += 1 }
        while upper > lower, " ¦.,:;?!".contains(characters[upper - 1]) { upper -= 1 }
        return (found.text, lower..<upper)
    }

    /// A question asked in words that needs no guessing: "the remainder when 2^10 is divided
    /// by 7" is "2^10 mod 7".
    static func sentenceProblem(in line: String) -> (text: String, range: Range<Int>)? {
        guard !line.contains(LineMender.unreadable) else { return nil }
        if WordProblems.problem(line) != nil {
            return (line.replacingOccurrences(of: "¦", with: " ").trimmingCharacters(in: .whitespaces), 0..<line.count)
        }
        guard let parts = Parser.remainderParts(line), Parser.expression(parts.dividend) != nil else { return nil }
        let start = line.distance(from: line.startIndex, to: parts.range.lowerBound)
        let end = line.distance(from: line.startIndex, to: parts.range.upperBound)
        return ("\(parts.dividend) mod \(parts.modulus)", start..<end)
    }

    /// Whether text is a problem worth an answer: it has an operation, an equation or an
    /// instruction, not just a number or a letter.
    static func isWorthShowing(_ text: String, pointed: Bool = false) -> Bool {
        guard text.contains(where: \.isNumber) || text.contains(where: \.isLetter), !text.contains(LineMender.unreadable) else { return false }
        // A date, a phone number or a percentage on its own isn't a sum.
        let plain = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "–", with: "-")
        // Starting on a sign that needs something before it, "+ 10%": the front was cut off.
        // (But "+5 − +8" and "+3 + −7" are about signed numbers.)
        if let first = plain.first, "+×÷*/=".contains(first), !(pointed && plain.range(of: #"^\+\d[\d.]*\s*[-+×÷]\s*\(?[-+]\d"#, options: .regularExpression) != nil) { return false }
        // …nor is a score with its percentage after it, 7/10 (70%), or the size of a screen
        // or a picture, 1920 × 1080.
        var notSums = [#"^\d{1,4}([-/.])\d{1,2}\1\d{1,4}$"#, #"^\d+(-\d+){2,}$"#, #"^[-−]?\s*\d[\d,.]*\s*%?$"#,
                       #"\d\s*\(\s*\d+(\.\d+)?\s*%\s*\)$"#]
        // (Nor are 10C4, a class, and 2E5, a postcode, unless they're pointed at.)
        if !pointed { notSums += [#"^\d[\d,]{2,6}\s*[×xX*]\s*\d[\d,]{2,6}$"#, #"^\d+(\s*-\s*\d+){2,}$"#, #"^\d{1,3} ?[CPEe] ?\d{1,3}$"#] }
        for pattern in notSums {
            if plain.range(of: pattern, options: .regularExpression) != nil { return false }
        }
        // One thing over another over a third with nothing else is a reference or a code,
        // 24/8300/3H: nobody sets a sum that way.
        if plain.range(of: #"^[\w.]+(/[\w.]+){2,}$"#, options: .regularExpression) != nil { return false }
        // …and a number over a number with a capital after it, 8300/1H, is the name of a paper
        // or a part.
        if plain.range(of: #"^\d+/\d+[A-Z]{1,2}$"#, options: .regularExpression) != nil { return false }
        // P(6) = 3/5 says what a probability or a function comes to. It isn't P times 6.
        if plain.range(of: #"^[A-Za-z]\s*\(\s*-?\d+(\.\d+)?\s*\)\s*="#, options: .regularExpression) != nil { return false }
        // Numbers with their minus signs hard up against them and gaps between, "-10 -9",
        // are a row of numbers along an axis. A sum has room round its minus sign.
        if text.range(of: #"^\s*[-−]?\d[\d.,]*(\s+-\d[\d.,]*)+\s*$"#, options: .regularExpression) != nil { return false }
        // A power on a power: something read twice over, once in the line and once above it.
        if text.range(of: #"[²³⁴⁵⁶⁷⁸⁹]\s*\^|\^\(?\d*[²³⁴⁵⁶⁷⁸⁹]|\^\d+\^"#, options: .regularExpression) != nil { return false }
        // Brackets that don't pair up: the line was cut short, or runs on to the next.
        let opened = text.filter { "([{".contains($0) }.count, closed = text.filter { ")]}".contains($0) }.count
        guard opened == closed, let problem = Parser.problem(text) else { return false }
        switch problem.kind {
        case .solve where plain.hasSuffix("="):
            // "Solve 3(x − 4) =": what it equals was lost (read into the answer line after it).
            return false
        case .solve(let equations, _):
            // "c = 0" is an answer already, not a problem; so is "x = 4, y = 12".
            return !equations.allSatisfy { equation in
                let sides = [equation.left, equation.right]
                return sides.contains { if case .symbol = $0 { true } else { false } } && sides.contains { isPlainNumber($0) }
            }
        case .evaluate(let expr):
            // (7/8, √10, 5!, π × 2 pointed at: its value is what's wanted.)
            return hasOperation(expr) || (pointed && text.contains(where: { "/÷√∛!%".contains($0) }) && !plain.hasSuffix("%"))
        case .simplify(let expr):
            // "y = x²" is one line of a pair of equations, whatever there is to do to it.
            return hasOperation(expr) && (text.contains("=") || hasSomethingToSimplify(expr))
        default:
            return true
        }
    }

    /// Whether there's anything to do to an expression: terms to collect, a fraction, a
    /// function, or the same letter more than once. "x86" and "2ab" are just names.
    private static func hasSomethingToSimplify(_ expr: Expr) -> Bool {
        switch expr {
        case .number, .symbol, .constant:
            return false
        case .add, .function:
            return true
        case .power(let base, let exponent):
            if let power = exponent.number, power.isNegative || power.rational?.isInteger == false { return true }
            // (y³)²: powers of a power multiply.
            if case .power = base { return true }
            return hasSomethingToSimplify(base) || hasSomethingToSimplify(exponent)
        case .multiply(let factors):
            if factors.contains(where: hasSomethingToSimplify) { return true }
            // (3 × x × 4 has its numbers at different depths.)
            func numbers(_ factor: Expr) -> Int { if case .multiply(let inner) = factor { inner.reduce(0) { $0 + numbers($1) } } else { factor.number == nil ? 0 : 1 } }
            if factors.reduce(0, { $0 + numbers($1) }) > 1 { return true }
            // x² × x³: a letter that's there twice can be gathered up.
            var seen = Set<String>()
            for factor in factors {
                let letters = factor.symbols
                if !seen.isDisjoint(with: letters) { return true }
                seen.formUnion(letters)
            }
            return factors.filter { $0.number != nil }.count > 1
        }
    }

    /// 5, −2.5: a number with nothing to work out.
    private static func isPlainNumber(_ expr: Expr) -> Bool {
        if expr.number != nil { return true }
        if case .multiply(let parts) = expr, parts.count == 2, parts[0] == .minusOne, parts[1].number != nil { return true }
        return false
    }

    private static func hasOperation(_ expr: Expr) -> Bool {
        switch expr {
        case .number, .symbol, .constant: false
        case .multiply(let parts): !(parts.count == 2 && parts[0] == .minusOne && parts[1].number != nil)
        default: true
        }
    }

    /// "12ab ÷ 4b": runs of two or three letters that are letters multiplied, in a line that's nothing but terms and
    /// signs. (Not where one could be a word or a unit.)
    private static func isAllTerms(_ text: String) -> Bool {
        guard text.range(of: #"^(?:\(*\d*(?:\.\d+)?[a-z]{0,3}[²³⁴⁵⁶⁷⁸⁹]?\)*[²³]?(?:\s*[+\-−–×÷*/]\s*|\s*=?\s*$))+$"#, options: .regularExpression) != nil else { return false }
        let small: Set<String> = ["of", "or", "on", "in", "at", "to", "is", "am", "an", "as", "be", "by", "do", "go", "he", "if", "it", "me", "my", "no", "so", "up", "us", "we", "the", "and", "for", "are", "was", "not", "but", "all", "can", "has", "had", "its", "out", "how", "why", "who", "use", "per", "you", "ex", "old", "new", "odd", "add", "set", "pre", "non"]
        return text.split(whereSeparator: { !$0.isLetter }).allSatisfy { !small.contains(String($0)) && ($0.count == 1 || !Quantities.isUnit(String($0))) }
    }

    /// Words that aren't maths or instructions.
    private static func containsProse(_ text: String) -> Bool {
        let allowed = mathsWords.union(commandWords).union([
            "for", "when", "if", "where", "from", "to", "and", "of", "the", "with", "respect", "wrt", "what", "is", "find",
            "value", "work", "out", "derivative", "integral", "fully", "completely", "square", "cube", "root", "squared",
            "cubed", "mod", "remainder", "divided", "by", "compute", "determine", "hence", "following", "expression", "equation",
            "times", "multiplied", "plus", "minus", "add", "take", "away", "subtract", "what's",
            "equations", "simultaneous", "simultaneously", "given", "that", "these", "pair", "increase", "decrease", "reduce",
        ])
        let words = text.split(whereSeparator: { !$0.isLetter }).map { $0.lowercased() }
        return words.contains { $0.count > 1 && !allowed.contains($0) && !($0.count == 2 && $0.first == "d") }
    }

    /// Fixes what text recognition commonly gets wrong, keeping every character in place:
    /// × read as x, √ as V or J, ∫ as J or [, 0 as O, stray letters from other alphabets, and
    /// superscripts read as plain digits (x2 for x²).
    /// Whether the one l or I standing alone in a line is more likely a 1, or a mark at its end,
    /// than a letter of the sum: there's just the one, and what other letters there are are the
    /// usual unknowns. ("A = l × w", "l + l" and "4 × l = 20" have it for a letter.)
    private static func isLNotALetter(_ characters: [Character]) -> Bool {
        var lone: [Character] = []
        for (index, character) in characters.enumerated() where character.isLetter && character != "π" {
            guard index == 0 || !characters[index - 1].isLetter, index + 1 >= characters.count || !characters[index + 1].isLetter else { continue }
            lone.append(character)
        }
        guard lone.filter({ "lI".contains($0) }).count == 1 else { return false }
        let others = lone.filter { !"lI".contains($0) }
        if others.isEmpty {
            guard let equals = characters.lastIndex(of: "=") else { return true }
            return !characters[(equals + 1)...].contains { $0.isNumber } || !characters[..<equals].contains { "lI".contains($0) }
        }
        return others.allSatisfy { "xyznXYZ".contains($0) }
    }

    static func fixSlips(_ text: String) -> [Character] {
        var characters = SumText.withDots(Array(text).map { Parser.lookalikes[$0] ?? $0 })
        let count = characters.count
        func previous(_ index: Int) -> Character? {
            var i = index - 1
            while i >= 0, characters[i] == " " { i -= 1 }
            return i >= 0 ? characters[i] : nil
        }
        func next(_ index: Int) -> Character? {
            var i = index + 1
            while i < count, characters[i] == " " { i += 1 }
            return i < count ? characters[i] : nil
        }
        /// Whether what ends just before `end` is a term's letters, "3a", "x", "5xy", and not the end of a word ("Solve").
        func isTerm(endingAt end: Int) -> Bool {
            var last = end
            while last >= 0, characters[last] == " " { last -= 1 }
            var first = last
            while first >= 0, characters[first].isLetter { first -= 1 }
            return last - first == 1 || ((2...3).contains(last - first) && first >= 0 && characters[first].isNumber)
        }
        /// Whether a × is written close up between one term and the next, "3a×4b", "a×a": nothing there looks like the letter x.
        func isBetweenTerms(_ index: Int) -> Bool {
            guard index > 0, index + 1 < count, isTerm(endingAt: index - 1), characters[index - 1].isLetter else { return false }
            return characters[index + 1].isNumber || characters[index + 1] == "(" || characters[index + 1].isLetter
        }
        /// Whether a × (or an x) is followed by a negative number: "−12 × −8", "3 × −2". The
        /// minus is hard up against its number, where a take-away sign has a space after it
        /// ("3x − 8"). Set with no spaces at all, "3×−8", it's a times sign unless the line
        /// goes on to say what it equals ("3×−8=10" is 3x − 8 = 10).
        func isTimesNegative(_ index: Int) -> Bool {
            // (After a letter too, "−3a × −5b", where the × stands clear of it: hard up, "3a×", may be 3ax.)
            guard let before = previous(index), before.isNumber || ")π²³%°".contains(before) || (index > 0 && characters[index - 1] == " " && isTerm(endingAt: index - 1)) else { return false }
            var sign = index + 1
            while sign < count, characters[sign] == " " { sign += 1 }
            guard sign + 1 < count, "-−–".contains(characters[sign]) else { return false }
            let isSpaced = index > 0 && characters[index - 1] == " "
            guard characters[sign + 1].isNumber || "(√π.".contains(characters[sign + 1]) || (isSpaced && characters[sign + 1].isLetter) else { return false }
            if isSpaced { return true }
            // ("(4× −5)": hard up against the number before it, it's an x.)
            if sign > index + 1 { return false }
            guard characters[index] == "×" else { return false }
            guard let equals = characters.lastIndex(of: "=") else { return true }
            return next(equals) == nil || next(equals) == "?"
        }
        /// Whether the number after a character is a factorial, the 3! of "5x3!".
        func isFactorial(after index: Int) -> Bool {
            var i = index + 1
            while i < count, characters[i] == " " || characters[i].isNumber { i += 1 }
            return i < count && characters[i] == "!"
        }
        /// Whether what follows is a root with its number in front of it, ³√8: that's no power of what comes before.
        func isRootIndex(after index: Int) -> Bool {
            var i = index + 1
            while i < count, characters[i] == " " { i += 1 }
            return i + 1 < count && "³⁴⁵⁶⁷⁸⁹".contains(characters[i]) && (characters[i + 1] == "√" || (characters[i + 1] == " " && i + 2 < count && characters[i + 2] == "√"))
        }
        /// Whether π, or pi, is what's next to a character on that side, with nothing but space between.
        func isPi(before index: Int) -> Bool {
            var i = index - 1
            while i >= 0, characters[i] == " " { i -= 1 }
            return i >= 0 && (characters[i] == "π" || (characters[i] == "i" && i > 0 && "pP".contains(characters[i - 1]) && (i < 2 || !characters[i - 2].isLetter)))
        }
        func isPi(after index: Int) -> Bool {
            var i = index + 1
            while i < count, characters[i] == " " { i += 1 }
            return i < count && (characters[i] == "π" || ("pP".contains(characters[i]) && i + 1 < count && characters[i + 1] == "i" && (i + 2 >= count || !characters[i + 2].isLetter)))
        }
        /// Whether what's just before is a function to a power, "sin^2 x": the x is what it's of, not a times sign.
        func isFunctionPower(before index: Int) -> Bool {
            var i = index - 1
            while i >= 0, characters[i] == " " { i -= 1 }
            if i >= 0, characters[i] == ")" { i -= 1 }
            while i >= 0, characters[i].isNumber || "-−".contains(characters[i]) { i -= 1 }
            if i >= 0, characters[i] == "(" { i -= 1 }
            return i > 0 && characters[i] == "^" && characters[i - 1].isLetter && (i < 2 || characters[i - 2].isLetter)
        }
        func isAlone(_ index: Int) -> Bool {
            (index == 0 || !characters[index - 1].isLetter) && (index + 1 >= count || !characters[index + 1].isLetter)
        }

        // Question numbers ("1.", "b)", "Q3") separate problems; they aren't part of the maths.
        // "1." only counts at the start: "… is 2. The 5th …" ends a sentence. A number before a
        // closing bracket, as in 7(x − 2), isn't one either.
        // A time of day, 21:42, isn't a division, and nothing beside it is maths.
        if let regex = Patterns.expression(pattern: #"(?<![\d.])\d{1,2}:\d{2}(?::\d{2})?(?![\d.])"#) {
            let text = String(characters)
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range, in: text) else { continue }
                let start = text.distance(from: text.startIndex, to: range.lowerBound)
                for i in start..<min(start + text.distance(from: range.lowerBound, to: range.upperBound), count) { characters[i] = "¦" }
            }
        }
        let marks = String(characters)
        for pattern in [#"(?:^|¦)\s*(\(?\d{1,2}\.)(?=\s)"#,
                        #"(?:^|(?<=\s))(\(?\d{1,2}\)|\(?[a-hA-H]\)|Q\d{1,2}[.:]?|\((?:[a-zA-Z]|i{2,3}|iv|vi{1,3}|ix|xi{0,2})\))(?=\s|$)"#,
                        // Marks for a question, "[2 marks]", "(1)", and what's left of them where
                        // the area cuts through them at the end: "[2 mar", "(1", "(".
                        #"(?i)(?<=\s)([\[(]\s*\d{1,2}\s*(?:marks?|mar|ma)\s*[\])]?)(?=\s|$)"#,
                        // "25 − 3 × 4 [2]": a whole number alone in square brackets, after the sum, is the marks for it.
                        #"(?<=[\w)\]²³⁴⁵⁶⁷⁸⁹⁰¹%°!=.?½¼¾])\s*(\[\s?\d{1,2}\s?\])(?=\s*(?:$|¦|\(?[a-zA-Z]{1,3}\)|[A-Z][a-z]|\d{1,2}[.)]?\s))"#,
                        #"(?<=\s)(\[[^\]]{0,7}|\(\s*\d{0,2}\s*[^\s\d()+\-−×÷=]{0,2})$"#,
                        // What's said about an answer already there: "= 2.8 (1 d.p.)", "= 42 (correct)".
                        #"(?i)=\s*[-−]?[\d.]+\s*(\((?:(?:to )?\d ?(?:d\.? ?p\.?|s\.? ?f\.?)|correct)\))\s*$"#,
                        // A line to write the answer on, "………", "______", or the edge of one.
                        #"(?:^|(?<=\s))([_…·•]+|[.\-–—]{4,})(?=\s|$)"#,
                        // A bracket of a label cut off by the area, ") 36 + 47".
                        #"^\s*([)\]])(?=\s)"#,
                        #"(?:^|¦)\s*((?:[a-zA-Z]|i{2,3}|iv|vi{1,3}|ix|xi{0,2})\))(?=\s)"#,
                        // "6.0.5x + 1.5": two full stops can't both be in one number.
                        #"^\s*(\d{1,2}\.)(?=\d+\.\d)"#,
                        // "(+)", "()": a label whose letter was misread or lost.
                        #"^\s*(\((?![-−+]\d)[^()\s\d]{0,2}\))(?=\s)"#,
                        // "Example 3.", "Question 2:" number the questions too.
                        #"(?i)\b(?:example|question|exercise|problem|part)\s+(\d{1,2}[.:)]?)(?=\s)"#,
                        // "(j)7 × 8": a letter in brackets at the start is a label even hard up against the maths.
                        #"(?:^|¦)\s*(\((?:[a-zA-Z]|i{2,3}|iv|vi{1,3}|ix|xi{0,2})\))(?=[\dA-Za-z√∫|])"#] {
            guard let regex = Patterns.expression(pattern: pattern) else { continue }
            for match in regex.matches(in: marks, range: NSRange(marks.startIndex..., in: marks)) {
                guard let range = Range(match.range(at: 1), in: marks) else { continue }
                let before = marks[..<range.lowerBound]
                // (A bracket that closes nothing, the question's own "18)", doesn't make up for one that's open:
                // the "1)" of "18) Solve 3^(2x + 1) − 28(3^x) + 9 = 0" isn't a number for a question.)
                let opened = before.reduce(0) { $1 == "(" ? $0 + 1 : $1 == ")" ? max($0 - 1, 0) : $0 }
                if opened > 0, !marks[range].hasPrefix("(") { continue }
                let start = marks.distance(from: marks.startIndex, to: range.lowerBound)
                let length = marks.distance(from: range.lowerBound, to: range.upperBound)
                for i in start..<min(start + length, count) { characters[i] = "¦" }
            }
        }

        // "2.x² − 5x": a question number that's lost its space. It can't be a decimal.
        for index in 0..<count where characters[index].isNumber {
            guard index == 0 || characters[index - 1] == " " || characters[index - 1] == "(" else { continue }
            var end = index
            while end < count, characters[end].isNumber { end += 1 }
            guard end - index <= 2, end + 1 < count, characters[end] == ".",
                  characters[end + 1].isLetter || "(√∫|".contains(characters[end + 1]) else { continue }
            for i in index...end { characters[i] = "¦" }
        }

        // |x − 3| with its bars read as I or l.
        let barred = String(characters)
        if let regex = Patterns.expression(pattern: #"(?<![A-Za-z0-9.])[Il|]((?:(?![A-Za-z]{2})[^Il|=¦]){1,24}?[0-9a-z)])[Il|](?![A-Za-z0-9(])"#) {
            for match in regex.matches(in: barred, range: NSRange(barred.startIndex..., in: barred)) {
                guard let range = Range(match.range, in: barred) else { continue }
                let start = barred.distance(from: barred.startIndex, to: range.lowerBound)
                let end = barred.distance(from: barred.startIndex, to: range.upperBound) - 1
                characters[start] = "|"
                characters[end] = "|"
            }
        }

        // ∫ … dx: the integral sign comes back as J, S, [, ( or 1.
        if let first = characters.firstIndex(where: { $0 != " " && $0 != "¦" }),
           let last = characters.lastIndex(where: { !" .,;:?".contains($0) }), last - first >= 3,
           characters[last].isLetter, characters[last - 1] == "d", !characters[last - 2].isLetter {
            let sign = characters[first]
            let after = first + 1 < count ? characters[first + 1] : " "
            let unclosed = characters.filter { $0 == "(" || $0 == "[" }.count > characters.filter { $0 == ")" || $0 == "]" }.count
            let looksLikeIt: Bool
            switch sign {
            case "∫", "ʃ", "ƒ", "Г", "/": looksLikeIt = true
            case "[", "(": looksLikeIt = unclosed
            case "J", "S", "f": looksLikeIt = !after.isLetter
            case "1", "I", "l", "|": looksLikeIt = !after.isNumber
            default: looksLikeIt = false
            }
            if looksLikeIt { characters[first] = "∫" }
        }

        // A line of surds with its root signs read as V or J, and its times signs as X:
        // "2V3 X 3V5", "V3XV5". Where the line has no other letters, a capital V or J straight
        // before a number or a bracket is a root sign wherever it stands, and an X between a
        // number and a root sign is a times sign.
        let lettersRead = characters.filter(\.isLetter)
        if lettersRead.contains(where: { "VJ".contains($0) }), lettersRead.allSatisfy({ "VJXx".contains($0) }) {
            for index in 0..<count where "VJ".contains(characters[index]) {
                guard let after = next(index), after.isNumber || after == "(" else { continue }
                characters[index] = "√"
            }
            for index in 0..<count where "Xx".contains(characters[index]) {
                guard let before = previous(index), before.isNumber || before == ")", let after = next(index), after == "√" || after.isNumber || after == "(" else { continue }
                if characters[index] == "X" || after == "√" { characters[index] = "×" }
            }
        }

        // In(7), In x: the natural log, its l read as a capital I.
        for index in 0..<max(count - 2, 0) where characters[index] == "I" && characters[index + 1] == "n" && (index == 0 || !characters[index - 1].isLetter) {
            if characters[index + 2] == "(" || (characters[index + 2] == " " && index + 3 < count && (characters[index + 3].isNumber || "xe(".contains(characters[index + 3]))
                && (index + 4 >= count || !characters[index + 4].isLetter)) { characters[index] = "l" }
        }

        for index in 0..<count {
            let character = characters[index]
            // A × with nothing to multiply on its left, or an operator straight after, is the letter x.
            if character == "×" {
                let before = previous(index), after = isRootIndex(after: index) ? "√" : next(index)
                if before == nil || "+-−=(×÷*/".contains(before!) || after.map({ "=)^²³".contains($0) }) == true
                    || (after.map({ "+-−".contains($0) }) == true && !isTimesNegative(index))
                    // (b × h, π × 5²: with room on both sides, or after π, it's a times sign.)
                    || (before!.isLetter && before! != "π" && !(characters[index - 1] == " " && index + 1 < count && characters[index + 1] == " ") && !isTimesNegative(index) && !isBetweenTerms(index)) {
                    characters[index] = "x"
                }
            }
            // x⅔, (x − 3)½: a superscript 2 read as a fraction.
            if character == "⅔" || character == "½", index > 0, characters[index - 1].isLetter || characters[index - 1] == ")" {
                characters[index] = "²"
            }
            // (x − I): a 1 read as a capital I or a small L, standing alone between signs. (Not
            // after a number: "4I = 12" may have I for its unknown.)
            if "Il".contains(character), isAlone(index), isLNotALetter(characters),
               let before = previous(index), let after = next(index),
               "+-−×÷*/=(".contains(before), ")+-−×÷*/=".contains(after) {
                characters[index] = "1"
            }
            // 5^l, 5^O: a power of 1 or 0 read as a letter.
            if index > 0, characters[index - 1] == "^", index + 1 >= count || !characters[index + 1].isLetter {
                if "lI|".contains(character) { characters[index] = "1" }
                if "oO".contains(character) { characters[index] = "0" }
            }
            // 3•5: the same raised dot as 3·5, a times sign or a point by what's round it (`SumText.withDots`).
            if character == "•", index > 0, index + 1 < count, characters[index - 1].isNumber, characters[index + 1].isNumber {
                characters[index] = "·"
            }
            // 12 x 3: the letter x between numbers is a times sign. So is one after a degree
            // sign or before sin, cos or tan, with a space either side: cos 30° x sin 45°.
            if character == "x" || character == "X" {
                var rest = index + 1
                while rest < count, characters[rest] == " " { rest += 1 }
                let word = String(characters[rest..<min(rest + 3, count)]).lowercased()
                let spaceBefore = index > 0 && characters[index - 1] == " ", spaceAfter = index + 1 < count && characters[index + 1] == " "
                let isSpaced = spaceBefore && spaceAfter
                // (Before a root sign a space on either side is enough, "√10 x√3", "√11x √10":
                // a letter x times a root is written hard up against both, 3x√2.)
                let beforeRoot = (next(index).map { "√∛∜".contains($0) } ?? false || isRootIndex(after: index)) && (spaceBefore || spaceAfter || character == "X")
                // (Spaced out between a number or a power and a letter, a^3 x a^4, it's × too:
                // a letter x is written hard up against what it multiplies.)
                let beforeLetter = isSpaced && next(index).map { $0.isLetter && $0 != "x" } == true
                    && word.first.map { $0.isLetter } == true && (word.count < 2 || !word.dropFirst().first!.isLetter)
                // (π x 5², 2 x π, pi x 36.)
                let besidePi = isSpaced && (isPi(before: index) || (previous(index)?.isNumber == true && isPi(after: index)))
                if let before = previous(index), before.isNumber || ")]}".contains(before) || besidePi || (isSpaced && "°%!½¼¾⅓⅔".contains(before)) || (beforeLetter && "²³⁴⁵⁶⁷⁸⁹".contains(before)),
                   let after = next(index), after.isNumber || after == "(" || (isSpaced && ["sin", "cos", "tan", "log"].contains(word)) || beforeRoot || beforeLetter || (isSpaced && (isPi(after: index) || SumText.vulgar[after] != nil)),
                   spaceBefore || character == "X" || beforeRoot, !isFunctionPower(before: index) {
                    characters[index] = "×"
                }
                // "8!/(5!x3!)", "4!x5": nobody writes a letter straight after a factorial.
                if characters[index] == "x" || characters[index] == "X", let before = previous(index), let after = next(index), after.isNumber || after == "(",
                   before == "!" || (before.isNumber && isFactorial(after: index)) { characters[index] = "×" }
                // "3 kg x 9.8", "22 x £4.62": between an amount and another.
                if characters[index] != "×", isSpaced, let after = next(index), after.isNumber || "£$€(√π".contains(after) {
                    var back = index - 1
                    while back >= 0, characters[back] == " " { back -= 1 }
                    var from = back
                    while from >= 0, characters[from].isLetter { from -= 1 }
                    let unit = back > from ? String(characters[(from + 1)...back]) : ""
                    var number = from
                    while number >= 0, characters[number] == " " { number -= 1 }
                    if (unit.isEmpty && "£$€".contains(after) && back >= 0 && characters[back].isNumber)
                        || (!unit.isEmpty && (unit == "p" || Quantities.isUnit(unit)) && number >= 0 && (characters[number].isNumber || characters[number] == "/")) { characters[index] = "×" }
                }
                // "2x4.6", "12x65": a letter isn't followed by a number of more than one digit
                // (one digit may be its power, read on the line: "2x3" for 2x³).
                if characters[index] == "x", index > 0, characters[index - 1].isNumber, index + 2 < count, characters[index + 1].isNumber,
                   characters[index + 2].isNumber || (characters[index + 2] == "." && index + 3 < count && characters[index + 3].isNumber) { characters[index] = "×" }
                // "−22 x −8": times a negative number, set with spaces.
                if characters[index] != "×", spaceBefore, let before = previous(index), before.isNumber || before == ")" || (before.isLetter && index + 1 < count && characters[index + 1] == " "), isTimesNegative(index) { characters[index] = "×" }
            }
            // √ read as a slash at the start of the maths, after a word: "Calculate /(25 + 144)".
            if character == "/", index + 1 < count, characters[index + 1].isNumber || characters[index + 1] == "(" {
                var back = index - 1
                while back >= 0, characters[back] == " " { back -= 1 }
                var wordStart = back
                while wordStart >= 0, characters[wordStart].isLetter { wordStart -= 1 }
                if back < 0 || (back - wordStart >= 2 && index > 0 && characters[index - 1] == " ") { characters[index] = "√" }
            }
            // √ read as V, v or J: "V144", "J(x + 1)"
            if "VJ".contains(character) || (character == "v" && index + 2 < count && characters[index + 2].isNumber),
               index + 1 < count, characters[index + 1].isNumber || characters[index + 1] == "(",
               index == 0 || " +-−*/^(×÷=".contains(characters[index - 1]) {
                characters[index] = "√"
            }
            // A letter O or l inside a number.
            if "Oo".contains(character) || "lI|".contains(character) {
                let left = index > 0 ? characters[index - 1] : nil
                let right = index + 1 < count ? characters[index + 1] : nil
                let digitBeside = (left?.isNumber ?? false) && (right?.isNumber ?? false)
                if digitBeside { characters[index] = "Oo".contains(character) ? "0" : "1" }
            }
            // (In "x² + 2x − 15 = Q", what it equals at the end.)
            if character == "Q", isAlone(index), previous(index) == "=", next(index) == nil, characters.contains(where: \.isNumber),
               characters.contains("x") || characters.contains("X"), characters.filter({ $0 == "Q" }).count == 1 {
                characters[index] = "0"
            }
            // An o on its own is a zero: "from o to 3", "= O".
            if "oOøØ".contains(character), isAlone(index) {
                characters[index] = "0"
            }
            // X, Y and Z on their own are x, y and z: capitals are rare there, and often misread.
            if "XYZ".contains(character), characters[index] == character, isAlone(index) {
                characters[index] = Character(character.lowercased())
            }
        }

        // 5° + 5^1: a raised nought read as a degree sign, in a line with other powers and
        // nothing to do with angles.
        let line = String(characters).lowercased()
        if line.contains("°"), line.contains(where: { "^²³⁴⁵⁶⁷⁸⁹¹".contains($0) }),
           line.range(of: #"sin|cos|tan|angle|bearing"#, options: .regularExpression) == nil {
            for index in 0..<count where characters[index] == "°" && index > 0 && characters[index - 1].isNumber { characters[index] = "⁰" }
        }

        // Letters from other alphabets that have no business in maths: Vision adds them at the
        // ends of lines, and in place of characters it can't make out.
        for index in 0..<count {
            let character = characters[index]
            guard character.isLetter, !character.isASCII, Parser.superscripts[character] == nil, Parser.subscripts[character] == nil else { continue }
            let isGreek = character.unicodeScalars.allSatisfy { (0x370...0x3FF).contains($0.value) }
            if !isGreek { characters[index] = " " }
        }

        // 3+4x2−6÷3: with no other letters and nothing after an =, an x between numbers is ×.
        let letters = Set(characters.filter { $0.isLetter })
        if letters == ["x"] {
            let places = characters.indices.filter { characters[$0] == "x" }
            let allBetweenNumbers = places.allSatisfy { index in
                guard let before = previous(index), let after = next(index) else { return false }
                return (before.isNumber || before == ")") && (after.isNumber || after == "(")
            }
            let equals = characters.lastIndex(of: "=")
            let asksOnly = equals.map { next($0) == nil || next($0) == "?" } ?? true
            if allBetweenNumbers, asksOnly, !characters.contains("^") {
                for index in places { characters[index] = "×" }
            // 7x6=42: what's after the = is what they multiply to, so nothing is unknown. (With x a letter it would
            // be 7x⁶ = 42, and nobody sets that.)
            } else if allBetweenNumbers, let equals, characters.filter({ $0 == "=" }).count == 1, !characters.contains(where: { "^√¦".contains($0) }) {
                var product = characters
                for index in places { product[index] = "×" }
                func value(_ side: ArraySlice<Character>) -> Double? {
                    let text = String(side).trimmingCharacters(in: .whitespaces)
                    return text.contains(where: \.isNumber) ? Parser.expression(text).flatMap { $0.symbols.isEmpty ? $0.evaluate() : nil } : nil
                }
                if let left = value(product[..<equals]), let right = value(product[(equals + 1)...]), abs(left - right) < 1e-9 * max(1, abs(right)) { characters = product }
            }
        }

        // x2 + 3x: a digit straight after a lone letter was a superscript. (Not the 5 of 3.2e5, or the 4 of 10C4.
        // Nor a lowered one: T₂ is the second T.)
        let sum = String(characters)
        let kept = (SumText.powersOfTen(in: sum).map(\.whole) + SumText.choices(in: sum).map(\.range)).map {
            sum.distance(from: sum.startIndex, to: $0.lowerBound)..<sum.distance(from: sum.startIndex, to: $0.upperBound)
        }
        for index in 1..<max(count, 1) where characters[index].isNumber && !("₀"..."₉").contains(characters[index]) && characters[index - 1].isLetter && !kept.contains(where: { $0.contains(index) }) {
            let letterAlone = index < 2 || !characters[index - 2].isLetter
            let digitAlone = index + 1 >= count || !characters[index + 1].isNumber && characters[index + 1] != "."
            if letterAlone && digitAlone, let digit = characters[index].wholeNumberValue, digit >= 2 && digit <= 9 {
                let superscripts: [Character] = ["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"]
                characters[index] = superscripts[digit]
            }
        }
        // (x − 3)2 + 1: a lone digit straight after a closing bracket was a superscript too.
        // Nobody writes a number after a bracket to multiply by it.
        for index in 1..<max(count, 1) where characters[index].isNumber && characters[index - 1] == ")" {
            let digitAlone = index + 1 >= count || " +-−=×÷)".contains(characters[index + 1])
            if digitAlone, let digit = characters[index].wholeNumberValue, digit >= 2 && digit <= 9 {
                let superscripts: [Character] = ["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"]
                characters[index] = characters[index].isASCII && digit > 3 && isAfterSum(String(characters[..<index])) ? LineMender.unreadable : superscripts[digit]
            }
        }
        return characters
    }
}

/// Maths laid out in two dimensions, put back on one line: a fraction's top and bottom are
/// separate pieces of text, one above the other.
enum Layout {
    struct Item: Sendable {
        var text: String
        var box: CGRect
        /// Whether the ink bears out every word of it.
        var isChecked = true
        var isFraction = false
    }

    /// Lines with stacked fractions joined up, "(h)/(6) + (2h)/(9)", or none if nothing is
    /// stacked.
    static func linearize(_ words: [Item], hasBar: (CGRect, CGRect) -> Bool = { _, _ in true }) -> [Item] {
        var used = Set<Int>()
        var items: [Item] = []
        let order = words.indices.sorted { words[$0].box.minY < words[$1].box.minY }
        for i in order where !used.contains(i) {
            let top = words[i]
            guard isMathy(top.text) else { continue }
            let below = words.indices.filter { j in
                j != i && !used.contains(j) && isStacked(top.box, over: words[j].box) && isMathy(words[j].text)
                    && hasBar(top.box, words[j].box)
            }
            guard let j = below.min(by: { words[$0].box.minY < words[$1].box.minY }) else { continue }
            items.append(Item(text: "(\(clean(top.text)))/(\(clean(words[j].text)))", box: top.box.union(words[j].box),
                              isChecked: top.isChecked && words[j].isChecked, isFraction: true))
            used.insert(i)
            used.insert(j)
        }
        guard !items.isEmpty else { return [] }
        for k in words.indices where !used.contains(k) { items.append(words[k]) }
        // Rows: items whose middles are level, left to right.
        var rows: [[Item]] = []
        for item in items.sorted(by: { $0.box.minX < $1.box.minX }) {
            if let index = rows.firstIndex(where: { row in row.contains { abs($0.box.midY - item.box.midY) < 0.45 * max($0.box.height, item.box.height) } }) {
                rows[index].append(item)
            } else {
                rows.append([item])
            }
        }
        // Only the rows with a fraction in them: the rest read well enough as they are.
        return rows.filter { $0.contains(where: \.isFraction) }.map { row in
            Item(text: row.map(\.text).joined(separator: " "), box: row.dropFirst().reduce(row[0].box) { $0.union($1.box) },
                 isChecked: row.allSatisfy(\.isChecked), isFraction: true)
        }
    }

    /// Short and made of numbers, single letters and signs: the top or bottom of a fraction,
    /// not a word in a sentence.
    private static func isMathy(_ text: String) -> Bool {
        let letters = text.filter(\.isLetter)
        return text.count <= 8 && (text.contains(where: \.isNumber) || letters.count <= 2) && !text.hasSuffix(".")
    }

    /// `top` is directly over `bottom`, close enough to be a fraction.
    private static func isStacked(_ top: CGRect, over bottom: CGRect) -> Bool {
        guard bottom.minY > top.midY else { return false }
        let gap = bottom.minY - top.maxY
        let overlap = min(top.maxX, bottom.maxX) - max(top.minX, bottom.minX)
        return gap < 0.9 * max(top.height, bottom.height) && overlap > 0.4 * min(top.width, bottom.width)
    }

    private static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces)
    }
}
