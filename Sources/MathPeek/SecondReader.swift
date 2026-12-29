import CoreGraphics
import Foundation

/// Two readers are better than one. Vision reads words well, and on maths makes the same
/// mistakes at any size: a 9 as N, √ as J, π as t, a raised −1 as a tilde. MathPeek's own
/// character reader (`GlyphReader`) was made for maths and makes different ones. Each piece of
/// maths in a line is read by both:
///
/// - The same characters: it's right, and needs no more checking.
/// - Different ones, and the character reader is sure of every one of its own: they're used.
/// - Different ones, and it isn't sure: the line is left as it was, but not taken as certain.
enum SecondReader {
    /// How sure the character reader has to be of its least sure character for its reading to
    /// be used over Vision's, and for a line that Vision made nothing of.
    static let sure: Float = 0.9
    static let sureAlone: Float = 0.95

    /// Test tools only: what was made of each piece.
    nonisolated(unsafe) static var trace: ((String) -> Void)?

    /// A line's reading gone over against its ink. `isSettled`: every piece of maths in it was
    /// read the same way twice, or read surely.
    static func settled(_ line: LineMender.Mended, in ink: Ink) -> (line: LineMender.Mended, isSettled: Bool) {
        var characters = Array(line.text)
        guard !line.tokens.isEmpty, line.tokens.allSatisfy({ $0.range.upperBound <= characters.count }) else { return (line, false) }
        let tokensOfLine = line.tokens
        if line.text.contains("In") { characters = withLogs(characters, line.tokens) }
        // The pieces of maths: the tokens between its words.
        var pieces: [Range<Int>] = []
        var start: Int?
        for (index, token) in line.tokens.enumerated() {
            if isWord(String(characters[token.range])) {
                if let from = start { pieces.append(from..<index) }
                start = nil
            } else if start == nil {
                start = index
            }
        }
        if let from = start { pieces.append(from..<line.tokens.count) }
        // Without a question's label in front ("3 (a)", "4.") and its marks or answer line behind
        // ("[2 marks]", "_____"): they're cut short as often as not, and say nothing of the sum.
        func written(_ index: Int) -> String { String(characters[line.tokens[index].range]) }
        var labels: Set<Int> = []
        pieces = pieces.compactMap { piece in
            var from = piece.lowerBound, to = piece.upperBound
            if let marks = (from..<to).first(where: { $0 > from && Self.isMarks(written($0), isLast: $0 == to - 1) }) { to = marks }
            while from < to - 1, Self.isLabel(written(from), next: written(from + 1), isFirst: from == 0) { labels.insert(from); from += 1 }
            return from < to ? from..<to : nil
        }
        let hasSmall = line.text.range(of: #"(?<![A-Za-z])[A-Za-z]n?(?:[,.;'’‚„]{2,}|_)"#, options: .regularExpression) != nil
        pieces = pieces.filter { piece in
            line.tokens[piece].contains { token in characters[token.range].contains { $0.isNumber || "+-−–=×÷/√∛^<>≤≥()|!%π~*".contains($0) } }
                || (piece.count == line.tokens.count && characters.count <= 12)
                || (piece.count == 1 && piece.lowerBound > 0 && isPerhapsPi(String(characters[line.tokens[piece.lowerBound].range])))
                // (A round letter after a sine, "sin O": θ, as likely as not.)
                || piece.dropLast().contains { ["sin", "cos", "tan", "sec", "cosec", "cot"].contains(written($0)) && ["O", "o", "Q", "e", "D"].contains(written($0 + 1).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:?"))) }
                // (Two commas after a letter: something small beside its foot, x₁. In a line with one, one comma is enough.)
                || line.tokens[piece].contains { String(characters[$0.range]).range(of: hasSmall ? #"^[A-Za-z]n?[,.;'’‚„]+$"# : #"^[A-Za-z]n?[,.;'’‚„]{2,}$"#, options: .regularExpression) != nil }
        }
        guard !pieces.isEmpty else { return (LineMender.Mended(text: String(characters), tokens: line.tokens), false) }

        var text: [Character] = []
        var tokens: [LineMender.Token] = []
        var isSettled = true
        func add(_ token: LineMender.Token, _ written: some Collection<Character>, at offset: Int) {
            var token = token
            token.range = offset..<(offset + written.count)
            tokens.append(token)
        }
        var index = 0
        while index < line.tokens.count {
            if !text.isEmpty { text.append(" ") }
            guard let piece = pieces.first(where: { $0.lowerBound == index }) else {
                var token = line.tokens[index]
                // (A word is Vision's to read.)
                if isWord(String(characters[token.range])) { token.isSettled = true }
                // (Whether "Q19" was read right says nothing of what it asks.)
                if labels.contains(index) { token.isChecked = true; token.isSuspect = false }
                add(token, characters[token.range], at: text.count)
                text += characters[token.range]
                index += 1
                continue
            }
            let own = line.tokens[piece]
            let written = own.map { String(characters[$0.range]) }.joined(separator: " ")
            var box = own.reduce(CGRect.null) { $0.union($1.box) }
            // Vision's boxes are loose, and as often tight: what's read runs to half-way to the
            // next word either side, or a little past the end of the line.
            let left = piece.lowerBound > 0 ? min((line.tokens[piece.lowerBound - 1].box.maxX + box.minX) / 2, box.minX) : box.minX - box.height * 0.35
            let right = piece.upperBound < line.tokens.count ? max((line.tokens[piece.upperBound].box.minX + box.maxX) / 2, box.maxX) : box.maxX + box.height * 0.35
            // (Never into the word before or after, where the boxes overlap.)
            // (A box that runs right over this one, as Vision's do now and then, says nothing.)
            var from = left, to = right
            if piece.lowerBound > 0 { from = line.tokens[piece.lowerBound - 1].box.maxX < box.midX ? max(left, line.tokens[piece.lowerBound - 1].box.maxX - 1) : box.minX }
            if piece.upperBound < line.tokens.count { to = line.tokens[piece.upperBound].box.minX > box.midX ? min(right, line.tokens[piece.upperBound].box.minX + 1) : box.maxX }
            // (Not through the middle of a character: it goes with the side it stands nearer to.)
            if piece.lowerBound > 0, from > 0 { from = uncut(from, by: box, in: ink) }
            if piece.upperBound < line.tokens.count { to = uncut(to, by: box, in: ink) }
            // (The box of an answer line's dots can take in the last digit before them, "2¹⁰......" as
            // "2¹" and dots, or the power, "6² + 8²......" as "6² + 8 .": what's there is read again
            // with a little more room.)
            var further: CGRect?
            if piece.upperBound < line.tokens.count, case let next = line.tokens[piece.upperBound], next.box.minX > box.midX,
               String(characters[next.range]).range(of: #"^[._…·]+$"#, options: .regularExpression) != nil {
                further = CGRect(x: from, y: box.minY, width: min(box.maxX + box.height * 1.2, next.box.maxX) - from, height: box.height)
            }
            if to > from + 4 { box = CGRect(x: from, y: box.minY, width: to - from, height: box.height) }
            var reading = read(box, in: ink)
            if let further, further.width > box.width, let near = reading, let far = read(further, in: ink) {
                let short = withoutJunk(near.text), long = withoutJunk(far.text)
                if long.count > short.count, long.hasPrefix(short),
                   String(long.dropFirst(short.count)).range(of: #"^\^?\(?\d+\)?$"#, options: .regularExpression) != nil { reading = far }
            }
            switch compare(written, with: reading) {
            case .same:
                for token in own {
                    var token = token
                    token.isChecked = true
                    token.isSuspect = false
                    token.hasUnreadMark = false
                    token.isSettled = true
                    if token.range != own.first?.range { text.append(" ") }
                    var characters = characters[token.range]
                    // ("x² _" before a fraction: a minus sign, read as a line to write on.)
                    if token.range == own.last?.range, characters.last == "_", characters.dropLast().last != "_", reading?.text.last == "−" { characters[characters.endIndex - 1] = "−" }
                    add(token, characters, at: text.count)
                    text += characters
                }
            case .better(let line):
                // (Without a mark at the end that isn't part of the sum: the answer line, a caret.)
                var from = text.count, own = Array(withoutJunk(line.text)), skipped = 0
                // (Nor the end of the word before: "d (x − 3)²" after "Expand".)
                if piece.lowerBound > 0, own.count > 3, own[0].isLetter, own[1] == " ", own[2] == "(", written.hasPrefix("("),
                   let end = line.words.first?.range.upperBound, end == 1, characters[tokensOfLine[piece.lowerBound - 1].range].last == own[0] {
                    skipped = 2
                }
                own = Array(own.dropFirst(skipped))
                // (A comma or a full stop that both read is part of the sentence: "x_0 = 4. Work out".)
                let mark = line.text.last.flatMap { ".,;".contains($0) && written.last == $0 && own.last != $0 ? $0 : nil }
                from -= skipped
                // (Or that only Vision did, before more of the sentence: "g(x) = 2x² − 5. Find …" is two of them.)
                let stop = mark == nil && piece.upperBound < tokensOfLine.count && (own.last?.isNumber == true || own.last?.isLetter == true || own.last == ")")
                    ? written.last.flatMap { ".,;:?".contains($0) ? $0 : nil } : nil
                for word in line.words where word.range.lowerBound >= skipped && word.range.lowerBound < own.count + skipped {
                    // (Without the comma after it, "≤ π, giving", the last word is shorter than it was read.)
                    let isLast = word.range.upperBound > own.count + skipped
                    let end = min(word.range.upperBound, own.count + skipped + (mark == nil ? 0 : 1))
                    let isStopped = stop != nil && end == own.count + skipped
                    var token = LineMender.Token(range: (from + word.range.lowerBound)..<(from + end + (isStopped ? 1 : 0)), box: word.box, isChecked: true)
                    token.places = Array(word.places.prefix(end - word.range.lowerBound))
                    if isStopped, !token.places.isEmpty { token.places.append(nil) }
                    token.isSettled = true
                    tokens.append(token)
                    if isLast { break }
                }
                text += own + ((mark ?? stop).map { [$0] } ?? [])
            case .unsure(let line):
                // Word by word, then: what both read the same in one word is right there,
                // whatever was made of the rest.
                isSettled = false
                // (One saw a power where the other didn't: "9−1/2" for 9^(−1/2).)
                let isPowerLost = line.map { l in undotted(l.text).filter { $0 == "^" }.count > plain(written).filter { $0 == "^" }.count } ?? false
                for token in own {
                    var token = token
                    if isPowerLost { token.isSuspect = true }
                    if let line, !token.isSuspect, let same = agreement(on: String(characters[token.range]), at: token.box, in: line) {
                        // (Read plainly as something else by the other: one of them is wrong.)
                        let isMixed = numbers(line.text).joined(separator: " ").contains(" ") && numbers(withoutJunk(written)).count < 2 && written.contains("/")
                            && line.text.range(of: #"\d \d+/\d"#, options: .regularExpression) != nil
                        token.isSettled = same && !isMixed
                        if same, !isMixed { token.isChecked = true; token.hasUnreadMark = false } else { token.isSuspect = true }
                    }
                    if token.range != own.first?.range { text.append(" ") }
                    let characters = characters[token.range]
                    add(token, characters, at: text.count)
                    text += characters
                }
            }
            index = piece.upperBound
        }
        return (LineMender.Mended(text: String(text), tokens: tokens), isSettled)
    }

    /// The character reader's own reading of the whole line, label, marks and all, as a rival to
    /// Vision's: each of its words is settled if it's sure of it. The words of English are
    /// Vision's, which reads those better. `isSure`: it's sure of all the maths in it.
    static func rival(to line: LineMender.Mended, at box: CGRect, in ink: Ink) -> (line: LineMender.Mended, isSure: Bool)? {
        let room = box.height * 0.35
        guard let own = read(CGRect(x: box.minX - room, y: box.minY, width: box.width + room * 2, height: box.height), in: ink), !own.words.isEmpty else { return nil }
        let characters = Array(own.text), theirs = Array(line.text)
        var text: [Character] = []
        var tokens: [LineMender.Token] = []
        var isSure = true, hasMaths = false
        for word in own.words where word.range.upperBound <= characters.count {
            var written = Array(characters[word.range])
            let known = line.tokens.first { token in
                token.range.upperBound <= theirs.count && min(token.box.maxX, word.box.maxX) - max(token.box.minX, word.box.minX) > 0.6 * min(token.box.width, word.box.width)
            }
            let isProse = isWord(String(written))
            // (A function run into its letters isn't a word: "xln x", which Vision has as "xin x".)
            let isFunction = word.sureness >= sure && String(written).range(of: #"^\d*[a-zθ]?(?:sin|cos|tan|ln|log)[a-zθ]?$"#, options: .regularExpression) != nil
            if let known, !isFunction, isProse || String(theirs[known.range]).filter(\.isLetter).count >= 4, isWord(String(theirs[known.range])) {
                // (One word of Vision's may be two of its own.)
                if let last = tokens.last, last.box.intersects(known.box), last.range.count == known.range.count, String(text[last.range]) == String(theirs[known.range]) { continue }
                written = Array(theirs[known.range])
            } else if let known, case let vision = String(theirs[known.range]), vision.contains("rec("), plain(undotted(vision)) == plain(undotted(String(written))) {
                written = Array(vision)
            }
            // (⅓ and its like, which it knows only as ½, ¼ or ¾: Vision's stands, to be looked at again.)
            var isDoubted = false
            if let known, written.contains(where: { "½¼¾".contains($0) }), case let vision = theirs[known.range], vision.contains(where: { "⅓⅔⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞".contains($0) }) {
                if vision.count == written.count { written = Array(vision) }
                isDoubted = true
            }
            if !text.isEmpty { text.append(" ") }
            var token = LineMender.Token(range: text.count..<(text.count + written.count), box: word.box, isChecked: true)
            token.isSettled = !isDoubted && (word.sureness >= sureAlone || isWord(String(written)))
            if written.count == word.places.count { token.places = word.places }
            // (Not sure of it: something may be wrong with it that doesn't show.)
            if !token.isSettled { token.isChecked = false }
            if written.contains(where: { $0.isNumber || "+-−=×÷/^√<>≤≥".contains($0) }) {
                hasMaths = true
                if !token.isSettled { isSure = false }
            }
            tokens.append(token)
            text += written
        }
        guard !tokens.isEmpty else { return nil }
        // (Something with a number in it that Vision read, and this has nothing for: part of the line
        // went missing here, "/6 − 2/3" of "5/6 − 2/3".)
        let isShort = line.tokens.contains { token in
            token.range.upperBound <= theirs.count && token.box.width > 0 && token.box.midX > whole(of: tokens).minX - token.box.width && theirs[token.range].contains(where: \.isNumber)
                && theirs[token.range].filter(\.isNumber).count > tokens.filter { min($0.box.maxX, token.box.maxX) - max($0.box.minX, token.box.minX) > 0.3 * min($0.box.width, token.box.width) }
                    .reduce(0) { $0 + text[$1.range].filter(\.isNumber).count }
        }
        if isShort { isSure = false }
        trace?("own reading: “\(String(text))” sure \(isSure) \(own.words.map { String(format: "%.2f", $0.sureness) }.joined(separator: " "))")
        return (LineMender.Mended(text: String(text), tokens: tokens), isSure && hasMaths)
    }

    private static func whole(of tokens: [LineMender.Token]) -> CGRect { tokens.reduce(CGRect.null) { $0.union($1.box) } }

    /// A line's box drawn out to take in ink level with it, close by, that no reading covers.
    /// Nil if there's none.
    static func reach(of box: CGRect, besides others: [CGRect], in ink: Ink) -> CGRect? {
        let tall = box.height * 0.7
        var whole = box
        for _ in 0..<6 {
            let top = box.minY + box.height * 0.15, room = tall * 1.6
            let before = CGRect(x: whole.minX - room, y: top, width: room, height: box.height * 0.7)
            let after = CGRect(x: whole.maxX, y: top, width: room, height: box.height * 0.7)
            let inside = whole.insetBy(dx: 2, dy: 0)
            // (Characters: not the foot of a line above, a border or a rule.)
            func isCharacter(_ patch: CGRect) -> Bool {
                guard patch.height >= tall * 0.3, patch.height <= box.height, patch.width <= tall * 2 else { return false }
                if patch.width <= max(3, tall * 0.14), patch.height >= box.height * 0.65 { return false }
                if inside.contains(CGPoint(x: patch.midX, y: patch.midY)) { return false }
                return !others.contains { $0.intersects(patch) }
            }
            var more: [CGRect] = []
            for side in [before, after] {
                for patch in ink.patches(in: side, clearingRules: true) where isCharacter(patch.box) { more.append(patch.box) }
            }
            guard !more.isEmpty else { break }
            let left = min(whole.minX, more.map(\.minX).min()!), right = max(whole.maxX, more.map(\.maxX).max()!)
            whole = CGRect(x: left, y: whole.minY, width: right - left, height: whole.height)
        }
        return whole.width > box.width + tall * 0.3 ? whole : nil
    }

    /// Lines of maths in the ink that Vision read nothing in, "9!", "∛8", "|−5| + 8": it needs
    /// a few characters to go on. Only what's read surely. `tall`: the height of a capital
    /// elsewhere in the picture, if it's known.
    static func unread(in ink: Ink, besides boxes: [CGRect], within area: CGRect) -> [(line: LineMender.Mended, tall: CGFloat, box: CGRect)] {
        // Rows of ink no reading covers. (Vision's boxes stand a little proud of the text: a line
        // set close under another isn't in the other's box for touching it.)
        func isCovered(_ box: CGRect) -> Bool {
            boxes.contains { covered in
                let shared = covered.intersection(box)
                return !shared.isNull && shared.width > 0 && shared.height >= box.height * 0.5
            }
        }
        var patches: [CGRect] = []
        for place in places(around: boxes, in: area) {
            for patch in ink.patches(in: place, clearingRules: true).map(\.box)
            where patch.height >= 3 && patch.width < min(place.width * 0.6, 400) && !isCovered(patch) && !patches.contains(patch) { patches.append(patch) }
        }
        guard patches.count <= 600 else { return [] }
        var rows: [CGRect] = []
        for box in patches.sorted(by: { $0.height > $1.height }) where box.height >= 9 {
            if let index = rows.firstIndex(where: { row in
                min(row.maxY, box.maxY) - max(row.minY, box.minY) > 0.4 * min(row.height, box.height)
                    && box.minX - row.maxX < row.height * 1.6 && row.minX - box.maxX < row.height * 1.6
            }) {
                rows[index] = rows[index].union(box)
            } else {
                rows.append(box)
            }
        }
        // (Two halves of a row that met in the middle.)
        var joined: [CGRect] = []
        for row in rows.sorted(by: { $0.minX < $1.minX }) {
            if let index = joined.firstIndex(where: { min($0.maxY, row.maxY) - max($0.minY, row.minY) > 0.5 * min($0.height, row.height) && row.minX - $0.maxX < $0.height * 1.6 }) {
                joined[index] = joined[index].union(row)
            } else {
                joined.append(row)
            }
        }
        // (A power at the end of a row stands above the letters it was measured by, "x⁸ ÷ x²": what's
        // close beside a row and reaches into its height is part of it.)
        for index in joined.indices {
            for _ in 0..<4 {
                let row = joined[index], room = row.height * 0.5
                let more = patches.filter { patch in
                    !row.contains(patch) && patch.height <= row.height * 1.3 && patch.width <= row.height * 1.3
                        && patch.minY <= row.minY + 1 && patch.maxY < row.minY + row.height * 0.75
                        && patch.minX - row.maxX < room && row.minX - patch.maxX < room
                        && min(row.maxY, patch.maxY) - max(row.minY, patch.minY) > 0.1 * patch.height
                }
                guard !more.isEmpty else { break }
                joined[index] = more.reduce(row) { $0.union($1) }
            }
        }
        // (Rows that grew into one another are one row, and so are two with a sign between them: the
        // ÷ of "x⁸ ÷ x²" is too small to be looked for by itself.)
        joined = joined.sorted { $0.minX < $1.minX }.reduce(into: [CGRect]()) { kept, row in
            if let index = kept.firstIndex(where: { other in
                let level = min(other.maxY, row.maxY) - max(other.minY, row.minY), tall = min(other.height, row.height)
                guard level > 0.5 * tall else { return false }
                let gap = row.minX - other.maxX
                return gap < tall * 0.5 || (gap < tall * 4 && patches.contains { patch in
                    patch.midX > other.maxX && patch.midX < row.minX && patch.midY > max(other.minY, row.minY) && patch.midY < min(other.maxY, row.maxY)
                })
            }) {
                kept[index] = kept[index].union(row)
            } else {
                kept.append(row)
            }
        }
        return joined.prefix(24).compactMap { row in
            guard row.height <= 160, var line = read(row, in: ink) else { return nil }
            // (A text box's typing cursor isn't part of it.)
            if line.text.contains("|"), let cursor = ink.cursor(in: row, tall: line.capital), let without = read(row, in: ink.blank([cursor])) { line = without }
            if line.confidence < sureAlone { trace?("read alone, unsure: “\(line.text)” \(line.confidence) \(row)") }
            guard line.confidence >= sureAlone, line.text.contains(where: \.isNumber),
                  line.text.contains(where: { !$0.isNumber && !" .,".contains($0) }) else { return nil }
            trace?("read alone: “\(line.text)” \(line.confidence)")
            var tokens: [LineMender.Token] = []
            for word in line.words {
                var token = LineMender.Token(range: word.range, box: word.box, isChecked: true)
                token.places = word.places
                token.isSettled = true
                tokens.append(token)
            }
            guard !tokens.isEmpty else { return nil }
            return (LineMender.Mended(text: line.text, tokens: tokens), row.height, row)
        }
    }

    /// Where to look for lines that Vision made nothing of. A small area: all over it. A whole
    /// screen, with its pictures and icons and its patches of one colour and another: in the gaps
    /// between lines of text, from the left edge of the line above or below.
    private static func places(around boxes: [CGRect], in area: CGRect) -> [CGRect] {
        guard boxes.count > 14 else { return [area] }
        let lines = boxes.filter { $0.height >= 14 && $0.height <= 120 }
        var places: [CGRect] = []
        for line in lines {
            let tall = line.height, width = min(max(line.width, tall * 8), tall * 16)
            for isBelow in [true, false] {
                let near = lines.filter { other in
                    other != line && other.minX < line.minX + width && other.maxX > line.minX && (isBelow ? other.midY > line.maxY : other.midY < line.minY)
                }
                let room = isBelow ? (near.map(\.minY).min() ?? .infinity) - line.maxY : line.minY - (near.map(\.maxY).max() ?? -.infinity)
                // (Room for a line of its own, and near enough to go with this one.)
                guard room >= tall * 0.6 else { continue }
                let height = min(room, tall * 2.4) + 4
                let place = CGRect(x: line.minX - 6, y: isBelow ? line.maxY - 2 : line.minY - height + 2, width: width, height: height).intersection(area)
                guard !place.isNull, place.height >= 10, !places.contains(where: { $0.contains(place) }) else { continue }
                places.append(place)
            }
        }
        return Array(places.prefix(120))
    }

    /// A place to part a line at, moved off any character it goes through, to the side with less
    /// room between that character and the next.
    private static func uncut(_ x: CGFloat, by box: CGRect, in ink: Ink) -> CGFloat {
        let near = CGRect(x: x - box.height, y: box.minY, width: box.height * 2, height: box.height)
        // (Only what's on the line itself: lines set close together come with loose boxes that take in the one above.)
        let marks = ink.patches(in: near).map(\.box).filter { $0.height >= box.height * 0.2 && $0.minY <= box.midY + box.height * 0.15 && $0.maxY >= box.midY - box.height * 0.15 }
        // (A root sign goes with what it's the root of, also where the word before it stands closer, or it was left just outside.)
        if x < box.midX, let root = marks.first(where: { $0.minX < x - 1 && $0.maxX >= x - max(2, box.height * 0.1) && $0.height >= box.height * 0.35 && ink.isRootSign($0) }) { return root.minX - 1 }
        guard let cut = marks.first(where: { $0.minX < x - 1 && $0.maxX > x + 1 && $0.width <= box.height * 1.2 }) else { return x }
        let before = marks.filter { $0 != cut && $0.midX < cut.minX }.map(\.maxX).max() ?? near.minX
        let after = marks.filter { $0 != cut && $0.midX > cut.maxX }.map(\.minX).min() ?? near.maxX
        return cut.minX - before > after - cut.maxX ? cut.minX - 1 : cut.maxX + 1
    }

    private static func read(_ box: CGRect, in ink: Ink) -> GlyphReader.Line? {
        guard box.width >= 2, box.height >= 4, let rows = ink.rows(ofLineAt: box) else { return nil }
        let left = max(Int(box.minX.rounded(.down)) - 2, 0), right = Int(box.maxX.rounded(.up)) + 2
        // (Room for a power above the line, which is ink of its own.)
        let room = Int(CGFloat(rows.count) * 0.25)
        return GlyphReader.line(in: ink, rows: max(rows.lowerBound - room, 0)...(rows.upperBound + room / 2), columns: left...right, near: Int(box.midY))
    }

    private enum Verdict { case same, better(GlyphReader.Line), unsure(GlyphReader.Line?) }

    /// Whether the character reader's words that stand where one of Vision's does say the same.
    /// Nil if it has none there.
    private static func agreement(on written: String, at box: CGRect, in line: GlyphReader.Line) -> Bool? {
        let characters = Array(line.text)
        let here = line.words.filter { $0.box.midX >= box.minX - 1 && $0.box.midX <= box.maxX + 1 && $0.range.upperBound <= characters.count }
        guard !here.isEmpty, here.allSatisfy({ $0.sureness >= 0.6 }) else { return nil }
        return plain(undotted(here.map { String(characters[$0.range]) }.joined())) == plain(undotted(written))
    }

    /// A reading with its recurring decimals as their digits alone: rec(0.1,5) as 0.15.
    private static func undotted(_ text: String) -> String {
        text.replacingOccurrences(of: #"rec\(([\d.]+),(\d+)\)"#, with: "$1$2", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=\d)\^(?:[•·˙]|\.(?!\d))"#, with: "", options: .regularExpression)
    }

    /// "4.", "(b)", "a)", "Q3", and what's left of one the area cut through: ")", "a)".
    private static func isLabel(_ token: String, next: String, isFirst: Bool) -> Bool {
        if token.range(of: #"^(?:\(?[A-Za-z]{1,4}\)|\(?\d{1,2}\)|\(?[ivxlIL]{1,4}[).]|\d{1,2}[.:]|[A-Za-z][.:]|Q\d{1,2}[.:)]?|[)\]|.,'‹›]+)$"#, options: .regularExpression) != nil { return isFirst || token.contains(")") }
        // "3 (a)": the number before a part's letter.
        return isFirst && token.range(of: #"^\d{1,2}$"#, options: .regularExpression) != nil && next.range(of: #"^\(?[a-hA-H]\)$"#, options: .regularExpression) != nil
    }

    /// "[2 marks]", "(1)" at the end, "......", "_____".
    private static func isMarks(_ token: String, isLast: Bool) -> Bool {
        token.range(of: #"^\[|^[._…·\-–—]{3,}$|^_+|^\.{2,}"#, options: .regularExpression) != nil
            || (isLast && token.range(of: #"^\(\d{1,2}\)?$|^[_|‹›'.,;:]+$"#, options: .regularExpression) != nil)
    }

    private static func compare(_ written: String, with line: GlyphReader.Line?) -> Verdict {
        guard let line, !line.text.isEmpty else { return .unsure(nil) }
        let ours = plain(withoutJunk(line.text)), theirs = plain(withoutJunk(written))
        // (The dots over a recurring decimal are above the line, where the character reader
        // doesn't look: the digits are all it can speak for, and the dots stand.)
        if written.contains("rec(") {
            let bare = undotted(withoutJunk(written)), own = undotted(withoutJunk(line.text))
            trace?("recurring: Vision “\(written)”, own “\(line.text)” \(line.confidence)")
            return plain(bare) == plain(own) && numbers(bare) == numbers(own) && signs(bare) == signs(own) ? .same : .unsure(line)
        }
        if ours == theirs {
            // ("2 1/4" with its space closed up is another number, 21/4.)
            if numbers(withoutJunk(line.text)) != numbers(withoutJunk(written)) { return line.confidence >= sure ? .better(line) : .unsure(line) }
            // (× and x are one shape set two ways: which it is, the character reader measured.)
            if line.text.contains(where: { "×x".contains($0) }), signs(line.text) != signs(written) { return line.confidence >= sure ? .better(line) : .unsure(line) }
            // (An x with a space either side is a times sign, "-2 x -3", and closed up it's a letter.)
            func times(_ text: String) -> Int { text.replacingOccurrences(of: " x ", with: "  x  ").components(separatedBy: " x ").count }
            if times(line.text) > times(written) { return line.confidence >= sure ? .better(line) : .unsure(line) }
            trace?("the same: “\(written)” \(line.confidence)")
            return .same
        }
        trace?("differ: Vision “\(written)”, own “\(line.text)” \(line.confidence)")
        // ("x," for x₃ by itself: something small is beside its foot, and which number it is the character reader can say, if not for certain
        // how far down it stands.)
        if line.confidence >= 0.6, written.range(of: #"^[A-Za-z][,.;'’‚„]$"#, options: .regularExpression) != nil, line.text.range(of: #"^[A-Za-z]_\d$"#, options: .regularExpression) != nil,
           line.text.first?.lowercased() == written.first?.lowercased(), line.glyphs.allSatisfy({ ($0.guesses.first?.probability ?? 0) >= 0.95 }) { return .better(line) }
        // (The character reader knows no ready-made fractions but ½, ¼ and ¾, and takes ⅓ for one of those.)
        if written.contains(where: { "⅓⅔⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞".contains($0) }), line.text.contains(where: { "½¼¾".contains($0) }) {
            var doubted = line
            let characters = Array(line.text)
            for index in doubted.words.indices where doubted.words[index].range.upperBound <= characters.count && characters[doubted.words[index].range].contains(where: { "½¼¾".contains($0) }) {
                doubted.words[index].sureness = 0
            }
            return .unsure(doubted)
        }
        // (Brackets with one of the two raised, "f^(−1()x^)", are never what's there.)
        if ["()", "^)", "_)", "(^", "(_"].contains(where: line.text.contains) { return .unsure(line) }
        if let bare = withoutMark(line, theirs) { return .better(bare) }
        // (Nothing but the front or the end of what Vision read: part of it was out of reach.)
        if theirs.hasPrefix(ours) || theirs.hasSuffix(ours) { return .unsure(line) }
        return line.confidence >= sure || isSureOfTheRest(line, ours, theirs) ? .better(line) : .unsure(line)
    }

    /// A finished sum without the cross or tick put after it, "9 × 6 = 56 ✗": Vision reads an x or a v, which
    /// this can't make out as either, standing clear of the answer. (Nothing but numbers and signs before it.)
    private static func withoutMark(_ line: GlyphReader.Line, _ theirs: String) -> GlyphReader.Line? {
        guard let mark = line.words.last, line.words.count >= 4, mark.range.count == 1, mark.sureness < 0.2, let last = theirs.last, "xvXV✗✘✓✔".contains(last),
              line.words.dropLast().allSatisfy({ $0.sureness >= sure }) else { return nil }
        let characters = Array(line.text)
        guard let end = line.words.dropLast().last?.range.upperBound, end <= characters.count,
              case let text = String(characters[..<end]), text.range(of: #"^[\d\s.,()+−×÷/%£]*[+−×÷/][\d\s.,()+−×÷/%£]*=\s*−?£?\d[\d.,]*%?$"#, options: .regularExpression) != nil else { return nil }
        var bare = line
        bare.text = text
        bare.words.removeLast()
        return bare
    }

    /// Whether the character reader is all but certain of every character the two readings differ
    /// in, and Vision read the ones it's less sure of the same: "−π ≤ x ≤ π" and "-T ≤ x ≤ T".
    private static func isSureOfTheRest(_ line: GlyphReader.Line, _ ours: String, _ theirs: String) -> Bool {
        guard line.confidence >= 0.5, ours.count >= 3, ours.count <= 80, theirs.count <= 80 else { return false }
        // How sure of each character of the plain reading, which only leaves some out of the line's own.
        let raw = Array(line.text), own = Array(ours), other = Array(theirs)
        var each = [Float](repeating: 1, count: raw.count)
        for word in line.words where word.each.count == word.range.count {
            // (A ^ or a _ is as sure as what it raises or lowers.)
            var next: Float = 1
            for (at, sureness) in zip(word.range, word.each).reversed() where at < raw.count { next = sureness ?? next; each[at] = next }
        }
        var sureness: [Float] = [], at = 0
        for character in own {
            while at < raw.count, plain(String(raw[at])) != String(character) { at += 1 }
            guard at < raw.count else { return false }
            sureness.append(each[at])
            at += 1
        }
        // The most characters the two can have in common, in order, and the least sure of the others.
        var best = [[(same: Int, least: Float)]](repeating: Array(repeating: (0, 1), count: other.count + 1), count: own.count + 1)
        for i in own.indices {
            best[i + 1][0] = (0, min(best[i][0].least, sureness[i]))
            for j in other.indices {
                let skipped = (same: best[i][j + 1].same, least: min(best[i][j + 1].least, sureness[i])), left = best[i + 1][j]
                var choice = skipped.same > left.same || (skipped.same == left.same && skipped.least > left.least) ? skipped : left
                if own[i] == other[j], case let both = best[i][j], both.same + 1 > choice.same || (both.same + 1 == choice.same && both.least > choice.least) { choice = (both.same + 1, both.least) }
                best[i + 1][j + 1] = choice
            }
        }
        let (same, least) = best[own.count][other.count]
        return same * 2 >= own.count && least >= 0.97
    }

    /// A reading without what's left of an answer line, a border or a caret at its end, "= ___",
    /// "15.5 = |", or the start of a question's marks, "= [": none of them ends a sum.
    private static func withoutJunk(_ text: String) -> String {
        var text = text.replacingOccurrences(of: #"\s*(?:[_…·,;:‹›\[(]|\.(?!\d)|(?<=[\s=])[−–—-])+\s*$"#, with: "", options: .regularExpression)
        // (A bar at the end with no partner.)
        while let last = text.last, "| ".contains(last), last == " " || text.filter({ $0 == "|" }).count % 2 == 1 { text.removeLast() }
        return text
    }

    /// The numbers in a reading as they're set apart: "2 1/4" is 2, 1 and 4 where "21/4" is 21 and
    /// 4, and "4. 28" (question 4) is 4 and 28 where "4.28" is one.
    private static func numbers(_ text: String) -> [String] {
        text.split(whereSeparator: { !($0.isNumber || $0 == "." || $0 == ",") }).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,")) }.filter { !$0.isEmpty }
    }

    /// Which of × and x each is, in order.
    private static func signs(_ text: String) -> [Character] { text.compactMap { $0 == "×" ? "×" : ($0 == "x" || $0 == "X" ? "x" : nil) } }

    /// A reading with the ways of writing the same thing made one: no spaces, one kind of
    /// minus, powers as ^, and letters that only differ in size.
    static func plain(_ text: String) -> String {
        let raised: [Character: Character] = ["⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-"]
        var result = ""
        var inPower = false
        for character in text where character != " " {
            if let digit = raised[character] {
                if !inPower { result += "^" }
                inPower = true
                result.append(digit)
                continue
            }
            inPower = false
            switch character {
            case "−", "–", "—", "‐", "‑": result.append("-")
            case "×", "X": result.append("x")
            case "·", "•", "⋅": result.append("·")
            case "⩽": result.append("≤")
            case "⩾": result.append("≥")
            case "S", "C", "O", "V", "W", "Z", "U", "K", "P": result.append(character.lowercased())
            case "θ", "Θ": result.append("θ")
            default: result.append(character)
            }
        }
        // (The natural log, its l read as a capital I.)
        result = result.replacingOccurrences(of: #"(?<![A-Za-z])In(?=[(\^0-9])"#, with: "ln", options: .regularExpression)
        // ^(2) and ^2 are the same power.
        if let regex = Patterns.expression(pattern: #"\^\((-?(?:[0-9]+|[a-z]))\)"#) {
            result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "^$1")
        }
        return result
    }

    /// The words of two letters, and units.
    private static let shortWords: Set<String> = ["am", "an", "as", "at", "be", "by", "do", "go", "he", "if", "in", "is", "it", "me", "my", "no", "of", "ok", "on", "or", "so",
                                                  "to", "up", "us", "we", "vs", "ie", "eg", "cm", "mm", "km", "nm", "kg", "mg", "ml", "cl", "hr", "ft", "lb", "oz", "st", "nd", "rd", "th",
                                                  "sf", "dp", "ii", "iv", "vi", "ix", "pm", "id"]

    /// Vision's own reading with what can only be the natural log written so: "In x", with a capital
    /// in the middle of a sum or a sentence and a letter, a number, a bracket or "xdx" after it. (Both are
    /// two characters, so everything keeps its place.)
    private static func withLogs(_ characters: [Character], _ tokens: [LineMender.Token]) -> [Character] {
        var characters = characters
        for (index, token) in tokens.enumerated().dropFirst() where token.range.count >= 2 && characters[token.range.lowerBound] == "I" && characters[token.range.lowerBound + 1] == "n" {
            let rest = String(characters[token.range].dropFirst(2)), next = index + 1 < tokens.count ? String(characters[tokens[index + 1].range]) : ""
            let of = rest.isEmpty ? next : rest, before = characters[tokens[index - 1].range].last ?? "."
            // (After a full stop or a question's label it may be the first word of a sentence: "In 5 years".)
            guard rest.isEmpty || rest.hasPrefix("("), !".:;?!)]".contains(before) || (before == ")" && characters[tokens[index - 1].range].contains("+")),
                  of.range(of: #"^\(|^\d*[a-z]?(?![A-Za-z])[)²³^,.]*$|^\d*([a-z])d\1$"#, options: .regularExpression) != nil, of != "a", !of.isEmpty else { continue }
            characters[token.range.lowerBound] = "l"
        }
        return characters
    }

    /// What Vision, which has no π, makes of one standing by itself: "in terms of T."
    private static func isPerhapsPi(_ token: String) -> Bool {
        ["T", "TT", "Tt", "t", "tt", "r", "n", "m", "л", "п", "Л", "П", "7", "7t", "7T", "tr"].contains(token.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:?")))
    }

    /// A word of English: two letters or more, not the name of a function, and no sign or number in it.
    private static func isWord(_ token: String) -> Bool {
        // ("(a)J_O�", an integral typed with its limits on the line.)
        if token.contains("_") || token.contains(LineMender.unreadable) { return false }
        // (A border or a mark hard up against it doesn't stop it being a word: "|Expand".)
        let token = token.trimmingCharacters(in: CharacterSet(charactersIn: "|[]()_.,:;'’‘“”-‹›!?"))
        let letters = token.filter(\.isLetter)
        // ("answer^ir": a word with a scrap over it.)
        // (Not an instruction run into its maths, "Expand8(x".)
        if letters.count >= 5, token.prefix(4).allSatisfy(\.isLetter), !token.replacingOccurrences(of: "^(", with: "^").contains(where: { $0.isNumber || "=+×÷√<>≤≥/(".contains($0) }), !["sin", "cos", "tan", "log"].contains(String(token.lowercased().prefix(3))) { return true }
        guard letters.count >= 2, !token.contains(where: { $0.isNumber || "=+×÷√^<>≤≥/|".contains($0) }) else { return false }
        let lower = letters.lowercased()
        // (Two letters are a word if they're one of the few that are, or a unit, or the name of a line, AB:
        // "nx" is as likely to be a π and a times sign.)
        if letters.count == 2, letters.first!.isLowercase || letters.last == "n", !shortWords.contains(lower) { return false }
        // (Nor is "v(x", a letter with something in brackets after it.)
        if token.range(of: #"^[A-Za-z]\([A-Za-z]$"#, options: .regularExpression) != nil { return false }
        if ["sin", "cos", "tan", "log", "ln", "in", "si", "ta", "co"].contains(where: { lower == $0 }), token.contains(where: { "(^-−~'".contains($0) }) { return false }
        return !["sin", "cos", "tan", "log", "ln", "xy", "ab", "bc", "ac", "tt", "xz", "yz"].contains(lower)
    }
}
