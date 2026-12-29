import CoreGraphics
import Foundation

/// What a sum typed into a text box has round it that isn't part of it: the typing cursor right
/// after it, "9 + 9 =|", and the box's own button, magnifier or prompt in front, "+  9 + 9 =".
extension ScreenReader {
    static func unboxed(_ lines: [Line], on page: Page?) -> [Line] {
        guard let page else { return lines }
        return lines.indices.flatMap { index in withoutIcon(lines[index], above: lines.indices.filter { $0 != index }.map { lines[$0].box }, scale: page.scale) }
    }

    /// What Vision read of a line with a typing cursor in it, less the cursor: the bar, or the 1
    /// or l it was taken for.
    static func withoutCursor(_ cursor: CGRect, _ reading: LineMender.Reading) -> LineMender.Reading? {
        let characters = Array(reading.text)
        var text = "", words: [(range: Range<Int>, box: CGRect)] = []
        for word in reading.words where word.range.upperBound <= characters.count {
            var own = Array(characters[word.range]), box = word.box
            if box.maxX > cursor.minX - cursor.height * 0.4, box.minX < cursor.maxX + 1 {
                let isAtEnd = cursor.midX > box.midX, reaches = isAtEnd ? box.maxX > cursor.minX : box.minX < cursor.maxX
                if let last = isAtEnd ? own.last : own.first, last == "|" || (reaches && "1lI!".contains(last) && (own.count == 1 || !own.allSatisfy { $0.isLetter || $0 == "1" })) {
                    if isAtEnd { own.removeLast() } else { own.removeFirst() }
                }
                box = isAtEnd ? CGRect(x: box.minX, y: box.minY, width: max(min(box.maxX, cursor.minX - 2) - box.minX, 1), height: box.height)
                    : CGRect(x: max(box.minX, cursor.maxX + 2), y: box.minY, width: max(box.maxX - max(box.minX, cursor.maxX + 2), 1), height: box.height)
            }
            guard !own.isEmpty else { continue }
            if !text.isEmpty { text += " " }
            words.append((text.count..<(text.count + own.count), box))
            text += String(own)
        }
        return words.isEmpty ? nil : LineMender.Reading(text: text, words: words)
    }

    /// A button or prompt in front of what's typed, set off from it by a space.
    private static func withoutIcon(_ line: Line, above others: [CGRect], scale: CGFloat) -> [Line] {
        var line = line
        for _ in 0..<2 {
            guard let rest = afterIcon(line, above: others, scale: scale) else { break }
            line = rest
        }
        return line.pieces.isEmpty ? [] : [line]
    }

    private static func afterIcon(_ line: Line, above others: [CGRect], scale: CGFloat) -> Line? {
        guard let piece = line.pieces.first, let reading = piece.readings.first, let words = piece.words.first, let icon = words.first else { return nil }
        // (Not every line's letters can be measured: then by how tall the whole line is.)
        let tall = piece.tall.map { $0 * scale } ?? line.box.height * 0.6
        let characters = Array(reading)
        guard icon.range.upperBound <= characters.count, let sign = characters[icon.range].first else { return nil }
        let written = String(characters[icon.range])
        // Joined to the sum, "+5 × 2³": only what never starts one.
        let isJoined = written.count > 1 && written != "fx" && (("+>›»".contains(sign) && !"=+−-".contains(characters[icon.range.lowerBound + 1])) || (sign == "$" && "-−(√".contains(characters[icon.range.lowerBound + 1])))
        // (Not a digit or an x: the first cell of a table's row stands as far off.)
        let isMark = written.count == 1 && !sign.isLetter && !sign.isNumber && !"(√∛∜-−–~£€$|[{∫∑Σ±.×÷·*/=<≤≥^!%)]},:;'\"".contains(sign) && sign != LineMender.unreadable
        guard isJoined || isMark || ["$", "|", "fx", "Q", "O", "o"].contains(written) else { return nil }
        let rest = (String(characters[(isJoined ? icon.range.lowerBound + 1 : icon.range.upperBound)...]) + " " + line.pieces.dropFirst().compactMap(\.readings.first).joined(separator: " ")).trimmingCharacters(in: .whitespaces)
        func starts(_ pattern: String) -> Bool { rest.range(of: "^(?:\(pattern))", options: .regularExpression) != nil }
        // ("Q = 2.5 × 3", "x − 4 = 7", "8 + 5": the start of a sum. "+ 9" too, where the sum goes on
        // from the line above it.)
        // ("| > Write 0.125 as a percentage": the box's edge, then its prompt.)
        guard rest.contains(where: \.isNumber) || rest.contains("="), (written == "|" && starts(#"[+>›»] +[A-Za-z\d(√]"#)) || !starts(#"[-−](?![\d.(a-z£√])|[+×÷*/=^<>≤≥·.,:;)!]|[xX] "#),
              !others.contains(where: { $0.maxY <= line.box.midY && line.box.minY - $0.maxY < tall * 1.4 && min($0.maxX, line.box.maxX) > max($0.minX, line.box.minX) }) else { return nil }
        let after = isJoined ? icon.box.minX + tall * 0.5 : icon.box.maxX
        let next = isJoined ? icon.places.dropFirst().first??.minX ?? after : words.dropFirst().first?.box.minX ?? line.pieces.dropFirst().first?.box.minX
        guard let next else { return nil }
        if !isJoined {
            let gaps = zip(words.dropFirst(), words.dropFirst(2)).map { $1.box.minX - $0.box.maxX }.sorted()
            let usual = gaps.isEmpty ? tall * 0.35 : gaps[gaps.count / 2]
            let least: CGFloat
            switch written {
            // (Vision puts a long word's edge anywhere, "sqrt(2)*sqrt(8)", but wrote a space.)
            case _ where isMark: least = next < icon.box.maxX + tall * 0.05 && starts("[A-Za-z]{2}") ? -tall * 0.2 : tall * 0.25
            case "|": least = rest.contains("|") ? .infinity : tall * 0.3
            case "$": least = starts(#"[-−(√A-Za-z]"#) ? tall * 0.25 : max(tall * 0.5, usual * 1.2)
            // (A letter has to stand further off than a sign, which can't start a sum, and a question's
            // number after it is its own, "Q 3 Work out".)
            default: least = starts(#"\d{1,2}[.)]?\s+[A-Za-z]{2,}"#) ? .infinity : (starts(#"[-−√£A-Za-z]"#) ? tall * 0.35 : max(tall * 0.55, usual * 1.4))
            }
            guard next - icon.box.maxX > least else { return nil }
        }
        var readings: [String] = [], lists: [[Word]] = []
        for (reading, list) in zip(piece.readings, piece.words) {
            let characters = Array(reading)
            var after = list.filter { $0.box.midX > icon.box.maxX }
            if isJoined, var first = list.first, first.range.lowerBound < characters.count, characters[first.range.lowerBound] == sign, first.range.count > 1 {
                first.range = (first.range.lowerBound + 1)..<first.range.upperBound
                if first.places.count > 1 { first.places.removeFirst() }
                first.box = CGRect(x: min(next, first.box.maxX - 1), y: first.box.minY, width: max(first.box.maxX - next, 1), height: first.box.height)
                after = [first] + list.dropFirst()
            }
            guard let start = after.map(\.range.lowerBound).min(), let end = after.map(\.range.upperBound).max(), end <= characters.count else { continue }
            let text = String(characters[start..<end])
            guard !readings.contains(text) else { continue }
            readings.append(text)
            lists.append(after.map { word in
                var moved = word
                moved.range = (word.range.lowerBound - start)..<(word.range.upperBound - start)
                return moved
            })
        }
        var pieces: [Piece] = []
        if !readings.isEmpty {
            pieces.append(Piece(readings: readings, words: lists, box: CGRect(x: next, y: piece.box.minY, width: max(piece.box.maxX - next, 1), height: piece.box.height), tall: piece.tall, isFlattened: piece.isFlattened))
        }
        pieces += line.pieces.dropFirst()
        guard !pieces.isEmpty else { return nil }
        trace?("in front of a text box: “\(sign)”, then \(pieces.compactMap(\.readings.first))")
        return Line(pieces: pieces, box: pieces.reduce(CGRect.null) { $0.union($1.box) })
    }
}

extension Ink {
    /// The typing cursor in a line of text: a thin upright line as tall as the whole line, half as
    /// tall again as a capital and more; the bar of |x| is never that much taller (at most 1.41
    /// times, in every font looked at, where a cursor is at least 1.52 times).
    func cursor(in row: CGRect, tall rough: CGFloat) -> CGRect? {
        guard rough >= 8 else { return nil }
        // (With room over and under it: a line that runs right through that is a box's side.)
        let area = CGRect(x: row.minX, y: row.midY - rough * 1.75, width: row.width + rough, height: rough * 3.5).integral
        let patches = patches(in: area)
        // (How tall the digits are, by their ink: a root sign or a bracket makes a line measure taller.)
        let heights = patches.filter { CGFloat($0.height) > rough * 0.76 && CGFloat($0.height) <= rough * 1.1 && CGFloat($0.width) > rough * 0.25 }.map(\.height).sorted()
        let tall = heights.isEmpty ? rough : min(CGFloat(heights[heights.count / 2]), rough)
        func isUpright(_ patch: Patch, _ least: CGFloat) -> Bool {
            CGFloat(patch.height) >= tall * least && CGFloat(patch.width) <= max(tall * 0.24, 4) && patch.count * 100 >= patch.width * patch.height * 88
                && CGFloat(patch.minY) > area.minY + 1 && CGFloat(patch.maxY) < area.maxY - 2
        }
        let uprights = patches.filter { isUpright($0, 1.15) }
        // (With nothing after it, it's no bar: those come in twos, or have something to part.)
        guard uprights.count == 1, let only = uprights.first,
              isUpright(only, only.maxX >= (patches.filter { $0.height * 5 > only.height }.map(\.maxX).max() ?? 0) ? 1.28 : 1.47) else { return nil }
        return only.box
    }
}
